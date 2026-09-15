--!strict
-- Driving model v3 (docs/12): throttle, momentum slope rules, 3-stage skid
-- boosts, glide, boost pads — on hover suspension (docs/11). Owning client.
--
-- Controls: W/S throttle/brake · A/D steer · Shift hold = skid (release = boost)
--           Space = slingshot charge at start, GLIDE while airborne · R = reset

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Tuning = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning"))
local Bus = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClientBus"))
local InputState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("InputState"))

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
local frozenUntil = 0 -- boss freeze (Champion Chase)
local prevOnBoostPad = false -- rising-edge detector for the boost-pad SFX
local prevGrounded = false -- rising-edge detector for landing dust/shake
-- flight + recovery state (docs/15 P12)
local airVy = 0 -- the kart's own vertical velocity while airborne
local lastOnKicker = false -- was the last road we touched a jump ramp?
local lastNodeY: number? = nil -- height of the checkpoint we'd respawn at
local offTrackTime = 0 -- seconds resting on scenery instead of the track

local lastNodeIdx = 1

-- HUD elements forward-declared here so findKart() (defined below, but lexically
-- ABOVE the HUD construction block) captures these locals instead of nil globals.
-- Lua binds upvalues by lexical position at definition time, not by runtime order.
local chargeBack: Frame
local chargeFill: Frame
local hint: TextLabel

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
	hint.Text = "HOLD SPACE to charge the sling — release in the GREEN"
	hint.Visible = true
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
		launched, charging = false, false
	end
end)


-- ============ HUD (greybox) ============
local gui = Instance.new("ScreenGui")
gui.Name = "DriveHUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

chargeBack = Instance.new("Frame")
chargeBack.Size = UDim2.new(0.3, 0, 0.03, 0)
chargeBack.Position = UDim2.new(0.35, 0, 0.85, 0)
chargeBack.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
chargeBack.Visible = false -- shown when a kart spawns (play mode)
chargeBack.Parent = gui

local sweetZone = Instance.new("Frame")
sweetZone.Size = UDim2.new(Tuning.LaunchSweetZone[2] - Tuning.LaunchSweetZone[1], 0, 1, 0)
sweetZone.Position = UDim2.new(Tuning.LaunchSweetZone[1], 0, 0, 0)
sweetZone.BackgroundColor3 = Color3.fromRGB(80, 200, 90)
sweetZone.Parent = chargeBack

chargeFill = Instance.new("Frame")
chargeFill.Size = UDim2.new(0, 0, 1, 0)
chargeFill.BackgroundColor3 = Color3.fromRGB(255, 200, 60)
chargeFill.BackgroundTransparency = 0.2
chargeFill.Parent = chargeBack

local speedLabel = Instance.new("TextLabel")
speedLabel.Size = UDim2.new(0.12, 0, 0.05, 0)
speedLabel.Position = UDim2.new(0.86, 0, 0.9, 0)
speedLabel.BackgroundTransparency = 1
speedLabel.TextScaled = true
speedLabel.TextColor3 = Color3.new(1, 1, 1)
speedLabel.TextStrokeTransparency = 0.4
speedLabel.Text = ""
speedLabel.Parent = gui

local driftLabel = Instance.new("TextLabel")
driftLabel.Size = UDim2.new(0.2, 0, 0.045, 0)
driftLabel.Position = UDim2.new(0.4, 0, 0.9, 0)
driftLabel.BackgroundTransparency = 1
driftLabel.TextScaled = true
driftLabel.TextStrokeTransparency = 0.3
driftLabel.Text = ""
driftLabel.Parent = gui

hint = Instance.new("TextLabel")
hint.Size = UDim2.new(0.6, 0, 0.04, 0)
hint.Position = UDim2.new(0.2, 0, 0.79, 0)
hint.BackgroundTransparency = 1
hint.TextScaled = true
hint.TextColor3 = Color3.new(1, 1, 1)
hint.TextStrokeTransparency = 0.4
hint.Text = "HOLD SPACE to charge the sling — release in the GREEN"
hint.Visible = false
hint.Parent = gui

local DRIFT_COLORS = {
	Color3.fromRGB(90, 170, 255), -- stage 1: blue
	Color3.fromRGB(255, 160, 60), -- stage 2: orange
	Color3.fromRGB(220, 100, 255), -- stage 3: purple
}

-- ============ respawn/reset ============
local respawning = false

local function resetToStart()
	respawnRemote:FireServer(1)
	launched, charging, charge, speed = false, false, 0, 0
	drifting, driftTime, driftStage = false, 0, 0
	boostTimer, boostCap = 0, 0
	lastNodeIdx = 1
	chargeFill.Size = UDim2.new(0, 0, 1, 0)
	chargeBack.Visible = true
	driftLabel.Text = ""
	hint.Text = "HOLD SPACE to charge the sling — release in the GREEN"
	hint.Visible = true
	if mover then
		mover.MaxForce = 0
		mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		mover.VectorVelocity = Vector3.zero
	end
	if aligner then
		aligner.MaxTorque = 0
	end
	task.delay(0.2, syncHeadingFromChassis)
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
		task.delay(0.2, syncHeadingFromChassis)
	end
	task.delay(1.5, function()
		respawning = false
	end)
end

Bus.on("forceReset", resetToStart)

-- admin panel (docs/15 P16): jump ahead a few checkpoints to preview a track
Bus.on("adminSkip", function(count: number)
	if not launched or respawning then
		return
	end
	local track = workspace:FindFirstChild("Track")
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
	task.delay(0.2, syncHeadingFromChassis)
end)

-- self powers (boosts) arrive from PowerController via the bus
Bus.on("powerBoost", function(cap: number, duration: number)
	boostCap = cap
	boostTimer = duration
	speed = math.max(speed, cap * 0.92)
end)

-- boss powers against us (Champion Chase)
Bus.on("playerFrozen", function(duration: number)
	frozenUntil = os.clock() + duration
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
		boostCap = Tuning.DriftBoostSpeeds[driftStage]
		boostTimer = Tuning.DriftBoostDurations[driftStage]
		speed = math.max(speed, boostCap * 0.92) -- surge
		hint.Text = ("SKID BOOST x%d!"):format(driftStage)
		hint.Visible = true
		Bus.fire("skidBoost", driftStage)
		task.delay(1, function()
			if not charging then
				hint.Visible = false
			end
		end)
	end
	drifting, driftTime, driftStage = false, 0, 0
	driftLabel.Text = ""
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
	Bus.fire("launch")
end

-- merges keyboard + touch each frame; returns held states
local function readInputs(): (boolean, boolean, boolean, boolean)
	local kbSteer = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		kbSteer -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		kbSteer += 1
	end
	steerInput = math.clamp(kbSteer + InputState.steer, -1, 1)
	local throttle = UserInputService:IsKeyDown(Enum.KeyCode.W)
		or UserInputService:IsKeyDown(Enum.KeyCode.Up)
		or InputState.throttle
	local braking = UserInputService:IsKeyDown(Enum.KeyCode.S)
		or UserInputService:IsKeyDown(Enum.KeyCode.Down)
		or InputState.brake
	local spaceDown = UserInputService:IsKeyDown(Enum.KeyCode.Space)
	local launchHeld = spaceDown or InputState.launchHeld
	local glideHeld = spaceDown or InputState.glideHeld
	local driftHeld = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or InputState.drift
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
	if input.KeyCode == Enum.KeyCode.R then
		resetToStart()
	end
end)

-- ============ ground sampling (hover, docs/11) ============
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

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
	local track = workspace:FindFirstChild("Track")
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
	local track = workspace:FindFirstChild("Track")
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

-- ============ main loop ============
RunService.Heartbeat:Connect(function(dt)
	if not chassis or not mover or not aligner then
		return
	end

	local throttle, braking, glideHeld = readInputs()

	if charging then
		charge = math.min(1, charge + dt / Tuning.LaunchChargeTime)
		chargeFill.Size = UDim2.new(charge, 0, 1, 0)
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
	local speedFrac = math.clamp(speed / Tuning.DownhillMaxSpeed, 0, 1)
	local steerRate = math.rad(Tuning.SteerRateDeg) * statHandlingPre * (1 - Tuning.SteerHighSpeedPenalty * speedFrac)
	if grounded and drifting then
		steerRate *= Tuning.DriftSteerMult
		-- charge faster when steering harder (MK rule)
		local chargeRate = 1 + (Tuning.DriftChargeSteerBonus - 1) * math.abs(steerInput)
		driftTime += dt * chargeRate
		local stage = currentDriftStage()
		if stage ~= driftStage then
			driftStage = stage
		end
		if driftStage > 0 then
			driftLabel.Text = ("SKID %d"):format(driftStage)
			driftLabel.TextColor3 = DRIFT_COLORS[driftStage]
		end
	elseif not grounded then
		steerRate = math.rad(Tuning.AirControlDeg)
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
		if steerInput ~= 0 then
			fwdOnSlope = CFrame.fromAxisAngle(normal, -steerInput * steerRate * dt):VectorToWorldSpace(fwdOnSlope)
		end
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

		-- boss freeze: speed crushed while frozen
		if os.clock() < frozenUntil then
			speed = math.min(speed, 12)
		end

		-- caps: engine 90 / downhill 140 / boost overrides; above cap = gentle bleed
		local cap = math.max(boostTimer > 0 and boostCap or 0, Tuning.DownhillMaxSpeed)
		if speed > cap then
			speed = cap
		end
		local softCap = boostTimer > 0 and boostCap
			or (slopeAccel > 0.5 and Tuning.DownhillMaxSpeed or engineTop)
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
			airVy = math.max(airVy, -Tuning.GlideFallSpeed)
		end
		mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		mover.VectorVelocity = Vector3.new(flat.X, airVy, flat.Z)
		local levelCF = CFrame.fromOrientation(0, heading, 0)
		aligner.CFrame = aligner.CFrame:Lerp(levelCF, math.clamp(Tuning.LevelOutRate * dt, 0, 1))
	end

	updateLastNode()
	speedLabel.Text = ("%d"):format(speed)
	speedLabel.TextColor3 = boostTimer > 0 and Color3.fromRGB(255, 170, 50) or Color3.new(1, 1, 1)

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
