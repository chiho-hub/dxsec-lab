from io import BytesIO
import secrets
from unittest.mock import patch

from PIL import Image
import pytest
import app

DATA = dict(equipment="冷却ポンプ", inspected="2026-12-20", result="正常", notes="確認")


def post(client, path, **data):
    with client.session_transaction() as session:
        data["csrf"] = session["csrf"]
    return client.post(path, data=data)


@pytest.fixture
def clients(tmp_path, monkeypatch):
    values = {name: secrets.token_urlsafe() for name in app.USERS}
    for name, value in values.items():
        monkeypatch.setenv(name.upper() + "_PASSWORD", value)
    monkeypatch.setitem(app.app.config, "DATABASE", tmp_path / "test.db")
    monkeypatch.setitem(app.app.config, "ACCOUNTS", app.credentials())
    result = []
    for name, value in values.items():
        client = app.app.test_client()
        client.get("/login")
        assert post(client, "/login", username=name, password=value).status_code == 302
        assert client.get("/").status_code == 200
        result.append(client)
    return result


def picture(fmt="PNG"):
    stream = BytesIO()
    Image.new("RGB", (1800, 900)).save(stream, fmt)
    stream.seek(0)
    return stream


def test_permissions(clients):
    admin, owner, other = clients
    assert owner.get("/records/new").status_code == 200
    assert post(owner, "/records/new", **DATA, photo=(picture(), "x.png")).status_code == 302
    anon = app.app.test_client()
    for path in ("/api/records", "/records/1/photo", "/records/1", "/"):
        assert anon.get(path).status_code == 302
    for path in ("/records/1", "/records/1/edit", "/records/1/photo", "/admin"):
        assert other.get(path).status_code == 403
    assert post(other, "/records/1/edit", **DATA).status_code == 403
    assert post(owner, "/records/1/delete").status_code == 403
    assert admin.post("/records/1/delete").status_code == 403
    assert other.get("/api/records").json == []
    assert owner.get("/api/records?q=冷却").json[0]["equipment"] == DATA["equipment"]
    assert owner.get("/api/records?q=%25").json == []
    assert owner.get("/records/1/edit").status_code == 200
    assert post(owner, "/records/1/edit", **dict(DATA, result="要注意")).status_code == 302
    assert admin.get("/api/records").json[0]["result"] == "要注意"
    assert admin.get("/admin").status_code == 200
    assert admin.get("/records/1").status_code == 200
    photo = admin.get("/records/1/photo")
    assert "inspection-1.jpg" in photo.headers["Content-Disposition"]
    image = Image.open(BytesIO(photo.data))
    assert (image.format, image.size) == ("JPEG", (1600, 800))
    assert post(admin, "/records/1/delete").status_code == 302
    assert owner.get("/records/1").status_code == 404


def test_uploads(clients):
    owner = clients[1]
    for file in [(picture(), "x.txt"), (picture(), "x.jpg"),
                 (BytesIO(b"bad"), "x.png"), (BytesIO(bytes(2097153)), "x.png")]:
        assert post(owner, "/records/new", **DATA, photo=file).status_code == 400
    for fmt in ("WEBP", "JPEG"):
        assert post(owner, "/records/new", **DATA, photo=(picture(fmt), "x."+fmt)).status_code == 302


def test_mail(clients, monkeypatch):
    admin, owner, _ = clients
    monkeypatch.setenv("SMTP_HOST", "smtp.example.org")
    monkeypatch.setenv("SMTP_FROM", "sender@example.org")
    monkeypatch.setenv("ADMIN_EMAIL", "admin@example.org")
    monkeypatch.delenv("SMTP_USER", raising=False)
    with patch("app.smtplib.SMTP_SSL") as smtp:
        post(owner, "/records/new", **DATA)
        smtp.assert_not_called()
        abnormal = dict(DATA, result="異常")
        post(owner, "/records/1/edit", **abnormal)
        send = smtp.return_value.__enter__.return_value.send_message
        send.assert_called_once()
        msg = send.call_args.args[0]
        assert msg["To"] == "admin@example.org" and "冷却ポンプ" in msg.get_content()
        smtp.side_effect = OSError()
        post(owner, "/records/new", **abnormal)
        assert admin.get("/api/records").json[0]["notification"] == "メール送信失敗"
