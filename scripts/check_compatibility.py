"""Compare a Steam Farming snapshot with the reviewed baseline and run Lua 5.1 tests."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys

from lupa.lua51 import LuaRuntime, LuaError

ROOT = Path(__file__).resolve().parents[1]
TESTS = ROOT / "tests/compatibility"
MOD = ROOT / "RotCanWait/Contents/mods/RotCanWait/42.0"
BASE = json.loads((TESTS / "baseline.json").read_text())
API = {
    "SFarmingSystem": {"checkPlant2": 1, "growPlant": 3, "harvest": 2},
    "SPlantGlobalObject": {"fertilize": 1, "fertilize2": 1, "seed": 2, "removeObject": 0},
}
SOURCES = ["farming_vegetableconf", "farming_vegetableconf_herbs",
           "farming_vegetableconf_vegetables", "SPlantGlobalObject", "SFarmingSystem"]


def run_tests(folder, report):
    hashes = {p.relative_to(folder).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
              for p in folder.rglob("*.lua")}
    if not hashes:
        raise OSError("No Farming scripts downloaded")
    baseline = BASE["files"]
    changed = sorted(k for k in hashes.keys() | baseline.keys() if hashes.get(k) != baseline.get(k))
    report.append(f"Lua files: {len(hashes)}. Differences from manifest {BASE['manifest']}: {len(changed)}.")
    for path in changed:
        report.append(f"- {path}: {hashes.get(path, 'missing')}")
    missing = [n for n in SOURCES if n + ".lua" not in hashes]
    if missing:
        raise ValueError(f"Required Steam files missing: {missing}")
    for cls, methods in API.items():
        src = (folder / (cls + ".lua")).read_text(encoding="utf-8-sig")
        for method, expected in methods.items():
            sig = re.search(rf"(?m)^\s*function\s+{cls}:{method}\s*\(([^)]*)\)", src)
            if not sig or len([a for a in sig[1].split(",") if a.strip()]) != expected:
                raise ValueError(f"Missing or changed signature: {cls}:{method} ({expected} arguments)")
    report.append("Required farming method signatures: OK.")
    lua = LuaRuntime(register_eval=False, register_builtins=False, unpack_returned_tuples=True)
    lua.execute("os=nil; io=nil; debug=nil; package=nil; python=nil; loadfile=nil; dofile=nil; print=function() end")

    def execute(path):
        lua.execute(path.read_text(encoding="utf-8-sig"), name="@" + path.name)

    execute(TESTS / "runtime.lua")
    for name in SOURCES:
        execute(folder / (name + ".lua"))
    # Exercise the uninstaller in a separate world before loading the main mod.
    lua.execute("""
        function TestEvent()
            local event = {}
            event.Add = function(fn) event.callback = fn end
            return event
        end
        Events.OnGameStart, Events.OnServerStarted = TestEvent(), TestEvent()
    """)
    execute(MOD.parents[1] / "RotCanWait_Uninstaller/42.0/media/lua/server/RotCanWaitUninstaller.lua")
    execute(TESTS / "uninstaller.lua")
    count = lua.globals().testCleanup()
    report.append(f"Uninstaller checks: {count} passed.")

    lua = LuaRuntime(register_eval=False, register_builtins=False, unpack_returned_tuples=True)
    lua.execute("os=nil; io=nil; debug=nil; package=nil; python=nil; loadfile=nil; dofile=nil; print=function() end")
    execute(TESTS / "runtime.lua")
    for name in SOURCES:
        execute(folder / (name + ".lua"))
    execute(MOD / "media/lua/server/RotCanWait.lua")
    execute(TESTS / "crops.lua")
    g = lua.globals()
    props = g.farming_vegetableconf.props
    crops = sorted(props.keys())
    absent = sorted(set(BASE["crops"]) - set(crops))
    if absent:
        raise ValueError(f"Missing crop definitions: {absent}")
    basic = transitions = 0
    failed = []
    for crop in crops:
        try:
            a, b = g.checkCrop(crop)
            if (a, b) != (11, 8):
                raise ValueError(f"Incomplete tests for {crop}")
            basic += a
            transitions += b
        except LuaError as err:
            failed.append(f"{crop}: {str(err).splitlines()[0]}")
    report.append(f"Fully tested crops: {len(crops)-len(failed)}/{len(crops)}. "
                  f"Basic cases: {basic}. Policy transitions: {transitions}.")
    if failed:
        raise ValueError("\n".join(failed))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--manifest", default="local")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    version = re.search(r"(?m)^modversion=(.+)$", (MOD / "mod.info").read_text())[1]
    report = [f"Rot Can Wait {version} | Steam 380870 / 380871 public | manifest {args.manifest}"]
    try:
        run_tests(args.folder, report)
    except (LuaError, ValueError) as err:
        report.append("Compatibility check failed. Review the game API, mod and test fixtures.")
        report.extend(str(err).splitlines()[:12])
        code = 2
    else:
        report.append("PASS - server Lua simulation, not a running game.")
        code = 0
    text = "\n".join(report) + "\n"
    if args.report:
        args.report.write_text(text, encoding="utf-8")
    print(text)
    return code


if __name__ == "__main__":
    sys.exit(main())
