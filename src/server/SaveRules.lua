--!strict
-- What a save holds, how an old or damaged one is made whole, and every rule that pays or
-- takes coins (docs/19, sections 4 to 7). It touches no Roblox service and never waits, so
-- a counter and the coins for it always change together, and tools/test_rewards.py can run
-- it without Studio. DataService loads, saves, checks requests and shows the result.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Challenges = require(Shared:WaitForChild("Challenges"))
local Extras = require(Shared:WaitForChild("Extras"))
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local Jobs = require(Shared:WaitForChild("Jobs"))
local KartParts = require(Shared:WaitForChild("KartParts"))
local Masks = require(Shared:WaitForChild("Masks"))
local Ranks = require(Shared:WaitForChild("Ranks"))
local Rewards = require(Shared:WaitForChild("Rewards"))
local Rivals = require(Shared:WaitForChild("Rivals"))

export type Profile = {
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
	jobs: { day: number, ids: { string }, have: { [string]: number }, courses: { [string]: boolean } }, -- `ids`: the day's three, chosen once
	xp: number, -- all of it; Ranks works out the rank
	milestones: number, -- medal milestones already paid
	launches: number,
	finishes: number, -- events finished
	form: number, -- how quick this racer is, 1 being a clean run; 0 until the first race (Pack.learn)
	raced2: boolean, -- has started another race after finishing one
	receipts: { string }, -- the last purchases granted, so none is granted twice
	dailyStreak: number, -- days visited; a missed day takes nothing away
	lastDailyDay: number,
	bestStyle: { [string]: number }, -- by course
	lastCourse: string, -- where RACE takes them next time
	duos: { [string]: number }, -- group races finished with a friend, by their user id
	mask: string, -- the one worn; "" until the first is unlocked
	finish: string, -- the mask finish worn
	finishesOwned: { [string]: boolean }, -- bought with coins or from the starter pack
	extrasOwned: { [string]: boolean }, -- toppers and trails bought, and the week's topper
	trail: string, -- the ones on the rig; "" for none
	topper: string,
	play: { day: number, minutes: number, taken: number }, -- the day's gifts
	week: { id: number, have: { [string]: number }, bonus: boolean },
	grants: { [string]: boolean }, -- one-time packs already given
}
-- coins that came or went. `why` is a name from Enum.AnalyticsEconomyTransactionType
export type Entry = { flow: "source" | "sink", amount: number, why: string, sku: string }
export type Ledger = { Entry }
export type Work = { jobs: { string }, week: { string }, goals: { number } } -- news lines; `goals`: how many were done, for each new one
export type NewDay = { visit: Rewards.Day?, gifts: number, week: { string }, goals: { number } }
export type Grant = { coins: number?, finish: string?, paint: string?, once: string? }

local SaveRules = {}

-- ============ a new save ============
local function defaultCard(i: number)
	local paint = Rivals.STARTER_PAINTS[(i - 1) % #Rivals.STARTER_PAINTS + 1].id
	return { loadout = table.clone(KartParts.DEFAULT_LOADOUT), paint = paint }
end

function SaveRules.default(): Profile
	local owned, cards = {}, {}
	for _, id in KartParts.DEFAULT_LOADOUT do
		owned[id] = true
	end
	for i = 1, KartParts.CARD_COUNT do
		cards[i] = defaultCard(i)
	end
	return {
		coins = 300,
		ownedParts = owned,
		partLevels = {},
		cards = cards,
		activeCard = 1,
		gadgetId = Gadgets.DEFAULT,
		rivalWins = {},
		rivalsBeaten = {},
		stars = {},
		bestTimes = {},
		settings = { music = 0.6, sfx = 0.8, shake = true, tutorialDone = false },
		jobs = { day = 0, ids = {}, have = {}, courses = {} },
		xp = 0,
		milestones = 0,
		launches = 0,
		finishes = 0,
		form = 0,
		raced2 = false,
		receipts = {},
		dailyStreak = 0,
		lastDailyDay = 0,
		bestStyle = {},
		lastCourse = "",
		duos = {},
		mask = "",
		finish = "plain",
		finishesOwned = {},
		extrasOwned = {},
		trail = "",
		topper = "",
		play = { day = 0, minutes = 0, taken = 0 },
		week = { id = 0, have = {}, bonus = false },
		grants = {},
	}
end

-- ============ what follows from a save ============
function SaveRules.totalStars(p: Profile): number
	local n = 0
	for _, stars in p.stars do
		n += stars
	end
	return n
end

-- the most group races finished with any one friend
function SaveRules.duoRaces(p: Profile): number
	local most = 0
	for _, n in p.duos do
		most = math.max(most, n)
	end
	return most
end

function SaveRules.paintEarned(p: Profile, id: string): boolean
	for _, starter in Rivals.STARTER_PAINTS do
		if starter.id == id then
			return true
		end
	end
	local prize = Rivals.prizeById[id]
	if prize then
		local _, medals = Challenges.medalsFrom(p.bestTimes)
		return Rivals.prizeWon(prize, p.dailyStreak, medals, SaveRules.duoRaces(p)) or (prize.pack ~= nil and p.grants[prize.pack] == true)
	end
	return Rivals.byId[id] ~= nil and p.rivalsBeaten[id] == true
end

function SaveRules.record(p: Profile): Masks.Record
	return { rank = (Ranks.at(p.xp)), stars = SaveRules.totalStars(p), finishes = p.finishes, days = p.dailyStreak, beaten = p.rivalsBeaten }
end

function SaveRules.unlockedMasks(p: Profile): { [string]: boolean }
	local out, record = {}, SaveRules.record(p)
	for _, m in Masks.list do
		if Masks.unlocked(m, record) then
			out[m.id] = true
		end
	end
	return out
end

-- unlocked now and not in `before`, in the order of the list
function SaveRules.newMasks(p: Profile, before: { [string]: boolean }): { string }
	local out, now = {}, SaveRules.unlockedMasks(p)
	for _, m in Masks.list do
		if now[m.id] and not before[m.id] then
			table.insert(out, m.id)
		end
	end
	return out
end

-- a bare face gets the first mask there is; says whether it did
function SaveRules.fitMask(p: Profile): boolean
	if p.mask == "" then
		local now = SaveRules.unlockedMasks(p)
		for _, m in Masks.list do
			if now[m.id] then
				p.mask = m.id
				return true
			end
		end
	end
	return false
end

function SaveRules.finishOwned(p: Profile, id: string, vip: boolean): boolean
	local f = Masks.finishById[id]
	return f ~= nil and Masks.finishOwned(f, (Ranks.at(p.xp)), p.dailyStreak, p.finishesOwned, vip)
end

function SaveRules.ownedFinishes(p: Profile, vip: boolean): { [string]: boolean }
	local out = {}
	for _, f in Masks.FINISHES do
		if SaveRules.finishOwned(p, f.id, vip) then
			out[f.id] = true
		end
	end
	return out
end

-- The VIP finish stays saved, but is only seen while the pass is known to be owned.
function SaveRules.finishShown(p: Profile, vip: boolean): string
	return SaveRules.finishOwned(p, p.finish, vip) and p.finish or "plain"
end

function SaveRules.extraOwned(p: Profile, id: string): boolean
	local e = Extras.byId[id]
	return e ~= nil and Extras.owned(e, (Ranks.at(p.xp)), p.extrasOwned)
end

function SaveRules.ownedExtras(p: Profile): { [string]: boolean }
	local out = {}
	for id in Extras.byId do
		if SaveRules.extraOwned(p, id) then
			out[id] = true
		end
	end
	return out
end

-- the names of what came with the ranks after `before`, up to `rank`
function SaveRules.rankExtras(before: number, rank: number): { string }
	local out = {}
	for _, e in Extras.TOPPERS do
		if e.rank and e.rank > before and e.rank <= rank then
			table.insert(out, e.name)
		end
	end
	return out
end

-- the first week bonus brings its topper; returns the name if it is new
local function weekExtra(p: Profile): string?
	for _, e in Extras.TOPPERS do
		if e.week and not p.extrasOwned[e.id] then
			p.extrasOwned[e.id] = true
			return e.name
		end
	end
	return nil
end

-- has raced on at least two courses, so a job about two courses makes sense
local function twoCourses(p: Profile): boolean
	local first: string? = nil
	for _, results in { p.stars, p.bestTimes } do
		for id in results do
			local def = Challenges.byId[id]
			if def then
				if first and first ~= def.trackId then
					return true
				end
				first = def.trackId
			end
		end
	end
	return false
end

local function pickJobs(p: Profile, day: number): { string }
	local ids = {}
	for _, job in Jobs.forDay(day, next(SaveRules.unlockedMasks(p)) ~= nil, twoCourses(p)) do
		table.insert(ids, job.id)
	end
	return ids
end

-- ============ reading a save ============
local function number(v: any, least: number): number?
	return type(v) == "number" and v == v and v >= least and v < math.huge and v or nil
end

-- Maps are copied entry by entry: one bad entry is dropped, the rest is kept. Ids this
-- version doesn't know are kept too, in case an older or newer server wrote them.
local function numbers(map: any): { [string]: number }
	local out = {}
	for k, v in type(map) == "table" and map or {} do
		if type(k) == "string" and number(v, 0) then
			out[k] = v
		end
	end
	return out
end

local function flags(map: any): { [string]: boolean }
	local out = {}
	for k, v in type(map) == "table" and map or {} do
		if type(k) == "string" and v == true then
			out[k] = true
		end
	end
	return out
end

local function fixJobs(p: Profile)
	local old = p.jobs :: any
	local day = number(old.day, 0) or 0
	local ids, seen = {}, {}
	for _, id in type(old.ids) == "table" and old.ids or {} do
		if type(id) == "string" and Jobs.byId[id] and not seen[id] then
			seen[id] = true
			table.insert(ids, id)
		end
	end
	p.jobs = { day = day, ids = ids, have = numbers(old.have), courses = flags(old.courses) }
	if day > 0 and #ids ~= Jobs.COUNT then
		if type(old.ids) ~= "table" or next(old.ids) == nil then
			p.jobs.ids = Jobs.before(day) -- begun before the three were saved: keep those three
		else
			p.jobs.ids = pickJobs(p, day)
		end
	end
end

-- What was saved, over the defaults: anything missing or of the wrong type stays default.
-- Errors on something that is no save at all; the caller must then never write over it.
function SaveRules.fromSaved(saved: any, today: number): Profile
	local p = SaveRules.default()
	if saved == nil then
		return p
	end
	assert(type(saved) == "table", "the save is not a table")
	for k, v in saved do
		local default = (p :: any)[k]
		if default == nil or type(default) == type(v) then
			(p :: any)[k] = v
		end
	end
	local new = SaveRules.default()
	for _, k in { "coins", "activeCard", "xp", "milestones", "launches", "finishes", "form", "dailyStreak", "lastDailyDay" } do
		(p :: any)[k] = number((p :: any)[k], 0) or (new :: any)[k]
	end
	for _, k in { "partLevels", "rivalWins", "stars", "bestTimes", "bestStyle", "duos" } do
		(p :: any)[k] = numbers((p :: any)[k])
	end
	for _, k in { "ownedParts", "rivalsBeaten", "finishesOwned", "extrasOwned", "grants" } do
		(p :: any)[k] = flags((p :: any)[k])
	end
	for id in new.ownedParts do
		p.ownedParts[id] = true -- the starter parts are everybody's
	end
	local receipts = {}
	for _, id in p.receipts do
		if type(id) == "string" then
			table.insert(receipts, id)
		end
	end
	p.receipts = receipts
	local settings = {}
	for k, v in p.settings do
		if type(k) == "string" and type(v) ~= "table" then -- a list mixed into the names could never be saved again
			settings[k] = v
		end
	end
	p.settings = settings
	for k, v in new.settings do
		if type(p.settings[k]) ~= type(v) then
			p.settings[k] = v
		end
	end

	if saved.xp == nil then -- from before ranks: start from the events already cleared
		p.xp = Ranks.fromStars(p.stars)
		if next(p.bestTimes) then -- not a newcomer: keep them out of the first-visit funnel
			p.launches, p.finishes, p.raced2 = 1, 1, true
		end
	end

	-- repair anything the current catalog doesn't recognise
	local cards = {}
	for i = 1, math.max(KartParts.CARD_COUNT, #p.cards) do
		local card = p.cards[i] :: any
		if type(card) == "table" then
			cards[i] = table.clone(card)
			cards[i].loadout = KartParts.sanitize(card.loadout)
			cards[i].paint = type(card.paint) == "string" and card.paint or Rivals.DEFAULT_PAINT
		else
			cards[i] = { loadout = KartParts.sanitize(nil), paint = Rivals.DEFAULT_PAINT }
		end
	end
	p.cards = cards
	p.activeCard = math.clamp(math.floor(p.activeCard), 1, KartParts.CARD_COUNT)
	if not Gadgets.byId[p.gadgetId] then
		p.gadgetId = Gadgets.DEFAULT
	end

	-- gifts and the week: whole or not at all
	local play, week = p.play :: any, p.week :: any
	if number(play.day, 0) and number(play.minutes, 0) and number(play.taken, 0) then
		p.play = { day = play.day, minutes = play.minutes, taken = math.min(play.taken, #Rewards.GIFTS) }
	else
		p.play = new.play
	end
	if number(week.id, 0) and type(week.have) == "table" and type(week.bonus) == "boolean" then
		p.week = { id = week.id, have = numbers(week.have), bonus = week.bonus }
	else
		p.week = new.week
	end
	fixJobs(p)

	-- A day still to come (Studio's day button, or a server whose clock ran ahead) would
	-- otherwise hold everything back until it arrives. One day ahead is only a clock.
	if p.lastDailyDay > today + 1 then
		p.lastDailyDay = today
	end
	if p.jobs.day > today + 1 then
		p.jobs = new.jobs
	end
	if p.play.day > today + 1 then
		p.play = new.play
	end
	if p.week.id > Rewards.weekOf(today + 1) then
		p.week = new.week
	end

	-- a mask or finish that is gone, or not theirs any more
	if not SaveRules.unlockedMasks(p)[p.mask] then
		p.mask = ""
	end
	local finish = Masks.finishById[p.finish]
	if not finish or (finish.pack ~= "vip" and not SaveRules.finishOwned(p, p.finish, false)) then
		p.finish = "plain" -- whether they have VIP isn't known yet: finishShown sees to that
	end
	if p.week.bonus then
		weekExtra(p) -- won this week, before there was a topper for it
	end
	for _, kind in { "trail", "topper" } do
		local e = Extras.byId[(p :: any)[kind]]
		if not (e and e.kind == kind and SaveRules.extraOwned(p, e.id)) then
			(p :: any)[kind] = ""
		end
	end
	return p
end

-- ============ coins ============
local function earn(p: Profile, ledger: Ledger, amount: number, why: string, sku: string)
	if amount > 0 then
		p.coins += amount
		table.insert(ledger, { flow = "source" :: "source", amount = amount, why = why, sku = sku })
	end
end
SaveRules.earn = earn

-- all that came in
function SaveRules.sum(ledger: Ledger): number
	local total = 0
	for _, e in ledger do
		total += e.flow == "source" and e.amount or 0
	end
	return total
end

-- takes the coins if there are enough; nothing changes otherwise
function SaveRules.spend(p: Profile, ledger: Ledger, amount: number, sku: string): boolean
	if p.coins < amount then
		return false
	end
	p.coins -= amount
	if amount > 0 then
		table.insert(ledger, { flow = "sink" :: "sink", amount = amount, why = "Shop", sku = sku })
	end
	return true
end

-- ============ jobs and week goals ============
local function workWeek(p: Profile, done: { [string]: number }, ledger: Ledger, news: { string }, goals: { number })
	local have, count = p.week.have, 0
	for _, goal in Rewards.WEEK do
		count += (have[goal.id] or 0) >= goal.goal and 1 or 0
	end
	for _, goal in Rewards.WEEK do
		local before = have[goal.id] or 0
		local after = math.min(before + (done[goal.kind] or 0), goal.goal)
		if after > before then
			have[goal.id] = after
			if after >= goal.goal then
				earn(p, ledger, goal.coins, "TimedReward", "week")
				count += 1
				table.insert(goals, count)
				table.insert(news, ("Week goal done: %s, +%d coins."):format(goal.text, goal.coins))
			end
		end
	end
	if count >= Rewards.WEEK_NEED and not p.week.bonus then
		p.week.bonus = true
		earn(p, ledger, Rewards.WEEK_BONUS, "TimedReward", "week")
		table.insert(news, ("%d week goals done: +%d more!"):format(Rewards.WEEK_NEED, Rewards.WEEK_BONUS))
		local topper = weekExtra(p)
		if topper then
			table.insert(news, ("The %s is yours! Put it on your rig in the SHOP."):format(topper))
		end
	end
end

-- counts towards the day's jobs and the week's goals; what gets finished is paid at once
function SaveRules.work(p: Profile, done: { [string]: number }, ledger: Ledger): Work
	local out: Work = { jobs = {}, week = {}, goals = {} }
	local left = 0
	for _, id in p.jobs.ids do
		local job = Jobs.byId[id]
		local before = p.jobs.have[id] or 0
		local after = math.min(before + (done[job.kind] or 0), job.goal)
		p.jobs.have[id] = after
		if after >= job.goal and before < job.goal then
			earn(p, ledger, job.coins, "TimedReward", "job")
			table.insert(out.jobs, ("Job done: %s, +%d coins."):format(job.text, job.coins))
		end
		left += after < job.goal and 1 or 0
	end
	if #out.jobs > 0 and left == 0 then
		earn(p, ledger, Jobs.ALL_DONE, "TimedReward", "job")
		table.insert(out.jobs, ("All three jobs done: +%d more!"):format(Jobs.ALL_DONE))
	end
	workWeek(p, done, ledger, out.week, out.goals)
	return out
end

function SaveRules.jobRows(p: Profile): { any }
	local rows = {}
	for _, id in p.jobs.ids do
		local job = Jobs.byId[id]
		table.insert(rows, { text = job.text, goal = job.goal, coins = job.coins, have = math.min(p.jobs.have[id] or 0, job.goal) })
	end
	return rows
end

function SaveRules.weekRows(p: Profile): { any }
	local rows = {}
	for _, goal in Rewards.WEEK do
		table.insert(rows, { text = goal.text, goal = goal.goal, coins = goal.coins, have = math.min(p.week.have[goal.id] or 0, goal.goal) })
	end
	return rows
end

-- ============ a new day ============
function SaveRules.dayTurned(p: Profile, today: number): boolean
	return today > p.lastDailyDay or today > p.jobs.day or today > p.play.day or Rewards.weekOf(today) > p.week.id
end

-- Pays yesterday's uncollected gifts and today's visit, and brings new jobs, gifts and, on
-- Monday, goals. Only ever moves forward, so a second call on the same day does nothing.
function SaveRules.newDay(p: Profile, today: number, ledger: Ledger): NewDay
	local out: NewDay = { visit = nil, gifts = 0, week = {}, goals = {} }
	if today > p.play.day then
		local _, coins = Rewards.giftsReady(p.play.minutes, p.play.taken)
		p.play = { day = today, minutes = 0, taken = 0 }
		earn(p, ledger, coins, "TimedReward", "gift")
		out.gifts = coins
	end
	local newWeek = Rewards.weekOf(today) > p.week.id
	if newWeek then
		p.week = { id = Rewards.weekOf(today), have = {}, bonus = false }
	end
	local visited = today > p.lastDailyDay
	if visited then
		p.dailyStreak += 1
		p.lastDailyDay = today
		local visit = Rewards.visit(p.dailyStreak)
		earn(p, ledger, visit.coins, "TimedReward", "visit")
		out.visit = visit
	end
	if visited or newWeek then
		workWeek(p, { days = 1 }, ledger, out.week, out.goals)
	end
	if today > p.jobs.day then -- after the visit, which may have brought the first mask
		p.jobs = { day = today, ids = pickJobs(p, today), have = {}, courses = {} }
	end
	return out
end

-- pays every gift that is ready; returns the first one's number, how many, and the coins
function SaveRules.claimGifts(p: Profile, ledger: Ledger): (number, number, number)
	local first = p.play.taken + 1
	local n, coins = Rewards.giftsReady(p.play.minutes, p.play.taken)
	p.play.taken += n
	earn(p, ledger, coins, "TimedReward", "gift")
	return first, n, coins
end

-- ============ ranks and medals ============
-- returns the rank before, the rank now, and what the new ranks paid
function SaveRules.addXp(p: Profile, xp: number, ledger: Ledger): (number, number, number)
	local before = Ranks.at(p.xp)
	p.xp += xp
	local rank = Ranks.at(p.xp)
	local coins = 0
	for reached = before + 1, rank do
		coins += Ranks.reward(reached)
	end
	earn(p, ledger, coins, "Gameplay", "rank")
	return before, rank, coins
end

-- XP that is missing to a rank
function SaveRules.xpTo(p: Profile, rank: number): number
	local total = 0
	for r = 1, math.min(rank, Ranks.MAX) - 1 do
		total += Ranks.need(r)
	end
	return math.max(total - p.xp, 0)
end

-- pays the medal milestones reached since last time
function SaveRules.payMilestones(p: Profile, news: { string }, ledger: Ledger): number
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
	earn(p, ledger, paid, "Gameplay", "medals")
	return paid
end

-- ============ buying ============
-- a mask finish for coins, put on at once
function SaveRules.buyFinish(p: Profile, id: any, vip: boolean, ledger: Ledger): boolean
	local f = type(id) == "string" and Masks.finishById[id] or nil
	if not (f and f.coins) or SaveRules.finishOwned(p, f.id, vip) or not SaveRules.spend(p, ledger, f.coins, f.id) then
		return false
	end
	p.finishesOwned[f.id] = true
	p.finish = f.id
	return true
end

-- a trail or a topper for coins, put on at once
function SaveRules.buyExtra(p: Profile, id: any, ledger: Ledger): boolean
	local e = type(id) == "string" and Extras.byId[id] or nil
	if not (e and e.coins) or SaveRules.extraOwned(p, e.id) or not SaveRules.spend(p, ledger, e.coins, e.id) then
		return false
	end
	p.extrasOwned[e.id] = true;
	(p :: any)[e.kind] = e.id
	return true
end

-- puts an owned one on, or with "" takes that kind off; says whether anything changed
function SaveRules.selectExtra(p: Profile, kind: any, id: any): boolean
	if (kind ~= "trail" and kind ~= "topper") or type(id) ~= "string" or (p :: any)[kind] == id then
		return false
	end
	local e = Extras.byId[id]
	if id ~= "" and not (e and e.kind == kind and SaveRules.extraOwned(p, id)) then
		return false
	end
	(p :: any)[kind] = id
	return true
end

-- A paid purchase: a number of coins, or a Grant. "already" means it was given before and
-- nothing changed; "bad" means it asks for something that doesn't exist, so nothing did either.
function SaveRules.grant(p: Profile, what: any, receiptId: string): ("given" | "already" | "bad", Grant)
	local g: Grant = type(what) == "number" and { coins = what } or what
	if type(g) ~= "table" then
		return "bad", {}
	end
	local paint = g.paint and Rivals.prizeById[g.paint]
	if (g.coins ~= nil and not number(g.coins, 0))
		or (g.finish ~= nil and not Masks.finishById[g.finish])
		or (g.paint ~= nil and not (paint and paint.pack ~= nil and paint.pack == g.once)) -- or it would be on the rig but not owned
		or (g.once ~= nil and type(g.once) ~= "string") then
		return "bad", g
	end
	if g.once and p.grants[g.once] or not g.once and table.find(p.receipts, receiptId) then
		return "already", g
	end
	if g.once then
		p.grants[g.once] = true
	else
		table.insert(p.receipts, receiptId)
		if #p.receipts > 100 then
			table.remove(p.receipts, 1)
		end
	end
	p.coins += g.coins or 0
	if g.finish then
		p.finishesOwned[g.finish] = true
		p.finish = g.finish
	end
	if g.paint then
		p.cards[p.activeCard].paint = g.paint
	end
	return "given", g
end

return SaveRules
