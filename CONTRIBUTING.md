# Contributing to Plugin Check

Start with `./script/build_and_run.sh --demo`. The sample contains fictional accounts, a missing installation, plan restrictions and examples of skills-only and manual setup. No account or network access is needed to use the demo after checkout.

## Build and check

Use macOS 14 or later with a recent Swift compiler, the macOS SDK, and Apple’s Python 3. The project uses system frameworks and the Python standard library. It has no package download step.

```sh
./script/test.sh
./script/test_ui.sh
./script/build_and_run.sh --universal
/usr/bin/python3 -IB script/package_release.py
(cd dist && shasum -a 256 -c SHA256SUMS.txt)
```

- `test.sh` runs the inventory simulations and Swift model checks. The tests use synthetic catalog data. Startup checks use a temporary home directory and never register a login job.
- `test_ui.sh` exercises view state and renders the app offscreen to `.build/previews/`. Run it from a logged-in macOS session. No windows are brought forward. It produces a native-architecture build, so run the universal build last.
- `package_release.py` checks the public bundle ID, resources, file list, both architectures and signatures, then extracts the archive and compares the files. The archive and checksum go in `dist/`.
- `./script/build_icon.sh` regenerates the app icon from the Swift drawing source. Use it only when changing the icon.

## Where things live

| Folder | Responsibility |
| --- | --- |
| `App/` | AppKit lifecycle, menu commands and offscreen rendering |
| `Models/` | Catalog records, exact public-page matching, portable setups, watch timing, sample accounts |
| `Stores/` | Session state, selection, filtering, import and export |
| `Services/` | Local Codex adapter, monitoring, notification delivery, optional startup and menu bar |
| `Views/` | SwiftUI window, comparison, history, setup review and detail sheets |
| `Tests/` | Offline tests for Swift and Python |
| `Resources/` | Bundle metadata, icon and dated web-page matches |

## Behavior to preserve

1. Keep each user and workspace pair separate. A first scan is silent. A transient omission in an installed-only check must be confirmed by a full catalog before it can produce an alert.
2. An incomplete directory, changed identity or ambiguous listing must keep the affected entry out of the install shortcut. No background code may call the install path.
3. Treat imported setup files as data. Only a verified listing from the active account can supply an installation target.
4. The inventory is account-specific. A public page, local cache folder or search result alone cannot establish installation state.
5. Startup must require an explicit choice. Reading settings or opening the demo must never change a login item. Keep the login job limited to a single quiet launch.

## Live checks

With a compatible signed-in ChatGPT or Codex app, run `./script/build_and_run.sh`. Confirm the account using the eye control, then test **Check now** and **Find new**. The helper looks for bundled CLIs in ChatGPT and Codex in system Applications, then user Applications, then common Homebrew locations. It uses the experimental Codex app-server interface. If an update changes the protocol, reproduce the change with a minimal synthetic test before changing the parser.

For a public-page observation, open the exact listing in a browser, check its heading and publisher, and record the date and page version. Strip tracking parameters and recheck the URL. The key in `Resources/web-checks.json` is SHA-256 over the catalog ID, package name, display name and clean URL joined by line feeds. The `openInApp` flag records the tested URL variant. An unrecognized combination should open local details only.

## Sending a change

Please describe what a user could observe before and after the change. Include the relevant test output and, for UI changes, a demo screenshot. Keep credentials, personal paths, account records, real inventories and support logs out of Git. See the [privacy notes](docs/PRIVACY.md) before sharing an example.
