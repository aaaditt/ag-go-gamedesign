"""tracklint - checks and draws every course without Roblox Studio.

It runs the game's own src/shared/TrackShape.lua and Routes/*.lua in the Luau runtime
(bin/luau.exe, from github.com/luau-lang/luau releases), so what it sees is what gets built.

    python tools/tracklint.py                 check all courses (exit code 1 if any fails)
    python tools/tracklint.py e1t1 e1t2       only these
    python tools/tracklint.py e1t1 --draw DIR also draw DIR/e1t1.png: map, side view, 3D view

  JUMP   can a rig leaving the lip clear the gap at every speed?
  CROSS  does the road run through an earlier piece of itself?
  FALL   does it dip near the fall-respawn height?
  TIME   too short or too long?
  EASE   does it still lean, or have another width, where a jump, loop or shortcut needs it flat?
  FORK   does a shortcut save time, stay clear of other roads and slope sensibly?
  PLACE  do hazards stand at places that exist?
"""
from __future__ import annotations
import json, math, re, subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHARED = ROOT / "src/shared"
AIR_GRAVITY, LAUNCH, TOP_SPEED = 80, 70, 126  # Tuning.lua
FALL_Y, AVERAGE = -120, 78  # studs/s of a clean run
FALL_BELOW_NODE = 70
CLEARANCE = 16


def shapes(ids):
    src = (ROOT / "tools/lint_harness.luau").read_text(encoding="utf-8")
    files = {"RouteKit": SHARED / "RouteKit.lua", "TrackShape": SHARED / "TrackShape.lua"}
    files |= {f"Routes/{i}": SHARED / f"Routes/{i}.lua" for i in ids}
    for name, path in files.items():
        body = re.sub(r"^export type", "type", path.read_text(encoding="utf-8"), flags=re.M).replace("--!strict", "")
        body = re.sub(r"\b(Kit|RouteKit|TrackShape)\.(Segment|Opts|Hazard|Route|Step|Mark|Fork|Shape)\b", "any", body)
        src += f'\nmodules["{name}"] = function(script, require)\n{body}\nend\n'
    src += """
local function q(s) return '"' .. s .. '"' end
local function n(x) return string.format("%.3f", x) end
local Shape = load_(node("TrackShape"))
for _, id in IDS do
	local ok, why = pcall(function()
		local route = load_(node("Routes/" .. id))
		local s = Shape.walk(route.segments, CFrame.new(0, 1100, 0))
		local o = {}
		for i, t in s.steps do
			local p, r, u = t.mid.Position, t.mid.RightVector, t.mid.UpVector
			o[i] = "[" .. table.concat({ n(p.X), n(p.Y), n(p.Z), n(r.X), n(r.Y), n(r.Z), n(t.half), n(t.length), n(t.pitch), n(t.roll), n(t.seg), n(t.fork or 0), t.kind == "loop" and "1" or t.kind == "ramp" and "2" or "0", n(u.Y), n(t.run), n(t.yaw), t.open[1] and "1" or "0", t.open[2] and "1" or "0" }, ",") .. "]"
		end
		local g = {}
		for i, t in s.gaps do g[i] = "[" .. n(t.cf.Position.X) .. "," .. n(t.cf.Position.Y) .. "," .. n(t.cf.Position.Z) .. "," .. n(t.length) .. "," .. n(t.drop) .. "," .. (t.cannon and "1" or "0") .. "]" end
		local pl = {}
		for name, t in s.places do table.insert(pl, "[" .. q(name) .. "," .. t.step .. "]") end
		local f = {}
		for i, t in s.forks do f[i] = "[" .. q(t.name) .. "," .. n(t.from) .. "," .. n(t.to) .. "," .. n(t.length) .. "," .. t.first .. "," .. t.last .. "]" end
		local h = {}
		for i, t in route.hazards or {} do h[i] = "[" .. q(t.kind) .. "," .. q(t.at) .. "," .. n(t.along or 0) .. "]" end
		local nodes = {}
		for i, t in s.nodes do nodes[i] = n(t.Position.Y) end
		print(q(id) .. ':{"steps":[' .. table.concat(o, ",") .. '],"gaps":[' .. table.concat(g, ",") .. '],"places":[' .. table.concat(pl, ",") .. '],"forks":[' .. table.concat(f, ",") .. '],"hazards":[' .. table.concat(h, ",") .. '],"main":' .. s.mainSteps .. ',"alts":' .. #s.alts .. ',"length":' .. n(s.length) .. "}")
	end)
	if not ok then print(q(id) .. ':{"error":' .. q((tostring(why):gsub('[\\\\"\\n]', " "))) .. "}") end
end
"""
    src = src.replace("in IDS do", "in {" + ",".join(f'"{i}"' for i in ids) + "} do")
    with tempfile.TemporaryDirectory() as tmp:
        file = Path(tmp) / "run.luau"
        file.write_text(src, encoding="utf-8")
        run = subprocess.run([str(ROOT / "bin/luau.exe"), str(file)], capture_output=True, text=True, encoding="utf-8")
    if run.returncode or run.stderr.strip():
        sys.exit("luau failed:\n" + run.stdout[-1500:] + run.stderr[-1500:])
    return json.loads("{" + ",".join(run.stdout.strip().splitlines()) + "}")


X, Y, Z, RX, RY, RZ, HALF, LEN, PITCH, ROLL, SEG, FORK, KIND, UP, RUN, YAW, OPENL, OPENR = range(18)


def clears(pitch, gap, drop):
    worst = math.inf
    for v in range(LAUNCH, TOP_SPEED + 1, 2):
        vx, vy = v * math.cos(math.radians(pitch)), v * math.sin(math.radians(pitch))
        t = gap / vx
        worst = min(worst, vy * t - AIR_GRAVITY * t * t / 2 + drop)
    return worst


def check(d):
    out, steps, main = [], d["steps"], d["main"]
    seconds = d["length"] / AVERAGE
    if not 45 <= seconds <= 95:
        out.append(f"TIME   about {seconds:.0f} s; keep it between 45 and 95")
    gaps = iter(d["gaps"])
    for i in range(main - 1):
        a, b = steps[i], steps[i + 1]
        if a[RUN] != b[RUN]:
            g = next(gaps)
            c = 99 if g[5] else clears(a[PITCH], g[3], g[4])
            if a[KIND] != 2:
                out.append(f"JUMP   seg {a[SEG]:.0f}: a gap without a ramp")
            if c < 3:
                out.append(f"JUMP   seg {a[SEG]:.0f}: gap {g[3]:.0f} drop {g[4]:.0f} misses by {3 - c:.1f} studs")
            if g[5] and not (150 <= g[3] <= 420 and 0 <= g[4] <= 260):
                out.append(f"JUMP   seg {a[SEG]:.0f}: a cannon reaches 150 to 420 studs and 0 to 260 down")
            if g[4] > FALL_BELOW_NODE - 14 and not g[5]:
                out.append(f"JUMP   seg {a[SEG]:.0f}: a drop over {FALL_BELOW_NODE - 14} counts as falling off")
        if b[KIND] in (1, 2) and a[KIND] == 0 and (abs(abs(a[ROLL]) % 180) > 5 or (b[KIND] == 1 and (abs(a[HALF] - 28) > 1 or abs(a[PITCH]) > 8))):
            out.append(f"EASE   seg {b[SEG]:.0f}: road before it leans {a[ROLL]:.0f}, is {2 * a[HALF]:.0f} wide, slopes {a[PITCH]:.0f}; put a flat run of 60+ first")
    cell, grid, seen = 60, {}, set()
    for i, s in enumerate(steps):
        grid.setdefault((int(s[X] // cell), int(s[Z] // cell)), []).append(i)
    fork_ranges = {k + 1: f for k, f in enumerate(d["forks"])}
    along, total, flown = [], 0, iter(d["gaps"])
    for i, s in enumerate(steps[:main]):
        if i and steps[i - 1][RUN] != s[RUN]:
            total += next(flown)[3]
        along.append(total)
        total += s[LEN]
    for i, s in enumerate(steps):
        cx, cz = int(s[X] // cell), int(s[Z] // cell)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for j in grid.get((cx + dx, cz + dz), ()):
                    if j <= i + (24 if steps[j][FORK] == s[FORK] else 0):
                        continue
                    o = steps[j]
                    if s[KIND] == 1 and o[KIND] == 1 and s[SEG] == o[SEG]:
                        continue
                    if o[FORK] and not s[FORK]:
                        f = fork_ranges[int(o[FORK])]
                        if f[1] - 90 <= along[i] <= f[2] + 90 and abs(s[Y] - o[Y]) < 12:
                            continue
                    if math.hypot(s[X] - o[X], s[Z] - o[Z]) < (s[HALF] + o[HALF]) * 0.9 and abs(s[Y] - o[Y]) < CLEARANCE:
                        key = (s[SEG], o[SEG])
                        if key not in seen:
                            seen.add(key)
                            out.append(f"CROSS  seg {s[SEG]:.0f} and seg {o[SEG]:.0f}: {abs(s[Y] - o[Y]):.0f} studs apart in height at x={s[X]:.0f} z={s[Z]:.0f}")
    if any(s[Z] > 200 and abs(s[X]) < 700 for s in steps):
        out.append("LOBBY  the road runs back behind the start (z over 200), where the yard is")
    if max(max(abs(s[X]), abs(s[Z])) for s in steps) > 3000:
        out.append("FAR    more than 3000 studs from the start")
    low = min(s[Y] for s in steps)
    if low < FALL_Y + 150:
        out.append(f"FALL   lowest road at y={low:.0f}")
    for f in d["forks"]:
        name, start, end, length, first, last = f
        long_way = end - start
        if not 0.62 <= length / long_way <= 0.95:
            out.append(f"FORK   {name}: {length:.0f} studs against {long_way:.0f} the long way; aim for 0.65 to 0.93 of it")
        part = steps[int(first) - 1:int(last)]
        steep = [s[PITCH] for s in part]
        if min(steep) < -30 or max(steep) > 8:
            out.append(f"FORK   {name}: slopes from {min(steep):.0f} to {max(steep):.0f} degrees; keep it between -30 and 8")
        shut = [s for s in part if not s[OPENL] and not s[OPENR]]
        if sum(s[LEN] for s in shut) < 120:
            out.append(f"FORK   {name}: hardly leaves the main road; bend the main road further out")
        a, b = steps[max(0, next(i for i, v in enumerate(along) if v >= start) - 1)], steps[min(main - 1, next((i for i, v in enumerate(along) if v >= end), main - 1))]
        for s, where in ((a, "split"), (b, "merge")):
            if abs(s[ROLL]) > 5 or abs(s[HALF] - 28) > 6:
                out.append(f"EASE   {name}: at the {where} the road leans {s[ROLL]:.0f} and is {2 * s[HALF]:.0f} wide; put a straight run of 60+ there")
    places = {p[0] for p in d["places"]}
    for kind, at, _ in d["hazards"]:
        if at not in places:
            out.append(f"PLACE  {kind} at unknown place {at}")
    return out


def draw(name, d, where):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    import numpy as np
    from matplotlib.collections import PolyCollection
    from mpl_toolkits.mplot3d.art3d import Poly3DCollection
    steps, main = d["steps"], d["main"]
    a = np.array(steps)
    fig = plt.figure(figsize=(20, 13))
    top = fig.add_subplot(2, 2, 1)
    side = fig.add_subplot(2, 1, 2)
    solid = fig.add_subplot(2, 2, 2, projection="3d")
    flat_, deep, colours = [], [], []
    shade = plt.cm.viridis((a[:, Y] - a[:, Y].min()) / np.ptp(a[:, Y]))
    for i, s in enumerate(a):
        r = s[RX:RZ + 1] * s[HALF]
        p = s[X:Z + 1]
        nxt = a[i + 1][X:Z + 1] if i + 1 < len(a) and a[i + 1][RUN] == s[RUN] else p + (p - a[i - 1][X:Z + 1])
        q = nxt
        r2 = a[i + 1][RX:RZ + 1] * a[i + 1][HALF] if i + 1 < len(a) and a[i + 1][RUN] == s[RUN] else r
        quad = [p - r, p + r, q + r2, q - r2]
        flat_.append([(v[0], -v[2]) for v in quad])
        deep.append([(v[0], -v[2], v[1]) for v in quad])
        colours.append("#ff7a30" if s[FORK] else shade[i])
    top.add_collection(PolyCollection(flat_, facecolors=colours, edgecolors="none"))
    top.autoscale(); top.set_aspect("equal"); top.set_title(f"{name}: from above, start at 0,0 (orange: shortcuts)")
    solid.add_collection3d(Poly3DCollection(deep, facecolors=colours, edgecolors="none"))
    solid.set_xlim(a[:, X].min(), a[:, X].max()); solid.set_ylim((-a[:, Z]).min(), (-a[:, Z]).max()); solid.set_zlim(a[:, Y].min(), a[:, Y].max())
    solid.set_box_aspect((np.ptp(a[:, X]) + 1, np.ptp(a[:, Z]) + 1, np.ptp(a[:, Y]) * 1.3 + 1)); solid.view_init(28, -60)
    m = a[:main]
    dist = np.cumsum(m[:, LEN])
    side.plot(dist, m[:, Y], lw=2, label="height"); side.set_xlabel("studs driven")
    twin = side.twinx()
    twin.plot(dist, m[:, ROLL], color="tab:red", lw=1, label="lean (deg)"); twin.plot(dist, m[:, HALF] * 2, color="tab:green", lw=1, label="width")
    twin.legend(loc="lower left"); side.legend(loc="upper right")
    for place, step in d["places"]:
        i = min(int(step), len(a)) - 1
        top.annotate(place, (a[i][X], -a[i][Z]), fontsize=9, color="crimson")
        if i < main:
            side.annotate(place, (dist[i], a[i][Y]), fontsize=9, color="crimson", rotation=45)
    fig.tight_layout(); Path(where).mkdir(parents=True, exist_ok=True)
    fig.savefig(Path(where) / f"{name}.png", dpi=62); plt.close(fig)


def main():
    args = sys.argv[1:]
    where = None
    if "--draw" in args:
        i = args.index("--draw")
        where = args[i + 1]
        del args[i:i + 2]
    ids = args or sorted(p.stem for p in (SHARED / "Routes").glob("*.lua"))
    good = True
    for name, d in shapes(ids).items():
        if "error" in d:
            print(f"FAIL {name}: {d['error']}"); good = False
            continue
        bad = check(d)
        good &= not bad
        forks = ", ".join(f"{f[0]} saves {f[2] - f[1] - f[3]:.0f} studs" for f in d["forks"])
        print(f"{'FAIL' if bad else 'OK  '} {name}: {d['length']:5.0f} studs, about {d['length'] / AVERAGE:.0f} s, {len(d['gaps'])} jumps, lowest y={min(s[Y] for s in d['steps']):.0f}" + (f", shortcuts: {forks}" if forks else ""))
        for b in bad:
            print("       " + b)
        if where:
            draw(name, d, where)
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
