--!strict
-- Phase 1 chase camera: sits behind/above the kart, leads into speed,
-- FOV widens with velocity (docs/05 §6, docs/08 camera notes).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HttpService = game:GetService("HttpService")

local Tuning = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning"))
local Bus = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClientBus"))

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local smoothedPos: Vector3? = nil
local smoothedUp = Vector3.yAxis

-- ============ camera shake (docs/15 P10), honoring the settings toggle ============
local shakeEnabled = true
local function readShake()
	local json = player:GetAttribute("SettingsJson") :: string?
	if json then
		local ok, t = pcall(HttpService.JSONDecode, HttpService, json)
		if ok and type(t) == "table" and type(t.shake) == "boolean" then
			shakeEnabled = t.shake
		end
	end
end
readShake()
player:GetAttributeChangedSignal("SettingsJson"):Connect(readShake)

local shake = 0 -- current shake magnitude (studs), decays each frame
local function addShake(amount: number)
	if shakeEnabled then
		shake = math.min(shake + amount, 2.5)
	end
end
Bus.on("boostPad", function()
	addShake(0.7)
end)
Bus.on("skidBoost", function(stage: number)
	addShake(0.3 + 0.2 * (stage or 1))
end)
Bus.on("landed", function(impact: number)
	addShake(math.clamp((impact or 0) / 60, 0.2, 1.2))
end)

-- after the line: circle the rig, held left of centre to leave room for the results
local finishedAt: number? = nil
Bus.on("finished", function()
	finishedAt = os.clock()
end)
for _, event in { "reset", "launch" } do
	Bus.on(event, function()
		finishedAt = nil
		smoothedPos = nil
	end)
end

RunService.RenderStepped:Connect(function(dt)
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if not chassis or not chassis:IsA("BasePart") then
		camera.CameraType = Enum.CameraType.Custom
		smoothedPos, smoothedUp = nil, Vector3.yAxis
		return
	end

	camera.CameraType = Enum.CameraType.Scriptable

	if finishedAt then
		local t = os.clock() - finishedAt
		local turn = CFrame.fromOrientation(0, select(2, chassis.CFrame:ToOrientation()) + math.pi * 0.85 + t * 0.22, 0)
		local eye = chassis.Position + turn:VectorToWorldSpace(Vector3.new(0, 7, 24))
		local shot = CFrame.lookAt(eye, chassis.Position + Vector3.new(0, 1, 0))
		shot *= CFrame.Angles(0, math.rad(-9), 0)
		camera.CFrame = camera.CFrame:Lerp(shot, 1 - math.exp(-5 * dt))
		camera.FieldOfView += (60 - camera.FieldOfView) * (1 - math.exp(-5 * dt))
		return
	end

	local vel = chassis.AssemblyLinearVelocity
	local speedFrac = math.clamp(vel.Magnitude / Tuning.DownhillMaxSpeed, 0, 1.3)

	-- follow point: behind the kart's facing, pulled back a touch more at speed
	local look = chassis.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	flatLook = flatLook.Magnitude > 0.01 and flatLook.Unit or Vector3.zAxis
	-- On ordinary road the camera stays level with the world. As the road tips over
	-- (loops) it moves into the rig's own frame; a world-level camera would end up on
	-- the outside of the loop, looking at the back of the road.
	local rigUp = chassis.CFrame.UpVector
	local tipped = math.clamp((0.8 - rigUp.Y) / 0.35, 0, 1)
	local forward = flatLook:Lerp(look, tipped)
	forward = forward.Magnitude > 0.05 and forward.Unit or look
	local wantUp = Vector3.yAxis:Lerp(rigUp, tipped)
	local up = smoothedUp:Lerp(wantUp, math.clamp((6 + 8 * tipped) * dt, 0, 1))
	smoothedUp = up.Magnitude > 0.05 and up.Unit or rigUp

	local dist = Tuning.CameraDistance * (1 + 0.15 * speedFrac)
	local targetPos = chassis.Position - forward * dist + smoothedUp * Tuning.CameraHeight
	if smoothedPos and (smoothedPos - targetPos).Magnitude > 150 then
		smoothedPos = nil -- respawned or changed course: cut, don't fly there
	end
	smoothedPos = smoothedPos and smoothedPos:Lerp(targetPos, math.clamp((8 + 10 * tipped) * dt, 0, 1)) or targetPos
	camera.CFrame = CFrame.lookAt(smoothedPos :: Vector3, chassis.Position + forward * 8 + smoothedUp * 2, smoothedUp)
	camera.FieldOfView = Tuning.CameraFOVBase + (Tuning.CameraFOVMax - Tuning.CameraFOVBase) * speedFrac

	-- decaying random shake offset on top of the framed shot
	if shake > 0.001 then
		shake = math.max(0, shake - dt * 4)
		local s = shake
		camera.CFrame = camera.CFrame
			* CFrame.new((math.random() - 0.5) * s, (math.random() - 0.5) * s, 0)
			* CFrame.Angles(0, 0, (math.random() - 0.5) * s * 0.02)
	end
end)
