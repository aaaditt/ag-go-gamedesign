--!strict
-- The chase camera: sits behind and above the rig, and does most of the work of making
-- speed feel fast. The view widens and drops as you speed up, stretches out on a boost,
-- tilts into corners and dips on landings. "Camera shake" off in Settings also stops the
-- tilt, dip and rumble: the people who turn it off are the ones those would make ill. For
-- them, and for anyone whose device asks for reduced motion, boosts also move the view less.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tuning = require(Shared:WaitForChild("Tuning"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))
local State = require(Shared:WaitForChild("DriveState"))
local HitStop = require(script.Parent:WaitForChild("HitStop"))

-- ============ knobs ============
-- "fast" runs from 0 at the hill's own top speed (80) to 1 at the launch's (150)
local CLOSER, CLOSER_FAST = 0.05, 0.13 -- share of the distance lost by 80, and again by 150
local LOWER, LOWER_FAST = 2, 0.9 -- studs, the same way
local WIDER_FAST = 6 -- degrees of view on top of Tuning's, by 150
local TREMBLE, TREMBLE_FAST = 0.1, 0.22 -- studs
local SNAP = 4.6 -- how quickly the camera springs back in after a boost
local PINCH, PINCH_TIME = 6, 0.25 -- degrees the view narrows on a hard hit, and seconds until it is back
local SLAM = 60 -- studs/s: landings from here up dip twice as deep

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local smoothedPos: Vector3? = nil
local smoothedUp = Vector3.yAxis
local driving = false

-- ============ shake (docs/15 P10), honoring the settings toggle ============
local shakeEnabled = true
local function readShake()
	shakeEnabled = K.json(player:GetAttribute("SettingsJson")).shake ~= false and not GuiService.ReducedMotionEnabled
	HitStop.on = shakeEnabled
end
readShake()
GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(readShake)
player:GetAttributeChangedSignal("SettingsJson"):Connect(readShake)

local shake = 0 -- current shake magnitude (studs), decays each frame
local kick = 0 -- extra degrees of view from a boost, decays
local stretch, stretchSpeed = 0, 0 -- extra studs behind the rig from a boost; springs back past nothing
local dip, dipSpeed = 0, 0 -- the camera's own suspension
local lean = 0 -- smoothed steering

local function punch(shakeBy: number, kickBy: number, stretchBy: number, room: number?)
	if shakeEnabled then
		shake = math.min(shake + shakeBy, 2.5)
	else
		kickBy, stretchBy = kickBy * 0.4, stretchBy * 0.4
	end
	kick = math.min(kick + kickBy, 14 + (room or 0))
	stretch = math.min(stretch + stretchBy, 7 + (room or 0))
end
Bus.on("boostPad", function()
	punch(0.7, 8, 3)
end)
Bus.on("skidBoost", function(stage: number)
	punch(0.3 + 0.2 * stage, 3 + 2.5 * stage, 1 + stage)
end)
Bus.on("trickLanded", function(count: number)
	local stage = math.min(count, 3)
	punch(0.3 + 0.2 * stage, 3 + 2.5 * stage, 1 + stage)
end)
Bus.on("trickBailed", function()
	punch(0.7, 0, 0)
end)
Bus.on("powerBoost", function()
	punch(0.7, 8, 3)
end)
Bus.on("cannon", function()
	punch(2.2, 14, 7)
end)
Bus.on("loopDone", function()
	punch(0.5, 8, 3)
end)
local jolt = 0 -- studs sideways from a hit, springing back
local pinchAt, pinched = 0, 0 -- when the view was last pinched, and by how much it is now
Bus.on("loopPerfect", function()
	punch(0.3, 5, 1.5)
end)
Bus.on("nearMiss", function(side: any)
	punch(0.25, 0, 0)
	jolt = -HitStop.sideOf(side) * 0.6
end)
Bus.on("crash", function(impact: number, side: number)
	punch(math.clamp(impact / 25, 0.5, 1.6), 0, 0)
	jolt = side * math.clamp(impact / 22, 0.4, 1.6)
	if impact > HitStop.HARD then
		pinchAt = os.clock()
	end
end)
Bus.on("bump", function(away: Vector3)
	punch(0.6, 0, 0)
	jolt = -away:Dot(camera.CFrame.RightVector) * 0.9
end)
Bus.on("smash", function(free: boolean)
	punch(free and 0.5 or 1, free and 3 or 0, 0)
	pinchAt = os.clock()
end)
Bus.on("landed", function(impact: number)
	punch(math.clamp(impact / 60, 0.2, 1.2), 0, 0)
	dipSpeed = -math.clamp(impact * 0.4, 6, 30) * (impact > SLAM and 2 or 1)
end)

-- after the line: circle the rig, held left of centre to leave room for the results
local finishedAt: number? = nil
local cutToFinish = false
Bus.on("finished", function()
	finishedAt = os.clock()
end)
local function fresh()
	finishedAt, cutToFinish = nil, false
	smoothedPos = nil
	shake, kick, stretch, stretchSpeed, dip, dipSpeed = 0, 0, 0, 0, 0, 0
	jolt, pinchAt = 0, 0
end
Bus.on("reset", fresh)
local cutUntil, lastAt = 0, Vector3.zero
Bus.on("recovered", function() -- the server puts the rig back a moment from now: cut to it then
	fresh()
	cutUntil = os.clock() + 1.5
end)
Bus.on("launch", function() -- the rig leaps away and the camera has to catch up
	fresh()
	punch(1, 6, 5)
end)
Bus.on("surge", function(strength: number) -- further and wider than any other boost
	punch(1.2 * strength, 14 * strength, 7 * strength, 8 * strength)
end)

RunService.RenderStepped:Connect(function(dt)
	local narrowed = pinched
	pinched = 0
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if player:GetAttribute("CameraHeld") then -- the yard flight, a course intro or the podium has it
		if chassis then
			driving = true
			camera.CameraType = Enum.CameraType.Scriptable
		end
		smoothedPos = nil -- start fresh when it hands back
		return
	end
	if not chassis or not chassis:IsA("BasePart") then
		camera.CameraType = Enum.CameraType.Custom
		smoothedPos, smoothedUp = nil, Vector3.yAxis
		if driving then -- back on foot: don't walk around with a racing lens
			driving = false
			camera.FieldOfView = 70
		end
		return
	end

	driving = true
	camera.CameraType = Enum.CameraType.Scriptable
	if finishedAt then
		local t = os.clock() - finishedAt
		-- low and close in front, looking up past the driver at the gate and one stand
		local turn = CFrame.fromOrientation(0, select(2, chassis.CFrame:ToOrientation()) + math.pi * 0.86 + t * 0.06, 0)
		local eye = chassis.Position + turn:VectorToWorldSpace(Vector3.new(0, 2.6, 17))
		local shot = CFrame.lookAt(eye, chassis.Position + Vector3.new(0, 7.5, 0))
		if not cutToFinish then -- a cut: swinging round took longer than the moment lasts
			cutToFinish = true
			camera.CFrame = shot
		end
		camera.CFrame = camera.CFrame:Lerp(shot, 1 - math.exp(-5 * dt))
		camera.FieldOfView = 74
		return
	end

	if os.clock() < cutUntil and (chassis.Position - lastAt).Magnitude > 15 then
		smoothedPos = nil
	end
	lastAt = chassis.Position
	local vel = chassis.AssemblyLinearVelocity
	local speedFrac = math.clamp(vel.Magnitude / Tuning.DownhillMaxSpeed, 0, 1.2)
	local fast = math.clamp((vel.Magnitude - Tuning.DownhillMaxSpeed) / (Tuning.LaunchSurge - Tuning.DownhillMaxSpeed), 0, 1)

	-- follow point: behind the kart's facing, closer in at speed
	-- where the rig is going, not where a skid has swung its body
	local look = (chassis.CFrame * CFrame.Angles(0, -State.slide, 0)).LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	flatLook = flatLook.Magnitude > 0.01 and flatLook.Unit or Vector3.zAxis
	-- On ordinary road the camera stays level with the world. As the road tips over
	-- (loops) it moves into the rig's own frame; a world-level camera would end up on
	-- the outside of the loop, looking at the back of the road.
	local rigUp = chassis.CFrame.UpVector
	local tipped = math.clamp((0.8 - rigUp.Y) / 0.35, 0, 1)
	-- On a hill it tilts most of the way with the road, or it would sink to the tarmac
	-- behind a rig that is heading down.
	local forward = flatLook:Lerp(look, math.max(tipped, Tuning.CameraSlope))
	forward = forward.Magnitude > 0.05 and forward.Unit or look
	local wantUp = Vector3.yAxis:Lerp(rigUp, tipped)
	local up = smoothedUp:Lerp(wantUp, math.clamp((6 + 8 * tipped) * dt, 0, 1))
	smoothedUp = up.Magnitude > 0.05 and up.Unit or rigUp

	kick *= math.exp(-2.4 * dt)
	if shakeEnabled then
		local step = math.min(dt, 1 / 20)
		stretchSpeed += (-SNAP * SNAP * stretch - SNAP * stretchSpeed) * step
		stretch += stretchSpeed * step
	else
		stretch *= math.exp(-2 * dt)
		stretchSpeed = 0
	end
	local upright = 1 - tipped -- a loop is exciting enough, and tight
	local steer = State.phase == "rolling" and State.steer or 0
	lean += (steer * math.min(speedFrac, 1) * upright - lean) * (1 - math.exp(-4 * dt))

	local dist = Tuning.CameraDistance * (1 - (CLOSER * math.min(speedFrac, 1) + CLOSER_FAST * fast) * upright) + stretch * upright
	local height = Tuning.CameraHeight - (LOWER * math.min(speedFrac, 1) + LOWER_FAST * fast) * upright -- low feels fast
	if State.phase == "ready" then -- from higher and further back, the grid is a view and not a jam
		dist += 7 - 5 * math.min(State.charge, 1)
		height += 5 - 4 * math.min(State.charge, 1)
	end
	local targetPos = chassis.Position - forward * dist + smoothedUp * height
	if smoothedPos then
		-- carried along with the rig first: easing alone trails by speed / 8, ten studs and more
		smoothedPos += vel * dt
	end
	if smoothedPos and (smoothedPos - targetPos).Magnitude > 150 then
		smoothedPos = nil -- respawned or changed course: cut, don't fly there
	end
	smoothedPos = smoothedPos and smoothedPos:Lerp(targetPos, math.clamp((8 + 10 * tipped) * dt, 0, 1)) or targetPos
	local right = forward:Cross(smoothedUp)
	local aim = chassis.Position + forward * 14 + smoothedUp * 3 + right * (lean * Tuning.CameraLead)
	local shot = CFrame.lookAt(smoothedPos :: Vector3, aim, smoothedUp)

	local wide = Tuning.CameraFOVBase + (Tuning.CameraFOVMax - Tuning.CameraFOVBase) * speedFrac ^ 1.4 + WIDER_FAST * fast
	local lens = camera.FieldOfView + narrowed
	lens += (math.min(wide + kick, Tuning.CameraFOVLimit) - lens) * (1 - math.exp(-12 * dt))
	local since = (os.clock() - pinchAt) / PINCH_TIME
	if shakeEnabled and since < 1 then
		pinched = PINCH * (1 - since * since)
	end
	camera.FieldOfView = lens - pinched

	if shakeEnabled then
		local step = math.min(dt, 1 / 20) -- a spring blows up on a long frame
		dipSpeed += (-170 * dip - 15 * dipSpeed) * step
		dip += dipSpeed * step
		shake = math.max(0, shake - dt * 4)
		local s = shake
		if State.phase == "rolling" and State.grounded then -- the road coming through the seat
			s += TREMBLE * math.clamp((speedFrac - 0.6) / 0.4, 0, 1) + TREMBLE_FAST * fast + (State.scraping and 0.2 or 0)
		elseif State.phase == "ready" and State.charging then
			s += 0.1 * State.charge * State.charge
		end
		local roll = -math.rad(Tuning.CameraRollDeg) * lean * (State.drifting and 1.7 or 1)
		-- smooth noise, not random jumps: it rattles instead of flickering
		local t = os.clock() * 22
		jolt *= math.exp(-7 * dt)
		shot *= CFrame.new(math.noise(t, 1.5) * s + jolt, math.noise(t, 7.5) * s + dip, 0)
			* CFrame.Angles(0, 0, roll + math.noise(t, 13.5) * shake * 0.02)
	end
	-- hanging still with the drawn rig for a moment after a hard hit
	local held = HitStop.drawn(chassis.CFrame)
	camera.CFrame = held and shot + (held.Position - chassis.Position) or shot
end)
