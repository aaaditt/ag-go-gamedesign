--!strict
-- The things that move on the road: where each stands, where it is at any moment, what it
-- touches, and which way past it will be clear. Pure numbers worked out from the route and
-- the shared clock, so every player, rival and the autopilot agree. HazardView draws them.

local RaceLine = require(script.Parent:WaitForChild("RaceLine"))
local SplineUtil = require(script.Parent:WaitForChild("SplineUtil"))
local TrackShape = require(script.Parent:WaitForChild("TrackShape"))
local Tracks = require(script.Parent:WaitForChild("Tracks"))

export type Placed = {
	kind: string,
	cf: CFrame, -- the middle of the road's surface there: -Z on down the road, +Y off the road
	half: number, -- half the road's width
	curl: number, -- 1 / radius where the road curls up into a pipe
	d: number, -- how far down its line it stands
	fork: number, -- 0 the main road, else which of RaceLine.forksOf
	lane: number, -- the middle of what it does, studs right of the road's
	period: number,
	phase: number,
	size: number,
	reach: number, -- pendulum, roller: studs it goes to each side; sweeper: length of the arm
	depth: number, -- studs before and after `cf` where it can touch a rig
	framed: boolean, -- one before it already has a gantry here
}
-- a boost strip the route asks for (kind = "strip"): it stands among the hazards in the route,
-- but nothing about it moves or hurts, so it is kept apart from them. Roadblocks draws it.
export type Strip = { cf: CFrame, curl: number, d: number, fork: number, lane: number }

local Hazards = {}

Hazards.PIVOT = 31 -- how high a pendulum hangs
Hazards.LIFT = 16 -- how high a stomper waits
local RIG_X, RIG_Z, RIG_Y = 2.7, 4, 3.5 -- half a rig, a little kind; and how high its middle rides
local MARGIN = 1.6 -- extra room when choosing a way past

-- seconds for one round when the route doesn't say
local KINDS: { [string]: number } = { pendulum = 3.6, roller = 4.5, stomper = 3.5, sweeper = 5, doors = 4, geyser = 4, bumpers = 4 }
local IN_PIPES = { roller = true, geyser = true, bumpers = true, strip = true } -- the others need a flat road
local PIPE_REACH = 24 -- a drum in a pipe rocks about its lane; wall to wall would be far too fast

function Hazards.bob(h: Placed): (number, number) -- radius, length of the rod
	local r = 5.5 * h.size
	return r, Hazards.PIVOT - r - 0.8
end
function Hazards.drum(h: Placed): (number, number) -- radius, length
	return 5 * h.size, 13 * h.size
end
function Hazards.block(h: Placed): (number, number) -- width, depth
	return 13 * h.size, 12 * h.size
end
function Hazards.door(h: Placed): number
	return h.half * 0.5
end
Hazards.POST = 2.8 -- radius of a bumper
Hazards.POSTS = { Vector3.new(0, 0, 10), Vector3.new(-8, 0, 0), Vector3.new(8, 0, 0), Vector3.new(0, 0, -10) }

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- the road's surface `x` studs right of the middle, round the wall where it curls
function Hazards.on(h: Placed, x: number): CFrame
	local up = RaceLine.HEIGHT - 1.5
	return RaceLine.across(h.cf * CFrame.new(0, up, 0), x, h.curl) * CFrame.new(0, -up, 0)
end

-- the other way round: studs across, above the surface, and back up the road
function Hazards.localOf(h: Placed, at: Vector3): (number, number, number)
	local p = h.cf:PointToObjectSpace(at)
	if h.curl < 0.001 then
		return p.X, p.Y, p.Z
	end
	local r = 1 / h.curl
	return math.atan2(p.X, r - p.Y) * r, r - math.sqrt(p.X * p.X + (r - p.Y) * (r - p.Y)), p.Z
end

-- where it is at time `t`:
--   pendulum  across, height of the weight's middle, angle
--   roller    across, height of its middle, angle
--   stomper   lane, height of its underside, how loudly to warn (0 to 1)
--   sweeper   lane, 0, angle (0 points right, growing to the left)
--   doors     how far each door's middle is from the road's, 0, 0
--   geyser    lane, how strong the jet is (0 to 1), how soon it comes (0 to 1)
function Hazards.pose(h: Placed, t: number): (number, number, number)
	local u = (t / h.period + h.phase) % 1
	local kind = h.kind
	if kind == "pendulum" then
		local _, rod = Hazards.bob(h)
		local a = math.asin(h.reach / rod) * math.sin(u * 2 * math.pi)
		return h.lane + math.sin(a) * rod, Hazards.PIVOT - math.cos(a) * rod, a
	elseif kind == "roller" then
		local r = Hazards.drum(h)
		local off = h.reach * math.sin(u * 2 * math.pi)
		return h.lane + off, r, -off / r
	elseif kind == "stomper" then
		local y
		if u < 0.5 then
			y = 1
		elseif u < 0.58 then -- a small lift, then down it comes
			y = 1 + 0.1 * smooth((u - 0.5) / 0.08)
		elseif u < 0.64 then
			y = 1.1 * (1 - ((u - 0.58) / 0.06) ^ 2)
		elseif u < 0.78 then
			y = 0
		else
			y = smooth((u - 0.78) / 0.22)
		end
		return h.lane, y * Hazards.LIFT + 0.3, u < 0.78 and math.clamp((u - 0.15) / 0.4, 0, 1) or 1 - y
	elseif kind == "sweeper" then
		return h.lane, 0, u * 2 * math.pi
	elseif kind == "doors" then
		local w = Hazards.door(h)
		local open = u < 0.5 and smooth((u - 0.15) / 0.2) or 1 - smooth((u - 0.65) / 0.2)
		return w / 2 + (h.half - 0.5 - w) * open, 0, 0
	elseif kind == "geyser" then
		local on = smooth(u / 0.08) * (1 - smooth((u - 0.6) / 0.1))
		return h.lane, on, math.clamp((u - 0.7) / 0.3, 0, 1)
	end
	return h.lane, 0, 0
end

-- does it touch a rig whose middle is at x, y, z (as localOf gives them)? Which way it is
-- knocked: 1 right, -1 left. A geyser "touches" while its jet is up.
function Hazards.touch(h: Placed, t: number, x: number, y: number, z: number, margin: number): number?
	if math.abs(z) > h.depth + margin or y < -4 or y > 30 then
		return nil
	end
	local kind = h.kind
	local a, b, c = Hazards.pose(h, t)
	local wide = RIG_X + margin
	local off = x - a
	local away = off >= 0 and 1 or -1
	if kind == "pendulum" then
		local r = Hazards.bob(h)
		return math.sqrt(off * off + (y - b) * (y - b)) < r + wide and away or nil
	elseif kind == "roller" then
		return math.sqrt(off * off + (y - b) * (y - b)) < b + wide and away or nil
	elseif kind == "stomper" then
		local w = Hazards.block(h)
		return math.abs(off) < w / 2 + wide - 0.4 and b < y + 1.6 and y < b + 10 and away or nil
	elseif kind == "sweeper" then
		if y > 8 then
			return nil
		end
		local dx, dz = math.cos(c), -math.sin(c)
		local along = math.clamp(off * dx + z * dz, -h.reach * 0.3, h.reach) -- a stub sticks out behind
		local gx, gz = off - dx * along, z - dz * along
		if gx * gx + gz * gz >= (wide + 1.8) ^ 2 then
			return nil
		end
		local push = math.sin(c) * -along -- which way the arm goes there
		return math.abs(push) > 3 and math.sign(push) or away
	elseif kind == "doors" then
		local w = Hazards.door(h)
		local from = math.abs(x) - a
		if math.abs(from) >= w / 2 + wide - 0.6 or y > 16 then
			return nil
		end
		return (from >= 0 and 1 or -1) * (x >= 0 and 1 or -1)
	elseif kind == "geyser" then
		return b > 0.5 and y < 14 and math.abs(off) < 5 * h.size + wide and away or nil
	elseif kind == "bumpers" and y < 8 then
		for _, post in Hazards.POSTS do
			local px, pz = off - post.X * h.size, z - post.Z * h.size
			if px * px + pz * pz < (Hazards.POST * h.size + wide) ^ 2 then
				return px >= 0 and 1 or -1
			end
		end
	end
	return nil
end

-- how far across to be at `distance` down the road (or down shortcut `fork`) at `arrival`,
-- to be clear of everything standing there: the clear spot nearest to `from`. nil: nothing there.
function Hazards.safeLane(list: { Placed }, distance: number, arrival: number, from: number?, speed: number?, fork: number?): number?
	local near: { Placed } = {}
	local edge = math.huge
	for _, h in list do
		if h.kind ~= "geyser" and h.fork == (fork or 0) and math.abs(h.d - distance) < 14 then
			table.insert(near, h)
			edge = math.min(edge, h.half - 4.5)
		end
	end
	if #near == 0 then
		return nil
	end
	local v = math.max(speed or 70, 20)
	local prefer = math.clamp(from or 0, -edge, edge)
	local best, bestCost = prefer, math.huge
	local spots = math.ceil(edge * 2 / 4)
	for i = -1, spots do -- first where it is already
		local x = i < 0 and prefer or -edge + edge * 2 * i / spots
		local cost = math.abs(x - prefer)
		for _, h in near do
			local gap = h.d - distance
			local z = h.depth
			while z >= -h.depth and cost < bestCost do -- + is still in front of it
				local t = arrival + (gap - z) / v
				if Hazards.touch(h, t, x, RIG_Y, z, MARGIN + 2.5) then -- a tight squeeze, tighter, a hit
					cost += Hazards.touch(h, t, x, RIG_Y, z, 0) and 100 or Hazards.touch(h, t, x, RIG_Y, z, MARGIN) and 8 or 1.5
				end
				z -= 5
			end
		end
		if cost < bestCost then
			best, bestCost = x, cost
		end
	end
	return best
end

-- the same for somebody on the way: where to steer now, at `d` with `speed`, for the next one
-- within `notice` studs. With `prizes` a jet that will be up is worth steering into.
function Hazards.steer(list: { Placed }, d: number, speed: number, now: number, from: number, notice: number, fork: number?, prizes: boolean?): number?
	local v = math.max(speed, 20)
	local nextOne: Placed? = nil
	for _, h in list do
		if h.fork == (fork or 0) and h.d > d - h.depth and h.d < d + notice and not (nextOne and nextOne.d <= h.d) then
			if h.kind ~= "geyser" then
				nextOne = h
			elseif prizes then
				local _, on = Hazards.pose(h, now + (h.d - d) / v)
				if on > 0.5 then
					nextOne = h
				end
			end
		end
	end
	if not nextOne then
		return nil
	elseif nextOne.kind == "geyser" then
		return nextOne.lane
	end
	return Hazards.safeLane(list, nextOne.d, now + (nextOne.d - d) / v, from, v, fork)
end

-- distance down a line, looking only near where it should be: a road may pass close to itself
local function downLine(line: SplineUtil.Spline, at: Vector3, about: number, window: number): number
	local best, bestGap = about, math.huge
	for i, sample in line.samples do
		local d = line.cumDist[i]
		if math.abs(d - about) < window then
			local gap = (sample - at).Magnitude
			if gap < bestGap then
				best, bestGap = d, gap
			end
		end
	end
	return math.clamp(best + (at - line:PosAt(best)):Dot(line:TangentAt(best)), 0, line.total)
end

local function lay(track: Instance, line: SplineUtil.Spline, start: CFrame, def: Tracks.TrackDef): ({ Placed }, { Strip }, boolean)
	local out: { Placed } = {}
	local strips: { Strip } = {}
	local shape = TrackShape.walk(def.route.segments, start)
	local forks = RaceLine.forksOf(track, line)
	-- a new road every day: what stands at each place may swap sides and keeps another time
	local rng = Random.new(def.world * 31 + def.order * 7 + ((workspace:GetAttribute("RoadDay") :: number?) or 0) * 101)
	local today: { [string]: { side: number, later: number } } = {}
	for _, want in def.route.hazards or {} do
		if not today[want.at] then
			today[want.at] = { side = rng:NextInteger(0, 1) * 2 - 1, later = rng:NextNumber() }
		end
	end
	for n, want in def.route.hazards or {} do
		local function skip(why: string)
			warn(("%s: hazard %d (%s at %s) left out: %s"):format(def.id, n, tostring(want.kind), tostring(want.at), why))
		end
		local spot = want.at and shape.places[want.at]
		if not KINDS[want.kind] and want.kind ~= "strip" then
			skip("no such kind")
			continue
		elseif not spot then
			skip("no such place")
			continue
		end
		local along = want.along or 0
		local first = spot.step
		local on, about, which = line, (spot.along + along) * line.total / shape.length, 0
		if want.fork then
			local mine: TrackShape.Fork? = nil
			for _, f in shape.forks do
				if f.name == want.at then
					mine = f
				end
			end
			if mine then
				local from = mine.marks[1].cf.Position
				local nearest = 60
				for i, f in forks do
					local gap = (f.line:PosAt(0) - from).Magnitude
					if gap < nearest then
						on, which, nearest = f.line, i, gap
					end
				end
				-- its first pieces lie on the main road and were never laid
				first, about = mine.first, along
				local begins = shape.steps[first]
				along = math.max(along - (begins.mid.Position - from).Magnitude + begins.length / 2, 0)
			end
			if which == 0 then
				skip("no such shortcut")
				continue
			end
		end
		local cf, step = TrackShape.surfaceFrom(shape, first, along)
		if step.curl > 0.004 and not IN_PIPES[want.kind] then
			skip("it needs a flat road")
			continue
		end
		local d = downLine(on, cf * Vector3.new(0, RaceLine.HEIGHT - 1.5, 0), about, 220)
		if want.kind == "strip" then
			local most = math.max(step.arc - 8, 0)
			local lane = math.clamp((want.lane or 0) * today[want.at].side, -most, most)
			table.insert(strips, { cf = cf, curl = step.curl, d = d, fork = which, lane = lane })
			continue
		end
		local size = math.clamp(want.size or 1, 0.4, 2)
		local period = want.period or 0
		local h: Placed = {
			kind = want.kind,
			cf = cf,
			half = step.arc,
			curl = step.curl,
			d = d,
			fork = which,
			lane = (want.lane or 0) * today[want.at].side,
			period = period > 0 and period or KINDS[want.kind],
			phase = ((want.phase or 0) + today[want.at].later) % 1,
			size = size,
			reach = 0,
			depth = 0,
			framed = false,
		}
		local room = h.half
		if h.kind == "pendulum" then
			local _, rod = Hazards.bob(h)
			room -= 5
			h.reach = math.min(rod * 0.8, h.half - 3)
			h.depth = 4 * size + RIG_Z
		elseif h.kind == "roller" then
			local r, long = Hazards.drum(h)
			room -= r + 6
			h.lane = math.clamp(h.lane, -math.max(room, 0), math.max(room, 0))
			h.reach = math.max(h.half - r - 0.5 - math.abs(h.lane), 3)
			if h.curl > 0.004 then
				h.reach = math.min(h.reach, PIPE_REACH)
			end
			h.depth = long / 2 + RIG_Z
		elseif h.kind == "stomper" then
			local w, deep = Hazards.block(h)
			room -= w / 2 + 0.5
			h.depth = deep / 2 + RIG_Z
		elseif h.kind == "sweeper" then
			room -= 8
			h.reach = math.max(math.min(27 * size, h.half - 2 - math.abs(h.lane)), 8)
			h.depth = h.reach + RIG_Z
		elseif h.kind == "doors" then
			room = 0
			h.depth = 1.5 + RIG_Z
		elseif h.kind == "geyser" then
			room -= 5 * size + 1
			h.depth = 5 * size + RIG_Z
		else
			room -= 11 * size + 1
			h.depth = 13 * size + RIG_Z
		end
		h.lane = math.clamp(h.lane, -math.max(room, 0), math.max(room, 0))
		for _, other in out do
			if other.fork == h.fork and math.abs(other.d - h.d) < 9 and other.kind == h.kind then
				h.framed = true
			end
		end
		table.insert(out, h)
	end
	table.sort(out, function(a, b)
		return a.d < b.d
	end)
	return out, strips, #forks >= #shape.forks
end

local known: { [Instance]: { Placed } } = setmetatable({}, { __mode = "k" }) :: any
local knownStrips: { [Instance]: { Strip } } = setmetatable({}, { __mode = "k" }) :: any

-- every hazard of a course that has arrived, in the order you meet them
function Hazards.of(track: Instance, line: SplineUtil.Spline, courseId: string): { Placed }
	local had = known[track]
	if had then
		return had
	end
	local def = Tracks.byId[courseId]
	if not def or #(def.route.hazards or {}) == 0 then
		return {}
	end
	-- the driving line's first mark hangs over the start, 5 studs on from its middle
	local source = track:FindFirstChild("DrivingLine")
	local mark = source and source:FindFirstChild("L0001")
	local marks = (track:GetAttribute("Marks") :: number?) or 0
	if not (source and mark and mark:IsA("Attachment")) or #source:GetChildren() < marks then
		return {} -- still arriving
	end
	local ok, got, strips, whole = pcall(lay, track, line, mark.WorldCFrame * CFrame.new(0, -RaceLine.HEIGHT, 5), def)
	if not ok then
		warn(("%s: no hazards: %s"):format(courseId, tostring(got)))
		got, strips, whole = {}, {}, true
	end
	if whole then
		known[track], knownStrips[track] = got, strips
	end
	return got
end

-- the route's own boost strips, once the course has arrived
function Hazards.stripsOf(track: Instance, line: SplineUtil.Spline, courseId: string): { Strip }
	Hazards.of(track, line, courseId)
	return knownStrips[track] or {}
end

return Hazards
