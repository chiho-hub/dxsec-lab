#!/usr/bin/env bash
# 演習2のハーネスを、リポジトリの直下に置きます
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel)"
SRC="$ROOT/exercises/05-harness"
cp "$SRC/AGENTS.md" "$ROOT/"
mkdir -p "$ROOT/docs" "$ROOT/scripts" "$ROOT/.codex/hooks" "$ROOT/.github/workflows" "$ROOT/app"
cp "$SRC/docs/"*.md "$ROOT/docs/"
cp "$SRC/scripts/check.sh" "$SRC/scripts/semgrep-rules.yml" "$ROOT/scripts/"
cp "$SRC/.codex/config.toml" "$ROOT/.codex/"
cp "$SRC/.codex/hooks/pre_tool_use.py" "$SRC/.codex/hooks/stop_check.py" "$ROOT/.codex/hooks/"
cp "$SRC/.pre-commit-config.yaml" "$ROOT/"
cp "$SRC/templates/app-ci.yml" "$ROOT/.github/workflows/app-ci.yml"
cp "$ROOT/exercises/04-vibe/指示文.txt" "$ROOT/app/"
chmod +x "$ROOT/scripts/check.sh" "$ROOT/.codex/hooks/"*.py
cd "$ROOT" && pre-commit install
echo "ハーネスを置きました。git status で追加されたファイルを確かめてください"
