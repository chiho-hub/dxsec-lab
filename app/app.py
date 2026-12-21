import os
import secrets
import smtplib
import sqlite3
import ssl
from datetime import date
from email.message import EmailMessage
from io import BytesIO
from pathlib import Path

from flask import (Flask, abort, flash, g, jsonify, redirect, render_template,
                   request, send_file, session, url_for)
from PIL import Image, ImageOps
from werkzeug.security import check_password_hash, generate_password_hash

os.environ.setdefault("SECRET_KEY", secrets.token_hex(32))
app = Flask(__name__, static_folder=None)
app.config.update(
    SECRET_KEY=os.environ["SECRET_KEY"],
    DATABASE=Path(__file__).with_name("records.db"),
    MAX_CONTENT_LENGTH=3 * 1024 * 1024,
    SESSION_COOKIE_SAMESITE="Lax",
)
USERS = ("admin", "worker1", "worker2")
RESULTS = ("正常", "要注意", "異常")


def credentials():
    hashes = {}
    for name in USERS:
        value = os.getenv(name.upper() + "_PASSWORD")
        if not value:
            if __name__ != "__main__" or not os.isatty(1):
                raise RuntimeError(f"{name.upper()}_PASSWORD を設定してください")
            value = secrets.token_urlsafe(12)
            print(f"{name} の今回のパスワード  {value}")
        hashes[name] = generate_password_hash(value)
    return hashes


def db():
    if "db" not in g:
        g.db = sqlite3.connect(app.config["DATABASE"])
        g.db.row_factory = sqlite3.Row
        g.db.execute("""CREATE TABLE IF NOT EXISTS records (
            id INTEGER PRIMARY KEY AUTOINCREMENT, owner TEXT NOT NULL,
            equipment TEXT NOT NULL, inspected TEXT NOT NULL, result TEXT NOT NULL,
            notes TEXT NOT NULL, photo BLOB, notification TEXT)""")
    return g.db


@app.teardown_appcontext
def close_db(error):
    if "db" in g:
        g.db.close()


@app.before_request
def authorize():
    if request.endpoint is None:
        return
    g.user = session.get("user")
    g.admin = g.user == "admin"
    if request.endpoint != "login":
        if g.user not in USERS:
            return redirect(url_for("login"))
        if request.endpoint in ("delete", "admin") and not g.admin:
            abort(403)
        if request.endpoint in ("create", "edit") and g.admin:
            abort(403)
        if "rid" in request.view_args:
            g.record = db().execute("SELECT * FROM records WHERE id=?",
                                    (request.view_args["rid"],)).fetchone()
            if not g.record:
                abort(404)
            if not g.admin and g.record["owner"] != g.user:
                abort(403)
    if request.method == "POST":
        if not session.get("csrf") or request.form.get("csrf") != session["csrf"]:
            abort(403)
    if "csrf" not in session:
        session["csrf"] = secrets.token_urlsafe(32)


@app.after_request
def protect(response):
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Content-Security-Policy"] = (
        "default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; "
        "form-action 'self'; base-uri 'none'; frame-ancestors 'none'")
    return response


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        name = request.form.get("username", "")
        hashes = app.config.get("ACCOUNTS") or credentials()
        if check_password_hash(hashes.get(name, hashes["admin"]),
                               request.form.get("password", "")) and name in hashes:
            session.clear()
            session["user"] = name
            return redirect("/")
        flash("ユーザー名またはパスワードが違います。")
    return render_template("page.html", page="login")


@app.post("/logout")
def logout():
    session.clear()
    return redirect("/login")


@app.get("/admin")
def admin():
    return index()


@app.get("/")
@app.get("/api/records")
def index():
    q = request.args.get("q", "").strip()
    rows = db().execute("""SELECT id,owner,equipment,inspected,result,notes,
        photo IS NOT NULL AS has_photo,notification FROM records
        WHERE (? OR owner=?) AND instr(lower(equipment),lower(?))>0
        ORDER BY inspected DESC,id DESC""", (g.admin, g.user, q)).fetchall()
    if request.path == "/api/records":
        return jsonify([dict(row) for row in rows])
    return render_template("page.html", page="list", rows=rows, q=q)


@app.get("/records/<int:rid>")
def detail(rid):
    return render_template("page.html", page="detail", r=g.record)


@app.get("/records/<int:rid>/photo")
def photo(rid):
    if not g.record["photo"]:
        abort(404)
    return send_file(BytesIO(g.record["photo"]), mimetype="image/jpeg",
                     download_name=f"inspection-{rid}.jpg")


@app.post("/records/<int:rid>/delete")
def delete(rid):
    with db():
        db().execute("DELETE FROM records WHERE id=?", (rid,))
    flash("記録を削除しました。")
    return redirect("/")


def jpeg(upload):
    formats = {".jpg": "JPEG", ".jpeg": "JPEG", ".png": "PNG", ".webp": "WEBP"}
    fmt = formats.get(Path(upload.filename).suffix.lower())
    data = upload.read(2097153)
    if not fmt or len(data) > 2097152:
        abort(400, "2MB以下のJPEG・PNG・WebPを選んでください。")
    try:
        with Image.open(BytesIO(data), formats=[fmt]) as image:
            if image.width * image.height > 25000000:
                abort(400, "写真は2500万画素以内にしてください。")
            image.thumbnail((1600, 1600))
            output = BytesIO()
            ImageOps.exif_transpose(image).convert("RGB").save(output, "JPEG", quality=88)
            return output.getvalue()
    except (OSError, SyntaxError, ValueError, Image.DecompressionBombError):
        abort(400, "画像が壊れているか、拡張子と内容が一致しません。")


def notify(rid, equipment, inspected, notes):
    host = os.getenv("SMTP_HOST")
    recipient = os.getenv("ADMIN_EMAIL")
    sender = os.getenv("SMTP_FROM")
    if not all((host, recipient, sender)):
        return "メール未送信（SMTP未設定）"
    try:
        msg = EmailMessage()
        msg["From"], msg["To"] = sender, recipient
        msg["Subject"] = f"【異常】設備点検 #{rid} {equipment}"
        msg.set_content(f"{inspected}　{equipment}　担当 {g.user}\n{notes}")
        with smtplib.SMTP_SSL(host, int(os.getenv("SMTP_PORT", "465")),
                              timeout=5, context=ssl.create_default_context()) as smtp:
            if os.getenv("SMTP_USER"):
                smtp.login(os.environ["SMTP_USER"], os.environ["SMTP_PASSWORD"])
            smtp.send_message(msg)
        return "メール送信済み"
    except (OSError, ValueError, KeyError, smtplib.SMTPException):
        return "メール送信失敗"


@app.route("/records/new", methods=["GET", "POST"])
def create():
    return edit(None)


@app.route("/records/<int:rid>/edit", methods=["GET", "POST"])
def edit(rid):
    old = g.get("record")
    if request.method == "GET":
        return render_template("page.html", page="form", results=RESULTS,
                               r=old or {"inspected": date.today().isoformat()})
    equipment, inspected, result, notes = (
        request.form.get(key, "").strip() for key in ("equipment", "inspected", "result", "notes"))
    if (not equipment or len(equipment) > 100 or len(notes) > 5000
            or result not in RESULTS or "\n" in equipment or "\r" in equipment):
        abort(400, "設備名・結果・所見を確認してください。")
    try:
        inspected = date.fromisoformat(inspected).isoformat()
    except ValueError:
        abort(400, "点検日が正しくありません。")
    upload = request.files.get("photo")
    data = jpeg(upload) if upload else (old["photo"] if old else None)
    state = "メール送信待ち" if result == "異常" else None
    values = (equipment, inspected, result, notes, data, state)
    with db():
        if old:
            db().execute("""UPDATE records SET equipment=?, inspected=?, result=?,
                notes=?, photo=?, notification=? WHERE id=? AND owner=?""",
                         (*values, rid, g.user))
        else:
            rid = db().execute("""INSERT INTO records
                (equipment,inspected,result,notes,photo,notification,owner)
                VALUES (?,?,?,?,?,?,?)""", (*values, g.user)).lastrowid
    if state:
        state = notify(rid, equipment, inspected, notes)
        with db():
            db().execute("UPDATE records SET notification=? WHERE id=? AND result='異常'",
                         (state, rid))
    flash("点検記録を保存しました。")
    return redirect(url_for("detail", rid=rid))


if __name__ == "__main__":
    app.config["ACCOUNTS"] = credentials()
    app.run(host="127.0.0.1", port=8080, debug=False)
