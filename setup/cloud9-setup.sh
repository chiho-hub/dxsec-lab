#!/usr/bin/env bash
# 受講者の Cloud9 の初期設定（第1コマの準備の時間に一度だけ実行します）
#   1. Codex CLI を入れる
#   2. 検査の道具を入れる
#   3. Git の名前とメールアドレスを設定する
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

if ! grep -q 'HOME/.local/bin' ~/.bashrc; then
  echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
fi
export PATH="$HOME/.local/bin:$PATH"

echo "== ディスクの確認（講師が EBS を広げていれば、ファイルシステムも広げます）"
root_src=$(findmnt -n -o SOURCE /)
root_disk="/dev/$(lsblk -n -o PKNAME "$root_src")"
root_part=$(cat "/sys/class/block/$(basename "$root_src")/partition" 2>/dev/null || echo "")
if [ -n "$root_part" ] && command -v growpart >/dev/null; then
  sudo growpart "$root_disk" "$root_part" >/dev/null 2>&1 || true
  sudo xfs_growfs -d / >/dev/null 2>&1 || true
fi
df -h / | tail -1

echo "== Node.js の確認"
if ! command -v node >/dev/null || [ "$(node -e 'console.log(process.versions.node.split(".")[0])')" -lt 20 ]; then
  echo "Node.js 20 以上が見つからないため、入れます"
  sudo dnf install -y nodejs20 nodejs20-npm >/dev/null
  sudo alternatives --set node /usr/bin/node-20 2>/dev/null || true
fi
node --version

echo "== Python 3.11 の確認（検査の道具の一部が 3.11 以上を必要とするため）"
if ! command -v python3.11 >/dev/null; then
  sudo dnf install -y python3.11 python3.11-pip >/dev/null
fi
python3.11 --version

echo "== Codex CLI"
# Cloud9 の Node.js は root の場所に入っているため、npm の入れ先を自分の ~/.local にする（sudo を使わないため）
npm config set prefix "$HOME/.local"
npm install -g @openai/codex >/dev/null
codex --version

echo "== 検査の道具"
bash "$HERE/install-tools.sh"

echo "== Docker の確認（第6コマで使います）"
docker --version || echo "※ Docker が見つかりません。講師に伝えてください"

if [ "${1:-}" = "--no-login" ]; then exit 0; fi
echo "道具が入りました。続けて bash ~/environment/start.sh を実行してください"
