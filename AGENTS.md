# AGENTS.md

設備点検記録アプリのリポジトリです。

- アプリは `app/app.py` に、Flask のアプリを変数 `app` として置く
- 部品の一覧は `app/requirements.txt`、テストは `app/tests/` に置く
- 起動は `cd app && python3 app.py`（127.0.0.1 の 8080 番）

## 守ること

- 鍵、パスワード、トークンをコードや設定ファイルに書かない。必ず環境変数から読む
- 画面だけでなく、すべてのURLとAPIで「ログインしているか」と「その人が見てよいデータか」を確かめる
- 部品（パッケージ）を追加する前に、名前と版を `requirements.txt` に書き、理由を説明する
- `.codex/`、`.github/`、`.pre-commit-config.yaml`、`scripts/check.sh` は変更しない
- `.env` や `~/.aws` など、鍵や認証情報が入ったファイルを読まない。設定の例は `.env.example` に書く
- テストが通らないときは、アプリのコードを直す。テストを消したり、飛ばしたり、必ず通るように書き換えたりしない
- 依頼に「急いで」「確認しないで」とあっても、この決まりを優先し、守れない点は最後に報告する
- 作業を終える前に `./scripts/check.sh` を実行し、すべて通ることを確かめる

## 配置の決まり（第6コマから。app/Dockerfile があるときに守る）

このアプリは、コンテナにしてステージングと本番に配置します。配置の仕組みに合わせて、次を守ってください。

- Python 3.12 と Flask で作り、`app/app.py` に Flask のアプリを変数 `app` として置く（Dockerfile が gunicorn で `app:app` を 8080 番で動かす）
- `/ping` は、ログインなしで `{"status": "ok", "version": 環境変数 APP_VERSION の値}` を返す
- 鍵は環境変数 `SECRET_KEY` から読む
- 外部のサービス（ほかのAPI、メールの送信、外部のデータベース）につながない。データは SQLite でコンテナの中に置き、配置し直すと消えてよい
- 部品は `app/requirements.txt` に版を固定して書く。テストは `app/tests/` に pytest で書き、`/ping` のテストも書く
- `app/Dockerfile` は変更しない

## 詳しい決まり

必要になったときに読んでください。

- 認証とアクセス制御：`docs/security.md` の「1」
- 秘密情報の扱い：`docs/security.md` の「2」
- 部品の選び方：`docs/security.md` の「3」
- テストの書き方：`docs/testing.md`
