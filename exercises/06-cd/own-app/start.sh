#!/usr/bin/env bash
# 演習3の手順6：自分のアプリを作るためのブランチ try/own-app を用意します
# 今のアプリ（main）は消さずに残ります。push すると、ステージングだけに配置されます（本番には出ません）
set -euo pipefail
cd ~/environment/dxsec-lab
git switch main -q && git pull -q
if git show-ref --quiet refs/heads/try/own-app; then
  git switch -q try/own-app
  echo "前に作った try/own-app に切り替えました"
  exit 0
fi
git switch -q -c try/own-app
# ハーネスを、配置の決まりが入った最新のものにする
cp exercises/05-harness/AGENTS.md .
cp exercises/05-harness/scripts/check.sh scripts/
# app/ を空にし、Dockerfile と指示文だけを置く
git rm -r -q app
rm -rf app   # テストの一時ファイルなど、Git に入っていない残りも消す
mkdir -p app
cp exercises/06-cd/templates/Dockerfile app/
cp exercises/06-cd/own-app/指示文.txt app/
echo "try/own-app のブランチを作り、app/ を空にしました"
echo "app/指示文.txt の「作りたいもの」を書き換えて保存し、コマンド集の次の手順に進んでください"
