#!/usr/bin/env bash
# 演習環境をすべて消す。講義が終わり、受講者の作業の確認も済んでから実行します
source "$(dirname "$0")/lib.sh"

echo "次のものをすべて削除します（元に戻せません）"
echo "  - ECS Express Mode のサービス、受講者ごとのスタック（ECR とその中のイメージ、配置の役割）"
echo "  - SSM のパラメーター /${PREFIX}/*"
echo "  - Cloud9 の環境（受講者の作業のファイルも消えます）"
echo "  - 受講者の IAM ユーザー"
echo "  - 共通部分のスタック（予算の通知も消えます）"
echo "  - Inspector（ECR）の検査と、GitHub の OIDC の接続先（ほかで使われていれば残します）"
read -r -p "確認のため、接頭辞「${PREFIX}」を入力してください: " a
[ "$a" = "$PREFIX" ] || { echo "中止しました"; exit 1; }
export YES=1

bash "$(dirname "$0")/80-cd-down.sh" -y || true
log "サービスが消えるのを待ちます（最大15分）"
for i in $(seq 1 90); do
  left=$(aws ecs list-services --cluster "$PREFIX" --query 'length(serviceArns)' --output text 2>/dev/null || echo 0)
  [ "$left" = "0" ] && break
  sleep 10
done

log "受講者ごとのスタック、パラメーター、Cloud9、IAM ユーザー"
while read -r id gh name; do
  aws cloudformation delete-stack --stack-name "${PREFIX}-${id}" || true
  aws ssm delete-parameter --name "/${PREFIX}/${id}/secret-key" 2>/dev/null || true
  envid=$(cloud9_id "${PREFIX}-${id}")
  [ -n "$envid" ] && aws cloud9 delete-environment --environment-id "$envid" || true
  user="${PREFIX}-${id}"
  if aws iam get-user --user-name "$user" >/dev/null 2>&1; then
    aws iam delete-login-profile --user-name "$user" 2>/dev/null || true
    for g in $(aws iam list-groups-for-user --user-name "$user" --query 'Groups[].GroupName' --output text); do
      aws iam remove-user-from-group --user-name "$user" --group-name "$g"
    done
    aws iam delete-user --user-name "$user"
  fi
  log "$id を消しました"
done < <(students)

for id in $(students | awk '{print $1}'); do
  aws cloudformation wait stack-delete-complete --stack-name "${PREFIX}-${id}" || warn "${PREFIX}-${id} の削除を確かめてください"
done

bash "$(dirname "$0")/51-scan-off.sh" -y || true

log "共通部分のスタック"
oidc=""
[ "$CREATE_OIDC_PROVIDER" != "true" ] || oidc=$(shared_output OidcProviderArn)
aws cloudformation delete-stack --stack-name "$SHARED_STACK"
aws cloudformation wait stack-delete-complete --stack-name "$SHARED_STACK" || warn "$SHARED_STACK の削除を確かめてください"

# OIDC の接続先はアカウントに1つだけなので、使っているロールが残っていないときだけ消す（演習のロールは、ここまでに消えている）
if [ -n "$oidc" ]; then
  others=$(aws iam list-roles --output json | python3 -c '
import json, sys
for r in json.load(sys.stdin)["Roles"]:
    if "token.actions.githubusercontent.com" in json.dumps(r["AssumeRolePolicyDocument"]):
        print(r["RoleName"])') || others="（確かめられません）"
  if [ -n "$others" ]; then
    warn "GitHub の OIDC の接続先は、ほかのロールが使っているため残します：$(tr '\n' ' ' <<<"$others")"
  else
    aws iam delete-open-id-connect-provider --open-id-connect-provider-arn "$oidc"
  fi
fi

log "終わりました。60-status.sh で残っているものがないか確かめてください"
log "受講者カード（out/cards）はパスワードを含むため、不要になったら削除してください"
