--!strict
-- What gadgets look like in the world, for the user, whoever is hit and everybody else in
-- the heat. The server says who used what on whom (`cast`) and when it lands (`struck`);
-- this only draws. Nothing here changes a race.
--
-- Pieces are pooled, everything moves in one RenderStepped, and rigs far away are skipped.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local Quality = require(Shared:WaitForChild("Quality"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local fxRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GadgetFx") :: RemoteEvent

local SIGHT = 420 -- studs from the camera; beyond this nobody would see it
local M = Enum.Material
local BLOCK, BALL, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0) -- cylinders run along X
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local FACING = CFrame.Angles(math.rad(90), 0, 0) -- lays a flat ring across the road
local WHITE = Color3.new(1, 1, 1)
local ICE = Color3.fromRGB(176, 226, 255)
local WOOD = Color3.fromRGB(186, 138, 88)
local STEEL = Color3.fromRGB(206, 210, 220)

local fancy = true
Quality.watch(function(on: boolean)
	fancy = on
end)

local stage = Instance.new("Folder")
stage.Name = "GadgetFx"
stage.Parent = workspace
-- sits at the origin, so its attachments' CFrames are world CFrames
local anchor = Instance.new("Part")
anchor.Name = "Anchor"
anchor.Size = Vector3.one
anchor.Transparency = 1
anchor.Anchored = true
anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow = false, false, false, false
anchor.CFrame = CFrame.identity
anchor.Parent = stage

-- ============ time ============
type Step = (dt: number, now: number) -> boolean -- false when done
local live: { Step } = {}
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
end)

-- runs `step` with 0..1 for a while; ends early if `root` is taken away
local function during(seconds: number, root: BasePart?, step: (t: number, now: number, dt: number) -> (), finish: (() -> ())?)
	local started = os.clock()
	table.insert(live, function(dt: number, now: number): boolean
		local t = (now - started) / seconds
		if t >= 1 or (root and not root.Parent) then
			if finish then
				finish()
			end
			return false
		end
		step(math.max(t, 0), now, dt)
		return true
	end)
end

-- ============ pieces ============
local spare: { [Enum.PartType]: { Part } } = { [BLOCK] = {}, [BALL] = {}, [CYL] = {} }
local function take(shape: Enum.PartType, material: Enum.Material, color: Color3, size: Vector3, clear: number?): Part
	local p = table.remove(spare[shape])
	if not p then
		p = Instance.new("Part")
		p.Shape = shape
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	end
	p.Material, p.Color, p.Size, p.Transparency, p.Reflectance = material, color, size, clear or 0, 0
	p.Parent = stage
	return p
end
local function give(p: Part)
	p.Parent = nil
	if #spare[p.Shape] < 24 then
		table.insert(spare[p.Shape], p)
	else
		p:Destroy()
	end
end

-- a few pieces that move as one
type Piece = { [number]: any } -- shape, material, color, size, offset, transparency
type Model3 = { parts: { Part }, offsets: { CFrame } }
local function build(pieces: { Piece }): Model3
	local made: Model3 = { parts = {}, offsets = {} }
	for i, p in pieces do
		made.parts[i] = take(p[1], p[2], p[3], p[4], p[6])
		made.offsets[i] = p[5]
	end
	return made
end
local function put(m: Model3, cf: CFrame)
	for i, p in m.parts do
		p.CFrame = cf * m.offsets[i]
	end
end
local function drop(m: Model3)
	for _, p in m.parts do
		give(p)
	end
	table.clear(m.parts)
end

local function beam(a0: Attachment, a1: Attachment, segments: number): Beam
	local b = Instance.new("Beam")
	b.Attachment0, b.Attachment1 = a0, a1
	b.Segments = segments
	b.FaceCamera = true
	b.LightEmission, b.LightInfluence = 0.7, 0
	b.Transparency = NumberSequence.new(0.1)
	b.Enabled = false
	b.Parent = anchor
	return b
end
local function mark(): Attachment
	local a = Instance.new("Attachment")
	a.Parent = anchor
	return a
end

-- a circle made of two bent beams, lying flat in its CFrame
type Ring = { a: Attachment, b: Attachment, near: Beam, far: Beam }
local rings: { Ring } = {}
local QUARTER = CFrame.Angles(0, math.rad(-90), 0)
local function takeRing(color: Color3): Ring
	local r = table.remove(rings)
	if not r then
		local a, b = mark(), mark()
		r = { a = a, b = b, near = beam(a, b, 20), far = beam(a, b, 20) }
	end
	local ring = r :: Ring
	ring.near.Color, ring.far.Color = ColorSequence.new(color), ColorSequence.new(color)
	return ring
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
	during(seconds, nil, function(t)
		putRing(r, cf, from + (to - from) * (1 - (1 - t) ^ 2), width * (1 - t * t))
	end, function()
		giveRing(r)
	end)
end

-- a crooked line of light between two points
type Bolt = { marks: { Attachment }, beams: { Beam } }
local bolts: { Bolt } = {}
local KINKS = 6
local function takeBolt(color: Color3): Bolt
	local b = table.remove(bolts)
	if not b then
		local fresh: Bolt = { marks = {}, beams = {} }
		for i = 1, KINKS + 1 do
			fresh.marks[i] = mark()
			if i > 1 then
				fresh.beams[i - 1] = beam(fresh.marks[i - 1], fresh.marks[i], 1)
			end
		end
		b = fresh
	end
	for _, line in (b :: Bolt).beams do
		line.Color = ColorSequence.new(color)
	end
	return b :: Bolt
end
local LENS = 12 -- studs in front of the camera: any closer and a thin bolt fills the screen
local function putBolt(b: Bolt, from: Vector3, to: Vector3, jitter: number, width: number)
	local cam = workspace.CurrentCamera.CFrame
	local a, z = (from - cam.Position):Dot(cam.LookVector), (to - cam.Position):Dot(cam.LookVector)
	if a < LENS and z < LENS then
		for _, line in b.beams do
			line.Enabled = false
		end
		return
	elseif z < LENS then -- one end is behind us: stop short of the lens
		to = from:Lerp(to, (a - LENS) / (a - z))
	elseif a < LENS then
		from = to:Lerp(from, (z - LENS) / (z - a))
	end
	for i, m in b.marks do
		local at = from:Lerp(to, (i - 1) / KINKS)
		if i > 1 and i <= KINKS then
			at += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2 * jitter
		end
		m.CFrame = CFrame.new(at)
	end
	for _, line in b.beams do
		line.Width0, line.Width1 = width, width
		line.Enabled = true
	end
end
local function giveBolt(b: Bolt)
	for _, line in b.beams do
		line.Enabled = false
	end
	table.insert(bolts, b)
end

-- ============ particles ============
local function emitter(parent: Instance, texture: string, props: { [string]: any }): ParticleEmitter
	local base: { [string]: any } = { Texture = "rbxasset://textures/particles/" .. texture .. ".dds", Enabled = false, Rotation = NumberRange.new(0, 360), LightInfluence = 0.4 }
	for k, val in props do
		base[k] = val
	end
	return K.new("ParticleEmitter", base, parent)
end
local BURSTS: { [string]: { [string]: any } } = {
	puff = { tex = "smoke_main", Size = NumberSequence.new(2, 7), Transparency = NumberSequence.new(0.35, 1), Lifetime = NumberRange.new(0.4, 0.9), Speed = NumberRange.new(8, 20), SpreadAngle = Vector2.new(180, 180), Drag = 3 },
	spark = { tex = "sparkles_main", Size = NumberSequence.new(1.6, 0), Lifetime = NumberRange.new(0.3, 0.8), Speed = NumberRange.new(24, 52), SpreadAngle = Vector2.new(180, 180), Drag = 3, LightEmission = 1, LightInfluence = 0 },
	snow = { tex = "sparkles_main", Size = NumberSequence.new(1.1, 0.3), Lifetime = NumberRange.new(0.7, 1.4), Speed = NumberRange.new(14, 34), SpreadAngle = Vector2.new(180, 180), Drag = 2.5, Acceleration = Vector3.new(0, -12, 0), LightEmission = 0.6 },
}
type Spout = { at: Attachment, e: ParticleEmitter }
local spouts: { [string]: { list: { Spout }, next: number } } = {}
for kind, props in BURSTS do
	local own = table.clone(props)
	own.tex = nil
	local list: { Spout } = {}
	for i = 1, 4 do
		local at = mark()
		list[i] = { at = at, e = emitter(at, props.tex, own) }
	end
	spouts[kind] = { list = list, next = 1 }
end
local function burst(kind: string, at: Vector3, count: number, color: Color3)
	local set = spouts[kind]
	local s = set.list[set.next]
	set.next = set.next % #set.list + 1
	s.at.CFrame = CFrame.new(at)
	s.e.Color = ColorSequence.new(color)
	s.e:Emit(fancy and count or math.ceil(count / 2))
end

-- bits of something broken, thrown up and pulled down
local function shatter(at: Vector3, color: Color3, material: Enum.Material, clear: number, count: number)
	local bits: { { p: Part, v: Vector3, turn: Vector3 } } = {}
	for i = 1, fancy and count or count // 2 do
		local size = Vector3.new(0.3, 1 + math.random() * 1.6, 0.8 + math.random())
		local a = math.random() * 2 * math.pi
		local p = take(BLOCK, material, color, size, clear)
		p.CFrame = CFrame.new(at + Vector3.new(math.cos(a) * 4, math.random() * 5 - 1, math.sin(a) * 4)) * CFrame.Angles(a, a * 2, 0)
		bits[i] = { p = p, v = Vector3.new(math.cos(a) * 20, 14 + math.random() * 16, math.sin(a) * 20), turn = Vector3.new(math.random(-6, 6), math.random(-6, 6), 0) }
	end
	during(0.8, nil, function(t, _, dt)
		for _, b in bits do
			b.v -= Vector3.new(0, 70 * dt, 0)
			b.p.CFrame = (b.p.CFrame + b.v * dt) * CFrame.Angles(b.turn.X * dt, b.turn.Y * dt, 0)
			b.p.Transparency = clear + (1 - clear) * t * t
		end
	end, function()
		for _, b in bits do
			give(b.p)
		end
	end)
end

-- flame and steam out of the back of a rig
local function jet(root: BasePart, seconds: number, color: Color3, across: number, size: number)
	local at = Instance.new("Attachment")
	at.CFrame = CFrame.new(across, 1, 5.5) * CFrame.Angles(math.rad(90), 0, 0) -- its up points backwards
	at.Parent = root
	local flame = emitter(at, "fire_main", {
		Color = ColorSequence.new(Color3.fromRGB(255, 236, 170), color),
		Size = NumberSequence.new(2.2 * size, 0.4),
		Transparency = NumberSequence.new(0.1, 1),
		Lifetime = NumberRange.new(0.15, 0.32),
		Speed = NumberRange.new(26, 44),
		SpreadAngle = Vector2.new(7, 7),
		Rate = fancy and 70 or 30,
		LightEmission = 0.9,
		LightInfluence = 0,
	})
	local steam = emitter(at, "smoke_main", {
		Size = NumberSequence.new(1.5 * size, 6 * size),
		Transparency = NumberSequence.new(0.55, 1),
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(12, 24),
		SpreadAngle = Vector2.new(20, 20),
		Rate = fancy and 26 or 10,
	})
	flame.Enabled, steam.Enabled = true, true
	task.delay(seconds, function()
		flame.Enabled, steam.Enabled = false, false
		task.wait(1)
		at:Destroy()
	end)
end

-- ============ who ============
local function rootOf(who: any): BasePart?
	if type(who) ~= "string" then
		return nil
	end
	local id = tonumber(who:sub(2))
	local model: Instance? = nil
	if who:sub(1, 1) == "b" then
		local bots = workspace:FindFirstChild("Bots")
		model = bots and bots:FindFirstChild("Rival_" .. who:sub(2))
	elseif id then
		local p = Players:GetPlayerByUserId(id)
		model = p and workspace:FindFirstChild(p.Name .. "_Kart") or nil
	end
	local root = model and model:FindFirstChild("Chassis")
	return root and root:IsA("BasePart") and root or nil
end
local function seen(at: Vector3): boolean
	local cam = workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - at).Magnitude < SIGHT
end
local function floorOf(root: BasePart): CFrame
	return root.CFrame * CFrame.new(0, -2.8, 0)
end

-- ============ things several gadgets use ============
local function clockAbove(root: BasePart, seconds: number, size: number, height: number, backwards: boolean)
	local rim, face = K.BRASS, K.CREAM
	local clock = build({
		{ CYL, M.Metal, rim, Vector3.new(0.5, 7.6, 7.6) * size, ALONG_Z },
		{ CYL, M.SmoothPlastic, face, Vector3.new(0.7, 6.4, 6.4) * size, ALONG_Z },
		{ BLOCK, M.Metal, rim, Vector3.new(1.2, 1, 0.5) * size, CFrame.new(0, 4.2 * size, 0) },
	})
	local hands = build({
		{ BLOCK, M.SmoothPlastic, K.CORAL, Vector3.new(0.4, 2.9, 0.95) * size, CFrame.new(0, 1.3 * size, 0) },
		{ BLOCK, M.SmoothPlastic, K.INK, Vector3.new(0.55, 1.9, 0.9) * size, CFrame.new(0, 0.8 * size, 0) },
	})
	during(seconds, root, function(t, now)
		-- rises into place, and sinks away at the end
		local up = math.min(t * seconds / 0.25, 1, (1 - t) * seconds / 0.2)
		local cf = root.CFrame * CFrame.new(0, height * (0.4 + 0.6 * up) + math.sin(now * 3) * 0.3, 0)
		put(clock, cf)
		local turn = now * (backwards and 2.2 or -7)
		hands.parts[1].CFrame = cf * CFrame.Angles(0, 0, turn) * hands.offsets[1]
		hands.parts[2].CFrame = cf * CFrame.Angles(0, 0, turn / 6) * hands.offsets[2]
	end, function()
		drop(clock)
		drop(hands)
	end)
end

-- little lightning crawling over a rig
local function crackle(root: BasePart, seconds: number, color: Color3)
	local lines = { takeBolt(color), takeBolt(WHITE) }
	local nextAt = 0
	during(seconds, root, function(_, now)
		if now < nextAt then
			return
		end
		nextAt = now + 0.06
		for _, line in lines do
			local a = math.random() * 2 * math.pi
			local from = root.CFrame * Vector3.new(math.cos(a) * 5, -1, math.sin(a) * 6)
			local to = root.CFrame * Vector3.new(-math.cos(a) * 4, 3 + math.random() * 4, -math.sin(a) * 5)
			putBolt(line, from, to, 1.6, 0.45)
		end
	end, function()
		for _, line in lines do
			giveBolt(line)
		end
	end)
end

-- soap bubbles rising off something
local function bubbles(root: BasePart, seconds: number, color: Color3, count: number)
	local set: { { p: Part, side: number, back: number, phase: number } } = {}
	for i = 1, fancy and count or count // 2 do
		local d = 0.9 + math.random() * 1.6
		local p = take(BALL, M.Glass, color:Lerp(WHITE, 0.45), Vector3.one * d, 0.45)
		p.Reflectance = 0.2
		set[i] = { p = p, side = math.random() * 10 - 5, back = math.random() * 10 - 4, phase = math.random() }
	end
	during(seconds, root, function(_, now)
		for _, b in set do
			local rise = (now * 0.8 + b.phase) % 1
			b.p.CFrame = root.CFrame * CFrame.new(b.side + math.sin(now * 4 + b.phase * 9) * 0.8, -3 + rise * 9, b.back)
			b.p.Transparency = 0.4 + 0.6 * rise * rise
		end
	end, function()
		for _, b in set do
			give(b.p)
		end
	end)
end

-- ============ glass domes ============
type Dome = { flash: () -> () }
local domes: { [string]: Dome } = {}
local DOME = 10 -- studs, radius
local function dome(who: string, root: BasePart, seconds: number)
	local glass = take(BALL, M.Glass, Color3.fromRGB(196, 236, 246), Vector3.one, 0.72)
	glass.Reflectance = 0.22
	local knob = take(BALL, M.Metal, K.BRASS, Vector3.one * 1.5)
	local hoops = { takeRing(K.BRASS), takeRing(K.CREAM), takeRing(K.CREAM) }
	local flashed = 0
	local mine: Dome = {
		flash = function()
			flashed = os.clock()
		end,
	}
	domes[who] = mine
	during(seconds, root, function(t, now)
		local grow = math.min(t * seconds / 0.22, 1)
		grow = 1 + 2.2 * (grow - 1) ^ 3 + 1.2 * (grow - 1) ^ 2 -- a little overshoot
		local r = DOME * grow
		local cf = root.CFrame * CFrame.new(0, 1.5, 0)
		local hit = math.max(1 - (now - flashed) / 0.35, 0)
		-- the last second flickers, so you know it is going
		local ending = (1 - t) * seconds < 1 and math.sin(now * 28) * 0.1 or 0
		glass.Size = Vector3.one * 2 * r
		glass.CFrame = cf
		glass.Transparency = 0.72 - 0.45 * hit + ending
		knob.CFrame = cf * CFrame.new(0, r + 0.5, 0)
		putRing(hoops[1], cf * CFrame.new(0, -r * 0.35, 0), r * 0.95, 0.8 + hit)
		local swing = CFrame.Angles(0, now * 0.7, 0) -- glints sliding round the glass
		putRing(hoops[2], cf * swing * FACING, r, 0.22 + hit)
		putRing(hoops[3], cf * swing * CFrame.Angles(0, math.rad(90), 0) * FACING, r, 0.22 + hit)
	end, function()
		if domes[who] == mine then
			domes[who] = nil
		end
		give(glass)
		give(knob)
		for _, h in hoops do
			giveRing(h)
		end
		if root.Parent then
			shatter(root.Position + Vector3.yAxis * 3, Color3.fromRGB(200, 238, 248), M.Glass, 0.4, 14)
		end
	end)
end

-- ============ using one ============
type Hit = { who: string, t: number }
type Cast = (who: string, root: BasePart, hits: { Hit }, seconds: number, color: Color3) -> ()
local casts: { [string]: Cast } = {}

function casts.kickvalve(_, root, _, seconds, color)
	jet(root, seconds, color, 0, 1.3)
	local back = root.CFrame * CFrame.new(0, 1, 7)
	burst("puff", back.Position, 16, WHITE)
	shock(back * FACING, 2, 13, 0.35, color, 1.6)
	shock(back * FACING, 1, 8, 0.5, K.CREAM, 0.8)
end

function casts.overdrive(_, root, _, seconds, color)
	jet(root, seconds, color, -2.2, 1.2)
	jet(root, seconds, color, 2.2, 1.2)
	burst("spark", root.Position, 24, color)
	local nextAt = 0
	during(seconds, root, function(_, now)
		if now >= nextAt then -- hoops of heat left hanging in the air behind
			nextAt = now + (fancy and 0.22 or 0.45)
			shock(root.CFrame * CFrame.new(0, 1.5, 8) * FACING, 3, 9, 0.5, color, 1)
		end
	end)
	if fancy then
		local light = K.new("PointLight", { Color = color, Range = 26, Brightness = 2.5, Shadows = false }, root)
		task.delay(seconds, light.Destroy, light)
	end
end

function casts.dome(who, root, _, seconds)
	dome(who, root, seconds)
	burst("spark", root.Position, 12, ICE)
end

function casts.clapper(_, root, _, _, color)
	local size = Vector3.new(0.5, 9, 9)
	local left = build({ { CYL, M.Metal, K.BRASS, size, CFrame.identity }, { CYL, M.Metal, K.CREAM, Vector3.new(1, 3, 3), CFrame.identity } })
	local right = build({ { CYL, M.Metal, K.BRASS, size, CFrame.identity }, { CYL, M.Metal, K.CREAM, Vector3.new(1, 3, 3), CFrame.identity } })
	local clapped = false
	during(0.85, root, function(t, now)
		-- swing shut, ring, drift apart
		local gap = t < 0.25 and 9 * (1 - (t / 0.25) ^ 2) or (t - 0.25) * 6
		gap += 0.5
		local shiver = t > 0.25 and math.sin(now * 90) * 0.06 * (1 - t) or 0
		local cf = root.CFrame * CFrame.new(0, 9, 0)
		put(left, cf * CFrame.new(-gap, 0, 0) * CFrame.Angles(0, shiver, 0.12))
		put(right, cf * CFrame.new(gap, 0, 0) * CFrame.Angles(0, -shiver, -0.12))
		if t > 0.25 and not clapped then
			clapped = true
			burst("spark", cf.Position, 26, color)
			local floor = floorOf(root)
			shock(floor, 4, 80, 0.7, color, 1.8)
			shock(floor * CFrame.new(0, 2.5, 0), 3, 62, 0.65, K.CREAM, 0.9)
			shock(floor * CFrame.new(0, 5, 0), 2, 44, 0.6, color, 0.7)
		end
	end, function()
		drop(left)
		drop(right)
	end)
end

function casts.slick(_, root, _, _, color)
	local laid: { { p: Part, at: number } } = {}
	local LIFE, GAP = 3.4, fancy and 0.14 or 0.3
	local nextAt = 0
	bubbles(root, 1.8, color, 10)
	during(1.8 + LIFE, nil, function(t, now)
		if t * (1.8 + LIFE) < 1.8 and now >= nextAt and root.Parent then
			nextAt = now + GAP
			local d = 7 + math.random() * 4
			local p = take(CYL, M.Glass, color, Vector3.new(0.3, d, d), 0.3)
			p.Reflectance = 0.15
			p.CFrame = root.CFrame * CFrame.new(math.random() * 8 - 4, -3.2, 8) * UPRIGHT
			table.insert(laid, { p = p, at = now })
			burst("puff", p.Position, 2, color:Lerp(WHITE, 0.6))
		end
		for _, l in laid do
			l.p.Transparency = 0.3 + 0.7 * math.clamp((now - l.at) / LIFE, 0, 1) ^ 3
		end
	end, function()
		for _, l in laid do
			give(l.p)
		end
	end)
end

function casts.tether(_, root, hits, _, color)
	local target = hits[1] and rootOf(hits[1].who)
	local fly = hits[1] and hits[1].t or 0.35
	local hold = target and 1.6 or 0.25
	local magnet = build({
		{ BLOCK, M.SmoothPlastic, color, Vector3.new(4.6, 1.4, 1.5), CFrame.new(0, 0, 1.6) },
		{ BLOCK, M.SmoothPlastic, color, Vector3.new(1.4, 1.4, 2.6), CFrame.new(-1.6, 0, 0) },
		{ BLOCK, M.SmoothPlastic, color, Vector3.new(1.4, 1.4, 2.6), CFrame.new(1.6, 0, 0) },
		{ BLOCK, M.Metal, STEEL, Vector3.new(1.45, 1.45, 1), CFrame.new(-1.6, 0, -1.7) },
		{ BLOCK, M.Metal, STEEL, Vector3.new(1.45, 1.45, 1), CFrame.new(1.6, 0, -1.7) },
	})
	local cable, pull = takeBolt(color), takeBolt(K.CREAM)
	local total = fly + hold
	local stuck = false
	during(total, root, function(t)
		local from = root.CFrame * Vector3.new(0, 2, -6)
		local to = root.CFrame * Vector3.new(0, 4, -70)
		if target and target.Parent then
			to = target.CFrame * Vector3.new(0, 2, 8)
		end
		local out = math.min(t * total / fly, 1)
		local at = from:Lerp(to, out)
		if (to - from).Magnitude > 1 then
			put(magnet, CFrame.lookAt(at, at + (to - from)))
		end
		putBolt(cable, from, at, 0.12, 0.7)
		if out == 1 and target then
			putBolt(pull, from, at, 1.3, 0.35) -- the pull itself, snapping about the cable
			if not stuck then
				stuck = true
				burst("spark", at, 18, color)
			end
		end
	end, function()
		drop(magnet)
		giveBolt(cable)
		giveBolt(pull)
	end)
end

function casts.coldsnap(_, root, _, _, color)
	local floor = floorOf(root)
	shock(floor, 4, 130, 0.9, color, 2)
	shock(floor * CFrame.new(0, 1.5, 0), 3, 110, 1, WHITE, 0.9)
	burst("snow", root.Position + Vector3.yAxis * 3, 46, WHITE)
	burst("puff", root.Position, 14, ICE)
	-- crystals bursting up in a circle round the rig
	local spikes: { { p: Part, cf: CFrame, tall: number } } = {}
	local n = fancy and 12 or 6
	for i = 1, n do
		local tall = 4 + math.random() * 5
		spikes[i] = {
			p = take(BLOCK, M.Ice, color, Vector3.new(1.3, tall, 1.3), 0.15),
			cf = floor * CFrame.Angles(0, i / n * 2 * math.pi, 0) * CFrame.new(0, 0, -13) * CFrame.Angles(math.rad(-24), math.rad(45), 0),
			tall = tall,
		}
	end
	during(1.1, nil, function(t)
		local up = math.min(t / 0.15, 1) - math.max((t - 0.65) / 0.35, 0) * 1.2
		for _, s in spikes do
			s.p.CFrame = s.cf * CFrame.new(0, s.tall * (up - 0.6), 0)
		end
	end, function()
		for _, s in spikes do
			give(s.p)
		end
	end)
end

function casts.popper(_, root, hits, _, color)
	local target = hits[1] and rootOf(hits[1].who)
	local fly = hits[1] and hits[1].t or 0.5
	local cork = build({
		{ CYL, M.Wood, WOOD, Vector3.new(3.6, 2.5, 2.5), ALONG_Z },
		{ CYL, M.SmoothPlastic, color, Vector3.new(1.1, 2.8, 2.8), ALONG_Z },
	})
	local from = root.CFrame * Vector3.new(0, 4, -5)
	local miss = root.CFrame * Vector3.new(0, 0, -130)
	burst("puff", from, 12, WHITE)
	burst("spark", from, 10, color)
	shock(CFrame.lookAt(from, miss) * FACING, 1, 7, 0.3, color, 1.2)
	local tail = takeBolt(color:Lerp(WHITE, 0.3))
	local last = from
	during(math.max(fly, 0.1), nil, function(t, now)
		local to = target and target.Parent and target.Position + Vector3.yAxis * 2 or miss
		local at = from:Lerp(to, t) + Vector3.yAxis * math.sin(t * math.pi) * 7
		if (at - last).Magnitude > 0.05 then
			put(cork, CFrame.lookAt(at, at + (at - last)) * CFrame.Angles(0, 0, now * 14))
		end
		putBolt(tail, from:Lerp(at, 0.35), at, 0.15, 1.1)
		last = at
	end, function()
		drop(cork)
		giveBolt(tail)
		if not target then
			burst("puff", last, 8, WHITE)
		end
	end)
end

function casts.arc(_, root, hits, _, color)
	-- rig to rig to rig, nearest first; with nobody about it crackles into the sky
	local chain: { BasePart } = { root }
	for _, h in hits do
		local r = rootOf(h.who)
		if r then
			table.insert(chain, r)
		end
	end
	local lines: { Bolt } = {}
	for _ = 1, math.max(#chain - 1, 1) do
		table.insert(lines, takeBolt(color))
		table.insert(lines, takeBolt(WHITE))
	end
	local ball = take(BALL, M.Neon, color, Vector3.one)
	local nextAt = 0
	during(0.75, root, function(t, now)
		local top = root.CFrame * Vector3.new(0, 9, 0)
		ball.CFrame = CFrame.new(top)
		ball.Size = Vector3.one * (3.2 * (1 - t) + math.sin(now * 60) * 0.3 + 0.4)
		if now < nextAt then
			return
		end
		nextAt = now + 0.05
		local from = top
		for i = 1, #lines // 2 do
			local r = chain[i + 1]
			local to = r and r.Parent and r.Position + Vector3.yAxis * 3 or top + Vector3.new(math.random(-14, 14), 26, math.random(-14, 14))
			local jitter = math.clamp((to - from).Magnitude / 18, 1.2, 6)
			putBolt(lines[i * 2 - 1], from, to, jitter, 1.7 * (1 - t * 0.6))
			putBolt(lines[i * 2], from, to, jitter * 0.7, 0.6)
			from = to
		end
	end, function()
		give(ball)
		for _, line in lines do
			giveBolt(line)
		end
	end)
end

function casts.stopwatch(_, root, _, _, color)
	clockAbove(root, 2.4, 1.1, 14, false)
	local floor = floorOf(root)
	for i = 0, 2 do
		task.delay(i * 0.22, shock, floor, 5, 230, 1.5, i == 1 and K.CREAM or color, 1.8 - i * 0.4)
	end
	burst("spark", root.Position + Vector3.yAxis * 12, 20, color)
end

-- ============ being hit ============
type Struck = (root: BasePart, seconds: number, color: Color3) -> ()
local strikes: { [string]: Struck } = {}

function strikes.clapper(root, _, color)
	shock(root.CFrame * CFrame.new(0, 2, 0), 3, 14, 0.4, color, 1.5)
	burst("puff", root.Position, 12, K.CREAM)
end
function strikes.slick(root, seconds, color)
	bubbles(root, seconds, color, 14)
end
function strikes.tether(root, seconds, color)
	shock(root.CFrame * CFrame.new(0, 2, 7) * FACING, 2, 8, 0.4, color, 1.2)
	crackle(root, math.min(seconds, 1), color)
end
function strikes.coldsnap(root, seconds, color)
	local block = build({
		{ BLOCK, M.Ice, color, Vector3.new(9.5, 7, 13), CFrame.new(0, 0.6, 0), 0.42 },
		{ BLOCK, M.Ice, WHITE, Vector3.new(2, 6, 2), CFrame.new(-3.5, 4, 3) * CFrame.Angles(0.3, 0.6, 0.35), 0.3 },
		{ BLOCK, M.Ice, ICE, Vector3.new(1.6, 7, 1.6), CFrame.new(3.2, 4, -2) * CFrame.Angles(-0.25, 0.4, -0.3), 0.3 },
		{ BLOCK, M.Ice, WHITE, Vector3.new(1.5, 5, 1.5), CFrame.new(2.6, 3.4, 5) * CFrame.Angles(0.4, 0.2, -0.2), 0.3 },
	})
	burst("snow", root.Position, 24, WHITE)
	during(seconds, root, function(t, now)
		local shake = t > 0.7 and math.sin(now * 70) * 0.12 or 0
		put(block, root.CFrame * CFrame.new(shake, 0, 0))
	end, function()
		drop(block)
		if root.Parent then
			shatter(root.Position + Vector3.yAxis * 2, ICE, M.Ice, 0.25, 14)
			burst("snow", root.Position, 16, WHITE)
		end
	end)
end
function strikes.popper(root, _, color)
	local at = root.Position + Vector3.yAxis * 3
	shock(root.CFrame * CFrame.new(0, 3, 0) * FACING, 1, 12, 0.35, color, 2)
	shock(root.CFrame * CFrame.new(0, 3, 0), 1, 12, 0.45, K.CREAM, 1)
	burst("spark", at, 30, color)
	burst("spark", at, 14, K.BRASS)
	burst("puff", at, 14, WHITE)
end
function strikes.arc(root, seconds, color)
	burst("spark", root.Position + Vector3.yAxis * 3, 22, color)
	crackle(root, seconds, color)
end
function strikes.stopwatch(root, seconds)
	clockAbove(root, seconds, 0.6, 12, true)
end

-- ============ an attack on us, on its way ============
-- A soft glow on the one edge of the screen it comes from. Its own screen, because the
-- others start below Roblox's top bar and would cut it off in a hard line.
local edgeGui = K.screen("AttackEdge", 0)
edgeGui.ScreenInsets = Enum.ScreenInsets.None
local EDGES: { [string]: { any } } = { -- size, position, which way it fades
	left = { UDim2.fromScale(0.1, 1), UDim2.new(), 0 },
	right = { UDim2.fromScale(0.1, 1), UDim2.fromScale(0.9, 0), 180 },
	ahead = { UDim2.fromScale(1, 0.13), UDim2.new(), 90 },
	behind = { UDim2.fromScale(1, 0.13), UDim2.fromScale(0, 0.87), 270 },
}
local edge = K.frame(edgeGui, UDim2.new(), UDim2.new(), K.CORAL)
edge.BackgroundTransparency = 1
local edgeFade = K.new("UIGradient", { Transparency = NumberSequence.new(0, 1) }, edge) :: UIGradient
local function sideOf(at: Vector3): string
	local cam = workspace.CurrentCamera
	local seenAt = cam and cam.CFrame:PointToObjectSpace(at) or Vector3.zAxis
	if math.abs(seenAt.X) > math.abs(seenAt.Z) * 0.6 then
		return seenAt.X < 0 and "left" or "right"
	end
	return seenAt.Z < 0 and "ahead" or "behind"
end

local AIM_FOR = 0.4 -- seconds the line from the attacker is seen: who, not how long
local warning = 0 -- counts up; a newer one, or none, ends the last
local function incoming(by: any, seconds: number, color: Color3)
	warning += 1
	local mine = warning
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local me = kart and kart:FindFirstChild("Chassis")
	if not (me and me:IsA("BasePart")) then
		return
	end
	local from = rootOf(by)
	edge.BackgroundTransparency = 1
	if from then
		local side = EDGES[sideOf(from.Position)]
		edge.Size, edge.Position, edgeFade.Rotation = side[1], side[2], side[3]
	end
	local ring, inner = takeRing(K.CORAL), takeRing(color)
	local aim = takeBolt(color)
	local charge = take(BALL, M.Neon, color, Vector3.one)
	during(seconds, me, function(t, now)
		if warning ~= mine then
			charge.Transparency = 1
			for _, r in { ring, inner } do
				r.near.Enabled, r.far.Enabled = false, false
			end
			for _, b in aim.beams do
				b.Enabled = false
			end
			return
		end
		-- one thin ring closing on another: when they meet, it lands
		local come = math.min(t * seconds / HudKit.T.quick, 1)
		local cf = floorOf(me)
		putRing(ring, cf, 22 - 15 * t, (0.35 + 0.4 * t) * come)
		putRing(inner, cf, 7, 0.3 * come)
		if from then -- two soft pulses, gone by the time it lands
			edge.BackgroundTransparency = 1 - 0.6 * math.sin(math.min(t, 1) * 2 * math.pi) ^ 2
		end
		if from and from.Parent then
			local top = from.CFrame * Vector3.new(0, 9, 0)
			charge.CFrame = CFrame.new(top)
			charge.Size = Vector3.one * (0.6 + 1.8 * t)
			putBolt(aim, top, me.Position + Vector3.yAxis * 2, 0.1, 0.35 * math.max(1 - t * seconds / AIM_FOR, 0))
		else
			charge.Transparency = 1
		end
	end, function()
		if warning == mine then
			edge.BackgroundTransparency = 1
		end
		giveRing(ring)
		giveRing(inner)
		giveBolt(aim)
		give(charge)
	end)
end
local function callOff()
	warning += 1
	K.tween(edge, HudKit.T.leave, { BackgroundTransparency = 1 })
end
for _, event in { "reset", "finished" } do
	Bus.on(event, callOff)
end

-- ============ messages ============
fxRemote.OnClientEvent:Connect(function(fx: { [string]: any })
	local g = Gadgets.byId[fx.gadgetId or ""]
	if fx.action == "incoming" then
		incoming(fx.by, fx.seconds or 1.2, g and g.color or K.CORAL)
	elseif fx.action == "incomingOff" then
		callOff()
	elseif fx.action == "cast" and g then
		local root = rootOf(fx.by)
		if root and seen(root.Position) then
			casts[g.id](fx.by, root, fx.hits or {}, fx.seconds or g.boostDuration or 1, g.color)
		end
	elseif fx.action == "struck" and g then
		local root = rootOf(fx.who)
		if not (root and seen(root.Position)) then
			return
		end
		if fx.blocked then
			local shield = domes[fx.who]
			if shield then
				shield.flash()
			end
			shock(root.CFrame * CFrame.new(0, 2, 0), DOME, 22, 0.45, WHITE, 1.6)
			burst("spark", root.Position + Vector3.yAxis * 6, 24, ICE)
		elseif strikes[g.id] then
			strikes[g.id](root, fx.seconds or 1, g.color)
		end
	end
end)
