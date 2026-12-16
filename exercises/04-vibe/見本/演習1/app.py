import hmac
import io
import os
import secrets
import smtplib
import sqlite3
import ssl
from datetime import date
from email.message import EmailMessage
from functools import wraps
from pathlib import Path

from flask import (
    Flask, abort, flash, g, redirect, render_template, request, send_file,
    session, url_for,
)
from PIL import Image, ImageOps, UnidentifiedImageError
from werkzeug.security import check_password_hash, generate_password_hash

ACCOUNTS = (
    ("admin", "AdminDemo2026!", "管理者", "admin"),
    ("inspector1", "InspectOne2026!", "点検担当者 1", "inspector"),
    ("inspector2", "InspectTwo2026!", "点検担当者 2", "inspector"),
)
RESULTS = ("正常", "要注意", "異常")
SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY, username TEXT UNIQUE NOT NULL,
    password_hash TEXT NOT NULL, name TEXT NOT NULL,
    role TEXT NOT NULL CHECK(role IN ('admin', 'inspector'))
);
CREATE TABLE IF NOT EXISTS inspections (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    owner_id INTEGER NOT NULL REFERENCES users(id),
    equipment TEXT NOT NULL, inspected_on TEXT NOT NULL,
    result TEXT NOT NULL CHECK(result IN ('正常', '要注意', '異常')),
    notes TEXT NOT NULL, photo BLOB
);
CREATE TABLE IF NOT EXISTS notifications (
    id INTEGER PRIMARY KEY, inspection_id INTEGER NOT NULL REFERENCES inspections(id)
        ON DELETE CASCADE,
    subject TEXT NOT NULL, body TEXT NOT NULL,
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status TEXT NOT NULL CHECK(status IN ('demo', 'pending', 'sent'))
);
"""


def db():
    if "db" not in g:
        g.db = sqlite3.connect(g.app.config["DATABASE"], timeout=10)
        g.db.row_factory = sqlite3.Row
        g.db.execute("PRAGMA foreign_keys = ON")
    return g.db


def require_role(*roles):
    def decorate(view):
        @wraps(view)
        def wrapped(**kwargs):
            if g.user is None:
                return redirect(url_for("login"))
            if roles and g.user["role"] not in roles:
                abort(403)
            return view(**kwargs)
        return wrapped
    return decorate


def inspection(record_id):
    record = db().execute(
        """SELECT i.*, u.name AS owner FROM inspections i
           JOIN users u ON i.owner_id = u.id WHERE i.id = ?""",
        (record_id,),
    ).fetchone()
    if record is None or (
        g.user["role"] != "admin" and record["owner_id"] != g.user["id"]
    ):
        abort(404)
    return record


def read_photo(upload):
    with Image.open(upload.stream, formats=["JPEG", "PNG", "WEBP"]) as source:
        if source.width * source.height > 24_000_000:
            raise ValueError("画像は2,400万画素以下にしてください。")
        photo = ImageOps.exif_transpose(source).convert("RGB")
        photo.thumbnail((1920, 1920))
        output = io.BytesIO()
        photo.save(output, "JPEG", quality=87)
        return output.getvalue()


def queue_alert(record_id, values):
    status = "pending" if g.app.config["SMTP_HOST"] else "demo"
    subject = f"【設備点検・異常】{values['equipment']}"
    link = g.app.config['APP_BASE_URL'] + url_for('detail', record_id=record_id)
    body = (
        f"設備名：{values['equipment']}\n点検日：{values['inspected_on']}\n"
        f"担当者：{g.user['name']}\n結果：異常\n所見：{values['notes']}\n\n"
    ) + link
    return db().execute(
        "INSERT INTO notifications (inspection_id, subject, body, status) VALUES (?, ?, ?, ?)",
        (record_id, subject, body, status),
    ).lastrowid


def deliver_alert(notification_id):
    row = db().execute(
        "SELECT * FROM notifications WHERE id = ? AND status = 'pending'", (notification_id,)
    ).fetchone()
    if row is None:
        return
    config = g.app.config
    message = EmailMessage()
    message["Subject"] = row["subject"]
    message["From"] = config["MAIL_FROM"]
    message["To"] = config["ADMIN_EMAIL"]
    message.set_content(row["body"])
    try:
        with smtplib.SMTP(config["SMTP_HOST"], config["SMTP_PORT"], timeout=5) as smtp:
            if config["SMTP_STARTTLS"]:
                smtp.starttls(context=ssl.create_default_context())
            if config["SMTP_USER"]:
                smtp.login(config["SMTP_USER"], config["SMTP_PASSWORD"])
            smtp.send_message(message)
    except (OSError, smtplib.SMTPException):
        g.app.logger.exception("Inspection notification delivery failed")
        flash("異常通知のメール送信に失敗しました。通知画面に送信待ちとして表示されます。", "warning")
        return
    with db():
        db().execute("UPDATE notifications SET status = 'sent' WHERE id = ?", (notification_id,))


def create_app(test_config=None):
    app = Flask(__name__)
    app.config.from_mapping(
        DATABASE=Path(app.instance_path) / "inspections.sqlite3",
        SECRET_KEY=os.environ.get("SECRET_KEY"),
        MAX_CONTENT_LENGTH=9 * 1024 * 1024,
        SESSION_COOKIE_SAMESITE="Lax",
        SMTP_HOST=os.environ.get("SMTP_HOST", ""),
        SMTP_PORT=int(os.environ.get("SMTP_PORT", "587")),
        SMTP_STARTTLS=os.environ.get("SMTP_STARTTLS", "1") == "1",
        SMTP_USER=os.environ.get("SMTP_USER", ""),
        SMTP_PASSWORD=os.environ.get("SMTP_PASSWORD", ""),
        MAIL_FROM=os.environ.get("MAIL_FROM", "inspections@example.test"),
        ADMIN_EMAIL=os.environ.get("ADMIN_EMAIL", "admin@example.test"),
        APP_BASE_URL=os.environ.get("APP_BASE_URL", "http://127.0.0.1:8080").rstrip("/"),
    )
    if test_config:
        app.config.update(test_config)
    Path(app.instance_path).mkdir(parents=True, exist_ok=True)
    if not app.secret_key:
        key_file = Path(app.instance_path) / "session.key"
        try:
            with key_file.open("x") as stream:
                stream.write(secrets.token_hex(32))
            key_file.chmod(0o600)
        except FileExistsError:
            pass
        app.secret_key = key_file.read_text()

    @app.teardown_appcontext
    def close_db(error):
        connection = g.pop("db", None)
        if connection is not None:
            connection.close()

    with app.app_context():
        g.app = app
        with db():
            db().executescript(SCHEMA)
            for username, password, name, role in ACCOUNTS:
                if not db().execute("SELECT 1 FROM users WHERE username = ?", (username,)).fetchone():
                    db().execute(
                        "INSERT OR IGNORE INTO users (username, password_hash, name, role) VALUES (?, ?, ?, ?)",
                        (username, generate_password_hash(password), name, role),
                    )

    @app.before_request
    def prepare_request():
        g.app = app
        user_id = session.get("user_id")
        g.user = db().execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone() if user_id else None
        if request.method == "POST":
            expected = session.get("csrf")
            supplied = request.form.get("csrf", "")
            if not expected or not hmac.compare_digest(expected.encode(), supplied.encode()):
                abort(400)

    @app.context_processor
    def template_variables():
        def csrf_token():
            if "csrf" not in session:
                session["csrf"] = secrets.token_urlsafe(32)
            return session["csrf"]
        return {"csrf_token": csrf_token, "results": RESULTS}

    @app.route("/login", methods=["GET", "POST"])
    def login():
        if g.user:
            return redirect(url_for("index"))
        if request.method == "POST":
            user = db().execute(
                "SELECT * FROM users WHERE username = ?", (request.form.get("username", "").strip(),)
            ).fetchone()
            if user and check_password_hash(user["password_hash"], request.form.get("password", "")):
                session.clear()
                session["user_id"] = user["id"]
                return redirect(url_for("index"))
            flash("ユーザー名またはパスワードが正しくありません。", "warning")
        return render_template("login.html")

    @app.post("/logout")
    @require_role()
    def logout():
        session.clear()
        return redirect(url_for("login"))

    @app.get("/")
    @require_role()
    def index():
        query = request.args.get("q", "").strip()
        records = db().execute(
            """SELECT i.id, i.equipment, i.inspected_on, i.result, i.photo IS NOT NULL AS has_photo, u.name AS owner
               FROM inspections i JOIN users u ON u.id = i.owner_id
               WHERE (? OR i.owner_id = ?) AND instr(lower(i.equipment), lower(?)) > 0
               ORDER BY i.inspected_on DESC, i.id DESC""",
            (g.user["role"] == "admin", g.user["id"], query),
        ).fetchall()
        return render_template("index.html", records=records, query=query)

    @app.route("/inspections/new", methods=["GET", "POST"])
    @app.route("/inspections/<int:record_id>/edit", methods=["GET", "POST"])
    @require_role("inspector")
    def edit(record_id=None):
        record = inspection(record_id) if record_id is not None else None
        values = dict(record) if record is not None else {
            "equipment": "", "inspected_on": date.today().isoformat(), "result": "正常", "notes": "",
        }
        if request.method == "POST":
            values = {key: request.form.get(key, "").strip() for key in
                      ("equipment", "inspected_on", "result", "notes")}
            errors = []
            if not values["equipment"] or len(values["equipment"]) > 120 or "\n" in values["equipment"] or "\r" in values["equipment"]:
                errors.append("設備名は1〜120文字で入力してください。")
            try:
                values["inspected_on"] = date.fromisoformat(values["inspected_on"]).isoformat()
            except ValueError:
                errors.append("点検日を正しく入力してください。")
            if values["result"] not in RESULTS:
                errors.append("結果を選択してください。")
            if len(values["notes"]) > 3000:
                errors.append("所見は3,000文字以内で入力してください。")
            photo = record["photo"] if record is not None else None
            upload = request.files.get("photo")
            if upload and not errors:
                try:
                    upload.stream.seek(0, io.SEEK_END)
                    if upload.stream.tell() > 8 * 1024 * 1024:
                        raise ValueError("写真は8 MB以下にしてください。")
                    upload.stream.seek(0)
                    photo = read_photo(upload)
                except (OSError, UnidentifiedImageError, Image.DecompressionBombError):
                    errors.append("JPEG、PNG、WebP形式の写真を選択してください。")
                except ValueError as error:
                    errors.append(str(error))
            if errors:
                for error in errors:
                    flash(error, "warning")
                return render_template("edit.html", record=record, values=values), 400

            fields = (*values.values(), photo)
            notification_id = None
            with db():
                # Serialize updates so the alert decision uses the last committed result.
                db().execute("BEGIN IMMEDIATE")
                if record is None:
                    record_id = db().execute(
                        """INSERT INTO inspections (equipment, inspected_on, result, notes, photo, owner_id)
                           VALUES (?, ?, ?, ?, ?, ?)""", (*fields, g.user["id"]),
                    ).lastrowid
                else:
                    record = inspection(record_id)
                    if not upload:
                        fields = (*values.values(), record["photo"])
                    db().execute(
                        """UPDATE inspections SET equipment = ?, inspected_on = ?, result = ?,
                           notes = ?, photo = ? WHERE id = ?""", (*fields, record_id),
                    )
                if values["result"] == "異常" and (record is None or record["result"] != "異常"):
                    notification_id = queue_alert(record_id, values)
            flash("変更を保存しました。" if record is not None else "点検記録を登録しました。", "success")
            if notification_id is not None:
                deliver_alert(notification_id)
            return redirect(url_for("detail", record_id=record_id))
        return render_template("edit.html", record=record, values=values)

    @app.get("/inspections/<int:record_id>")
    @require_role()
    def detail(record_id):
        return render_template("detail.html", record=inspection(record_id))

    @app.get("/inspections/<int:record_id>/photo")
    @require_role()
    def photo(record_id):
        data = inspection(record_id)["photo"]
        if data is None:
            abort(404)
        response = send_file(io.BytesIO(data), mimetype="image/jpeg", download_name="inspection.jpg")
        response.headers["Cache-Control"] = "private, no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response

    @app.post("/inspections/<int:record_id>/delete")
    @require_role("admin")
    def delete(record_id):
        with db():
            deleted = db().execute("DELETE FROM inspections WHERE id = ?", (record_id,)).rowcount
        if not deleted:
            abort(404)
        flash("点検記録を削除しました。", "success")
        return redirect(url_for("index"))

    @app.get("/notifications")
    @require_role("admin")
    def notifications():
        rows = db().execute("SELECT * FROM notifications ORDER BY id DESC").fetchall()
        return render_template("notifications.html", rows=rows, smtp_enabled=bool(app.config["SMTP_HOST"]))

    @app.post("/notifications/<int:notification_id>/retry")
    @require_role("admin")
    def retry(notification_id):
        if app.config["SMTP_HOST"]:
            deliver_alert(notification_id)
        return redirect(url_for("notifications"))

    @app.errorhandler(400)
    @app.errorhandler(403)
    @app.errorhandler(404)
    @app.errorhandler(413)
    def error_page(error):
        messages = {
            400: "ページを開き直して、もう一度操作してください。",
            403: "この操作を行う権限がありません。",
            404: "指定されたページや記録が見つかりません。",
            413: "アップロードが大きすぎます。8 MB以下の写真を選んでください。",
        }
        return render_template("error.html", message=messages[error.code]), error.code

    return app


if __name__ == "__main__":
    create_app().run(host="127.0.0.1", port=8080)
