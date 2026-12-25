"""masksim - flies the masks' hops and floats over the real courses, without Roblox.

Runs the game's own TrackShape, Routes, SplineUtil, Masks, MaskFlight, Nerve and Tuning in
bin/luau.exe. Every flight starts at a random place, speed and heading, with somebody
fidgeting at the stick, and comes down on the road pieces that TrackGen would build: not on
the line the flight was steered by, or this would only prove that the sums agree.

    python tools/masksim.py                    every course, 200 presses each of hop and float
    python tools/masksim.py e1t1 --presses 50

  dash     share of presses with no room to fly, which give a dash instead
  lost     share of ALL presses that would end off the road (the target is 2% at most)
  rail     came down with a side over the rail; the hover sorts that out, but it is not pretty
Exit code 1 if a course is over the target or a Nerve rule is wrong.
"""
from __future__ import annotations
import re, subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHARED = ROOT / "src/shared"
TARGET = 2.0

SIM = r"""
local Shape = load_(node("TrackShape"))
local Spline = load_(node("SplineUtil"))
local Masks = load_(node("Masks"))
local Flight = load_(node("MaskFlight"))
local Nerve = load_(node("Nerve"))
local T = load_(node("Tuning"))
local rnd = math.random
local HOVER = 1.5 + T.RideHeight + T.KartSize.Y / 2 -- a rig's middle over the middle of a road piece
local REACH = 1.5 + T.KartSize.Y / 2 + T.RideHeight + T.GroundRayMargin

-- ============ Nerve ============
local function same(what, a, b) if math.abs(a - b) > 1e-6 then print("BAD nerve: " .. what .. " is " .. a .. ", not " .. b) end end
local frog, hare, kettle = Masks.byId.bullfrog, Masks.byId.hare, Masks.byId.kettle
same("start", Nerve.start(frog), 50); same("hare start", Nerve.start(hare), 60)
same("skid 1", Nerve.skid(frog, 1), 7); same("skid 3", Nerve.skid(frog, 3), 20); same("kettle skid 1", Nerve.skid(kettle, 1), 10)
same("two tricks", Nerve.tricks(hare, 2), 20); same("five tricks, frog", Nerve.tricks(frog, 5), 39)
same("air", Nerve.air(1.4, false), 10); same("air with a trick", Nerve.air(1.4, true), 0); same("short air", Nerve.air(1, false), 0)
same("never over full", Nerve.add(95, 20), 100)

-- ============ courses ============
local function lineOf(marks, per)
	local p, u, h, c = {}, {}, {}, {}
	for i, m in marks do
		p[i], u[i], h[i], c[i] = m.cf * Vector3.new(0, 4, 0), m.cf.UpVector, m.half, m.curl or 0
	end
	return Spline.new(p, per, u, h, c)
end

local function course(id)
	local s = Shape.walk(load_(node("Routes/" .. id)).segments, CFrame.new(0, 1100, 0))
	local main = lineOf(s.marks, 4)
	local lines, gaps = { main }, {}
	for _, f in s.forks do table.insert(lines, lineOf(f.marks, 3)) end
	for i, g in s.gaps do gaps[i] = { cf = g.cf, length = g.length } end
	local surveys = {}
	for i, l in lines do surveys[i] = Flight.survey(l, lines, i == 1 and gaps or {}, i == 1) end
	local cells = {}
	for _, step in s.steps do
		local p = step.mid.Position
		local k = (p.X // 60) * 10007 + p.Z // 60
		cells[k] = cells[k] or {}
		table.insert(cells[k], step)
	end
	return { main = main, lines = lines, surveys = surveys, cells = cells }
end

-- the road piece under (or just above) a rig
local function touching(c, at)
	local cx, cz = at.X // 60, at.Z // 60
	for x = cx - 1, cx + 1 do
		for z = cz - 1, cz + 1 do
			for _, step in c.cells[x * 10007 + z] or {} do
				local d = at - step.mid.Position
				if math.abs(d.Y) < 60 then
					local p = step.mid:PointToObjectSpace(at)
					if math.abs(p.X) < step.half + 1 and math.abs(p.Z) < step.length / 2 + 1.5 and p.Y > -4.5 and p.Y < REACH then
						return step, p
					end
				end
			end
		end
	end
	return nil
end

local function fly(c, move, dt)
	local onFork = #c.lines > 1 and rnd() < 0.12
	local which = onFork and rnd(2, #c.lines) or 1
	local line = c.lines[which]
	local d = rnd() * (line.total - 20) + 5
	local f = { survey = c.surveys[which], hint = nil, yaw = nil, next = nil, nextAt = 0 }
	if onFork then
		f.next, f.nextAt = c.surveys[1], (c.main:NearestDist(line:PosAt(line.total)))
	end
	local rig = 1 + rnd() * 0.315
	local speed = math.max(45 + rnd() * 95, (move.cap or 0) * rig * 0.92)
	local way, up = line:TangentAt(math.min(d, line.total - 5)), line:UpAt(d)
	local side = way:Cross(up)
	local at = line:PosAt(d) - up * 0.5 + side * ((rnd() * 2 - 1) * (line:HalfAt(d) - 4))
	local turned = (rnd() * 2 - 1) * math.rad(25)
	local heading = math.atan2(-way.X, -way.Z) + turned
	local inAir = rnd() < 0.15
	local vy, rise = math.max(way.Y * speed, 0) + move.up, move.up
	if inAir then
		at += Vector3.new(0, 4 + rnd() * 14, 0)
		rise = move.kind == "hop" and Masks.AIR_HOP or 0
		vy = math.max(-20 + rnd() * 40, 0) + rise
	end
	for i, s in f.survey.line.samples do -- the hint the game would have
		if f.survey.line.cumDist[i] <= d then f.hint = i end
	end
	local base, flies = vy - rise, false
	for _, share in Masks.RISES do
		f.low, vy = share < 1, base + rise * share
		flies = Flight.mayFly(f, at, move, vy, speed, T.AirGravity)
		for i, p in flies and Flight.path(f, at, vy, move.fall, move.seconds, speed, T.AirGravity) or {} do -- what the game looks along for beams
			local step, off = touching(c, p)
			if i > 1 and step and off.Y < 3.5 then flies = false; break end -- the ball it sends is 2.5 across the middle
		end
		if flies then break end
	end
	if not flies then return "dash" end
	local glides, cut = rnd() < 0.3, false
	local stick, stickFor, t = 0, 0, 0
	while t < 12 do
		t += dt
		stickFor -= dt
		if stickFor <= 0 then stick, stickFor = rnd(-1, 1) * (rnd() < 0.5 and 1 or rnd()), 0.2 + rnd() * 0.8 end
		cut = cut or t >= move.seconds or Flight.mustLand(f, at, vy, speed, T.AirGravity)
		local rate = math.rad(move.kind == "float" and T.SteerRateDeg or T.MaskHopSteerDeg)
		heading -= stick * rate * dt
		local flat
		heading, flat = Flight.follow(f, at, heading, speed, stick ~= 0, dt)
		vy = math.max(vy - T.AirGravity * dt, -T.AirMaxFallSpeed)
		if not cut then
			if move.fall then vy = math.max(vy, -move.fall) end
			if glides then vy = math.max(vy, -T.GlideFallSpeed) end
		end
		at += Vector3.new(flat.X, vy, flat.Z) * dt
		local step, p = touching(c, at)
		if step and (t > 0.25 or p.Y < 0) then
			if p.Y < -0.5 then return "overhead" end
			local _, _, height = Flight.place(f, at)
			if math.abs(height) > 14 then return "wrong road" end
			if step.mid.UpVector.Y < 0.55 or step.curl > 0.002 then return "on a wall" end
			local along = flat.Unit:Dot((step.mid.LookVector * Vector3.new(1, 0, 1)).Unit)
			if along < 0.6 then return "sideways" end
			return math.abs(p.X) > step.half - 3 and "rail" or "ok", t
		end
		local _, _, height = Flight.place(f, at)
		if height < -40 then return "fell" end
	end
	return "never down"
end

local BAD = { "overhead", "wrong road", "on a wall", "sideways", "fell", "never down" }
for _, id in IDS do
	math.randomseed(7)
	local c = course(id)
	for _, name in { "bullfrog", "thistle" } do
		local move, n, air = Masks.byId[name].move, {}, 0
		for _ = 1, PRESSES do
			local how, t = fly(c, move, 1 / (rnd() < 0.3 and 20 or 45))
			n[how] = (n[how] or 0) + 1
			air += t or 0
		end
		local lost, why = 0, {}
		for _, b in BAD do
			if n[b] then lost += n[b]; table.insert(why, b .. " " .. n[b]) end
		end
		local landed = (n.ok or 0) + (n.rail or 0)
		print(string.format("%s %-5s dash %3.0f%%  lost %4.1f%%  rail %4.1f%%  in the air %.1f s  %s", id, move.kind, 100 * (n.dash or 0) / PRESSES, 100 * lost / PRESSES, 100 * (n.rail or 0) / PRESSES, air / math.max(landed, 1), table.concat(why, ", ")))
	end
end
"""


def main() -> int:
    args = sys.argv[1:]
    presses = 200
    if "--presses" in args:
        i = args.index("--presses")
        presses = int(args[i + 1])
        del args[i:i + 2]
    ids = args or sorted(p.stem for p in (SHARED / "Routes").glob("*.lua"))
    names = ["RouteKit", "TrackShape", "SplineUtil", "Masks", "MaskFlight", "Nerve", "Tuning"] + [f"Routes/{i}" for i in ids]
    src = (ROOT / "tools/lint_harness.luau").read_text(encoding="utf-8")
    src += "\nlocal Color3 = { fromRGB = function() return 0 end }\n"
    for name in names:
        body = (SHARED / f"{name}.lua").read_text(encoding="utf-8").replace("--!strict", "")
        body = re.sub(r"^export type", "type", body, flags=re.M)
        body = re.sub(r"\b(Kit|RouteKit|TrackShape|SplineUtil|Masks)\.(Segment|Opts|Hazard|Route|Step|Mark|Fork|Shape|Spline|Move|MaskDef)\b", "any", body)
        src += f'\nmodules["{name}"] = function(script, require)\n{body}\nend\n'
    src += SIM.replace("in IDS do", "in {" + ",".join(f'"{i}"' for i in ids) + "} do").replace("PRESSES", str(presses))
    exe = ROOT / "bin/luau.exe"
    if not exe.exists():
        sys.exit("bin/luau.exe is missing: nothing was flown")
    with tempfile.TemporaryDirectory() as tmp:
        file = Path(tmp) / "run.luau"
        file.write_text(src, encoding="utf-8")
        run = subprocess.run([str(exe), "-O2", "--codegen", str(file)], capture_output=True, text=True, encoding="utf-8")
    print(run.stdout, end="")
    if run.returncode or run.stderr.strip():
        sys.exit("luau failed:\n" + run.stderr[-1500:])
    over = [l for l in run.stdout.splitlines() if (m := re.search(r"lost +([\d.]+)%", l)) and float(m.group(1)) > TARGET]
    return 1 if over or "BAD" in run.stdout else 0


if __name__ == "__main__":
    sys.exit(main())
