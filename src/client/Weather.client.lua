--!strict
-- What drifts, falls and flashes: seeds and leaves in the Vale, embers and dust in the
-- Canyon, snow and northern lights on the Glacier, rain and lightning on the Reef.
-- Only this player sees it. Atmosphere.client names the weather in Lighting's "Weather"
-- attribute; everything of the old weather is destroyed when it changes.

local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Quality = require(Shared:WaitForChild("Quality"))

local player = Players.LocalPlayer
local rng = Random.new()
local rgb = Color3.fromRGB

local GLINT = "rbxasset://textures/particles/sparkles_main.dds"
local PUFF = "rbxasset://textures/particles/smoke_main.dds"

-- ============ particles ============
-- They are born in a box around and ahead of the camera and then stay put in the world,
-- so at speed we really drive through them.
type Falling = {
	rate: number, -- per second when standing still
	texture: string,
	color: Color3,
	glow: number, -- LightEmission
	size: number,
	clear: number, -- transparency
	life: number,
	speed: NumberRange,
	spread: number,
	down: boolean?,
	push: Vector3?, -- acceleration
	squash: number?,
}
type Weather = { box: Vector3, up: number, ahead: number, falling: { Falling } }

local WEATHER: { [string]: Weather } = {
	yard = {
		box = Vector3.new(90, 30, 90), up = 8, ahead = 20,
		falling = {
			{ rate = 7, texture = GLINT, color = rgb(255, 244, 214), glow = 0.6, size = 0.3, clear = 0.35, life = 5, speed = NumberRange.new(0.5, 1.5), spread = 180, push = Vector3.new(0.4, 0.1, 0.2) },
		},
	},
	vale = {
		box = Vector3.new(90, 34, 130), up = 6, ahead = 50,
		falling = {
			-- thistledown
			{ rate = 26, texture = GLINT, color = rgb(255, 240, 200), glow = 0.6, size = 0.42, clear = 0.2, life = 3, speed = NumberRange.new(1, 3), spread = 180, push = Vector3.new(1.5, 0.3, 0.8) },
		},
	},
	kiln = {
		box = Vector3.new(90, 34, 130), up = 2, ahead = 50,
		falling = {
			{ rate = 34, texture = GLINT, color = rgb(255, 128, 48), glow = 1, size = 0.5, clear = 0.05, life = 2.2, speed = NumberRange.new(3, 9), spread = 35, push = Vector3.new(3, 2, -1) },
		},
	},
	lantern = {
		box = Vector3.new(80, 44, 130), up = 12, ahead = 50,
		falling = {
			{ rate = 110, texture = GLINT, color = rgb(232, 240, 255), glow = 0.35, size = 0.5, clear = 0.1, life = 2.4, speed = NumberRange.new(7, 12), spread = 22, down = true, push = Vector3.new(1.5, 0, 0.8) },
		},
	},
	reef = {
		box = Vector3.new(80, 14, 120), up = 34, ahead = 45,
		falling = {
			{ rate = 210, texture = GLINT, color = rgb(196, 190, 236), glow = 0.25, size = 1.1, clear = 0.45, life = 0.62, speed = NumberRange.new(105, 125), spread = 2, down = true, squash = 2 },
		},
	},
}

local LIGHT_SHARE = 0.3 -- of the particles, when fancy graphics are off
local MOST, MOST_LIGHT = 300, 90 -- per second from one emitter, however fast we go
local RAY_TURNS = 4 -- each northern light moves every so many frames, slow as they are
local fancy = false
local style = ""
local weather: Weather? = nil

local holder = Instance.new("Folder")
holder.Name = "Weather"
holder.Parent = workspace

local function ghostPart(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	return p
end

local box: Part? = nil
local emitters: { { e: ParticleEmitter, def: Falling } } = {}

local function makeEmitter(def: Falling, parent: Part)
	local e = Instance.new("ParticleEmitter")
	e.Texture = def.texture
	e.Color = ColorSequence.new(def.color)
	e.LightEmission = def.glow
	e.LightInfluence = 0
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, def.size, def.size * 0.35),
		NumberSequenceKeypoint.new(1, def.size, def.size * 0.35),
	})
	-- fade in and out, so nothing pops into view
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, def.clear),
		NumberSequenceKeypoint.new(0.8, def.clear),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(def.life * 0.8, def.life)
	e.Speed = def.speed
	e.SpreadAngle = Vector2.new(def.spread, def.spread)
	e.EmissionDirection = def.down and Enum.NormalId.Bottom or Enum.NormalId.Top
	e.Acceleration = def.push or Vector3.zero
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	if def.squash then
		e.Squash = NumberSequence.new(def.squash)
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
	else
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-40, 40)
	end
	e.Rate = 0 -- the frame loop sets it
	e.Parent = parent
	table.insert(emitters, { e = e, def = def })
end

-- ============ leaves (Vale) ============
type Leaf = { at: Vector3, phase: number, spin: number, fall: number }
local LEAF_COLORS = { rgb(206, 120, 46), rgb(222, 168, 62), rgb(164, 84, 44), rgb(148, 146, 62) }
local leafParts: { BasePart } = {}
local leafCFrames: { CFrame } = {}
local leaves: { Leaf } = {}

local function placeLeaf(leaf: Leaf, centre: CFrame, depth: number)
	leaf.at = centre * Vector3.new(rng:NextNumber(-42, 42), rng:NextNumber(-6, 24), -rng:NextNumber(depth, 130))
end

local function makeLeaves(count: number)
	for i = 1, count do
		local p = ghostPart("Leaf")
		p.Size = Vector3.new(0.7, 0.08, 1.1) * rng:NextNumber(0.8, 1.3)
		p.Color = LEAF_COLORS[i % #LEAF_COLORS + 1]
		p.Material = Enum.Material.Fabric
		p.CFrame = CFrame.new(0, -400, 0)
		p.Parent = holder
		leafParts[i] = p
		leafCFrames[i] = p.CFrame
		-- far below any camera, so the first frame puts it in place
		leaves[i] = { at = Vector3.new(0, -1e5, 0), phase = rng:NextNumber(0, 6), spin = rng:NextNumber(1.5, 4), fall = rng:NextNumber(1.5, 4) }
	end
end

local function moveLeaves(eye: CFrame, now: number, dt: number)
	for i, leaf in leaves do
		local t = now * leaf.spin + leaf.phase
		leaf.at += Vector3.new(4 + math.sin(t) * 3, -leaf.fall + math.cos(t * 0.7) * 2, 2 + math.cos(t) * 3) * dt
		local seen = eye:PointToObjectSpace(leaf.at)
		if seen.Magnitude > 170 then
			placeLeaf(leaf, eye, 20) -- just started, or the rig was moved
		elseif seen.Z > 8 or seen.Y < -26 or math.abs(seen.X) > 70 then
			placeLeaf(leaf, eye, 90)
		end
		leafCFrames[i] = CFrame.new(leaf.at) * CFrame.Angles(math.sin(t) * 1.2, t * 0.6, math.cos(t * 0.8) * 1.2)
	end
	workspace:BulkMoveTo(leafParts, leafCFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- ============ northern lights (Glacier) ============
-- Curtains of tall soft beams, always the same distance away, like real sky.
type Ray = { low: Attachment, high: Attachment, angle: number, curtain: number, height: number }
local AURORA_RADIUS = 620
local auroraPart: Part? = nil
local auroraRays: { Ray } = {}

local function makeAurora(curtains: number, perCurtain: number)
	local part = ghostPart("Aurora")
	part.Size = Vector3.one
	part.Transparency = 1
	part.Parent = holder
	auroraPart = part
	local span = math.rad(150)
	for c = 1, curtains do
		local green = c == 1 and rgb(84, 240, 178) or rgb(80, 206, 236)
		for i = 1, perCurtain do
			local low, high = Instance.new("Attachment"), Instance.new("Attachment")
			low.Parent, high.Parent = part, part
			local beam = Instance.new("Beam")
			beam.Attachment0, beam.Attachment1 = low, high
			beam.FaceCamera = true
			beam.Segments = 8
			beam.Width0 = AURORA_RADIUS * span / perCurtain * 1.8 -- the soft edges overlap
			beam.Width1 = beam.Width0 * 1.15
			beam.Texture = PUFF
			beam.TextureMode = Enum.TextureMode.Stretch
			beam.TextureLength = 1
			beam.TextureSpeed = 0
			beam.LightEmission = 1
			beam.LightInfluence = 0
			beam.Brightness = 1.6
			beam.Color = ColorSequence.new(green, rgb(146, 96, 246))
			beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.22, 0.25 + 0.3 * math.abs(math.sin(i * 1.7))),
				NumberSequenceKeypoint.new(0.6, 0.65),
				NumberSequenceKeypoint.new(1, 1),
			})
			beam.Parent = part
			table.insert(auroraRays, {
				low = low,
				high = high,
				angle = (c - 1) * math.rad(170) + (i / perCurtain - 0.5) * span,
				curtain = c,
				height = rng:NextNumber(280, 380),
			})
		end
	end
end

local rayTurn = 0
local function moveAurora(now: number)
	rayTurn = rayTurn % RAY_TURNS + 1
	for i = rayTurn, #auroraRays, RAY_TURNS do
		local ray = auroraRays[i]
		local wave = math.sin(now * 0.16 + i * 0.75)
		local a = ray.angle + 0.05 * math.sin(now * 0.1 + i * 0.4)
		local r = AURORA_RADIUS + 60 * wave
		local x, z = math.sin(a) * r, -math.cos(a) * r
		local foot = 80 + ray.curtain * 20 + 26 * math.sin(now * 0.13 + i * 0.5)
		ray.low.Position = Vector3.new(x, foot, z)
		ray.high.Position = Vector3.new(x * 1.08, foot + ray.height + 40 * wave, z * 1.08)
	end
end

-- ============ lightning (Reef) ============
-- One soft flash at a time and never two within MIN_GAP seconds. Players who turned
-- camera shake off get no flash at all, only the distant rumble.
local MIN_GAP = 9
local lastFlash = -math.huge

local flash = Instance.new("ColorCorrectionEffect")
flash.Name = "StormFlash"
flash.Enabled = false
flash.TintColor = rgb(240, 236, 255)
flash.Parent = Lighting

local FLASH_IN = TweenInfo.new(0.14, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local FLASH_OUT = TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)

local function flashesAllowed(): boolean
	local ok, settings = pcall(function()
		return HttpService:JSONDecode(player:GetAttribute("SettingsJson") :: string)
	end)
	return not (ok and type(settings) == "table" and settings.shake == false)
end

local forks: { Part } = {} -- made for the first bolt and used again

local function strikeBolt(distance: number)
	local eye = workspace.CurrentCamera.CFrame
	local _, yaw = eye:ToOrientation()
	local aim = CFrame.new(eye.Position) * CFrame.Angles(0, yaw + math.rad(rng:NextNumber(-38, 38)), 0)
	local from = Vector3.new(0, 430, -distance)
	for i = 1, 8 do
		local to = Vector3.new(from.X + rng:NextNumber(-34, 34), 430 - i * 62, -distance)
		local a, b = aim * from, aim * to
		local p = forks[i]
		if not p then
			p = ghostPart("Fork")
			p.Material = Enum.Material.Neon
			p.Color = rgb(226, 214, 255)
			forks[i] = p
		end
		p.Transparency = 0
		local width = 5 - i * 0.4
		p.Size = Vector3.new(width, width, (b - a).Magnitude + 2)
		p.CFrame = CFrame.lookAt((a + b) / 2, b)
		p.Parent = holder
		TweenService:Create(p, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
		from = to
	end
	task.delay(0.8, function()
		for _, p in forks do
			p.Parent = nil
		end
	end)
end

local visit = 0 -- counts weather changes, so an old storm knows it is over

local function storm()
	local mine = visit
	task.wait(rng:NextNumber(4, 8))
	while visit == mine do
		local distance = rng:NextNumber(650, 1000)
		if flashesAllowed() and os.clock() - lastFlash >= MIN_GAP then
			lastFlash = os.clock()
			strikeBolt(distance)
			flash.Brightness = 0
			flash.Enabled = true
			TweenService:Create(flash, FLASH_IN, { Brightness = 0.1 }):Play()
			task.wait(FLASH_IN.Time)
			TweenService:Create(flash, FLASH_OUT, { Brightness = 0 }):Play()
		end
		task.wait(distance / 450) -- sound arrives late; sped up a little to keep the link clear
		if visit ~= mine then
			return
		end
		flash.Enabled = false
		Bus.fire("thunder", math.clamp(1.6 - distance / 1000, 0.4, 1))
		task.wait(rng:NextNumber(MIN_GAP, 22))
	end
end

-- ============ changing the weather ============
local function start()
	visit += 1
	for _, p in forks do
		p.Parent = nil -- kept; everything else in there goes
	end
	holder:ClearAllChildren()
	flash.Enabled = false
	table.clear(emitters)
	table.clear(leaves)
	table.clear(leafParts)
	table.clear(leafCFrames)
	table.clear(auroraRays)
	box, auroraPart = nil, nil

	local now = WEATHER[style]
	weather = now
	if not now then
		return
	end
	local part = ghostPart("Box")
	part.Transparency = 1
	part.Size = now.box
	part.CFrame = workspace.CurrentCamera.CFrame
	part.Parent = holder
	box = part
	for _, def in now.falling do
		makeEmitter(def, part)
	end
	if style == "vale" and fancy then
		makeLeaves(16)
	elseif style == "lantern" then
		if fancy then
			makeAurora(2, 12)
		else
			makeAurora(1, 7)
		end
	elseif style == "reef" then
		task.spawn(storm)
	end
end

Quality.watch(function(now)
	fancy = now
	start()
end)
local function follow()
	local now = (Lighting:GetAttribute("Weather") :: string?) or ""
	if now ~= style then
		style = now
		start()
	end
end
Lighting:GetAttributeChangedSignal("Weather"):Connect(follow)
follow()

-- ============ every frame ============
local lastEye = workspace.CurrentCamera.CFrame.Position
local velocity = Vector3.zero
local nextRate = 0

RunService.RenderStepped:Connect(function(dt)
	local now = weather
	local part = box
	if not now or not part or dt <= 0 then
		return
	end
	local eye = workspace.CurrentCamera.CFrame
	local moved = eye.Position - lastEye
	lastEye = eye.Position
	if moved.Magnitude > 60 then
		velocity = Vector3.zero -- a cut, not a drive
	else
		velocity = velocity:Lerp(moved / dt, math.min(1, dt * 5))
	end

	local _, yaw = eye:ToOrientation()
	local level = CFrame.new(eye.Position) * CFrame.Angles(0, yaw, 0)
	-- the faster we go, the further ahead things must be born to be seen at all
	part.CFrame = level * CFrame.new(0, now.up, -now.ahead) + velocity * 0.4

	local clock = os.clock()
	if clock >= nextRate then
		nextRate = clock + 0.25
		-- more of them at speed, or the air looks empty exactly when it should rush past
		local share = (fancy and 1 or LIGHT_SHARE) * (1 + math.min(velocity.Magnitude, 120) / 100)
		for _, item in emitters do
			-- whole numbers, and only when it changes: writing to an emitter disturbs it
			local rate = math.ceil(math.min(item.def.rate * share, fancy and MOST or MOST_LIGHT))
			if item.e.Rate ~= rate then
				item.e.Rate = rate
			end
		end
	end

	if #leaves > 0 then
		moveLeaves(level, clock, math.min(dt, 0.1))
	end
	local aurora = auroraPart
	if aurora then
		aurora.CFrame = CFrame.new(eye.Position)
		moveAurora(clock)
	end
end)
