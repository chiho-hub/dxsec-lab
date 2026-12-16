#!/usr/bin/env bash
# 速く結果が返る検査（作業の近くで、何度でも動かします）
# Codex にも作業の終わりに実行させます。ネットワークを使わずに動きます
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
export PATH="$HOME/.local/bin:$PATH"
# Codex のサンドボックスの中ではホームの下に書けないため、semgrep の設定とログを一時フォルダに置く
tmp_semgrep=$(mktemp -d)
export SEMGREP_SETTINGS_FILE="$tmp_semgrep/settings.yml" SEMGREP_LOG_FILE="$tmp_semgrep/semgrep.log" SEMGREP_ENABLE_VERSION_CHECK=0
fail=0

echo "== 1/3 秘密情報の検査（betterleaks）"
betterleaks dir app --no-banner --redact --config .betterleaks.toml || fail=1

echo "== 2/3 危ない書き方の検査（semgrep、ルールは scripts/semgrep-rules.yml）"
semgrep scan --quiet --error --metrics=off --config scripts/semgrep-rules.yml app || fail=1

echo "== 3/3 テスト（pytest）"
if [ -d app/tests ]; then
  (cd app && python3 -m pytest -q) || fail=1
else
  echo "app/tests がありません。docs/testing.md に沿ってテストを書いてください"; fail=1
fi

# 配置の決まり（AGENTS.md）。app/Dockerfile を置いた第6コマから確かめます
if [ -f app/Dockerfile ]; then
  echo "== 配置の決まり（AGENTS.md の「配置の決まり」。app/Dockerfile があるときだけ）"
  python3 - <<'PY' || fail=1
import os, shutil, sys, tempfile, importlib, json
ng = []
if not os.path.isfile("app/app.py"):
    ng.append("app/app.py がありません。Flask のアプリは app/app.py に置いてください")
if not os.path.isfile("app/requirements.txt") or "flask" not in open("app/requirements.txt", encoding="utf-8").read().lower():
    ng.append("app/requirements.txt に Flask が書かれていません")
if not ng:
    work = tempfile.mkdtemp()
    shutil.copytree("app", os.path.join(work, "app"))
    os.chdir(os.path.join(work, "app")); sys.path.insert(0, os.getcwd())
    os.environ.update(APP_VERSION="check-1234", SECRET_KEY="dummy-for-check")
    try:
        mod = importlib.import_module("app")
        app = getattr(mod, "app", None)
        if app is None or not hasattr(app, "test_client"):
            ng.append("app/app.py の中に、Flask のアプリが変数 app として置かれていません")
        else:
            r = app.test_client().get("/ping")
            if r.status_code != 200:
                ng.append(f"/ping がログインなしで 200 を返しません（{r.status_code} が返りました）")
            else:
                try:
                    body = json.loads(r.get_data(as_text=True))
                except ValueError:
                    body = {}
                if body.get("version") != "check-1234":
                    ng.append("/ping の version が、環境変数 APP_VERSION の値になっていません")
    except Exception as e:
        ng.append(f"app/app.py を読み込めません（{type(e).__name__}: {e}）。部品が入っているか、外部のサービスにつないでいないかを確かめてください")
if ng:
    for m in ng: print("  NG:", m)
    sys.exit(1)
print("  配置の決まりを満たしています")
PY
  if ! grep -rqs "SECRET_KEY" --include=*.py app; then
    echo "  NG: 鍵を環境変数 SECRET_KEY から読む処理が見つかりません"; fail=1
  fi
  if ! grep -q 'app:app' app/Dockerfile || ! grep -q '0.0.0.0:8080' app/Dockerfile; then
    echo "  NG: app/Dockerfile が、ひな形から変わっています（exercises/06-cd/templates/Dockerfile に戻してください）"; fail=1
  fi
fi

if [ "$fail" -ne 0 ]; then echo "検査に失敗した項目があります"; exit 1; fi
echo "すべての検査を通りました"
