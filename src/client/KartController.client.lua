--!strict
-- Driving model v3 (docs/12): throttle, momentum slope rules, 3-stage skid
-- boosts, glide, boost pads — on hover suspension (docs/11). Owning client.
--
-- Controls: W/S throttle/brake · A/D steer · Shift hold = skid (release = boost)
--           Space = launch charge at start, GLIDE while airborne
--           R = back on the road · hold R = restart

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Tuning = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning"))
local Bus = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClientBus"))
local K = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UIKit"))
local InputState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("InputState"))
local Prompts = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Prompts"))
local RaceLine = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RaceLine"))
local SplineUtil = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SplineUtil"))
local Course = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Course"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local respawnRemote = remotes:WaitForChild("RequestRespawn") :: RemoteEvent
local launchRemote = remotes:WaitForChild("RequestLaunch") :: RemoteEvent

-- ============ state ============
local chassis: Part? = nil
local mover: LinearVelocity? = nil
local aligner: AlignOrientation? = nil

local launched = false
local charging = false
local charge = 0
local speed = 0
local heading = 0
local velDir: Vector3 = -Vector3.zAxis
local surfFwd: Vector3 = -Vector3.zAxis -- persistent steered forward ON the surface
local steerInput = 0

local drifting = false
local driftTime = 0
local driftStage = 0

local boostTimer = 0 -- time left at raised cap
local boostCap = 0 -- cap while boosting (pad or drift release)
local frozenUntil = 0 -- stalled by a rival gadget
local prevOnBoostPad = false -- rising-edge detector for the boost-pad SFX
local prevGrounded = false -- rising-edge detector for landing dust/shake
-- flight + recovery state (docs/15 P12)
local airVy = 0 -- the kart's own vertical velocity while airborne
local lastOnKicker = false -- was the last road we touched a jump ramp?
local lastNodeY: number? = nil -- height of the checkpoint we'd respawn at
local offTrackTime = 0 -- seconds resting on scenery instead of the track

local lastNodeIdx = 1
local raceOver = false -- crossed the line: roll to a stop

-- where the road goes, to notice walls and wrong turns
local road: SplineUtil.Spline? = nil
local roadHint = 1
local lastPos: Vector3? = nil
local covered = 0 -- studs per second really travelled, smoothed
local blockedFor, wrongWayFor = 0, 0
local railOut: Vector3? = nil -- the way we may not move: into a rail we are touching
local railSide = 0 -- 1 when that rail is on the right, -1 on the left

-- HUD elements forward-declared here so findKart() (defined below, but lexically
-- ABOVE the HUD construction block) captures these locals instead of nil globals.
-- Lua binds upvalues by lexical position at definition time, not by runtime order.
local chargeBack: Frame
local chargeFill: Frame
local hint: TextLabel
local dial: Frame
local skid: Frame
local wrongWay: TextLabel
local recoverHint: TextLabel

-- ============ find my kart ============
local function syncHeadingFromChassis()
	if not chassis then
		return
	end
	local look = chassis.CFrame.LookVector
	heading = math.atan2(-look.X, -look.Z)
	local flat = Vector3.new(look.X, 0, look.Z)
	velDir = flat.Magnitude > 0.01 and flat.Unit or -Vector3.zAxis
	surfFwd = velDir
end

local function findKart()
	local kart = workspace:WaitForChild(player.Name .. "_Kart", 30)
	if not kart then
		return
	end
	chassis = kart:WaitForChild("Chassis") :: Part
	mover = chassis:WaitForChild("Mover") :: LinearVelocity
	aligner = chassis:WaitForChild("Aligner") :: AlignOrientation
	launched, charging, charge, speed = false, false, 0, 0
	boostTimer, driftTime, driftStage, lastNodeIdx = 0, 0, 0, 1
	boostCap, drifting, raceOver, lastNodeY, offTrackTime = 0, false, false, nil, 0
	syncHeadingFromChassis()

	-- juice: skid sparks + boost trail emitters (W8.2 lean)
	local att = (chassis :: Part):FindFirstChild("RootAttachment")
	if att and att:IsA("Attachment") and not att:FindFirstChild("DriftSparks") then
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "DriftSparks"
		sparks.Enabled = false
		sparks.Rate = 60
		sparks.Lifetime = NumberRange.new(0.2, 0.45)
		sparks.Speed = NumberRange.new(8, 16)
		sparks.SpreadAngle = Vector2.new(35, 35)
		sparks.Size = NumberSequence.new(0.35)
		sparks.Parent = att
		local trail = Instance.new("ParticleEmitter")
		trail.Name = "BoostTrail"
		trail.Enabled = false
		trail.Rate = 90
		trail.Lifetime = NumberRange.new(0.3, 0.6)
		trail.Speed = NumberRange.new(2, 5)
		trail.Size = NumberSequence.new(0.8)
		trail.Color = ColorSequence.new(Color3.fromRGB(255, 170, 50))
		trail.Parent = att
		local dust = Instance.new("ParticleEmitter")
		dust.Name = "LandDust"
		dust.Enabled = false -- emitted in bursts on landing
		dust.Rate = 0
		dust.Lifetime = NumberRange.new(0.3, 0.7)
		dust.Speed = NumberRange.new(6, 14)
		dust.SpreadAngle = Vector2.new(60, 60)
		dust.Size = NumberSequence.new(1.6)
		dust.Transparency = NumberSequence.new(0.3)
		dust.Color = ColorSequence.new(Color3.fromRGB(220, 210, 190))
		dust.Parent = att
	end

	chargeBack.Visible = true
	chargeFill.Size = UDim2.new(0, 0, 1, 0)
	hint.Text = Prompts.get("launch")
	hint.Visible = true
	-- a fresh kart always means a fresh start line (also when it was rebuilt mid-race)
	Bus.fire("reset")
end
task.spawn(findKart)
workspace.ChildAdded:Connect(function(child)
	if child.Name == player.Name .. "_Kart" then
		task.wait(0.1)
		findKart()
	end
end)
workspace.ChildRemoved:Connect(function(child)
	if child.Name == player.Name .. "_Kart" then
		chassis, mover, aligner = nil, nil, nil
		chargeBack.Visible, hint.Visible, dial.Visible, skid.Visible = false, false, false, false
		launched, charging = false, false
		wrongWay.Visible, recoverHint.Visible = false, false
		InputState.skidding = false
	end
end)


-- ============ HUD ============
local gui = K.screen("DriveHUD", 1)

chargeBack = K.frame(gui, UDim2.fromOffset(440, 30), UDim2.new(0.5, 0, 1, -64), K.INK, 15)
chargeBack.AnchorPoint = Vector2.new(0.5, 1)
chargeBack.Visible = false -- shown when a kart spawns (play mode)
K.fit(chargeBack)
K.new("UIStroke", { Color = K.BRASS, Thickness = 4 }, chargeBack)
local sweetZone = K.frame(chargeBack, UDim2.fromScale((Tuning.LaunchSweetZone[2] - Tuning.LaunchSweetZone[1]) / Tuning.LaunchOverSteam, 1), UDim2.fromScale(Tuning.LaunchSweetZone[1] / Tuning.LaunchOverSteam, 0), K.GOOD, 15)
sweetZone.BackgroundTransparency = 0.15
chargeFill = K.frame(chargeBack, UDim2.fromScale(0, 1), UDim2.new(), K.CORAL, 15)
chargeFill.BackgroundTransparency = 0.15

-- speedo: a round enamel gauge, bottom right
dial = K.frame(gui, UDim2.fromOffset(150, 84), UDim2.new(1, -20, 1, -20), K.INK, 14)
dial.AnchorPoint = Vector2.new(1, 1)
dial.Visible = false
K.fit(dial)
Prompts.watch(function() -- on a phone the right corner belongs to the buttons
	dial.Position = Prompts.onTouch() and UDim2.new(0.39, 0, 1, -12) or UDim2.new(1, -20, 1, -20)
end)
local speedLabel = K.text(dial, "0", 44, { Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, -52, 0, 52), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Right })
K.text(dial, "mph", 18, { Position = UDim2.new(1, -46, 0, 22), Size = UDim2.fromOffset(40, 30), TextColor3 = K.SAND })
local speedTrack = K.frame(dial, UDim2.new(1, -28, 0, 10), UDim2.new(0, 14, 1, -22), K.INK2, 5)
local speedFill = K.frame(speedTrack, UDim2.fromScale(0, 1), UDim2.new(), K.TEAL, 5)

-- skid meter: three segments that fill as the skid charges
skid = K.frame(gui, UDim2.fromOffset(300, 14), UDim2.new(0.5, 0, 1, -40), nil)
skid.AnchorPoint = Vector2.new(0.5, 1)
skid.Visible = false
K.fit(skid)
local skidFills: { Frame } = {}
for i = 1, 3 do
	local cell = K.frame(skid, UDim2.new(1 / 3, -6, 1, 0), UDim2.new((i - 1) / 3, 3, 0, 0), K.INK, 7)
	skidFills[i] = K.frame(cell, UDim2.fromScale(0, 1), UDim2.new(), K.BRASS, 7)
end

hint = K.text(gui, "", 26, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -108), Size = UDim2.fromOffset(700, 40), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.35, Visible = false })
K.fit(hint)

wrongWay = K.text(gui, "WRONG WAY!", 54, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromOffset(600, 70), FontFace = K.DISPLAY, TextColor3 = K.BAD, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.2, Visible = false })
K.fit(wrongWay)
recoverHint = K.text(gui, "", 16, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -184, 1, -20), Size = UDim2.fromOffset(330, 24), TextColor3 = K.CREAM, TextXAlignment = Enum.TextXAlignment.Right, TextStrokeTransparency = 0.5, Visible = false })
K.fit(recoverHint)
Prompts.watch(function()
	recoverHint.Text = Prompts.get("recover")
	if chargeBack.Visible then
		hint.Text = Prompts.get("launch")
	end
end)

local DRIFT_COLORS = {
	Color3.fromRGB(246, 188, 72), -- stage 1: brass
	Color3.fromRGB(255, 110, 70), -- stage 2: coral
	Color3.fromRGB(120, 240, 214), -- stage 3: storm green
}

-- ============ respawn/reset ============
local respawning = false

-- Point the driving model down the course at a checkpoint. This must come from the
-- NODE, not the chassis: until the server's teleport arrives the aligner keeps
-- twisting the chassis to the old heading, so reading it back would preserve
-- whatever bad angle the rig fell at (and miss the same jump forever).
local function faceNode(idx: number)
	local track = Course.of(player)
	local nodes = track and track:FindFirstChild("RespawnNodes")
	local anchor = nodes and nodes:FindFirstChild("NodeAnchor")
	local node = anchor and anchor:FindFirstChild(("Node%03d"):format(idx))
	if not (node and node:IsA("Attachment")) then
		return
	end
	local look = node.WorldCFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	heading = math.atan2(-look.X, -look.Z)
	surfFwd = flat.Unit
	velDir = surfFwd
	airVy = 0
	lastOnKicker = false
	prevGrounded = false
	boostTimer, boostCap = 0, 0
	drifting, driftTime, driftStage = false, 0, 0
	skid.Visible = false
	if aligner then
		aligner.CFrame = CFrame.fromOrientation(0, heading, 0)
	end
end

local function resetToStart()
	respawnRemote:FireServer(1)
	InputState.skidding = false
	launched, charging, charge, speed = false, false, 0, 0
	drifting, driftTime, driftStage = false, 0, 0
	boostTimer, boostCap = 0, 0
	lastNodeIdx = 1
	raceOver = false
	chargeFill.Size = UDim2.new(0, 0, 1, 0)
	chargeBack.Visible = true
	skid.Visible = false
	wrongWay.Visible, recoverHint.Visible = false, false
	railOut, railSide = nil, 0
	hint.Text = Prompts.get("launch")
	hint.Visible = true
	if mover then
		mover.MaxForce = 0
		mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		mover.VectorVelocity = Vector3.zero
	end
	if aligner then
		aligner.MaxTorque = 0
	end
	faceNode(1)
	Bus.fire("reset")
end

local function fallRespawn()
	if respawning then
		return
	end
	respawning = true
	if lastNodeIdx <= 1 then
		resetToStart()
	else
		respawnRemote:FireServer(lastNodeIdx)
		speed *= Tuning.RespawnSpeedFraction
		faceNode(lastNodeIdx)
	end
	task.delay(1.5, function()
		respawning = false
	end)
end

Bus.on("forceReset", resetToStart)

-- tapped: back on the road where you left it; held: restart the race
local HOLD_TO_RESTART = 0.8
local recoverPress: {}? = nil
local function recoverDown()
	local mine = {}
	recoverPress = mine
	task.delay(HOLD_TO_RESTART, function()
		if recoverPress == mine and chassis then
			recoverPress = nil
			resetToStart()
		end
	end)
end
local function recoverUp()
	if recoverPress and chassis and launched and not raceOver then
		fallRespawn()
	end
	recoverPress = nil
end
Bus.on("finished", function()
	recoverHint.Visible, wrongWay.Visible = false, false
	raceOver = true
	boostTimer, boostCap = 0, 0
end)

-- admin panel (docs/15 P16): jump ahead a few checkpoints to preview a track
Bus.on("adminSkip", function(count: number)
	if not launched or respawning then
		return
	end
	local track = Course.of(player)
	local nodes = track and track:FindFirstChild("RespawnNodes")
	local anchor = nodes and nodes:FindFirstChild("NodeAnchor")
	if not anchor then
		return
	end
	local total = 0
	for _, node in anchor:GetChildren() do
		if node:IsA("Attachment") then
			total += 1
		end
	end
	local target = math.clamp(lastNodeIdx + count, 1, total)
	if target <= lastNodeIdx then
		return
	end
	lastNodeIdx = target
	respawnRemote:FireServer(target)
	faceNode(target)
end)

-- self powers (boosts) arrive from PowerController via the bus
Bus.on("powerBoost", function(cap: number, duration: number)
	boostCap = cap
	boostTimer = duration
	speed = math.max(speed, cap * 0.92)
end)

-- hit by a rival; tougher rigs shake it off sooner
Bus.on("playerFrozen", function(duration: number)
	frozenUntil = os.clock() + duration / ((player:GetAttribute("StatTough") :: number?) or 1)
	boostTimer = 0
	boostCap = 0
end)

-- shield VFX: glowing outline on the kart for the duration (docs/15 P10)
Bus.on("shield", function(duration: number)
	if not chassis or not chassis.Parent then
		return
	end
	local model = chassis.Parent
	local hl = model:FindFirstChild("ShieldFX") :: Highlight?
	if not hl then
		hl = Instance.new("Highlight")
		hl.Name = "ShieldFX"
		hl.FillColor = Color3.fromRGB(90, 180, 255)
		hl.FillTransparency = 0.6
		hl.OutlineColor = Color3.fromRGB(150, 220, 255)
		hl.Parent = model
	end
	local bubble = Instance.new("Part")
	bubble.Shape = Enum.PartType.Ball
	bubble.Size = Vector3.one * 19
	bubble.Material = Enum.Material.ForceField
	bubble.Color = Color3.fromRGB(92, 198, 232)
	bubble.CanCollide, bubble.CanQuery, bubble.CanTouch, bubble.Massless = false, false, false, true
	bubble.CFrame = chassis.CFrame
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1, weld.Parent = chassis, bubble, bubble
	bubble.Parent = model
	task.delay(duration, function()
		bubble:Destroy()
	end)
	local token = os.clock()
	hl:SetAttribute("token", token)
	task.delay(duration, function()
		if hl and hl:GetAttribute("token") == token then
			hl:Destroy()
		end
	end)
end)

-- ============ drift helpers ============
local function currentDriftStage(): number
	local stage = 0
	for i, t in Tuning.DriftStageTimes do
		if driftTime >= t then
			stage = i
		end
	end
	return stage
end

local function releaseDrift()
	if driftStage > 0 then
		-- always a kick on top of the speed you carry, up to the stage's ceiling
		local kicked = math.min(speed + Tuning.DriftBoostKick[driftStage], Tuning.DriftBoostCeiling)
		boostCap = math.max(Tuning.DriftBoostSpeeds[driftStage], kicked, boostTimer > 0 and boostCap or 0)
		boostTimer = math.max(boostTimer, Tuning.DriftBoostDurations[driftStage])
		speed = math.max(speed, boostCap * 0.92, kicked) -- surge
		hint.Text = ("SKID BOOST ×%d"):format(driftStage)
		hint.Visible = true
		Bus.fire("skidBoost", driftStage)
		task.delay(1, function()
			if not charging then
				hint.Visible = false
			end
		end)
	end
	drifting, driftTime, driftStage = false, 0, 0
	skid.Visible = false
end

-- ============ input (keyboard + touch merged; edge-detected per frame) ============
local prevLaunchHeld = false
local prevDriftHeld = false
local launchLocked = false
Bus.on("launchLock", function(locked: boolean)
	launchLocked = locked
end)

local function doLaunch()
	charging = false
	launched = true
	local power = charge
	local mult = 1
	if power >= Tuning.LaunchSweetZone[1] and power <= Tuning.LaunchSweetZone[2] then
		mult = Tuning.LaunchPerfectBonus
		hint.Text = "PERFECT LAUNCH!"
	elseif power > Tuning.LaunchSweetZone[2] then
		power, mult = 1, Tuning.LaunchOverSteamPenalty -- boiled over
		hint.Text = "Too much steam!"
	else
		hint.Text = ""
	end
	speed = Tuning.LaunchMaxSpeed * power * mult
	chargeBack.Visible = false
	task.delay(1.5, function()
		hint.Visible = false
	end)
	launchRemote:FireServer()
	if mover then
		mover.MaxForce = math.huge
	end
	if aligner then
		aligner.MaxTorque = math.huge
	end
	road, roadHint = RaceLine.fromTrack(Course.of(player)), 1
	lastPos, covered, blockedFor, wrongWayFor = nil, speed, 0, 0
	recoverHint.Visible = true
	Bus.fire("launch")
end

-- gamepad: stick steers, R2/L2 gas and brake, A launch/glide, R1 skid, Y restart
local padState = { steer = 0, down = {} :: { [Enum.KeyCode]: boolean } }
local function onPad(input: InputObject)
	if input.UserInputType.Name:sub(1, 7) ~= "Gamepad" then
		return
	end
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		local x = input.Position.X
		padState.steer = math.abs(x) > 0.15 and x or 0
	else
		padState.down[input.KeyCode] = input.UserInputState ~= Enum.UserInputState.End
	end
end
UserInputService.InputBegan:Connect(onPad)
UserInputService.InputChanged:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		onPad(input)
	end
end)
UserInputService.InputEnded:Connect(onPad)

-- merges keyboard + touch + gamepad each frame; returns held states
local function readInputs(): (boolean, boolean, boolean, boolean)
	local kbSteer = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		kbSteer -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		kbSteer += 1
	end
	local pad = padState
	steerInput = math.clamp(kbSteer + InputState.steer + pad.steer, -1, 1)
	InputState.shownSteer = steerInput
	local throttle: boolean = UserInputService:IsKeyDown(Enum.KeyCode.W)
		or UserInputService:IsKeyDown(Enum.KeyCode.Up)
		or InputState.throttle
		or pad.down[Enum.KeyCode.ButtonR2]
	local braking = UserInputService:IsKeyDown(Enum.KeyCode.S)
		or UserInputService:IsKeyDown(Enum.KeyCode.Down)
		or InputState.brake
		or pad.down[Enum.KeyCode.ButtonL2]
	local spaceDown = UserInputService:IsKeyDown(Enum.KeyCode.Space) or pad.down[Enum.KeyCode.ButtonA]
	local launchHeld = spaceDown or InputState.launchHeld
	local glideHeld = spaceDown or InputState.glideHeld
	local driftHeld = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or InputState.drift or pad.down[Enum.KeyCode.ButtonR1]
	-- drift edges
	if driftHeld and not prevDriftHeld and launched then
		drifting = true
		driftTime = 0
	elseif prevDriftHeld and not driftHeld and drifting then
		releaseDrift()
	end
	prevDriftHeld = driftHeld
	-- launch charge edges (locked during multiplayer countdowns)
	if not launched and not launchLocked then
		if launchHeld and not prevLaunchHeld then
			charging = true
			charge = 0
		elseif prevLaunchHeld and not launchHeld and charging then
			doLaunch()
		end
	end
	prevLaunchHeld = launchHeld
	return throttle, braking, glideHeld, driftHeld
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonY then
		recoverDown()
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonY then
		recoverUp()
	end
end)
Bus.on("recoverDown", recoverDown)
Bus.on("recoverUp", recoverUp)

-- ============ ground sampling (hover, docs/11) ============
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.CollisionGroup = "Racers" -- other rigs aren't ground

local CORNER_OFFSETS = {
	Vector3.new(0.8, 0, 0.8),
	Vector3.new(-0.8, 0, 0.8),
	Vector3.new(0.8, 0, -0.8),
	Vector3.new(-0.8, 0, -0.8),
}

-- Surface-relative sampling (Wild Geometry update): rays follow the KART'S
-- down, not world down — so loops, walls, and inverted road all register.
-- Returns grounded, average hit DISTANCE along the ray, normal, pad, ice,
-- kicker (a jump ramp), sceneryOnly (resting on terrain/ocean, not the track).
local function groundSample(): (boolean, number, Vector3, boolean, boolean, boolean, boolean)
	if not chassis then
		return false, 0, Vector3.yAxis, false, false, false, false
	end
	-- ignore ourselves, and the ghost bots / mode props we drive through
	local ignore: { Instance } = { chassis.Parent :: Instance }
	for _, extra in { player.Character, workspace:FindFirstChild("Bots"), workspace:FindFirstChild("ModeProps") } do
		if extra then
			table.insert(ignore, extra)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
	local halfY = Tuning.KartSize.Y / 2
	local rayLen = halfY + Tuning.RideHeight + Tuning.GroundRayMargin
	local down = -chassis.CFrame.UpVector
	local track = Course.of(player)
	local hits, sumDist, sumNormal = 0, 0, Vector3.zero
	local onBoostPad, onIce, onKicker, onTrack, onScenery = false, false, false, false, false
	for _, off in CORNER_OFFSETS do
		local origin = (chassis.CFrame * CFrame.new(off.X * Tuning.KartSize.X / 2, 0, off.Z * Tuning.KartSize.Z / 2)).Position
		local result = workspace:Raycast(origin, down * rayLen, rayParams)
		if result then
			hits += 1
			sumDist += (result.Position - origin).Magnitude
			sumNormal += result.Normal
			local inst = result.Instance
			if inst.Name == "BoostPad" then
				onBoostPad = true
			end
			if inst:GetAttribute("Ice") then
				onIce = true
			end
			if inst:GetAttribute("Kicker") then
				onKicker = true
			end
			if track and inst:IsDescendantOf(track) then
				onTrack = true
			elseif inst == workspace.Terrain or inst.Name == "Ocean" then
				onScenery = true
			end
		end
	end
	if hits < 2 then
		return false, 0, Vector3.yAxis, false, false, false, false
	end
	return true, sumDist / hits, sumNormal.Unit, onBoostPad, onIce, onKicker, onScenery and not onTrack
end

local function updateLastNode()
	local track = Course.of(player)
	local anchor = track and track:FindFirstChild("RespawnNodes")
	anchor = anchor and anchor:FindFirstChild("NodeAnchor")
	if not anchor or not chassis then
		return
	end
	local bestDist, bestIdx, bestY = math.huge, lastNodeIdx, 0
	for _, node in anchor:GetChildren() do
		if node:IsA("Attachment") then
			local d = (node.WorldPosition - chassis.Position).Magnitude
			if d < bestDist then
				bestDist, bestIdx, bestY = d, tonumber(node.Name:match("%d+")) or 1, node.WorldPosition.Y
			end
		end
	end
	if bestDist < 60 and bestIdx >= lastNodeIdx then
		lastNodeIdx = bestIdx
		lastNodeY = bestY -- height of the checkpoint we'd respawn at (fall detection)
	end
end

-- ============ walls and wrong turns ============
local function turnToward(fwd: Vector3, goal: Vector3, normal: Vector3, most: number): Vector3
	local flat = goal - normal * goal:Dot(normal)
	if flat.Magnitude < 0.05 then
		return fwd
	end
	local angle = math.atan2(fwd:Cross(flat):Dot(normal), fwd:Dot(flat))
	return CFrame.fromAxisAngle(normal, math.clamp(angle, -most, most)):VectorToWorldSpace(fwd)
end

-- `speed` is what we ask for; a wall can refuse. Compare it with the ground really
-- covered: a blocked rig loses that speed and swings round to follow the road. One that
-- points back up the hill is told so, and turned round if it keeps going.
local RAIL_REACH = 24.5 -- studs from the centre line where the rig's side meets a rail
local function checkRoad(fwd: Vector3, normal: Vector3, dt: number): Vector3
	railOut, railSide = nil, 0
	local l = road
	if not (l and chassis) or raceOver then
		wrongWay.Visible = false
		return fwd
	end
	local pos = chassis.Position
	if lastPos and dt > 0 then
		local step = (pos - lastPos).Magnitude / dt
		if step > 300 then -- put back on the road, not driven
			covered, blockedFor = speed, 0
		else
			covered += (step - covered) * (1 - math.exp(-10 * dt))
		end
	end
	lastPos = pos

	local d, h = l:NearestDist(pos, roadHint)
	roadHint = h
	local ahead = l:TangentAt(math.min(d, l.total - 5))
	local right = ahead:Cross(l:UpAt(d))
	if (pos - l:PosAt(d)).Magnitude > 60 then
		wrongWay.Visible = false
		return fwd -- somewhere the line can't speak for
	end

	-- Slide along a rail, never up it: once a corner is over the rail, the hover takes its
	-- top for ground and lifts the rig right over the side.
	local off = (pos - l:PosAt(d)):Dot(right)
	local outward = off > 0 and right or -right
	-- the nearer the rail, the less the nose may point at it
	local room = math.clamp((RAIL_REACH - 1 - math.abs(off)) / 9, 0, 1)
	local over = math.asin(math.clamp(fwd:Dot(outward), -1, 1)) - math.rad(3 + 72 * room)
	if room < 1 and over > 0 then
		fwd = turnToward(fwd, ahead, normal, math.min(over, math.rad(420) * dt))
	end
	if room == 0 then
		railOut, railSide = outward, off > 0 and 1 or -1
	end

	blockedFor = speed > 16 and covered < speed * 0.6 and blockedFor + dt or 0
	if blockedFor > 0.12 then
		speed = math.max(covered, 16, speed - 120 * dt)
		fwd = turnToward(fwd, ahead, normal, math.rad(200) * dt)
	elseif math.abs(off) > RAIL_REACH - 1.5 and speed > 36 then
		speed = math.max(36, speed - 26 * dt) -- scraping along a rail costs speed
	end

	wrongWayFor = fwd:Dot(ahead) < -0.25 and wrongWayFor + dt or 0
	wrongWay.Visible = wrongWayFor > 0.5
	if wrongWayFor > 1.1 then
		fwd = turnToward(fwd, ahead, normal, math.rad(170) * dt)
	end
	return fwd
end

-- ============ main loop ============
RunService.Heartbeat:Connect(function(dt)
	if not chassis or not mover or not aligner then
		return
	end

	local throttle, braking, glideHeld = readInputs()
	if raceOver then
		throttle, braking, steerInput = false, false, 0
	end

	if charging then
		charge = math.min(Tuning.LaunchOverSteam, charge + dt / Tuning.LaunchChargeTime)
		chargeFill.Size = UDim2.fromScale(charge / Tuning.LaunchOverSteam, 1)
		return
	end
	if not launched then
		return
	end

	local grounded, groundDist, groundNormal, onBoostPad, onIce, onKicker, sceneryOnly = groundSample()

	-- inverted-stick rule: too slow on a wall/ceiling = peel off and fall
	if grounded and groundNormal.Y < 0.15 and speed < Tuning.InvertMinSpeed then
		grounded = false
	end

	-- landing juice: dust burst + camera shake on touchdown after a real fall
	if grounded and not prevGrounded then
		local impact = -chassis.AssemblyLinearVelocity.Y
		if impact > 18 then
			local landAtt = chassis:FindFirstChild("RootAttachment")
			local dust = landAtt and landAtt:FindFirstChild("LandDust")
			if dust and dust:IsA("ParticleEmitter") then
				dust:Emit(math.clamp(math.floor(impact / 4), 6, 30))
			end
			Bus.fire("landed", impact)
		end
	end
	-- take-off (docs/15 P12): seed our own vertical velocity from the road we just
	-- left. Leaving a jump ramp guarantees enough speed to clear its gap.
	if prevGrounded and not grounded then
		if lastOnKicker then
			speed = math.max(speed, Tuning.JumpLaunchSpeed)
			airVy = surfFwd.Y * speed + Tuning.JumpLift
			Bus.fire("airborne")
		else
			airVy = surfFwd.Y * speed
		end
	end
	if grounded then
		lastOnKicker = onKicker
		offTrackTime = sceneryOnly and offTrackTime + dt or 0
	end
	prevGrounded = grounded

	-- boost pad pickup
	if onBoostPad then
		boostCap = Tuning.BoostPadSpeed
		boostTimer = math.max(boostTimer, Tuning.BoostPadDuration)
		speed = math.max(speed, Tuning.BoostPadSpeed)
		if not prevOnBoostPad then
			Bus.fire("boostPad")
		end
	end
	prevOnBoostPad = onBoostPad
	if boostTimer > 0 then
		boostTimer -= dt
		if boostTimer <= 0 then
			boostCap = 0
		end
	end

	-- steering
	local statHandlingPre = (player:GetAttribute("StatHandling") :: number?) or 1
	local statAir = (player:GetAttribute("StatAir") :: number?) or 1
	local speedFrac = math.clamp(speed / Tuning.DownhillMaxSpeed, 0, 1)
	local steerRate = math.rad(Tuning.SteerRateDeg) * statHandlingPre * (1 - Tuning.SteerHighSpeedPenalty * speedFrac)
	if grounded and drifting then
		steerRate *= Tuning.DriftSteerMult
		-- charge faster when steering harder (MK rule)
		-- and not at all when driving straight: a skid needs a corner
		local turning = math.abs(steerInput)
		local chargeRate = turning > 0.25 and 1 + (Tuning.DriftChargeSteerBonus - 1) * turning or 0
		driftTime += dt * chargeRate * ((player:GetAttribute("StatDrift") :: number?) or 1)
		local stage = currentDriftStage()
		if stage ~= driftStage then
			driftStage = stage
		end
		skid.Visible = true
		local from = 0
		for i, t in Tuning.DriftStageTimes do
			skidFills[i].Size = UDim2.fromScale(math.clamp((driftTime - from) / (t - from), 0, 1), 1)
			skidFills[i].BackgroundColor3 = DRIFT_COLORS[i]
			from = t
		end
	elseif not grounded then
		steerRate = math.rad(Tuning.AirControlDeg) * statAir
		if glideHeld then
			steerRate *= Tuning.GlideAirSteerMult
		end
	end
	if not grounded then
		heading -= steerInput * steerRate * dt
	end
	local headingDir = Vector3.new(-math.sin(heading), 0, -math.cos(heading))

	-- kart stats from the equipped loadout (server-published attributes)
	local statTop = (player:GetAttribute("StatTopSpeed") :: number?) or 1
	local statAccel = (player:GetAttribute("StatAccel") :: number?) or 1
	local statHandling = (player:GetAttribute("StatHandling") :: number?) or 1

	if grounded then
		local normal = groundNormal
		-- Wild Geometry: the PERSISTENT steered forward (surfFwd) lives on the
		-- surface. Project it onto the current plane (continuity across slope
		-- changes), rotate it around the surface NORMAL by the steering input
		-- at full authority — velDir then chases it through grip. This is the
		-- steering-vs-grip separation the original heading model had.
		local fwdOnSlope = surfFwd - normal * surfFwd:Dot(normal)
		if fwdOnSlope.Magnitude < 0.05 then
			local look = chassis.CFrame.LookVector
			fwdOnSlope = look - normal * look:Dot(normal)
		end
		fwdOnSlope = fwdOnSlope.Unit
		if steerInput * railSide <= 0 and steerInput ~= 0 then -- steering into a rail does nothing
			fwdOnSlope = CFrame.fromAxisAngle(normal, -steerInput * steerRate * dt):VectorToWorldSpace(fwdOnSlope)
		end
		fwdOnSlope = checkRoad(fwdOnSlope, normal, dt)
		surfFwd = fwdOnSlope
		-- keep world heading synced so leaving the ground feels continuous
		local flatFwd = Vector3.new(fwdOnSlope.X, 0, fwdOnSlope.Z)
		if flatFwd.Magnitude > 0.05 then
			heading = math.atan2(-flatFwd.X, -flatFwd.Z)
		end

		-- slope force: steeper = stronger (∝ sin); uphill costs at UphillDecelFactor
		local slopeAccel = -fwdOnSlope.Y * workspace.Gravity * Tuning.SlopeAccelFactor / 9.81
		if slopeAccel < 0 then
			slopeAccel *= Tuning.UphillDecelFactor
		else
			slopeAccel *= 1 + (statAccel - 1) * 0.5
		end

		-- engine/coast/brake (docs/12 speed model)
		local engineTop = Tuning.EngineTopSpeed * statTop
		local accel = slopeAccel
		if braking then
			accel -= Tuning.BrakeDecel
		elseif throttle then
			if speed < engineTop then
				accel += Tuning.EngineAccel * statAccel
			end
		else
			if slopeAccel <= 0.5 then -- flat or uphill: coast bleed
				accel -= Tuning.CoastDecel
			end
		end
		speed += accel * dt
		if raceOver then -- the road ends soon after the line, so stop well before it
			speed = math.max(0, speed - Tuning.FinishDecel * dt)
		end

		-- stalled by a rival: crawl until it wears off
		if os.clock() < frozenUntil then
			speed = math.max(math.min(speed, 26), speed - 90 * dt)
		end

		-- caps: engine / downhill / boost overrides; above cap = gentle bleed
		-- top speed lifts the DOWNHILL ceiling too; this is a downhill game, so a cap
		-- shared by every rig would make speed parts pointless
		local downhillMax = Tuning.DownhillMaxSpeed * (1 + (statTop - 1) * Tuning.DownhillStatShare)
		local cap = math.max(boostTimer > 0 and boostCap or 0, downhillMax)
		if speed > cap then
			speed = cap
		end
		-- a boost may only ever raise the limit: a small one mid-descent must not brake
		local softCap = math.max(boostTimer > 0 and boostCap or 0, slopeAccel > 0.5 and downhillMax or engineTop)
		if speed > softCap then
			speed = math.max(softCap, speed - Tuning.ExcessDecay * dt)
		end
		speed = math.max(speed, 0)

		-- grip: velocity chases heading (loose in a skid; looser still on ice)
		local grip = drifting and Tuning.DriftGrip or Tuning.Grip
		if onIce then
			grip *= 0.5
		end
		velDir = velDir:Lerp(fwdOnSlope, math.clamp(grip * dt, 0, 1))
		if railOut then
			velDir -= railOut * math.max(velDir:Dot(railOut), 0)
		end
		if velDir.Magnitude > 0.001 then
			velDir = velDir.Unit
		end

		-- hover servo along the SURFACE NORMAL (works upside down): hold the
		-- ride distance measured along the kart's own down-ray
		local targetDist = Tuning.RideHeight + Tuning.KartSize.Y / 2
		local hoverVel =
			math.clamp((targetDist - groundDist) * Tuning.HoverGain, -Tuning.HoverMaxVel, Tuning.HoverMaxVel)

		mover.MaxForce = math.huge
		mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		mover.VectorVelocity = velDir * speed + normal * hoverVel

		aligner.CFrame = CFrame.lookAt(Vector3.zero, fwdOnSlope, normal)
	else
		-- airborne
		if drifting then
			releaseDrift() -- can't skid in the air; bank whatever you charged
		end
		local gliding = glideHeld
		local flat = Vector3.new(headingDir.X, 0, headingDir.Z).Unit * speed
		velDir = Vector3.new(headingDir.X, 0, headingDir.Z).Unit -- landings re-project from this
		surfFwd = velDir
		mover.MaxForce = math.huge
		-- flight on the kart's OWN gravity (docs/15 P12) — workspace gravity (196)
		-- dropped karts like stones. Feeding back the real velocity lets collisions
		-- (a rail, the landing lip) stop the fall instead of driving through them.
		airVy = math.max(airVy - Tuning.AirGravity * dt, chassis.AssemblyLinearVelocity.Y - 5, -Tuning.AirMaxFallSpeed)
		if gliding then
			airVy = math.max(airVy, -Tuning.GlideFallSpeed / statAir)
		end
		mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		mover.VectorVelocity = Vector3.new(flat.X, airVy, flat.Z)
		local levelCF = CFrame.fromOrientation(0, heading, 0)
		aligner.CFrame = aligner.CFrame:Lerp(levelCF, math.clamp(Tuning.LevelOutRate * dt, 0, 1))
	end

	updateLastNode()
	speedLabel.Text = ("%d"):format(speed)
	speedFill.Size = UDim2.fromScale(math.clamp(speed / 100, 0, 1), 1)
	speedFill.BackgroundColor3 = boostTimer > 0 and K.CORAL or K.TEAL
	dial.Visible = not raceOver

	InputState.skidding = grounded and drifting and speed > 12
	-- juice emitters track state
	local att = chassis:FindFirstChild("RootAttachment")
	if att then
		local sparks = att:FindFirstChild("DriftSparks") :: ParticleEmitter?
		if sparks then
			sparks.Enabled = grounded and drifting
			if driftStage > 0 then
				sparks.Color = ColorSequence.new(DRIFT_COLORS[driftStage])
			end
		end
		local trail = att:FindFirstChild("BoostTrail") :: ParticleEmitter?
		if trail then
			trail.Enabled = boostTimer > 0
		end
	end

	-- recovery (docs/15 P12): fell well below the last checkpoint, or stuck resting
	-- on scenery (terrain/ocean) instead of the track. FallY stays as a backstop.
	local fellBelowCheckpoint = not grounded
		and lastNodeY ~= nil
		and chassis.Position.Y < (lastNodeY :: number) - Tuning.FallBelowNode
	if chassis.Position.Y < Tuning.FallY or fellBelowCheckpoint or offTrackTime > Tuning.OffTrackRespawnTime then
		offTrackTime = 0
		fallRespawn()
	end
end)
