#!/usr/bin/env bash
# 演習3の配置先（ECS Express Mode のサービス）を消す。第7コマ（ステージングを使う演習4）が終わったら実行します
# ECR のイメージと配置の役割は残します（すべて消すときは 90-teardown.sh）
source "$(dirname "$0")/lib.sh"

arns=$(aws ecs list-services --cluster "$PREFIX" --query serviceArns --output text 2>/dev/null || true)
[ -n "$arns" ] && [ "$arns" != "None" ] || { log "消すサービスはありません"; exit 0; }
echo "$arns" | tr '\t' '\n'
confirm "上の ECS Express Mode のサービスをすべて削除します（ロードバランサーなども Express Mode が片付けます）"
for a in $arns; do
  log "削除：$a"
  aws ecs delete-express-gateway-service --service-arn "$a" --output text --query 'service.serviceName' || warn "削除に失敗：$a"
done
log "削除を始めました。数分後に 60-status.sh でロードバランサーが消えたことを確かめてください"
