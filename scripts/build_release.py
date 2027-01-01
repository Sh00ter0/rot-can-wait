"""Build the Rot Can Wait player ZIP from a clean Git checkout (Python 3.10+)."""
import argparse
from datetime import date
import hashlib
import json
from pathlib import Path
import re
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / "RotCanWait/Contents/mods/RotCanWait"
BUILD = MOD / "42.0"
CLEANUP = MOD.parent / "RotCanWait_Uninstaller"
OUT = ROOT / "dist"
NUMBER = r"(?:0|[1-9][0-9]*)"
VERSION = rf"{NUMBER}\.{NUMBER}\.{NUMBER}(?:-(?:alpha|beta|rc)\.{NUMBER})?"


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def read(path):
    return path.read_text(encoding="utf-8-sig")


def validate():
    info = read(BUILD / "mod.info")
    versions = re.findall(r"^modversion=(.*)$", info, re.M)
    require(len(versions) == 1 and re.fullmatch(VERSION, versions[0]), "Invalid modversion")
    require(re.findall(r"^id=(.*)$", info, re.M) == ["RotCanWait"], "Invalid mod ID")
    for key in ("poster", "icon"):
        require(f"{key}={key}.png" in info.splitlines(), f"Check {key} in mod.info")
        require((BUILD / f"{key}.png").read_bytes().startswith(b"\x89PNG\r\n\x1a\n"), f"Invalid {key}")
    require(read(BUILD / "media/lua/server/RotCanWait.lua").strip(), "Empty Lua file")
    sandbox = read(BUILD / "media/sandbox-options.txt")
    for key in ("ProtectionMode", "ProtectionDuration"):
        require(f"option RotCanWait.{key}" in sandbox.splitlines(), f"Missing {key}")

    translations = BUILD / "media/lua/shared/Translate"
    expected = set(json.loads(read(translations / "EN/Sandbox.json")))
    required = {"Sandbox_RotCanWait" + suffix for suffix in (
        "", "_Mode", "_Mode_tooltip", "_Mode_option1", "_Mode_option2",
        "_Mode_option3", "_Days", "_Days_tooltip")}
    require(required <= expected, "English Sandbox strings are incomplete")
    locales = sorted(p for p in translations.iterdir() if p.is_dir())
    require(len(locales) >= 29, "Expected at least 29 locales")
    for folder in locales:
        strings = json.loads(read(folder / "Sandbox.json"))
        require(set(strings) == expected and all(isinstance(s, str) and s.strip()
                for s in strings.values()), f"Check translations in {folder.name}")
        legacy = read(folder / f"Sandbox_{folder.name}.txt")
        keys = set(re.findall(r"^\s*(Sandbox_\w+)\s*=", legacy, re.M))
        require(keys == expected | {f"Sandbox_{folder.name}"}, f"Check legacy translations in {folder.name}")
    extra = CLEANUP / "42.0"
    metadata = read(extra / "mod.info").splitlines()
    for field in ("id=RotCanWait_Uninstaller", "incompatible=RotCanWait", "modversion=" + versions[0]):
        require(field in metadata, "Check uninstaller metadata: " + field)
    require(read(extra / "media/lua/server/RotCanWaitUninstaller.lua").strip(), "Missing cleanup code")
    return versions[0]


def notes(version, tagged):
    changelog = read(ROOT / "CHANGELOG.md")
    sections = re.split(r"^## ", changelog, flags=re.M)[1:]
    entries = [s for s in sections if s.startswith(f"[{version}] ")]
    if not tagged and not entries:
        return "Preview build for " + version
    require(len(entries) == 1, f"Expected one changelog entry for {version}")
    heading, _, body = entries[0].partition("\n")
    require(re.fullmatch(rf"\[{re.escape(version)}\] - \d{{4}}-\d{{2}}-\d{{2}}", heading),
            "Use ## [X.Y.Z] - YYYY-MM-DD in CHANGELOG.md")
    date.fromisoformat(heading[-10:])
    require(body.strip(), "Missing release notes")
    return (body.strip() + "\n\n### Installation\n\n"
            f"Download **RotCanWait-{version}-Local.zip** below. Extract the archive and "
            "follow Installation-RotCanWait.txt.\n\n"
            "[Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3866045788)"
            " · [Documentation](https://github.com/Sh00ter0/rot-can-wait#readme)\n")


def build(tag):
    version = validate()
    require(tag is None or tag == f"v{version}", f"Expected tag v{version}, got {tag}")
    release_notes = notes(version, tag is not None)
    template = read(ROOT / "Installation-RotCanWait.txt")
    require("{VERSION}" in template, "Missing installation version placeholder")
    instructions = template.replace("{VERSION}", version).replace("\n", "\r\n")
    files = {"Installation-RotCanWait.txt": instructions.encode(),
             "LICENSE.txt": (ROOT / "LICENSE").read_bytes()}
    for module in (MOD, CLEANUP):
        files[module.name + "/common/"] = b""
        for path in sorted(module.rglob("*")):
            require(not path.is_symlink(), f"Unexpected symlink: {path}")
            if path.is_file():
                files[path.relative_to(MOD.parent).as_posix()] = path.read_bytes()
    OUT.mkdir(exist_ok=True)
    package = OUT / f"RotCanWait-{version}-Local.zip"
    with ZipFile(package, "w") as archive:
        for name, content in files.items():
            entry = ZipInfo(name)  # Fixed timestamps for reproducible builds.
            entry.create_system = 3
            entry.external_attr = (0o40755 << 16 | 16) if name.endswith("/") else 0o100644 << 16
            archive.writestr(entry, content, compress_type=ZIP_DEFLATED)
    with ZipFile(package) as archive:
        require(archive.testzip() is None and set(archive.namelist()) == set(files),
                "ZIP validation failed")
    digest = hashlib.sha256(package.read_bytes()).hexdigest()
    (OUT / (package.name + ".sha256")).write_bytes(f"{digest}  {package.name}\n".encode())
    (OUT / "notes.md").write_text(release_notes, encoding="utf-8")
    print(f"{package.name}  SHA-256 {digest}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag", help="Require a matching version and dated changelog entry")
    build(parser.parse_args().tag)
