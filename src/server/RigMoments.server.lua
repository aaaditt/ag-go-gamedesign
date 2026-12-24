--!strict
-- Passes a racer's tricks, landings and boosts on to the others in the same heat, for show.
-- A changed client can at worst make its own rig spin or flame a few times a second.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RigMoments = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RigMoments"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local remote = Instance.new("RemoteEvent")
remote.Name = "RigMoment"
remote.Parent = ReplicatedStorage:WaitForChild("Remotes")

local function tellOthers(player: Player, name: string)
	local heat = RaceState.currentHeat(player)
	for other in heat and heat.members or {} do
		if other ~= player then
			remote:FireClient(other, player, name)
		end
	end
end

local limiters: { [Player]: () -> boolean } = {}
remote.OnServerEvent:Connect(function(player: Player, name: any)
	if type(name) ~= "string" or not RigMoments.KNOWN[name] or not RaceState.isRacing(player) then
		return
	end
	local may = limiters[player]
	if not may then
		may = RigMoments.limiter(1)
		limiters[player] = may
	end
	if may() then
		tellOthers(player, name)
	end
end)
RaceState.onLaunch(function(player)
	tellOthers(player, "launch")
end)
Players.PlayerRemoving:Connect(function(player)
	limiters[player] = nil
end)
