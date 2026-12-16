#!/usr/bin/env bash
# 費用のかかるものが、いまどれだけ動いているかを一覧にする。何も変えません
source "$(dirname "$0")/lib.sh"

log "Cloud9 の環境（EC2 の状態）"
aws ec2 describe-instances --filters "Name=tag:aws:cloud9:environment,Values=*" \
  --query 'Reservations[].Instances[].[Tags[?Key==`Name`]|[0].Value,InstanceType,State.Name]' --output table

log "ECS Express Mode のサービス"
arns=$(aws ecs list-services --cluster "$PREFIX" --query serviceArns --output text 2>/dev/null || true)
if [ -n "$arns" ] && [ "$arns" != "None" ]; then
  for a in $arns; do
    aws ecs describe-express-gateway-service --service-arn "$a" \
      --query 'service.[serviceName,status.statusCode,activeConfigurations[0].ingressPaths[0].endpoint]' --output text 2>/dev/null \
      || echo "$a"
  done
else
  echo "  ありません"
fi

log "ロードバランサー"
aws elbv2 describe-load-balancers --query 'LoadBalancers[].[LoadBalancerName,State.Code]' --output table

log "Inspector の状態"
aws inspector2 batch-get-account-status --query 'accounts[0].resourceState' --output table 2>/dev/null || echo "  確かめられません"

log "今月の費用（Cost Explorer、前日までの集計）"
start=$(date +%Y-%m-01); end=$(date -d tomorrow +%Y-%m-%d)
aws ce get-cost-and-usage --time-period Start="$start",End="$end" --granularity MONTHLY --metrics UnblendedCost \
  --group-by Type=DIMENSION,Key=SERVICE \
  --query 'ResultsByTime[0].Groups[?Metrics.UnblendedCost.Amount>`0.01`].[Keys[0],Metrics.UnblendedCost.Amount]' --output table 2>/dev/null \
  || echo "  Cost Explorer が有効になっていません"
