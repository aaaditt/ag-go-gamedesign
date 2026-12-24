--!strict
-- Turns a route into the exact shape of a road: pure numbers, no parts, so tools/tracklint.py
-- can run this very file outside Roblox. TrackGen builds what it returns.

local RouteKit = require(script.Parent:WaitForChild("RouteKit"))

export type Step = {
	mid: CFrame, -- middle of the piece; its top is THICKNESS / 2 above
	length: number,
	yaw: number, -- degrees turned over the step, > 0 is left
	pitch: number,
	roll: number,
	half: number, -- half the road's width here
	kind: string, -- "road" | "ramp" | "loop"
	run: number, -- goes up after every gap; pieces of one run join up
	seg: number,
	kerb: boolean,
	crest: boolean,
	spiral: boolean,
	arc: number, -- half the road's width measured over its curve (the same as half on flat road)
	curl: number, -- 1 / radius of that curve; 0 on flat road
	cannon: { flat: number, up: number, time: number }?, -- fires a rig off its end like this
	open: { boolean }, -- no rail on the left, on the right: another road joins there
	fork: number?, -- which shortcut it belongs to
}
export type Mark = { cf: CFrame, half: number, curl: number? }
export type Fork = { name: string, marks: { Mark }, first: number, last: number, from: number, to: number, length: number }
export type Shape = {
	steps: { Step }, -- the main road first, then the shortcuts
	mainSteps: number,
	marks: { Mark }, -- the driving line, on the road's centre
	nodes: { CFrame }, -- checkpoints
	alts: { { node: number, cf: CFrame } }, -- the same checkpoints as seen from a shortcut
	gaps: { { cf: CFrame, length: number, drop: number, cannon: boolean? } },
	pads: { { first: number, wide: boolean, cf: CFrame, width: number } },
	places: { [string]: { step: number, along: number } },
	forks: { Fork },
	finish: CFrame,
	length: number,
}

local TrackShape = {}

TrackShape.WIDTH = 56
TrackShape.THICKNESS = 3
TrackShape.GAP_DROP = 16
local STEP = 6
local MAX_YAW = 4 -- per step, like all of these
local MAX_PITCH_CHANGE = 1.5
local STEEP_PITCH_CHANGE = 3.4
local KICK_PITCH_CHANGE = 6 -- a ramp tilts fast, so that the lip really points up
local MAX_ROLL_CHANGE, WALL_ROLL_CHANGE = 1.4, 4.5
local MAX_WIDEN = 1 -- half-width
local AUTO_BANK, AUTO_BANK_MOST = 4, 13 -- degrees of lean per degree of bend, and the limit
local LAND_PITCH = -10
TrackShape.PIPE_RADIUS = 34
local CURL_STEPS = 26 -- to curl up into a pipe, and to open out again
TrackShape.AIR_GRAVITY = 80 -- Tuning.AirGravity; a cannon is aimed with it
local CANNON_SPEED = 135
local NODE_EVERY = 50
local LINE_EVERY = 17
local KERB_YAW = 0.9
local FORK_LANE = 36
local START_LENGTH = 20 -- from the middle of the start pad to its end

local function toward(from: number, to: number, most: number): number
	return from + math.clamp(to - from, -most, most)
end
local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

type Open = { name: string, cursor: CFrame, pitch: number, step: number, along: number }

-- height of a step's surface plane under (or over) `at`
local function planeY(step: Step, at: Vector3): number
	local up, mid = step.mid.UpVector, step.mid.Position
	return mid.Y - ((at.X - mid.X) * up.X + (at.Z - mid.Z) * up.Z) / up.Y
end

-- lays the shortcut between two spots on the main road
local function layFork(shape: Shape, open: Open, to: CFrame, toPitch: number, toAlong: number, toStep: number, s: RouteKit.Segment, run: number)
	local steps = shape.steps
	local half = (s.lane or FORK_LANE) / 2
	local a, b = open.cursor, to
	local reach = flat(b.Position - a.Position).Magnitude * 0.36
	local p0, p3 = a.Position, b.Position
	local p1, p2 = p0 + a.LookVector * reach, p3 - b.LookVector * reach
	local function curve(t: number): Vector3
		local u = 1 - t
		return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
	end
	-- even spacing
	local fine: { Vector3 }, dists: { number } = {}, {}
	local total = 0
	for i = 0, 400 do
		local p = flat(curve(i / 400))
		if i > 0 then
			total += (p - fine[i]).Magnitude
		end
		fine[i + 1], dists[i + 1] = p, total
	end
	local count = math.max(math.ceil(total / STEP), 4)
	local points: { Vector3 } = {}
	local j = 1
	for i = 0, count do
		local want = total * i / count
		while j < 400 and dists[j + 1] < want do
			j += 1
		end
		local span = dists[j + 1] - dists[j]
		points[i + 1] = fine[j]:Lerp(fine[j + 1], span > 0 and math.clamp((want - dists[j]) / span, 0, 1) or 0)
	end

	local low, high = math.max(1, open.step - 6), math.min(shape.mainSteps, toStep + 6)
	local function nearest(at: Vector3): (Step, number)
		local best, bestD = steps[low], math.huge
		for i = low, high do
			local d = flat(steps[i].mid.Position - at).Magnitude
			if d < bestD then
				best, bestD = steps[i], d
			end
		end
		return best, bestD
	end

	-- on the main road's own surface while the two overlap, on its own slope in between
	local slopeA, slopeB = math.tan(math.rad(open.pitch)) * total, math.tan(math.rad(toPitch)) * total
	local heights: { number }, held: { number } = {}, {}
	for i, p in points do
		local t = (i - 1) / count
		local t2, t3 = t * t, t * t * t
		local own = (2 * t3 - 3 * t2 + 1) * p0.Y + (t3 - 2 * t2 + t) * slopeA + (-2 * t3 + 3 * t2) * p3.Y + (t3 - t2) * slopeB
		local by, away = nearest(p)
		local w = 1 - smooth((away - by.half - half - 4) / 80)
		held[i] = w
		heights[i] = own + (planeY(by, p) - own) * w
	end
	for _ = 1, 12 do -- iron out what the blend left
		local was = table.clone(heights)
		for i = 2, #heights - 1 do
			heights[i] += ((was[i - 1] + was[i + 1]) / 2 - was[i]) * 0.5 * (1 - held[i])
		end
	end

	local fork: Fork = { name = open.name, marks = {}, first = #steps + 1, last = 0, from = open.along, to = toAlong, length = total }
	local all: { Step } = {}
	local mainFrom, mainTo = low, high
	for i = 1, count do
		local from = Vector3.new(points[i].X, heights[i], points[i].Z)
		local till = Vector3.new(points[i + 1].X, heights[i + 1], points[i + 1].Z)
		local before = points[math.max(i - 1, 1)]
		local yaw = 0
		if i > 1 then
			local d0, d1 = (points[i] - before).Unit, (points[i + 1] - points[i]).Unit
			yaw = math.deg(math.asin(math.clamp(d0.Z * d1.X - d0.X * d1.Z, -1, 1)))
		end
		local mid = CFrame.lookAt((from + till) / 2, till)
		if i == 1 or (i - 1) % 3 == 0 then
			table.insert(fork.marks, { cf = mid * CFrame.new(0, 0, (till - from).Magnitude / 2), half = half })
		end
		table.insert(all, {
			mid = mid,
			length = (till - from).Magnitude,
			yaw = yaw,
			pitch = math.deg(math.asin(math.clamp((till - from).Unit.Y, -1, 1))),
			roll = 0,
			half = half,
			arc = half,
			curl = 0,
			kind = "road",
			run = run,
			seg = 900 + #shape.forks,
			kerb = false,
			crest = false,
			spiral = false,
			open = { false, false },
			fork = #shape.forks + 1,
		})
	end
	table.insert(fork.marks, { cf = CFrame.new(b.Position) * CFrame.lookAt(Vector3.zero, all[count].mid.LookVector), half = half })

	local function inside(road: Step, at: Vector3, margin: number): boolean
		local p = road.mid:PointToObjectSpace(at)
		return math.abs(p.X) < road.half - margin and math.abs(p.Z) < road.length / 2 + 2.5 and math.abs(p.Y) < 7
	end
	local function covered(roads: { Step }, first: number, last: number, at: Vector3, margin: number): boolean
		for i = first, last do
			if inside(roads[i], at, margin) then
				return true
			end
		end
		return false
	end
	-- no rail where one road runs into the other
	local function cut(step: Step, roads: { Step }, first: number, last: number)
		for side = 1, 2 do
			local x = (side == 1 and -1 or 1) * (step.half + 0.75)
			for _, z in { -step.length / 2, 0, step.length / 2 } do
				if covered(roads, first, last, step.mid * Vector3.new(x, 0, z), 0) then
					step.open[side] = true
				end
			end
		end
	end
	for i = mainFrom, mainTo do
		cut(steps[i], all, 1, count)
	end
	for _, step in all do
		cut(step, steps, mainFrom, mainTo)
	end
	local main = high
	for _, step in all do
		local left = covered(steps, mainFrom, main, step.mid * Vector3.new(-step.half, 0, 0), 0.5)
		local right = covered(steps, mainFrom, main, step.mid * Vector3.new(step.half, 0, 0), 0.5)
		if not (left and right) then -- all of it on the main road: that is there already
			if left or right or covered(steps, mainFrom, main, step.mid.Position, 0) then
				step.mid = step.mid - Vector3.new(0, 0.14, 0) -- two surfaces in one plane flicker
			end
			table.insert(steps, step)
		end
	end
	fork.last = #steps
	table.insert(shape.forks, fork)
	for _, share in s.pads or {} do
		local first = fork.first + math.floor((fork.last - fork.first) * share)
		local on = steps[first]
		table.insert(shape.pads, {
			first = first,
			wide = false,
			width = half * 2 * 0.6,
			cf = on.mid * CFrame.new(0, TrackShape.THICKNESS / 2 + 0.2, -4),
		})
	end
	-- the checkpoints of the long way round, seen from here
	local fromNode, toNode = 0, 0
	for i, node in shape.nodes do
		if (node.Position - p0).Magnitude < 60 and fromNode == 0 then
			fromNode = i
		end
		if (node.Position - p3).Magnitude < 60 then
			toNode = i
		end
	end
	if fromNode > 0 and toNode > fromNode then
		for node = fromNode + 1, toNode - 1 do
			local at = all[math.clamp(math.round(count * (node - fromNode) / (toNode - fromNode)), 1, count)]
			table.insert(shape.alts, { node = node, cf = at.mid })
		end
	end
end

function TrackShape.walk(segments: { RouteKit.Segment }, start: CFrame): Shape
	local shape: Shape = {
		steps = {},
		mainSteps = 0,
		marks = {},
		nodes = {},
		alts = {},
		gaps = {},
		pads = {},
		places = {},
		forks = {},
		finish = start,
		length = 0,
	}
	local steps = shape.steps
	local cursor = start * CFrame.new(0, 0, -START_LENGTH) -- always level: slope and lean are put on top
	local pitch, roll, half = 0, 0, TrackShape.WIDTH / 2
	local curl, arc = 0, half
	local sinceNode, sinceMark = 0, 0
	local run = 1
	local splits = 0 -- shortcuts under way
	local opened: { [string]: Open } = {}
	local pending: { { open: Open, to: CFrame, pitch: number, along: number, step: number, seg: RouteKit.Segment } } = {}

	local function mark(cf: CFrame)
		sinceMark = 0
		table.insert(shape.marks, { cf = cf, half = arc, curl = curl })
	end
	local function lay(s: RouteKit.Segment, index: number, mid: CFrame, length: number, yaw: number)
		table.insert(steps, {
			mid = mid,
			length = length,
			yaw = yaw,
			pitch = pitch,
			roll = roll,
			half = half,
			arc = arc,
			curl = curl,
			kind = s.loop and "loop" or (s.kicker and "ramp" or "road"),
			run = run,
			seg = index,
			kerb = math.abs(yaw) >= KERB_YAW,
			crest = s.pitchDeg > 0 and not s.kicker,
			spiral = math.abs(s.yawDeg) >= 300 or s.roll ~= nil or s.steep == true or s.pipe ~= nil,
			open = { false, false },
		})
		shape.length += length
	end

	table.insert(shape.nodes, start * CFrame.new(0, 0, -5))
	mark(start * CFrame.new(0, 0, -5))

	for index, s in segments do
		if s.place then
			shape.places[s.place] = { step = #steps + 1, along = shape.length }
		elseif s.split then
			opened[s.split] = { name = s.split, cursor = cursor, pitch = pitch, step = #steps + 1, along = shape.length }
			splits += 1
			shape.places[s.split] = { step = #steps + 1, along = shape.length }
		elseif s.merge then
			local open = opened[s.merge]
			assert(open, "merge without a split: " .. s.merge)
			splits -= 1
			table.insert(pending, { open = open, to = cursor, pitch = pitch, along = shape.length, step = #steps, seg = s })
		elseif s.loop then
			-- a full 360 of pitch, so the way out runs parallel to the way in; the whole loop
			-- marches sideways, so the two roads clear each other
			local radius = s.radius or 90
			local round = math.clamp(math.round(radius * 0.7), 28, 80)
			local turn, length = 360 / round, 2 * math.pi * radius / round
			-- stopping at the top nothing has to clear anything
			local aside = s.half and 0 or (TrackShape.WIDTH + 12) / round
			local count = s.half and round // 2 or round * (s.turns or 1)
			if s.half then
				turn = ((roll == 180 and -180 or 180) - pitch) / count -- on your head, inwards is down
			end
			local from = pitch
			half = TrackShape.WIDTH / 2
			arc = half
			if roll ~= 180 then
				roll = 0
			end
			local lying = CFrame.Angles(0, 0, math.rad(roll))
			for _ = 1, count do
				pitch += turn
				cursor *= CFrame.new(aside, 0, 0)
				local tilted = cursor * CFrame.Angles(math.rad(pitch), 0, 0)
				lay(s, index, tilted * CFrame.new(0, 0, -length / 2) * lying, length, 0)
				cursor = tilted * CFrame.new(0, 0, -length) * CFrame.Angles(math.rad(-pitch), 0, 0)
				sinceMark += length
				if sinceMark >= LINE_EVERY then
					mark(tilted * CFrame.new(0, 0, -length) * lying)
				end
				sinceNode += length
				if sinceNode >= NODE_EVERY and steps[#steps].mid.UpVector.Y > 0.75 then
					-- only where the road is the right way up; a rig that came in on its head
					-- is by then driving the other way
					table.insert(shape.nodes, roll == 180 and cursor * CFrame.Angles(0, math.pi, 0) or cursor)
					sinceNode = 0
				end
			end
			if s.half then
				-- heading back now. A road pitched right over is the same as one turned round
				-- and rolled right over, and that is how the rest is reckoned.
				cursor *= CFrame.Angles(0, math.pi, 0)
				pitch, roll = 0, (roll + 180) % 360
			else
				pitch -= 360 * (s.turns or 1)
			end
		elseif s.gap then
			local drop = s.drop or TrackShape.GAP_DROP
			table.insert(shape.gaps, { cf = cursor * CFrame.new(0, -drop / 2, -s.length / 2), length = s.length, drop = drop, cannon = s.cannon })
			mark(cursor)
			if s.cannon then
				-- the flight: level speed and upward speed that end exactly on the far side
				local time = s.length / CANNON_SPEED
				local g = TrackShape.AIR_GRAVITY
				local up = (g * time * time / 2 - drop) / time
				local last = steps[#steps]
				if last then
					last.cannon = { flat = CANNON_SPEED, up = up, time = time }
				end
				local hops = math.max(math.floor(s.length / LINE_EVERY), 2)
				for i = 1, hops - 1 do
					local t = time * i / hops
					mark(cursor * CFrame.new(0, up * t - g * t * t / 2, -s.length * i / hops))
				end
			end
			cursor *= CFrame.new(0, -drop, -s.length)
			pitch, roll = LAND_PITCH, 0
			run += 1
			mark(cursor)
			sinceNode = 0
			shape.length += s.length
		else
			local count = math.max(1, math.ceil(s.length / STEP), math.ceil(math.abs(s.yawDeg) / MAX_YAW))
			local length, yaw = s.length / count, s.yawDeg / count
			local tilt = s.kicker and KICK_PITCH_CHANGE or s.steep and STEEP_PITCH_CHANGE or MAX_PITCH_CHANGE
			-- level beside a shortcut unless told otherwise: the two roads must meet flush
			local own = splits > 0 and 0 or math.min(math.abs(yaw) * AUTO_BANK, AUTO_BANK_MOST)
			local lean = (s.bank or own) * math.sign(s.yawDeg)
			if s.kicker then
				roll = 0
			end
			local wide = (s.width or TrackShape.WIDTH) / 2
			local leanBy = (math.abs(lean) > 24 or math.abs(roll) > 24) and WALL_ROLL_CHANGE or MAX_ROLL_CHANGE
			local rolled = roll
			if s.boostPad then
				-- flush with the slope; on a ramp it spans the foot
				local width = half * 2 * (s.kicker and 0.92 or 0.6)
				table.insert(shape.pads, {
					first = #steps + 1,
					wide = s.kicker == true,
					width = width,
					cf = cursor * CFrame.Angles(math.rad(pitch), 0, 0) * CFrame.Angles(0, 0, math.rad(roll)) * CFrame.new(0, TrackShape.THICKNESS / 2 + 0.2, s.kicker and -3 or -10),
				})
			end
			for i = 1, count do
				pitch = toward(pitch, s.pitchDeg, tilt)
				half = toward(half, wide, MAX_WIDEN)
				arc, curl = half, 0
				if s.pipe then
					local w = smooth(math.min(i, count - i) / CURL_STEPS)
					curl = w / TrackShape.PIPE_RADIUS
					arc = half + (math.rad(s.pipe) * TrackShape.PIPE_RADIUS - half) * w
				end
				if s.endRadius and s.radius then -- turns more the tighter it gets
					local r = s.radius + (s.endRadius - s.radius) * (i - 0.5) / count
					yaw = math.deg(length / r) * math.sign(s.yawDeg)
				end
				if s.roll then
					roll = (rolled == 180 and 180 or rolled * (1 - i / count)) + s.roll * smooth(i / count) * 0.35 + s.roll * (i / count) * 0.65
				else
					-- out of a steep lean in time for the next segment is up to that one
					roll = toward(roll, lean, leanBy)
				end
				cursor *= CFrame.Angles(0, math.rad(yaw / 2), 0)
				local tilted = cursor * CFrame.Angles(math.rad(pitch), 0, 0)
				local lying = CFrame.Angles(0, 0, math.rad(roll))
				lay(s, index, tilted * CFrame.new(0, 0, -length / 2) * lying, length, yaw)
				cursor = tilted * CFrame.new(0, 0, -length) * CFrame.Angles(math.rad(-pitch), 0, 0) * CFrame.Angles(0, math.rad(yaw / 2), 0)
				sinceMark += length
				if sinceMark >= LINE_EVERY then
					mark(cursor * CFrame.Angles(math.rad(pitch), 0, 0) * lying)
				end
				sinceNode += length
				if sinceNode >= NODE_EVERY and steps[#steps].mid.UpVector.Y > 0.8 then
					table.insert(shape.nodes, cursor)
					sinceNode = 0
				end
			end
			if s.roll then
				roll = math.round(roll) % 360
			end
		end
	end

	shape.mainSteps = #steps
	shape.finish = cursor * CFrame.new(0, 0, -25)
	table.insert(shape.nodes, shape.finish)
	mark(shape.finish)
	for i, p in pending do
		layFork(shape, p.open, p.to, p.pitch, p.along, p.step, p.seg, run + i)
	end
	return shape
end

-- the road's surface `along` studs further on than step `first`: looks down the course
function TrackShape.surfaceFrom(shape: Shape, first: number, along: number): (CFrame, Step)
	local steps = shape.steps
	local i = math.clamp(first, 1, #steps)
	while along > steps[i].length and steps[i + 1] and steps[i + 1].fork == steps[i].fork do
		along -= steps[i].length
		i += 1
	end
	while along < 0 and i > 1 and steps[i - 1].fork == steps[i].fork do
		i -= 1
		along += steps[i].length
	end
	local step = steps[i]
	return step.mid * CFrame.new(0, TrackShape.THICKNESS / 2, step.length / 2 - along), step
end

return TrackShape
