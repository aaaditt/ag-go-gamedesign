--!strict
-- Player profiles (DataStore): coins, parts, three rig cards, gadget, paint,
-- stars. Publishes everything the client shows as attributes, and validates
-- finishes before paying out.
--
-- Saves: store "WorksProfiles_v1", key "p_<UserId>" (deletion-request template
-- "p_{UserId}"). One server at a time holds a save, through a lock in the key's metadata.
-- A save that couldn't be read, or that another server has taken over, is never written.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")

local KartParts = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("KartParts"))
local Challenges = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Challenges"))
local Ranks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ranks"))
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

-- milestone signals (BadgeService, AnalyticsService and Showroom listen)
local milestoneBus = Instance.new("BindableEvent")
milestoneBus.Name = "MilestoneBus"
milestoneBus.Parent = ServerStorage

-- a finish the server believes: (player, challengeId, seconds, seconds without penalties).
-- WeeklyService and GhostService listen.
local acceptedFinishBus = Instance.new("BindableEvent")
acceptedFinishBus.Name = "AcceptedFinishBus"
acceptedFinishBus.Parent = ServerStorage

-- MonetizationService asks for paid coins here; the answer is "granted AND saved"
local grantPurchaseFn = Instance.new("BindableFunction")
grantPurchaseFn.Name = "GrantPurchase"
grantPurchaseFn.Parent = ServerStorage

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
	xp: number, -- all of it; Ranks works out the rank
	milestones: number, -- medal milestones already paid
	launches: number,
	finishes: number,
	raced2: boolean, -- has started another race after finishing one
	receipts: { string }, -- the last purchases granted, so none is granted twice
	dailyStreak: number, -- days visited; a missed day takes nothing away
	lastDailyDay: number,
	bestStyle: { [string]: number }, -- by course
	lastCourse: string, -- where RACE takes them next time
	duos: { [string]: number }, -- group races finished with a friend, by their user id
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
		xp = 0,
		milestones = 0,
		launches = 0,
		finishes = 0,
		raced2 = false,
		receipts = {},
		dailyStreak = 0,
		lastDailyDay = 0,
		bestStyle = {},
		lastCourse = "",
		duos = {},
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

-- the most group races finished with any one friend
local function duoRaces(p: Profile): number
	local most = 0
	for _, n in p.duos do
		most = math.max(most, n)
	end
	return most
end

local function paintOwned(player: Player, p: Profile, id: string): boolean
	for _, starter in Rivals.STARTER_PAINTS do
		if starter.id == id then
			return true
		end
	end
	local prize = Rivals.prizeById[id]
	if prize then
		local _, medals = Challenges.medalsFrom(p.bestTimes)
		return Rivals.prizeWon(prize, p.dailyStreak, medals, duoRaces(p)) or player:GetAttribute("AdminUnlockAll") == true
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
	player:SetAttribute("DaysVisited", p.dailyStreak)
	player:SetAttribute("DuoRaces", duoRaces(p))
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
	local rank, into, need = Ranks.at(p.xp)
	player:SetAttribute("Rank", rank)
	player:SetAttribute("RankTitle", Ranks.title(rank))
	player:SetAttribute("RankXp", into)
	player:SetAttribute("RankNeed", need)
	local medals, medalTotal = Challenges.medalsFrom(p.bestTimes)
	player:SetAttribute("MedalsJson", HttpService:JSONEncode(medals))
	player:SetAttribute("MedalTotal", medalTotal)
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
local SESSION = HttpService:GenerateGUID(false) -- this server's name on a lock
local LOCK_STALE = 600 -- seconds; a server that is alive refreshes its lock every few minutes
local LOCK_WAIT = 4 -- seconds between looks at a save another server still holds...
local LOCK_LOOKS = 6 -- ...and how often to look before taking it over (that server crashed)
local READ_TRIES = RunService:IsStudio() and 1 or 5 -- Studio without API access never gets better
local AUTOSAVE = 180

local here: { [Player]: boolean } = {} -- from joining to leaving
local canSave: { [Player]: boolean } = {}
local busy: { [number]: boolean } = {} -- one request at a time per save, so none overtakes another
local closing: { [number]: boolean } = {} -- the last write of a visit is still to come
local closings = 0

local function tell(player: Player, text: string)
	task.delay(5, function() -- after the loading screen
		local ui = remotes:FindFirstChild("LobbyUi") :: RemoteEvent?
		if ui and player.Parent then
			ui:FireClient(player, { action = "toast", text = text })
		end
	end)
end

local function lockOf(info: DataStoreKeyInfo?): { [string]: any }
	return info and info:GetMetadata() or {}
end

-- Reads a save and puts our lock on it in one step. Returns whether that worked, and what
-- was saved (nil for somebody new).
local function openSave(player: Player): (boolean, any)
	local userId = player.UserId
	while busy[userId] or closing[userId] do -- rejoined the same server: let the old visit finish
		task.wait(0.1)
	end
	busy[userId] = true
	local failures, looks = 0, 0
	local opened, saved = false, nil
	while here[player] and not opened and failures < READ_TRIES do
		local ok, err = pcall(function()
			(store :: any):UpdateAsync("p_" .. userId, function(old: any, info: DataStoreKeyInfo?)
				opened, saved = false, old -- this can run more than once
				local lock = lockOf(info)
				local held = lock.lock ~= nil and lock.lock ~= SESSION and os.time() - (lock.at or 0) < LOCK_STALE
				if not here[player] or (held and looks < LOCK_LOOKS) then
					return nil -- changes nothing
				end
				opened = true
				return old or defaultProfile(), { userId }, { lock = SESSION, at = os.time() }
			end)
		end)
		if not ok then
			opened = false
			failures += 1
			warn(("[DataService] Could not read %s's save: %s"):format(player.Name, tostring(err)))
			if failures < READ_TRIES then
				task.wait(2 ^ failures + math.random())
			end
		elseif not opened then
			looks += 1
			task.wait(LOCK_WAIT)
		end
	end
	busy[userId] = nil
	return opened, saved
end

-- Writes a save if the lock on it is still ours. `last` gives the lock back.
local function writeSave(player: Player, p: Profile, last: boolean): boolean
	local userId = player.UserId
	while busy[userId] do
		task.wait(0.1)
	end
	if not last and profiles[player] ~= p then
		return false -- the visit ended while we waited; its last write covers this one
	end
	busy[userId] = true
	local saved, lost = false, false
	local tries = last and 4 or 2
	for try = 1, tries do
		local ok, err = pcall(function()
			(store :: any):UpdateAsync("p_" .. userId, function(_: any, info: DataStoreKeyInfo?)
				lost = lockOf(info).lock ~= SESSION
				if lost then
					return nil
				end
				return p, { userId }, last and {} or { lock = SESSION, at = os.time() }
			end)
		end)
		if ok then
			saved = not lost
			break
		end
		warn(("[DataService] Save failed for %s: %s"):format(player.Name, tostring(err)))
		if try < tries then
			task.wait(2 ^ (try - 1) + math.random())
		end
	end
	busy[userId] = nil
	if lost and canSave[player] then
		canSave[player] = nil
		warn(("[DataService] %s's save now belongs to another server; not writing it from here"):format(player.Name))
		tell(player, "Your save is open somewhere else. Rejoin to keep your progress.")
	end
	return saved
end

local function save(player: Player): boolean
	local p = profiles[player]
	return p ~= nil and canSave[player] == true and writeSave(player, p, false)
end

local function closeSave(player: Player, p: Profile)
	closing[player.UserId] = true
	closings += 1
	writeSave(player, p, true)
	closings -= 1
	closing[player.UserId] = nil
end

local function leave(player: Player)
	local p, safe = profiles[player], canSave[player]
	here[player], profiles[player], canSave[player] = nil, nil, nil
	if p and safe then
		closeSave(player, p)
	end
end

-- what was saved, over the defaults: anything missing or of the wrong type stays default
local function profileFrom(saved: any): Profile
	local profile = defaultProfile()
	for k, v in saved or {} do
		local default = (profile :: any)[k]
		if default == nil or typeof(default) == typeof(v) then
			(profile :: any)[k] = v
		end
	end
	for k, v in defaultProfile().settings do
		if profile.settings[k] == nil then
			profile.settings[k] = v
		end
	end
	if saved and saved.xp == nil then -- from before ranks: start from the events already cleared
		profile.xp = Ranks.fromStars(profile.stars)
		if next(profile.bestTimes) then -- not a newcomer: keep them out of the first-visit funnel
			profile.launches, profile.finishes, profile.raced2 = 1, 1, true
		end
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
	return profile
end

local function load(player: Player)
	if here[player] then
		return
	end
	here[player] = true
	local opened, saved = false, nil
	if store then
		opened, saved = openSave(player)
	end
	local profile = profileFrom(saved)
	if not here[player] then -- left while it was loading
		if opened then
			closeSave(player, profile)
		end
		return
	end
	if store and not opened then
		tell(player, "Your save couldn't be loaded, so this visit won't be kept. Try rejoining.")
	end
	profiles[player] = profile
	canSave[player] = opened or nil
	publish(player)
	publishJobs(player, profile)
	local last = profile.lastCourse
	if Tracks.byId[last] and Tracks.openTo(last, totalStars(profile)) and not RaceState.currentHeat(player) then
		player:SetAttribute("CourseId", last) -- carry on where they stopped
	end
	if not saved and (opened or not store) then
		milestoneBus:Fire(player, "visit")
	end

	-- daily welcome: grows with the days you have visited, in a row or not
	local today = Jobs.today()
	if today > profile.lastDailyDay then
		profile.dailyStreak += 1
		profile.lastDailyDay = today
		local bonus = 100 + 25 * math.min(profile.dailyStreak, 7)
		profile.coins += bonus
		publish(player)
		task.delay(6, function()
			if player.Parent then
				rewardFxRemote:FireClient(player, { coins = bonus, stars = 0, daily = profile.dailyStreak, tomorrow = 100 + 25 * math.min(profile.dailyStreak + 1, 7) })
			end
		end)
	end

	-- Autosave, so a server crash costs minutes rather than a session. It also keeps the
	-- lock fresh. The random start spreads the requests out.
	task.wait(AUTOSAVE * (0.3 + 0.7 * math.random()))
	while profiles[player] == profile do
		save(player)
		task.wait(AUTOSAVE)
	end
end

Players.PlayerAdded:Connect(load)
for _, pl in Players:GetPlayers() do
	task.spawn(load, pl)
end
Players.PlayerRemoving:Connect(leave)
game:BindToClose(function()
	for pl in table.clone(here) do -- also anyone still loading, so their lock is given back
		task.spawn(leave, pl)
	end
	local untilTime = os.clock() + 27 -- Roblox stops the server after 30
	while (closings > 0 or next(busy) ~= nil) and os.clock() < untilTime do
		task.wait(0.1)
	end
end)

-- new jobs at midnight, also for someone who is only looking at the list
task.spawn(function()
	while true do
		task.wait(30)
		for pl, p in table.clone(profiles) do
			if p.jobs.day ~= Jobs.today() then
				publishJobs(pl, p)
			end
		end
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
local ALLOWED_SETTINGS = { music = "number", sfx = "number", shake = "boolean", tutorialDone = "boolean", skidKnown = "boolean", trickKnown = "boolean", fancy = "boolean", ghost = "boolean" }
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

-- ============ purchases ============
-- True only once the coins are in a written save. Otherwise Roblox keeps the receipt and
-- asks again later; the receipt id in the profile stops a second grant.
grantPurchaseFn.OnInvoke = function(player: Player, coins: number, receiptId: string): boolean
	local untilTime = os.clock() + 60
	while here[player] and not profiles[player] and os.clock() < untilTime do
		task.wait(0.2) -- receipts can arrive before the save has loaded
	end
	local p = profiles[player]
	local practice = store == nil and RunService:IsStudio() -- nothing to save to; let it be tested
	if not p or not (canSave[player] or practice) then
		return false
	end
	if not table.find(p.receipts, receiptId) then
		p.coins += coins
		table.insert(p.receipts, receiptId)
		if #p.receipts > 100 then
			table.remove(p.receipts, 1)
		end
		publish(player)
		rewardFxRemote:FireClient(player, { coins = coins, stars = 0 })
	end
	return practice or save(player)
end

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
	local p = profiles[player]
	if p then
		p.launches += 1
		milestoneBus:Fire(player, "launch", p.launches)
		if p.finishes > 0 and not p.raced2 then -- came back for more after a finished run
			p.raced2 = true
			milestoneBus:Fire(player, "secondRace")
		end
	end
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
		return math.max(Challenges.medalFor(def, t), 1) -- one goal to read, not two
	elseif mode == "CogRush" then
		local spare = cogs - (def.cogTarget or 0)
		return spare >= 6 and 3 or spare >= 3 and 2 or 1
	end
	return 1
end

local function hasLoop(trackId: string): boolean
	for _, s in Tracks.byId[trackId].route.segments do
		if s.loop then
			return true
		end
	end
	return false
end

-- pays the medal milestones reached since last time
local function payMilestones(p: Profile, news: { string }): number
	local _, total = Challenges.medalsFrom(p.bestTimes)
	local paid = 0
	for i = p.milestones + 1, #Challenges.MILESTONES do
		local step = Challenges.MILESTONES[i]
		if total < step.medals then
			break
		end
		p.milestones = i
		paid += step.coins
		table.insert(news, ("%d medals collected: +%d coins."):format(step.medals, step.coins))
	end
	p.coins += paid
	return paid
end

-- Two friends home in the same group race: one more towards the Duo paint, for both. Each
-- pair counts once a race, when the second of them arrives.
local homeIn: { [any]: { Player } } = setmetatable({}, { __mode = "k" }) :: any -- by heat
local function countDuos(player: Player)
	local heat = RaceState.currentHeat(player)
	if not (heat and heat.isGroup) then
		return
	end
	local home = homeIn[heat] or {}
	homeIn[heat] = home
	if table.find(home, player) then
		return
	end
	local before = table.clone(home)
	table.insert(home, player)
	for _, mate in before do
		task.spawn(function()
			-- Studio's test players can't be friends, so there everyone is
			local ok, friends = true, RunService:IsStudio()
			if not friends then
				ok, friends = pcall(player.IsFriendsWithAsync, player, mate.UserId)
			end
			local a, b = profiles[player], profiles[mate]
			if not (ok and friends and a and b) then
				return
			end
			for _, pair in { { player, mate, a }, { mate, player, b } } do
				local who, other, p = pair[1] :: Player, pair[2] :: Player, pair[3] :: Profile
				local key = tostring(other.UserId)
				local n = p.duos[key] or 0
				if n < Rivals.DUO_RACES then
					local had = duoRaces(p) >= Rivals.DUO_RACES
					p.duos[key] = n + 1
					publish(who)
					if not had then
						tell(who, n + 1 >= Rivals.DUO_RACES and ("You and %s won the Duo paint! It's in the Workshop."):format(other.DisplayName)
							or ("Group races with %s: %d of %d for the Duo paint."):format(other.DisplayName, n + 1, Rivals.DUO_RACES))
					end
				end
			end
		end)
	end
end

-- Stunts happen on the player's machine, so their score is only a claim: held to what a run
-- this long could earn, and worth less than half a win.
local STYLE_RATE, STYLE_MOST = 45, 6000 -- points a second, and in one race
local STYLE_PER_COIN, STYLE_COINS = 10, 150
local function believedStyle(claim: any, seconds: number): number
	if type(claim) ~= "number" or claim ~= claim then
		return 0
	end
	return math.floor(math.clamp(claim, 0, math.min(seconds * STYLE_RATE, STYLE_MOST)))
end

-- The client only says "I'm done, and I think I made it". Time, place, cogs, gates and
-- whether the rig really got there all come from the server.
local TIME_GRACE = 1 -- seconds of network delay that must not turn a win into a loss
reportFinishRemote.OnServerEvent:Connect(function(player, success, styleClaim)
	local p = profiles[player]
	local run = RaceState.get(player)
	local def = run and Challenges.byId[run.challengeId]
	if not (p and run and run.racing and def) or typeof(success) ~= "boolean" then
		return
	end
	local driven = RaceState.elapsed(player)
	local timeTaken = driven
	local missed = def.mode == "GateRun" and math.max(run.gateCount - run.gatesPassed, 0) or 0
	timeTaken += missed * (def.gatePenalty or 0)
	local home = RaceState.atFinish(player)
	if not home then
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
	local firstClear = false
	local best = p.bestTimes[def.id] :: number?
	local tainted = player:GetAttribute("RunTainted") == true -- an admin skipped ahead: no records
	local medalBefore = Challenges.medalFor(def, p.bestTimes[def.id])
	local featured = workspace:GetAttribute("WeeklyCourse") == def.trackId

	if success then
		coins = 100
		if def.mode == "GrandRace" or def.mode == "Duel" or def.mode == "Showdown" then
			coins += place == 1 and 200 or place == 2 and 120 or place == 3 and 60 or 0
		end
		stars = starsFor(def, success, timeTaken, place, cogs)
		coins += stars * 50
		if (p.stars[def.id] or 0) == 0 and (stars > 0 or def.mode == "Showdown" and place == 1) then
			coins += 150 -- Goals.FIRST_CLEAR
			firstClear = true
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
		if not tainted and (not best or timeTaken < best) then
			p.bestTimes[def.id] = timeTaken
		end
		p.finishes += 1
		milestoneBus:Fire(player, "finish", p.finishes)
		if hasLoop(def.trackId) then
			milestoneBus:Fire(player, "loop")
		end
	else
		coins = 25 -- consolation
	end

	if featured then
		coins *= 2
	end
	if player:GetAttribute("VIPDoubleCoins") then
		coins = math.floor(coins * Config.vipCoinMultiplier)
	end
	if player:GetAttribute("FriendHere") then
		coins = math.floor(coins * Config.friendCoinMultiplier)
	end
	local style, styleRecord = 0, false
	if home and not tainted then
		countDuos(player)
		style = believedStyle(styleClaim, driven)
		coins += math.min(style // STYLE_PER_COIN, STYLE_COINS)
		if style > (p.bestStyle[def.trackId] or 0) then
			p.bestStyle[def.trackId] = style
			styleRecord = true
		end
	end
	p.coins += coins
	p.lastCourse = def.trackId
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

	-- medals: only this run can have earned a better one
	local medal = Challenges.medalFor(def, p.bestTimes[def.id])
	local medalCoins = payMilestones(p, jobNews)

	-- XP and ranks
	local xp = Ranks.eventXp(def, success, races and place or nil, stars, firstClear)
	local rankBefore = Ranks.at(p.xp)
	p.xp += xp
	local rank = Ranks.at(p.xp)
	local rankCoins = 0
	for reached = rankBefore + 1, rank do
		rankCoins += Ranks.reward(reached)
	end
	p.coins += rankCoins
	if rank > rankBefore then
		milestoneBus:Fire(player, "rank", rank)
	end
	publish(player)
	local starsNow = totalStars(p)
	local newGadget: string? = nil
	for _, g in Gadgets.list do
		if g.starsNeeded > starsBefore and g.starsNeeded <= starsNow then
			newGadget = g.id
		end
	end
	-- a newcomer hasn't found the Gadgets menu yet: put the first few straight on the rig
	local fitted = newGadget ~= nil and starsNow < 12
	if fitted then
		p.gadgetId = newGadget :: string
		publish(player)
	end
	local newWorld: number? = nil
	for i, w in Tracks.WORLDS do
		if w.stars > starsBefore and w.stars <= starsNow then
			newWorld = i
		end
	end
	rewardFxRemote:FireClient(player, {
		finish = true,
		id = def.id,
		success = success,
		time = timeTaken,
		best = p.bestTimes[def.id],
		missed = missed,
		coins = coins,
		stars = stars,
		gadget = newGadget,
		gadgetFitted = fitted,
		world = newWorld,
		paint = wonPaint,
		jobs = jobNews,
		order = races and Bots.standings(player) or nil,
		place = races and player:GetAttribute("RacePosition") or nil, -- names are not unique
		friend = player:GetAttribute("FriendHere") == true,
		weekly = featured,
		xp = xp,
		rankUp = rank > rankBefore and rank or nil,
		rankCoins = rankCoins,
		medal = medal > medalBefore and medal or nil, -- 1 bronze, 2 silver, 3 gold: newly won
		medalCoins = medalCoins,
		style = style,
		styleBest = p.bestStyle[def.trackId],
		styleRecord = styleRecord,
	})

	-- per-challenge best-time leaderboard (validated runs only, docs/13 W7.4);
	-- runs where an admin skipped ahead never post a time (docs/15 P16)
	if success and not tainted then
		acceptedFinishBus:Fire(player, def.id, timeTaken, driven)
		if best and timeTaken >= best then
			return -- the board already has a better one
		end
		task.spawn(function()
			local ms = math.floor(timeTaken * 1000)
			for try = 1, 4 do -- only a personal best is ever sent, so a lost one stays lost
				local ok = pcall(function()
					DataStoreService:GetOrderedDataStore("TT1_" .. def.id):UpdateAsync(tostring(player.UserId), function(old: number?)
						return (not old or ms < old) and ms or nil
					end)
				end)
				if ok then
					break
				end
				task.wait(4 ^ try)
			end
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
local reading: { [string]: boolean } = {}
local lastBoardRead: { [Player]: number } = {}
Players.PlayerRemoving:Connect(function(player)
	lastBoardRead[player] = nil
end)
leaderboardFn.OnServerInvoke = function(player, challengeId)
	if typeof(challengeId) ~= "string" or not Challenges.byId[challengeId] then
		return {}
	end
	local kept = boardCache[challengeId]
	if kept and os.clock() - kept.at < 60 then
		return kept.rows
	end
	if reading[challengeId] then -- somebody else is already asking
		local till = os.clock() + 8
		while reading[challengeId] and os.clock() < till do
			task.wait(0.1)
		end
		local now = boardCache[challengeId]
		return now and now.rows or {}
	end
	if os.clock() - (lastBoardRead[player] or -9) < 2 then -- one player can't use up the server's reads
		return kept and kept.rows or {}
	end
	lastBoardRead[player] = os.clock()
	local out = {}
	reading[challengeId] = true
	local ok = pcall(function()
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
	reading[challengeId] = nil
	if not ok then
		return kept and kept.rows or {}
	end
	boardCache[challengeId] = { at = os.clock(), rows = out }
	return out
end
