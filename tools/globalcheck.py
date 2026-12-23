"""globalcheck — find names used before (or without) being declared.

In Lua a `local` only exists BELOW its declaration, so a callback written above it
silently reads a nil global and crashes when it runs. Parsers accept that; Luau's
analyzer reports it. This runs bin/luau-analyze and hides the Roblox-provided names.

Run:  python tools/globalcheck.py
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ROBLOX = set(
    "game workspace script task Instance Enum Vector3 Vector2 CFrame Color3 UDim2 UDim Ray TweenInfo "
    "NumberRange NumberSequence ColorSequence NumberSequenceKeypoint ColorSequenceKeypoint RaycastParams "
    "OverlapParams PhysicalProperties Region3 Rect Random BrickColor Font DateTime warn tick time".split()
)


def main() -> int:
    exe = ROOT / "bin" / "luau-analyze.exe"
    files = sorted(str(p) for p in (ROOT / "src").rglob("*.lua"))
    if not exe.exists():
        print("bin/luau-analyze.exe is missing: nothing was checked")
        return 2
    run = subprocess.run([str(exe), "--formatter=plain", *files], capture_output=True, text=True, encoding="utf-8")
    bad = []
    for text in (run.stdout + run.stderr).splitlines():
        m = re.search(r"Unknown global '(\w+)'", text)
        if m and m.group(1) not in ROBLOX:
            bad.append(text)
    print("\n".join(bad) if bad else f"{len(files)} files: no undeclared names")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
