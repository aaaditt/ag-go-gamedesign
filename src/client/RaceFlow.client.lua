--!strict
-- The race itself: launch, clock, finish line, and the report to the server.
-- States: PreLaunch, Racing, Finished. RaceHud draws the race, RaceHudResults the result.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local DriveState = require(Shared:WaitForChild("DriveState"))

local player = Players.LocalPlayer

-- ============ state ============
type RaceState = "PreLaunch" | "Racing" | "Finished"
local state: RaceState = "PreLaunch"
local raceStart = 0
local shownTenth = -1 -- the clock is only sent on when its text changes

-- event context
local challenge: { [string]: any }? = nil
local gatePenalty = 0

-- ============ finish volume (derived from FinishPad at runtime) ============
local finishCFrame: CFrame? = nil
local finishHalfSize: Vector3? = nil

local function computeFinishVolume()
	finishCFrame = nil
	finishHalfSize = nil
	task.spawn(function()
		local id = Course.idOf(player)
		local track = Course.waitFor(id, 60)
		if not track or Course.idOf(player) ~= id then
			return
		end
		local pad = track:WaitForChild("FinishPad", 60) :: BasePart?
		if not pad then
			warn("[RaceFlow] No FinishPad found — finish detection disabled")
			return
		end
		-- detection box: pad footprint, raised to catch airborne crossings
		finishCFrame = pad.CFrame * CFrame.new(0, 12, 0)
		finishHalfSize = Vector3.new(pad.Size.X / 2, 14, pad.Size.Z / 2)
	end)
end
computeFinishVolume()
player:GetAttributeChangedSignal("CourseId"):Connect(computeFinishVolume)

local function inFinishVolume(pos: Vector3): boolean
	if not finishCFrame or not finishHalfSize then
		return false
	end
	local localPos = finishCFrame:PointToObjectSpace(pos)
	local h = finishHalfSize :: Vector3
	return math.abs(localPos.X) <= h.X and math.abs(localPos.Y) <= h.Y and math.abs(localPos.Z) <= h.Z
end

-- ============ state transitions ============
Bus.on("challenge", function(def)
	challenge = def
end)
Bus.on("gateMissed", function()
	gatePenalty += challenge and challenge.gatePenalty or 4
end)
Bus.on("launch", function()
	state = "Racing"
	raceStart = os.clock()
	gatePenalty = 0
	shownTenth = -1
end)
Bus.on("reset", function()
	state = "PreLaunch"
	gatePenalty = 0
end)

local answered = false
task.spawn(function()
	local reward = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RewardFx") :: RemoteEvent
	reward.OnClientEvent:Connect(function(data: any)
		if type(data) == "table" and data.finish then
			answered = true
		end
	end)
end)

local function finishRace(success: boolean, failReason: string?)
	state = "Finished"
	local t = os.clock() - raceStart
	local mode = challenge and challenge.mode or "GrandRace"
	local place = player:GetAttribute("RacePosition") :: number?
	local good = success
	if success and place and place > 1 then
		if mode == "GrandRace" then
			good = place <= 3
		elseif mode == "Duel" or mode == "Showdown" then
			good = false
		end
	end
	local report = ReplicatedStorage.Remotes:FindFirstChild("ReportFinish")
	if report and report:IsA("RemoteEvent") then
		-- The server times the run itself. It sees the rig a moment late, and if that looks short
		-- of the line it says nothing: ask again until the reward comes.
		local style = DriveState.style
		answered = false
		task.spawn(function()
			for _ = 1, 40 do -- on a slow line the server's rig can be seconds behind
				report:FireServer(success, style)
				task.wait(0.5)
				if answered or state ~= "Finished" then
					return
				end
			end
		end)
	end
	Bus.fire("finished", t, place, good, success, failReason)
end

-- ============ loop ============
RunService.Heartbeat:Connect(function()
	if state ~= "Racing" then
		return
	end
	local mode = challenge and challenge.mode or "GrandRace"

	-- count down in timed modes, up otherwise
	local timed = mode == "BeatClock" or mode == "GateRun"
	local clock = os.clock() - raceStart
	if timed then
		clock = math.max((challenge and challenge.timeLimit or 60) - clock - gatePenalty, 0)
	end
	local tenth = math.floor(clock * 10)
	if tenth ~= shownTenth then
		shownTenth = tenth
		Bus.fire("raceClock", clock, timed)
	end
	if timed and clock <= 0 then
		finishRace(false, "Out of time")
		return
	end

	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if chassis and chassis:IsA("BasePart") and inFinishVolume(chassis.Position) then
		if mode == "CogRush" then
			local count = (player:GetAttribute("CogCount") :: number?) or 0
			local target = challenge and challenge.cogTarget or 20
			finishRace(count >= target, count < target and "Not enough cogs" or nil)
		else
			finishRace(true)
		end
	end
end)
