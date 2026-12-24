--!strict
-- Gadget charges + execution. Self gadgets bounce back to the owning client (it
-- drives its own rig); field gadgets go to Bots over BotEffectBus, which
-- knows where everyone is on the course.
--
-- GadgetFx messages. To the racer concerned: used, boost, shield, incoming, incomingOff,
-- stalled, shieldBlocked, hits. To everyone in the heat, only for show:
--   cast   { gadgetId, by, hits = { { who, t } }, seconds? }   t = seconds until it lands
--   struck { gadgetId, by, who, seconds, blocked }
-- Racers are named "p<UserId>" for players and "b<n>" for the n-th bot.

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
local DODGE = 1.6 -- covers a rival's warning, whenever in it the boost goes off
local charges: { [Player]: number } = {}
local readyAt: { [Player]: number } = {}

local function gadgetOf(player: Player): Gadgets.GadgetDef
	local found = player:GetAttribute("CrateGadget") :: string? -- out of a crate, until it's spent
	return Gadgets.byId[found or (player:GetAttribute("GadgetId") :: string?) or ""] or Gadgets.byId[Gadgets.DEFAULT]
end

-- What a crate holds depends on how you are doing: something to hold the lead with in front,
-- something to catch up with further back. Anyone may find what they haven't unlocked yet.
local FINDS = {
	{ "dome", "slick", "slick", "clapper", "kickvalve" },
	{ "kickvalve", "tether", "popper", "clapper", "coldsnap", "dome" },
	{ "overdrive", "tether", "arc", "popper", "coldsnap", "stopwatch" },
}
local function findFor(player: Player): Gadgets.GadgetDef
	local place = (player:GetAttribute("RacePosition") :: number?) or 1
	local pool = FINDS[place == 1 and 1 or place <= 4 and 2 or 3]
	local had = gadgetOf(player).id
	local id = pool[math.random(#pool)]
	while id == had do -- always something new
		id = pool[math.random(#pool)]
	end
	return Gadgets.byId[id]
end

local function setCharges(player: Player, n: number)
	charges[player] = math.clamp(n, 0, Gadgets.MAX_CHARGES)
	player:SetAttribute("GadgetCharges", charges[player])
end

RaceState.onLaunch(function(player)
	player:SetAttribute("CrateGadget", nil)
	setCharges(player, gadgetOf(player).charges)
end)

chargeBus.Event:Connect(function(player: Player)
	local found = findFor(player)
	player:SetAttribute("CrateGadget", found.id)
	setCharges(player, found.charges)
	fxRemote:FireClient(player, { action = "found", gadgetId = found.id })
end)

useRemote.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if not RaceState.isRacing(player) or (charges[player] or 0) <= 0 or now < (readyAt[player] or 0) then
		return
	end
	readyAt[player] = now + COOLDOWN
	local g = gadgetOf(player)
	setCharges(player, charges[player] - 1)
	if charges[player] == 0 then
		player:SetAttribute("CrateGadget", nil) -- back to their own, empty until the next crate
	end
	local jobBus = ServerStorage:FindFirstChild("GadgetJobBus") :: BindableEvent?
	if jobBus then
		jobBus:Fire(player)
	end

	if g.shieldDuration then
		player:SetAttribute("ShieldUntil", now + g.shieldDuration)
		fxRemote:FireClient(player, { action = "shield", duration = g.shieldDuration })
	end
	if g.boostCap then
		player:SetAttribute("DodgeUntil", now + DODGE) -- quick enough to slip out from under an attack
		fxRemote:FireClient(player, { action = "boost", cap = g.boostCap, duration = g.boostDuration })
	end
	fxRemote:FireClient(player, { action = "used", gadgetId = g.id })
	if g.kind == "field" then
		botEffectBus:Fire(player, g) -- Bots picks who is hit and shows it to the heat
		return
	end
	local heat = RaceState.currentHeat(player)
	for member in heat and heat.members or {} do
		fxRemote:FireClient(member, {
			action = "cast",
			gadgetId = g.id,
			by = "p" .. player.UserId,
			seconds = g.shieldDuration or g.boostDuration,
			hits = {},
		})
	end
end)

Players.PlayerRemoving:Connect(function(p)
	charges[p] = nil
	readyAt[p] = nil
end)
