#!/usr/bin/env bash
# 検査の道具を ~/.local/bin に入れます（Cloud9 と GitHub Actions の両方で使います）
# 配布元が公開しているチェックサムと照合してから展開します
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$HERE/versions.env"

BIN="${HOME}/.local/bin"
mkdir -p "$BIN"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

fetch() { curl -fsSL --retry 3 -o "$WORK/$2" "$1"; }

verify() {
  # $1: チェックサムの一覧のファイル名, $2: 照合するファイル名
  (cd "$WORK" && awk -v f="$2" '$2 == f || $2 == "*" f {print $1 "  " f}' "$1" | grep . | sha256sum -c -)
}

echo "== betterleaks ${BETTERLEAKS_VERSION}"
f="betterleaks_${BETTERLEAKS_VERSION}_linux_x64.tar.gz"
base="https://github.com/betterleaks/betterleaks/releases/download/v${BETTERLEAKS_VERSION}"
fetch "$base/$f" "$f"
fetch "$base/checksums.txt" bl.sum
verify bl.sum "$f"
tar -xzf "$WORK/$f" -C "$WORK" betterleaks && install -m 755 "$WORK/betterleaks" "$BIN/"

echo "== grype ${GRYPE_VERSION}"
f="grype_${GRYPE_VERSION}_linux_amd64.tar.gz"
base="https://github.com/anchore/grype/releases/download/v${GRYPE_VERSION}"
fetch "$base/$f" "$f"
fetch "$base/grype_${GRYPE_VERSION}_checksums.txt" grype.sum
verify grype.sum "$f"
tar -xzf "$WORK/$f" -C "$WORK" grype && install -m 755 "$WORK/grype" "$BIN/"

echo "== syft ${SYFT_VERSION}"
f="syft_${SYFT_VERSION}_linux_amd64.tar.gz"
base="https://github.com/anchore/syft/releases/download/v${SYFT_VERSION}"
fetch "$base/$f" "$f"
fetch "$base/syft_${SYFT_VERSION}_checksums.txt" syft.sum
verify syft.sum "$f"
tar -xzf "$WORK/$f" -C "$WORK" syft && install -m 755 "$WORK/syft" "$BIN/"

echo "== actionlint ${ACTIONLINT_VERSION}"
f="actionlint_${ACTIONLINT_VERSION}_linux_amd64.tar.gz"
base="https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}"
fetch "$base/$f" "$f"
fetch "$base/actionlint_${ACTIONLINT_VERSION}_checksums.txt" al.sum
verify al.sum "$f"
tar -xzf "$WORK/$f" -C "$WORK" actionlint && install -m 755 "$WORK/actionlint" "$BIN/"

echo "== GitHub CLI ${GH_VERSION}"
f="gh_${GH_VERSION}_linux_amd64.tar.gz"
base="https://github.com/cli/cli/releases/download/v${GH_VERSION}"
fetch "$base/$f" "$f"
fetch "$base/gh_${GH_VERSION}_checksums.txt" gh.sum
verify gh.sum "$f"
tar -xzf "$WORK/$f" -C "$WORK" && install -m 755 "$WORK/gh_${GH_VERSION}_linux_amd64/bin/gh" "$BIN/"

echo "== semgrep / zizmor / pre-commit（${TOOLS_PYTHON} の専用の環境に入れます）"
PY="${TOOLS_PYTHON}"
if ! command -v "$PY" >/dev/null; then
  if [ -n "${GITHUB_ACTIONS:-}" ]; then PY=python3; else echo "${TOOLS_PYTHON} が見つかりません。setup/cloud9-setup.sh を先に実行してください"; exit 1; fi
fi
VENV="${HOME}/.local/dxsec-tools"
"$PY" -m venv "$VENV"
"$VENV/bin/python" -m pip install --quiet --upgrade pip
"$VENV/bin/python" -m pip install --quiet \
  "semgrep==${SEMGREP_VERSION}" "zizmor==${ZIZMOR_VERSION}" "pre-commit==${PRE_COMMIT_VERSION}"
for t in semgrep pysemgrep zizmor pre-commit; do
  [ -e "$VENV/bin/$t" ] && ln -sf "$VENV/bin/$t" "$BIN/$t"
done

echo "== pytest と Flask（アプリと同じ python3 に入れます）"
python3 -m pip install --user --quiet "pytest==${PYTEST_VERSION}" "flask==${FLASK_VERSION}"

echo "入りました：$(ls "$BIN" | tr '\n' ' ')"
case ":$PATH:" in *":$BIN:"*) ;; *) echo "※ PATH に $BIN を加えてください（export PATH=\"\$HOME/.local/bin:\$PATH\"）";; esac
