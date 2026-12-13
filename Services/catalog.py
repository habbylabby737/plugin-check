"""Account-scoped OpenAI plugin inventory for ChatGPT Desktop on macOS.
Only install() runs a mutation, following an explicit selection in the Mac UI.
No credential files, external HTTP clients, or account switching are used.
"""

import collections
import contextlib
import fcntl
import hashlib
import json
import os
import pathlib
import re
import signal
import subprocess
import sys
import tempfile
import time

Path = pathlib.Path
REMOTE = "openai-curated-remote"
LOCAL = {"openai-bundled": "Desktop", "openai-primary-runtime": "Runtime"}
STATE = Path.home() / "Library/Application Support/Plugin Check"
SLUG = re.compile(r"[a-z0-9][a-z0-9-]{0,99}\Z")


def executable():
    for loc in (
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
        "/Applications/Codex.app/Contents/Resources/codex",
        str(Path.home() / "Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex"),
        str(Path.home() / "Applications/Codex.app/Contents/Resources/codex"),
        "/opt/homebrew/bin/codex",
        "/usr/local/bin/codex",
    ):
        if os.access(loc, os.X_OK):
            return loc
    raise Problem(
        "Couldn’t find the Codex CLI on this Mac. Check your ChatGPT desktop installation."
    )


class Problem(Exception):
    pass


class RPCError(Problem):
    pass


def stop(*_):
    raise Problem(
        "The directory took too long. The last complete scan is still available. Try again later."
    )


def now():
    return int(time.time())


def load(file, default=None):
    if not file.is_file():
        return default
    try:
        return json.loads(file.read_text(encoding="utf-8"))
    except (ValueError, OSError):
        raise Problem("A saved scan couldn’t be read. It was left untouched.")


def store(file, data):
    file.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=file.parent, delete=False) as f:
        json.dump(data, f, ensure_ascii=False, sort_keys=True)
        f.flush()
        os.fsync(f.fileno())
    os.replace(f.name, file)


class Codex:
    def __init__(self):
        self.seq = 0
        self.p = subprocess.Popen(
            [executable(), "app-server", "--stdio"],
            stdin=-1,
            stdout=-1,
            stderr=subprocess.DEVNULL,
            cwd="/",
            start_new_session=True,
        )

    def __enter__(self):
        try:
            self.rpc(
                "initialize",
                {
                    "clientInfo": {
                        "name": "plugin_check_local",
                        "title": "Plugin Check",
                        "version": "2.0.0",
                    },
                    "capabilities": {"experimentalApi": True},
                },
            )
            self.send({"method": "initialized"})
            return self
        except BaseException:
            self.__exit__()
            raise

    def __exit__(self, *_):
        with contextlib.suppress(OSError):
            self.p.stdin.close()
        try:
            self.p.wait(1.5)
        except subprocess.TimeoutExpired:
            self.p.terminate()
            try:
                self.p.wait(1)
            except subprocess.TimeoutExpired:
                self.p.kill()
                self.p.wait()
        self.p.stdout.close()

    def send(self, x):
        self.p.stdin.write(json.dumps(x).encode() + b"\n")
        self.p.stdin.flush()

    def rpc(self, m, args, limit=25):
        self.seq += 1
        self.send({"method": m, "params": args, "id": self.seq})
        before = signal.signal(signal.SIGALRM, stop)
        signal.alarm(limit)
        try:
            for line in self.p.stdout:
                msg = json.loads(line)
                if "method" in msg:
                    if "id" in msg:
                        self.send(
                            {"id": msg["id"], "error": {"code": -32601, "message": "Unsupported"}}
                        )
                    continue
                if msg.get("id") != self.seq:
                    continue
                if "error" in msg:
                    raise RPCError(
                        "Codex couldn’t return " + m + ". Check that you’re signed in and online."
                    )
                return msg["result"]
            raise Problem("The Codex helper closed. Check ChatGPT and try again.")
        finally:
            signal.alarm(0)
            signal.signal(signal.SIGALRM, before)

    def account(self):
        return identity(self.rpc("account/read", {"refreshToken": False}))


def identity(x):
    u = x.get("userId")
    w = (x.get("workspaceRouting") or {}).get("chatgptAccountId")
    a = x.get("account") or {}
    if not u or not w or a.get("type") != "chatgpt":
        raise Problem("Sign in to ChatGPT in Codex first. No account-specific scan was saved.")
    k = hashlib.sha256(("PluginCheck.v1\0" + u + "\0" + w).encode()).hexdigest()[:24]
    email = a.get("email") or ""
    return (
        k,
        (email if "@" in email else "Account " + k[:5].upper()),
        (a.get("workspaceName") or ""),
    )


def ensure(k, server):
    if server.account()[0] != k:
        raise Problem("Account changed. Run Check now on the intended account before continuing.")


def official(p):
    return ((p.get("interface") or {}).get("developerName") or "").strip().casefold() == "openai"


def valid_link(s):
    return bool(
        s
        and re.fullmatch(r"https://chatgpt\.com/plugins/[a-zA-Z0-9_~.-]+", s)
        and not s.endswith(("/.", "/.."))
    )


def details(s, item, by_name=False):
    z = s.rpc(
        "plugin/read",
        {"remoteMarketplaceName": REMOTE, "pluginName": item["slug"] if by_name else item["id"]},
        14,
    )["plugin"]
    q = z["summary"]
    if (
        q.get("remotePluginId") != item["id"]
        or q["name"] != item["slug"]
        or not official(q)
        or (q.get("interface") or {}).get("displayName") != item["name"]
        or (by_name and q.get("version") != item.get("version"))
        or z.get("marketplaceName") != REMOTE
    ):
        raise RPCError("The publisher, ID or version has changed. Run Find new first.")
    link = (z.get("shareUrl") or "").split("#", 1)[0].split("?", 1)[0]
    if not valid_link(link):
        link = None
    fields = {
        "apps": "apps",
        "hooks": "hooks",
        "servers": "mcpServers",
        "tasks": "scheduledTasks",
        "templates": "appTemplates",
        "skills": "skills",
    }
    d = {a: len(z.get(b) or []) for a, b in fields.items()}
    d.update(
        link=link,
        onboarding=bool(z.get("onboardingSkill")),
        interstitial=q.get("mustShowInstallationInterstitial"),
        auth=q.get("authPolicy"),
        policy=q.get("installPolicy"),
    )
    if q.get("version") != item.get("version"):
        d["detailVersion"] = q.get("version") or "unknown"
    if q.get("availability") != "AVAILABLE" or q.get("disabledReason"):
        d["policy"] = "NOT_AVAILABLE"
    return d


def simple(r):
    d = r.get("detail") or {}
    return bool(
        r["market"] == REMOTE
        and r.get("state") == "Available"
        and not r.get("duplicate", True)
        and r.get("version")
        and not d.get("detailVersion")
        and r.get("prompt") is False
        and SLUG.fullmatch(r["slug"])
        and d.get("policy") == "AVAILABLE"
        and d.get("auth") in {"ON_USE", "ON_INSTALL"}
        and d["auth"] == r.get("auth")
        and d.get("interstitial") is False
        and d.get("skills", 0) > 0
        and d.get("onboarding") is False
        and all(d.get(k) == 0 for k in ("apps", "servers", "hooks", "tasks", "templates"))
    )


def make_row(p, m, duplicate=False):
    i = p.get("interface") or {}
    pid = p.get("remotePluginId") if m == REMOTE else p["name"] + "@" + m
    if not pid:
        raise Problem("Codex omitted a listing ID. The last scan was kept.")
    if p["installed"]:
        state = "Installed" if p["enabled"] else "Disabled"
    elif (
        p["installPolicy"] == "NOT_AVAILABLE"
        or p.get("availability") != "AVAILABLE"
        or p.get("disabledReason")
    ):
        state = (
            "Plan restricted" if p.get("disabledReason") == "plan_not_eligible" else "Unavailable"
        )
    elif p["installPolicy"] == "INSTALLED_BY_DEFAULT":
        state = "Default · absent"
    elif p["installPolicy"] == "AVAILABLE":
        state = "Available"
    else:
        state = "Review"
    return dict(
        id=pid,
        slug=p["name"],
        name=i.get("displayName") or p["name"],
        info=" ".join((i.get("shortDescription") or "").split()),
        market=m,
        source=LOCAL.get(m, "Directory"),
        state=state,
        auth=p.get("authPolicy"),
        installed=p["installed"],
        enabled=p["enabled"],
        version=p.get("version"),
        local=p.get("localVersion"),
        prompt=p.get("mustShowInstallationInterstitial"),
        duplicate=duplicate,
        reason=p.get("disabledReason") or "",
        policy=p["installPolicy"],
        detail=None,
        notes=[],
    )


def marketrows(catalog, full=True):
    if catalog.get("marketplaceLoadErrors"):
        raise Problem("A marketplace didn’t load. Kept the previous scan to avoid false removals.")
    source = {m["name"]: m["plugins"] for m in catalog["marketplaces"]}
    if REMOTE not in source or (full and not source[REMOTE]):
        raise Problem("No signed-in directory returned. Check your account and try again.")
    if len(source) != len(catalog["marketplaces"]):
        raise Problem("Codex returned duplicate marketplaces. The previous scan is unchanged.")
    rows = {}
    for m in [REMOTE] + list(LOCAL):
        items = source.get(m, [])
        counts = collections.Counter(p["name"] for p in items)
        for p in items:
            if not official(p) or (not full and not p["installed"]):
                continue
            r = make_row(p, m, counts[p["name"]] > 1)
            if r["id"] in rows:
                raise Problem("Codex returned duplicate IDs. Kept the previous complete scan.")
            rows[r["id"]] = r
    if full and not any(i["market"] == REMOTE for i in rows.values()):
        raise Problem("No OpenAI publisher labels found. The previous scan is unchanged.")
    return rows, len(source[REMOTE])


def countremote(rows):
    return sum(r["market"] == REMOTE and r["state"] != "Not listed" for r in rows.values())


def reconcile(rows, previous, full, cat_count, stamp):
    prior = previous.get("rows", {}) if previous else {}
    if not full and not previous:
        raise Problem("Find new is required on the first scan for this account.")
    if full and previous:
        # CLI distributions can omit one or both desktop catalogs. A missing catalog
        # that was previously present could otherwise look like a mass removal.
        before = {r["market"] for r in prior.values() if r["state"] != "Not listed"}
        after = {r["market"] for r in rows.values()}
        if (before - after).intersection(LOCAL):
            raise Problem("A previously seen desktop catalog didn’t load. Kept your last scan.")
    if (
        full
        and previous
        and (
            cat_count < previous["catalogSize"] * 0.85
            or countremote(rows) < countremote(prior) * 0.80
        )
    ):
        raise Problem(
            "The directory response is unusually small. Kept your previous snapshot. Retry Find new."
        )
    out = {}
    for key in rows.keys() | prior.keys():
        old = prior.get(key)
        current = rows.get(key)
        if not full and old:
            r = dict(old)
            if current:
                r.update(
                    installed=True,
                    state=current["state"],
                    enabled=current["enabled"],
                    local=current["local"],
                )
                if r.get("state") == "Installed" and old.get("state") == "Not listed":
                    r["policy"] = "Review"
            elif old["installed"]:
                r.update(state="Check removal", installed=False, enabled=False, local=None)
        elif current:
            r = dict(current)
            if (
                old
                and r.get("detailFormat") is None
                and not r.get("detail")
                and r.get("version") == old.get("version")
                and r["slug"] == old["slug"]
                and r["name"] == old["name"]
                and r["policy"] == old["policy"]
            ):
                r["detail"] = old.get("detail")
        else:
            r = dict(old)
            r.update(installed=False, enabled=False, state="Not listed", local=None, detail=None)
        notes = set(old.get("notes", []) if old else [])
        if not old and prior:
            notes.add("New to you" if full else "Newly seen")
        if (
            old
            and full
            and old.get("version")
            and r.get("version")
            and old["version"] != r["version"]
        ):
            notes.add("Version changed")
        if old and old["state"] == "Not listed" and r["state"] != "Not listed":
            notes.add("Returned")
        if (
            old
            and old["state"] not in ("Available", "Check removal")
            and r["state"] == "Available"
            and not old["installed"]
        ):
            notes.add("Now available")
        if old and old["installed"] and not r["installed"] and r["state"] != "Not listed":
            notes.add("Was installed")
        if r["installed"]:
            notes.discard("Was installed")
            if old and not old["installed"] and old["state"] != "Check removal":
                notes.add("Added")
        if r["state"] == "Not listed" and old and old["state"] != "Not listed":
            notes.add("Not listed")
        if r["state"] == "Disabled":
            notes.add("Disabled")
        else:
            notes.discard("Disabled")
        if r["state"] != "Not listed":
            notes.discard("Not listed")
        if r["installed"] and r.get("local") and r.get("version") and r["local"] != r["version"]:
            notes.add("Versions differ")
        else:
            notes.discard("Versions differ")
        r["notes"] = sorted(notes)
        r["batch"] = simple(r)
        out[key] = r
    return dict(
        rows=out,
        catalogSize=cat_count if full else previous["catalogSize"],
        fullAt=stamp if full else previous["fullAt"],
        checkedAt=stamp,
        full=full,
    )


def fetch(s, prior, full):
    answer = (
        s.rpc("plugin/list", {"forceRefetch": True}, 260)
        if full
        else s.rpc("plugin/installed", {}, 35)
    )
    rows, n = marketrows(answer, full)
    del answer
    if full:
        # Reuse matching catalog metadata. A share URL alone does not prove a public page exists.
        for k, r in rows.items():
            if r["market"] != REMOTE:
                continue
            old = (prior or {}).get("rows", {}).get(k)
            if (
                old
                and old.get("detail")
                and old.get("detailFormat") == 2
                and not old["detail"].get("detailVersion")
                and all(
                    old.get(f) == r.get(f)
                    for f in ("slug", "version", "name", "policy", "prompt", "auth")
                )
            ):
                r["detail"] = old["detail"]
            r["detailFormat"] = 2
            if not r["detail"]:
                try:
                    r["detail"] = details(s, r)
                except RPCError:
                    r["detailFormat"] = 0
    return reconcile(rows, prior, full, n, now())


def baseline(prior):
    if not prior:
        return None
    if "baseline" in prior:
        return prior["baseline"]
    # v1.0 stored quick suspicions as "Check removal". They still need confirmation.
    rows = prior["rows"]
    return dict(
        known=sorted(k for k, r in rows.items() if "Newly seen" not in r.get("notes", [])),
        listed=sorted(k for k, r in rows.items() if r["state"] != "Not listed"),
        installed=sorted(
            k for k, r in rows.items() if r["installed"] or r["state"] == "Check removal"
        ),
    )


def update_alerts(prior, result, mode):
    """Only complete, same-account listings confirm a transition. Never alert on a first inventory."""
    previous = baseline(prior)
    rows = result["rows"]
    seen = mode == "seen"
    before = set((previous or {}).get("installed", []))
    known = set((previous or {}).get("known", []))
    listed = set((previous or {}).get("listed", []))
    current = {k for k, r in rows.items() if r["installed"]}
    visible = {k for k, r in rows.items() if r["state"] != "Not listed"}
    active = dict((prior or {}).get("unread", {}))
    changes = {}
    if seen:
        active.clear()
    else:
        for k, kind in list(active.items()):
            if (
                (kind == "missing" and k in current)
                or (kind == "unlisted" and k in visible)
                or (kind == "new" and k not in visible)
            ):
                active.pop(k, None)
        if result["full"] and previous:
            # A directory omission says nothing about local removal. Keep those events distinct.
            changes.update({k: "missing" for k in (before - current) & visible})
            changes.update({k: "unlisted" for k in listed - visible if k in rows})
            changes.update(
                {
                    k: "new"
                    for k in visible - known
                    if rows[k]["market"] == REMOTE
                    and rows[k]["state"] in ("Available", "Installed", "Default · absent")
                }
            )
            for k, kind in changes.items():
                active[k] = kind
                r = rows[k]
                labels = {"new": "New to you", "missing": "Was installed", "unlisted": "Not listed"}
                r["notes"] = sorted((set(r["notes"]) - {"Newly seen", "Added"}) | {labels[kind]})
    if seen:
        result["baseline"] = previous
    elif result["full"] or previous is None:
        result["baseline"] = dict(
            known=sorted(known | visible), listed=sorted(visible), installed=sorted(current)
        )
    else:
        # Quick inventory may detect a local install. Never erase a confirmed install on a quick miss.
        result["baseline"] = dict(
            known=sorted(known), listed=sorted(listed), installed=sorted(before | current)
        )
    result["unread"] = active
    result["needsFull"] = bool(
        not result["full"] and not seen and ((before - current) or (visible - known))
    )
    return [
        dict(id=k, name=rows[k]["name"], kind=changes[k])
        for k in sorted(changes, key=lambda i: rows[i]["name"].casefold())
    ]


def update_history(prior, result, events, mode):
    """Keep confirmed transitions, with no account identifiers in individual events."""
    old = prior or {}
    history = old.get("history", [])
    if not prior or mode == "seen":
        return history
    previous = baseline(prior)
    installed = set(previous["installed"])
    rows = result["rows"]
    changes = {event["id"]: event["kind"] for event in events}
    for key, row in rows.items():
        if key in changes:
            continue
        last = old["rows"].get(key)
        if not last:
            continue
        if row["installed"] and key not in installed:
            changes[key] = "added"
        elif row["state"] == "Disabled" and last["state"] != "Disabled":
            changes[key] = "disabled"
        elif row["state"] == "Installed" and last["state"] == "Disabled":
            changes[key] = "enabled"
        elif result["full"] and last["state"] == "Not listed" and row["state"] != "Not listed":
            changes[key] = "returned"
        elif (
            result["full"]
            and row["version"]
            and last["version"]
            and row["version"] != last["version"]
        ):
            changes[key] = "version"
    entries = []
    for k in sorted(changes, key=lambda item: rows[item]["name"].casefold()):
        before = old["rows"].get(k, {})
        row = rows[k]
        entries.append(
            dict(
                id=k,
                name=row["name"],
                at=result["checkedAt"],
                kind=changes[k],
                before=before.get("version")
                if changes[k] == "version"
                else before.get("local") or before.get("version"),
                after=row.get("version")
                if changes[k] == "version"
                else row.get("local") or row.get("version"),
            )
        )
    return (entries + history)[:200]


def view(s):
    return dict(
        key=s["key"],
        alias=s["alias"],
        checkedAt=s["checkedAt"],
        fullAt=s["fullAt"],
        full=s["full"],
        catalogSize=s["catalogSize"],
        unreadCount=len(s.get("unread", {})),
        needsFull=s.get("needsFull", False),
        history=s.get("history", []),
        rows=sorted(s["rows"].values(), key=lambda r: r["name"].casefold()),
    )


def add_cli(item):
    # No shell and no unscoped selector. No auth setup or hosted app actions.
    if not simple(item):
        raise Problem("Only selected, unambiguous skills-only listings can use this shortcut.")
    result = subprocess.run(
        [executable(), "plugin", "add", item["slug"] + "@" + REMOTE, "--json"],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        cwd="/",
        timeout=180,
        check=False,
    )
    if result.returncode:
        raise Problem("Codex didn’t confirm the install. Review this listing in ChatGPT.")
    try:
        data = json.loads(result.stdout)
    except ValueError:
        raise Problem("Unrecognized install response. Run Check now before retrying.")
    if data.get("name") != item["slug"] or data.get("marketplaceName") != REMOTE:
        raise Problem("The install response differed from the selection. Run Check now.")


def select_rows(prior, ids):
    if not prior or not ids or len(ids) != len(set(ids)):
        raise Problem("Choose one or more available skills-only plugins.")
    result = []
    for i in ids:
        r = prior["rows"].get(i)
        if not r or not simple(r):
            raise Problem("Selection changed. Check the account and review your picks.")
        result.append(r)
    return result


def install(key, prior, ids):
    picks = select_rows(prior, ids)
    done = []
    for r in picks:
        try:
            with Codex() as s:
                ensure(key, s)
                installed, _ = marketrows(s.rpc("plugin/installed", {}), False)
                if r["id"] in installed:
                    done.append(r["name"] + " was already installed.")
                    continue
                live = details(s, r, True)
                if not simple(dict(r, detail=live)) or live != r.get("detail"):
                    raise Problem(
                        "The listing or setup changed. Refresh the catalog and review your selection."
                    )
                ensure(key, s)
            add_cli(r)
            with Codex() as s:
                ensure(key, s)
                actual, _ = marketrows(s.rpc("plugin/installed", {}), False)
                if r["id"] not in actual or not actual[r["id"]]["enabled"]:
                    raise Problem("Installation is unconfirmed. Check again before retrying.")
            done.append(r["name"] + " installed.")
        except (subprocess.TimeoutExpired, Problem, OSError) as e:
            reason = (
                str(e)
                if isinstance(e, Problem)
                else "No confirmation received. Check again before retrying."
            )
            done.append("Stopped at " + r["name"] + ". " + reason)
            break
    return " ".join(done)


def run(mode, request, state):
    key_expected = request.get("key")
    message = ""
    dbfile = state / "accounts.json"
    db = load(dbfile, {})
    if mode == "install":
        if key_expected not in db:
            raise Problem("Check the active account first.")
        message = install(key_expected, db[key_expected], request.get("ids", []))
    with Codex() as s:
        k, email, workspace = s.account()
        if mode == "start" and k not in db:
            # Expose installed items right away. Do not make a partial inventory the baseline.
            visible, _ = marketrows(s.rpc("plugin/installed", {}, 35), False)
            ensure(k, s)
            current = reconcile(visible, None, True, 0, now())
            current.update(key=k, alias="Account " + str(len(db) + 1), full=False)
            return dict(
                active=dict(view(current), preparing=True),
                other=[],
                email=email,
                workspace=workspace,
                message="",
                events=[],
                switched=False,
            )
        if mode == "start":
            mode = "watch"
        if mode in ("install", "seen") and k != key_expected:
            raise Problem("The account changed. Run Check now and review the new account.")
        prior = db.get(k)
        last_key = key_expected or max(
            db, key=lambda a: db[a].get("observedAt", db[a]["checkedAt"]), default=k
        )
        switched = last_key != k
        full = (
            mode == "full"
            or not prior
            or switched
            or (
                mode == "watch"
                and prior
                and (prior.get("needsFull") or now() - prior["fullAt"] >= 86400)
            )
        )
        if mode == "seen" and prior:
            result = dict(prior)
            for r in result["rows"].values():
                r["notes"] = []
        else:
            result = fetch(s, prior, full)
        ensure(k, s)
    # The app may have switched while a new helper held a cached identity.
    if full or mode == "watch":
        with Codex() as s:
            ensure(k, s)
    result["alias"] = prior["alias"] if prior else "Account " + str(len(db) + 1)
    result["key"] = k
    events = update_alerts(prior, result, mode)
    # Show a quick result first when upgrading an older snapshot, then refresh its details once.
    if (
        mode == "watch"
        and not full
        and any(
            row["market"] == REMOTE and row["state"] != "Not listed" and "detailFormat" not in row
            for row in result["rows"].values()
        )
    ):
        result["needsFull"] = True
    result["history"] = update_history(prior, result, events, mode)
    result["observedAt"] = now()
    db[k] = result
    store(dbfile, db)
    return dict(
        active=view(result),
        other=[view(v) for a, v in db.items() if a != k],
        email=email,
        workspace=workspace,
        message=message,
        events=events,
        switched=switched,
    )


def main():
    os.umask(0o077)
    mode = sys.argv[1] if len(sys.argv) > 1 else "quick"
    if mode not in ("start", "quick", "full", "install", "seen", "watch"):
        raise Problem("Unknown operation.")
    request = {}
    if mode in ("start", "install", "seen", "watch"):
        request = json.load(sys.stdin)
        if mode == "install" and request.get("confirm") != "Install these selected skills":
            raise Problem("No installation was confirmed.")
    state = STATE
    if (
        mode in ("start", "quick", "full", "watch")
        and len(sys.argv) == 4
        and sys.argv[2] == "--test-state"
    ):
        state = Path(sys.argv[3])
    state.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (state / "scan.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise Problem("Another check is running. Try again when it finishes.")
        print(json.dumps(run(mode, request, state), ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Problem as e:
        print(json.dumps(dict(error=str(e))))
        sys.exit(1)
    except Exception as e:
        print(
            json.dumps(
                dict(
                    error="Couldn’t read Codex or save the check ("
                    + type(e).__name__
                    + "). Check ChatGPT, your network and disk space. No account was switched."
                )
            )
        )
        sys.exit(1)
