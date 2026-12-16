#!/usr/bin/env bash
# 各スクリプトで共通に使う設定と関数
set -euo pipefail

INFRA="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$INFRA/out"
mkdir -p "$OUT/cards" "$OUT/logs"
chmod 700 "$OUT"

[ -f "$INFRA/config.env" ] || { echo "infra/config.env がありません。config.env.example を写して作ってください" >&2; exit 1; }
# shellcheck source=/dev/null
source "$INFRA/config.env"
export AWS_PROFILE AWS_REGION AWS_PAGER=""

STUDENTS_CSV="$INFRA/students.csv"
SHARED_STACK="${PREFIX}-shared"
OWNER_TAG="${OWNER_TAG:-instructor}"
PURPOSE_TAG="${PURPOSE_TAG:-$PREFIX}"

log()  { printf '\033[1;34m[%s]\033[0m %s\n' "$(date +%H:%M:%S)" "$*"; }
warn() { printf '\033[1;31m[注意]\033[0m %s\n' "$*" >&2; }

account_id() { aws sts get-caller-identity --query Account --output text; }

# students.csv を「id github_user name」の順で1行ずつ返す（見出しと空行と # の行は飛ばす）
students() {
  [ -f "$STUDENTS_CSV" ] || { echo "infra/students.csv がありません" >&2; exit 1; }
  tail -n +2 "$STUDENTS_CSV" | tr -d '\r' | grep -v '^\s*#' | grep -v '^\s*$' | while IFS=, read -r id gh name; do
    echo "$id $gh ${name:-$id}"
  done
}

shared_output() {
  aws cloudformation describe-stacks --stack-name "$SHARED_STACK" \
    --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text
}

service_arn() {
  # $1: サービス名。見つからなければ空を返す
  aws ecs list-services --cluster "$PREFIX" --query "serviceArns[?ends_with(@, '/$1')]|[0]" --output text 2>/dev/null | grep -v '^None$' || true
}

scan_config() {
  # ECR の検査の設定を見分ける。none：設定なし、ours：50-scan-on.sh の設定、other：ほかの人の設定
  local c
  c=$(aws ecr get-registry-scanning-configuration --output text \
    --query 'scanningConfiguration.[scanType, join(`,`, rules[].repositoryFilters[].filter)]') || return 1
  case "$(tr -s '[:space:]' ' ' <<<"$c")" in
    "BASIC "|"BASIC None ") echo none;;
    "ENHANCED ${PREFIX}-* ") echo ours;;
    *) echo other;;
  esac
}

cloud9_id() {
  # $1: 環境の名前。見つからなければ空を返す。AWS のエラーのときは 1 を返す
  local ids found
  ids=$(aws cloud9 list-environments --query 'environmentIds' --output text) || { warn "Cloud9 の一覧を取れません"; return 1; }
  [ -z "$ids" ] || [ "$ids" = "None" ] && return 0
  # 一度に問い合わせられるのは25個までなので、分けて問い合わせる
  found=$(xargs -n 25 aws cloud9 describe-environments --query "environments[?name=='$1'].id" --output text \
    --environment-ids <<<"$ids") || { warn "Cloud9 の環境を調べられません"; return 1; }
  awk 'NF {print $1; exit}' <<<"$found"
}

cloud9_instance() {
  # $1: 受講者の id。その Cloud9 の EC2 のインスタンスの id を返す
  local envid
  envid=$(cloud9_id "${PREFIX}-$1") || return 1
  [ -n "$envid" ] || return 0
  aws ec2 describe-instances --filters "Name=tag:aws:cloud9:environment,Values=$envid" \
    "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[0].Instances[0].InstanceId' --output text | grep -v '^None$' || true
}

ensure_running() {
  # $1: インスタンスの id。止まっていれば起動し、SSM で操作できるまで待つ
  local st
  st=$(aws ec2 describe-instances --instance-ids "$1" --query 'Reservations[0].Instances[0].State.Name' --output text)
  if [ "$st" != "running" ]; then
    aws ec2 start-instances --instance-ids "$1" >/dev/null
    aws ec2 wait instance-running --instance-ids "$1"
  fi
  for _ in $(seq 1 30); do
    [ "$(aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$1" \
         --query 'InstanceInformationList[0].PingStatus' --output text 2>/dev/null)" = "Online" ] && return 0
    sleep 10
  done
  warn "$1 に SSM で接続できません"; return 1
}

run_as_student() {
  # $1: インスタンスの id、$2: 説明、標準入力：ec2-user として実行するシェルスクリプト
  local body cmd params id
  body=$(cat)
  cmd="sudo -u ec2-user -i bash -s <<'DXSEC_EOS'
set -e
$body
DXSEC_EOS"
  params=$(python3 -c 'import json,sys;print(json.dumps({"commands":[sys.stdin.read()],"executionTimeout":["1800"]}))' <<<"$cmd")
  id=$(aws ssm send-command --instance-ids "$1" --document-name AWS-RunShellScript --comment "$2" \
       --parameters "$params" --timeout-seconds 600 --query Command.CommandId --output text)
  echo "$id"
}

# 実行の前に、何をするかを示して確認を求める（-y で飛ばせる）
confirm() {
  if [ "${YES:-0}" = "1" ]; then return 0; fi
  echo
  echo "$1"
  read -r -p "続けますか？ [y/N] " a
  [ "$a" = "y" ] || [ "$a" = "Y" ] || { echo "中止しました"; exit 1; }
}

for a in "$@"; do [ "$a" = "-y" ] && YES=1; done
