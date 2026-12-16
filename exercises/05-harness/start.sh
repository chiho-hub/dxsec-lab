#!/usr/bin/env bash
# 演習2のハーネスを置き、プルリクエストを作ります
set -euo pipefail
cd ~/environment/dxsec-lab
git switch main -q && git pull -q
git switch -c harness 2>/dev/null || git switch harness
bash exercises/05-harness/install.sh
git add -A
git commit -q -m "ハーネスを追加" || true
git push -q -u origin harness
gh pr create --fill --base main --head harness 2>/dev/null || true
echo
echo "プルリクエストを作りました。ブラウザで開いて、app-ci が動くことを確かめてから統合してください："
gh pr view harness --json url --jq .url
