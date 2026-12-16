#!/usr/bin/env bash
# Cloud9 で最初に1回だけ実行します（第3コマのはじめ）
#   1. GitHub にログインする（手元のブラウザでコードを入れる）
#   2. 自分の dxsec-lab を Cloud9 に取ってくる
#   3. 道具が入っていなければ入れる
#   4. Codex にログインする（手元のブラウザでコードを入れる）
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
cd ~/environment

step() { printf '\n\033[1;34m== %s\033[0m\n' "$*"; }

if ! command -v gh >/dev/null || ! command -v codex >/dev/null; then
  step "道具を入れます（数分かかります）"
  tmp=$(mktemp -d)
  curl -fsSL "https://github.com/${DXSEC_TEMPLATE:-Uki-Wata/dxsec-lab}/archive/refs/heads/main.tar.gz" -o "$tmp/t.tgz" 2>/dev/null \
    && tar -xzf "$tmp/t.tgz" -C "$tmp" && bash "$tmp"/*/setup/cloud9-setup.sh --no-login \
    || { echo "道具を入れられませんでした。講師に声をかけてください"; exit 1; }
fi

step "1/4 GitHub にログインします"
if ! gh auth status >/dev/null 2>&1; then
  echo "このあと表示される8けたのコードを、手元のブラウザで https://github.com/login/device に入れてください"
  echo "途中で2回 Enter を求められたら、どちらもそのまま Enter を押してください。コードの有効期限は15分です"
  gh auth login --hostname github.com --git-protocol https --web
fi
gh auth setup-git
login=$(gh api user --jq .login)
uid=$(gh api user --jq .id)
echo "ログインしました：$login"

step "2/4 自分のリポジトリを取ってきます"
if [ ! -d dxsec-lab ]; then
  gh repo clone "$login/dxsec-lab" dxsec-lab || { echo "github.com/$login/dxsec-lab が見つかりません。第1コマでテンプレートから作ったか確かめてください"; exit 1; }
fi
git config --global user.name "$login"
git config --global user.email "${uid}+${login}@users.noreply.github.com"

step "3/4 道具を確かめます"
for t in codex betterleaks semgrep grype syft zizmor actionlint pre-commit; do
  if command -v "$t" >/dev/null; then echo "  ok  $t"; else echo "  なし $t"; missing=1; fi
done
if [ "${missing:-0}" = 1 ]; then bash dxsec-lab/setup/cloud9-setup.sh --no-login; fi

step "4/4 Codex にログインします"
if [ ! -f ~/.codex/auth.json ]; then
  echo "このあと表示されるURLを手元のブラウザで開き、配布済みのアカウントでログインしてから、コードを入れてください"
  echo "コードの有効期限は15分です。切れたときは、コマンド集の最初のコマンドをもう一度貼り付けてください"
  codex login --device-auth
fi

printf '\n\033[1;32m準備ができました。\033[0m 以降のコマンドは、ブラウザで開いた「コマンド集」からコピーして貼り付けてください\n'
echo "  https://github.com/$login/dxsec-lab/blob/main/コマンド集.md"
