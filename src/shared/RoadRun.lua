--!strict
-- Things to steer for. Every so often two of the road's three lanes are blocked by a stack
-- of something that bursts, and behind the open one lies a strip that throws you forward.
-- Worked out from the course and the day alone, so every racer, rival and the autopilot
-- agree on it, and tomorrow's road is a new one. The strips a route lays itself are runs too,
-- without the stacks, so that whoever steers by this takes them as well.

local Tracks = require(script.Parent:WaitForChild("Tracks"))
local SplineUtil = require(script.Parent:WaitForChild("SplineUtil"))
local RaceLine = require(script.Parent:WaitForChild("RaceLine"))
local Hazards = require(script.Parent:WaitForChild("Hazards"))

export type Run = {
	d: number, -- how far down the stacks stand
	open: number, -- the free lane: -1 left, 0 middle, 1 right; a bare one lies anywhere across
	bare: boolean, -- only the strip
}

local RoadRun = {}
RoadRun.LANE = 15 -- studs from one lane's middle to the next
RoadRun.STRIP = 48 -- the strip lies this far past the stacks

local FIRST, LAST = 290, 330 -- clear road at the start and before the finish
local APART = 420
local HAZARD_ROOM = 190 -- from anything else to steer for: two seconds
local RUN_UP, LANDING = 215, 165 -- before the lip of a gap (the strip lies 48 on) and after its far side
local LEAST_UP = 0.7 -- funnels and leaning bends, but no wall, barrel or loop
local MOST_TURN = 0.3 -- cosine of what the road may turn in 100 studs: a bend of 80 studs' radius
local CRATES, CRATES_APART = 420, 560 -- ChallengeService's rows of gadget crates

-- the middle of a gap, down the line. The nearest spot won't do: a cannon may fire through a coil
local function gapAt(line: SplineUtil.Spline, marker: BasePart, length: number): number
	local lip, far = marker.CFrame * Vector3.new(0, 0, length / 2), marker.CFrame * Vector3.new(0, 0, -length / 2)
	local best, bestGap = 0, math.huge
	for d = length / 2, line.total - length / 2, 10 do
		local gap = (line:PosAt(d - length / 2) - lip).Magnitude + (line:PosAt(d + length / 2) - far).Magnitude
		if gap < bestGap then
			best, bestGap = d, gap
		end
	end
	return best
end

function RoadRun.of(track: Instance, line: SplineUtil.Spline, courseId: string): { Run }
	local def = Tracks.byId[courseId]
	local rng = Random.new((def and def.world * 31 + def.order * 7 or 1) + ((workspace:GetAttribute("RoadDay") :: number?) or 0) * 101)
	local jumps: { NumberRange }, pads: { number } = {}, {}
	for _, p in track:GetChildren() do
		if p:IsA("BasePart") then
			if p.Name == "GapMarker" then
				local half = ((p:GetAttribute("Length") :: number?) or 50) / 2
				local mid = gapAt(line, p, half * 2)
				table.insert(jumps, NumberRange.new(mid - half - RUN_UP, mid + half + LANDING))
			elseif p.Name == "BoostPad" then
				table.insert(pads, (line:NearestDist(p.Position)))
			end
		end
	end

	local forks = RaceLine.forksOf(track, line)
	local hazards = Hazards.of(track, line, courseId)
	local strips = Hazards.stripsOf(track, line, courseId)

	local function clear(d: number): boolean
		for _, f in forks do -- whoever turns off, or comes back, has enough to look at
			if math.abs(d - f.from) < 150 or math.abs(d - f.to) < 150 then
				return false
			end
		end
		for _, h in hazards do
			if h.fork == 0 and math.abs(d - h.d) < HAZARD_ROOM then
				return false
			end
		end
		for _, s in strips do
			if s.fork == 0 and math.abs(d - s.d) < HAZARD_ROOM then
				return false
			end
		end
		for _, j in jumps do
			if d > j.Min and d < j.Max then
				return false
			end
		end
		for _, p in pads do
			if d > p - 110 and d < p + 60 then
				return false
			end
		end
		local row = (d - CRATES + 100) % CRATES_APART -- a row stands at 100
		if d > CRATES - 100 and row > 15 and row < 145 then
			return false
		end
		for step = -80, 120, 20 do
			if line:UpAt(d + step).Y < LEAST_UP or line:CurlAt(d + step) > 0.001 or math.abs(line:HalfAt(d + step) - RaceLine.HALF) > 3 or line:TangentAt(d + step).Y < -0.45 then
				return false
			end
		end
		return line:TangentAt(d - 40):Dot(line:TangentAt(d + 60)) > MOST_TURN
	end

	local runs: { Run } = {}
	local before = 0
	local d = FIRST + rng:NextInteger(0, 60)
	while d < line.total - LAST do
		if clear(d) then
			local open = rng:NextInteger(-1, 1)
			if open == before then -- never the same lane twice running
				open = open == 1 and -1 or open + 1
			end
			before = open
			table.insert(runs, { d = d, open = open, bare = false })
			d += APART + rng:NextInteger(-20, 50)
		else
			d += 15
		end
	end
	for _, s in strips do
		if s.fork == 0 then
			table.insert(runs, { d = s.d - RoadRun.STRIP, open = s.lane / RoadRun.LANE, bare = true })
		end
	end
	table.sort(runs, function(a, b)
		return a.d < b.d
	end)
	return runs
end

-- where to be at distance `d`: the open lane's offset, or nil when nothing is near
function RoadRun.laneAt(runs: { Run }, d: number, notice: number): number?
	for _, run in runs do
		if d > run.d - notice and d < run.d + RoadRun.STRIP + 8 then
			return run.open * RoadRun.LANE
		end
	end
	return nil
end

return RoadRun
