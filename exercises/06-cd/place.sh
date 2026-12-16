#!/usr/bin/env bash
# 演習3のひな形を置きます（Dockerfile、deploy.yml、配置のスクリプト）
set -euo pipefail
cd ~/environment/dxsec-lab
git switch main -q && git pull -q
git switch -c cd 2>/dev/null || git switch cd
T=exercises/06-cd/templates
cp "$T/Dockerfile" app/
mkdir -p .github/scripts
cp "$T/deploy.yml" .github/workflows/
cp "$T/deploy-express.sh" .github/scripts/
chmod +x .github/scripts/deploy-express.sh
git status --short
echo "ひな形を置きました。中身を開いて読んでみてください"
