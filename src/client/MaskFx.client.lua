--!strict
-- What a mask's ability looks like: one effect each, on our own rig (`maskUsed`, at once), on
-- real racers (the MaskFx remote) and on rivals (`rivalMask`, from HeatView). Nothing here
-- changes how anybody drives.
--
--   dash    streaks along both flanks          charge  a bow wave, sparks at the horns
--   twin    two sparks circling the rig        grip    bright tracks with toe prints
--   hop     a tower of rings, a kick of dust   boil    steam from both sides
--   float   a seed clock overhead              pull    field lines to the racer ahead
--
-- Everything hangs on one anchor at the origin and is pooled; each frame only moves it. Light
-- graphics get fewer pieces, never a different picture.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Company = require(Shared:WaitForChild("Company"))
local K = require(Shared:WaitForChild("UIKit"))
local Masks = require(Shared:WaitForChild("Masks"))
local MaskModel = require(Shared:WaitForChild("MaskModel"))
local Quality = require(Shared:WaitForChild("Quality"))
local State = require(Shared:WaitForChild("DriveState"))

local player = Players.LocalPlayer
local SIGHT = 420 -- studs from the camera; beyond this nobody would see it
local WHITE = Color3.new(1, 1, 1)
local DUST = Color3.fromRGB(226, 208, 178)
local ROAD = -3.1 -- just over the road, from the middle of a rig
local BEHIND = CFrame.Angles(math.rad(90), 0, 0) -- lays a flat ring across the road; its up points backwards

local fancy = true
Quality.watch(function(on: boolean)
	fancy = on
end)
local function few(count: number): number
	return fancy and count or math.ceil(count / 2)
end

-- sits at the origin, so its attachments' CFrames are world CFrames
local stage = Instance.new("Folder")
stage.Name = "MaskFx"
stage.Parent = workspace
local anchor = K.new("Part", {
	Name = "Anchor",
	Size = Vector3.one,
	Transparency = 1,
	Anchored = true,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	CastShadow = false,
	CFrame = CFrame.identity,
}, stage) :: Part
local function mark(): Attachment
	return K.new("Attachment", {}, anchor) :: Attachment
end

-- ============ time ============
type Step = (dt: number, now: number) -> boolean -- false when done
local live: { Step } = {}
local function during(seconds: number, step: (t: number) -> (), finish: () -> ())
	local started = os.clock()
	table.insert(live, function(_: number, now: number): boolean
		local t = (now - started) / seconds
		if t >= 1 then
			finish()
			return false
		end
		step(math.max(t, 0))
		return true
	end)
end

-- ============ rings and lines ============
local function beam(a0: Attachment, a1: Attachment, segments: number): Beam
	return K.new("Beam", {
		Attachment0 = a0,
		Attachment1 = a1,
		Segments = segments,
		FaceCamera = true,
		LightEmission = 0.7,
		LightInfluence = 0,
		Transparency = NumberSequence.new(0.1),
		Enabled = false,
	}, anchor) :: Beam
end

-- a circle made of two bent beams, lying flat in its CFrame
type Ring = { a: Attachment, b: Attachment, near: Beam, far: Beam }
local rings: { Ring } = {}
local QUARTER = CFrame.Angles(0, math.rad(-90), 0)
local function takeRing(color: Color3): Ring
	local ring = table.remove(rings)
	if not ring then
		local a, b = mark(), mark()
		ring = { a = a, b = b, near = beam(a, b, 16), far = beam(a, b, 16) }
	end
	local r = ring :: Ring
	r.near.Color, r.far.Color = ColorSequence.new(color), ColorSequence.new(color)
	return r
end
local function putRing(r: Ring, cf: CFrame, radius: number, width: number)
	r.a.CFrame = cf * CFrame.new(-radius, 0, 0) * QUARTER
	r.b.CFrame = cf * CFrame.new(radius, 0, 0) * QUARTER
	local bend = radius * 4 / 3
	r.near.CurveSize0, r.near.CurveSize1 = bend, -bend
	r.far.CurveSize0, r.far.CurveSize1 = -bend, bend
	for _, b in { r.near, r.far } do
		b.Width0, b.Width1 = width, width
		b.Enabled = true
	end
end
local function giveRing(r: Ring)
	r.near.Enabled, r.far.Enabled = false, false
	table.insert(rings, r)
end
local function shock(cf: CFrame, from: number, to: number, seconds: number, color: Color3, width: number)
	local r = takeRing(color)
	during(seconds, function(t)
		putRing(r, cf, from + (to - from) * (1 - (1 - t) ^ 2), width * (1 - t * t))
	end, function()
		giveRing(r)
	end)
end

type Line = { a: Attachment, b: Attachment, beam: Beam }
local lines: { Line } = {}
local function takeLine(color: Color3): Line
	local line = table.remove(lines)
	if not line then
		local a, b = mark(), mark()
		line = { a = a, b = b, beam = beam(a, b, 14) }
	end
	(line :: Line).beam.Color = ColorSequence.new(color)
	return line :: Line
end
local function giveLine(l: Line)
	l.beam.Enabled = false
	table.insert(lines, l)
end

-- A ribbon left in the air by two marks. It must have faded before it is used again, or it
-- would be drawn from the old rig to the new one.
type Ribbon = { a: Attachment, b: Attachment, trail: Trail }
local ribbons: { Ribbon } = {}
local function takeRibbon(color: Color3, life: number, faces: boolean, a: Vector3, b: Vector3): Ribbon
	local found = table.remove(ribbons)
	if not found then
		local a0, a1 = mark(), mark()
		found = {
			a = a0,
			b = a1,
			trail = K.new("Trail", { Attachment0 = a0, Attachment1 = a1, LightInfluence = 0, LightEmission = 0.5, MinLength = 0.4, Enabled = false }, anchor) :: Trail,
		}
	end
	local r = found :: Ribbon
	r.a.Position, r.b.Position = a, b
	r.trail.Color = ColorSequence.new(color:Lerp(WHITE, 0.35), color)
	r.trail.Transparency = NumberSequence.new(0.1, 1)
	r.trail.Lifetime = life
	r.trail.FaceCamera = faces
	r.trail:Clear()
	r.trail.Enabled = true
	return r
end
local function giveRibbon(r: Ribbon)
	r.trail.Enabled = false
	task.delay(r.trail.Lifetime + 0.1, table.insert, ribbons, r)
end

-- ============ solid pieces ============
local spare: { Part } = {}
local function takePart(shape: Enum.PartType, color: Color3, size: Vector3, clear: number): Part
	local p = table.remove(spare) or K.new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = Enum.Material.Neon }, nil) :: Part
	p.Shape, p.Color, p.Size, p.Transparency = shape, color, size, clear
	p.Parent = stage
	return p
end
local function givePart(p: Part)
	p.Parent = nil
	table.insert(spare, p)
end

-- ============ particles ============
local JETS: { [string]: { [string]: any } } = {
	puff = { tex = "smoke_main", Size = NumberSequence.new(2, 7), Transparency = NumberSequence.new(0.35, 1), Lifetime = NumberRange.new(0.4, 0.9), Speed = NumberRange.new(10, 24), SpreadAngle = Vector2.new(180, 180), Drag = 3 },
	kick = { tex = "smoke_main", Size = NumberSequence.new(2.5, 8), Transparency = NumberSequence.new(0.3, 1), Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(26, 44), SpreadAngle = Vector2.new(180, 6), EmissionDirection = Enum.NormalId.Front, Drag = 4 }, -- all round, along the road
	spark = { tex = "sparkles_main", Size = NumberSequence.new(1.8, 0), Lifetime = NumberRange.new(0.3, 0.8), Speed = NumberRange.new(26, 60), SpreadAngle = Vector2.new(180, 180), Drag = 3, LightEmission = 1, LightInfluence = 0 },
	grind = { tex = "sparkles_main", Size = NumberSequence.new(1, 0), Lifetime = NumberRange.new(0.2, 0.45), Speed = NumberRange.new(24, 46), SpreadAngle = Vector2.new(22, 22), Acceleration = Vector3.new(0, -50, 0), LightEmission = 1, LightInfluence = 0, Rate = 44 },
	steam = { tex = "smoke_main", Size = NumberSequence.new(1.2, 6), Transparency = NumberSequence.new(0.3, 1), Lifetime = NumberRange.new(0.45, 0.9), Speed = NumberRange.new(20, 32), SpreadAngle = Vector2.new(10, 10), Drag = 1.5, LightEmission = 0.25, Rate = 30 },
	seeds = { tex = "sparkles_main", Size = NumberSequence.new(1.1, 0.7), Transparency = NumberSequence.new(0, 1), Lifetime = NumberRange.new(1.1, 1.9), Speed = NumberRange.new(3, 9), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -3, 0), RotSpeed = NumberRange.new(-60, 60), LightEmission = 0.7, LightInfluence = 0, Rate = 18 },
}
type Jet = { at: Attachment, e: ParticleEmitter }
local jets: { [string]: { Jet } } = {}
local function takeJet(kind: string, color: Color3): Jet
	local idle = jets[kind] or {}
	jets[kind] = idle
	local jet = table.remove(idle)
	if not jet then
		local at = mark()
		local props = table.clone(JETS[kind])
		props.Texture = "rbxasset://textures/particles/" .. props.tex .. ".dds"
		props.tex = nil
		props.Enabled = false
		props.Rotation = NumberRange.new(0, 360)
		props.Rate = (props.Rate or 0)
		jet = { at = at, e = K.new("ParticleEmitter", props, at) :: ParticleEmitter }
	end
	local j = jet :: Jet
	j.e.Color = ColorSequence.new(color)
	local rate = JETS[kind].Rate
	if rate then
		j.e.Rate = few(rate)
	end
	return j
end
-- not to be recoloured while anything of the last one is still in the air
local AIRBORNE = 2
local function giveJet(kind: string, j: Jet)
	j.e.Enabled = false
	task.delay(AIRBORNE, table.insert, jets[kind], j)
end
local function burst(kind: string, cf: CFrame, count: number, color: Color3)
	local j = takeJet(kind, color)
	j.at.CFrame = cf
	j.e:Emit(few(count))
	giveJet(kind, j)
end

-- ============ the effects ============
-- `move` places it round the rig, every frame, with 0 to 1 for how far in or out it is; `done`
-- hands the pieces back.
type Effect = { move: (cf: CFrame, now: number, shown: number) -> (), done: () -> () }
type Make = (root: BasePart, color: Color3, own: boolean) -> Effect
local make: { [string]: Make } = {}

function make.dash(root, color, own)
	local back = root.CFrame * CFrame.new(0, 1, 6)
	shock(back * BEHIND, 2, 12, 0.35, color, 1.8)
	shock(back * BEHIND, 1, 7, 0.45, WHITE, 0.8)
	burst("puff", back, 10, color:Lerp(WHITE, 0.6))
	local spots = { Vector3.new(4.6, 0, 2), Vector3.new(-4.6, 0, 2), Vector3.new(3.6, 3, 4), Vector3.new(-3.6, 3, 4), Vector3.new(5.2, -1.8, 4), Vector3.new(-5.2, -1.8, 4) }
	local list: { Ribbon } = {}
	local life = own and 0.12 or 0.42 -- our own end short of the camera, 18 studs back
	for i = 1, fancy and 6 or 2 do
		list[i] = takeRibbon(color, life, true, root.CFrame * spots[i], root.CFrame * (spots[i] + Vector3.yAxis * 0.8))
	end
	return {
		move = function(cf, _, shown)
			for i, r in list do
				r.a.Position, r.b.Position = cf * spots[i], cf * (spots[i] + Vector3.yAxis * 0.8 * shown)
			end
		end,
		done = function()
			for _, r in list do
				giveRibbon(r)
			end
		end,
	}
end

function make.twin(root, color)
	burst("spark", root.CFrame * CFrame.new(0, 1, 5), 20, color)
	shock(root.CFrame * CFrame.new(0, 1, 5) * BEHIND, 9, 2, 0.25, color, 1.4) -- snaps shut
	local function spot(cf: CFrame, i: number, now: number): Vector3
		local a = now * 15 + i * math.pi
		return cf * Vector3.new(math.cos(a) * 5.4, 1 + math.sin(a) * 4, 1)
	end
	local now0 = os.clock()
	local balls: { Part }, tails: { Ribbon } = {}, {}
	for i = 1, 2 do
		local at = spot(root.CFrame, i, now0)
		balls[i] = takePart(Enum.PartType.Ball, color, Vector3.one, 0)
		tails[i] = takeRibbon(color, fancy and 0.5 or 0.25, true, at, at + Vector3.yAxis)
	end
	return {
		move = function(cf, now, shown)
			for i, ball in balls do
				local at = spot(cf, i, now)
				ball.Position = at
				ball.Size = Vector3.one * (0.3 + 1.3 * shown + math.sin(now * 50 + i) * 0.2)
				tails[i].a.Position, tails[i].b.Position = at + cf.UpVector * 0.5, at - cf.UpVector * 0.5
			end
		end,
		done = function()
			for i, ball in balls do
				givePart(ball)
				giveRibbon(tails[i])
			end
		end,
	}
end

function make.hop(root, color)
	local floor = root.CFrame * CFrame.new(0, ROAD, 0)
	burst("kick", floor, 26, DUST)
	shock(floor, 3, 20, 0.5, DUST, 2.2)
	for i = 0, fancy and 3 or 1 do -- like a spring let go
		task.delay(i * 0.07, function()
			shock(floor * CFrame.new(0, 1 + i * 4, 0), 8 - i, 5 - i, 0.45, color, 1.3)
		end)
	end
	local spots = { Vector3.new(3.4, -2.4, 3), Vector3.new(-3.4, -2.4, 3) }
	local list: { Ribbon } = {}
	for i, at in spots do
		list[i] = takeRibbon(color, 0.6, true, root.CFrame * at, root.CFrame * (at + Vector3.xAxis))
	end
	return {
		move = function(cf, _, shown)
			for i, r in list do
				r.a.Position, r.b.Position = cf * spots[i], cf * (spots[i] + Vector3.xAxis * 1.1 * shown)
			end
		end,
		done = function()
			for _, r in list do
				giveRibbon(r)
			end
		end,
	}
end

function make.float(root, color)
	shock(root.CFrame * CFrame.new(0, ROAD, 0), 3, 13, 0.6, color, 1.4)
	local count = fancy and 9 or 5
	local spokes: { Part }, tufts: { Part } = {}, {}
	for i = 1, count do
		spokes[i] = takePart(Enum.PartType.Block, color:Lerp(WHITE, 0.4), Vector3.one, 0.35)
		tufts[i] = takePart(Enum.PartType.Ball, color, Vector3.one, 0.1)
	end
	local heart = takePart(Enum.PartType.Ball, color, Vector3.one, 0)
	local stalk = takeLine(color:Lerp(WHITE, 0.4))
	local seeds = takeJet("seeds", color:Lerp(WHITE, 0.35))
	seeds.at.CFrame = root.CFrame * CFrame.new(0, 9, 0)
	seeds.e.Enabled = true
	return {
		move = function(cf, now, shown)
			local open = math.max(shown, 0.05)
			local hub = cf * CFrame.new(0, 10, 0) * CFrame.Angles(math.sin(now * 2) * 0.08, now * 0.9, math.cos(now * 1.7) * 0.08)
			for i, spoke in spokes do
				local arm = hub * CFrame.Angles(0, i / count * 2 * math.pi, 0) * CFrame.Angles(math.rad(-10 + 70 * (1 - open)), 0, 0)
				spoke.Size = Vector3.new(0.22, 0.22, 7 * open)
				spoke.CFrame = arm * CFrame.new(0, 0, -3.5 * open)
				tufts[i].Size = Vector3.one * 1.5 * open
				tufts[i].CFrame = arm * CFrame.new(0, 0.2, -7 * open)
			end
			heart.Size = Vector3.one * 1.8 * open
			heart.CFrame = hub
			stalk.a.CFrame, stalk.b.CFrame = CFrame.new(cf * Vector3.new(0, 4.5, 0)), CFrame.new(hub.Position)
			stalk.beam.CurveSize0, stalk.beam.CurveSize1 = 0, 0
			stalk.beam.Width0, stalk.beam.Width1 = 0.3, 0.3
			stalk.beam.Enabled = true
			seeds.at.CFrame = hub
		end,
		done = function()
			for i, spoke in spokes do
				givePart(spoke)
				givePart(tufts[i])
			end
			givePart(heart)
			giveLine(stalk)
			giveJet("seeds", seeds)
		end,
	}
end

function make.charge(root, color)
	burst("spark", root.CFrame * CFrame.new(0, 1, -5), 16, color)
	shock(root.CFrame * CFrame.new(0, 1, -6) * BEHIND, 2, 9, 0.35, color, 1.8)
	local waves: { Line }, horns: { Jet } = {}, {}
	for i = 1, fancy and 4 or 2 do
		waves[i] = takeLine(i > 2 and K.BRASS or color)
	end
	for i, s in { -1, 1 } do
		horns[i] = takeJet("grind", color:Lerp(WHITE, 0.3))
		horns[i].at.CFrame = root.CFrame * CFrame.new(s * 3.6, 1, -5)
		horns[i].e.Enabled = true
	end
	return {
		move = function(cf, now, shown)
			for i, w in waves do -- from the nose out and round, like a pair of horns
				local s, inner = i % 2 == 0 and 1 or -1, i > 2
				local reach = inner and 5 or 7
				local y = inner and 2.4 or 0.2
				-- a beam leaves along its mark's right, so these face forwards and then back
				w.a.CFrame = cf * CFrame.new(s * 0.4, y, -8.5 - math.sin(now * 30) * 0.4) * CFrame.Angles(0, s > 0 and 0 or math.pi, 0)
				w.b.CFrame = cf * CFrame.new(s * reach, y + 0.4, inner and -1 or 2.5) * CFrame.Angles(0, math.rad(-90), 0)
				w.beam.CurveSize0, w.beam.CurveSize1 = 5, 5
				w.beam.Width0 = (inner and 0.7 or 2) * shown
				w.beam.Width1 = 0.2
				w.beam.Enabled = true
			end
			for i, s in { -1, 1 } do
				horns[i].at.CFrame = cf * CFrame.new(s * 3.6, 1, -5) * CFrame.Angles(math.rad(70), 0, s * -0.4)
			end
		end,
		done = function()
			for _, w in waves do
				giveLine(w)
			end
			for _, j in horns do
				giveJet("grind", j)
			end
		end,
	}
end

function make.grip(root, color)
	shock(root.CFrame * CFrame.new(0, ROAD, 0), 9, 3, 0.3, color, 1.5) -- sucks down onto the road
	local tracks: { Ribbon } = {}
	for i, s in { -1, 1 } do
		tracks[i] = takeRibbon(color, fancy and 1.8 or 0.9, false, root.CFrame * Vector3.new(s * 3.1, ROAD, 4), root.CFrame * Vector3.new(s * 4.7, ROAD, 4))
	end
	local nextAt, side = 0, 1
	return {
		move = function(cf, now, shown)
			for i, s in { -1, 1 } do
				tracks[i].a.Position, tracks[i].b.Position = cf * Vector3.new(s * 3.1, ROAD, 4), cf * Vector3.new(s * (3.1 + 1.6 * shown), ROAD, 4)
			end
			if fancy and now >= nextAt and shown == 1 then -- a round toe print, left and right in turn
				nextAt, side = now + 0.13, -side
				local at = cf * CFrame.new(side * 6.2, ROAD, 2)
				shock(at, 1.3, 1.5, 0.9, color, 0.9)
			end
		end,
		done = function()
			for _, r in tracks do
				giveRibbon(r)
			end
		end,
	}
end

function make.boil(root, color)
	burst("puff", root.CFrame * CFrame.new(0, 4, 2), 16, color)
	local spouts: { Jet } = {}
	local function place(cf: CFrame)
		for i, s in { -1, 1 } do -- up and out, clear of the road ahead
			spouts[i].at.CFrame = cf * CFrame.new(s * 3.6, 1.5, 3) * CFrame.Angles(math.rad(35), 0, s * math.rad(-52))
		end
	end
	for i = 1, 2 do
		spouts[i] = takeJet("steam", color:Lerp(WHITE, 0.4))
	end
	place(root.CFrame)
	for _, j in spouts do
		j.e.Enabled = true
	end
	local fire = takeRing(K.CORAL)
	return {
		move = function(cf, now, shown)
			place(cf)
			-- the stove under it, breathing
			putRing(fire, cf * CFrame.new(0, ROAD + 0.3, 0), 6 + math.sin(now * 9) * 0.5, (1 + math.sin(now * 18) * 0.3) * shown)
		end,
		done = function()
			for _, j in spouts do
				giveJet("steam", j)
			end
			giveRing(fire)
		end,
	}
end

-- the nearest racer ahead of us, within the ability's reach
local function racerAhead(): BasePart?
	local best: BasePart?, near = nil, 250
	for _, other in Company.near do
		if other.gap > 20 and other.gap < near and other.root.Parent then
			best, near = other.root, other.gap
		end
	end
	return best
end

function make.pull(root, color, own)
	shock(root.CFrame * CFrame.new(0, 1, -7) * BEHIND, 10, 2, 0.35, color, 1.5)
	local field: { Line }, hoops: { Ring } = {}, {}
	local each = fancy and 3 or 1
	for i = 1, each * 2 do
		field[i] = takeLine(i <= 2 and color or color:Lerp(WHITE, 0.4))
	end
	for i = 1, fancy and 3 or 2 do
		hoops[i] = takeRing(color)
	end
	return {
		move = function(cf, now, shown)
			local ahead = own and racerAhead() or nil
			local from = cf * Vector3.new(0, 1, -6)
			local to = ahead and ahead.Position + Vector3.yAxis or cf * Vector3.new(0, 2, -48)
			local far = (to - from).Magnitude
			if far < 4 then
				return
			end
			-- long ones stop short: only the pull towards somebody matters, not a line to them
			local tip = from:Lerp(to, math.min(1, 70 / far))
			local aim = CFrame.lookAt(from, tip)
			for i, l in field do
				local s, ring = i % 2 == 0 and 1 or -1, math.ceil(i / 2)
				-- out from one pole and in at the other, as filings lie round a magnet
				l.a.CFrame = aim * CFrame.new(s * 2.2, 0, 0) * CFrame.Angles(0, math.rad(90) - s * math.rad(18 * ring), 0)
				l.b.CFrame = aim.Rotation * CFrame.Angles(0, math.rad(90) + s * math.rad(18 * ring), 0) + tip
				local bend = math.min(far, 70) * 0.4
				l.beam.CurveSize0, l.beam.CurveSize1 = bend, bend
				local width = (0.55 + 0.25 * math.sin(now * 12 - ring)) * shown
				l.beam.Width0, l.beam.Width1 = width, width * 0.5
				l.beam.Enabled = true
			end
			for i, r in hoops do -- running in towards us
				local t = (now * 1.6 + i / #hoops) % 1
				putRing(r, CFrame.new(from:Lerp(tip, 1 - t)) * aim.Rotation * BEHIND, 1.5 + 4.5 * t, 0.7 * math.sin(t * math.pi) * shown)
			end
		end,
		done = function()
			for _, l in field do
				giveLine(l)
			end
			for _, r in hoops do
				giveRing(r)
			end
		end,
	}
end

-- ============ who is using one ============
type Run = { root: BasePart, kind: string, effect: Effect, started: number, untilAt: number, worn: Model? }
local runs: { [any]: Run } = {} -- by player, or by a rival's root
local EASE = 0.18 -- seconds to grow in, and out

local function maskOn(who: Player): Model?
	local character = who.Character
	for _, child in character and character:GetChildren() or {} do
		if child.Name == "Mask" and child:IsA("Model") then
			return child
		end
	end
	return nil
end

local function stop(key: any)
	local run = runs[key]
	if run then
		runs[key] = nil
		MaskModel.light(run.worn, false)
		run.effect.done()
	end
end

-- over: it goes the way it came, instead of being cut off
local function fadeOut(key: any)
	local run = runs[key]
	if run then
		run.untilAt = math.min(run.untilAt, os.clock() + EASE)
	end
end

local function start(key: any, root: BasePart, id: string, kind: string, seconds: number, own: boolean)
	stop(key)
	local def, build = Masks.byId[id], make[kind]
	if not (def and build) then
		return
	end
	local worn = typeof(key) == "Instance" and key:IsA("Player") and maskOn(key) or nil
	local now = os.clock()
	runs[key] = { root = root, kind = kind, effect = build(root, def.color, own), started = now, untilAt = now + seconds, worn = worn }
	MaskModel.light(worn, true)
end

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	for i = #live, 1, -1 do
		-- taken out first, so a step that breaks can't stop the rest every frame
		local step = live[i]
		live[i] = live[#live]
		live[#live] = nil
		if step(dt, now) then
			table.insert(live, step)
		end
	end
	for key, run in runs do
		if now >= run.untilAt or not run.root:IsDescendantOf(workspace) then
			stop(key)
			continue
		end
		run.effect.move(run.root.CFrame, now, math.clamp(math.min(now - run.started, run.untilAt - now) / EASE, 0, 1))
	end
end)

local function seen(at: Vector3): boolean
	local cam = workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - at).Magnitude < SIGHT
end
local function rigOf(who: Player): BasePart?
	local kart = workspace:FindFirstChild(who.Name .. "_Kart")
	local root = kart and kart:FindFirstChild("Chassis")
	return root and root:IsA("BasePart") and root or nil
end

-- ============ our own ============
-- `maskMove` says what the ability is and `maskUsed` whose; either may come first, and a
-- second dash may bring only one of them. So: once, when both have had their say.
type Wanted = { id: string?, move: Masks.Move? }
local wanted: Wanted? = nil
local crashes = 0 -- stacks burst in this charge
local function begin()
	local want = wanted
	wanted = nil
	local root = State.chassis or rigOf(player)
	local id = want and want.id or player:GetAttribute("MaskId")
	local def = type(id) == "string" and Masks.byId[id] or nil
	if not (want and root and def) then
		return
	end
	local move = want.move or def.move
	local kind = State.mask ~= "" and State.mask or move.kind -- a hop in a loop has become a dash
	crashes = 0
	-- `maskEnd` says when it is over; this is only in case it never comes
	start(player, root, def.id, kind, move.seconds + (move.longest or 0) + 0.3, true)
end
local function want(id: string?, move: Masks.Move?)
	if not wanted then
		task.defer(begin)
	end
	local w: Wanted = wanted or { id = nil, move = nil }
	w.id, w.move = id or w.id, move or w.move
	wanted = w
end
Bus.on("maskUsed", function(id: any)
	if type(id) == "string" then
		want(id, nil)
	end
end)
Bus.on("maskMove", function(move: any)
	if type(move) == "table" and type(move.kind) == "string" and type(move.seconds) == "number" then
		want(nil, move)
	end
end)
Bus.on("maskEnd", function()
	fadeOut(player)
end)
for _, event in { "reset", "forceReset", "finished", "playMode" } do
	Bus.on(event, function()
		wanted = nil
		stop(player)
	end)
end

-- Old Ram through a wall of stacks: the bigger, the more of them it has been through.
local lastCrash = 0
Bus.on("smash", function()
	local run = runs[player]
	local now = os.clock()
	if not run or run.kind ~= "charge" or now - lastCrash < 0.1 then -- several stacks in one go
		return
	end
	lastCrash = now
	crashes = math.min(crashes + 1, 5)
	local big = 1 + crashes * 0.18
	local color = Masks.byId.ram.color
	local cf = run.root.CFrame * CFrame.new(0, 2, -5)
	shock(cf * BEHIND, 3, 22 * big, 0.45, color, 3.4)
	shock(cf * BEHIND, 2, 14 * big, 0.55, K.CREAM, 1.6)
	shock(run.root.CFrame * CFrame.new(0, ROAD, 0), 4, 30 * big, 0.6, color, 2.4)
	burst("spark", cf, math.floor(44 * big), color)
	burst("spark", cf, 20, K.BRASS)
	burst("puff", cf, 18, K.CREAM)
	-- a ball of light, gone before it is in the way, and spokes thrown out from it
	local flash = takePart(Enum.PartType.Ball, color:Lerp(WHITE, 0.5), Vector3.one, 0.2)
	local spokes: { Part } = {}
	for i = 1, fancy and 10 or 5 do
		spokes[i] = takePart(Enum.PartType.Block, i % 2 == 0 and K.BRASS or color, Vector3.one, 0)
	end
	local root = run.root
	during(0.32, function(t)
		local at = root.Parent and root.CFrame * CFrame.new(0, 2, -5) or cf
		local out = 1 - (1 - t) ^ 2
		flash.Size = Vector3.one * (3 + 9 * big * out)
		flash.CFrame = at
		flash.Transparency = 0.35 + 0.65 * math.min(t * 1.6, 1)
		for i, p in spokes do
			local a = i / #spokes * 2 * math.pi + crashes
			p.Size = Vector3.new(0.9 * (1 - t), 5 * big * (1 - t * 0.6), 0.9 * (1 - t))
			p.CFrame = at * CFrame.Angles(0, 0, a) * CFrame.new(0, 4 + 13 * big * out, 0)
			p.Transparency = t * t
		end
	end, function()
		givePart(flash)
		for _, p in spokes do
			givePart(p)
		end
	end)
	if fancy then
		local light = K.new("PointLight", { Color = color, Range = 34, Brightness = 4, Shadows = false }, run.root)
		K.tween(light, 0.35, { Brightness = 0 })
		task.delay(0.4, light.Destroy, light)
	end
end)

-- ============ everybody else ============
Bus.on("rivalMask", function(root: BasePart, id: string, on: boolean)
	local def = Masks.byId[id]
	if on and def and seen(root.Position) then
		start(root, root, id, def.move.kind, math.min(def.move.seconds, 1.7), false) -- never longer (Pack.MASK_MOST)
	elseif not on then
		fadeOut(root)
	end
end)

task.spawn(function()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MaskFx") :: RemoteEvent
	remote.OnClientEvent:Connect(function(fx: any)
		if type(fx) ~= "table" or type(fx.by) ~= "string" then
			return
		end
		local userId = tonumber(fx.by:sub(2))
		local who = userId and Players:GetPlayerByUserId(userId)
		local def = Masks.byId[fx.mask or ""]
		if not (who and def) or who == player then -- ours was drawn when the button was pressed
			return
		end
		local root = rigOf(who)
		if root and seen(root.Position) then
			start(who, root, def.id, def.move.kind, tonumber(fx.seconds) or def.move.seconds, false)
		end
	end)
end)
Players.PlayerRemoving:Connect(stop)
