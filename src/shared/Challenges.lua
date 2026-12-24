--!strict
-- Six events per track, generated. Later worlds ask for a better-built rig.

local Tracks = require(script.Parent:WaitForChild("Tracks"))
local Rivals = require(script.Parent:WaitForChild("Rivals"))

export type Mode = "GrandRace" | "BeatClock" | "CogRush" | "GateRun" | "Duel" | "Showdown"
export type ChallengeDef = {
	id: string,
	trackId: string,
	name: string,
	blurb: string,
	mode: Mode,
	bots: number,
	ratingRequired: number,
	timeLimit: number?,
	cogTarget: number?,
	cogCount: number?,
	gates: number?,
	gatePenalty: number?,
	rivalCruise: number?,
	rivalId: string?,
	winsNeeded: number?,
	par: { number }?, -- seconds to beat for bronze, silver, gold
}

local WORLD_RATING = { 0, 105, 175, 240 }
local RUNG = { 0, 8, 16, 24, 32, 45 }

-- Gold, in seconds: 4% quicker than Autopilot in the starter rig, which never skids or uses a
-- gadget, so gold takes some of each. Measure again when a course or the driving changes.
local GOLD = {
	e1t1 = 54.5, e1t2 = 65.5, e1t3 = 79,
	e2t1 = 72, e2t2 = 68, e2t3 = 80,
	e3t1 = 71.5, e3t2 = 76, e3t3 = 90.5,
	e4t1 = 73.5, e4t2 = 77.5, e4t3 = 89.5,
}
local MEDAL_SLACK = { 1.35, 1.12, 1 } -- bronze, silver, gold
local MODE_SLACK = { CogRush = 1.15, GateRun = 1.1 } -- cogs and gates pull you off the fast line

local function parFor(t: Tracks.TrackDef, def: ChallengeDef): { number }
	local par = {}
	for i, slack in MEDAL_SLACK do
		local seconds = GOLD[t.id] * slack * (MODE_SLACK[def.mode] or 1)
		par[i] = math.floor(math.min(seconds, def.timeLimit or math.huge) * 2 + 0.5) / 2
	end
	return par
end

local ladders: { [string]: { ChallengeDef } } = {}
local byId: { [string]: ChallengeDef } = {}

for _, t in Tracks.list do
	local base = WORLD_RATING[t.world] + (t.order - 1) * 15
	if t.world == 1 then
		base = 0
	end
	local rival = Rivals.byId[t.rivalId]
	local target = 16 + t.world * 2
	local ladder: { ChallengeDef } = {
		{ id = t.id .. "_race", trackId = t.id, name = "Grand Race", blurb = "Eight rigs, one hill. First to the bottom.", mode = "GrandRace", bots = 7, ratingRequired = base + RUNG[1] },
		{ id = t.id .. "_clock", trackId = t.id, name = "Beat the Clock", blurb = "Finish before the whistle blows.", mode = "BeatClock", bots = 3, ratingRequired = base + RUNG[2], timeLimit = t.timeLimit },
		{ id = t.id .. "_cogs", trackId = t.id, name = "Cog Rush", blurb = ("Collect %d brass cogs on the way down."):format(target), mode = "CogRush", bots = 3, ratingRequired = base + RUNG[3], cogTarget = target, cogCount = target + 10 },
		{ id = t.id .. "_gates", trackId = t.id, name = "Gate Run", blurb = "Thread at least half the gates. A miss costs 4 seconds.", mode = "GateRun", bots = 0, ratingRequired = base + RUNG[4], timeLimit = t.timeLimit + 12, gates = 10 + t.world * 2, gatePenalty = 4 },
		{ id = t.id .. "_duel", trackId = t.id, name = "Duel", blurb = "One on one. No crowd to hide in.", mode = "Duel", bots = 1, ratingRequired = base + RUNG[5], rivalCruise = t.rivalCruise - 4 },
		{ id = t.id .. "_showdown", trackId = t.id, name = "Showdown: " .. rival.name, blurb = (rival.look.hat == "none" and "Win twice to earn %s paint." or "Win twice to earn %s paint and their hat."):format(rival.paintName), mode = "Showdown", bots = 1, ratingRequired = base + RUNG[6], rivalCruise = t.rivalCruise, rivalId = t.rivalId, winsNeeded = 2 },
	}
	ladders[t.id] = ladder
	for _, c in ladder do
		c.par = parFor(t, c)
		byId[c.id] = c
	end
end

local function ladderFor(trackId: string): { ChallengeDef }
	return ladders[trackId] or ladders[Tracks.DEFAULT]
end

-- ============ medals ============
-- A medal comes from your best time alone: 1 bronze, 2 silver, 3 gold. Gold counts for
-- three towards the collection, because it includes the two below it.
local MEDAL_NAMES = { "Bronze", "Silver", "Gold" }
local MILESTONES = {
	{ medals = 5, coins = 200 },
	{ medals = 15, coins = 400 },
	{ medals = 30, coins = 700 },
	{ medals = 60, coins = 1200 },
	{ medals = 100, coins = 2000 },
	{ medals = 150, coins = 3000 },
	{ medals = #Tracks.list * 6 * 3, coins = 6000 }, -- every gold there is
}

local function medalFor(def: ChallengeDef, seconds: number?): number
	local medal = 0
	for i, par in def.par or {} do
		if seconds and seconds <= par then
			medal = i
		end
	end
	return medal
end

-- every medal held, and how many they add up to
local function medalsFrom(bestTimes: { [string]: number }): ({ [string]: number }, number)
	local medals, total = {}, 0
	for id, seconds in bestTimes do
		local def = byId[id]
		local medal = def and medalFor(def, seconds) or 0
		if medal > 0 then
			medals[id] = medal
			total += medal
		end
	end
	return medals, total
end

-- Can a rig of this rating enter? Anyone may, in the Grand Race on the course of the week.
local function rated(def: ChallengeDef, rating: number): boolean
	return rating >= def.ratingRequired or (def.mode == "GrandRace" and workspace:GetAttribute("WeeklyCourse") == def.trackId)
end

return {
	rated = rated,
	byId = byId,
	ladderFor = ladderFor,
	DEFAULT = Tracks.DEFAULT .. "_race",
	MEDAL_NAMES = MEDAL_NAMES,
	MILESTONES = MILESTONES,
	medalFor = medalFor,
	medalsFrom = medalsFrom,
}
