#!/usr/bin/env bash
# Claude Code Secure Sandbox - スタンドアロン起動ラッパー
#
# Cursor の "Reopen in Container" を介さず、ターミナルから同じ隔離環境を起動する。
#
# 重要: Claude Code 本体は devcontainer "feature" 経由で入る。素の `docker run` では
#       feature が適用されず Claude が入らないため、本スクリプトは devcontainer CLI
#       (@devcontainers/cli) を使い、.devcontainer/devcontainer.json を単一の真実として
#       再利用する。これによりファイアウォール・named volume・capability・非 root が
#       Cursor 経由と完全に同一構成になる。
#
# 使い方:
#   cd <作業したいプロジェクトディレクトリ>
#   /path/to/standalone-run.sh                 # 既定: claude --dangerously-skip-permissions
#   /path/to/standalone-run.sh claude --help    # 任意コマンドをコンテナ内で実行
#   /path/to/standalone-run.sh bash             # シェルに入る
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="$SCRIPT_DIR/devcontainer.json"
WORKSPACE="$PWD"

# 既定コマンド: 引数が無ければ放置運用前提の bypass モード
if [ "$#" -eq 0 ]; then
  set -- claude --dangerously-skip-permissions
fi

# --- 前提チェック ---
if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: docker が見つかりません。Docker Desktop をインストール/起動してください。" >&2
  exit 1
fi
if ! docker info >/dev/null 2>&1; then
  echo "ERROR: Docker デーモンが起動していません。Docker Desktop を起動してください。" >&2
  exit 1
fi
if ! command -v node >/dev/null 2>&1 && ! command -v npx >/dev/null 2>&1; then
  echo "ERROR: Node.js / npx が必要です (devcontainer CLI 実行のため)。" >&2
  echo "       Node を入れるか、Cursor の 'Reopen in Container' をご利用ください。" >&2
  exit 1
fi

DC=(npx -y @devcontainers/cli)
command -v devcontainer >/dev/null 2>&1 && DC=(devcontainer)

echo ">> 隔離コンテナを起動 (workspace: $WORKSPACE)"
"${DC[@]}" up \
  --workspace-folder "$WORKSPACE" \
  --config "$CONFIG"

echo ">> コンテナ内で実行: $*"
exec "${DC[@]}" exec \
  --workspace-folder "$WORKSPACE" \
  --config "$CONFIG" \
  -- "$@"
