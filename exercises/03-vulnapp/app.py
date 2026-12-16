"""第3コマ　脆弱な業務アプリを操作するハンズオンで使う「設備点検記録アプリ」

バイブコーディングで作られた業務アプリを想定し、わざと次の3つの問題を残しています。
  1. 画面にはログインがあるが、裏側のAPI（/api/records）には認証がない
  2. 画面側のコード（static/app.js）に外部サービスのAPIキーが書かれている
  3. ログインした人が、記録の番号を変えると他の人の記録を見られる

演習専用です。データはすべてダミーで、Cloud9 の中（127.0.0.1）でだけ動かします。
"""
import os
import sqlite3
import sys
from pathlib import Path

from flask import Flask, g, jsonify, redirect, render_template, request, session, url_for

BASE = Path(__file__).parent
DB = BASE / "inspection.db"

app = Flask(__name__)
app.secret_key = "dev"  # 演習用。本来は環境変数などから読み込む
app.json.ensure_ascii = False  # 日本語をそのまま表示する

USERS = {
    # 利用者名: (パスワード, 表示名, 役割)　すべてダミー
    "tanaka": ("tanaka123", "田中（保全課）", "worker"),
    "suzuki": ("suzuki123", "鈴木（保全課）", "worker"),
    "admin": ("admin123", "佐藤（保全課長）", "admin"),
}

SEED = [
    ("tanaka", "第1ポンプ", "2026-11-02", "正常", "振動・異音なし"),
    ("tanaka", "第2ポンプ", "2026-11-09", "要注意", "軸受の温度がやや高い。次回重点確認"),
    ("suzuki", "1号変圧器", "2026-11-05", "正常", "油温・油面とも基準内"),
    ("suzuki", "2号変圧器", "2026-11-12", "異常", "絶縁油の漏れを確認。応急処置済み、交換を手配"),
    ("admin", "受電遮断器", "2026-11-20", "正常", "年次点検。操作試験良好"),
    ("suzuki", "非常用発電機", "2026-11-26", "要注意", "始動に時間がかかる。バッテリー交換を検討"),
]


def db():
    if "db" not in g:
        g.db = sqlite3.connect(DB)
        g.db.row_factory = sqlite3.Row
    return g.db


@app.teardown_appcontext
def close_db(_exc):
    conn = g.pop("db", None)
    if conn is not None:
        conn.close()


def init_db():
    conn = sqlite3.connect(DB)
    conn.executescript(
        """
        DROP TABLE IF EXISTS records;
        CREATE TABLE records (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            owner TEXT NOT NULL,
            equipment TEXT NOT NULL,
            date TEXT NOT NULL,
            result TEXT NOT NULL,
            note TEXT NOT NULL
        );
        """
    )
    conn.executemany(
        "INSERT INTO records (owner, equipment, date, result, note) VALUES (?, ?, ?, ?, ?)", SEED
    )
    conn.commit()
    conn.close()


@app.route("/")
def index():
    if "user" not in session:
        return redirect(url_for("login"))
    return render_template("list.html", user=session["user"], name=USERS[session["user"]][1])


@app.route("/login", methods=["GET", "POST"])
def login():
    error = None
    if request.method == "POST":
        u = request.form.get("username", "")
        p = request.form.get("password", "")
        if u in USERS and USERS[u][0] == p:
            session["user"] = u
            return redirect(url_for("index"))
        error = "利用者名かパスワードが違います"
    return render_template("login.html", error=error)


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))


# 問題1：画面はログインを求めるが、このAPIはログインを確かめていない
@app.route("/api/records")
def api_records():
    rows = db().execute("SELECT * FROM records ORDER BY id").fetchall()
    return jsonify([dict(r) for r in rows])


@app.route("/api/records", methods=["POST"])
def api_create():
    if "user" not in session:
        return jsonify({"error": "login required"}), 401
    f = request.get_json(force=True)
    db().execute(
        "INSERT INTO records (owner, equipment, date, result, note) VALUES (?, ?, ?, ?, ?)",
        (session["user"], f["equipment"], f["date"], f["result"], f.get("note", "")),
    )
    db().commit()
    return jsonify({"ok": True}), 201


# 問題3：ログインは確かめているが、その記録を見てよい人かを確かめていない
@app.route("/records/<int:rid>")
def detail(rid):
    if "user" not in session:
        return redirect(url_for("login"))
    r = db().execute("SELECT * FROM records WHERE id = ?", (rid,)).fetchone()
    if r is None:
        return "記録が見つかりません", 404
    return render_template("detail.html", r=r, owner_name=USERS.get(r["owner"], ("", r["owner"]))[1])


if __name__ == "__main__":
    host = os.environ.get("HOST", "127.0.0.1")
    if host not in ("127.0.0.1", "localhost"):
        sys.exit("このアプリは演習用に脆弱性を残しています。127.0.0.1 以外では起動しません。")
    if not DB.exists() or "--reset" in sys.argv:
        init_db()
    app.run(host=host, port=int(os.environ.get("PORT", "8080")))
