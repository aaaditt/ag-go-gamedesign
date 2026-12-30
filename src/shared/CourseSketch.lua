--!strict
-- What the menus know of a course's road: its wild shapes, and a small line drawing of it.
-- Both come from the route itself. Pure numbers, so it also runs outside Roblox.

local RouteKit = require(script.Parent:WaitForChild("RouteKit"))
local TrackShape = require(script.Parent:WaitForChild("TrackShape"))

export type Badge = { kind: string, count: number }
export type Point = { x: number, y: number, z: number, air: boolean } -- air: no road from here to the next
export type Outline = { main: { Point }, forks: { { Point } }, low: number, high: number }
export type Line = {
	x: number, -- its middle; the drawing is 1 wide and 1 / aspect high
	y: number,
	length: number,
	turn: number, -- degrees
	high: number, -- 0 at the bottom of the course, 1 at the top
	kind: string, -- "road" | "air" | "short"
}
export type Drawing = { lines: { Line }, startX: number, startY: number, finishX: number, finishY: number }

local Sketch = {}

local MOST = 74 -- lines of main road, unless the drawing asks for fewer
local FORK_PIECES = 8
local TILT = math.rad(30) -- how far the drawing looks down on the course

-- the wild shapes, in the order you meet them
function Sketch.badges(segments: { RouteKit.Segment }): { Badge }
	local found: { Badge } = {}
	local byKind: { [string]: Badge } = {}
	local function add(kind: string)
		local badge = byKind[kind]
		if badge then
			badge.count += 1
		else
			badge = { kind = kind, count = 1 }
			byKind[kind] = badge
			table.insert(found, badge)
		end
	end
	local onHead = false
	for _, s in segments do
		if s.half or (s.roll and math.abs(s.roll) == 180) then -- each of these turns the road over
			onHead = not onHead
			if onHead then
				add("flip")
			end
		elseif s.loop then
			add((s.turns or 1) > 1 and "coil" or "loop")
		elseif s.pipe then
			add("pipe")
		elseif s.endRadius then
			add("funnel")
		elseif s.steep and s.pitchDeg <= -50 then
			add("plunge")
		elseif s.cannon then
			add("cannon")
		elseif s.split then
			add("shortcut")
		end
	end
	return found
end

-- how hard a course is, 1 to 5, by the pace of the rival who guards it
function Sketch.level(rivalCruise: number): number
	return math.clamp(math.floor((rivalCruise - 44) / 13 * 4 + 1.5), 1, 5)
end

-- The road's middle in space. TrackShape lays shortcuts plank by plank, which is slow; a
-- drawing only needs where they leave and come back, so here those are plain places.
function Sketch.outline(segments: { RouteKit.Segment }): Outline
	local plain: { RouteKit.Segment } = {}
	local names: { string } = {}
	for i, s in segments do
		if s.split then
			table.insert(names, s.split)
			plain[i] = { length = 0, pitchDeg = 0, yawDeg = 0, place = "out " .. s.split }
		elseif s.merge then
			plain[i] = { length = 0, pitchDeg = 0, yawDeg = 0, place = "in " .. s.merge }
		else
			plain[i] = s
		end
	end
	local shape = TrackShape.walk(plain, CFrame.new(0, 0, 0))

	local main: { Point } = {}
	local low, high = math.huge, -math.huge
	local g = 1
	local flying = false
	for i, mark in shape.marks do
		local at = mark.cf.Position
		local gap = shape.gaps[g]
		if gap then
			local side = flying and -1 or 1
			local edge = gap.cf * Vector3.new(0, side * gap.drop / 2, side * gap.length / 2)
			if (edge - at).Magnitude < 1 then
				flying = not flying
				if not flying then
					g += 1
				end
			end
		end
		main[i] = { x = at.X, y = at.Y, z = at.Z, air = flying }
		low, high = math.min(low, at.Y), math.max(high, at.Y)
	end

	local forks: { { Point } } = {}
	for f, name in names do
		local from = shape.steps[shape.places["out " .. name].step].mid
		local to = shape.steps[shape.places["in " .. name].step].mid
		local a, d = from.Position, to.Position
		local reach = (d - a).Magnitude * 0.36
		local b, c = a + from.LookVector * reach, d - to.LookVector * reach
		local points: { Point } = {}
		for i = 0, FORK_PIECES do
			local t = i / FORK_PIECES
			local u = 1 - t
			local p = a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t)
			points[i + 1] = { x = p.X, y = p.Y, z = p.Z, air = false }
		end
		forks[f] = points
	end
	return { main = main, forks = forks, low = low, high = high }
end

type Flat = { x: number, y: number }

local function project(points: { Point }, turn: number): { Flat }
	local c, s = math.cos(turn), math.sin(turn)
	local flat: { Flat } = {}
	for i, p in points do
		flat[i] = { x = p.x * c - p.z * s, y = (p.x * s + p.z * c) * math.sin(TILT) - p.y * math.cos(TILT) }
	end
	return flat
end

-- keeps the points that matter: none left out is further than `slack` from the line
local function thin(flat: { Flat }, first: number, last: number, slack: number, keep: { number })
	local a, b = flat[first], flat[last]
	local dx, dy = b.x - a.x, b.y - a.y
	local long = dx * dx + dy * dy
	local worst, at = slack, 0
	for i = first + 1, last - 1 do
		local p = flat[i]
		local t = long > 0 and math.clamp(((p.x - a.x) * dx + (p.y - a.y) * dy) / long, 0, 1) or 0
		local ex, ey = p.x - a.x - dx * t, p.y - a.y - dy * t
		local off = math.sqrt(ex * ex + ey * ey)
		if off > worst then
			worst, at = off, i
		end
	end
	if at > 0 then
		thin(flat, first, at, slack, keep)
		thin(flat, at, last, slack, keep)
	else
		table.insert(keep, last)
	end
end

-- Draws it from the side that shows the most of it. `rest` is called now and then, to wait
-- for the next frame in; `most` is how many lines the main road may take.
function Sketch.draw(outline: Outline, aspect: number, rest: (() -> ())?, most: number?): Drawing
	local flat: { Flat } = {}
	local best, turn, scale, midX, midY = -1, 0, 1, 0, 0
	for view = 0, 23 do
		if rest and view % 6 == 0 then
			rest()
		end
		local angle = view * math.pi / 12
		local seen = project(outline.main, angle)
		local x0, x1, y0, y1, length = math.huge, -math.huge, math.huge, -math.huge, 0
		for i, p in seen do
			x0, x1, y0, y1 = math.min(x0, p.x), math.max(x1, p.x), math.min(y0, p.y), math.max(y1, p.y)
			if i > 1 then
				local dx, dy = p.x - seen[i - 1].x, p.y - seen[i - 1].y
				length += math.sqrt(dx * dx + dy * dy)
			end
		end
		local fits = math.min(1 / (x1 - x0), 1 / aspect / (y1 - y0))
		local downhill = seen[#seen].y > seen[1].y and 1 or 0.75 -- better if the finish is under the start
		local score = length * fits * downhill
		if score > best then
			best, turn, scale = score, angle, fits
			midX, midY = (x0 + x1) / 2, (y0 + y1) / 2
			flat = seen
		end
	end
	local function onPaper(points: { Flat })
		for _, p in points do
			p.x, p.y = (p.x - midX) * scale + 0.5, (p.y - midY) * scale + 0.5 / aspect
		end
	end
	onPaper(flat)

	-- road and flights are thinned apart, so that a line is all one or all the other
	local keep: { number } = {}
	local slack = 0.003
	repeat
		if rest then
			rest()
		end
		table.clear(keep)
		table.insert(keep, 1)
		local from = 1
		for i = 2, #flat do
			if i == #flat or outline.main[i].air ~= outline.main[from].air then
				thin(flat, from, i, slack, keep)
				from = i
			end
		end
		slack *= 1.25
	until #keep - 1 <= (most or MOST) or slack > 1 -- a road with many flights can't get below those

	local lines: { Line } = {}
	local tall = math.max(outline.high - outline.low, 1)
	local function line(a: Flat, b: Flat, height: number, kind: string)
		local dx, dy = b.x - a.x, b.y - a.y
		table.insert(lines, {
			x = (a.x + b.x) / 2,
			y = (a.y + b.y) / 2,
			length = math.sqrt(dx * dx + dy * dy),
			turn = math.deg(math.atan2(dy, dx)),
			high = math.clamp((height - outline.low) / tall, 0, 1),
			kind = kind,
		})
	end
	for k = 1, #keep - 1 do
		local a, b = keep[k], keep[k + 1]
		line(flat[a], flat[b], (outline.main[a].y + outline.main[b].y) / 2, outline.main[a].air and "air" or "road")
	end
	for _, fork in outline.forks do
		local short = project(fork, turn)
		onPaper(short)
		for i = 1, #short - 1 do
			line(short[i], short[i + 1], fork[i].y, "short")
		end
	end
	local first, last = flat[1], flat[#flat]
	return { lines = lines, startX = first.x, startY = first.y, finishX = last.x, finishY = last.y }
end

return Sketch
