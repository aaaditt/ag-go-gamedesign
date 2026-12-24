--!strict
-- The air we race through: long strokes of wind that rush past on both sides of the road,
-- and leaves, sparks, snow or spray flying by with them. DriveFx calls `step` every frame.
--
-- The strokes follow the road itself, so they bend with it and go round loops. Off the road
-- (jumps, cannons) they follow the rig's flight. Everything is made once and used again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Course = require(Shared:WaitForChild("Course"))
local K = require(Shared:WaitForChild("UIKit"))
local Quality = require(Shared:WaitForChild("Quality"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local State = require(Shared:WaitForChild("DriveState"))
local Tracks = require(Shared:WaitForChild("Tracks"))

local player = Players.LocalPlayer
local rgb = Color3.fromRGB

local SpeedWind = {}

-- ============ knobs ============
-- how hard it blows at each speed; the strokes, the screen lines and the flying bits all use it
local LADDER = { { 45, 0 }, { 60, 0.26 }, { 80, 0.55 }, { 100, 0.75 }, { 122, 0.92 }, { 150, 1 } }
local MOST, MOST_LIGHT = 32, 16 -- strokes in the air at full blow
local OPACITY = { 0.22, 0.85 } -- of a stroke, at the least and the most wind
local WIDTH = { 0.22, 0.6 } -- studs
local LENGTH = { 14, 46 } -- studs
local INNER = 11 -- no stroke nearer the middle of the road than this
local OUTSIDE = 10 -- how far past the road's edge they reach
local AHEAD, BEHIND = 105, 32 -- where they are born and where they are done
local BITS, BITS_LIGHT = 44, 20 -- flying bits a second on each side

local WHITE = rgb(250, 248, 242)
local GLINT = "rbxasset://textures/particles/sparkles_main.dds"
local PUFF = "rbxasset://textures/particles/smoke_main.dds"
local TILE = "rbxasset://textures/ui/LuaApp/graphic/gr-white-tile.png"

type World = { tint: Color3, texture: string, from: Color3, to: Color3, size: number, clear: number, glow: number, squash: number, push: Vector3 }
local WORLDS: { World } = {
	-- leaves
	{ tint = rgb(255, 238, 190), texture = TILE, from = rgb(222, 150, 52), to = rgb(150, 156, 62), size = 0.42, clear = 0.05, glow = 0, squash = 0.7, push = Vector3.new(0, -3, 0) },
	-- sparks
	{ tint = rgb(255, 214, 168), texture = GLINT, from = rgb(255, 196, 92), to = rgb(255, 96, 36), size = 0.8, clear = 0, glow = 1, squash = 0, push = Vector3.new(0, 6, 0) },
	-- snow
	{ tint = rgb(206, 232, 255), texture = PUFF, from = rgb(255, 255, 255), to = rgb(214, 232, 255), size = 0.75, clear = 0.15, glow = 0.3, squash = 0, push = Vector3.new(0, -5, 0) },
	-- spray and bubbles
	{ tint = rgb(190, 246, 240), texture = GLINT, from = rgb(214, 255, 250), to = rgb(130, 220, 236), size = 0.9, clear = 0.1, glow = 0.5, squash = 0, push = Vector3.new(0, 5, 0) },
}
local world = WORLDS[1]

function SpeedWind.ladder(speed: number): number
	for i = 2, #LADDER do
		local a, b = LADDER[i - 1], LADDER[i]
		if speed < b[1] then
			return a[2] + (b[2] - a[2]) * math.max((speed - a[1]) / (b[1] - a[1]), 0)
		end
	end
	return 1
end

local function mix(range: { number }, t: number): number
	return range[1] + (range[2] - range[1]) * t
end

-- ============ the road, looked up quickly ============
-- a frame every STEP studs, worked out when a course arrives
local STEP = 8
local OFF_ROAD = 45 -- further than this from the line and the road can't guide the wind
type Road = { frames: { CFrame }, halves: { number }, curls: { number }, fork: boolean }
local roads: { Road } = {}

local function survey(line: any, fork: boolean): Road
	local road: Road = { frames = {}, halves = {}, curls = {}, fork = fork }
	for i = 0, math.floor(line.total / STEP) do
		local d = i * STEP
		table.insert(road.frames, RaceLine.frameAt(line, d))
		table.insert(road.halves, line:HalfAt(d))
		table.insert(road.curls, line:CurlAt(d))
		if i % 60 == 59 then
			task.wait()
		end
	end
	return road
end

-- ============ strokes ============
type Stroke = {
	a: Attachment, -- the end further down the road
	b: Attachment,
	beam: Beam,
	side: number,
	hook: boolean, -- its tail curls over
	plain: boolean, -- stays white through a boost
	live: boolean,
	z: number, -- of its near end: studs behind the rig
	long: number,
	out: number, -- 0 by the road, 1 furthest out
	high: number,
	bend: number,
	level: number, -- which of `FADES` it shows
}
local FADE_STEPS = 16
local FADES: { NumberSequence } = {}
for i = 1, FADE_STEPS do
	local clear = 1 - i / FADE_STEPS
	FADES[i] = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, clear),
		NumberSequenceKeypoint.new(0.85, clear),
		NumberSequenceKeypoint.new(1, 0.5 + clear / 2),
	})
end

local function ghost(name: string, size: Vector3): Part
	return K.new("Part", {
		Name = name,
		Size = size,
		CFrame = CFrame.identity,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	}, workspace)
end

local air = ghost("SpeedWind", Vector3.one) -- stays at the origin, so its attachments are in world space
local strokes: { Stroke } = {}
for i = 1, MOST do
	local a = K.new("Attachment", {}, air) :: Attachment
	local b = K.new("Attachment", {}, air) :: Attachment
	strokes[i] = {
		a = a,
		b = b,
		beam = K.new("Beam", {
			Attachment0 = a,
			Attachment1 = b,
			FaceCamera = true,
			Segments = 10,
			LightEmission = 0.5,
			LightInfluence = 0,
			Brightness = 1.6,
			Enabled = false,
		}, air) :: Beam,
		side = i % 2 == 0 and 1 or -1,
		hook = i % 5 == 0,
		plain = i % 3 == 0,
		live = false,
		z = 0,
		long = 20,
		out = 0,
		high = 0,
		bend = 0,
		level = 0,
	}
end

-- ============ flying bits ============
local boxes: { Part } = {}
local bits: { ParticleEmitter } = {}
for i = 1, 2 do
	boxes[i] = ghost("SpeedBits", Vector3.new(14, 15, 50))
	bits[i] = K.new("ParticleEmitter", {
		Enabled = false,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		EmissionDirection = Enum.NormalId.Back,
		Speed = NumberRange.new(8, 26),
		SpreadAngle = Vector2.new(16, 16),
		Lifetime = NumberRange.new(0.9, 1.5),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-320, 320),
		LightInfluence = 0.4,
	}, boxes[i]) :: ParticleEmitter
end

-- ============ colour ============
local sequences: { [Color3]: ColorSequence } = {}
local function sequenceOf(color: Color3): ColorSequence
	local known = sequences[color]
	if not known then
		known = ColorSequence.new(color)
		sequences[color] = known
	end
	return known
end
local shownColor: Color3? = nil
local function paint(color: Color3?)
	shownColor = color
	for i, s in strokes do
		local own = i % 2 == 0 and WHITE or world.tint
		s.beam.Color = sequenceOf(if color and not s.plain then color else own)
	end
end
-- a boost colours most of the wind; nil turns it white again
function SpeedWind.color(color: Color3?)
	if color ~= shownColor then
		paint(color)
	end
end

local function dress(id: string)
	local def = Tracks.byId[id]
	world = WORLDS[def and def.world or 1] or WORLDS[1]
	for _, e in bits do
		e.Texture = world.texture
		e.Color = ColorSequence.new(world.from, world.to)
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, world.size, world.size * 0.4),
			NumberSequenceKeypoint.new(1, world.size, world.size * 0.4),
		})
		e.Squash = NumberSequence.new(world.squash)
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, world.clear),
			NumberSequenceKeypoint.new(0.8, world.clear),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.LightEmission = world.glow
		e.Acceleration = world.push
	end
	paint(shownColor)
end
dress(Course.idOf(player))

task.spawn(function()
	local loaded: Instance? = nil
	while true do
		task.wait(0.5)
		local track = Course.of(player)
		if track and track ~= loaded then
			roads = {}
			local id = Course.idOf(player)
			local whole = Course.waitFor(id, 30)
			if whole and whole == Course.of(player) then
				dress(id)
				local line = RaceLine.fromTrack(whole)
				local found: { Road } = {}
				if line then
					table.insert(found, survey(line, false))
					for _, fork in RaceLine.forksOf(whole, line) do
						table.insert(found, survey(fork.line, true))
					end
				end
				roads, loaded = found, whole
			end
		end
	end
end)

local fancy = true
Quality.watch(function(on)
	fancy = on
end)

-- ============ where the rig is on the road ============
local road: Road? = nil -- the one under us
local index = 1
local nextSearch = 0

local function nearest(on: Road, pos: Vector3): (number, number)
	local best, bestAway = 1, math.huge
	for i, frame in on.frames do
		local away = (frame.Position - pos).Magnitude
		if away < bestAway then
			best, bestAway = i, away
		end
	end
	return best, bestAway
end
-- from where we were to the nearest frame; never jumps to a road that passes over this one
local function walk(on: Road, i: number, pos: Vector3): (number, number)
	local frames = on.frames
	i = math.clamp(i, 1, #frames)
	local away = (frames[i].Position - pos).Magnitude
	for _, way in { 1, -1 } do
		while frames[i + way] do
			local other = (frames[i + way].Position - pos).Magnitude
			if other >= away then
				break
			end
			i, away = i + way, other
		end
	end
	return i, away
end
local function locate(pos: Vector3)
	local now = road
	if now and now.fork == State.onFork and table.find(roads, now) then
		local away
		index, away = walk(now, index, pos)
		if away < OFF_ROAD then
			return
		end
	end
	road = nil
	if os.clock() < nextSearch then
		return
	end
	nextSearch = os.clock() + 0.25
	local bestAway = OFF_ROAD
	for _, r in roads do
		if r.fork == State.onFork and #r.frames > 2 then
			local i, away = nearest(r, pos)
			if away < bestAway then
				road, index, bestAway = r, i, away
			end
		end
	end
end

-- ============ every frame ============
local drawn: Road? = nil -- what the strokes follow now; they fade out before it changes
local shown = 0
local at = 0 -- how far down it the rig is
local lift = 0 -- how high above it
local flight = CFrame.identity
local blowing = false

local function pathAt(d: number): CFrame
	local on = drawn
	if not on then
		return flight * CFrame.new(0, 0, at - d)
	end
	local t = math.clamp(d / STEP, 0, #on.frames - 1.001)
	local i = math.floor(t)
	return on.frames[i + 1]:Lerp(on.frames[i + 2], t - i)
end

local function place(d: number, side: number, out: number, high: number): CFrame
	local half, curl = 22, 0
	local on = drawn
	if on then
		local i = math.clamp(math.floor(d / STEP + 0.5) + 1, 1, #on.frames)
		half, curl = on.halves[i], on.curls[i]
	end
	local pipe = curl > 0.001
	local inner = math.max(INNER, half * 0.6)
	local outer = math.max(pipe and half * 0.95 or half + OUTSIDE, inner)
	-- in a pipe they hug the wall
	local up = pipe and math.min(high, 0.35 / curl) or high + lift
	return RaceLine.across(pathAt(d), side * (inner + (outer - inner) * out), curl) * CFrame.new(0, up, 0)
end

local function fresh(s: Stroke, force: number, z: number)
	s.live = true
	s.z = z
	s.long = mix(LENGTH, force) * (0.7 + 0.6 * math.random())
	s.out = math.random()
	s.high = -1.5 + 16 * math.random() ^ 1.4
	s.bend = (math.random() - 0.5) * 0.4
	local width = mix(WIDTH, force) * (0.7 + 0.6 * math.random())
	s.beam.Width0, s.beam.Width1 = width * 0.3, width
	s.beam.CurveSize0 = s.long * (s.hook and 0.9 or 0.35)
	s.beam.CurveSize1 = s.long * 0.35
end

local function setLevel(s: Stroke, level: number)
	if s.level ~= level then
		s.level = level
		if level > 0 then
			s.beam.Transparency = FADES[level]
		end
		if s.beam.Enabled ~= (level > 0) then
			s.beam.Enabled = level > 0
		end
	end
end

function SpeedWind.rest()
	if blowing then
		blowing = false
		for _, s in strokes do
			s.live = false
			setLevel(s, 0)
		end
		for _, e in bits do
			e.Enabled = false
		end
	end
end

local ALONG = CFrame.Angles(0, -math.pi / 2, 0) -- beams leave along X: back up the road
local OVER = CFrame.Angles(0, math.pi / 2, 0) * CFrame.new(0, 3.2, 0)

-- `force` is 0 to 1, from the ladder
function SpeedWind.step(chassis: BasePart, force: number, dt: number)
	local cam = workspace.CurrentCamera
	if force < 0.02 or not cam then
		SpeedWind.rest()
		return
	end
	debug.profilebegin("SpeedWind")
	blowing = true
	local pos, speed = chassis.Position, State.speed
	local going = chassis.AssemblyLinearVelocity
	local up = State.grounded and State.normal or chassis.CFrame.UpVector
	flight = CFrame.lookAt(pos, pos + (going.Magnitude > 10 and going or chassis.CFrame.LookVector), up)

	locate(pos)
	if road ~= drawn then
		shown -= 9 * dt
		if shown <= 0 then
			shown, drawn, lift = 0, road, 0
			at = road and (index - 1) * STEP or 0
			for _, s in strokes do
				s.live = false
			end
		end
	else
		shown = math.min(shown + 6 * dt, 1)
	end
	-- carried along by our speed and eased onto the measured place: measuring alone jumps in bends
	at += speed * dt
	local on = drawn
	if on and on == road then
		local rel = on.frames[index]:PointToObjectSpace(pos)
		local measured = (index - 1) * STEP + math.clamp(-rel.Z, -STEP, STEP)
		at = math.abs(measured - at) > 40 and measured or at + (measured - at) * (1 - math.exp(-5 * dt))
		local high = on.curls[index] > 0.001 and 0 or math.max(rel.Y, 0)
		lift += (high - lift) * (1 - math.exp(-6 * dt))
	end
	local last = on and (#on.frames - 1) * STEP or math.huge

	local eye = cam.CFrame
	local count = math.ceil((fancy and MOST or MOST_LIGHT) * force)
	local rush = (20 + speed * 1.25) * dt -- a little faster than the road itself
	local strength = mix(OPACITY, force) * shown * math.min(force / 0.12, 1)
	for i, s in strokes do
		if s.live then
			s.z += rush
			if s.z - s.long > BEHIND then
				if i <= count then
					fresh(s, force, -AHEAD - 40 * math.random())
				else
					s.live = false
				end
			end
		elseif i <= count then
			fresh(s, force, BEHIND - (AHEAD + BEHIND) * math.random())
		end
		local far = at - s.z + s.long
		if not s.live or far > last or far - s.long < 0 then
			setLevel(s, 0)
			continue
		end
		local a, b = place(far, s.side, s.out, s.high), place(far - s.long, s.side, s.out, s.high)
		-- seen only out at the sides of the view, and never right in front of the lens
		local seen = eye:PointToObjectSpace((a.Position + b.Position) / 2)
		local wide = math.abs(seen.X)
		local clear = seen.Z > -1 and 1 or math.clamp((wide / -seen.Z - 0.22) / 0.3, 0, 1)
		clear *= math.clamp((wide - 6) / 5, 0, 1)
		local level = math.floor(strength * clear * FADE_STEPS + 0.5)
		setLevel(s, level)
		if level > 0 then
			local tilt = CFrame.Angles(0, 0, s.bend)
			s.a.CFrame = a * ALONG * tilt
			s.b.CFrame = b * (s.hook and OVER or ALONG * tilt)
		end
	end

	local rate = math.floor((fancy and BITS or BITS_LIGHT) * force * shown / 4 + 0.5) * 4
	for i, e in bits do
		local flying = rate > 0 and at + 45 < last
		if e.Enabled ~= flying then
			e.Enabled = flying
		end
		if flying then
			if e.Rate ~= rate then
				e.Rate = rate
			end
			-- faster means born further off, or they are past before they show
			boxes[i].CFrame = place(at + 45 + speed * 0.3, i == 1 and -1 or 1, 0.4, 4)
		end
	end
	debug.profileend()
end

return SpeedWind
