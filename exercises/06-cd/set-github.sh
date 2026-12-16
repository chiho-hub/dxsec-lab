#!/usr/bin/env bash
# 演習3：GitHub に環境（staging、production）と変数を設定します
# 値は、講師が Cloud9 に置いた ~/environment/.dxsec/cd.env から読みます（受講者カードと同じ値です）
set -euo pipefail
ENV_FILE=~/environment/.dxsec/cd.env
[ -f "$ENV_FILE" ] || { echo "$ENV_FILE がありません。講師に声をかけてください（受講者カードの値を手で入れることもできます）"; exit 1; }
# shellcheck source=/dev/null
source "$ENV_FILE"
INSPECTOR_SCAN="${INSPECTOR_SCAN:-true}"
cd ~/environment/dxsec-lab
repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
uid=$(gh api user --jq .id)
reviewer="${REVIEWER_ID:-$uid}"

echo "== 環境 staging を作ります"
gh api -X PUT "repos/$repo/environments/staging" >/dev/null
echo "== 環境 production を作り、承認する人（Required reviewers）を設定します"
gh api -X PUT "repos/$repo/environments/production" --input - >/dev/null <<JSON
{ "reviewers": [ { "type": "User", "id": $reviewer } ], "prevent_self_review": false }
JSON

echo "== 変数を登録します"
for k in AWS_REGION AWS_ROLE_ARN ECR_REPOSITORY_URI STG_SERVICE_ARN PROD_SERVICE_ARN SECRET_KEY_PARAM_ARN INSPECTOR_SCAN; do
  gh variable set "$k" --body "${!k}" --repo "$repo"
  echo "  $k"
done
echo "設定しました。確かめる場所：https://github.com/$repo/settings/environments と /settings/variables/actions"
