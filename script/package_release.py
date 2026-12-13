"""Build a release archive exclusively from the public, signed universal app."""

import hashlib
import pathlib
import plistlib
import subprocess
import tempfile
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"
APP = DIST / "Plugin Check.app"
EXECUTABLE = "Contents/MacOS/PluginCheck"
SOURCES = {
    "Contents/Info.plist": "Resources/Info.plist",
    "Contents/Resources/catalog.py": "Services/catalog.py",
    "Contents/Resources/web-checks.json": "Resources/web-checks.json",
    "Contents/Resources/PluginCheck.icns": "Resources/PluginCheck.icns",
    "Contents/Resources/LICENSE.txt": "LICENSE",
}
EXPECTED = set(SOURCES) | {EXECUTABLE, "Contents/_CodeSignature/CodeResources"}


def check_bundle(folder):
    if folder.is_symlink() or any(p.is_symlink() for p in folder.rglob("*")):
        raise ValueError("Unexpected symlink in bundle.")
    contents = {str(p.relative_to(folder)) for p in folder.rglob("*") if p.is_file()}
    if contents != EXPECTED:
        raise ValueError("Unexpected app contents. Rebuild in a clean directory.")
    for rel, src in SOURCES.items():
        if (ROOT / src).read_bytes() != (folder / rel).read_bytes():
            raise ValueError("Stale or modified resource " + rel)
    for rel in EXPECTED:
        data = (folder / rel).read_bytes()
        if b"/Users/" in data or b"/private/var/folders/" in data:
            raise ValueError("Local path in " + rel)
    info = plistlib.loads((folder / "Contents/Info.plist").read_bytes())
    if info["CFBundleIdentifier"] != "io.github.plugincheck.mac":
        raise ValueError("Wrong bundle identifier.")
    subprocess.run(
        ["/usr/bin/codesign", "--verify", "--all-architectures", "--strict", "--deep", folder],
        check=True,
    )
    arch = subprocess.check_output(
        ["xcrun", "lipo", "-archs", folder / EXECUTABLE], text=True
    ).split()
    if set(arch) != {"arm64", "x86_64"}:
        raise ValueError("Build a universal app before packaging.")
    return info["CFBundleShortVersionString"]


def main():
    version = check_bundle(APP)
    name = f"Plugin-Check-{version}-macOS-universal.zip"
    with tempfile.TemporaryDirectory(dir=DIST) as scratch:
        stage = pathlib.Path(scratch)
        target = stage / name
        # Use ordinary ZIP entries, preserving only the permissions needed by the app.
        with zipfile.ZipFile(target, "w") as zipped:
            for rel in sorted(EXPECTED):
                entry = zipfile.ZipInfo(APP.name + "/" + rel, (2026, 1, 1, 0, 0, 0))
                entry.create_system = 3
                entry.external_attr = (0o100755 if rel == EXECUTABLE else 0o100644) << 16
                zipped.writestr(entry, (APP / rel).read_bytes(), zipfile.ZIP_DEFLATED)
        extracted = stage / "unpacked"
        subprocess.run(["/usr/bin/ditto", "-x", "-k", target, extracted], check=True)
        check_bundle(extracted / APP.name)
        for rel in EXPECTED:
            if (extracted / APP.name / rel).read_bytes() != (APP / rel).read_bytes():
                raise ValueError("Round-trip verification failed for " + rel)
        digest = hashlib.sha256(target.read_bytes()).hexdigest()
        checksums = stage / "SHA256SUMS.txt"
        checksums.write_text(f"{digest}  {name}\n", encoding="ascii")
        target.replace(DIST / name)
        checksums.replace(DIST / checksums.name)
    print(f"{digest}  {name}")


if __name__ == "__main__":
    main()
