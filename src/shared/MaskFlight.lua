--!strict
-- Hopping and floating without leaving the road (docs/19, section 0). Three questions:
-- how much open road lies ahead, where would a flight come down, and which way does the
-- road go while the wheels are off it. Only numbers in, only numbers out, so that
-- tools/masksim.py can fly thousands of hops over the real courses outside Roblox.

local Masks = require(script.Parent:WaitForChild("Masks"))
local SplineUtil = require(script.Parent:WaitForChild("SplineUtil"))

type Line = SplineUtil.Spline
export type Gap = { cf: CFrame, length: number } -- as TrackGen marks them: the middle, and how long
export type Survey = { line: Line, clear: { number }, low: { number } } -- studs of open road from each station; `low` for lower flights
export type Flight = {
	survey: Survey,
	low: boolean?, -- a lower flight: a road high above is no trouble
	hint: number?,
	yaw: number?, -- the road's own direction, last step
	next: Survey?, -- the road a shortcut runs into...
	nextAt: number, -- ...and how far down that is
}

local MaskFlight = {}

local STATION = 8 -- studs between two looks at the road
local LEAST_UP = 0.7 -- leaning further than this it is a wall, a loop or a drop
local RAMP = 62 -- studs before the lip of a gap that belong to its ramp
local FAR_SIDE = 12 -- and past its far edge
local CEILING_LOW, CEILING_HIGH = 9, 44 -- another road this far above is in the way of a hop
local CEILING_LOWER = 26 -- and of a lower one
local NOT_THE_SAME = 130 -- studs down the road before it can pass over itself
local FINISH = 70 -- be on the ground by then: the line is only looked for near the road
local LAND_ROOM = 40 -- studs of open road to land on
local EDGE = 5 -- studs from the road's edge to the middle of a flying rig: just inside the rail
local MOST_ASIDE = math.rad(42) -- how far the nose may turn from the road's own direction
local STRAIGHTEN = 2.2 -- /s, with the stick let go

local function flatOf(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end
local function wrap(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

-- ============ how much open road lies ahead ============
-- where a gap begins. The nearest spot won't do: a cannon may fire through a coil
local function lipOf(line: Line, gap: Gap): number
	local lip, far = gap.cf * Vector3.new(0, 0, gap.length / 2), gap.cf * Vector3.new(0, 0, -gap.length / 2)
	local best, bestOff = 0, math.huge
	for d = 0, line.total - gap.length, 6 do
		local off = (line:PosAt(d) - lip).Magnitude + (line:PosAt(d + gap.length) - far).Magnitude
		if off < bestOff then
			best, bestOff = d, off
		end
	end
	return best
end

-- Once per road. `others` are the roads that may pass over it (itself too). `ends`: it runs
-- to the finish line. `pause` is called now and then: this takes a few milliseconds.
function MaskFlight.survey(line: Line, others: { Line }, gaps: { Gap }, ends: boolean, pause: (() -> ())?): Survey
	local count = math.floor(line.total / STATION) + 1
	local shut: { boolean } = table.create(count, false)
	local under: { boolean } = table.create(count, false) -- only a road well above is in the way
	for i = 1, count do
		local d = (i - 1) * STATION
		shut[i] = line:UpAt(d).Y < LEAST_UP or line:CurlAt(d) > 0.0005
	end
	for _, gap in gaps do
		local lip = lipOf(line, gap)
		for i = 1, count do
			local d = (i - 1) * STATION
			if d > lip - RAMP and d < lip + gap.length + FAR_SIDE then
				shut[i] = true
			end
		end
		if pause then
			pause()
		end
	end
	for _, other in others do
		local at: { Vector3 }, halves: { number } = {}, {}
		for d = 0, other.total, STATION * 2 do
			table.insert(at, other:PosAt(d))
			table.insert(halves, other:HalfAt(d))
		end
		for i = 1, count do
			if shut[i] then
				continue
			end
			local d = (i - 1) * STATION
			local here, half = line:PosAt(d), line:HalfAt(d)
			for j, p in at do
				local over = p.Y - here.Y
				if over > CEILING_LOW and over < CEILING_HIGH and (other ~= line or math.abs((j - 1) * STATION * 2 - d) > NOT_THE_SAME) then
					local x, z, reach = p.X - here.X, p.Z - here.Z, half + halves[j]
					if x * x + z * z < reach * reach then
						if over < CEILING_LOWER then
							shut[i] = true
							break
						end
						under[i] = true
					end
				end
			end
			if pause and i % 60 == 0 then
				pause()
			end
		end
	end
	local clear: { number }, low: { number } = table.create(count, 0), table.create(count, 0)
	local room = ends and -FINISH or 0
	local lowRoom = room
	for i = count, 1, -1 do
		room = (shut[i] or under[i]) and 0 or room + STATION
		lowRoom = shut[i] and 0 or lowRoom + STATION
		clear[i], low[i] = math.max(room, 0), math.max(lowRoom, 0)
	end
	return { line = line, clear = clear, low = low }
end

local function clearAt(survey: Survey, d: number, low: boolean?): number
	local rooms = low and survey.low or survey.clear
	return rooms[math.clamp(math.floor(d / STATION) + 1, 1, #rooms)]
end

-- open road from `d` on, and on past the end of a shortcut
function MaskFlight.clearFrom(f: Flight, d: number): number
	local room = clearAt(f.survey, d, f.low)
	local after = f.next
	if after and d + room >= f.survey.line.total - STATION * 2 then
		room += clearAt(after, f.nextAt, f.low)
	end
	return room
end

-- ============ where a flight would come down ============
-- Studs down the road until the wheels touch it again, from `height` above where they roll.
function MaskFlight.landing(f: Flight, d: number, height: number, speed: number, up: number, fall: number?, seconds: number, gravity: number): number
	local line = f.survey.line
	local from, t = d, 0
	local y, vy = line:PosAt(d).Y + height, up
	local dt = 0.05
	while t < 8 do
		t += dt
		vy -= gravity * dt
		if fall and t < seconds then
			vy = math.max(vy, -fall)
		end
		y += vy * dt
		local slope = line:TangentAt(math.min(d, line.total - 5)).Y
		d += speed * dt / math.sqrt(math.max(1 - slope * slope, 0.1))
		if d >= line.total then -- a shortcut's end: carry on at its slope
			y -= slope * speed * dt
		end
		if t > 0.25 and y <= line:PosAt(d).Y then
			break
		end
	end
	return d - from
end

-- a bend leans: how much higher its surface is, this far to the right of its middle
local function leanOf(up: Vector3, right: Vector3, aside: number): number
	return up.Y > 0.5 and -aside * (up.X * right.X + up.Z * right.Z) / up.Y or 0
end

-- Where a rig is over the road: how far down, how far to the right, how high
function MaskFlight.place(f: Flight, at: Vector3): (number, number, number)
	local line = f.survey.line
	local d, hint = line:NearestDist(at, f.hint)
	f.hint = hint
	local right = flatOf(line:TangentAt(math.min(d, line.total - 5))):Cross(Vector3.yAxis).Unit
	local to = at - line:PosAt(d)
	local aside = to:Dot(right)
	return d, aside, to.Y - leanOf(line:UpAt(d), right, aside)
end

-- May this hop or float begin here? If not, a lower one may (Masks.RISES), or else a dash.
function MaskFlight.mayFly(f: Flight, at: Vector3, move: Masks.Move, up: number, speed: number, gravity: number): boolean
	local d, aside, height = MaskFlight.place(f, at)
	if math.abs(aside) > f.survey.line:HalfAt(d) + 4 or height < -8 then
		return false -- already off it
	end
	-- a float can be cut short, so only its rise has to fit; a hop is thrown and must land
	local far = MaskFlight.landing(f, d, height, speed, up, nil, 0, gravity)
	return MaskFlight.clearFrom(f, d) >= far + LAND_ROOM
end

-- The way a flight will go, a tenth of a second at a time, down to just above the road:
-- KartController looks along it for gates and beams, which no table knows about.
function MaskFlight.path(f: Flight, at: Vector3, up: number, fall: number?, seconds: number, speed: number, gravity: number): { Vector3 }
	local line = f.survey.line
	local d, aside = MaskFlight.place(f, at)
	local y, vy = at.Y, up
	local out = { at }
	for i = 1, 80 do
		vy -= gravity * 0.1
		if fall and i * 0.1 < seconds then
			vy = math.max(vy, -fall)
		end
		y += vy * 0.1
		d += speed * 0.1
		if d > line.total - 6 then
			break -- a shortcut's end; what follows is open, or mayFly had said no
		end
		local right = flatOf(line:TangentAt(d)):Cross(Vector3.yAxis).Unit
		local on = line:PosAt(d)
		if vy < 0 and y - on.Y - leanOf(line:UpAt(d), right, aside) < 8 then
			break
		end
		table.insert(out, Vector3.new(on.X, y, on.Z) + right * aside)
	end
	return out
end

-- Time to come down: any later and the flight would end in whatever comes next.
function MaskFlight.mustLand(f: Flight, at: Vector3, vy: number, speed: number, gravity: number): boolean
	local d, _, height = MaskFlight.place(f, at)
	local clear = MaskFlight.clearFrom(f, d)
	if clear > 700 then
		return false -- nothing for miles; no need to work it out
	end
	return MaskFlight.landing(f, d, height, speed, vy, nil, 0, gravity) + LAND_ROOM + speed * 0.1 >= clear
end

-- ============ along the road, without touching it ============
-- One step. The heading bends with the road; steering turns it within that, and the
-- road's edges hold it. Returns the new heading and the level speed to fly with.
function MaskFlight.follow(f: Flight, at: Vector3, heading: number, speed: number, steering: boolean, dt: number): (number, Vector3)
	local d, aside = MaskFlight.place(f, at)
	local after = f.next
	if after and d >= f.survey.line.total - 10 then -- off the end of a shortcut
		f.survey, f.next, f.yaw = after, nil, nil
		local perStation = #after.line.samples / after.line.total
		f.hint = math.max(math.floor(f.nextAt * perStation) - 20, 1)
		d, aside = MaskFlight.place(f, at)
	end
	local line = f.survey.line
	local from = math.clamp(d, 0, line.total - 16)
	local way = flatOf(line:PosAt(from + 16) - line:PosAt(from)).Unit
	local yaw = math.atan2(-way.X, -way.Z)
	if f.yaw then
		heading += wrap(yaw - f.yaw)
	end
	f.yaw = yaw
	local off = math.clamp(wrap(heading - yaw), -MOST_ASIDE, MOST_ASIDE) -- left is positive
	if not steering then
		off *= math.exp(-STRAIGHTEN * dt)
	end
	local right = way:Cross(Vector3.yAxis)
	local reach = math.max(line:HalfAt(d) * line:UpAt(d).Y - EDGE, 4) -- a road that leans is narrower from above
	local sideways = -math.sin(off) * speed
	-- the nearer the edge, the slower towards it; over it, back in
	sideways = math.clamp(sideways, math.min((-reach - aside) * 6, 60), math.max((reach - aside) * 6, -60))
	sideways = math.clamp(sideways, -speed * 0.7, speed * 0.7)
	off = -math.asin(math.clamp(sideways / math.max(speed, 1), -1, 1))
	return yaw + off, way * (math.cos(off) * speed) + right * sideways
end

return MaskFlight
