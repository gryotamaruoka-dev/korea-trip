#!/bin/bash
# Claude Code Secure Sandbox - 送信先 allowlist ファイアウォール
#
# 設計 (Anthropic 公式リファレンス init-firewall.sh をベースに Web 開発実用セットへ拡張):
#   - OUTPUT デフォルト DROP。allowlist の IP/CIDR のみ ACCEPT、それ以外は即 REJECT
#   - GitHub の IP レンジは api.github.com/meta から動的取得して ipset 登録
#   - その他ドメインは dig で名前解決し ipset 登録 (動的 IP 対応)
#   - 適用後にスクリプト自体を chattr +i で改竄不可化 (取れる FS のみ / best-effort)
#   - postStartCommand から毎起動実行される (再起動でルールが消えても再適用される)
#
# 注: NET_ADMIN capability はコンテナ起動時に runArgs で付与されるもので、
#     稼働中のコンテナ内部から確実に drop することはできない。
#     代わりに「sudo は本スクリプト限定 NOPASSWD」「スクリプト immutable 化」で固める。
set -euo pipefail
IFS=$'\n\t'

echo "=== init-firewall: start ==="

# 1. flush 前に Docker 内部 DNS (127.0.0.11) の nat ルールを退避
DOCKER_DNS_RULES=$(iptables-save -t nat 2>/dev/null | grep "127\.0\.0\.11" || true)

# 既存ルール / ipset を全削除
iptables -F
iptables -X
iptables -t nat -F
iptables -t nat -X
iptables -t mangle -F
iptables -t mangle -X
ipset destroy allowed-domains 2>/dev/null || true

# 2. Docker 内部 DNS ルールのみ復元 (コンテナ名前解決を維持)
if [ -n "$DOCKER_DNS_RULES" ]; then
    echo "Restoring Docker DNS rules..."
    iptables -t nat -N DOCKER_OUTPUT 2>/dev/null || true
    iptables -t nat -N DOCKER_POSTROUTING 2>/dev/null || true
    echo "$DOCKER_DNS_RULES" | xargs -L 1 iptables -t nat
else
    echo "No Docker DNS rules to restore"
fi

# 制限をかける前に DNS とループバックは先に許可
iptables -A OUTPUT -p udp --dport 53 -j ACCEPT          # 名前解決 (送信)
iptables -A INPUT  -p udp --sport 53 -j ACCEPT          # 名前解決 (応答)
iptables -A INPUT  -i lo -j ACCEPT                       # ループバック
iptables -A OUTPUT -o lo -j ACCEPT
# OAuth ブラウザ認証のローカルコールバック (forwarded port) 用にループバックは上で許可済み

# allowlist 用 ipset (CIDR 対応)
ipset create allowed-domains hash:net

# --- GitHub の公式 IP レンジを取得して登録 (git/clone/release ダウンロード等) ---
echo "Fetching GitHub IP ranges..."
gh_ranges=$(curl -s --max-time 10 https://api.github.com/meta)
if [ -z "$gh_ranges" ] || ! echo "$gh_ranges" | jq -e '.web and .api and .git' >/dev/null 2>&1; then
    echo "ERROR: Failed to fetch / parse GitHub IP ranges"
    exit 1
fi
while read -r cidr; do
    [[ "$cidr" =~ ^[0-9.]+/[0-9]{1,2}$ ]] || { echo "skip non-ipv4 $cidr"; continue; }
    ipset add allowed-domains "$cidr" 2>/dev/null || true
done < <(echo "$gh_ranges" | jq -r '(.web + .api + .git)[]' | aggregate -q || echo "$gh_ranges" | jq -r '(.web + .api + .git)[]')

# --- ドメインを名前解決して登録 ---
# Web 開発実用セット: Anthropic / npm・yarn / PyPI / Deno・JSR / 主要 CDN /
# Google Fonts / Vercel / VS Code Marketplace / GitHub 補助ホスト
ALLOWED_DOMAINS=(
  # Claude Code 本体・認証・必須サービス
  "api.anthropic.com"
  "console.anthropic.com"
  "statsig.anthropic.com"
  "sentry.io"
  "statsig.com"
  # VS Code 拡張 (Claude Code 拡張の更新等)
  "marketplace.visualstudio.com"
  "vscode.blob.core.windows.net"
  "update.code.visualstudio.com"
  # GitHub 補助ホスト (meta に含まれないもの)
  "codeload.github.com"
  "objects.githubusercontent.com"
  "raw.githubusercontent.com"
  # パッケージレジストリ
  "registry.npmjs.org"
  "registry.yarnpkg.com"
  "pypi.org"
  "files.pythonhosted.org"
  "deno.land"
  "jsr.io"
  # フロントエンド CDN / フォント (Mock/POC で頻出)
  "cdn.jsdelivr.net"
  "unpkg.com"
  "esm.sh"
  "cdn.tailwindcss.com"
  "fonts.googleapis.com"
  "fonts.gstatic.com"
  # デプロイ (Vercel)
  "vercel.com"
  "api.vercel.com"
)
for domain in "${ALLOWED_DOMAINS[@]}"; do
    echo "Resolving $domain..."
    # 一時的な DNS 失敗に強くするため数回リトライ。最終的に解決できなくても
    # ここで exit せず WARN で継続する (公式版は exit 1 で落ちる = postStart 失敗の原因)。
    ips=""
    for attempt in 1 2 3; do
        ips=$(dig +short +time=3 +tries=2 A "$domain" | grep -E '^[0-9.]+$' || true)
        [ -n "$ips" ] && break
        sleep 1
    done
    if [ -z "$ips" ]; then
        echo "WARN: could not resolve $domain (skipping; ネットワーク状況により後で再起動で解決する場合あり)"
        continue
    fi
    while read -r ip; do
        [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] && ipset add allowed-domains "$ip" 2>/dev/null || true
    done < <(echo "$ips")
done

# ホストネットワーク (Docker bridge) を許可 (内部通信・port forward 用)
HOST_IP=$(ip route | awk '/default/ {print $3; exit}')
if [ -n "${HOST_IP:-}" ]; then
    HOST_NETWORK=$(echo "$HOST_IP" | sed "s/\.[0-9]*$/.0\/24/")
    echo "Host network: $HOST_NETWORK"
    iptables -A INPUT  -s "$HOST_NETWORK" -j ACCEPT
    iptables -A OUTPUT -d "$HOST_NETWORK" -j ACCEPT
fi

# デフォルトポリシーを DROP に
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT DROP

# 確立済みコネクションの戻りは許可
iptables -A INPUT  -m state --state ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT

# allowlist 宛のみ送信許可
iptables -A OUTPUT -m set --match-set allowed-domains dst -j ACCEPT

# それ以外は即 REJECT (タイムアウトせず即座にブロックを検知できる)
iptables -A OUTPUT -j REJECT --reject-with icmp-admin-prohibited

echo "=== Firewall rules applied. Verifying... ==="

# 検証1: allowlist 外 (example.com) はブロックされること
if curl --connect-timeout 5 -s https://example.com >/dev/null 2>&1; then
    echo "ERROR: 検証失敗 - example.com に到達できてしまった (ブロックされていない)"
    exit 1
fi
echo "OK: example.com is blocked (想定通り)"

# 検証2: GitHub API には到達できること
if ! curl --connect-timeout 5 -s https://api.github.com/zen >/dev/null 2>&1; then
    echo "ERROR: 検証失敗 - api.github.com に到達できない (allowlist が壊れている可能性)"
    exit 1
fi
echo "OK: api.github.com is reachable (想定通り)"

# スクリプト自体を改竄不可化 (best-effort: overlayfs 等で失敗しても致命的でない)
if command -v chattr >/dev/null 2>&1; then
    chattr +i /usr/local/bin/sandbox-firewall.sh 2>/dev/null \
      && echo "OK: sandbox-firewall.sh set immutable (+i)" \
      || echo "NOTE: chattr +i 非対応 FS のためスキップ (sudoers 限定により実害は限定的)"
fi

echo "=== init-firewall: complete ==="
