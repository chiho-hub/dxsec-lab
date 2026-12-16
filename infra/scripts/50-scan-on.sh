#!/usr/bin/env bash
# Amazon Inspector による ECR のイメージの検査を有効にする（押したときに検査）
# 費用を抑えるため、講義の期間だけ有効にし、終わったら 51-scan-off.sh で止めます
source "$(dirname "$0")/lib.sh"

conf=$(scan_config)
ecr=$(aws inspector2 batch-get-account-status --query 'accounts[0].resourceState.ecr.status' --output text)
if [ "$conf" = other ] || { [ "$conf" = none ] && [ "$ecr" != DISABLED ]; }; then
  warn "ECR の検査を、ほかの人がすでに使っています。設定を上書きしないよう、何も変えずに終わります"; exit 1
fi
confirm "Amazon Inspector（ECR）を有効にし、${PREFIX}-* のリポジトリを押したときに検査する設定にします（イメージ1つあたり従量課金）"
aws inspector2 enable --resource-types ECR --output table
aws ecr put-registry-scanning-configuration --scan-type ENHANCED \
  --rules "[{\"scanFrequency\":\"SCAN_ON_PUSH\",\"repositoryFilters\":[{\"filter\":\"${PREFIX}-*\",\"filterType\":\"WILDCARD\"}]}]" --output table
cat <<'MSG'

コンソールで行う設定（CLI では行いません）
  1. Security Hub：講義の日の朝にコンソールで有効にし、Inspector の結果が集まることを確かめる
  2. Inspector のコードの検査（GitHub との連携）：講師のデモ用リポジトリだけを対象にする
     Inspector のコンソール →「Code security」→ GitHub と連携 → 対象を講師のリポジトリに絞る
MSG
