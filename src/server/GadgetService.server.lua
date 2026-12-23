--!strict
-- Gadget charges + execution. Self gadgets bounce back to the owning client (it
-- drives its own rig); field gadgets go to Bots over BotEffectBus, which
-- knows where everyone is on the course.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Gadgets = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Gadgets"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local useRemote = Instance.new("RemoteEvent")
useRemote.Name = "UseGadget"
useRemote.Parent = remotes
local fxRemote = Instance.new("RemoteEvent")
fxRemote.Name = "GadgetFx"
fxRemote.Parent = remotes

local botEffectBus = Instance.new("BindableEvent")
botEffectBus.Name = "BotEffectBus"
botEffectBus.Parent = ServerStorage
-- ChallengeService fires this when a player grabs a crate
local chargeBus = Instance.new("BindableEvent")
chargeBus.Name = "GadgetChargeBus"
chargeBus.Parent = ServerStorage

local COOLDOWN = 0.6
local charges: { [Player]: number } = {}
local readyAt: { [Player]: number } = {}

local function gadgetOf(player: Player): Gadgets.GadgetDef
	return Gadgets.byId[(player:GetAttribute("GadgetId") :: string?) or ""] or Gadgets.byId[Gadgets.DEFAULT]
end

local function setCharges(player: Player, n: number)
	charges[player] = math.clamp(n, 0, Gadgets.MAX_CHARGES)
	player:SetAttribute("GadgetCharges", charges[player])
end

RaceState.onLaunch(function(player)
	setCharges(player, gadgetOf(player).charges)
end)

chargeBus.Event:Connect(function(player: Player)
	setCharges(player, (charges[player] or 0) + 1)
end)

useRemote.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if not RaceState.isRacing(player) or (charges[player] or 0) <= 0 or now < (readyAt[player] or 0) then
		return
	end
	readyAt[player] = now + COOLDOWN
	setCharges(player, charges[player] - 1)
	local jobBus = ServerStorage:FindFirstChild("GadgetJobBus") :: BindableEvent?
	if jobBus then
		jobBus:Fire(player)
	end

	local g = gadgetOf(player)
	if g.shieldDuration then
		player:SetAttribute("ShieldUntil", now + g.shieldDuration)
		fxRemote:FireClient(player, { action = "shield", duration = g.shieldDuration })
	end
	if g.boostCap then
		fxRemote:FireClient(player, { action = "boost", cap = g.boostCap, duration = g.boostDuration })
	end
	if g.kind == "field" then
		botEffectBus:Fire(player, g)
	end
	local heat = RaceState.currentHeat(player)
	for member in heat and heat.members or {} do
		fxRemote:FireClient(member, { action = "used", userId = player.UserId, gadgetId = g.id })
	end
end)

Players.PlayerRemoving:Connect(function(p)
	charges[p] = nil
	readyAt[p] = nil
end)
