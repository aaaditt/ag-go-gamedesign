--!strict
-- The stunt score: a running tally for one race, said a line at a time through the
-- Director. RaceFlow sends the total with the finish and the results card shows it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Director = require(Shared:WaitForChild("Director"))
local K = require(Shared:WaitForChild("UIKit"))
local State = require(Shared:WaitForChild("DriveState"))

local LONG_AIR = 1.3 -- seconds
local SHORTCUT = 0.8 -- seconds on one before it counts
local NAMES: { [string]: string } = { rollLeft = "Barrel roll", rollRight = "Barrel roll", front = "Front flip", back = "Back flip" }

local racing = false
local air, tricked = 0, false
local onShortcut, offShortcut, paidShortcut = 0, 0, false
local lastTrick = ""
local lastPos: Vector3? = nil

-- `loud`: worth the big ribbon; the rest is a small line that gives way to anything else
local function score(points: number, text: string, loud: boolean?)
	if not racing then
		return
	end
	State.style += points
	Director.say({
		kind = loud and "callout" or "style",
		key = loud and "stunt" or "style",
		text = ("%s  +%d"):format(text, points),
		color = loud and K.BRASS or K.SAND,
		low = true,
	})
end

Bus.on("launch", function()
	racing = true
	State.style, State.onFork = 0, false
	air, tricked, lastPos = 0, false, nil
	onShortcut, offShortcut, paidShortcut = 0, 0, false
end)
Bus.on("reset", function()
	racing = false
end)
Bus.on("finished", function()
	racing = false
end)

Bus.on("trick", function(name: string)
	lastTrick = name
	tricked = true
end)
Bus.on("trickLanded", function(count: number)
	-- each one in the same flight is worth more than the last: 50, 150, 300
	local text = count == 1 and (NAMES[lastTrick] or "Trick") .. "!" or ("%d tricks!"):format(count)
	score(25 * count * (count + 1), text, true)
end)
Bus.on("trickBailed", function()
	if racing then
		Director.say({ kind = "callout", key = "stunt", text = "Landed mid-trick!", color = K.SAND, low = true })
	end
end)
Bus.on("loopDone", function()
	score(100, "Loop!", true)
end)
Bus.on("skidBoost", function(stage: number)
	if stage >= 2 then
		score(stage == 3 and 80 or 40, "Big skid")
	end
end)
Bus.on("smash", function(boosting: boolean)
	if boosting then
		score(30, "Smashed through")
	end
end)
Bus.on("nearMiss", function()
	score(30, "Near miss")
end)

RunService.Heartbeat:Connect(function(dt)
	local chassis = State.chassis
	if not (racing and chassis and State.phase == "rolling") then
		return
	end
	local pos = chassis.Position
	if lastPos and (pos - lastPos).Magnitude > 40 then
		air, tricked = -math.huge, false -- put back on the road: that fall was no jump
	end
	lastPos = pos

	if not State.grounded then
		air += dt
	elseif air ~= 0 then
		if air > LONG_AIR and not tricked then
			score(50, "Big air!", true)
		elseif air > LONG_AIR then
			State.style += 50 -- the trick has the words
		end
		air, tricked = 0, false
	end

	if State.onFork then
		onShortcut += dt
		offShortcut = 0
		if onShortcut > SHORTCUT and not paidShortcut then
			paidShortcut = true
			score(80, "Shortcut!", true)
		end
	else
		offShortcut += dt
		if offShortcut > 2 then -- not just a hop over its edge
			onShortcut, paidShortcut = 0, false
		end
	end
end)
