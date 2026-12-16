#!/usr/bin/env bash
# 受講者の Cloud9 に、道具（Codex CLI と検査の道具）と start.sh を前もって入れておく
# 受講者は第3コマで bash ~/environment/start.sh を貼り付けるだけで準備が終わります
# 講義の前日までに実行します（止まっている Cloud9 は起動します。30分で自動で止まります）
source "$(dirname "$0")/lib.sh"

[ -n "${TEMPLATE_REPO:-}" ] || { echo "config.env に TEMPLATE_REPO を入れてください"; exit 1; }
[ "${CLOUD9_SSM_PREPARE:-true}" = "true" ] || {
  echo "CLOUD9_SSM_PREPARE=false のため、SSM では入れません。各 Cloud9 の端末で次を実行してください（道具もここで入ります）"
  echo "  curl -fsSL https://raw.githubusercontent.com/${TEMPLATE_REPO}/main/setup/start.sh -o ~/environment/start.sh && DXSEC_TEMPLATE=${TEMPLATE_REPO} bash ~/environment/start.sh"
  exit 1
}
confirm "Cloud9 を起動し、SSM で道具と start.sh を入れます（1台あたり5〜10分。並行して進めます）"

declare -A cmds
while read -r id gh name; do
  inst=$(cloud9_instance "$id")
  [ -n "$inst" ] || { warn "$id の Cloud9 が見つかりません"; continue; }
  ensure_running "$inst" || continue
  log "$id（$inst）に入れます"
  cmds[$id]=$(run_as_student "$inst" "dxsec prepare $id" <<SCRIPT
rm -rf ~/.dxsec-template
git clone -q --depth 1 https://github.com/${TEMPLATE_REPO}.git ~/.dxsec-template
bash ~/.dxsec-template/setup/cloud9-setup.sh --no-login
sed "s#__TEMPLATE__#${TEMPLATE_REPO}#" ~/.dxsec-template/setup/start.sh > ~/environment/start.sh
chmod +x ~/environment/start.sh
echo PREPARED
SCRIPT
)
done < <(students)

log "終わるのを待ちます"
for id in "${!cmds[@]}"; do
  c=${cmds[$id]}
  for _ in $(seq 1 90); do
    st=$(aws ssm list-command-invocations --command-id "$c" --query 'CommandInvocations[0].Status' --output text)
    case "$st" in Success|Failed|Cancelled|TimedOut) break;; esac
    sleep 10
  done
  if [ "$st" = "Success" ]; then log "$id：できました"; else
    warn "$id：$st（詳しくは aws ssm get-command-invocation --command-id $c --instance-id ... で見られます）"; fi
done
