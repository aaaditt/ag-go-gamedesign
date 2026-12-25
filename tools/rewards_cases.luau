-- The cases of test_rewards.py: docs/19 section 13, WP1. `check` prints what went wrong.
local bad, checks = 0, 0
local function show(v)
	if type(v) ~= "table" then return tostring(v) end
	local out = {}
	for k, x in v do table.insert(out, tostring(k) .. "=" .. show(x)) end
	return "{" .. table.concat(out, ", ") .. "}"
end
local function check(name, got, want)
	checks += 1
	if want == nil then want = true end
	if not same(got, want) then
		bad += 1
		print(("FAIL %s: got %s, wanted %s"):format(name, show(got), show(want)))
	end
end
local Shared = "Shared/"
local function shared(name) return load_(node(Shared .. name)) end
local Masks, Rewards, Shop, Ranks, Rivals = shared("Masks"), shared("Rewards"), shared("Shop"), shared("Ranks"), shared("Rivals")
local Extras = shared("Extras")
local Jobs, Challenges, Config = shared("Jobs"), shared("Challenges"), shared("GameConfig")
local Rules = load_(node("Server/SaveRules"))
local TODAY = Jobs.today()
local function size(t) local n = 0 for _ in t do n += 1 end return n end

-- ============ tables ============
for id, mask in Masks.OF_RIVAL do
	check("rival " .. id, Rivals.byId[id] ~= nil and Masks.byId[mask] ~= nil)
end
check("every rival has a mask", size(Masks.OF_RIVAL), #Rivals.list)
for _, m in Masks.list do
	check(m.id .. " can be unlocked", (m.rank or m.finishes or m.days or m.stars or m.rival) ~= nil and (not m.rival or Rivals.byId[m.rival] ~= nil))
end
for _, item in Shop.PASSES do
	check(item.id .. " holds real things", Masks.finishById[item.finish] ~= nil and (not item.paint or Rivals.prizeById[item.paint] ~= nil) and Config.gamepasses[item.id] ~= nil)
end
for _, item in Shop.COINS do check(item.id .. " has a product slot", Config.products[item.id] ~= nil) end
for _, monday in MONDAYS do -- worked out by Python
	check("week turns over on a Monday", Rewards.weekOf(monday), Rewards.weekOf(monday - 1) + 1)
	check("and only then", Rewards.weekOf(monday + 6), Rewards.weekOf(monday))
end
local cheap, ids, forSale = 0, {}, { topper = 0, trail = 0 }
for kind, list in { topper = Extras.TOPPERS, trail = Extras.TRAILS } do
	for _, e in list do
		check(e.id .. " is listed right", e.kind == kind and not ids[e.id] and not Masks.finishById[e.id] and (e.coins ~= nil) ~= (e.rank ~= nil or e.week ~= nil))
		check(e.id .. " has a fair price", e.coins == nil or (e.coins >= 400 and e.coins <= 12000))
		ids[e.id] = true
		cheap += e.coins and e.coins <= 1500 and 1 or 0
		forSale[kind] += e.coins and 1 or 0
	end
end
for _, list in { Shop.PASSES, Shop.COINS } do for _, item in list do check(item.id .. " is no extra", ids[item.id] == nil) end end
check("ten toppers, eight trails", { #Extras.TOPPERS, #Extras.TRAILS, forSale.topper, forSale.trail, cheap >= 5 }, { 10, 8, 8, 8, true })
check("the rocket stands on the road", { Rewards.road()[13].rank, Rewards.road()[13].topper }, { 14, "rocket" })
check("49 ranks on the road", #Rewards.road(), 49)
local gifts, week = 0, Rewards.WEEK_BONUS
for _, g in Rewards.GIFTS do gifts += g.coins end
for _, g in Rewards.WEEK do week += g.coins end
check("gifts add up", gifts, 650)
check("week adds up", week, 2500)
check("visit 6, 7, 14", { Rewards.visit(6).coins, Rewards.visit(7).coins, Rewards.visit(14).coins }, { 250, 525, 525 })
local drawn = {}
for day = TODAY, TODAY + 400 do
	for _, who in { { false, false }, { true, false }, { true, true } } do
		local three = Jobs.forDay(day, who[1], who[2])
		check("three jobs, one a level", { #three, three[1].level, three[2].level, three[3].level }, { 3, 1, 2, 3 })
		check("jobs can be done", (three[2].id ~= "mask" or who[1]) and (three[2].id ~= "courses" or who[2]))
		drawn[three[2].id], drawn[three[3].id] = true, true
	end
	local old = Jobs.before(day)
	check("the old three differ", old[2] ~= old[3] and old[1] ~= old[2] and Jobs.byId[old[2]] ~= nil and Jobs.byId[old[3]] ~= nil)
end
check("every job comes up", size(drawn), 9)

-- ============ reading saves ============
local function oldSave(change) -- as the version before this one wrote it
	local s = {
		coins = 4321, ownedParts = { crate = true, windup = true, spools = true, bare = true, hoop = true, sandbag = true, kettle = true, from_later = true },
		partLevels = { kettle = 3 },
		cards = {
			{ loadout = { frame = "crate", engine = "kettle", wheels = "spools", nose = "bare", wing = "hoop", block = "sandbag" }, paint = "teal" },
			{ loadout = { frame = "crate", engine = "windup", wheels = "spools", nose = "bare", wing = "hoop", block = "sandbag" }, paint = "teal" },
			{ loadout = { frame = "crate", engine = "windup", wheels = "spools", nose = "bare", wing = "hoop", block = "sandbag" }, paint = "cream" },
		},
		activeCard = 2, gadgetId = "dome", rivalWins = { odette = 2 }, rivalsBeaten = { odette = true },
		stars = { e1t1_race = 3, e1t2_race = 2 }, bestTimes = { e1t1_race = 43.25, e1t2_race = 61.5 },
		settings = { music = 0.2, sfx = 0.8, shake = false, tutorialDone = true, ghost = false },
		jobs = { day = TODAY, have = { finish = 2 }, courses = { e1t1 = true } },
		xp = 900, milestones = 0, launches = 60, finishes = 57, raced2 = true, receipts = { "a", "b" },
		dailyStreak = 8, lastDailyDay = TODAY, bestStyle = { e1t1 = 800 }, lastCourse = "e1t2", duos = { ["12345"] = 2 },
	}
	for k, v in change or {} do s[k] = v end
	return s
end
local before = oldSave()
local q
local p = Rules.fromSaved(oldSave(), TODAY)
for k, v in before do
	if k ~= "jobs" then check("old save keeps " .. k, p[k], v) end
end
check("finishes stays a number", p.finishes, 57)
check("job progress kept", { p.jobs.day, p.jobs.have, p.jobs.courses }, { TODAY, { finish = 2 }, { e1t1 = true } })
check("today's jobs are the old three", p.jobs.ids, Jobs.before(TODAY))
check("old save can be written again", same(serial(p, "old"), p))
check("read twice is the same", Rules.fromSaved(serial(p, "old"), TODAY), p)
check("nothing saved", Rules.fromSaved(nil, TODAY), Rules.default())
check("a regular has the day masks", { Rules.unlockedMasks(p).bullfrog, Rules.unlockedMasks(p).thistle, Rules.unlockedMasks(p).kettle }, { true, true, true })
for name, s in {
	rank = { xp = 230, finishes = 0, dailyStreak = 1, stars = {} }, finishes = { xp = 0, finishes = 3, dailyStreak = 1, stars = {} },
	stars = { xp = 0, finishes = 0, dailyStreak = 1, stars = { e1t1_race = 12 } }, days = { xp = 0, finishes = 0, dailyStreak = 2, stars = {} },
} do
	local q = Rules.fromSaved(oldSave(s), TODAY)
	check("first mask by " .. name, Rules.fitMask(q) and q.mask ~= "")
end
-- trails and toppers
check("old: no extras", { p.extrasOwned, p.trail, p.topper }, { {}, "", "" })
q = Rules.fromSaved(oldSave({ extrasOwned = { duck = true, leaves = true, from_later = true, bad = 5 }, trail = "leaves", topper = "duck" }), TODAY)
check("extras kept", { q.extrasOwned, q.trail, q.topper }, { { duck = true, leaves = true, from_later = true }, "leaves", "duck" })
q = Rules.fromSaved(oldSave({ extrasOwned = { from_later = true, duck = true }, trail = "duck", topper = "from_later" }), TODAY)
check("the wrong kind, or an unknown one, is not worn", { q.trail, q.topper, q.extrasOwned.from_later }, { "", "", true })
q = Rules.fromSaved(oldSave({ trail = "golddust", topper = "rocket" }), TODAY)
check("not theirs: not worn", { q.trail, q.topper }, { "", "" })
q = Rules.fromSaved(oldSave({ week = { id = Rewards.weekOf(TODAY), have = {}, bonus = true }, topper = "foreman" }), TODAY)
check("a bonus won before there were toppers brings it", { q.extrasOwned.foreman, q.topper }, { true, "foreman" })
local preRanks = oldSave()
preRanks.xp, preRanks.finishes, preRanks.launches = nil, nil, nil
q = Rules.fromSaved(preRanks, TODAY)
check("from before ranks", { q.xp, q.finishes, q.coins }, { Ranks.fromStars(preRanks.stars), 1, 4321 })

local junk = { 5, "x", true, {}, { 1, 2 }, { a = "b" }, { a = -1 }, -3, 0.5, 1e300 }
for key in Rules.default() do
	for _, v in junk do
		local s = oldSave({ [key] = v })
		local ok, r = pcall(Rules.fromSaved, s, TODAY)
		check("damaged " .. key .. " loads", ok)
		if ok then
			if key ~= "coins" then check("damaged " .. key .. " leaves the coins", r.coins, 4321) end
			check("damaged " .. key .. " can be saved", (pcall(serial, r, key)))
			check("damaged " .. key .. " works", (pcall(function()
				Rules.newDay(r, TODAY + 1, {}); Rules.work(r, { finish = 1 }, {}); Rules.claimGifts(r, {}); Rules.jobRows(r); Rules.weekRows(r)
				Rules.addXp(r, 10, {}); Rules.paintEarned(r, "duo"); return r.cards[r.activeCard].loadout.frame .. r.mask
			end)))
		end
	end
end
for _, v in { 5, "x", true } do
	check("no save at all is refused", (pcall(Rules.fromSaved, v, TODAY)), false)
end
q = Rules.fromSaved(oldSave({ play = {}, week = 5, mask = "nonsense", finish = "nonsense", jobs = { day = TODAY, have = {}, courses = {} } }), TODAY)
check("the plan's damaged save", { q.play, q.week, q.mask, q.finish }, { { day = 0, minutes = 0, taken = 0 }, { id = 0, have = {}, bonus = false }, "", "plain" })
q = Rules.fromSaved(oldSave({ mask = "twin", finish = "ivory" }), TODAY)
check("a mask and finish not theirs", { q.mask, q.finish }, { "", "plain" })
q = Rules.fromSaved(oldSave({ finish = "rosegold", finishesOwned = { ivory = true } }), TODAY)
check("the VIP finish waits for the pass", { q.finish, Rules.finishShown(q, false), Rules.finishShown(q, true) }, { "rosegold", "plain", "rosegold" })
q = Rules.fromSaved(oldSave({ lastDailyDay = TODAY + 9, play = { day = TODAY + 9, minutes = 50, taken = 0 }, week = { id = 99999, have = {}, bonus = true } }), TODAY)
check("days from the future pay nothing and block nothing", { q.lastDailyDay, q.play.day, q.week.id, Rules.dayTurned(q, TODAY + 1) }, { TODAY, 0, 0, true })

-- ============ paying ============
p = Rules.fromSaved(oldSave({ dailyStreak = 6, lastDailyDay = TODAY - 1 }), TODAY)
local ledger = {}
local coins = p.coins
local day = Rules.newDay(p, TODAY, ledger)
check("visit 7", { day.visit.day, p.coins - coins, day.gifts }, { 7, 525, 0 })
check("same day again", { Rules.newDay(p, TODAY, ledger).visit == nil, p.coins - coins }, { true, 525 })
check("a clock behind pays nothing", { Rules.newDay(p, TODAY - 1, ledger).visit == nil, p.coins - coins }, { true, 525 })
p.play.minutes = 60
Rules.newDay(p, TODAY + 1, ledger)
check("all gifts and visit 8 next day", p.coins - coins, 525 + 650 + 275)
Rules.newDay(p, TODAY + 9, ledger)
check("days away cost nothing", { p.dailyStreak, p.coins - coins }, { 9, 525 + 650 + 275 + 275 })
local sum = 0
for _, e in ledger do sum += e.flow == "source" and e.amount or -e.amount end
check("the ledger is the difference", sum, p.coins - coins)

p = Rules.default()
Rules.newDay(p, TODAY, {})
p.jobs.ids = {}
coins = p.coins
local w = Rules.work(p, { finish = 15, stars = 15 }, {})
check("two goals", { p.coins - coins, w.goals, p.week.bonus }, { 600, { 1, 2 }, false })
w = Rules.work(p, { podium = 6, finish = 15 }, {})
check("the third brings the bonus", { p.coins - coins, w.goals, p.week.bonus }, { 1900, { 3 }, true })
Rules.work(p, { weekly = 9, days = 9, podium = 9 }, {})
Rules.work(p, { weekly = 9, days = 9, podium = 9 }, {})
check("five goals, one bonus", p.coins - coins, 2500)

p = Rules.default()
Rules.work(p, { finish = 15, stars = 15 }, {})
check("no foreman before the bonus", { Rules.extraOwned(p, "foreman"), Rules.selectExtra(p, "topper", "foreman") }, { false, false })
w = Rules.work(p, { podium = 6 }, {})
check("the first bonus brings the foreman", { p.extrasOwned.foreman, w.week[#w.week]:find("Golden Foreman", 1, true) ~= nil, p.topper }, { true, true, "" })
p.week = { id = p.week.id + 1, have = {}, bonus = false }
w = Rules.work(p, { finish = 15, stars = 15, podium = 6 }, {})
check("the second bonus doesn't say so again", { p.week.bonus, w.week[#w.week]:find("Foreman", 1, true) }, { true, nil })
check("he can be worn and taken off", { Rules.selectExtra(p, "topper", "foreman"), p.topper, Rules.selectExtra(p, "topper", ""), p.topper }, { true, "foreman", true, "" })

p = Rules.default()
p.coins = 1700
local sold = {}
check("too dear", { Rules.buyExtra(p, "vane", sold), p.coins, p.topper }, { false, 1700, "" })
check("never sold", { Rules.buyExtra(p, "rocket", sold), Rules.buyExtra(p, "foreman", sold), Rules.buyExtra(p, "nope", sold), Rules.buyExtra(p, 5, sold), Rules.buyExtra(p, nil, sold), p.coins, #sold }, { false, false, false, false, false, 1700, 0 })
check("bought and worn", { Rules.buyExtra(p, "duck", sold), p.coins, p.topper, p.trail }, { true, 1100, "duck", "" })
check("not twice", { Rules.buyExtra(p, "duck", sold), p.coins }, { false, 1100 })
check("a trail beside it", { Rules.buyExtra(p, "sparks", sold), p.coins, p.topper, p.trail }, { true, 700, "duck", "sparks" })
check("both in the ledger", sold, { { flow = "sink", amount = 600, why = "Shop", sku = "duck" }, { flow = "sink", amount = 400, why = "Shop", sku = "sparks" } })
check("bad choices", { Rules.selectExtra(p, "topper", "crane"), Rules.selectExtra(p, "topper", "sparks"), Rules.selectExtra(p, "coins", ""), Rules.selectExtra(p, "trail", 5), Rules.selectExtra(p, 5, "duck"), p.coins, p.topper, p.trail }, { false, false, false, false, false, 700, "duck", "sparks" })
check("off and on", { Rules.selectExtra(p, "topper", ""), p.topper, Rules.selectExtra(p, "topper", "duck"), p.topper, Rules.selectExtra(p, "topper", "duck") }, { true, "", true, "duck", false })
check("read back the same", Rules.fromSaved(serial(p, "extras"), TODAY).topper, "duck")
p.xp = 0
Rules.addXp(p, Rules.xpTo(p, 13), {})
check("rank 13: no rocket", Rules.extraOwned(p, "rocket"), false)
Rules.addXp(p, Rules.xpTo(p, 14), {})
check("rank 14: the rocket", { Rules.ownedExtras(p), Rules.selectExtra(p, "topper", "rocket"), Rules.rankExtras(13, 14), Rules.rankExtras(14, 20) }, { { duck = true, sparks = true, rocket = true }, true, { "Toy Rocket" }, {} })

p = Rules.default()
check("bad finishes", { Rules.buyFinish(p, 5, false, {}), Rules.buyFinish(p, "nope", false, {}), Rules.buyFinish(p, "ivory", false, {}), Rules.buyFinish(p, "brass", false, {}), p.coins }, { false, false, false, false, 300 })
p.coins = 6100
check("buying one", { Rules.buyFinish(p, "ivory", false, {}), p.coins, p.finish, Rules.buyFinish(p, "ivory", false, {}), p.coins }, { true, 3100, "ivory", false, 3100 })
check("bad grants", { (Rules.grant(p, "x", "1")), (Rules.grant(p, { finish = "nope" }, "1")), (Rules.grant(p, { coins = -5 }, "1")), (Rules.grant(p, { paint = "eclipse" }, "1")), (Rules.grant(p, 0 / 0, "1")), #p.receipts, p.coins }, { "bad", "bad", "bad", "bad", "bad", 0, 3100 })

-- ============ the server itself ============
Remotes.Name = "Remotes"
start("Server/DataService")
start("Server/AdminService")
start("Server/PlayClock")
local ui = Instance.new("RemoteEvent")
ui.Name = "LobbyUi"
ui.Parent = Remotes
local fx = Remotes.RewardFx
local function join(id, save, live)
	inStudio = not live
	local pl = object("Player", "P" .. id)
	pl.UserId, pl.DisplayName = id, "P" .. id
	pl.Parent = Players
	if save then disk["p_" .. id] = serial(save, "save") end
	table.insert(here, pl)
	Players.PlayerAdded:fire(pl)
	return pl
end
local function leave(pl)
	table.remove(here, table.find(here, pl))
	pl.children, pl.parent = {}, nil
	Players.PlayerRemoving:fire(pl)
	rawset(pl, "Parent", nil)
	advance(2)
end
local function fire(pl, name, ...) Remotes[name].OnServerEvent:fire(pl, ...) end
local function has(pl) return pl:GetAttribute("Coins") end
local function sentTo(pl, key) -- the RewardFx messages with this field, newest last
	local out = {}
	for _, m in fx.sent do if m[1] == pl and m[2][key] ~= nil then table.insert(out, m[2]) end end
	return out
end
local function launch(pl, event)
	local def = Challenges.byId[event or "e1t1_race"]
	runs[pl] = { racing = true, home = true, challengeId = def.id, startedAt = clockNow, gateCount = 0, gatesPassed = 0 }
	for _, f in launched do f(pl) end
end
local function race(pl, seconds, place, event)
	launch(pl, event)
	advance(seconds or 50)
	pl:SetAttribute("RacePosition", place or 1)
	fire(pl, "ReportFinish", true, 0)
	return sentTo(pl, "finish")[#sentTo(pl, "finish")]
end

-- a new player
local a = join(101)
advance(10)
check("new: visit 1 paid without a word", { has(a), #sentTo(a, "daily"), a:GetAttribute("DaysVisited") }, { 425, 0, 1 })
check("new: attributes", { a:GetAttribute("MaskId"), a:GetAttribute("MaskFinish"), a:GetAttribute("GiftsReady"), a:GetAttribute("StarterOwned"), #a:GetAttribute("JobsJson"), #a:GetAttribute("WeekJson").rows, a:GetAttribute("FinishesJson") }, { "", "plain", 0, false, 3, 5, { plain = true } })
local start1 = has(a)
local r = race(a)
check("first win: the message adds up", has(a) - start1 >= r.coins + r.rankCoins and r.success)
check("first win: 260 XP is rank 3, and a mask is put on", { r.rankUp, r.masks, r.maskFitted, a:GetAttribute("MaskId") }, { 3, { "bullfrog" }, true, "bullfrog" })
advance(8)
check("day 1 is told with the first results", { sentTo(a, "daily")[1].daily, sentTo(a, "daily")[1].coins, sentTo(a, "daily")[1].tomorrow }, { 1, 125, 150 })
race(a)
check("told once", #sentTo(a, "daily"), 1)
local c = has(a)
fire(a, "ReportFinish", true, 0)
check("a second report pays nothing", has(a), c)

-- the same economy as before, counted from the ledger
local income = 0
for _, e in ServerStorage.EconomyBus.sent do if e[1] == a then income += e[2] == "source" and e[3] or -e[3] end end
check("EconomyBus says where all coins came from", income, has(a) - 300)

-- gifts
fire(a, "AdminCommand", "playMinutes")
c = has(a)
check("two gifts ready", a:GetAttribute("GiftsReady"), 2)
for _ = 1, 20 do fire(a, "ClaimGift") end
check("claimed once", { has(a) - c, a:GetAttribute("GiftsReady"), a:GetAttribute("GiftsTaken") }, { 200, 0, 2 })
fire(a, "AdminCommand", "playMinutes")
c = has(a)
fire(a, "AdminCommand", "nextDay")
check("next day: the gift left over, and visit 2", has(a) - c, 175 + 150)
advance(8)
local told = sentTo(a, "daily")
check("and it says so", { told[#told].daily, told[#told].coins, told[#told].gifts, told[#told].masks, told[#told].tomorrow }, { 2, 150, 175, { "thistle" }, 175 })
advance(40)
check("only once", { has(a) - c, a:GetAttribute("GiftsTaken") }, { 325, 0 })

-- next day in the middle of a race
launch(a)
c = has(a)
fire(a, "AdminCommand", "nextDay")
advance(70)
check("midnight waits for the race", { has(a), a:GetAttribute("DaysVisited") }, { c, 2 })
fire(a, "ReportFinish", true, 0)
check("and is paid at the finish", a:GetAttribute("DaysVisited"), 3)
for _ = 4, 14 do fire(a, "AdminCommand", "nextDay") end
check("14 visits", a:GetAttribute("DaysVisited"), 14)
local visits = {}
for _, e in ServerStorage.EconomyBus.sent do if e[1] == a and e[5] == "visit" then table.insert(visits, e[3]) end end
check("visits 7 and 14 pay 525", { visits[7], visits[14] }, { 525, 525 })

-- masks and finishes
a:SetAttribute("AdminUnlockAll", false)
fire(a, "SelectMask", "twin"); fire(a, "SelectMask", 5); fire(a, "SelectMask", "zz"); fire(a, "SelectMask")
check("a locked mask stays off", a:GetAttribute("MaskId"), "bullfrog")
fire(a, "SelectMask", "kettle")
check("an unlocked one goes on", a:GetAttribute("MaskId"), "kettle")
launch(a)
fire(a, "SelectMask", "bullfrog")
check("not while racing", a:GetAttribute("MaskId"), "kettle")
runs[a] = nil
fire(a, "SelectFinish", "rosegold")
check("no VIP finish without the pass", a:GetAttribute("MaskFinish"), "plain")
c = has(a)
fire(a, "BuyFinish", 7); fire(a, "BuyFinish", "nope"); fire(a, "BuyFinish", "copper"); fire(a, "BuyFinish", "lacquer")
check("bad buys change nothing", { has(a), a:GetAttribute("MaskFinish") }, { c, "plain" })
fire(a, "AdminCommand", "giveCoins", 10000)
fire(a, "BuyFinish", "ivory"); fire(a, "BuyFinish", "ivory")
check("bought once and worn", { has(a) - c, a:GetAttribute("MaskFinish"), a:GetAttribute("FinishesJson").ivory }, { 7000, "ivory", true })
fire(a, "AdminCommand", "addRanks")
local ranked = a:GetAttribute("Rank")
a:SetAttribute("VIPDoubleCoins", true)
fire(a, "SelectFinish", "rosegold")
check("VIP finish", { a:GetAttribute("MaskFinish"), ranked > 7 }, { "rosegold", true })
a:SetAttribute("VIPDoubleCoins", nil)
check("only shown with the pass", a:GetAttribute("MaskFinish"), "plain")

-- trails and toppers
local rebuilt = ServerStorage.RebuildKartBus
fire(a, "AdminCommand", "giveCoins", 5000)
c = has(a)
local builds = #rebuilt.sent
fire(a, "BuyExtra", 7); fire(a, "BuyExtra"); fire(a, "BuyExtra", "foreman"); fire(a, "SelectExtra", "topper", "crane"); fire(a, "SelectExtra")
check("bad requests change nothing", { has(a), a:GetAttribute("TopperId"), a:GetAttribute("TrailId"), #rebuilt.sent }, { c, "", "", builds })
launch(a)
fire(a, "BuyExtra", "duck")
check("no buying while racing", { has(a), a:GetAttribute("TopperId") }, { c, "" })
runs[a] = nil
fire(a, "BuyExtra", "duck"); fire(a, "BuyExtra", "duck"); fire(a, "BuyExtra", "leaves")
check("bought once, worn, and the rig built again", { c - has(a), a:GetAttribute("TopperId"), a:GetAttribute("TrailId"), a:GetAttribute("ExtrasJson").duck, #rebuilt.sent - builds }, { 1400, "duck", "leaves", true, 1 })
launch(a)
fire(a, "SelectExtra", "topper", "")
check("not while racing", a:GetAttribute("TopperId"), "duck")
runs[a] = nil
fire(a, "SelectExtra", "trail", "")
check("the trail comes off without a new rig", { a:GetAttribute("TrailId"), a:GetAttribute("TopperId"), #rebuilt.sent - builds }, { "", "duck", 1 })

-- purchases
local grant = ServerStorage.GrantPurchase
local results = {}
local function buy(pl, what, receipt) task.spawn(function() table.insert(results, grant:Invoke(pl, what, receipt)) end) end
c = has(a)
buy(a, 1000, "r1"); buy(a, 1000, "r1")
check("no answer before it is saved", #results, 0)
advance(3)
buy(a, 1000, "r1")
advance(3)
check("one receipt, one grant", { has(a) - c, results }, { 1000, { true, true, true } })
check("in the written save", disk.p_101.coins, has(a))
local starter = { finish = "copper", paint = "copperline", once = "starter" }
storeFails = true
buy(a, starter, "pass_starter")
advance(20)
check("not saved: not granted yet", results[4], false)
buy(a, starter, "pass_starter")
storeFails = false
advance(20)
buy(a, starter, "other")
advance(3)
check("starter pack, once", { results[5], results[6], a:GetAttribute("StarterOwned"), a:GetAttribute("MaskFinish"), a:GetAttribute("CardsJson")[1].paint, disk.p_101.grants, has(a) - c, #sentTo(a, "finishId") }, { true, true, true, "copper", "copperline", { starter = true }, 1000, 2 })
fire(a, "SelectPaint", "teal"); fire(a, "SelectPaint", "copperline")
check("the paint is theirs", a:GetAttribute("CardsJson")[1].paint, "copperline")
buy(a, { finish = "nope" }, "r9")
check("an unknown grant is refused", results[7], false)

-- leave and come back
local kept = has(a)
fire(a, "AdminCommand", "playMinutes")
leave(a)
check("the lock is given back", meta.p_101.lock == nil)
local played = disk.p_101.play.minutes
a = join(101)
advance(10)
check("rejoining keeps the topper", { a:GetAttribute("TopperId"), a:GetAttribute("TrailId"), a:GetAttribute("ExtrasJson").leaves }, { "duck", "", true })
check("rejoining repeats nothing", { has(a), a:GetAttribute("PlayMinutes"), a:GetAttribute("GiftsReady"), a:GetAttribute("DaysVisited"), a:GetAttribute("MaskId"), a:GetAttribute("StarterOwned") }, { kept, played, 2, 14, "kettle", true })
buy(a, starter, "pass_starter")
check("already given: answered at once", results[8], true)

-- a group race with a lift
a:SetAttribute("LiftTop", 90)
local boardBus = ServerStorage.AcceptedFinishBus
local posted, best = #boardBus.sent, a:GetAttribute("BestTimesJson").e1t2_race
finishedFns[1] = finishedFns[1] or function() end
table.insert(finishedFns, function(pl) pl:SetAttribute("LiftTop", 0) end) -- cleared before it could be read
c = has(a)
r = race(a, 45, 2, "e1t2_race")
advance(5)
check("lifted: paid, no records", { r.lifted, r.coins > 0, has(a) > c, a:GetAttribute("BestTimesJson").e1t2_race == best, r.medal == nil, #boardBus.sent == posted, boards.TT1_e1t2_race == nil }, { true, true, true, true, true, true, true })
r = race(a, 50, 2, "e1t2_race")
advance(5)
check("the next one counts", { r.lifted == nil, a:GetAttribute("BestTimesJson").e1t2_race == 50, #boardBus.sent - posted, boards.TT1_e1t2_race["101"] }, { true, true, 1, 50000 })

-- jobs fed by gadgets and masks; the three stay
local ids = a:GetAttribute("JobsJson")
ServerStorage.MaskJobBus:Fire(a)
ServerStorage.GadgetJobBus:Fire(a)
check("the day's jobs stay", #a:GetAttribute("JobsJson"), #ids)

-- an old save, and a damaged one
local function recent() -- last seen today, whatever day the buttons above made it
	return oldSave({ lastDailyDay = Jobs.today(), jobs = { day = Jobs.today(), have = { finish = 2 }, courses = {} } })
end
local old = join(202, recent())
advance(10)
check("old: everything there", { has(old), old:GetAttribute("StarsJson"), old:GetAttribute("BestTimesJson"), old:GetAttribute("ActiveCard"), old:GetAttribute("Finishes"), old:GetAttribute("OwnedJson").kettle }, { 4321, before.stars, before.bestTimes, 2, 57, 3 })
check("old: wears its first mask", { old:GetAttribute("MaskId"), #sentTo(old, "masks") }, { "bullfrog", 0 })
local lines = 0
for _, m in ui.sent do if m[1] == old and m[2].text:find("masks are waiting") then lines += 1 end end
check("old: one line about them", lines, 1)
c = has(old)
check("old: pace not known yet", old:GetAttribute("RaceForm"), 0)
race(old, 50, 1, "e1t1_race")
local pace = 44 / 0.96 / 50
check("one race tells a pace", math.abs(old:GetAttribute("RaceForm") - pace) < 1e-6)
race(old, 90, nil, "e1t1_cogs")
check("a detour for cogs doesn't", math.abs(old:GetAttribute("RaceForm") - pace) < 1e-6)
race(old, 1, 1, "e1t1_race")
check("nobody is believed beyond reason", old:GetAttribute("RaceForm") > pace and old:GetAttribute("RaceForm") <= 1.3)
check("a damaged pace is forgotten", { Rules.fromSaved(oldSave({ form = 0 / 0 }), TODAY).form, Rules.fromSaved(oldSave({ form = "x" }), TODAY).form, Rules.fromSaved(oldSave({ form = 1.1 }), TODAY).form }, { 0, 0, 1.1 })
r = race(old)
check("old: a finish pays", { has(old) > c, old:GetAttribute("Finishes") }, { true, 60 }) -- no cogs, no finish
leave(old)
check("old: saved as it was, plus the new", { disk.p_202.finishes, disk.p_202.receipts, disk.p_202.ownedParts.from_later, disk.p_202.mask }, { 60, { "a", "b" }, true, "bullfrog" })
check("old: the pace is saved", disk.p_202.form > 0)
disk.p_303 = "broken"
local broken = join(303)
advance(10)
check("broken: plays with a fresh rig", has(broken) ~= nil)
leave(broken)
check("broken: never written over", disk.p_303, "broken")
storeFails = true
local cut = join(404, oldSave())
advance(60)
storeFails = false
race(cut)
leave(cut)
check("unread: never written over", disk.p_404.coins, 4321)
-- another server has it
meta.p_505 = { lock = "that-server", at = os.time() }
local held = join(505, recent())
advance(3)
check("held elsewhere: waits", has(held) == nil)
meta.p_505 = nil
advance(5)
check("then opens", has(held), 4321)
meta.p_505 = { lock = "that-server", at = os.time() }
advance(400)
race(held)
leave(held)
check("lost to another server: not written", disk.p_505.finishes, 57)

-- somebody who is no admin
local plain = join(606, oldSave(), true)
advance(10)
c = has(plain)
local shift = workspace:GetAttribute("TestDayOffset")
for _, action in { "nextDay", "playMinutes", "addRanks", "giveCoins" } do fire(plain, "AdminCommand", action, 5000) end
check("not an admin: nothing happens", { has(plain), plain:GetAttribute("PlayMinutes"), plain:GetAttribute("Rank"), workspace:GetAttribute("TestDayOffset") }, { c, 0, (Ranks.at(900)), shift })
check("live, the calendar can't be moved", Jobs.today(), TODAY + dayShift)

-- played minutes
local BasePart = {}
local spot = { 0 }
local function vector(x) return setmetatable({ x = x, Magnitude = math.abs(x) }, { __sub = function(m, n) return vector(m.x - n.x) end }) end
local body = { IsA = function() return true end }
setmetatable(body, { __index = function(_, k) return k == "Position" and vector(spot[1]) or nil end })
plain.Character = { FindFirstChild = function() return body end }
advance(180)
check("standing still is not playing", plain:GetAttribute("PlayMinutes"), 0)
for _ = 1, 30 do spot[1] += 10; advance(10) end
local minutes = plain:GetAttribute("PlayMinutes")
check("moving is", minutes >= 4 and minutes <= 5)

-- the server closes: everybody is saved
local lastCoins = has(plain)
for _, f in closing do task.spawn(f) end
advance(30)
check("saved at the end", { disk.p_606.coins, disk.p_606.play.minutes, meta.p_606.lock }, { lastCoins, minutes, nil })

-- what the result card and the day's card say (client/RewardWords)
do
	local Words = load_(node("Client/RewardWords"))
	local pl = join(707, nil, true)
	advance(10)
	local wrong, most, days = {}, 0, 0
	for i = 1, 40 do -- jobs, week goals, medals and ranks all come along in here
		if i % 8 == 0 then
			dayShift += 1
			days += 1
		end
		local before = has(pl)
		local seen = #sentTo(pl, "finish")
		race(pl, i % 3 == 0 and 200 or 60, i % 4 + 1)
		local told = sentTo(pl, "finish")
		local data = told[#told]
		local gained = has(pl) - before
		if days > 0 and i % 8 == 0 then
			gained = nil -- the new day pays in the same moment
		end
		if #told ~= seen + 1 or gained and data.paid ~= gained then
			table.insert(wrong, { i, data.paid, gained })
		end
		most = math.max(most, data.paid - data.coins - data.rankCoins)
		advance(30)
	end
	check("the total shown is what the wallet gained", wrong, {})
	check("with jobs or goals among it", most > 0)
	check("job without coins", Words.bare("Job done: Finish 3 events, +150 coins."), "Job done: Finish 3 events.")
	check("all jobs without coins", Words.bare("All three jobs done: +300 more!"), "All three jobs done!")
	check("medals without coins", Words.bare("15 medals collected: +500 coins."), "15 medals collected.")
	check("tomorrow's mask", Words.ahead(1, {}).mask, "thistle")
	check("a mask they have is not news", Words.ahead(1, { thistle = true }).mask == nil)
	check("the next special day", Words.ahead(7, {}).day, 10)
	check("a finish", { Words.ahead(20, {}).day, Words.ahead(20, {}).finish }, { 21, "frost" })
	check("nothing special left", { Words.ahead(45, {}).day, Words.ahead(45, {}).coins }, { 46, 275 })
	check("day 1 has no extras", #Words.today({ daily = 1 }), 0)
	leave(pl)
end

print(bad == 0 and ("ok: %d checks"):format(checks) or ("%d of %d checks failed"):format(bad, checks))
if #warnings > 0 and bad > 0 then print("warnings:\n" .. table.concat(warnings, "\n")) end
