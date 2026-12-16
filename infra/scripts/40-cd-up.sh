#!/usr/bin/env bash
# 演習3（第6コマ）の配置先を作る。2日目の朝か、第6コマの前に実行します
#   1. 受講者ごとに ECS Express Mode のサービスを2つ（ステージングと本番）作る
#   2. アプリの SECRET_KEY を SSM のパラメーター（SecureString）に置く
#   3. 受講者ごとの ECR と配置の役割（OIDC）を CloudFormation で作る
#   4. 受講者カードに、GitHub に登録する値を書き足す
source "$(dirname "$0")/lib.sh"

EXEC_ROLE=$(shared_output TaskExecutionRoleArn)
INFRA_ROLE=$(shared_output ExpressInfrastructureRoleArn)
OIDC=$(shared_output OidcProviderArn)
n=$(students | wc -l)
confirm "ECS Express Mode のサービスを $((n * 2)) 個作ります。Fargate とロードバランサーの料金が、削除する（80-cd-down.sh）までかかります"

log "1/3 サービスを作ります（並行して作り、ログは out/logs に残します）"
pids=()
while read -r id gh name; do
  [ -n "$gh" ] || { warn "$id は GitHub のユーザー名が students.csv にないため飛ばします"; continue; }
  for stage in stg prod; do
    svc="${PREFIX}-${id}-${stage}"
    if [ -n "$(service_arn "$svc")" ]; then log "$svc はすでにあります"; continue; fi
    aws ecs create-express-gateway-service \
      --service-name "$svc" \
      --cluster "$PREFIX" \
      --execution-role-arn "$EXEC_ROLE" \
      --infrastructure-role-arn "$INFRA_ROLE" \
      --primary-container "image=$PLACEHOLDER_IMAGE,containerPort=80" \
      --health-check-path / \
      --cpu 256 --memory 512 \
      --scaling-target minTaskCount=1,maxTaskCount=1 \
      --tags key=Project,value="$PREFIX" key=dxsec-student,value="$id" \
      --monitor-resources DEPLOYMENT --monitor-mode TEXT-ONLY > "$OUT/logs/create-$svc.log" 2>&1 &
    pids+=($!)
    sleep 2
  done
done < <(students)
fail=0
for p in "${pids[@]}"; do wait "$p" || fail=1; done
[ "$fail" = 0 ] || warn "作成に失敗したサービスがあります。out/logs/create-*.log を見てください"

log "2/3 SECRET_KEY と、受講者ごとのスタックを作ります"
while read -r id gh name; do
  [ -n "$gh" ] || continue
  param="/${PREFIX}/${id}/secret-key"
  if ! aws ssm get-parameter --name "$param" >/dev/null 2>&1; then
    aws ssm put-parameter --name "$param" --type SecureString \
      --value "$(python3 -c 'import secrets;print(secrets.token_urlsafe(48))')" \
      --tags Key=Project,Value="$PREFIX" >/dev/null
  fi
  param_arn=$(aws ssm get-parameter --name "$param" --query Parameter.ARN --output text)
  stg=$(service_arn "${PREFIX}-${id}-stg"); prod=$(service_arn "${PREFIX}-${id}-prod")
  if [ -z "$stg" ] || [ -z "$prod" ]; then warn "$id のサービスが見つからないため飛ばします"; continue; fi

  # OIDC の sub の新しい形式に使う、ユーザーとリポジトリの数字の id（公開の情報なので、ログインせずに取れる）
  gh_id() { curl -fsSL "https://api.github.com/$1" | python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])'; }
  gh_uid=$(gh_id "users/$gh" 2>/dev/null) || gh_uid=""
  repo_id=$(gh_id "repos/$gh/$REPO_NAME" 2>/dev/null) || repo_id=""
  if [ -z "$gh_uid" ] || [ -z "$repo_id" ]; then
    warn "$id：$gh/$REPO_NAME の id を取れないため飛ばします（リポジトリができているかを確かめてください）"; continue
  fi

  aws cloudformation deploy \
    --stack-name "${PREFIX}-${id}" \
    --template-file "$INFRA/cfn/student.yaml" \
    --capabilities CAPABILITY_NAMED_IAM \
    --parameter-overrides Prefix="$PREFIX" StudentId="$id" GitHubUser="$gh" RepoName="$REPO_NAME" \
      GitHubUserId="$gh_uid" RepoId="$repo_id" \
      OidcProviderArn="$OIDC" TaskExecutionRoleArn="$EXEC_ROLE" ExpressInfrastructureRoleArn="$INFRA_ROLE" \
      StgServiceArn="$stg" ProdServiceArn="$prod" \
    --tags Project="$PREFIX" dxsec-student="$id" Owner="$OWNER_TAG" Purpose="$PURPOSE_TAG" >/dev/null
  out() { aws cloudformation describe-stacks --stack-name "${PREFIX}-${id}" --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text; }
  repo_uri=$(out RepositoryUri); role=$(out DeployRoleArn)
  ep() { aws ecs describe-express-gateway-service --service-arn "$1" --query 'service.activeConfigurations[0].ingressPaths[0].endpoint' --output text; }

  log "3/3 $id の受講者カードに書き足します"
  card="$OUT/cards/${id}.md"
  touch "$card" && chmod 600 "$card"
  sed -i '/^## 演習3/,$d' "$card"
  cat >> "$card" <<CARD
## 演習3（第6コマ）で GitHub の Variables に登録する値

| 名前 | 値 |
|---|---|
| AWS_REGION | ${AWS_REGION} |
| AWS_ROLE_ARN | ${role} |
| ECR_REPOSITORY_URI | ${repo_uri} |
| STG_SERVICE_ARN | ${stg} |
| PROD_SERVICE_ARN | ${prod} |
| SECRET_KEY_PARAM_ARN | ${param_arn} |
| INSPECTOR_SCAN | ${INSPECTOR_SCAN:-true} |

- ステージングのURL：https://$(ep "$stg" | sed "s|^https*://||")
- 本番のURL：https://$(ep "$prod" | sed "s|^https*://||")
CARD

  # 同じ値を受講者の Cloud9 に置く（set-github.sh が読む。手で打たなくて済むように）
  stg_url="https://$(ep "$stg" | sed "s|^https*://||")"
  prod_url="https://$(ep "$prod" | sed "s|^https*://||")"
  inst=""
  if [ "${CLOUD9_SSM_PREPARE:-true}" = "true" ]; then inst=$(cloud9_instance "$id"); fi
  if [ -n "$inst" ] && ensure_running "$inst"; then
    run_as_student "$inst" "dxsec cd.env $id" >/dev/null <<SCRIPT
mkdir -p ~/environment/.dxsec
cat > ~/environment/.dxsec/cd.env <<'ENV'
AWS_REGION=${AWS_REGION}
AWS_ROLE_ARN=${role}
ECR_REPOSITORY_URI=${repo_uri}
STG_SERVICE_ARN=${stg}
PROD_SERVICE_ARN=${prod}
SECRET_KEY_PARAM_ARN=${param_arn}
INSPECTOR_SCAN=${INSPECTOR_SCAN:-true}
STG_URL=${stg_url}
PROD_URL=${prod_url}
ENV
SCRIPT
    log "$id の Cloud9 に値を置きました"
  else
    warn "$id の Cloud9 に値を置けませんでした。受講者カードの値を使ってもらってください"
  fi
done < <(students)
log "できました。カードは $OUT/cards にあります"
