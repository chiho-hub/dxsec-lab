#!/usr/bin/env bash
# Amazon Inspector（ECR）の検査を止め、ECR を基本の検査に戻す
source "$(dirname "$0")/lib.sh"

conf=$(scan_config)
case "$conf" in
  none) log "ECR の検査の設定は、演習のものではないか、すでに戻っています。何も変えません"; exit 0;;
  other) warn "ECR の検査に、演習のもの以外の設定があります。ほかの人が使っているため、Inspector も設定もそのまま残します"; exit 0;;
esac
confirm "Amazon Inspector（ECR）を止め、ECR の検査を基本（BASIC）に戻します"
aws ecr put-registry-scanning-configuration --scan-type BASIC --rules '[]' --output table
aws inspector2 disable --resource-types ECR --output table
echo "Security Hub と、Inspector のコードの検査の連携は、コンソールで止めてください"
