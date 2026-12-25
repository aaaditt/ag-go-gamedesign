--!strict
-- The first time you reach a course's start line in a session: three quick shots (the
-- finish, the middle, your rig) under the course's name. Under three seconds, never in the
-- way: any input, a launch or opening a screen ends it at once, and nothing waits for it.
-- While it has the camera, the player's CameraHeld attribute is true and CameraRig rests.
-- It starts as the shutters open (Transitions), so none of it is spent behind them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local K = require(Shared:WaitForChild("UIKit"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Tuning = require(Shared:WaitForChild("Tuning"))

local player = Players.LocalPlayer
local CUT_1, CUT_2, LENGTH = 0.9, 1.75, 2.8 -- seconds

-- ============ name plate ============
local gui = K.screen("CourseIntro", 5)
local SHOWN, AWAY = UDim2.fromScale(0.5, 0.13), UDim2.new(0.5, 0, 0, -260)
local plate = K.frame(gui, UDim2.fromOffset(720, 174), AWAY, K.INK, 16)
plate.AnchorPoint = Vector2.new(0.5, 0)
plate.BackgroundTransparency = 0.08
plate.Visible = false
K.fit(plate)
local stripe = K.frame(plate, UDim2.new(0, 10, 1, -28), UDim2.fromOffset(14, 14), K.BRASS, 5)
local worldLabel = K.text(plate, "", 20, { Position = UDim2.fromOffset(40, 10), Size = UDim2.new(1, -60, 0, 26), FontFace = K.DISPLAY })
local nameLabel = K.text(plate, "", 54, { Position = UDim2.fromOffset(38, 34), Size = UDim2.new(1, -58, 0, 62), FontFace = K.DISPLAY })
local hookLabel = K.text(plate, "", 20, { Position = UDim2.fromOffset(40, 98), Size = UDim2.new(1, -56, 0, 30), FontFace = K.BODY_BOLD })
local chip = K.frame(plate, UDim2.fromOffset(20, 20), UDim2.fromOffset(40, 138), K.CREAM, 10)
local rivalLabel = K.text(plate, "", 19, { Position = UDim2.fromOffset(70, 134), Size = UDim2.fromOffset(400, 28), FontFace = K.BODY_BOLD })
local skipLabel = K.text(plate, "", 16, { Position = UDim2.new(1, -196, 0, 134), Size = UDim2.fromOffset(180, 28), TextColor3 = K.SAND, TextXAlignment = Enum.TextXAlignment.Right })

local function showPlate(def: Tracks.TrackDef)
	local world, rival = Tracks.WORLDS[def.world], Rivals.byId[def.rivalId]
	stripe.BackgroundColor3 = world.color
	worldLabel.TextColor3 = world.color:Lerp(K.CREAM, 0.35)
	worldLabel.Text = ("%s   COURSE %d"):format(world.name:upper(), def.order)
	nameLabel.Text = def.name:upper()
	hookLabel.Text = def.hook
	chip.BackgroundColor3 = rival.color
	rivalLabel.Text = ("Rival: %s, %s"):format(rival.name, rival.title:lower())
	skipLabel.Text = Prompts.get("skip")
	plate.Position = AWAY
	plate.Visible = true
	K.tween(plate, 0.3, { Position = SHOWN })
end

-- ============ shots ============
type Shot = (number) -> CFrame -- 0..1 through the shot

local function pan(from: Vector3, drift: Vector3, target: Vector3): Shot
	return function(a)
		return CFrame.lookAt(from + drift * a, target)
	end
end

-- looking back up the hill from beside the finish
local function finishShot(line: SplineUtil.Spline): Shot
	local frame = RaceLine.frameAt(line, line.total - 5)
	local from = frame.Position + frame.RightVector * 70 + Vector3.new(0, 48, 0)
	return pan(from, frame.RightVector * -30, line:PosAt(line.total * 0.88))
end

-- the course's loop if it has one, or the road at half way
local function middleShot(line: SplineUtil.Spline): Shot
	local top, lowest = line.total * 0.5, 0
	for i = 1, 60 do
		local d = line.total * i / 61
		local y = line:UpAt(d).Y
		if y < lowest then
			top, lowest = d, y
		end
	end
	local frame = RaceLine.frameAt(line, top)
	local flat = Vector3.new(frame.RightVector.X, 0, frame.RightVector.Z)
	local side = flat.Magnitude > 0.1 and flat.Unit or Vector3.xAxis
	if lowest < 0 then -- upside down there: the loop's middle is about 100 studs below
		local middle = frame.Position + frame.UpVector * 100
		return pan(middle + side * 250 + Vector3.new(0, 30, 0), Vector3.new(0, 35, 0), middle)
	end
	return pan(frame.Position + side * 130 + Vector3.new(0, 75, 0), frame.LookVector * 40, frame.Position + frame.LookVector * 30)
end

-- swoops down behind the rig and ends exactly where the chase camera sits
local function rigShot(chassis: BasePart): Shot
	local look = chassis.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	local ahead = flat.Magnitude > 0.01 and flat.Unit or Vector3.zAxis
	local at = chassis.Position
	local chase = CFrame.lookAt(at - ahead * Tuning.CameraDistance + Vector3.new(0, Tuning.CameraHeight, 0), at + ahead * 14 + Vector3.new(0, 3, 0))
	local high = CFrame.lookAt(at - ahead * 95 + Vector3.new(0, 62, 0), at + ahead * 60)
	return function(a)
		return high:Lerp(chase, 1 - (1 - a) ^ 3)
	end
end

-- ============ running it ============
local seen: { [string]: boolean } = {}
local inPlay = false
local token = 0
local waiting = false
local running: RBXScriptConnection? = nil

-- the start line's panels step aside while the course shows itself off
local BEHIND = { "EventList", "Dock", "DriveHUD", "GadgetHUD" }
local function panels(shown: boolean)
	for _, name in BEHIND do
		local screen = player.PlayerGui:FindFirstChild(name)
		if screen and screen:IsA("ScreenGui") then
			screen.Enabled = shown
		end
	end
end

local function stop()
	token += 1
	waiting = false
	if running then
		running:Disconnect()
		running = nil
		panels(true)
		if not player:GetAttribute("Covered") then -- the shutters are holding it now
			player:SetAttribute("CameraHeld", nil)
		end
		K.tween(plate, 0.25, { Position = AWAY })
		local mine = token
		task.delay(0.3, function()
			if token == mine then
				plate.Visible = false
			end
		end)
	end
end

local function rigAt(start: Vector3): BasePart?
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if chassis and chassis:IsA("BasePart") and (chassis.Position - start).Magnitude < 150 then
		return chassis
	end
	return nil
end

local function play(def: Tracks.TrackDef, line: SplineUtil.Spline, chassis: BasePart)
	seen[def.id] = true
	waiting = false
	local first, second, third = finishShot(line), middleShot(line), rigShot(chassis)
	local started = os.clock()
	player:SetAttribute("CameraHeld", true)
	showPlate(def)
	panels(false)
	running = RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local t = os.clock() - started
		if t >= LENGTH or not chassis:IsDescendantOf(workspace) then
			stop()
			return
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = Tuning.CameraFOVBase
		if t < CUT_1 then
			camera.CFrame = first(t / CUT_1)
		elseif t < CUT_2 then
			camera.CFrame = second((t - CUT_1) / (CUT_2 - CUT_1))
		else
			camera.CFrame = third((t - CUT_2) / (LENGTH - CUT_2))
		end
	end)
end

local function arrive()
	stop()
	local def = Tracks.byId[Course.idOf(player)]
	-- a group race starts with a countdown that needs the real view
	if not inPlay or seen[def.id] or player:GetAttribute("InGroupRace") then
		return
	end
	local mine = token
	waiting = true
	task.wait() -- let Transitions hear the same news and close first
	local track = Course.waitFor(def.id, 20)
	local line = track and token == mine and RaceLine.fromTrack(track) or nil
	local giveUp = os.clock() + 10
	while line and token == mine and os.clock() < giveUp do
		local chassis = rigAt(line:PosAt(0))
		if chassis and not player:GetAttribute("Covered") then
			play(def, line, chassis)
			return
		end
		task.wait()
	end
	if token == mine then
		waiting = false
	end
end

Bus.on("playMode", function(on: boolean)
	inPlay = on
	arrive()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(arrive)
for _, event in { "launch", "openGarage", "openMap", "openGadgets", "openMasks", "openRewards", "openShop" } do
	Bus.on(event, stop)
end
-- The input still does its own job: we only listen. Someone already busy while the course
-- was arriving doesn't get their view taken away either.
UserInputService.InputBegan:Connect(function()
	if running or waiting then
		stop()
	end
end)
