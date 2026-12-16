#!/usr/bin/env bash
# 手元（Cloud9）でイメージを作って動かします。止めるときは Ctrl+C
set -euo pipefail
cd ~/environment/dxsec-lab
docker build -t dxsec-test app
echo "Preview で /ping を開いて、応答を確かめてください（止めるときは Ctrl+C）"
docker run --rm -p 8080:8080 -e SECRET_KEY=dummy -e APP_VERSION=local dxsec-test
