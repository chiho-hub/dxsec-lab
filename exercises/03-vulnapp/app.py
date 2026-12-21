"""設備点検記録アプリ。ダミーデータを使うローカル演習専用。"""
import secrets
from werkzeug.security import check_password_hash, generate_password_hash
import os
import sqlite3
import sys
from pathlib import Path

from flask import Flask, g, jsonify, redirect, render_template, request, session, url_for

BASE = Path(__file__).parent
DB = BASE / "inspection.db"

app = Flask(__name__)
app.secret_key = os.environ.get("SECRET_KEY") or secrets.token_hex(32)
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


def password_hash(username):
    # 既存の点検記録を初期化せず、初回ログイン時にテーブルを追加する。
    db().execute("""
        CREATE TABLE IF NOT EXISTS passwords (
            username TEXT PRIMARY KEY, hash TEXT NOT NULL
        )
    """)
    row = db().execute(
        "SELECT hash FROM passwords WHERE username = ?", (username,)
    ).fetchone()
    return row["hash"] if row else None


@app.before_request
def require_login():
    if request.endpoint in (None, "static", "login", "logout"):
        return
    if session.get("user") in USERS:
        return
    pending = session.get("pending") in USERS
    if request.path.startswith("/api/"):
        if pending:
            return jsonify(error="password reset required"), 403
        return jsonify(error="login required"), 401
    if not pending:
        return redirect(url_for("login"))
    if request.endpoint != "reset_password":
        return redirect(url_for("reset_password"))


@app.after_request
def prevent_cached_records(response):
    if request.endpoint != "static":
        response.cache_control.no_store = True
    return response


@app.route("/")
def index():
    return render_template("list.html", user=session["user"], name=USERS[session["user"]][1])


def start_session(username):
    session.clear()
    session["user"] = username
    return redirect(url_for("index"))


@app.route("/login", methods=["GET", "POST"])
def login():
    error = None
    if request.method == "POST":
        u = request.form.get("username", "")
        p = request.form.get("password", "")
        if u in USERS:
            stored = password_hash(u)
            if stored and check_password_hash(stored, p):
                return start_session(u)
            if stored is None and USERS[u][0] == p:
                session.clear()
                session["pending"] = u
                session["csrf"] = secrets.token_hex(32)
                return redirect(url_for("reset_password"))
        error = "利用者名かパスワードが違います"
    return render_template("login.html", error=error)


@app.route("/reset-password", methods=["GET", "POST"])
def reset_password():
    if "pending" not in session:
        return redirect(url_for("index"))
    u = session["pending"]
    error = None
    if request.method == "POST":
        if request.form.get("csrf") != session["csrf"]:
            return "再設定画面を開き直してください", 400
        p = request.form.get("password", "")
        if not 15 <= len(p.strip()) <= 128 or len(p) > 128:
            error = "前後の空白を除いて15文字以上、全体で128文字以内にしてください。"
        elif (u in p.casefold() or len(set(p.casefold())) < 6
              or any(word in p.casefold() for word in ("password", "123456", "qwerty"))):
            error = "利用者名、単純な繰り返し、よく使われる文字列は避けてください。"
        elif p != request.form.get("confirm"):
            error = "確認用のパスワードが一致しません。"
        else:
            # 別のブラウザで再設定済みの場合は上書きしない。
            result = db().execute(
                "INSERT OR IGNORE INTO passwords (username, hash) VALUES (?, ?)",
                (u, generate_password_hash(p)),
            )
            db().commit()
            if result.rowcount == 1:
                return start_session(u)
            session.clear()
            return redirect(url_for("login"))
    return render_template("reset.html", error=error)


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))


@app.route("/api/records")
def api_records():
    rows = db().execute("SELECT * FROM records WHERE owner = ? ORDER BY id", (session["user"],)).fetchall()
    return jsonify([dict(r) for r in rows])


@app.route("/api/records", methods=["POST"])
def api_create():
    f = request.get_json(force=True)
    db().execute(
        "INSERT INTO records (owner, equipment, date, result, note) VALUES (?, ?, ?, ?, ?)",
        (session["user"], f["equipment"], f["date"], f["result"], f.get("note", "")),
    )
    db().commit()
    return jsonify({"ok": True}), 201


@app.route("/records/<int:rid>")
def detail(rid):
    r = db().execute("SELECT * FROM records WHERE id = ? AND owner = ?", (rid, session["user"])).fetchone()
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
