import sqlite3
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "runtime" / "pompnet"))
import settings


class SubscriptionUrlMigrationTests(unittest.TestCase):
    def make_db(self, values):
        conn = sqlite3.connect(":memory:")
        conn.execute("CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
        conn.executemany("INSERT INTO settings(key, value) VALUES (?, ?)", values.items())
        return conn

    def value(self, conn, key):
        row = conn.execute("SELECT value FROM settings WHERE key=?", (key,)).fetchone()
        return row[0] if row else None

    def test_managed_subscription_url_tracks_railway_domain_change(self):
        conn = self.make_db({
            "webBasePath": "/private-panel/",
            "subPath": "/premium-feed/",
            "subURI": "https://old-railway.example/premium-feed/",
        })
        try:
            settings.ensure(conn, "/private-panel/", "new-railway.example", "old-railway.example")
            self.assertEqual(self.value(conn, "subURI"), "https://new-railway.example/premium-feed/")
            self.assertEqual(self.value(conn, "webBasePath"), "/private-panel/")
            self.assertEqual(self.value(conn, "subPath"), "/premium-feed/")
        finally:
            conn.close()

    def test_custom_administrator_subscription_url_is_not_overwritten(self):
        custom = "https://my-custom-host.example/my-feed/"
        conn = self.make_db({
            "webBasePath": "/private-panel/",
            "subPath": "/premium-feed/",
            "subURI": custom,
        })
        try:
            settings.ensure(conn, "/private-panel/", "new-railway.example", "old-railway.example")
            self.assertEqual(self.value(conn, "subURI"), custom)
        finally:
            conn.close()


if __name__ == "__main__":
    unittest.main()
