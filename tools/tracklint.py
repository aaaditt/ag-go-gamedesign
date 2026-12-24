"""tracklint — offline validator for the 9 track recipes in src/shared/Tracks.lua.

Why: nobody can see a track without launching Roblox Studio. This mirrors the
ribbon generator (src/server/TrackGen.lua) in plain Python and checks every
track for the bugs that only show up in a playtest:

  * JUMP   — can a kart leaving the kicker lip actually clear the gap?
  * CROSS  — does the road pass through an earlier piece of itself
             (spirals stacked too tight, sweeps curling back into the track)?
  * FALL   — does any road dip below the fall-respawn height?
  * LENGTH — lap distance and rough lap time at casual speed.

Run:  python tools/tracklint.py          (exit code 1 if any track fails)

KEEP IN SYNC: the GEN/KART constants below must match TrackGen.lua / Tuning.lua.
The Lua is the source of truth; this file only checks it.
"""
from __future__ import annotations

import math
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

# ---- generator constants (TrackGen.lua) ----
GEN = dict(
    ROAD_WIDTH=56,
    STEP=6,
    MAX_YAW_PER_STEP=4,
    MAX_PITCH_DELTA_PER_STEP=1.5,
    KICK_PITCH_DELTA_PER_STEP=6,
    GAP_DROP=16,
    LAND_PITCH=-10,
    START_Y=1100,
    START_Z=-20,
)
# ---- kart constants (Tuning.lua) ----
KART = dict(AIR_GRAVITY=80, JUMP_LAUNCH_SPEED=70, JUMP_LIFT=0, MAX_SPEED=126, FALL_Y=-120)
CASUAL_AVG_SPEED = 50  # studs/s, for lap-time estimates
CROSS_VERTICAL_CLEARANCE = 16  # road-to-road studs a kart needs to pass under
MIN_JUMP_CLEARANCE = 3


# ============ recipe loading (evaluates the Lua motif calls as Python) ============
@dataclass
class Seg:
    length: float
    pitch: float
    yaw: float
    gap: bool = False
    boostPad: bool = False
    loop: bool = False
    radius: float | None = None
    kicker: bool = False


def seg(length, pitch, yaw, opts=None):
    return [Seg(length, pitch, yaw, **(opts or {}))]


class Motifs:
    """Python twins of the motif builders in Tracks.lua. Keep signatures equal."""

    @staticmethod
    def run(length, pitch, opts=None):
        return seg(length, pitch, 0, opts)

    @staticmethod
    def sweep(length, pitch, yaw, opts=None):
        return seg(length, pitch, yaw, opts)

    @staticmethod
    def esses(n, amp, pitch=-7):
        out = []
        for _ in range(n):
            out += seg(62, pitch, amp) + seg(62, pitch, -amp)
        return out

    @staticmethod
    def rollers(n):
        out = []
        for _ in range(n):
            out += seg(44, -15, 0) + seg(34, 9, 0)
        return out

    @staticmethod
    def switchback(pitch, direction=1):
        return seg(72, pitch, -70 * direction) + seg(72, pitch, 70 * direction)

    @staticmethod
    def jump(gap):
        return (
            seg(36, 16, 0, dict(boostPad=True, kicker=True))
            + seg(gap, 0, 0, dict(gap=True))
            + seg(60, GEN["LAND_PITCH"], 0)
        )

    @staticmethod
    def loopSet(radius):
        return seg(70, -2, 0) + [Seg(0, 0, 0, loop=True, radius=radius)] + seg(54, -7, 0, dict(boostPad=True))

    @staticmethod
    def spiral(turns, radius, pitch=-6):
        return seg(2 * math.pi * radius * turns, pitch, 360 * turns, dict(boostPad=True))

    @staticmethod
    def finishRun():
        return seg(70, -10, 0, dict(boostPad=True)) + seg(90, -4, 0) + seg(64, -1, 0)


def load_tracks(lua_path: Path, motifs) -> dict[str, list[Seg]]:
    """Pull every `id = "...", ... segments = chain({ ... })` block and eval it."""
    src = lua_path.read_text(encoding="utf-8")
    tracks: dict[str, list[Seg]] = {}
    for m in re.finditer(r'id = "(\w+)".*?segments = chain\(\{(.*?)\n\t\t\}\),', src, re.S):
        tid, body = m.group(1), m.group(2)
        body = re.sub(r"--[^\n]*", "", body)  # strip Lua comments
        body = re.sub(r"\{\s*([^{}]*?)\s*\}", lambda mm: "dict(" + mm.group(1).replace(" = ", "=") + ")", body)
        body = body.replace("true", "True").replace("false", "False")
        env = {name: getattr(motifs, name) for name in dir(motifs) if not name.startswith("_")}
        env["dict"] = dict
        parts = eval("[" + body + "]", {"__builtins__": {}}, env)  # noqa: S307 (trusted repo file)
        tracks[tid] = [s for part in parts for s in part]
    return tracks


# ============ generator mirror ============
@dataclass
class Step:
    x: float
    y: float
    z: float
    yaw: float
    pitch: float
    seg_index: int
    in_loop: bool = False


@dataclass
class Walk:
    steps: list[Step] = field(default_factory=list)
    jumps: list[dict] = field(default_factory=list)
    length: float = 0.0


def look(yaw: float, pitch: float):
    cp = math.cos(math.radians(pitch))
    return (-math.sin(yaw) * cp, math.sin(math.radians(pitch)), -math.cos(yaw) * cp)


def walk_track(segs: list[Seg], g=GEN) -> Walk:
    w = Walk()
    x, y, z, yaw, pitch = 0.0, float(g["START_Y"]), float(g["START_Z"]), 0.0, 0.0
    for i, s in enumerate(segs):
        if s.loop:
            r = s.radius or 90
            n = max(28, min(80, round(r * 0.7)))
            step_len = 2 * math.pi * r / n
            side = (g["ROAD_WIDTH"] + 12) / n
            for _ in range(n):
                pitch += 360 / n
                x += math.cos(yaw) * side
                z += -math.sin(yaw) * side
                lx, ly, lz = look(yaw, pitch)
                w.steps.append(Step(x + lx * step_len / 2, y + ly * step_len / 2, z + lz * step_len / 2, yaw, pitch, i, True))
                x, y, z = x + lx * step_len, y + ly * step_len, z + lz * step_len
                w.length += step_len
            pitch -= 360
            continue

        if s.gap:
            lip = (x, y, z, pitch)
            fx, fz = -math.sin(yaw), -math.cos(yaw)
            x, y, z = x + fx * s.length, y - g["GAP_DROP"], z + fz * s.length
            pitch = g["LAND_PITCH"]
            w.jumps.append(dict(seg=i, lip_pitch=lip[3], gap=s.length, drop=g["GAP_DROP"]))
            w.length += s.length
            continue

        n = max(1, math.ceil(s.length / g["STEP"]))
        if abs(s.yaw) / n > g["MAX_YAW_PER_STEP"]:
            n = math.ceil(abs(s.yaw) / g["MAX_YAW_PER_STEP"])
        step_len = s.length / n
        yaw_step = math.radians(s.yaw / n)
        max_dp = g["KICK_PITCH_DELTA_PER_STEP"] if s.kicker else g["MAX_PITCH_DELTA_PER_STEP"]
        for _ in range(n):
            pitch += max(-max_dp, min(max_dp, s.pitch - pitch))
            yaw += yaw_step / 2
            lx, ly, lz = look(yaw, pitch)
            w.steps.append(Step(x + lx * step_len / 2, y + ly * step_len / 2, z + lz * step_len / 2, yaw, pitch, i))
            x, y, z = x + lx * step_len, y + ly * step_len, z + lz * step_len
            yaw += yaw_step / 2
            w.length += step_len
    return w


# ============ checks ============
def jump_clearance(lip_pitch: float, gap: float, drop: float, k=KART) -> float:
    """Worst clearance (studs) over every plausible take-off speed, no glide."""
    worst = math.inf
    for v_in in range(0, k["MAX_SPEED"] + 1, 2):
        v = max(v_in, k["JUMP_LAUNCH_SPEED"])
        vx = v * math.cos(math.radians(lip_pitch))
        vy = v * math.sin(math.radians(lip_pitch)) + k["JUMP_LIFT"]
        if vx < 1:
            return -math.inf  # a kart that isn't moving forward clears nothing
        t = gap / vx
        y_at_landing = vy * t - 0.5 * k["AIR_GRAVITY"] * t * t
        worst = min(worst, y_at_landing + drop)
    return worst


def crossings(w: Walk, g=GEN) -> list[tuple[Step, Step, float]]:
    """Road steps from far-apart parts of the lap that occupy the same space."""
    cell = g["ROAD_WIDTH"]
    grid: dict[tuple[int, int], list[int]] = {}
    for idx, s in enumerate(w.steps):
        grid.setdefault((int(s.x // cell), int(s.z // cell)), []).append(idx)
    hits = []
    seen = set()
    for idx, s in enumerate(w.steps):
        cx, cz = int(s.x // cell), int(s.z // cell)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for j in grid.get((cx + dx, cz + dz), ()):
                    if j <= idx + 40:  # neighbours along the path always touch
                        continue
                    o = w.steps[j]
                    if s.in_loop and o.in_loop and s.seg_index == o.seg_index:
                        continue  # a loop overlapping itself vertically is the point
                    horiz = math.hypot(s.x - o.x, s.z - o.z)
                    vert = abs(s.y - o.y)
                    if horiz < g["ROAD_WIDTH"] * 0.9 and vert < CROSS_VERTICAL_CLEARANCE:
                        key = (s.seg_index, o.seg_index)
                        if key not in seen:
                            seen.add(key)
                            hits.append((s, o, vert))
    return hits


def lint(lua_path: Path = ROOT / "src/shared/Tracks.lua", motifs=Motifs, gen=GEN, kart=KART, verbose=True) -> bool:
    tracks = load_tracks(lua_path, motifs)
    ok_all = True
    for tid, segs in tracks.items():
        w = walk_track(segs, gen)
        problems = []
        for j in w.jumps:
            c = jump_clearance(j["lip_pitch"], j["gap"], j["drop"], kart)
            if c < MIN_JUMP_CLEARANCE:
                problems.append(f"JUMP seg{j['seg']}: lip {j['lip_pitch']:+.1f}deg gap {j['gap']} -> clearance {c:+.1f}")
        for s, o, vert in crossings(w, gen):
            problems.append(f"CROSS seg{s.seg_index} <-> seg{o.seg_index}: roads {vert:.1f} studs apart vertically")
        low = min(s.y for s in w.steps)
        if low < kart["FALL_Y"] + 150:
            problems.append(f"FALL road dips to y={low:.0f} (fall-respawn at {kart['FALL_Y']})")
        lap = w.length / CASUAL_AVG_SPEED
        if lap < 60:
            problems.append(f"LENGTH lap ~{lap:.0f}s < 60s")
        status = "OK  " if not problems else "FAIL"
        ok_all &= not problems
        if verbose:
            print(f"{status} {tid}: {w.length:5.0f} studs (~{lap:3.0f}s), {len(w.jumps)} jumps, lowest road y={low:.0f}")
            for p in problems:
                print(f"       - {p}")
    return ok_all


if __name__ == "__main__":
    sys.exit(0 if lint() else 1)
