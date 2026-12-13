"""Small artificial catalog with predictable policy and installation states."""

import catalog as c


def example():
    rows = {}
    for slot, slug in enumerate(
        [
            "capture",
            "sales",
            "demo-notes",
            "transcript",
            "paper",
            "design",
            "mail",
            "tasks",
            "dashboard",
            "files",
        ]
    ):
        pid = "demo-" + str(slot)
        installed = slot % 2 == 0
        source = dict(
            remotePluginId=pid,
            name=slug,
            interface={"developerName": "OpenAI", "displayName": slug.title()},
            installed=installed,
            enabled=installed,
            installPolicy="AVAILABLE",
            authPolicy="ON_USE",
            availability="AVAILABLE",
            version="1.0",
            localVersion="1.0" if installed else None,
            mustShowInstallationInterstitial=False,
        )
        row = c.make_row(source, c.REMOTE)
        row["detailFormat"] = 2
        row["detail"] = dict(
            link="https://chatgpt.com/plugins/" + slug,
            apps=1 if installed else 0,
            skills=1,
            hooks=0,
            tasks=0,
            servers=0,
            templates=0,
            policy="AVAILABLE",
            onboarding=False,
            interstitial=False,
            auth="ON_USE",
        )
        rows[pid] = row
    result = c.reconcile(rows, None, True, 100, c.now())
    result.update(key="sample", alias="Account 1")
    return result
