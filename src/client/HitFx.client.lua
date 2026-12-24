--!strict
-- What a hit throws about: broken bits past the camera, sparks the way the blow went, a
-- slash of wind when something is missed by inches, and the blink that hides being put back
-- on the road. All made once; between hits it does nothing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))
local Quality = require(Shared:WaitForChild("Quality"))
local State = require(Shared:WaitForChild("DriveState"))
local HitStop = require(script.Parent:WaitForChild("HitStop"))

local fancy = true
Quality.watch(function(on)
	fancy = on
end)

local TILE = "rbxasset://textures/ui/LuaApp/graphic/gr-white-tile.png"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local PUFF = "rbxasset://textures/particles/smoke_main.dds"

local function carrier(name: string): Part
	return K.new("Part", {
		Name = name,
		Size = Vector3.one,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	}, workspace)
end
local spot = carrier("HitFx")

-- ============ broken bits ============
-- The camera follows higher up and at the rig's own speed, so bits thrown steeply upwards
-- meet it by themselves. They go out to both sides, clear of the middle.
local WOOD = ColorSequence.new(Color3.fromRGB(196, 142, 84), Color3.fromRGB(138, 92, 56))
local METAL = ColorSequence.new(Color3.fromRGB(196, 190, 184), Color3.fromRGB(110, 106, 112))
local chips: { ParticleEmitter } = {}
for _, side in { -1, 1 } do
	local at = K.new("Attachment", { CFrame = CFrame.new(side * 3, 0, 0) * CFrame.Angles(0, math.rad(side * 50), 0) * CFrame.Angles(math.rad(-62), 0, 0) }, spot)
	table.insert(chips, K.new("ParticleEmitter", {
		Enabled = false,
		Texture = TILE,
		EmissionDirection = Enum.NormalId.Back,
		Speed = NumberRange.new(26, 50),
		SpreadAngle = Vector2.new(20, 20),
		Lifetime = NumberRange.new(0.4, 0.7),
		Size = NumberSequence.new(0.5),
		Squash = NumberSequence.new(0.6),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-700, 700),
		Acceleration = Vector3.new(0, -50, 0),
		LightInfluence = 1,
	}, at) :: ParticleEmitter)
end
local function throwBits(count: number, color: ColorSequence)
	local chassis = State.chassis
	if not (chassis and HitStop.on) then
		return
	end
	spot.CFrame = chassis.CFrame * CFrame.new(0, 0.5, -4)
	for _, e in chips do
		e.Color = color
		e:Emit(fancy and count or math.ceil(count / 2))
	end
end

-- ============ sparks ============
local sparkAt = K.new("Attachment", {}, workspace.Terrain) :: Attachment -- in world space
local sparks = K.new("ParticleEmitter", {
	Enabled = false,
	Texture = SPARK,
	EmissionDirection = Enum.NormalId.Front,
	SpreadAngle = Vector2.new(15, 15),
	Lifetime = NumberRange.new(0.2, 0.45),
	Size = NumberSequence.new(0.9, 0),
	Color = ColorSequence.new(Color3.fromRGB(255, 226, 150), Color3.fromRGB(255, 120, 40)),
	Orientation = Enum.ParticleOrientation.VelocityParallel,
	Squash = NumberSequence.new(1.2),
	Acceleration = Vector3.new(0, -60, 0),
	LightEmission = 1,
	LightInfluence = 0,
	Brightness = 2,
}, sparkAt) :: ParticleEmitter

-- from the side that was hit, flung the way the blow pushes
local function strike(away: Vector3, reach: number, count: number)
	local chassis = State.chassis
	if not chassis or away.Magnitude < 0.05 then
		return
	end
	away = away.Unit
	-- most of the rig's own speed goes with them, or they'd be behind us before they show
	local going = chassis.AssemblyLinearVelocity * 0.75 + away * 34 + chassis.CFrame.UpVector * 14
	local pace = going.Magnitude
	if pace < 1 then
		return
	end
	local from = chassis.Position - away * reach
	local up = math.abs(going.Unit.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis
	sparkAt.WorldCFrame = CFrame.lookAt(from, from + going, up)
	sparks.Speed = NumberRange.new(pace * 0.8, pace * 1.1)
	sparks:Emit(fancy and count or math.ceil(count * 0.4))
end

local smashedAt = 0
Bus.on("smash", function()
	local now = os.clock()
	if now - smashedAt > 0.3 then
		smashedAt = now
		throwBits(6, WOOD)
	end
end)
Bus.on("bump", function(away: Vector3)
	strike(away, 3.2, 22)
end)
Bus.on("crash", function(impact: number, side: number)
	local chassis = State.chassis
	if not chassis then
		return
	end
	local count = math.floor(math.clamp(impact * 0.9, 14, 36))
	if side == 0 then
		strike(-chassis.CFrame.LookVector, 4.5, count)
	else
		strike(-chassis.CFrame.RightVector * side, 3.2, count)
	end
	if impact > HitStop.HARD then
		throwBits(5, METAL)
	end
end)

-- ============ the slash ============
local SLASH = 0.22 -- seconds
local blade = carrier("Slash")
local slash = K.new("Beam", {
	Attachment0 = K.new("Attachment", { Position = Vector3.new(0, 0, -8) }, blade),
	Attachment1 = K.new("Attachment", { Position = Vector3.new(0, 0, 8) }, blade),
	Width0 = 0.2,
	Width1 = 1.3,
	FaceCamera = true,
	Segments = 1,
	LightEmission = 0.6,
	LightInfluence = 0,
	Brightness = 1.8,
	Color = ColorSequence.new(K.CREAM),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	}),
	Enabled = false,
}, blade) :: Beam
local slashAt, slashSide = 0, 1
Bus.on("nearMiss", function(side: any)
	slashAt, slashSide = os.clock(), HitStop.sideOf(side)
end)

-- ============ put back on the road ============
local IN, OUT, LONGEST = 0.06, 0.13, 0.22 -- seconds; dark until the rig is there, but not for long
local dark = K.screen("Blink", -5) -- under the gauges
dark.IgnoreGuiInset = true
dark.Enabled = false
local sheet = K.frame(dark, UDim2.fromScale(1, 1), UDim2.new(), Color3.fromRGB(12, 14, 22))
local puffs = K.new("ParticleEmitter", {
	Enabled = false,
	Texture = PUFF,
	EmissionDirection = Enum.NormalId.Top,
	Speed = NumberRange.new(10, 18),
	SpreadAngle = Vector2.new(75, 75),
	Drag = 3,
	Lifetime = NumberRange.new(0.3, 0.6),
	Rotation = NumberRange.new(0, 360),
	RotSpeed = NumberRange.new(-60, 60),
	Size = NumberSequence.new(1.2, 4),
	Transparency = NumberSequence.new(0.5, 1),
	Color = ColorSequence.new(K.CREAM),
	LightInfluence = 1,
}, spot) :: ParticleEmitter
local blinkAt, backAt = 0, 0 -- 0: not blinking; dark still
local blinkLast = Vector3.zero
local arrived = false
local JUMP = 15 -- studs in one frame: put there, not driven
Bus.on("recovered", function()
	local chassis = State.chassis
	if chassis then
		blinkAt, backAt, blinkLast = os.clock(), 0, chassis.Position
		arrived = false
		sheet.BackgroundTransparency = 1
		dark.Enabled = true
	end
end)

RunService.RenderStepped:Connect(function()
	if slashAt == 0 and blinkAt == 0 then
		return
	end
	local now = os.clock()
	local chassis = State.chassis
	if slashAt > 0 then
		local t = (now - slashAt) / SLASH
		if t >= 1 or not chassis then
			slashAt = 0
			slash.Enabled = false
		else
			blade.CFrame = (HitStop.drawn(chassis.CFrame) or chassis.CFrame) * CFrame.new(slashSide * 5.5, 1.4, -18 + 36 * t)
			slash.Enabled = true
		end
	end
	if blinkAt > 0 then
		local age = now - blinkAt
		if backAt == 0 then
			sheet.BackgroundTransparency = 1 - math.min(age / IN, 1)
			if chassis then
				arrived = arrived or (chassis.Position - blinkLast).Magnitude > JUMP
				blinkLast = chassis.Position
			end
			if age >= IN and (arrived or not chassis or age > LONGEST) then
				backAt = now
				if chassis then
					spot.CFrame = CFrame.new(chassis.Position - Vector3.new(0, 2.5, 0))
					puffs:Emit(fancy and 16 or 7)
				end
			end
		else
			local t = (now - backAt) / OUT
			sheet.BackgroundTransparency = math.min(t, 1)
			if t >= 1 then
				blinkAt = 0
				dark.Enabled = false
			end
		end
	end
end)
