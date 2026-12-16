#!/usr/bin/env bash
# 演習2の結果を commit して push し、プルリクエストを作ります（commit の前に pre-commit が動きます）
set -euo pipefail
cd ~/environment/dxsec-lab
git add -A
git commit -m "演習2：ハーネス付きで作ったアプリ"
git push -u origin "$(git branch --show-current)"
gh pr create --fill --base main 2>/dev/null || true
gh pr view --json url --jq .url
