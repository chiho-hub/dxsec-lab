#!/usr/bin/env bash
# 構築の前の確認。何も作りません
source "$(dirname "$0")/lib.sh"

ok=1
log "AWS CLI の版"
aws --version
if ! aws ecs help 2>/dev/null | grep -q create-express-gateway-service; then
  warn "この AWS CLI は ECS Express Mode に対応していません。AWS CLI v2 を新しくしてください"; ok=0
fi

log "接続先のアカウント（プロファイル：$AWS_PROFILE、リージョン：$AWS_REGION）"
aws sts get-caller-identity --output table || { warn "AWS に接続できません。aws sso login などで認証してください"; exit 1; }

log "受講者の一覧（$STUDENTS_CSV）"
n=0
while read -r id gh name; do
  n=$((n+1))
  if ! [[ "$id" =~ ^[a-z][a-z0-9]{1,7}$ ]]; then warn "id「$id」は英小文字と数字の2〜8文字にしてください"; ok=0; fi
  if [ -z "$gh" ]; then
    echo "  $id  （GitHub のユーザー名はまだ）  $name"
    continue
  fi
  code=$(curl -s -o /dev/null -w '%{http_code}' "https://api.github.com/users/$gh" || echo 000)
  if [ "$code" = "200" ]; then echo "  $id  $gh  $name"; else warn "GitHub のユーザー「$gh」（$id）が見つかりません（HTTP $code）"; ok=0; fi
done < <(students)
echo "  計 $n 名"
if [ $((n * 2)) -gt 25 ]; then warn "ECS Express Mode は1つのロードバランサーを25サービスまで共有します。$((n*2)) サービスになるため、ロードバランサーが増えます"; fi

log "GitHub の OIDC の接続先"
if aws iam list-open-id-connect-providers --output text | grep -q token.actions.githubusercontent.com; then
  echo "  すでにあります → config.env の CREATE_OIDC_PROVIDER=false にしてください"
  [ "$CREATE_OIDC_PROVIDER" = "false" ] || { warn "CREATE_OIDC_PROVIDER が true のままです"; ok=0; }
else
  echo "  ありません → CREATE_OIDC_PROVIDER=true で作ります"
fi

log "Cloud9 が使えるか"
aws cloud9 list-environments --max-results 1 >/dev/null 2>&1 && echo "  使えます" || { warn "Cloud9 の API が使えません（新規の利用者は使えません）"; ok=0; }

log "既定の VPC"
aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text

[ "$ok" = 1 ] && log "確認できました" || { warn "上の注意を直してから進めてください"; exit 1; }
