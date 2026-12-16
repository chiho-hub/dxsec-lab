#!/usr/bin/env bash
# 受講者ごとに Cloud9 の環境を作る（所有者は受講者の IAM ユーザー）
source "$(dirname "$0")/lib.sh"

ACCOUNT=$(account_id)
n=$(students | wc -l)
confirm "Cloud9 の環境を ${n} 個作ります（${CLOUD9_INSTANCE_TYPE}、${CLOUD9_AUTOSTOP_MINUTES}分使わないと自動で止まる）。動いている間は EC2 の料金がかかります"

# SSM で接続するための役割（コンソールで一度も作っていないアカウントでは、ここで作る）
if ! aws iam get-role --role-name AWSCloud9SSMAccessRole >/dev/null 2>&1; then
  log "AWSCloud9SSMAccessRole を作ります"
  aws iam create-role --role-name AWSCloud9SSMAccessRole --path /service-role/ \
    --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":["cloud9.amazonaws.com","ec2.amazonaws.com"]},"Action":"sts:AssumeRole"}]}' >/dev/null
  aws iam attach-role-policy --role-name AWSCloud9SSMAccessRole \
    --policy-arn arn:aws:iam::aws:policy/AWSCloud9SSMInstanceProfile
  aws iam create-instance-profile --instance-profile-name AWSCloud9SSMInstanceProfile --path /cloud9/ >/dev/null
  aws iam add-role-to-instance-profile --instance-profile-name AWSCloud9SSMInstanceProfile --role-name AWSCloud9SSMAccessRole
  sleep 10
fi

# Run Command（35-cloud9-prepare.sh、40-cd-up.sh）で使うため、SSM の基本の権限を付ける
# このロールはアカウントの Cloud9 で共通なので、CLOUD9_SSM_PREPARE=false のときは変えない
if [ "${CLOUD9_SSM_PREPARE:-true}" = "true" ]; then
  aws iam attach-role-policy --role-name AWSCloud9SSMAccessRole \
    --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
fi

VPC=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)
SUBNET=$(aws ec2 describe-subnets --filters Name=vpc-id,Values="$VPC" Name=default-for-az,Values=true \
  --query 'sort_by(Subnets,&AvailabilityZone)[0].SubnetId' --output text)
log "既定の VPC $VPC のサブネット $SUBNET に作ります"

while read -r id gh name; do
  envname="${PREFIX}-${id}"
  envid=$(cloud9_id "$envname")
  if [ -n "$envid" ]; then
    log "$envname はすでにあります"
    continue
  fi
  log "$envname を作ります"
  aws cloud9 create-environment-ec2 \
    --name "$envname" \
    --description "DXとセキュリティ 演習（${name}）" \
    --instance-type "$CLOUD9_INSTANCE_TYPE" \
    --image-id "$CLOUD9_IMAGE_ID" \
    --subnet-id "$SUBNET" \
    --automatic-stop-time-minutes "$CLOUD9_AUTOSTOP_MINUTES" \
    --connection-type CONNECT_SSM \
    --owner-arn "arn:aws:iam::${ACCOUNT}:user/${PREFIX}-${id}" \
    --tags Key=Project,Value="$PREFIX" Key=dxsec-student,Value="$id" Key=Owner,Value="$OWNER_TAG" Key=Purpose,Value="$PURPOSE_TAG" \
    --query environmentId --output text
done < <(students)
log "作成を始めました。数分後に 60-status.sh で状態を確かめてください"
