import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import app


class RecordTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        database = patch.object(app, "DB", Path(tmp.name) / "test.db")
        database.start()
        self.addCleanup(database.stop)
        app.init_db()
        self.client = app.app.test_client()

    def login(self, password):
        return self.client.post("/login", data=dict(username="tanaka", password=password))

    def reset(self, password, confirm=None):
        with self.client.session_transaction() as session:
            token = session["csrf"]
        return self.client.post("/reset-password", data=dict(
            csrf=token, password=password, confirm=confirm or password
        ))

    def test_access(self):
        c = self.client
        for method in (c.get, c.post):
            self.assertEqual(method("/api/records").status_code, 401)
        self.assertEqual(self.login("tanaka123").location, "/reset-password")
        self.assertEqual(c.get("/reset-password").status_code, 200)
        self.assertEqual(c.get("/records/1").location, "/reset-password")
        for method in (c.get, c.post):
            self.assertEqual(method("/api/records").status_code, 403)
        strong = "cherry maple river stone"
        for weak in ("short", "a"*20, "tanaka maple river stone"):
            self.assertEqual(self.reset(weak).status_code, 200)
        self.assertEqual(self.reset(strong, "wrong").status_code, 200)
        self.assertEqual(self.reset(strong).location, "/")
        self.assertEqual(c.get("/records/1").status_code, 200)
        self.assertEqual(c.get("/records/6").status_code, 404)
        self.assertEqual(c.get("/records/6").data, c.get("/records/999").data)
        self.assertEqual([r["id"] for r in c.get("/api/records").json], [1, 2])
        c.get("/logout")
        self.assertEqual(self.login("tanaka123").status_code, 200)
        self.assertEqual(c.get("/api/records").status_code, 401)
        self.assertEqual(self.login(strong).location, "/")
