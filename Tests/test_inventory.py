import copy
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Services"))
import catalog as c
from fixtures import example


class Checks(unittest.TestCase):
    def setUp(self):
        self.seed = example()
        self.rows = self.seed["rows"]
        self.skill = next(r for r in self.rows.values() if r["batch"])
        self.cap = next(r for r in self.rows.values() if r["slug"] == "capture")
        self.id = self.cap["id"]
        self.inst = {k: v for k, v in self.rows.items() if v["installed"]}

    def test_account_keys(self):
        def who(u, w, email):
            return c.identity(
                dict(
                    userId=u,
                    workspaceRouting={"chatgptAccountId": w},
                    account={"email": email, "type": "chatgpt"},
                )
            )[0]

        key = who("A", "1", "me@here")
        self.assertNotEqual(key, who("B", "1", "me@here"))
        self.assertNotEqual(key, who("A", "2", "me@here"))
        self.assertEqual(key, who("A", "1", "me@there"))
        with self.assertRaises(c.Problem):
            c.identity({})

    def test_switch_and_compare(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        block = Path(tmp.name)
        c.store(block / "accounts.json", {self.seed["key"]: self.seed})
        fake = Mock()
        key = self.seed["key"]
        fake.account.return_value = ("different-account", "private@example.com", "w")
        new = copy.deepcopy(self.seed)
        new["rows"][self.id].update(installed=False, enabled=False, state="Available")
        with patch.object(c, "Codex") as stub, patch.object(c, "fetch", return_value=new) as fetch:
            stub.return_value.__enter__.return_value = fake
            r = c.run("quick", {}, block)
            self.assertTrue(fetch.call_args.args[-1])
            self.assertEqual(r["active"]["alias"], "Account 2")
            self.assertEqual(r["other"][0]["alias"], "Account 1")
            self.assertNotIn("private@example.com", (block / "accounts.json").read_text())
            self.assertEqual(
                sum(x["installed"] for x in r["other"][0]["rows"]),
                sum(x["installed"] for x in r["active"]["rows"]) + 1,
            )
            fake.account.return_value = (key, "other@example.com", "w")
            fetch.return_value = self.seed
            r = c.run("quick", {}, block)
            self.assertTrue(
                fetch.call_args.args[-1], "Account switches always require a fresh full directory."
            )
            self.assertEqual(r["active"]["alias"], "Account 1")
            self.assertEqual(r["other"][0]["alias"], "Account 2")

    def test_mixed_account_scan_aborted(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(c, "Codex") as stub,
            patch.object(c, "fetch", return_value=self.seed),
        ):
            stub.return_value.__enter__.return_value.account.side_effect = [
                (self.seed["key"], "", ""),
                ("changed", "", ""),
            ]
            with self.assertRaises(c.Problem):
                c.run("quick", {}, Path(tmp))
            self.assertFalse((Path(tmp) / "accounts.json").exists())

    def test_remove_restore(self):
        del self.inst[self.id]
        possible = c.reconcile(self.inst, self.seed, False, 0, 1)
        self.assertEqual(possible["rows"][self.id]["state"], "Check removal")
        self.assertFalse(possible["rows"][self.id]["batch"])
        self.cap.update(installed=False, state="Available")
        checked = c.reconcile(self.rows, possible, True, 23127, 2)
        self.assertIn("Was installed", checked["rows"][self.id]["notes"])
        self.cap.update(installed=True, state="Installed")
        back = c.reconcile(self.rows, checked, True, 23127, 3)
        self.assertNotIn("Was installed", back["rows"][self.id]["notes"])
        self.assertIn("Added", back["rows"][self.id]["notes"])

    def test_new_release_and_version(self):
        fresh = copy.deepcopy(self.rows)
        fresh["sample"] = dict(self.skill, id="sample", name="New sample")
        fresh[self.id].update(version="9.9", local="9.8")
        x = c.reconcile(fresh, self.seed, True, 23128, 5)
        self.assertIn("New to you", x["rows"]["sample"]["notes"])
        self.assertIn("Version changed", x["rows"][self.id]["notes"])
        self.assertIn("Versions differ", x["rows"][self.id]["notes"])
        y = c.reconcile(self.inst, x, False, 0, 9)
        self.assertEqual(y["fullAt"], 5)
        self.assertIn("New to you", y["rows"]["sample"]["notes"])

    def test_incomplete_does_not_report_removals(self):
        with self.assertRaises(c.Problem):
            c.reconcile(self.rows, self.seed, True, 45, 1)
        with self.assertRaises(c.Problem):
            c.marketrows({"marketplaceLoadErrors": [{}]})
        with self.assertRaises(c.Problem):
            c.marketrows({"marketplaces": []})

    def test_exact_publisher_and_collisions(self):
        def item(dev, uid):
            return dict(
                name="writing",
                remotePluginId=uid,
                interface={"developerName": dev},
                installed=True,
                enabled=True,
                installPolicy="AVAILABLE",
            )

        x = {
            "marketplaces": [
                dict(
                    name=c.REMOTE,
                    plugins=[
                        item("OpenAI", "first"),
                        item("OpenAI Verified", "second"),
                        item("Someone", "third"),
                    ],
                )
            ]
        }
        r, n = c.marketrows(x, False)
        self.assertEqual(list(r), ["first"])
        self.assertTrue(r["first"]["duplicate"])
        self.assertFalse(c.simple(dict(self.skill, duplicate=True)))
        self.assertFalse(c.simple(dict(self.skill, slug="--invalid;bad")))
        self.assertFalse(c.simple(dict(self.skill, market="local")))

    def test_negative_install_cases(self):
        for key in ("apps", "hooks", "servers", "templates", "tasks", "onboarding", "interstitial"):
            self.assertFalse(
                c.simple(dict(self.skill, detail=dict(self.skill["detail"], **{key: 1})))
            )
        for bad in ([], ["invalid"], [self.id], [self.skill["id"]] * 2):
            with self.assertRaises(c.Problem):
                c.select_rows(self.seed, bad)
        for page in (
            "file:///tmp/x",
            "https://chatgpt.com.evil.org/plugins/xyz",
            "https://chatgpt.com/plugins/x#abc",
            "https://chatgpt.com/plugins/..",
        ):
            self.assertFalse(c.valid_link(page))

    def test_account_change_prevents_install(self):
        with patch.object(c, "Codex") as stub, patch.object(c, "add_cli") as add:
            stub.return_value.__enter__.return_value.account.return_value = ("different", "", "")
            msg = c.install(self.seed["key"], self.seed, [self.skill["id"]])
            add.assert_not_called()
            self.assertIn("Stopped", msg)

    def test_changed_detail_prevents_install(self):
        with (
            patch.object(c, "Codex") as stub,
            patch.object(c, "add_cli") as add,
            patch.object(c, "marketrows", return_value=(self.inst, 1)),
            patch.object(c, "details", return_value=dict(self.skill["detail"], apps=1)),
        ):
            stub.return_value.__enter__.return_value.account.return_value = (
                self.seed["key"],
                "",
                "",
            )
            msg = c.install(self.seed["key"], self.seed, [self.skill["id"]])
            add.assert_not_called()
            self.assertIn("Stopped", msg)

    def test_selected_only_mock(self):
        again = dict(self.inst)
        again[self.skill["id"]] = dict(self.skill, enabled=True, installed=True)
        with (
            patch.object(c, "Codex") as stub,
            patch.object(c, "add_cli") as add,
            patch.object(c, "marketrows", side_effect=[(self.inst, 1), (again, 1)]),
            patch.object(c, "details", return_value=self.skill["detail"]),
        ):
            stub.return_value.__enter__.return_value.account.return_value = (
                self.seed["key"],
                "",
                "",
            )
            msg = c.install(self.seed["key"], self.seed, [self.skill["id"]])
            add.assert_called_once_with(self.skill)
            self.assertIn("installed.", msg)

    def test_catalog_share_url_format(self):
        rows = [r for r in self.rows.values() if r["market"] == c.REMOTE]
        self.assertEqual(len(rows), 10)
        self.assertEqual(sum(r["installed"] and r["enabled"] for r in rows), 5)
        self.assertEqual(sum(r["state"] == "Available" for r in rows), 5)
        self.assertEqual(
            len(set(r["detail"]["link"] for r in rows if c.valid_link(r["detail"]["link"]))), 10
        )


if __name__ == "__main__":
    unittest.main()
