"""test_rewards - runs the save and every rule that pays without Roblox Studio.

It runs the game's own SaveRules, DataService, AdminService and PlayClock in the Luau runtime
(bin/luau.exe) against small stand-ins for Roblox (rewards_harness.luau): old and damaged
saves, gifts, days, week goals, purchases, records and locks. The cases are in
rewards_cases.luau. Roblox's own data stores, purchases and event timing still need Studio.

Run:  python tools/test_rewards.py
"""
import datetime
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHARED = "Challenges Extras Gadgets GameConfig Jobs KartParts Masks Ranks Rewards Rivals RouteKit Shop Tracks SplineUtil Tuning".split()
SERVER = {"Pack": "Pack.lua", "SaveRules": "SaveRules.lua", "DataService": "DataService.server.lua", "AdminService": "AdminService.server.lua", "PlayClock": "PlayClock.server.lua"}


def main() -> int:
    exe = ROOT / "bin/luau.exe"
    if not exe.exists():
        print("bin/luau.exe is missing: nothing was tested")
        return 2
    files = {f"Shared/{n}": ROOT / f"src/shared/{n}.lua" for n in SHARED}
    files |= {f"Shared/Routes/{p.stem}": p for p in (ROOT / "src/shared/Routes").glob("*.lua")}
    files["Client/RewardWords"] = ROOT / "src/client/RewardWords.lua"
    files |= {f"Server/{n}": ROOT / "src/server" / f for n, f in SERVER.items()}
    src = (ROOT / "tools/rewards_harness.luau").read_text(encoding="utf-8")
    for name, path in files.items():
        # types can only be exported from a file of their own
        body = re.sub(r"^export type", "type", path.read_text(encoding="utf-8"), flags=re.M).replace("--!strict", "")
        src += f'\nmodules["{name}"] = function(script, require)\n{body}\nend\n'
    first = datetime.date(2026, 1, 5)
    assert first.weekday() == 0
    days = [(first - datetime.date(1970, 1, 1)).days + 7 * i for i in range(60)]
    src += "local MONDAYS = {" + ",".join(map(str, days)) + "}\n"
    src += (ROOT / "tools/rewards_cases.luau").read_text(encoding="utf-8")
    with tempfile.TemporaryDirectory() as tmp:
        file = Path(tmp) / "run.luau"
        file.write_text(src, encoding="utf-8")
        run = subprocess.run([str(exe), str(file)], capture_output=True, text=True, encoding="utf-8")
    print((run.stdout + run.stderr).strip())
    return 0 if run.returncode == 0 and "\nok: " in "\n" + run.stdout else 1


if __name__ == "__main__":
    sys.exit(main())
