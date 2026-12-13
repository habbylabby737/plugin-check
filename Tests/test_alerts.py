import copy
from pathlib import Path as P
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(P(__file__).resolve().parents[1] / "Services"))
import catalog as c
from fixtures import example


class Checks(unittest.TestCase):
    def setUp(self):
        self.seed = example()
        self.rows = copy.deepcopy(self.seed["rows"])
        self.cap = next(i for i, x in self.rows.items() if x["slug"] == "capture")
        self.skill = next(i for i, x in self.rows.items() if x["slug"] == "sales")
        self.key = self.seed["key"]

    def stage(self, prior, full=True):
        rows = self.rows if full else {k: v for k, v in self.rows.items() if v["installed"]}
        result = c.reconcile(rows, prior, full, self.seed["catalogSize"], c.now())
        events = c.update_alerts(prior, result, "watch")
        return result, {e["id"]: e["kind"] for e in events}

    def test_empty_first_account(self):
        result, events = self.stage(None)
        self.assertEqual(events, {})
        self.assertFalse(result["needsFull"])

    def test_quick_omission_gets_confirmed_then_no_repeats(self):
        self.rows[self.cap].update(installed=False, enabled=False, state="Available")
        q, ev = self.stage(self.seed, False)
        self.assertEqual(ev, {})
        self.assertTrue(q["needsFull"])
        s, ev = self.stage(q)
        self.assertEqual(ev, {self.cap: "missing"})
        for full in (False, True, True):
            s, ev = self.stage(s, full)
            self.assertEqual(ev, {})
            self.assertEqual(s["unread"], {self.cap: "missing"})
        reviewed = copy.deepcopy(s)
        self.assertEqual(c.update_alerts(s, reviewed, "seen"), [])
        self.assertEqual(reviewed["unread"], {})
        self.assertEqual(self.stage(reviewed)[1], {})
        self.rows[self.cap].update(installed=True, enabled=True, state="Installed")
        back, ev = self.stage(s, False)
        self.assertFalse(back["unread"])
        self.rows[self.cap].update(installed=False, enabled=False, state="Available")
        self.assertEqual(self.stage(back)[1], {self.cap: "missing"})

    def test_recovery_before_confirmation(self):
        original = self.rows.pop(self.cap)
        q, events = self.stage(self.seed, False)
        self.assertFalse(events)
        self.rows[self.cap] = original
        self.assertEqual(self.stage(q)[1], {})

    def test_new_from_quick_also_requires_full(self):
        self.rows["added"] = dict(self.rows[self.cap], id="added", slug="sample", name="Sample")
        q, events = self.stage(self.seed, False)
        self.assertTrue(q["needsFull"])
        self.assertFalse(events)
        s, events = self.stage(q)
        self.assertEqual(events, {"added": "new"})
        self.assertEqual(self.stage(s)[1], {})

    def test_true_removal_and_delisting(self):
        self.rows.pop(self.cap)
        s, events = self.stage(self.seed)
        self.assertEqual(events, {self.cap: "unlisted"})
        self.assertFalse(self.stage(s)[1])
        self.rows[self.cap] = self.seed["rows"][self.cap]
        r, events = self.stage(s)
        self.assertFalse(events)
        self.assertFalse(r["unread"])

    def test_admin_disabled_is_not_a_removal(self):
        self.rows[self.cap].update(enabled=False, state="Disabled")
        self.assertEqual(self.stage(self.seed)[1], {})

    def test_added_to_existing_not_a_new_release(self):
        self.rows[self.skill].update(installed=True, enabled=True, state="Installed")
        s, events = self.stage(self.seed, False)
        self.assertFalse(events)
        self.assertFalse(s["needsFull"])
        self.assertIn(self.skill, s["baseline"]["installed"])

    def test_first_account_different_plan_does_not_alert_on_second(self):
        self.rows.pop(self.cap)
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        directory = P(tmp.name)
        c.store(directory / "accounts.json", {self.key: self.seed})
        with (
            patch.object(c, "Codex") as stub,
            patch.object(c, "fetch") as fetch,
            patch.object(c, "install") as install,
        ):
            stub.return_value.__enter__.return_value.account.return_value = (
                "second-account",
                "sample@example.com",
                "w",
            )
            fetch.return_value = c.reconcile(self.rows, None, True, 22000, c.now())
            r = c.run("watch", {"key": self.key}, directory)
            self.assertTrue(fetch.call_args.args[-1])
            self.assertTrue(r["switched"])
            self.assertEqual(r["events"], [])
            stub.return_value.__enter__.return_value.account.return_value = (
                self.key,
                "first@example.com",
                "w",
            )
            fetch.return_value = c.reconcile(self.rows, self.seed, True, 22000, c.now())
            r = c.run("watch", {"key": "second-account"}, directory)
            self.assertTrue(fetch.call_args.args[-1])
            self.assertEqual(r["events"][0]["kind"], "unlisted")
            install.assert_not_called()
            self.assertNotIn("@example.com", (directory / "accounts.json").read_text())

    def test_changed_during_scan_is_discarded(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(c, "Codex") as stub,
            patch.object(c, "fetch", return_value=self.seed),
        ):
            stub.return_value.__enter__.return_value.account.side_effect = [
                (self.key, "", ""),
                (self.key, "", ""),
                ("new", "", ""),
            ]
            with self.assertRaises(c.Problem):
                c.run("watch", {"key": self.key}, P(tmp))
            self.assertFalse((P(tmp) / "accounts.json").exists())

    def test_unchanged_account_daily_full(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(c, "Codex") as stub,
            patch.object(c, "fetch", return_value=self.seed) as fetch,
        ):
            stub.return_value.__enter__.return_value.account.return_value = (self.key, "", "")
            c.store(P(tmp) / "accounts.json", {self.key: self.seed})
            for elapsed, full in [(10, False), (86400, True)]:
                with patch.object(c, "now", return_value=self.seed["fullAt"] + elapsed):
                    c.run("watch", {"key": self.key}, P(tmp))
                    self.assertEqual(fetch.call_args.args[-1], full)


if __name__ == "__main__":
    unittest.main()
