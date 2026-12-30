"""packsim - races pretend people against the game's own Pack.lua, without Roblox.

Who wins how often, and by how much, for people of different pace: `pace` 1 is a clean run
(Challenges' gold is 1.04), and nobody drives the same twice. Each person races on through a
career, so what the game learns about them (Pack.learn) is part of it.

    python tools/packsim.py              careers of 24 races on four courses
    python tools/packsim.py --people 40  more people per pace

Exit code 1 if a pace ends up winning less or more often than WANTED once the game knows them.
"""
from __future__ import annotations
import re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHARED = ROOT / "src/shared"
WANTED = (40, 75)  # per cent of races won
PACES = [0.85, 0.95, 1.0, 1.05, 1.1, 1.16, 1.22, 1.28, 1.34]
COURSES = ["e1t1", "e1t3", "e2t1", "e4t3"]

SIM = r"""
math.randomseed(SEED)
local Shape, Spline, Pack = load_(node("TrackShape")), load_(node("SplineUtil")), load_(node("Pack"))
local rnd = math.random
local function gauss() return (rnd() + rnd() + rnd() + rnd() - 2) * 1.73 end -- about a standard one
local courses = {}
for id, gold in GOLDS do
	local s = Shape.walk(load_(node("Routes/" .. id)).segments, CFrame.new(0, 1100, 0))
	local p, u, h, c = {}, {}, {}, {}
	for i, m in s.marks do p[i], u[i], h[i], c[i] = m.cf * Vector3.new(0, 4, 0), m.cf.UpVector, m.half, m.curl or 0 end
	local line = Spline.new(p, 4, u, h, c)
	-- some courses suit people better than their gold time says
	table.insert(courses, { profile = Pack.profile(line, {}, {}, gold / 0.96), seconds = gold / 0.96, world = tonumber(id:sub(2, 2)), suits = 1 + 0.03 * gauss() })
end
local DT = 1 / 30
local function race(c, pace, shade, stars)
	local field = Pack.newField(c.profile, 7, c.world, shade)
	local me = Pack.newRacer()
	for i, r in field.rivals do Pack.lineUp(r, 0) end
	Pack.start(field, 0)
	local t, total, list = 0, c.profile.total, { me }
	local mood, second, moodAt = 0, 0, 0
	while me.dist < total - 25 and t < 200 do
		t += DT
		if t > moodAt then mood, moodAt = 0.07 * gauss(), t + 2 + rnd() * 3 end
		me.u += math.max(pace + mood, 0.3) * DT
		local before = me.dist
		while me.dist < total - 25 and Pack.timeAt(c.profile, me.dist) < me.u do me.dist += 1 end
		me.speed += ((me.dist - before) / DT - me.speed) * (1 - math.exp(-3.5 * DT))
		Pack.step(field, list, t, DT)
	end
	local place, gap = 1, math.huge
	for _, r in field.rivals do
		if r.dist > me.dist + 10 then place += 1 end
		gap = math.min(gap, math.abs(r.dist - me.dist))
	end
	return place, t, gap
end

local first, wins, podiums, n, close = 0, 0, 0, 0, 0
for _ = 1, PEOPLE do
	local form, stars = 0, 0
	for i = 1, RACES do
		local c = courses[rnd(#courses)]
		local pace = PACE * c.suits * (1 + 0.025 * gauss()) * (1 - 0.06 * math.max(0, 1 - i / 4)) -- learning
		local place, t, gap = race(c, pace, Pack.shadeFor and Pack.shadeFor(form, stars, 1) or -Pack.NEWCOMER * math.max(0, 1 - stars / Pack.GROWN), stars)
		if Pack.learn then form = Pack.learn(form, c.seconds, t) end
		stars += place <= 3 and rnd() < 0.7 and 4 - place or 0
		if i <= 3 then first += place == 1 and 1 or 0
		elseif i > 8 then
			n += 1
			wins += place == 1 and 1 or 0
			podiums += place <= 3 and 1 or 0
			close += gap < 60 and 1 or 0
		end
	end
end
print(string.format("%.2f %.0f %.0f %.0f %.0f", PACE, 100 * first / (PEOPLE * 3), 100 * wins / n, 100 * podiums / n, 100 * close / n))
"""


def main() -> int:
    people = int(sys.argv[sys.argv.index("--people") + 1]) if "--people" in sys.argv else 8
    golds = dict(re.findall(r"(e\dt\d) = ([\d.]+)", (SHARED / "Challenges.lua").read_text(encoding="utf-8")))
    src = (ROOT / "tools/lint_harness.luau").read_text(encoding="utf-8")
    src += "\nlocal Color3 = { fromRGB = function() return 0 end }\n"
    files = {n: SHARED / f"{n}.lua" for n in ["RouteKit", "TrackShape", "SplineUtil", "Tuning"] + [f"Routes/{i}" for i in COURSES]}
    files["Pack"] = ROOT / "src/server/Pack.lua"
    for name, path in files.items():
        body = path.read_text(encoding="utf-8").replace("--!strict", "")
        body = re.sub(r"^export type", "type", body, flags=re.M)
        body = re.sub(r"\b(Kit|RouteKit|TrackShape|SplineUtil)\.(Segment|Opts|Hazard|Route|Step|Mark|Fork|Shape|Spline)\b", "any", body)
        if name == "Pack":
            body = re.sub(r'^local ReplicatedStorage = .*$', "", body, flags=re.M)
            body = re.sub(r'require\(ReplicatedStorage.*WaitForChild\("(\w+)"\)\)', r'load_(node("\1"))', body)
        src += f'\nmodules["{name}"] = function(script, require)\n{body}\nend\n'
    table = "{" + ", ".join(f"{i} = {golds[i]}" for i in COURSES) + "}"

    def run(pace: float) -> str:
        sim = SIM
        for key, value in {"SEED": round(pace * 100), "GOLDS": table, "PEOPLE": people, "RACES": 24, "PACE": pace}.items():
            sim = re.sub(rf"\b{key}\b", str(value), sim)
        with tempfile.TemporaryDirectory() as tmp:
            f = Path(tmp) / "sim.luau"
            f.write_text(src + sim, encoding="utf-8")
            r = subprocess.run([str(ROOT / "bin/luau.exe"), "-O2", "--codegen", str(f)], capture_output=True, text=True)
        return r.stdout.strip() if r.returncode == 0 else "failed: " + (r.stdout + r.stderr)[:600]

    with ThreadPoolExecutor(4) as pool:
        rows = list(pool.map(run, PACES))
    bad = False
    print("pace  first 3 races won  later won  later top 3  a rival within 60 studs at the end")
    for row in rows:
        if row.startswith("failed"):
            print(row)
            return 1
        pace, first, wins, top, close = row.split()
        off = not WANTED[0] <= int(wins) <= WANTED[1]
        bad |= off
        print(f"{pace}  {first:>8}%  {wins:>14}%  {top:>9}%  {close:>10}%{'   <- outside the target' if off else ''}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
