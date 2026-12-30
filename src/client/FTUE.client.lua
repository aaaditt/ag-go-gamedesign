--!strict
-- First-race coaching: one short tip at a time, when it is useful and there is a hand free
-- to try it: never during an attack, in the air or in the last stretch. Each tip is seen
-- once. Runs until settings.tutorialDone is saved; Settings can replay it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Director = require(Shared:WaitForChild("Director"))
local InputState = require(Shared:WaitForChild("InputState"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local State = require(Shared:WaitForChild("DriveState"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local saveRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SaveSettings") :: RemoteEvent

local READ = 2 -- seconds on screen, all told, before a tip counts as seen
local AFTER_ATTACK = 3
local LOOK_EVERY = 0.25

local finished: { [string]: boolean } = {} -- seen, or shown to be known already
local read: { [string]: number } = {}
local current: string? = nil
local racing, raceTime, steered = false, 0, 0
local airTime, missedGlide = 0, false
local busyUntil, lastStretch = 0, false

local function tutorialDone(): boolean
	return K.json(player:GetAttribute("SettingsJson")).tutorialDone == true
end

-- skidding is the one thing worth nagging about: it comes up again in later races until
-- they have had a boost out of it
local function skidKnown(): boolean
	return K.json(player:GetAttribute("SettingsJson")).skidKnown == true
end

local function trickKnown(): boolean
	return K.json(player:GetAttribute("SettingsJson")).trickKnown == true
end
local function maskKnown(): boolean
	return K.json(player:GetAttribute("SettingsJson")).maskKnown == true
end
local function saveMask() -- told once, or found out by themselves: never again
	finished.mask = true
	if not maskKnown() then
		saveRemote:FireServer(HttpService:JSONEncode({ maskKnown = true }))
	end
end
local jumped = false -- this race: the tip means something once they have flown

local function calm(): boolean
	return racing and not lastStretch and airTime < 0.35 and not State.wrongWay and os.clock() > busyUntil
end

-- nobody reads about skids in a loop
local function levelRoad(): boolean
	local cam = workspace.CurrentCamera
	return cam ~= nil and cam.CFrame.UpVector.Y > 0.85
end

-- a cannon close ahead means a long flight: the moment to hear about tricks
local cannons: { BasePart } = {}
local function cannonAhead(): boolean
	local chassis = State.chassis
	for _, ramp in cannons do
		if chassis and ramp.Parent then
			local to = ramp.Position - chassis.Position
			if to.Magnitude < 380 and to.Magnitude > 120 and to:Dot(ramp.CFrame.LookVector) > 0 then
				return true
			end
		end
	end
	return false
end

local function offer(tip: string, text: string)
	current = tip
	Director.say({
		kind = "tip",
		key = "tip",
		text = text,
		low = true,
		when = function()
			return calm() and (tip ~= "skid" or levelRoad())
		end,
		done = function(shownFor: number)
			read[tip] = (read[tip] or 0) + shownFor
			if read[tip] >= READ then
				finished[tip] = true
				if tip == "mask" then
					saveMask()
				end
			end
			current = nil
			busyUntil = math.max(busyUntil, os.clock() + 2) -- a breath before the next
		end,
	})
end
local function learn(tip: string)
	finished[tip] = true
	if current == tip then
		Director.cancel("tip")
	end
end

-- the most useful thing to say right now, if any
local function choose()
	if not finished.steer and raceTime > 1.5 then
		offer("steer", Prompts.get("steer"))
	elseif not finished.gap and raceTime > 5 then
		offer("gap", "Dodge what swings and rolls. Glowing arrows boost you!")
	elseif not finished.glide and missedGlide then
		-- they just landed, so it is advice for the next jump
		offer("glide", (Prompts.get("glide"):gsub("^You're flying! Hold", "In the air, hold")))
	elseif not finished.skid and raceTime > 8 and math.abs(InputState.shownSteer) > 0.6 and levelRoad() then
		offer("skid", Prompts.get("skid")) -- a skid only pays in a corner
	elseif not finished.gadget and raceTime > 22 and ((player:GetAttribute("GadgetCharges") :: number?) or 0) > 0 then
		local text = Prompts.get("gadget")
		offer("gadget", text:match("^.-%.") or text) -- what to press; the rest can wait
	end
end

Bus.on("launch", function()
	racing, raceTime, jumped = true, 0, false
	table.clear(cannons)
	task.delay(2.5, function()
		local track = Course.of(Players.LocalPlayer)
		for _, d in track and not trickKnown() and track:GetDescendants() or {} do
			if d:IsA("BasePart") and d:GetAttribute("CannonFlat") then
				table.insert(cannons, d)
			end
		end
	end)
	if not skidKnown() then
		finished.skid, read.skid = nil, nil -- once more this race
	end
	airTime, missedGlide, busyUntil, lastStretch = 0, false, 0, false
end)
Bus.on("reset", function()
	racing = false
end)
Bus.on("finalStretch", function()
	lastStretch = true
end)
Bus.on("incoming", function()
	busyUntil = os.clock() + AFTER_ATTACK
end)
Bus.on("airborne", function()
	missedGlide = true -- until they glide
	jumped = true
end)
Bus.on("skidBoost", function()
	learn("skid")
	if not skidKnown() then
		saveRemote:FireServer(HttpService:JSONEncode({ skidKnown = true }))
	end
end)
Bus.on("trickLanded", function()
	learn("trick")
	if not trickKnown() then
		saveRemote:FireServer(HttpService:JSONEncode({ trickKnown = true }))
	end
end)
Bus.on("maskUsed", function()
	learn("mask")
	saveMask()
end)
Bus.on("laneBoost", function()
	learn("gap")
end)
Bus.on("gadgetUsed", function()
	learn("gadget")
end)
Bus.on("finished", function()
	racing = false
	if not tutorialDone() then
		saveRemote:FireServer(HttpService:JSONEncode({ tutorialDone = true }))
	end
end)

local since = 0
RunService.Heartbeat:Connect(function(dt)
	if not racing then
		return
	end
	raceTime += dt
	airTime = State.grounded and 0 or airTime + dt
	steered += math.abs(InputState.shownSteer) * dt
	if steered > 1 and not finished.steer then
		learn("steer")
	end
	if airTime > 0.1 and InputState.shownGlide and not finished.glide then
		learn("glide")
	end
	since += dt
	if since < LOOK_EVERY then
		return
	end
	since = 0
	if current and not Director.has("tip") then
		current = nil -- it was dropped while it waited
	end
	if not current and calm() then
		if State.maskReady and not finished.mask and not maskKnown() then
			offer("mask", Prompts.get("mask"))
		elseif not tutorialDone() then
			choose()
		elseif not finished.skid and not skidKnown() and raceTime > 5 and math.abs(InputState.shownSteer) > 0.5 then
			offer("skid", Prompts.get("skid"))
		elseif not finished.trick and not trickKnown() and (jumped or cannonAhead()) then
			offer("trick", Prompts.get("trick"))
		end
	end
end)

local wasDone = tutorialDone()
player:GetAttributeChangedSignal("SettingsJson"):Connect(function()
	local done = tutorialDone()
	if wasDone and not done then
		table.clear(finished) -- "Replay tutorial"
		table.clear(read)
		steered = 0
	end
	wasDone = done
end)
