#!/usr/bin/env bash
# 受講者の IAM ユーザーを作り、受講者カード（ログインの情報）を out/cards に書き出す
# パスワードは画面に出さず、カードのファイルにだけ書きます（初回のログインで変更が必要）
source "$(dirname "$0")/lib.sh"

ACCOUNT=$(account_id)
GROUP=$(shared_output StudentGroupName)
confirm "受講者ごとに IAM ユーザー「${PREFIX}-<id>」を作り、グループ「$GROUP」に入れます"

while read -r id gh name; do
  user="${PREFIX}-${id}"
  if aws iam get-user --user-name "$user" >/dev/null 2>&1; then
    log "$user はすでにあります（パスワードは変えません）"
    continue
  fi
  log "$user を作ります"
  aws iam create-user --user-name "$user" --tags Key=Project,Value="$PREFIX" Key=dxsec-student,Value="$id" Key=Owner,Value="$OWNER_TAG" Key=Purpose,Value="$PURPOSE_TAG" >/dev/null
  aws iam add-user-to-group --user-name "$user" --group-name "$GROUP"
  pw="$(python3 -c 'import secrets,string;a=string.ascii_letters+string.digits;print("Dx-"+"".join(secrets.choice(a) for _ in range(14))+"-9")')"
  aws iam create-login-profile --user-name "$user" --password "$pw" --password-reset-required >/dev/null
  card="$OUT/cards/${id}.md"
  umask 077
  cat > "$card" <<CARD
# 受講者カード（${name}）

## AWS へのログイン（第3コマ）

- ログインのURL：https://${ACCOUNT}.signin.aws.amazon.com/console
- ユーザー名：${user}
- 最初のパスワード：${pw}
- 最初にログインすると、パスワードの変更を求められます
- リージョンは「アジアパシフィック（東京）」を選び、Cloud9 の「${PREFIX}-${id}」を開きます

## GitHub（第1コマで作ります）

- テンプレート：https://github.com/${TEMPLATE_REPO}
- 作ったユーザー名を、講師に伝えてください：＿＿＿＿＿＿＿＿＿＿
CARD
done < <(students)
log "受講者カードを $OUT/cards に書き出しました（パスワードを含むので取り扱いに注意してください）"
