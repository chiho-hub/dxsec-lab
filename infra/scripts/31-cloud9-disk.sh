#!/usr/bin/env bash
# 受講者の Cloud9 のディスク（EBS）を CLOUD9_VOLUME_GB に広げる
# Cloud9 の作成の既定は 10GB で、OS と道具を入れると第7コマの Grype のデータベースが入らないため
# 30-cloud9.sh のあと、インスタンスができてから（数分後に）実行します。広げたボリュームは小さくできません
source "$(dirname "$0")/lib.sh"

GB="${CLOUD9_VOLUME_GB:-30}"
n=$(students | wc -l)
confirm "Cloud9 のディスクを ${n} 台分、${GB}GB に広げます。増やした分の EBS の料金が、止まっている間もかかります（小さくは戻せません）"

while read -r id _rest; do
  inst=$(cloud9_instance "$id") || { warn "${id}：Cloud9 を調べられません"; continue; }
  if [ -z "$inst" ]; then warn "${id}：インスタンスがまだありません。数分待ってからやり直してください"; continue; fi
  root=$(aws ec2 describe-instances --instance-ids "$inst" --query 'Reservations[0].Instances[0].RootDeviceName' --output text)
  vol=$(aws ec2 describe-instances --instance-ids "$inst" \
    --query "Reservations[0].Instances[0].BlockDeviceMappings[?DeviceName=='$root'].Ebs.VolumeId | [0]" --output text)
  size=$(aws ec2 describe-volumes --volume-ids "$vol" --query 'Volumes[0].Size' --output text)
  if [ "$size" -ge "$GB" ]; then log "${id}：${vol} は ${size}GB です（変えません）"; continue; fi
  aws ec2 modify-volume --volume-id "$vol" --size "$GB" >/dev/null
  log "${id}：${vol} を ${size}GB から ${GB}GB に広げました"
done < <(students)
log "中のファイルシステムは、Cloud9 の初期設定（setup/cloud9-setup.sh）か次の起動のときに広がります"
