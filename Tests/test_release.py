import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Services"))
import catalog as c
from fixtures import example


class ReleaseTests(unittest.TestCase):
    def test_fast_start_is_temporary(self):
        with (
            tempfile.TemporaryDirectory() as folder,
            patch.object(c, "Codex") as stub,
            patch.object(c, "marketrows") as market,
        ):
            stub.return_value.__enter__.return_value.account.return_value = (
                "sample-1",
                "a@example.com",
                "Company",
            )
            market.return_value = (
                {k: v for k, v in example()["rows"].items() if v["installed"]},
                5,
            )
            result = c.run("start", {}, Path(folder))
            self.assertTrue(result["active"]["preparing"])
            self.assertEqual(len(result["active"]["rows"]), 5)
            self.assertEqual(result["events"], [])
            self.assertFalse((Path(folder) / "accounts.json").exists())

    def test_first_scan_has_only_the_current_account(self):
        with (
            tempfile.TemporaryDirectory() as folder,
            patch.object(c, "Codex") as stub,
            patch.object(c, "fetch", return_value=example()) as fetch,
        ):
            stub.return_value.__enter__.return_value.account.return_value = (
                "example-key",
                "a@example.com",
                "Demo company",
            )
            r = c.run("watch", {}, Path(folder))
            self.assertEqual(r["other"], [])
            self.assertEqual(r["active"]["alias"], "Account 1")
            self.assertFalse(r["events"])
            self.assertFalse(r["switched"])
            self.assertEqual(fetch.call_args.args[1:], (None, True))
            payload = (Path(folder) / "accounts.json").read_text()
            self.assertEqual(list(json.loads(payload)), ["example-key"])
            self.assertNotIn("a@example.com", payload)
            self.assertNotIn("Demo company", payload)

    def test_history_only_confirms_missing_after_full(self):
        first = example()
        rows = dict(first["rows"])
        rows["demo-0"] = dict(
            rows["demo-0"], installed=False, enabled=False, state="Available", local=None
        )
        partial = c.reconcile(
            {k: r for k, r in rows.items() if r["installed"]}, first, False, 100, 3
        )
        events = c.update_alerts(first, partial, "quick")
        self.assertEqual(c.update_history(first, partial, events, "quick"), [])
        result = c.reconcile(rows, partial, True, 100, 5)
        events = c.update_alerts(partial, result, "full")
        result["history"] = c.update_history(partial, result, events, "full")
        self.assertEqual([e["kind"] for e in result["history"]], ["missing"])
        self.assertEqual(c.update_history(result, result, [], "seen"), result["history"])
        back = c.reconcile(first["rows"], result, True, 100, 7)
        events = c.update_alerts(result, back, "full")
        self.assertEqual(
            [e["kind"] for e in c.update_history(result, back, events, "full")],
            ["added", "missing"],
        )
        result["history"] *= 200
        self.assertEqual(len(c.update_history(result, back, events, "full")), 200)

    def test_detail_identity_and_version(self):
        row = example()["rows"]["demo-1"]
        response = Mock()
        q = {
            "remotePluginId": row["id"],
            "name": row["slug"],
            "version": "2.0",
            "interface": {"developerName": "OpenAI", "displayName": row["name"]},
            "availability": "AVAILABLE",
            "installPolicy": "AVAILABLE",
            "mustShowInstallationInterstitial": False,
        }
        response.rpc.return_value = {
            "plugin": {
                "summary": q,
                "marketplaceName": c.REMOTE,
                "shareUrl": "https://chatgpt.com/plugins/whatever?tracking=removed",
                "skills": ["demo"],
            }
        }
        d = c.details(response, row)
        self.assertEqual(d["detailVersion"], "2.0")
        self.assertFalse(c.simple(dict(row, detail=d)))
        self.assertEqual(d["link"], "https://chatgpt.com/plugins/whatever")
        with self.assertRaises(c.RPCError):
            c.details(response, row, True)
        q["version"] = "1.0"
        q["interface"]["displayName"] = "Other name"
        with self.assertRaises(c.RPCError):
            c.details(response, row, True)
        q["interface"]["displayName"] = row["name"]
        q["interface"]["developerName"] = "Other publisher"
        with self.assertRaises(c.RPCError):
            c.details(response, row)

    def test_empty_installed_market_requires_full_confirmation(self):
        first = example()
        rows, n = c.marketrows({"marketplaces": [{"name": c.REMOTE, "plugins": []}]}, False)
        view = c.reconcile(rows, first, False, n, 3)
        self.assertFalse(c.update_alerts(first, view, "quick"))
        self.assertTrue(view["needsFull"])
        self.assertTrue(view["baseline"]["installed"])

    def test_first_scan_can_use_remote_directory_alone(self):
        item = dict(
            name="test",
            remotePluginId="remote-only",
            installed=False,
            enabled=False,
            installPolicy="AVAILABLE",
            availability="AVAILABLE",
            interface={"developerName": "OpenAI"},
        )
        directory = {"name": c.REMOTE, "plugins": [item]}
        rows, size = c.marketrows({"marketplaces": [directory]}, True)
        result = c.reconcile(rows, None, True, size, c.now())
        self.assertEqual(list(result["rows"]), ["remote-only"])
        with self.assertRaises(c.Problem):
            c.marketrows({"marketplaces": [directory, directory]}, True)
        result["rows"]["prior-local"] = dict(rows["remote-only"], market="openai-bundled")
        with self.assertRaises(c.Problem):
            c.reconcile(rows, result, True, size, c.now())

    def test_legacy_start_schedules_detail_refresh(self):
        saved = example()
        for row in saved["rows"].values():
            del row["detailFormat"]
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(c, "Codex") as stub,
            patch.object(c, "fetch", return_value=saved),
        ):
            c.store(Path(tmp) / "accounts.json", {saved["key"]: saved})
            stub.return_value.__enter__.return_value.account.return_value = (saved["key"], "", "")
            r = c.run("start", {}, Path(tmp))
            self.assertTrue(r["active"]["needsFull"])
            self.assertFalse(r["events"])

    def test_version_change_keeps_installed_version_separate(self):
        old = example()
        rows = dict(old["rows"])
        rows["demo-0"] = dict(rows["demo-0"], version="2.2")
        new = c.reconcile(rows, old, True, 100, c.now())
        change = c.update_history(old, new, [], "full")[0]
        self.assertEqual(
            (change["kind"], change["before"], change["after"]), ("version", "1.0", "2.2")
        )

    def test_unknown_or_different_auth_policy_stays_manual(self):
        row = example()["rows"]["demo-1"]
        self.assertTrue(c.simple(row))
        for policy in (None, "ON_INSTALL", "unknown"):
            self.assertFalse(c.simple(dict(row, auth=policy)))


if __name__ == "__main__":
    unittest.main()
