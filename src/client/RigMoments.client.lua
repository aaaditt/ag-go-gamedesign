--!strict
-- Tells the others in our heat what our rig just did. RigMotion draws it on their screens.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local RigMoments = require(Shared:WaitForChild("RigMoments"))
local State = require(Shared:WaitForChild("DriveState"))

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RigMoment") :: RemoteEvent
local may = RigMoments.limiter(1.1) -- a little under what the server allows

local function company(): boolean
	local heat = player:GetAttribute("HeatId")
	for _, other in Players:GetPlayers() do
		if other ~= player and heat ~= nil and other:GetAttribute("HeatId") == heat then
			return true
		end
	end
	return false
end
local function tell(name: string)
	if State.phase == "rolling" and company() and may() then
		remote:FireServer(name)
	end
end

Bus.on("trick", tell)
Bus.on("landed", function(impact: number)
	if impact > 60 then
		tell("slam")
	elseif impact > 30 then
		tell("land")
	end
end)
local function boost(stage: number)
	tell("boost" .. math.clamp(stage, 0, 3))
end
Bus.on("skidBoost", boost)
Bus.on("trickLanded", boost) -- paid by how many, like a skid stage
for _, event in { "boostPad", "powerBoost", "loopDone", "cannon" } do
	Bus.on(event, function()
		boost(0)
	end)
end
