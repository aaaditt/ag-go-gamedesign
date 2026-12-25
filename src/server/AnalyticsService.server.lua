--!strict
-- What players do, in numbers (docs/19 section 10). Where do newcomers stop, what are coins
-- earned with and spent on, are the masks used, how long is a visit. The counts come from
-- the saved profile, so coming back another day carries on where it stopped.
--
-- Roblox takes these only from published games, and only 120 + 20 a player in a minute for
-- the whole game. So nothing is sent for each mask use: a race sends its total.
-- To watch them in Studio, set the workspace attribute ShowAnalytics to true.

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Challenges = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Challenges"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local milestoneBus = ServerStorage:WaitForChild("MilestoneBus") :: BindableEvent

local function show(...: any)
	if RunService:IsStudio() and workspace:GetAttribute("ShowAnalytics") then
		print("[Analytics]", ...)
	end
end

local KEYS = { Enum.AnalyticsCustomFieldKeys.CustomField01.Name, Enum.AnalyticsCustomFieldKeys.CustomField02.Name, Enum.AnalyticsCustomFieldKeys.CustomField03.Name }
local function event(player: Player, name: string, value: number, ...: string)
	show(player.Name, name, value, ...)
	local fields: { [string]: string } = {}
	for i, words in { ... } do
		fields[KEYS[i]] = words
	end
	pcall(function()
		AnalyticsService:LogCustomEvent(player, name, value, fields)
	end)
end

-- ============ funnels ============
local function step(player: Player, number: number, name: string)
	show(player.Name, "Onboarding", number, name)
	pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, number, name)
	end)
end
-- The masks have a funnel of their own. A step logged in a funnel also ticks every earlier
-- one, so a mask as step 6 above would have made everybody a buyer (step 5).
local function maskStep(player: Player, number: number, name: string)
	show(player.Name, "Masks", number, name)
	pcall(function()
		AnalyticsService:LogFunnelStepEvent(player, "Masks", "once", number, name) -- always the same session: Roblox counts a step once per player
	end)
end

-- ============ coins ============
local COINS = "Coins"
local TYPES = Enum.AnalyticsEconomyTransactionType
local TIMED = { gift = true, visit = true, daily = true, day = true, timedreward = true }
local BOUGHT = { iap = true, purchase = true } -- CoinsBoughtBus tells of these
local function coins(player: Player, flow: Enum.AnalyticsEconomyFlowType, amount: number, kind: string, sku: string)
	local balance = math.max((player:GetAttribute("Coins") :: number?) or 0, 0)
	show(player.Name, flow.Name, amount, "of", balance, kind, sku)
	pcall(function()
		AnalyticsService:LogEconomyEvent(player, flow, COINS, amount, balance, kind, sku)
	end)
end

task.spawn(function() -- DataService makes it
	local economyBus = ServerStorage:WaitForChild("EconomyBus") :: BindableEvent
	economyBus.Event:Connect(function(player: Player, flow: string, amount: number, why: string, sku: string?)
		local reason = tostring(why):lower()
		if amount <= 0 or BOUGHT[reason] then
			return
		end
		local spent = flow == "sink"
		local kind = spent and TYPES.Shop or TIMED[reason] and TYPES.TimedReward or TYPES.Gameplay
		task.defer(coins, player, spent and Enum.AnalyticsEconomyFlowType.Sink or Enum.AnalyticsEconomyFlowType.Source, amount, kind.Name, sku or why) -- after the new balance is out
	end)
end)

-- what paid coins turn into (Robux income is on Roblox's own dashboard)
local coinsBoughtBus = ServerStorage:WaitForChild("CoinsBoughtBus") :: BindableEvent
coinsBoughtBus.Event:Connect(function(player: Player, amount: number, pack: string)
	coins(player, Enum.AnalyticsEconomyFlowType.Source, amount, TYPES.IAP.Name, pack)
end)

-- ============ races ============
type Race = { mode: string, course: string, mask: string, uses: number, seconds: number, finished: boolean }
local races: { [Player]: Race } = {} -- the one being driven, or just over

RaceState.onLaunch(function(player)
	local run = RaceState.get(player)
	local def = run and Challenges.byId[run.challengeId]
	if def then
		races[player] = { mode = def.mode, course = def.trackId, mask = (player:GetAttribute("MaskId") :: string?) or "", uses = 0, seconds = 0, finished = false }
	end
end)

RaceState.onFinish(function(player)
	local race = races[player]
	if not race then
		return
	end
	race.seconds = RaceState.elapsed(player)
	task.delay(1, function() -- by then DataService has decided whether it counts
		event(player, "RaceEnd", race.seconds, race.mode, race.course, race.finished and "finish" or "fail")
		if race.finished and race.mask ~= "" then
			event(player, "MaskRace", race.uses, race.mask, race.mode, race.course)
		end
	end)
end)

task.spawn(function()
	local maskJobBus = ServerStorage:WaitForChild("MaskJobBus") :: BindableEvent
	local used: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	maskJobBus.Event:Connect(function(player: Player)
		local race = races[player]
		if race then
			race.uses += 1
		end
		if not used[player] then
			used[player] = true
			maskStep(player, 3, "First mask used")
		end
	end)
end)

-- ============ milestones ============
local finishes: { [Player]: number } = {}

milestoneBus.Event:Connect(function(player: Player, kind: string, value: any)
	if kind == "visit" then
		step(player, 1, "First visit")
	elseif kind == "launch" and value == 1 then
		step(player, 2, "First launch")
	elseif kind == "finish" then
		finishes[player] = value
		if races[player] then
			races[player].finished = true
		end
		if value == 1 then
			step(player, 3, "First finish")
			maskStep(player, 1, "First finish")
		end
	elseif kind == "secondRace" then
		step(player, 4, "Second race")
	elseif kind == "purchase" then -- only a player's first one counts; Roblox ignores repeats
		step(player, 5, "First purchase")
	elseif kind == "mask" then
		event(player, "MaskUnlocked", (player:GetAttribute("Rank") :: number?) or 1, tostring(value))
		maskStep(player, 2, "First mask")
	elseif kind == "gift" then
		event(player, "GiftClaimed", tonumber(value) or 1)
	elseif kind == "week" then
		event(player, "WeekGoals", tonumber(value) or 1)
	end
end)

-- ============ the shop, once a visit ============
local shopSeenRemote = Instance.new("RemoteEvent")
shopSeenRemote.Name = "ShopSeen"
shopSeenRemote.Parent = ReplicatedStorage:WaitForChild("Remotes")
local sawShop: { [Player]: boolean } = {}
shopSeenRemote.OnServerEvent:Connect(function(player)
	if not sawShop[player] then
		sawShop[player] = true
		event(player, "ShopOpened", (player:GetAttribute("Finishes") :: number?) or finishes[player] or 0)
	end
end)

-- ============ how long a visit was ============
-- PlayMinutes is the day's total and starts again at midnight, so only its steps up count.
local minutes: { [Player]: number } = {}
local function follow(player: Player)
	local last = player:GetAttribute("PlayMinutes") :: number?
	player:GetAttributeChangedSignal("PlayMinutes"):Connect(function()
		local now = player:GetAttribute("PlayMinutes") :: number?
		if last and now then
			minutes[player] = (minutes[player] or 0) + (now >= last and now - last or now)
		end
		last = now
	end)
end
Players.PlayerAdded:Connect(follow)
for _, p in Players:GetPlayers() do
	follow(p)
end

Players.PlayerRemoving:Connect(function(player)
	if player:GetAttribute("PlayMinutes") ~= nil then -- else their save never came
		local visit = (player:GetAttribute("DaysVisited") :: number?) or 1
		event(player, "VisitLength", minutes[player] or 0, visit <= 1 and "1" or visit == 2 and "2" or visit <= 7 and "3-7" or "8+")
	end
	races[player], finishes[player], sawShop[player], minutes[player] = nil, nil, nil, nil
end)
