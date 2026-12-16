#!/usr/bin/env bash
# 演習3：ワークフローを actionlint と zizmor で検査します
export PATH="$HOME/.local/bin:$PATH"
cd ~/environment/dxsec-lab
echo "== 1 わざと問題を入れた例（bad-example.yml）"
zizmor exercises/06-cd/templates/bad-example.yml
echo
echo "== 2 自分のワークフロー"
actionlint || true
zizmor .github/workflows/
echo
echo "アクションの参照を固定するときは、コマンド集の「参照の固定に使う値を調べる」を使ってください"
