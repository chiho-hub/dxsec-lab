#!/usr/bin/env bash
# 演習2のアプリを作るためのブランチを作り、Codex を起動します
set -euo pipefail
cd ~/environment/dxsec-lab
git switch main -q && git pull -q
git switch -c app-v2 2>/dev/null || git switch app-v2
echo "app/指示文.txt の中身を、このあと起動する Codex にそのまま貼り付けてください"
echo "----------------------------------------"
cat app/指示文.txt
echo "----------------------------------------"
exec codex
