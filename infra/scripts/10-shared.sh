#!/usr/bin/env bash
# 共通部分（OIDC の接続先、ECS の役割とクラスター、受講者のグループ、予算の通知）を作る
source "$(dirname "$0")/lib.sh"

confirm "CloudFormation のスタック「$SHARED_STACK」を作成・更新します（費用はほぼかかりません）"
aws cloudformation deploy \
  --stack-name "$SHARED_STACK" \
  --template-file "$INFRA/cfn/shared.yaml" \
  --capabilities CAPABILITY_NAMED_IAM \
  --parameter-overrides \
    Prefix="$PREFIX" CreateOidcProvider="$CREATE_OIDC_PROVIDER" \
    CreateBudget="${CREATE_BUDGET:-true}" BudgetEmail="$BUDGET_EMAIL" BudgetLimitUsd="$BUDGET_LIMIT_USD" \
  --tags Project="$PREFIX" Owner="$OWNER_TAG" Purpose="$PURPOSE_TAG"
aws cloudformation describe-stacks --stack-name "$SHARED_STACK" --query 'Stacks[0].Outputs' --output table
