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
}

local WORLD_RATING = { 0, 125, 185, 250 }
local RUNG = { 0, 8, 16, 24, 32, 45 }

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
		{ id = t.id .. "_clock", trackId = t.id, name = "Beat the Clock", blurb = "Finish before the whistle blows.", mode = "BeatClock", bots = 0, ratingRequired = base + RUNG[2], timeLimit = t.timeLimit },
		{ id = t.id .. "_cogs", trackId = t.id, name = "Cog Rush", blurb = ("Collect %d brass cogs on the way down."):format(target), mode = "CogRush", bots = 0, ratingRequired = base + RUNG[3], cogTarget = target, cogCount = target + 10 },
		{ id = t.id .. "_gates", trackId = t.id, name = "Gate Run", blurb = "Thread at least half the gates. A miss costs 4 seconds.", mode = "GateRun", bots = 0, ratingRequired = base + RUNG[4], timeLimit = t.timeLimit + 12, gates = 10 + t.world * 2, gatePenalty = 4 },
		{ id = t.id .. "_duel", trackId = t.id, name = "Duel", blurb = "One on one. No crowd to hide in.", mode = "Duel", bots = 1, ratingRequired = base + RUNG[5], rivalCruise = t.rivalCruise - 4 },
		{ id = t.id .. "_showdown", trackId = t.id, name = "Showdown: " .. rival.name, blurb = ("Win twice to earn %s paint."):format(rival.paintName), mode = "Showdown", bots = 1, ratingRequired = base + RUNG[6], rivalCruise = t.rivalCruise, rivalId = t.rivalId, winsNeeded = 2 },
	}
	ladders[t.id] = ladder
	for _, c in ladder do
		byId[c.id] = c
	end
end

local function ladderFor(trackId: string): { ChallengeDef }
	return ladders[trackId] or ladders[Tracks.DEFAULT]
end

return { byId = byId, ladderFor = ladderFor, DEFAULT = Tracks.DEFAULT .. "_race" }
