--!strict
-- Player profiles (DataStore): coins, parts, three rig cards, gadget, paint,
-- stars. Publishes everything the client shows as attributes, and validates
-- finishes before paying out.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")

local KartParts = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("KartParts"))
local Challenges = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Challenges"))
local Jobs = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Jobs"))
local Bots = require(script.Parent:WaitForChild("Bots"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))
local Gadgets = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Gadgets"))
local Tracks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tracks"))
local Rivals = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rivals"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")

local function remote(name: string): RemoteEvent
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local selectCardRemote = remote("SelectCard")
local selectPaintRemote = remote("SelectPaint")
local selectGadgetRemote = remote("SelectGadget")

local buyPartRemote = Instance.new("RemoteEvent")
buyPartRemote.Name = "BuyPart"
buyPartRemote.Parent = remotes
local equipPartRemote = Instance.new("RemoteEvent")
equipPartRemote.Name = "EquipPart"
equipPartRemote.Parent = remotes
local upgradePartRemote = Instance.new("RemoteEvent")
upgradePartRemote.Name = "UpgradePart"
upgradePartRemote.Parent = remotes
local reportFinishRemote = Instance.new("RemoteEvent")
reportFinishRemote.Name = "ReportFinish"
reportFinishRemote.Parent = remotes
local rewardFxRemote = Instance.new("RemoteEvent")
rewardFxRemote.Name = "RewardFx"
rewardFxRemote.Parent = remotes

local saveSettingsRemote = Instance.new("RemoteEvent")
saveSettingsRemote.Name = "SaveSettings"
saveSettingsRemote.Parent = remotes

local leaderboardFn = Instance.new("RemoteFunction")
leaderboardFn.Name = "GetLeaderboard"
leaderboardFn.Parent = remotes

local rebuildKartBus = Instance.new("BindableEvent")
rebuildKartBus.Name = "RebuildKartBus"
rebuildKartBus.Parent = ServerStorage

-- docs/15 P9: milestone signals (BadgeService + AnalyticsService listen) and a
-- coin-grant inlet (MonetizationService fires it after a validated purchase).
local milestoneBus = Instance.new("BindableEvent")
milestoneBus.Name = "MilestoneBus"
milestoneBus.Parent = ServerStorage

local grantCoinsBus = Instance.new("BindableEvent")
grantCoinsBus.Name = "GrantCoinsBus"
grantCoinsBus.Parent = ServerStorage

-- admin/test coins from AdminService (docs/15 P16) — not logged as a purchase
local adminCoinsBus = Instance.new("BindableEvent")
adminCoinsBus.Name = "AdminCoinsBus"
adminCoinsBus.Parent = ServerStorage

local store = nil
pcall(function()
	store = DataStoreService:GetDataStore("WorksProfiles_v1")
end)

type Profile = {
	coins: number,
	ownedParts: { [string]: boolean },
	partLevels: { [string]: number },
	cards: { { loadout: { [string]: string }, paint: string } },
	activeCard: number,
	gadgetId: string,
	rivalWins: { [string]: number },
	rivalsBeaten: { [string]: boolean },
	stars: { [string]: number },
	bestTimes: { [string]: number },
	settings: { [string]: any },
	jobs: { day: number, have: { [string]: number }, courses: { [string]: boolean } },
}

local function defaultCards()
	local cards = {}
	for i = 1, KartParts.CARD_COUNT do
		local paint = Rivals.STARTER_PAINTS[(i - 1) % #Rivals.STARTER_PAINTS + 1].id
		table.insert(cards, { loadout = table.clone(KartParts.DEFAULT_LOADOUT), paint = paint })
	end
	return cards
end

local function defaultProfile(): Profile
	local owned = {}
	for _, id in KartParts.DEFAULT_LOADOUT do
		owned[id] = true
	end
	return {
		coins = 300,
		ownedParts = owned,
		partLevels = {},
		cards = defaultCards(),
		activeCard = 1,
		gadgetId = Gadgets.DEFAULT,
		rivalWins = {},
		rivalsBeaten = {},
		stars = {},
		bestTimes = {},
		settings = { music = 0.6, sfx = 0.8, shake = true, tutorialDone = false },
		jobs = { day = 0, have = {}, courses = {} },
	}
end

local profiles: { [Player]: Profile } = {}

-- ============ attribute publishing ============
local function totalStars(p: Profile): number
	local n = 0
	for _, stars in p.stars do
		n += stars
	end
	return n
end

local function paintOwned(player: Player, p: Profile, id: string): boolean
	for _, starter in Rivals.STARTER_PAINTS do
		if starter.id == id then
			return true
		end
	end
	return Rivals.byId[id] ~= nil and (p.rivalsBeaten[id] == true or player:GetAttribute("AdminUnlockAll") == true)
end

local function publish(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	local card = p.cards[p.activeCard]
	local stats = KartParts.computeStats(card.loadout, p.partLevels)
	local owned = {}
	for id in p.ownedParts do
		owned[id] = p.partLevels[id] or 1
	end
	player:SetAttribute("Coins", p.coins)
	player:SetAttribute("Rating", stats.rating)
	player:SetAttribute("StatTopSpeed", stats.topSpeed)
	player:SetAttribute("StatAccel", stats.accel)
	player:SetAttribute("StatHandling", stats.handling)
	player:SetAttribute("StatDrift", stats.drift)
	player:SetAttribute("StatAir", stats.air)
	player:SetAttribute("StatTough", stats.tough)
	player:SetAttribute("OwnedJson", HttpService:JSONEncode(owned))
	player:SetAttribute("CardsJson", HttpService:JSONEncode(p.cards))
	player:SetAttribute("ActiveCard", p.activeCard)
	player:SetAttribute("GadgetId", p.gadgetId)
	player:SetAttribute("RivalWinsJson", HttpService:JSONEncode(p.rivalWins))
	player:SetAttribute("StarsJson", HttpService:JSONEncode(p.stars))
	player:SetAttribute("BestTimesJson", HttpService:JSONEncode(p.bestTimes))
	player:SetAttribute("TotalStars", totalStars(p))
	player:SetAttribute("SettingsJson", HttpService:JSONEncode(p.settings))
end

-- ============ daily jobs ============
local function publishJobs(player: Player, p: Profile)
	local today = Jobs.today()
	if p.jobs.day ~= today then
		p.jobs = { day = today, have = {}, courses = {} }
	end
	local rows = {}
	for _, job in Jobs.forDay(today) do
		table.insert(rows, { text = job.text, goal = job.goal, coins = job.coins, have = math.min(p.jobs.have[job.id] or 0, job.goal) })
	end
	player:SetAttribute("JobsJson", HttpService:JSONEncode(rows))
end

-- counts towards today's jobs; returns what was finished, already paid
local function workOn(player: Player, p: Profile, done: { [string]: number }): { string }
	publishJobs(player, p) -- rolls over at midnight
	local finished, left = {}, 0
	for _, job in Jobs.forDay(p.jobs.day) do
		local before = p.jobs.have[job.id] or 0
		local after = math.min(before + (done[job.kind] or 0), job.goal)
		p.jobs.have[job.id] = after
		if after >= job.goal and before < job.goal then
			p.coins += job.coins
			table.insert(finished, ("Job done: %s, +%d coins."):format(job.text, job.coins))
		end
		left += after < job.goal and 1 or 0
	end
	if #finished > 0 and left == 0 then
		p.coins += Jobs.ALL_DONE
		table.insert(finished, ("All three jobs done: +%d more!"):format(Jobs.ALL_DONE))
	end
	publishJobs(player, p)
	return finished
end

-- ============ load/save ============
-- A failed READ must never be followed by a save, or a brief outage would wipe
-- the player's progress with defaults.
local readFailed: { [Player]: boolean } = {}

local function load(player: Player)
	local profile = defaultProfile()
	if store then
		local ok, err = pcall(function()
			local saved = (store :: any):GetAsync("p_" .. player.UserId)
			if saved then
				for k, v in saved do
					(profile :: any)[k] = v
				end
			end
		end)
		if not ok then
			readFailed[player] = true
			warn(("[DataService] Could not read %s's save; this session won't be saved (%s)"):format(player.Name, tostring(err)))
		end
	end
	if not player.Parent then
		return
	end
	-- repair anything the current catalog doesn't recognise
	for i = 1, KartParts.CARD_COUNT do
		local card = profile.cards[i] or { loadout = {}, paint = Rivals.DEFAULT_PAINT }
		card.loadout = KartParts.sanitize(card.loadout)
		profile.cards[i] = card
	end
	profile.activeCard = math.clamp(profile.activeCard, 1, KartParts.CARD_COUNT)
	if not Gadgets.byId[profile.gadgetId] then
		profile.gadgetId = Gadgets.DEFAULT
	end
	profiles[player] = profile
	publish(player)
	publishJobs(player, profile)

	-- daily login streak (docs/13 W5.8 lean): new UTC day = streak + coins
	local today = math.floor(os.time() / 86400)
	local last = (profile :: any).lastDailyDay or 0
	if today > last then
		local streak = ((profile :: any).dailyStreak or 0)
		streak = (today - last == 1) and streak + 1 or 1
		;(profile :: any).dailyStreak = streak
		;(profile :: any).lastDailyDay = today
		local bonus = 100 + 25 * math.min(streak, 7)
		profile.coins += bonus
		publish(player)
		task.delay(6, function()
			if player.Parent then
				rewardFxRemote:FireClient(player, { coins = bonus, stars = 0, daily = streak })
			end
		end)
	end
end

local function save(player: Player)
	local p = profiles[player]
	if not (p and store) or readFailed[player] then
		return
	end
	local ok, err = pcall(function()
		(store :: any):SetAsync("p_" .. player.UserId, p, { player.UserId })
	end)
	if not ok then
		warn(("[DataService] Save failed for %s: %s"):format(player.Name, tostring(err)))
	end
end

Players.PlayerAdded:Connect(load)
for _, pl in Players:GetPlayers() do
	if not profiles[pl] then
		load(pl)
	end
end
Players.PlayerRemoving:Connect(function(pl)
	save(pl)
	profiles[pl] = nil
	readFailed[pl] = nil
end)
-- autosave, so a server crash costs minutes rather than a session
task.spawn(function()
	while true do
		task.wait(180)
		for pl in table.clone(profiles) do
			save(pl)
		end
	end
end)
game:BindToClose(function()
	for pl in profiles do
		save(pl)
	end
end)

-- ============ garage ops ============
buyPartRemote.OnServerEvent:Connect(function(player, partId)
	local p = profiles[player]
	local part = typeof(partId) == "string" and KartParts.byId[partId]
	if not (p and part) or p.ownedParts[part.id] then
		return
	end
	if p.coins < part.cost then
		return
	end
	p.coins -= part.cost
	p.ownedParts[part.id] = true
	publish(player)
end)

equipPartRemote.OnServerEvent:Connect(function(player, slot, partId)
	local p = profiles[player]
	local part = typeof(partId) == "string" and KartParts.byId[partId]
	if not (p and part) or part.slot ~= slot or not p.ownedParts[part.id] then
		return
	end
	p.cards[p.activeCard].loadout[part.slot] = part.id
	publish(player)
	rebuildKartBus:Fire(player)
end)

upgradePartRemote.OnServerEvent:Connect(function(player, partId)
	local p = profiles[player]
	local part = typeof(partId) == "string" and KartParts.byId[partId]
	if not (p and part) or not p.ownedParts[part.id] then
		return
	end
	local level = p.partLevels[part.id] or 1
	if level >= KartParts.MAX_LEVEL then
		return
	end
	local cost = KartParts.upgradeCost(part, level)
	if p.coins < cost then
		return
	end
	p.coins -= cost
	p.partLevels[part.id] = level + 1
	publish(player)
end)

-- ============ cards, paint, gadget ============
selectCardRemote.OnServerEvent:Connect(function(player, index)
	local p = profiles[player]
	if not p or typeof(index) ~= "number" or not p.cards[index] or index == p.activeCard then
		return
	end
	p.activeCard = index
	publish(player)
	rebuildKartBus:Fire(player)
end)

selectPaintRemote.OnServerEvent:Connect(function(player, id)
	local p = profiles[player]
	if not p or typeof(id) ~= "string" or not paintOwned(player, p, id) then
		return
	end
	p.cards[p.activeCard].paint = id
	publish(player)
	rebuildKartBus:Fire(player)
end)

selectGadgetRemote.OnServerEvent:Connect(function(player, id)
	local p = profiles[player]
	local g = typeof(id) == "string" and Gadgets.byId[id]
	if not (p and g) or RaceState.isRacing(player) then -- no swapping mid-race
		return
	end
	if totalStars(p) < g.starsNeeded and not player:GetAttribute("AdminUnlockAll") then
		return
	end
	p.gadgetId = g.id
	publish(player)
end)

-- ============ settings persistence (docs/15 P7) ============
local ALLOWED_SETTINGS = { music = "number", sfx = "number", shake = "boolean", tutorialDone = "boolean" }
saveSettingsRemote.OnServerEvent:Connect(function(player, json)
	local p = profiles[player]
	if not p or typeof(json) ~= "string" or #json > 500 then
		return
	end
	local ok, t = pcall(function()
		return HttpService:JSONDecode(json)
	end)
	if not ok or type(t) ~= "table" then
		return
	end
	for k, expected in ALLOWED_SETTINGS do
		local v = t[k]
		if typeof(v) == expected then
			if expected == "number" then
				v = math.clamp(v, 0, 1)
			end
			p.settings[k] = v
		end
	end
	publish(player)
end)

-- ============ coin grants from MonetizationService (docs/15 P9) ============
grantCoinsBus.Event:Connect(function(player: Player, coins: number)
	local p = profiles[player]
	if not p or typeof(coins) ~= "number" or coins <= 0 then
		return
	end
	p.coins += math.floor(coins)
	publish(player)
	save(player) -- purchases persist immediately
	if player.Parent then
		rewardFxRemote:FireClient(player, { coins = math.floor(coins), stars = 0 })
	end
end)

adminCoinsBus.Event:Connect(function(player: Player, coins: number)
	local p = profiles[player]
	if not p or typeof(coins) ~= "number" or coins <= 0 then
		return
	end
	p.coins += math.floor(coins)
	publish(player)
end)

-- ============ finish validation → rewards (docs/06 lean) ============
RaceState.onLaunch(function(player)
	player:SetAttribute("RunTainted", nil) -- a fresh run; admin skips re-taint it
end)

local function starsFor(def, success: boolean, t: number, place: number?, cogs: number): number
	if not success then
		return 0
	end
	local mode = def.mode
	if mode == "GrandRace" or mode == "Duel" then
		if place == 1 then
			return 3
		elseif place == 2 then
			return 2
		end
		return place == 3 and 1 or 0
	elseif mode == "BeatClock" or mode == "GateRun" then
		local limit = def.timeLimit or 60
		local margin = (limit - t) / limit
		return margin >= 0.3 and 3 or margin >= 0.15 and 2 or 1
	elseif mode == "CogRush" then
		local spare = cogs - (def.cogTarget or 0)
		return spare >= 6 and 3 or spare >= 3 and 2 or 1
	end
	return 1
end

-- The client only says "I'm done, and I think I made it". Time, place, cogs, gates and
-- whether the rig really got there all come from the server.
local TIME_GRACE = 1 -- seconds of network delay that must not turn a win into a loss
reportFinishRemote.OnServerEvent:Connect(function(player, success)
	local p = profiles[player]
	local run = RaceState.get(player)
	local def = run and Challenges.byId[run.challengeId]
	if not (p and run and run.racing and def) or typeof(success) ~= "boolean" then
		return
	end
	local timeTaken = RaceState.elapsed(player)
	local missed = def.mode == "GateRun" and math.max(run.gateCount - run.gatesPassed, 0) or 0
	timeTaken += missed * (def.gatePenalty or 0)
	if not RaceState.atFinish(player) then
		-- running out of time is the only honest way to end a race anywhere else
		if success or not def.timeLimit or timeTaken < def.timeLimit - 2 then
			return
		end
	elseif def.mode == "GateRun" and run.gatesPassed * 2 < run.gateCount then
		success = false -- driving past the gates isn't a Gate Run
	elseif def.timeLimit then
		success = success and timeTaken <= def.timeLimit + TIME_GRACE
	end
	RaceState.finish(player)

	if def.mode == "GrandRace" then
		milestoneBus:Fire(player, "race")
	end

	local place = player:GetAttribute("RacePosition") :: number?
	local coins = 0
	local stars = 0
	local cogs = (player:GetAttribute("CogCount") :: number?) or 0
	if def.mode == "CogRush" and cogs < (def.cogTarget or 0) then
		success = false -- the server's count decides, not the client's claim
	end
	local starsBefore = totalStars(p)
	local wonPaint: string? = nil

	if success then
		coins = 100
		if def.mode == "GrandRace" or def.mode == "Duel" or def.mode == "Showdown" then
			coins += place == 1 and 200 or place == 2 and 120 or place == 3 and 60 or 0
		end
		stars = starsFor(def, success, timeTaken, place, cogs)
		coins += stars * 50
		if (p.stars[def.id] or 0) == 0 and (stars > 0 or def.mode == "Showdown" and place == 1) then
			coins += 300 -- first clear
			milestoneBus:Fire(player, "clear")
		end
		if def.mode == "GrandRace" and place == 1 then
			milestoneBus:Fire(player, "win")
		end

		if def.mode == "Showdown" and def.rivalId then
			local wins = p.rivalWins[def.rivalId] or 0
			if place == 1 then
				wins += 1
				p.rivalWins[def.rivalId] = wins
				coins += 250
				if wins >= (def.winsNeeded or 2) and not p.rivalsBeaten[def.rivalId] then
					p.rivalsBeaten[def.rivalId] = true
					wonPaint = def.rivalId
					milestoneBus:Fire(player, "recruit", def.rivalId)
					local all = true
					for _, r in Rivals.list do
						all = all and p.rivalsBeaten[r.id] == true
					end
					if all then
						milestoneBus:Fire(player, "allRecruited")
					end
				end
			end
			stars = math.min(wins + (p.rivalsBeaten[def.rivalId] and 1 or 0), 3)
		end

		p.stars[def.id] = math.max(p.stars[def.id] or 0, stars)
		local best = p.bestTimes[def.id]
		if not best or timeTaken < best then
			p.bestTimes[def.id] = timeTaken
		end
	else
		coins = 25 -- consolation
	end

	if player:GetAttribute("VIPDoubleCoins") then
		coins = math.floor(coins * Config.vipCoinMultiplier)
	end
	if player:GetAttribute("FriendHere") then
		coins = math.floor(coins * Config.friendCoinMultiplier)
	end
	p.coins += coins
	local races = def.mode == "GrandRace" or def.mode == "Duel" or def.mode == "Showdown"
	local newCourse = success and not p.jobs.courses[def.trackId]
	local jobNews = workOn(player, p, {
		finish = success and 1 or 0,
		podium = success and races and (place or 9) <= 3 and 1 or 0,
		win = success and def.mode == "GrandRace" and place == 1 and 1 or 0,
		clock = success and def.mode == "BeatClock" and 1 or 0,
		cogs = def.mode == "CogRush" and cogs or 0,
		gates = run.gatesPassed,
		stars = stars,
		courses = newCourse and 1 or 0,
	})
	if newCourse then
		p.jobs.courses[def.trackId] = true
	end
	publish(player)
	local starsNow = totalStars(p)
	local newGadget: string? = nil
	for _, g in Gadgets.list do
		if g.starsNeeded > starsBefore and g.starsNeeded <= starsNow then
			newGadget = g.id
		end
	end
	local newWorld: number? = nil
	for i, w in Tracks.WORLDS do
		if w.stars > starsBefore and w.stars <= starsNow then
			newWorld = i
		end
	end
	rewardFxRemote:FireClient(player, { finish = true, success = success, time = timeTaken, missed = missed, coins = coins, stars = stars, gadget = newGadget, world = newWorld, paint = wonPaint, jobs = jobNews, order = races and Bots.standings(player) or nil, friend = player:GetAttribute("FriendHere") == true, best = p.bestTimes[def.id], id = def.id })

	-- per-challenge best-time leaderboard (validated runs only, docs/13 W7.4);
	-- runs where an admin skipped ahead never post a time (docs/15 P16)
	if success and not player:GetAttribute("RunTainted") then
		task.spawn(function()
			pcall(function()
				local board = DataStoreService:GetOrderedDataStore("TT1_" .. def.id)
				local ms = math.floor(timeTaken * 1000)
				local existing = board:GetAsync(tostring(player.UserId))
				if not existing or ms < existing then
					board:SetAsync(tostring(player.UserId), ms)
				end
			end)
		end)
	end
end)

-- a gadget counts towards the jobs when the server spends its charge
local gadgetJobBus = Instance.new("BindableEvent")
gadgetJobBus.Name = "GadgetJobBus"
gadgetJobBus.Parent = ServerStorage
gadgetJobBus.Event:Connect(function(player: Player)
	local p = profiles[player]
	if not p then
		return
	end
	local news = workOn(player, p, { gadget = 1 })
	if #news > 0 then
		publish(player)
		local ui = remotes:FindFirstChild("LobbyUi") :: RemoteEvent?
		if ui then
			ui:FireClient(player, { action = "toast", text = table.concat(news, " ") })
		end
	end
end)

-- top ten for the results screen, asked for again at most once a minute per event
local boardCache: { [string]: { at: number, rows: { any } } } = {}
leaderboardFn.OnServerInvoke = function(_, challengeId)
	if typeof(challengeId) ~= "string" or not Challenges.byId[challengeId] then
		return {}
	end
	local kept = boardCache[challengeId]
	if kept and os.clock() - kept.at < 60 then
		return kept.rows
	end
	local out = {}
	boardCache[challengeId] = { at = os.clock(), rows = out } -- fills in below
	pcall(function()
		local board = DataStoreService:GetOrderedDataStore("TT1_" .. challengeId)
		local page = board:GetSortedAsync(true, 10):GetCurrentPage()
		for rank, entry in page do
			local name = "???"
			pcall(function()
				name = Players:GetNameFromUserIdAsync(tonumber(entry.key) :: number)
			end)
			table.insert(out, { rank = rank, name = name, ms = entry.value })
		end
	end)
	return out
end
