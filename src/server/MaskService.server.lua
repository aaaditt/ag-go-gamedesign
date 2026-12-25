--!strict
-- Who used their mask. The ability itself runs on the racer's own machine, at once; here it
-- is only checked, counted and shown to everybody in the heat (docs/19, 3.6). A use that
-- fails a check is dropped without a word: an honest racer never sends one.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Masks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Masks"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local useRemote = Instance.new("RemoteEvent")
useRemote.Name = "UseMask"
useRemote.Parent = remotes
local fxRemote = Instance.new("RemoteEvent") -- { by = "p<UserId>", mask = id, seconds = n }
fxRemote.Name = "MaskFx"
fxRemote.Parent = remotes

local launchedAt: { [Player]: number } = {}
local usedAt: { [Player]: number } = {}

RaceState.onLaunch(function(player)
	launchedAt[player] = os.clock() -- a restart does not shorten the wait since the last use
end)
Players.PlayerRemoving:Connect(function(player)
	launchedAt[player], usedAt[player] = nil, nil
end)

local function wornBy(player: Player): Masks.MaskDef?
	local test = RunService:IsStudio() and player:GetAttribute("TestMask") -- see MaskController
	return type(test) == "string" and Masks.byId[test] or Masks.byId[(player:GetAttribute("MaskId") :: string?) or ""]
end

useRemote.OnServerEvent:Connect(function(player)
	local now = os.clock()
	local mask = wornBy(player)
	if
		not mask
		or not RaceState.isRacing(player)
		or now - (launchedAt[player] or now) < Masks.FIRST_USE - Masks.SERVER_SLACK
		or now - (usedAt[player] or -math.huge) < Masks.COOLDOWN - Masks.SERVER_SLACK
	then
		return
	end
	usedAt[player] = now
	local jobBus = ServerStorage:FindFirstChild("MaskJobBus") :: BindableEvent?
	if jobBus then
		jobBus:Fire(player)
	end
	local heat = RaceState.currentHeat(player)
	for member in heat and heat.members or {} do
		fxRemote:FireClient(member, { by = "p" .. player.UserId, mask = mask.id, seconds = mask.move.seconds })
	end
end)
