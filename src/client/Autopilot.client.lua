--!strict
-- Admin test tool: drives the rig down the course. Turned on by the local player
-- attribute "Autopilot" (Admin panel button), and only for admins. Writes the same
-- InputState the touch controls use, so it exercises the real driving model.
-- Publishes AutopilotLog (JSON) so a test run can be read back.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local InputState = require(Shared:WaitForChild("InputState"))
local State = require(Shared:WaitForChild("DriveState"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local Course = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Course"))
local RoadRun = require(Shared:WaitForChild("RoadRun"))

local player = Players.LocalPlayer
local LOOK_AHEAD = 42

local line: SplineUtil.Spline? = nil
local hint: number? = nil
local runs: { RoadRun.Run } = {}
local forks: { RaceLine.Fork } = {}
local lastPos: Vector3? = nil
local racing = false
local startedAt = 0
local log = { respawns = {} :: { number }, finished = false, time = 0, place = 0, dist = 0, total = 0 }

local function buildLine()
	hint, lastPos = nil, nil
	local track = Course.of(player)
	line = RaceLine.fromTrack(track)
	forks = RaceLine.forksOf(track, line)
	runs = track and line and RoadRun.of(track, line, Course.idOf(player)) or {}
end

local function release()
	InputState.steer = 0
	InputState.throttle = false
	InputState.launchHeld = false
end

local function publish()
	player:SetAttribute("AutopilotLog", HttpService:JSONEncode(log))
end

local function on(): boolean
	return player:GetAttribute("Autopilot") == true and player:GetAttribute("IsAdmin") == true
end

Bus.on("launch", function()
	racing = true
	startedAt = os.clock()
	log = { respawns = {}, finished = false, time = 0, place = 0, dist = 0, total = 0 }
	buildLine()
end)
Bus.on("reset", function()
	racing = false
	if on() then
		release()
	end
end)
Bus.on("finished", function(t: number, place: number?)
	racing = false
	if on() then
		log.finished, log.time, log.place = true, t, place or 0
		publish()
		release()
	end
end)
player:GetAttributeChangedSignal("Autopilot"):Connect(function()
	if not on() then
		release()
	end
end)

local held = 0
RunService.Heartbeat:Connect(function(dt)
	if not on() then
		return
	end
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if not (chassis and chassis:IsA("BasePart")) then
		return
	end
	if not racing then
		-- hold steam into the green, then let go
		if chassis.Anchored and player:GetAttribute("AutopilotGo") then
			held += dt
			InputState.launchHeld = held < 1.4
			if held >= 1.4 then
				held = 0
				player:SetAttribute("AutopilotGo", nil)
			end
		end
		return
	end
	local l = line
	if not l then
		return
	end
	local pos = chassis.Position
	if lastPos and (pos - lastPos).Magnitude > 25 then
		table.insert(log.respawns, math.floor(log.dist))
		hint = nil -- teleported: search the whole course again
	end
	lastPos = pos
	local d, h = l:NearestDist(pos, hint)
	hint = h
	log.dist, log.total, log.time = math.floor(d), math.floor(l.total), os.clock() - startedAt
	local facing = chassis.CFrame * CFrame.Angles(0, -State.slide, 0)
	local to = math.min(d + LOOK_AHEAD, l.total)
	local goal = (RaceLine.frameAt(l, to) * CFrame.new(RoadRun.laneAt(runs, to, 70) or 0, 0, 0)).Position
	if player:GetAttribute("AutopilotFork") then -- takes every shortcut
		local fork = RaceLine.forkAt(forks, to) or RaceLine.forkAt(forks, d)
		if fork then
			local fd = fork.line:NearestDist(pos)
			goal = fork.line:PosAt(fd + LOOK_AHEAD)
			if fd + LOOK_AHEAD > fork.line.total then
				goal = l:PosAt(fork.to + fd + LOOK_AHEAD - fork.line.total)
			end
		end
	end
	local aim = facing:PointToObjectSpace(goal)
	InputState.steer = math.clamp(aim.X / 10, -1, 1)
	InputState.throttle = true
	publish()
end)
