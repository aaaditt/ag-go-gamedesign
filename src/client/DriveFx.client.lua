--!strict
-- Everything a rig kicks up: road dust, tyre marks, skid smoke and sparks, boost flames,
-- launch steam, landing dust, wind (the air itself is in SpeedWind). Reads DriveState and never touches the driving.
--
-- All of it hangs on one invisible part that we slide along the road under the rig, made
-- once. Nothing is created while driving; effects are only switched on, off or emitted.
--
-- The chase camera follows 26 studs behind. Puffs left standing in the world would fly
-- through it and fill the screen, so they travel with the rig, stay small and low, and
-- are gone within about ten studs.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local K = require(Shared:WaitForChild("UIKit"))
local Masks = require(Shared:WaitForChild("Masks"))
local Quality = require(Shared:WaitForChild("Quality"))
local State = require(Shared:WaitForChild("DriveState"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local HitStop = require(script.Parent:WaitForChild("HitStop"))
local SpeedWind = require(script.Parent:WaitForChild("SpeedWind"))

local player = Players.LocalPlayer
local fancy = true
Quality.watch(function(on)
	fancy = on
end)

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local WHITE = Color3.fromRGB(250, 246, 238)
local AMBER = Color3.fromRGB(255, 160, 60)

local function carrier(name: string, size: Vector3): Part
	return K.new("Part", {
		Name = name,
		Size = size,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	}, workspace)
end
local rig = carrier("DriveFx", Vector3.new(6, 1, 9)) -- its origin sits on the road surface

local function point(x: number, y: number, z: number, turn: CFrame?): Attachment
	return K.new("Attachment", { CFrame = CFrame.new(x, y, z) * (turn or CFrame.identity) }, rig)
end
-- fades in fast and out slowly, so puffs don't pop into view
local function fadeFrom(least: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.1, least),
		NumberSequenceKeypoint.new(1, 1),
	})
end
local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = K.new("ParticleEmitter", { Enabled = false, Rotation = NumberRange.new(0, 360), LightInfluence = 1 }, nil)
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end
local function puffs(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = emitter(parent, {
		Texture = SMOKE,
		RotSpeed = NumberRange.new(-60, 60),
		Drag = 2.5,
		Color = ColorSequence.new(WHITE),
	})
	for k, v in props do
		(e :: any)[k] = v
	end
	return e
end
local function sparks(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = emitter(parent, {
		Texture = SPARK,
		LightEmission = 1,
		LightInfluence = 0,
		Brightness = 2,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Rotation = NumberRange.new(0),
		Squash = NumberSequence.new(1.2),
		Acceleration = Vector3.new(0, -60, 0),
		Lifetime = NumberRange.new(0.2, 0.5),
		Size = NumberSequence.new(0.7, 0),
	})
	for k, v in props do
		(e :: any)[k] = v
	end
	return e
end

-- Writing to an emitter disturbs it even when nothing changes, so only write what is new
local function put(item: any, key: string, value: any)
	if item[key] ~= value then
		item[key] = value
	end
end
-- a rate in steps of 4, so that it doesn't change every frame, and never above `most`
local function setRate(list: { ParticleEmitter }, rate: number, most: number)
	local stepped = math.floor(math.min(rate, most) / 4 + 0.5) * 4
	for _, e in list do
		put(e, "Rate", stepped)
	end
end

-- ============ our rig's effects ============
local BACK_UP = CFrame.Angles(math.rad(-12), 0, 0) -- emitters fire along their Back (+Z), tipped up
local function trail(a: Attachment, b: Attachment, props: { [string]: any }): Trail
	local t = K.new("Trail", { Attachment0 = a, Attachment1 = b, Enabled = false }, nil)
	for k, v in props do
		(t :: any)[k] = v
	end
	t.Parent = rig
	return t
end

local dust: { ParticleEmitter } = {}
local smoke: { ParticleEmitter } = {}
local skidSparks: { ParticleEmitter } = {}
local flames: { ParticleEmitter } = {}
local flameTrails: { Trail } = {}
local rearMarks: { Trail } = {}
local frontMarks: { Trail } = {}

-- Tyre marks: a trail between two points a tyre's width apart, laid just above the road,
-- so the ribbon takes the road's own slope, loops included. The height clears the painted
-- dashes and curbs.
local function mark(x: number, z: number): Trail
	return trail(point(x - 0.75, 0.36, z), point(x + 0.75, 0.36, z), {
		Color = ColorSequence.new(Color3.fromRGB(22, 20, 24)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.4),
			NumberSequenceKeypoint.new(0.6, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		LightInfluence = 1,
		Lifetime = 7,
		MinLength = 1.2,
	})
end

for _, side in { -1, 1 } do
	local wheel = point(side * 3.4, 0.4, 3.4, BACK_UP)
	table.insert(dust, puffs(wheel, {
		EmissionDirection = Enum.NormalId.Back,
		Speed = NumberRange.new(9, 17),
		SpreadAngle = Vector2.new(22, 14),
		Lifetime = NumberRange.new(0.25, 0.5),
		Size = NumberSequence.new(0.5, 1.8),
		Transparency = fadeFrom(0.76),
		LockedToPart = true,
	}))
	table.insert(smoke, puffs(wheel, {
		EmissionDirection = Enum.NormalId.Back,
		Speed = NumberRange.new(9, 16),
		SpreadAngle = Vector2.new(26, 16),
		Lifetime = NumberRange.new(0.35, 0.65),
		Size = NumberSequence.new(0.8, 2.6),
		Transparency = fadeFrom(0.64),
		LightInfluence = 0.8,
		LockedToPart = true,
	}))
	table.insert(skidSparks, sparks(wheel, {
		EmissionDirection = Enum.NormalId.Back,
		Speed = NumberRange.new(16, 34),
		SpreadAngle = Vector2.new(28, 28),
	}))
	table.insert(rearMarks, mark(side * 3.4, 3.2))
	table.insert(frontMarks, mark(side * 3.4, -3.2))

	local pipe = point(side * 1.5, 2.6, 5.4)
	table.insert(flames, emitter(pipe, {
		Texture = FIRE,
		EmissionDirection = Enum.NormalId.Back,
		Speed = NumberRange.new(8, 16),
		SpreadAngle = Vector2.new(9, 9),
		Lifetime = NumberRange.new(0.1, 0.2),
		Size = NumberSequence.new(1.5, 0.2),
		Transparency = NumberSequence.new(0.3, 1),
		LightEmission = 0.6,
		LightInfluence = 0,
		Brightness = 1.4,
		LockedToPart = true, -- at 80 mph free flames are left behind before you see them
		Rate = 40,
	}))
	table.insert(flameTrails, trail(point(side * 1.5 - 0.35, 2.6, 5.2), point(side * 1.5 + 0.35, 2.6, 5.2), {
		LightEmission = 0.7,
		LightInfluence = 0,
		Brightness = 1.4,
		Transparency = NumberSequence.new(0.45, 1),
		WidthScale = NumberSequence.new(1, 0.1),
		Lifetime = 0.12, -- at top speed still ends well short of the camera
		FaceCamera = true,
	}))
end
local glow = K.new("PointLight", { Range = 8, Brightness = 1, Shadows = false, Enabled = false }, point(0, 3.4, 5.4)) :: PointLight -- warms the tail, not the road

local railPoint = point(3.8, 1.4, 0)
local railSparks = sparks(railPoint, {
	EmissionDirection = Enum.NormalId.Back,
	Speed = NumberRange.new(20, 46),
	SpreadAngle = Vector2.new(24, 24),
	Color = ColorSequence.new(Color3.fromRGB(255, 226, 150), Color3.fromRGB(255, 120, 40)),
})

local boilerSteam = puffs(point(0, 2.4, 6), {
	EmissionDirection = Enum.NormalId.Back,
	Speed = NumberRange.new(10, 26),
	SpreadAngle = Vector2.new(60, 22),
	Lifetime = NumberRange.new(0.3, 0.55), -- the camera is there soon after
	Size = NumberSequence.new(1.6, 5),
	Transparency = fadeFrom(0.55),
	Acceleration = Vector3.new(0, 7, 0),
})
local boiler = { boilerSteam }
local leaks: { ParticleEmitter } = {} -- thin jets from both sides as the boiler fills
for _, side in { -1, 1 } do
	table.insert(leaks, puffs(point(side * 2.4, 2.4, 3.4, CFrame.Angles(0, math.rad(side * 65), 0)), {
		EmissionDirection = Enum.NormalId.Back,
		Speed = NumberRange.new(9, 16),
		SpreadAngle = Vector2.new(8, 8),
		Lifetime = NumberRange.new(0.3, 0.7),
		Size = NumberSequence.new(0.4, 1.8),
		Transparency = fadeFrom(0.55),
	}))
end

-- landings throw dust outwards all round: one small emitter per compass point
local ring: { ParticleEmitter } = {}
for i = 0, 7 do
	local turn = CFrame.Angles(0, math.rad(i * 45), 0)
	local at = turn * CFrame.new(0, 0.5, 3.6)
	table.insert(ring, puffs(point(at.X, at.Y, at.Z, turn), {
		EmissionDirection = Enum.NormalId.Back,
		Speed = NumberRange.new(12, 20),
		SpreadAngle = Vector2.new(16, 10),
		Lifetime = NumberRange.new(0.3, 0.55),
		Size = NumberSequence.new(0.8, 2.4),
		Transparency = fadeFrom(0.62),
		LockedToPart = true,
	}))
end

-- and a hard one a bigger, faster ring outside that
local slamRing: { ParticleEmitter } = {}
for _, e in ring do
	table.insert(slamRing, puffs(e.Parent :: Instance, {
		EmissionDirection = Enum.NormalId.Back,
		Speed = NumberRange.new(30, 40),
		SpreadAngle = Vector2.new(22, 5),
		Lifetime = NumberRange.new(0.4, 0.6),
		Size = NumberSequence.new(1.2, 3.4),
		Transparency = fadeFrom(0.5),
		LockedToPart = true,
	}))
end

-- wind peeling off the bodywork: the back corners first, the front wheels too when really fast
local TIP_FROM, TIP_ALL = 70, 92 -- studs/s
local TIP_LONG = 13 -- studs; the camera is at 18
local function tip(parent: Instance, x: number, y: number, z: number): Trail
	local a = K.new("Attachment", { Position = Vector3.new(x, y - 0.14, z) }, parent)
	local b = K.new("Attachment", { Position = Vector3.new(x, y + 0.14, z) }, parent)
	return K.new("Trail", {
		Attachment0 = a,
		Attachment1 = b,
		Enabled = false,
		FaceCamera = true,
		LightEmission = 0.5,
		LightInfluence = 0,
		Brightness = 1.5,
		Color = ColorSequence.new(WHITE),
		Transparency = NumberSequence.new(0.35, 1),
		WidthScale = NumberSequence.new(1, 0.2),
		Lifetime = 0.16,
	}, parent)
end
local tips: { Trail } = { tip(rig, -3.3, 4.6, 4), tip(rig, 3.3, 4.6, 4) }
local wheelTips: { Trail } = { tip(rig, -4.4, 1.8, -3), tip(rig, 4.4, 1.8, -3) }
local tipLife = 0
local allTips: { Trail } = { tips[1], tips[2], wheelTips[1], wheelTips[2] }

-- a boost leaves two bands of its colour glowing on the road behind
local afterglow: { Trail } = {}
for _, side in { -1, 1 } do
	table.insert(afterglow, trail(point(side * 3.4 - 0.9, 0.42, 3.6), point(side * 3.4 + 0.9, 0.42, 3.6), {
		LightEmission = 0.7,
		LightInfluence = 0,
		Brightness = 1.6,
		Transparency = NumberSequence.new(0.35, 1),
		WidthScale = NumberSequence.new(1, 0.35),
		Lifetime = 0.32,
		MinLength = 0.8,
	}))
end

-- ============ colours ============
-- setting a colour builds a new sequence, so only do it when the colour really changes
local painted: { [any]: Color3 } = {}
local function paint(list: { any }, color: Color3)
	if painted[list] ~= color then
		painted[list] = color
		local sequence = ColorSequence.new(color)
		for _, item in list do
			item.Color = sequence
		end
	end
end
paint(flames, AMBER)
local flameAt: { [ParticleEmitter]: NumberSequence } = {}
for _, e in flames do
	flameAt[e] = e.Size
end
local flameStep = 0
local function flameSize(surge: number)
	local step = math.ceil(surge * 5) -- in steps: each new size builds new sequences
	if step == flameStep then
		return
	end
	flameStep = step
	local times = 1 + 0.32 * step
	for e, size in flameAt do
		local points: { NumberSequenceKeypoint } = {}
		for i, k in size.Keypoints do
			points[i] = NumberSequenceKeypoint.new(k.Time, k.Value * times, k.Envelope * times)
		end
		e.Size = NumberSequence.new(points)
	end
end
paint(flameTrails, AMBER)

-- what this road throws up, and how much
local AMOUNT: { [Enum.Material]: number } = {
	[Enum.Material.Sand] = 1.6,
	[Enum.Material.Ground] = 1.5,
	[Enum.Material.Mud] = 1.4,
	[Enum.Material.Grass] = 1.3,
	[Enum.Material.Snow] = 1.6,
	[Enum.Material.Ice] = 1.3,
	[Enum.Material.Glacier] = 1.3,
	[Enum.Material.Brick] = 1.2,
	[Enum.Material.Sandstone] = 1.4,
	[Enum.Material.WoodPlanks] = 0.5,
	[Enum.Material.Metal] = 0.2,
	[Enum.Material.Neon] = 0,
}
local SNOW = Color3.fromRGB(232, 244, 255)
local SPRAY = Color3.fromRGB(186, 214, 232)
local REEF = 4
local lastGround: BasePart? = nil
local dustAmount, dustColor = 1, WHITE
local function readGround()
	local ground = State.ground
	if not ground or ground == lastGround then
		return
	end
	lastGround = ground
	dustAmount = AMOUNT[ground.Material] or 0.9
	local def = Tracks.byId[Course.idOf(player)]
	if ground:GetAttribute("Ice") then
		dustColor, dustAmount = SNOW, 1.4
	elseif def and def.world == REEF then -- it is raining there
		dustColor, dustAmount = SPRAY, 1.2
	elseif dustAmount > 0 then
		dustColor = ground.Color:Lerp(WHITE, 0.45)
	end
end

local function maskColor(): Color3? -- while its ability runs, everything burns in it
	local worn = State.mask ~= "" and Masks.byId[State.maskId]
	return worn and worn.color or nil
end
local function boostColor(): Color3
	return maskColor() or Tuning.DriftColors[State.boostStage] or AMBER
end
local function skidColor(): Color3
	local c = Tuning.DriftColors[State.stage]
	return c and c:Lerp(WHITE, 0.25) or Color3.fromRGB(214, 210, 206)
end

local function emitAll(list: { ParticleEmitter }, count: number)
	local n = math.ceil(count * (fancy and 1 or 0.4))
	for _, e in list do
		e:Emit(n)
	end
end
local function switch(list: { any }, on: boolean)
	for _, item in list do
		if item.Enabled ~= on then
			item.Enabled = on
		end
	end
end

-- ============ moments ============
local surging = 0 -- 1 as the rig bursts off the launcher, dying away
local windy = 0 -- how hard the wind and the speed lines blow, 0 to 1
Bus.on("launch", function()
	emitAll(boiler, 26)
	emitAll(leaks, 12)
	emitAll(ring, 2)
end)
Bus.on("surge", function(strength: number)
	emitAll(ring, math.ceil(4 * strength))
	emitAll(flames, math.ceil(16 * strength))
	windy, surging = 1, strength -- the lines are there at once
end)
local fireUntil = 0
Bus.on("cannon", function()
	emitAll(ring, 5)
	emitAll(flames, 14)
	windy, surging = 1, 1
	fireUntil = os.clock() + 0.9
end)
local function gust(strength: number)
	windy = math.max(windy, 0.6 + 0.4 * strength)
	surging = math.max(surging, strength)
end
for event, strength in { boostPad = 0.55, powerBoost = 0.65, loopDone = 0.55 } do
	Bus.on(event, function()
		gust(strength)
	end)
end
Bus.on("perfectLaunch", function()
	fireUntil = os.clock() + 0.9
	paint(skidSparks, Tuning.DriftColors[1])
	emitAll(skidSparks, 25)
end)
Bus.on("skidStage", function(stage: number)
	paint(skidSparks, Tuning.DriftColors[stage])
	emitAll(skidSparks, 8 + 5 * stage)
end)
local function boostSparks(stage: number)
	local color = Tuning.DriftColors[stage]
	paint(skidSparks, color)
	paint(ring, color:Lerp(WHITE, 0.3))
	emitAll(skidSparks, 12 * stage)
	emitAll(ring, stage)
	emitAll(flames, 6)
	gust(0.3 + 0.12 * stage)
end
Bus.on("skidBoost", boostSparks)
Bus.on("trickLanded", function(count: number)
	boostSparks(math.min(count, 3))
end)
Bus.on("maskUsed", function()
	local color = maskColor()
	if not color then
		return
	end
	paint(skidSparks, color)
	paint(ring, color:Lerp(WHITE, 0.4))
	paint(slamRing, color:Lerp(WHITE, 0.4))
	emitAll(skidSparks, 24)
	emitAll(ring, 3)
	if State.maskFlight then -- off the ground: it leaves a ring behind
		emitAll(slamRing, 6)
	end
end)
Bus.on("maskBurst", function()
	paint(skidSparks, maskColor() or AMBER)
	emitAll(skidSparks, 30)
	emitAll(flames, 12)
	fireUntil = os.clock() + 0.5
	gust(0.8)
end)
Bus.on("crash", function() -- its sparks, and a bump's, are in HitFx
	paint(ring, dustColor)
	emitAll(ring, 3)
end)
Bus.on("landed", function(impact: number)
	paint(ring, dustColor)
	emitAll(ring, math.clamp(impact / 14, 2, 7))
	if impact > 60 then
		emitAll(skidSparks, 8)
		paint(slamRing, dustColor)
		emitAll(slamRing, 5)
	end
end)

-- ============ speed lines ============
local lineGui = K.screen("SpeedLines", 0)
lineGui.IgnoreGuiInset = true
lineGui.Enabled = false
type Line = { bar: Frame, angle: number, at: number, pace: number }
local lines: { Line } = {}
local LINES, LINES_LIGHT = 26, 13
-- only at the two sides: up and down they would cross the road or miss the screen
local function lineAngle(i: number): number
	return (i % 2 == 0 and 0 or math.pi) + (math.random() - 0.5) * 1.5
end
local lineColor = WHITE
for i = 1, LINES do
	local bar = K.frame(lineGui, UDim2.new(), UDim2.new(), WHITE)
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.BackgroundTransparency = 1
	K.new("UIGradient", { Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.7, 0),
		NumberSequenceKeypoint.new(1, 0.6),
	}) }, bar)
	lines[i] = { bar = bar, angle = lineAngle(i), at = math.random(), pace = 2 + math.random() * 1.5 }
end
local function drawLines(strength: number, dt: number)
	if GuiService.ReducedMotionEnabled then
		strength *= 0.35
	end
	local on = strength > 0.02
	if lineGui.Enabled ~= on then
		lineGui.Enabled = on
	end
	local cam = workspace.CurrentCamera
	if not on or not cam then
		return
	end
	local view = cam.ViewportSize
	local reach = view.Magnitude / 2
	for i, line in lines do
		local used = i <= LINES_LIGHT or fancy
		put(line.bar, "Visible", used)
		if not used then
			continue
		end
		line.at += line.pace * (1 + 0.6 * surging) * dt
		if line.at > 1 then
			line.at = 0
			line.angle = lineAngle(i)
		end
		-- from outside the middle of the view to past the corner; the road stays clear
		local r = reach * (0.62 - 0.14 * surging + 0.45 * line.at)
		line.bar.Position = UDim2.fromOffset(view.X / 2 + math.cos(line.angle) * r, view.Y / 2 + math.sin(line.angle) * r)
		put(line.bar, "BackgroundColor3", i % 3 == 0 and WHITE or lineColor)
		line.bar.Rotation = math.deg(line.angle)
		line.bar.Size = UDim2.fromOffset(reach * (0.12 + 0.2 * line.at) * (1 + 0.8 * surging), (1.5 + 2.5 * line.at) * (1 + 0.8 * surging))
		line.bar.BackgroundTransparency = 1 - (0.6 + 0.25 * surging) * strength * math.sin(math.pi * line.at)
	end
end

-- ============ rigs around us ============
-- Bots and the racers in our heat raise dust, and trail wind when they come past us. A handful of emitters is shared out to
-- whoever is nearest, looked up a few times a second.
type Follower = { part: Part, puff: ParticleEmitter, tips: { Trail }, quiet: number, root: BasePart?, last: Vector3, speed: number }
local followers: { Follower } = {}
for i = 1, 5 do
	local part = carrier("CrowdFx", Vector3.one) -- rides on the rig's root
	local at = K.new("Attachment", { CFrame = CFrame.new(0, -3.1, 3.4) * BACK_UP }, part)
	followers[i] = {
		part = part,
		tips = { tip(part, -3.3, 1.1, 4), tip(part, 3.3, 1.1, 4) },
		quiet = 0, -- seconds until its trails may show: they'd draw a line from the last rig
		puff = puffs(at, {
			EmissionDirection = Enum.NormalId.Back,
			Speed = NumberRange.new(8, 15),
			SpreadAngle = Vector2.new(40, 14),
			Lifetime = NumberRange.new(0.25, 0.5),
			Size = NumberSequence.new(0.7, 2.2),
			Transparency = fadeFrom(0.72),
			LockedToPart = true,
		}),
		root = nil,
		last = Vector3.zero,
		speed = 0,
	}
end
local crowdDust = {}
for i, f in followers do
	crowdDust[i] = f.puff
end

local function shareOut()
	local cam = workspace.CurrentCamera
	local near: { { root: BasePart, away: number } } = {}
	local function consider(model: Instance?)
		local root = model and model:FindFirstChild("Chassis")
		if cam and root and root:IsA("BasePart") then
			local away = (root.Position - cam.CFrame.Position).Magnitude
			if away < 200 then
				table.insert(near, { root = root, away = away })
			end
		end
	end
	if fancy and State.phase ~= "none" then
		local bots = workspace:FindFirstChild("Bots")
		for _, bot in bots and bots:GetChildren() or {} do
			consider(bot)
		end
		for _, other in Players:GetPlayers() do
			if other ~= player and other:GetAttribute("HeatId") == player:GetAttribute("HeatId") then
				consider(workspace:FindFirstChild(other.Name .. "_Kart"))
			end
		end
		table.sort(near, function(a, b)
			return a.away < b.away
		end)
	end
	-- a rig keeps its emitter while it stays near, or its dust would flicker
	local wanted: { [BasePart]: boolean } = {}
	for i = 1, math.min(#near, #followers) do
		wanted[near[i].root] = true
	end
	for _, f in followers do
		if f.root and wanted[f.root] then
			wanted[f.root] = nil
		else
			f.root = nil
			put(f.puff, "Enabled", false)
			switch(f.tips, false)
		end
	end
	for root in wanted do
		for _, f in followers do
			if not f.root then
				f.root, f.last, f.speed, f.quiet = root, root.Position, 0, 0.2
				break
			end
		end
	end
end
task.spawn(function()
	while true do
		task.wait(0.4)
		shareOut()
	end
end)

local function followCrowd(dt: number)
	local cam = workspace.CurrentCamera
	for _, f in followers do
		local root = f.root
		if not root then
			continue
		end
		local cf = root.CFrame
		local moved = (cf.Position - f.last).Magnitude
		f.last = cf.Position
		if moved < 30 then -- further is a respawn
			f.speed += (moved / dt - f.speed) * (1 - math.exp(-6 * dt))
			f.quiet = math.max(f.quiet - dt, 0)
		else
			f.quiet = 0.2
		end
		f.part.CFrame = cf
		-- none in our face: a rival right by the camera would blind us
		local away = cam and (cam.CFrame.Position - cf.Position).Magnitude or 0
		local clear = away > 24
		put(f.puff, "Enabled", clear and f.speed > 14 and dustAmount > 0)
		put(f.puff, "Rate", math.min(math.floor(f.speed / 16) * 4, 16))
		switch(f.tips, f.quiet == 0 and away > 12 and away < 110 and f.speed > 55 and (f.speed > State.speed + 3 or f.speed > 95))
	end
end

-- ============ every frame ============
local lastPos = Vector3.zero
local settle = 0 -- after a jump to somewhere else, trails wait: they'd draw a line across the map

local function rest()
	switch(dust, false)
	switch(smoke, false)
	switch(skidSparks, false)
	switch(flames, false)
	switch(flameTrails, false)
	switch(rearMarks, false)
	switch(frontMarks, false)
	switch(leaks, false)
	put(railSparks, "Enabled", false)
	put(glow, "Enabled", false)
	switch(allTips, false)
	switch(afterglow, false)
	SpeedWind.rest()
	windy, surging = 0, 0
	flameSize(0)
end

RunService.RenderStepped:Connect(function(dt)
	if dt <= 0 then
		return
	end
	followCrowd(dt)
	local chassis = State.chassis
	if not (chassis and chassis.Parent) then
		rest()
		drawLines(0, dt)
		return
	end

	-- stand on the road under the rig, square to it (the body leans; the marks must not)
	local cf = HitStop.drawn(chassis.CFrame) or chassis.CFrame
	local up = State.grounded and State.normal or cf.UpVector
	local foot = cf.Position - up * (State.grounded and State.groundDist or 3.5)
	local look = cf.LookVector - up * cf.LookVector:Dot(up)
	if look.Magnitude < 0.05 then
		return
	end
	rig.CFrame = CFrame.lookAt(foot, foot + look, up)
	settle = math.max(settle - dt, 0)
	if (foot - lastPos).Magnitude > 30 then
		settle = 0.15
	end
	lastPos = foot

	if State.phase ~= "rolling" then
		rest()
		drawLines(0, dt)
		local boiling = State.phase == "ready" and State.charging
		switch(leaks, boiling)
		if boiling then
			setRate(leaks, 8 + 32 * State.charge * State.charge, 40)
		end
		return
	end
	switch(leaks, false)

	local speed, grounded = State.speed, State.grounded
	readGround()

	-- road dust, thicker with speed
	local raising = grounded and speed > 14 and dustAmount > 0
	switch(dust, raising)
	if raising then
		paint(dust, dustColor)
		paint(crowdDust, dustColor)
		setRate(dust, dustAmount * (speed - 10) * (fancy and 0.4 or 0.15), fancy and 36 or 12)
	end

	-- skids; hard braking leaves marks too
	local sliding = grounded and State.drifting and speed > 12
	local turning = sliding and math.abs(State.steer) > 0.1
	local marking = settle == 0 and (turning or (grounded and State.braking and speed > 22))
	switch(rearMarks, marking)
	switch(frontMarks, marking and fancy)
	switch(smoke, turning)
	switch(skidSparks, sliding and State.stage > 0)
	if sliding then
		paint(smoke, skidColor())
		setRate(smoke, (fancy and 24 or 8) + 4 * State.stage, fancy and 36 or 16)
		if State.stage > 0 then
			paint(skidSparks, Tuning.DriftColors[State.stage])
			setRate(skidSparks, (fancy and 20 or 8) * State.stage, fancy and 60 or 20)
		end
	end

	put(railSparks, "Enabled", State.scraping)
	if State.scraping then
		put(railPoint, "Position", Vector3.new(3.8 * State.railSide, 1.4, 0))
		put(railSparks, "Rate", fancy and 72 or 24)
	end

	-- flames
	local using = maskColor()
	local burning = State.boost > 0 or using ~= nil or os.clock() < fireUntil
	switch(flames, burning)
	switch(flameTrails, burning and settle == 0)
	put(glow, "Enabled", burning and fancy)
	if burning then
		local color = boostColor()
		paint(flames, color)
		paint(flameTrails, color)
		put(glow, "Color", color)
	end

	-- the wind picks up with speed; see the ladder in SpeedWind
	if surging > 0 then
		surging = surging * math.exp(-1.6 * dt)
		if surging < 0.05 then
			surging = 0
		end
		flameSize(surging)
	end
	local rush = SpeedWind.ladder(speed) + (burning and speed > 40 and 0.06 or 0)
	windy += (math.min(rush, 1) - windy) * (1 - math.exp(-(rush < windy and 2.5 or 6) * dt))
	local tint = burning and boostColor() or nil
	lineColor = tint or WHITE
	SpeedWind.color(tint)
	SpeedWind.step(chassis, windy, dt)
	drawLines(windy, dt)

	-- a trail from the shop takes the place of the bands and shows better without them
	local worn = player:GetAttribute("TrailId")
	switch(afterglow, burning and settle == 0 and grounded and (worn == nil or worn == ""))
	local peeling = settle == 0 and speed > TIP_FROM
	switch(tips, peeling)
	switch(wheelTips, peeling and fancy and speed > TIP_ALL)
	if peeling then
		paint(allTips, tint or WHITE)
		local life = math.floor(TIP_LONG / speed * 50) / 50 -- as long at any speed, short of the camera
		if life ~= tipLife then
			tipLife = life
			for _, t in allTips do
				t.Lifetime = life
			end
		end
	end
	if burning then
		paint(afterglow, tint or AMBER)
	end
end)
