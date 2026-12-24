--!strict
-- The nerves of a race, from who is near (Company): how tense it is, a rig drawing alongside,
-- seconds to the next one, and the photo finish.
--
-- Fires "tension"(0 to 1, five times a second at most), "rivalClose"(name, side) once each time
-- one comes alongside, and "photoFinish"(seconds).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Company = require(Shared:WaitForChild("Company"))
local Course = require(Shared:WaitForChild("Course"))
local Director = require(Shared:WaitForChild("Director"))
local K = require(Shared:WaitForChild("UIKit"))
local State = require(Shared:WaitForChild("DriveState"))

local player = Players.LocalPlayer

-- ============ knobs ============
local FEEL = 110 -- studs: a rig further off than this is no worry
local ALONGSIDE, APART = 9, 24 -- studs down the road that count, and that let it count again
local CALL_EVERY = 11 -- seconds between two gap calls
local CALL_FROM, CALL_TO = 0.2, 0.9 -- seconds of gap worth a call
local PHOTO = 0.3 -- seconds
local PHOTO_TIME = 1.25

local racing, launchedAt = false, 0
local raceMode = true
local tension, told, toldAt = 0, -1, 0
local beside: { [any]: boolean } = {}
local quietUntil = 0
local stretch = false

Bus.on("challenge", function(def: { [string]: any }?)
	local mode = def and def.mode or "GrandRace"
	raceMode = mode == "GrandRace" or mode == "Duel" or mode == "Showdown"
end)
for _, event in { "overtook", "overtaken", "incoming" } do
	Bus.on(event, function()
		quietUntil = math.max(quietUntil, os.clock() + 2.5)
	end)
end

local function tell(value: number, now: number)
	if now - toldAt >= 0.2 and math.abs(value - told) > 0.015 then
		told, toldAt = value, now
		Bus.fire("tension", value)
	end
end

local function short(name: string): string
	return name:sub(1, 4) == "The " and name or name:match("^%S+") or name
end

-- the nearest ahead, or else behind, and how many seconds that is
local function callGap(now: number)
	local best: Company.Near?, bestGap = nil, math.huge
	local leading = player:GetAttribute("RacePosition") == 1
	for _, near in Company.near do
		if (near.gap < 0) == leading and math.abs(near.gap) < bestGap then
			best, bestGap = near, math.abs(near.gap)
		end
	end
	local seconds = bestGap / math.max(State.speed, 60)
	if not best or seconds < CALL_FROM or seconds > CALL_TO then
		return
	end
	quietUntil = now + CALL_EVERY
	local text = leading and ("%s %.1f s behind!"):format(short(best.name), seconds) or ("%.1f s to %s!"):format(seconds, short(best.name))
	Director.say({ kind = "gap", key = "gap", text = text, color = leading and K.CORAL or K.BRASS })
end

Bus.on("launch", function()
	racing, launchedAt, stretch = true, os.clock(), false
	tension, told = 0, -1
	quietUntil = launchedAt + 7
	table.clear(beside)
	task.delay(1.6, function()
		for _, near in Company.near do
			if racing and raceMode and near.nemesis then
				Director.say({ kind = "info", key = "nemesis", text = ("Your rival here: %s"):format(near.name), color = K.CORAL, seconds = 1.8 })
			end
		end
	end)
end)
Bus.on("finalStretch", function()
	stretch = true
	quietUntil = os.clock() + 2.4 -- its own words first, then the gap
end)

local since = 0
RunService.Heartbeat:Connect(function(dt)
	since += dt
	if since < 0.1 then
		return
	end
	local step = since
	since = 0
	local now = os.clock()
	if not racing then
		tension *= math.exp(-2 * step)
		tell(tension < 0.02 and 0 or tension, now)
		return
	end
	local nearest, company = math.huge, 0
	for _, near in Company.near do
		local away = math.abs(near.gap)
		nearest = math.min(nearest, away)
		company += away < 45 and 1 or 0
		if away < ALONGSIDE and near.level and math.abs(near.side) < 20 then
			if not beside[near.key] and now - launchedAt > 3 then
				beside[near.key] = true
				Bus.fire("rivalClose", near.name, near.side >= 0 and 1 or -1)
			end
		elseif away > APART then
			beside[near.key] = nil
		end
	end
	local through = math.clamp(Company.dist / math.max(Company.total, 1), 0, 1)
	local want = 0.5 * math.clamp(1 - (nearest - 8) / FEEL, 0, 1) + 0.08 * math.min(company, 3) + 0.26 * math.clamp((through - 0.75) / 0.2, 0, 1)
	tension += (math.clamp(want, 0, 1) - tension) * (1 - math.exp(-(want > tension and 3 or 1) * step))
	tell(tension, now)
	if raceMode and now > quietUntil and not (stretch and through > 0.97) then
		callGap(now)
	end
end)

-- ============ photo finish ============
-- From beside the line, drifting slowly in; only the camera is slow, nobody's race is.
local shot: RBXScriptConnection? = nil
local function release()
	if shot then
		shot:Disconnect()
		shot = nil
		if not player:GetAttribute("Covered") then
			player:SetAttribute("CameraHeld", nil)
		end
	end
end

local function photo(margin: number)
	local track = Course.of(player)
	local pad = track and track:FindFirstChild("FinishPad")
	local rig = State.chassis
	local cam = workspace.CurrentCamera
	if not (pad and pad:IsA("BasePart") and rig and cam) or player:GetAttribute("CameraHeld") then
		return
	end
	local across = pad.CFrame:PointToObjectSpace(rig.Position).X
	local side = across > 0 and -1 or 1
	local from = pad.CFrame * CFrame.new(side * (pad.Size.X / 2 - 12), 6.5, -pad.Size.Z / 2 + 4)
	local look = rig.Position
	local began = os.clock()
	player:SetAttribute("CameraHeld", true)
	Bus.fire("photoFinish", margin)
	Director.say({ kind = "final", key = "photo", text = "PHOTO FINISH!", color = K.BRASS, flags = true })
	shot = RunService.RenderStepped:Connect(function(dt)
		local t = (os.clock() - began) / PHOTO_TIME
		if t >= 1 or not rig.Parent or player:GetAttribute("Covered") then
			release()
			return
		end
		look = look:Lerp(rig.Position, 1 - math.exp(-5 * dt))
		local eye = (from * CFrame.new(-side * 5 * t, -1.5 * t, 0)).Position
		cam.CFrame = CFrame.lookAt(eye, look + Vector3.new(0, 1.5, 0))
		cam.FieldOfView = 62 - 20 * (1 - (1 - t) ^ 2)
	end)
end

Bus.on("finished", function(_seconds: number, place: number?, _good: boolean?, success: boolean?)
	racing = false
	if not (success and raceMode and (place or 9) <= 3) or player:GetAttribute("InGroupRace") then
		return
	end
	local closest = math.huge
	for _, near in Company.near do
		closest = math.min(closest, math.abs(near.gap) / math.max(State.speed, 60))
	end
	if closest <= PHOTO then
		task.defer(photo, closest) -- once everyone else has heard about the finish
	end
end)
Bus.on("reset", function()
	racing = false
	release()
end)
