"""test_upgrades - proves that every upgrade of every part does something you can notice.

Runs the game's own KartParts, Knacks, Tuning and courses in bin/luau.exe, and checks:
  * each level of each part makes at least one of the two things its Workshop card shows
    NOTICE better, in the starter rig and in a rig that is at top level everywhere else, and
    makes nothing worse
  * levels 3 and 5 bring a knack that changes how the rig drives
  * a part you pay for is better at what it is for than the starter part of the same level
  * a full set is quicker down every course, but no rig, driven without a fault, averages
    more than RaceState lets anybody average, or goes faster than a maxed rig always could
  * KartModel can build every part at every level with modest numbers of pieces, and what the
    levels add never gets into the box a topper stands in (test_toppers, at top level)

Times are from a simple model of KartController's speed rules (no steering), so they are good
for comparing rigs with each other and not for medals.

    python tools/test_upgrades.py
"""
from __future__ import annotations
import re, subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import test_toppers  # noqa: E402

SHARED = ROOT / "src/shared"
COURSES = [f"e{w}t{o}" for w in (1, 2, 3, 4) for o in (1, 2, 3)]

DRIVE = r"""
local Shape, Spline = load_(node("TrackShape")), load_(node("SplineUtil"))
local T, Parts, Knacks = load_(node("Tuning")), load_(node("KartParts")), load_(node("Knacks"))
local NOTICE = 0.05 -- a twentieth better, at the least
local bad, checks = 0, 0
local function check(what, ok) checks += 1; if not ok then bad += 1; if bad < 40 then print("FAIL " .. what) end end end

-- ============ rigs ============
local function rigFor(stat, level) -- the best part for one stat in every slot; nil: the starter rig
	local loadout, levels = table.clone(Parts.DEFAULT_LOADOUT), {}
	for _, slot in Parts.SLOTS do
		for _, p in stat and Parts.bySlot[slot] or {} do
			if (p.mods[stat] or 0) > (Parts.byId[loadout[slot]].mods[stat] or 0) then loadout[slot] = p.id end
		end
		levels[loadout[slot]] = level
	end
	return loadout, levels
end

-- ============ every level of every part ============
local function facts(slot, loadout, levels)
	return Knacks.facts(slot, Parts.computeStats(loadout, levels), Knacks.work(loadout, levels))
end
local function climb(slot, part, loadout, levels, rig)
	for level = 1, Parts.MAX_LEVEL - 1 do
		local name = ("%s %d to %d in %s"):format(part.id, level, level + 1, rig)
		levels[part.id] = level
		local before, was, works = facts(slot, loadout, levels), Parts.computeStats(loadout, levels), Knacks.work(loadout, levels)
		levels[part.id] = level + 1
		local after, is, will = facts(slot, loadout, levels), Parts.computeStats(loadout, levels), Knacks.work(loadout, levels)
		local most = 0
		for i, f in before do
			local gain = f.less and f.value / after[i].value - 1 or after[i].value / f.value - 1
			check(name .. ": worse " .. f.label, gain >= -1e-9)
			most = math.max(most, f.words ~= after[i].words and gain or 0)
		end
		check(("%s: only %.1f%%"):format(name, most * 100), most >= NOTICE)
		for _, s in Parts.STATS do check(name .. ": less " .. s, is[s] > was[s] - 1e-9) end
		check(name .. ": rating", is.rating > was.rating)
		if Knacks.of(slot, level + 1) then
			local new = 0
			for k, v in will do if works[k] ~= v then new += 1 end end
			check(name .. ": the knack does nothing", new >= 2) -- it, and what grows with every level
			check(name .. ": too long a text", #Knacks.of(slot, level + 1).text <= 95)
		end
	end
end
for _, slot in Parts.SLOTS do
	for _, part in Parts.bySlot[slot] do
		for _, stat in { "none", "topSpeed", "accel", "handling", "drift", "air", "tough" } do
			local loadout, levels = rigFor(stat ~= "none" and stat or nil, stat == "none" and 1 or 5)
			loadout[slot] = part.id
			climb(slot, part, loadout, levels, stat == "none" and "the starter rig" or "a full " .. stat .. " rig")
		end
		-- worth its price: beats the starter part at its own game, if it plays that game
		local starter = Parts.bySlot[slot][1]
		local main = Parts.mainOf[part.id]
		if part ~= starter and main == Parts.mainOf[starter.id] then
			for level = 1, 5 do
				local a = Parts.computeStats({ [slot] = part.id }, { [part.id] = level })[main]
				local b = Parts.computeStats({}, { [starter.id] = level })[main]
				check(("%s at %d is no better than the %s"):format(part.id, level, starter.id), a > b)
			end
		end
	end
end

-- ============ down the hill ============
local function course(id)
	local s = Shape.walk(load_(node("Routes/" .. id)).segments, CFrame.new(0, 1100, 0))
	local p, u, h, c = {}, {}, {}, {}
	for i, m in s.marks do p[i], u[i], h[i], c[i] = m.cf * Vector3.new(0, 4, 0), m.cf.UpVector, m.half, m.curl or 0 end
	local line = Spline.new(p, 4, u, h, c)
	local road = { total = line.total, down = {}, up = {}, bend = {}, pad = {} }
	for i = 0, math.ceil(line.total / 5) + 1 do
		local d = math.min(i * 5, line.total - 5)
		local t = line:TangentAt(d)
		road.down[i], road.up[i] = -t.Y, line:UpAt(d).Y
		road.bend[i] = (line:TangentAt(math.min(d + 20, line.total - 5)) - t).Magnitude / 20
	end
	for _, pad in s.pads do
		if pad.first <= s.mainSteps then road.pad[math.floor((line:NearestDist(pad.cf.Position)) / 5)] = true end
	end
	local at = {}
	for _, g in s.gaps do if not g.cannon then at[math.floor((line:NearestDist(g.cf.Position)) / 5)] = true end end
	road.gap = at
	return road
end

local DT = 1 / 60
-- sharp: a faultless driver with every skid, trick and loop. Otherwise somebody who skids a
-- little and meets trouble every MISHAP seconds.
local MISHAP = 9
local function drive(road, stats, work, sharp)
	local base = Knacks.ceiling(stats.topSpeed)
	local scale = math.max(base / T.DownhillMaxSpeed, 1)
	local d, t, v, lift = 0, 0, T.LaunchMaxSpeed, 1
	local boost, cap = T.LaunchSurgeTime, T.LaunchSurge
	local charge, inLoop, last, top = 0, false, -1, 0
	local trouble, kind, stall, scrape, regain, wind = MISHAP, 0, 0, 0, 0, false
	local function paced(x) return d > T.PaceMost * math.max(t, 10) and math.min(x, T.PaceMost) or x end
	local function stage(n, lasts)
		local kicked = paced(math.min(v + T.DriftBoostKick[n], T.DriftBoostCeiling * scale))
		cap = math.max(paced(T.DriftBoostSpeeds[n] * scale), kicked, boost > 0 and cap or 0)
		boost = math.max(boost, T.DriftBoostDurations[n] * lasts)
		v = math.max(v, cap * 0.92, kicked)
	end
	while d < road.total - 10 and t < 300 do
		t += DT
		local i = math.floor(d / 5)
		local down, up = road.down[i], road.up[i]
		if i ~= last then
			last = i
			if road.pad[i] then
				cap = math.max(boost > 0 and cap or 0, paced(base * T.BoostPadLift))
				boost, v = math.max(boost, T.BoostPadDuration * work.padLasts), math.max(v, cap)
			end
			if road.gap[i] then stage(math.min((sharp and 2 or 1) + (work.showOff and 1 or 0), 3), work.trickLasts) end
		end
		boost -= DT
		if boost <= 0 then cap = 0 end
		if not sharp and t > trouble then
			trouble, kind = t + MISHAP, kind % 5 + 1
			if kind == 1 then scrape = 1
			elseif kind == 2 then v = 36
			elseif kind == 3 then stall, wind, boost, regain = 0.9 / stats.tough * work.shrug, work.secondWind, 0, v * 0.8
			elseif kind == 4 then if work.ram then stage(1, 1) else v *= Knacks.smashKeeps(stats.tough, work) end
			else t += 1; regain, v, boost = math.max(v, 72), v * (work.secondWind and T.Work.WindRescue or T.RespawnSpeedFraction), 0 end
		end
		local slope = down * 26
		slope = slope < 0 and slope * T.UphillDecelFactor or slope * (1 + (stats.accel - 1) * 0.5)
		local a = slope
		if v < T.EngineTopSpeed * stats.topSpeed then a += T.EngineAccel * stats.accel * work.pickup
		elseif slope > -3 and v < base * lift then a = math.max(a, T.CatchUpAccel * stats.accel * work.pickup) end
		local before = v
		v += a * DT
		if scrape > 0 then scrape -= DT; if v > 36 then v = math.max(36, v - 26 * work.railCost * DT) end end
		if stall > 0 then stall -= DT; v = math.max(math.min(v, 26), v - 90 * DT)
		elseif wind then wind = false; stage(1, 1)
		elseif regain > 0 then if v >= regain then regain = 0 else v = math.min(v + T.RegainRate * work.pickup * DT, regain) end end
		local steep, falling = math.clamp((down - T.SlopeRange[1]) / (T.SlopeRange[2] - T.SlopeRange[1]), 0, 1), math.clamp((down - 0.5) / 0.4, 0, 1)
		local want = work.gentle + (T.SlopeCeiling[2] - work.gentle) * steep + T.PlungeLift * falling
		lift += (want - lift) * (1 - math.exp(-(want > lift and falling > 0 and 5 or 1.2) * DT))
		cap = paced(cap)
		local most = math.max(boost > 0 and cap or 0, base * lift)
		if v > most then v = math.max(most, math.min(v, before) - (t < 3.5 and T.LaunchSettle or T.BoostFade * work.fade) * DT) end
		local soft = math.max(boost > 0 and cap or 0, slope > 0.5 and base * lift or T.EngineTopSpeed * stats.topSpeed)
		if v > soft then v = math.max(soft, v - T.ExcessDecay * DT) end
		if up < 0.85 then
			if up < -0.5 then inLoop = true end
			v = math.max(v, math.min(before + T.LoopPull * DT, T.LoopSpeed))
		elseif inLoop and up > 0.9 then
			inLoop = false
			cap = math.max(boost > 0 and cap or 0, paced(base * (sharp and T.LoopPerfectLift or T.LoopExitLift)))
			boost, v = math.max(boost, (sharp and T.LoopPerfectDuration or T.LoopExitDuration) * work.padLasts), math.max(v, cap)
		end
		if road.bend[i] > 0.004 and up > 0.7 then
			charge += DT * math.max(sharp and T.DriftChargeSteerBonus or 0.85, work.charge) * stats.drift
			local n = sharp and 3 or 1
			if charge > T.DriftStageTimes[n] then charge = sharp and 0 or -1.5; if n == 1 and work.doubleSpark then stage(2, work.skidLasts * T.Work.SparkUp) else stage(n, work.skidLasts) end end
		else charge = math.min(charge, 0) end
		top = math.max(top, t > 3 and v or 0)
		d += v * DT
	end
	return t, road.total / t, top
end

local roads = {}
for _, id in COURSES do roads[id] = course(id) end
local function mean(loadout, levels, sharp)
	local stats, work = Parts.computeStats(loadout, levels), Knacks.work(loadout, levels)
	local sum, average, top = 0, 0, 0
	for _, id in COURSES do
		local t, a, v = drive(roads[id], stats, work, sharp)
		sum += t / #COURSES
		average, top = math.max(average, a), math.max(top, v)
	end
	return sum, average, top
end
local stock = mean(rigFor(nil, 1))
print(("everyday driving, mean of %d courses: the starter rig takes %.1f s"):format(#COURSES, stock))
for _, slot in Parts.SLOTS do
	local row = {}
	local before = stock
	for level = 2, 5 do
		local t = mean(Parts.DEFAULT_LOADOUT, { [Parts.DEFAULT_LOADOUT[slot]] = level })
		check(slot .. " level " .. level .. " is slower", t <= before + 0.05)
		before = t
		row[level - 1] = ("%5.2f"):format(stock - t)
	end
	print(("  %-7s saves %s s at levels 2 to 5"):format(slot, table.concat(row, " ")))
end
for _, id in COURSES do
	local a, b = drive(roads[id], Parts.computeStats(rigFor(nil, 1)), Knacks.work(rigFor(nil, 1))), drive(roads[id], Parts.computeStats(rigFor(nil, 5)), Knacks.work(rigFor(nil, 5)))
	check(id .. " is not quicker with a full set", b < a - 2)
end
local fastest, highest = 0, 0
for _, stat in { "none", table.unpack(Parts.STATS) } do
	local s = stat ~= "none" and stat or nil
	local one, five = mean(rigFor(s, 1)), mean(rigFor(s, 5))
	local lifted = select(1, rigFor(s, 1))
	local sharp1, average1 = mean(lifted, select(2, rigFor(s, 1)), true)
	local loadout, levels = rigFor(s, 5)
	local sharp, average, top = mean(loadout, levels, true)
	fastest, highest = math.max(fastest, average), math.max(highest, top)
	print(("  all for %-9s level 1 %.1f s, level 5 %.1f s; without a fault %.1f s to %.1f s, averaging at most %.0f, never over %.0f"):format(stat, one, five, sharp1, sharp, average, top))
end
-- a group race: the starter rig against a full set, with MultiplayerService's lift (half the
-- gap in top speed) and the parts of a lifted rig working LiftBehind levels below the best
do
	local loadout, levels = rigFor(nil, 5)
	local best = Parts.computeStats(loadout, levels)
	local mine = Parts.computeStats(rigFor(nil, 1))
	local alone = mean(rigFor(nil, 1))
	mine.topSpeed += (best.topSpeed - mine.topSpeed) / 2
	local sum, least = 0, {}
	for _, slot in Parts.SLOTS do least[slot] = 5 - T.Work.LiftBehind end
	for _, id in COURSES do sum += drive(roads[id], mine, Knacks.work(loadout, {}, least)) / #COURSES end
	local full = mean(loadout, levels)
	print(("in a group race the starter rig is %.1f s behind a full set, not %.1f s"):format(sum - full, alone - full))
	check("the lift closes less than half the gap", sum - full < (alone - full) / 2)
end
check(("a run averages %.0f; RaceState allows %d"):format(fastest, MOST), fastest < MOST - 5)
print(bad == 0 and ("ok: %d checks"):format(checks) or ("%d of %d checks failed"):format(bad, checks))
"""


def source(name: str) -> str:
    body = (SHARED / f"{name}.lua").read_text(encoding="utf-8").replace("--!strict", "")
    body = re.sub(r"^export type", "type", body, flags=re.M)
    return re.sub(r"\b(Kit|RouteKit|TrackShape|SplineUtil|KartParts)\.(Segment|Opts|Hazard|Route|Step|Mark|Fork|Shape|Spline|Stats|Part)\b", "any", body)


def luau(src: str) -> tuple[bool, str]:
    with tempfile.TemporaryDirectory() as tmp:
        file = Path(tmp) / "run.luau"
        file.write_text(src, encoding="utf-8")
        run = subprocess.run([str(ROOT / "bin/luau.exe"), "-O2", "--codegen", str(file)], capture_output=True, text=True, encoding="utf-8")
    out = (run.stdout + run.stderr).strip()
    return run.returncode == 0 and "\nok: " in "\n" + out, out


def driving() -> str:
    most = re.search(r"MAX_AVERAGE_SPEED = (\d+)", (ROOT / "src/server/RaceState.lua").read_text(encoding="utf-8"))
    src = (ROOT / "tools/lint_harness.luau").read_text(encoding="utf-8")
    src += "\nlocal Color3 = { fromRGB = function() return 0 end }\n"
    src += "local COURSES = {" + ", ".join(f'"{c}"' for c in COURSES) + "}\nlocal MOST = " + most.group(1) + "\n"
    for name in ["RouteKit", "TrackShape", "SplineUtil", "Tuning", "KartParts", "Knacks"] + [f"Routes/{c}" for c in COURSES]:
        src += f'\nmodules["{name}"] = function(script, require)\n{source(name)}\nend\n'
    return src + DRIVE


COUNT = r"""
-- every part at every level: new pieces each time, and never many
local function count(change, levels, lite)
	local loadout = table.clone(KartParts.DEFAULT_LOADOUT)
	for k, v in change do loadout[k] = v end
	local model, root = Instance.new("Model"), Instance.new("Part")
	root.CFrame, root.Size = CFrame.new(), vec(6, 2, 9)
	root.Parent = model
	KartModel.Build(model, root, { loadout = loadout, paint = color(), levels = levels, detail = not lite }, false)
	local n = 0
	local function own(o) for _, k in o.kids do if part(k) then n += 1 end own(k) end end
	own(model)
	return n
end
local most = 0
for _, slot in KartParts.SLOTS do
	local seen = {}
	for _, p in KartParts.bySlot[slot] do
		local first = count({ [slot] = p.id }, { [p.id] = 1 })
		local before = first
		check(p.id .. " the light rig stays light", count({ [slot] = p.id }, { [p.id] = 5 }, true) <= count({ [slot] = p.id }, { [p.id] = 1 }, true) + 1)
		for level = 2, 5 do
			local n = count({ [slot] = p.id }, { [p.id] = level })
			check(("%s at %d has %d pieces, no more than before"):format(p.id, level, n), n > before or level == 5) -- at 5 it glows
			before = n
			seen[level] = math.max(seen[level] or 0, n - first)
		end
	end
	most += seen[5]
	print(("  %-7s levels 2 to 5 add %d %d %d %d pieces"):format(slot, seen[2], seen[3], seen[4], seen[5]))
end
check(("a full set adds %d pieces"):format(most), most <= 50)
"""


def looks() -> str:
    """test_toppers, with everybody's parts at top level, and a count of the pieces"""
    src = test_toppers.PRELUDE
    for name in test_toppers.SHARED:
        body = (SHARED / f"{name}.lua").read_text(encoding="utf-8").replace("--!strict", "")
        src += f'\nmodules["{name}"] = function(script, require)\n{re.sub(r"^export type", "type", body, flags=re.M)}\nend\n'
    tests = test_toppers.TESTS
    plain, end = "detail = not lite }, false)", "print(bad == 0 and"
    assert tests.count(plain) == 1 and tests.count(end) == 1, "test_toppers changed"
    tests = tests.replace(plain, "levels = TOP, " + plain).replace(end, COUNT + end)
    top = "\nlocal TOP = setmetatable({}, { __index = function() return 5 end })\n"
    return src + top + tests


def main() -> int:
    good = True
    for src in (driving(), looks()):
        fine, out = luau(src)
        print("\n".join(line for line in out.splitlines() if not re.match(r"  \w+ +\d+ pieces$", line)))
        good &= fine
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
