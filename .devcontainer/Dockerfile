# Claude Code Secure Sandbox - イメージ定義
#
# ベース: devcontainers 公式 Ubuntu LTS (vscode ユーザー / sudo 設定済み)
# - 開発常用ツール + ファイアウォール用 iptables/ipset を導入
# - Claude Code 本体は devcontainer feature 経由で別途インストールされる
# - apt や Node のインストールは「ビルド時」に走る = ファイアウォール適用前なので
#   ネットワーク制限の影響を受けない (実行時 egress のみ allowlist 制限される)
FROM mcr.microsoft.com/devcontainers/base:ubuntu

ARG TZ
ENV TZ="${TZ:-Asia/Tokyo}"
# コンテナ内であることを各ツールに知らせる
ENV DEVCONTAINER=true

# 開発常用ツール + ファイアウォール (iptables/ipset/dnsutils/aggregate) + 基本ユーティリティ
RUN apt-get update && apt-get install -y --no-install-recommends \
      git \
      curl \
      jq \
      ripgrep \
      fd-find \
      build-essential \
      ca-certificates \
      iptables \
      ipset \
      dnsutils \
      aggregate \
      iproute2 \
      sudo \
      less \
      procps \
      unzip \
      gnupg2 \
  && apt-get clean && rm -rf /var/lib/apt/lists/*

# GitHub CLI (gh) を公式 apt リポジトリから導入
RUN curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
      | dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg \
  && chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg \
  && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
      > /etc/apt/sources.list.d/github-cli.list \
  && apt-get update && apt-get install -y gh \
  && apt-get clean && rm -rf /var/lib/apt/lists/*

# Node.js LTS (NodeSource)。Mock/POC は Web (Next.js 等) が多いため標準搭載
RUN curl -fsSL https://deb.nodesource.com/setup_lts.x | bash - \
  && apt-get install -y nodejs \
  && apt-get clean && rm -rf /var/lib/apt/lists/*

# 認証・データ・ワークスペース用ディレクトリを vscode 所有で先に作成しておく。
# 空の named volume は初回マウント時にこのディレクトリの所有権を引き継ぐため、
# これをしないと volume が root 所有になり Claude Code が書き込めなくなる。
RUN mkdir -p /home/vscode/.claude /home/vscode/.local/share/claude /workspace \
  && chown -R vscode:vscode /home/vscode/.claude /home/vscode/.local /workspace

# ファイアウォールスクリプトを配置。sudo は「このスクリプトのみ」NOPASSWD 許可。
# (vscode が任意コマンドを root 実行できないように最小権限化)
#
# 重要: claude-code feature は Dockerfile より後に走り、公式版 init-firewall.sh を
#       /usr/local/bin/init-firewall.sh に上書きする。本サンドボックスの堅牢版
#       (解決失敗は WARN で継続 + Web開発 allowlist) を使うため、feature が触らない
#       別名 /usr/local/bin/sandbox-firewall.sh に配置し、postStartCommand はこちらを呼ぶ。
COPY init-firewall.sh /usr/local/bin/sandbox-firewall.sh
RUN chmod 0755 /usr/local/bin/sandbox-firewall.sh \
  && echo "vscode ALL=(root) NOPASSWD: /usr/local/bin/sandbox-firewall.sh" > /etc/sudoers.d/vscode-firewall \
  && chmod 0440 /etc/sudoers.d/vscode-firewall

# 組織ポリシー (managed settings) を最高優先で適用。
# bypass モードでもユーザー設定で上書きできないファイル。読み取り専用で配置。
RUN mkdir -p /etc/claude-code
COPY managed-settings.json /etc/claude-code/managed-settings.json
RUN chmod 0444 /etc/claude-code/managed-settings.json

WORKDIR /workspace
USER vscode
ENV SHELL=/bin/bash
