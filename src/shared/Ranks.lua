--!strict
-- Ranks 1 to 50. Every event adds XP; the rank follows from the total, so only the
-- total is saved. Money never buys XP.

local Challenges = require(script.Parent:WaitForChild("Challenges"))

local Ranks = {}

Ranks.MAX = 50

-- { first rank with it, title }
local TITLES: { { any } } = {
	{ 1, "Shed Tinkerer" },
	{ 4, "Bolt Sorter" },
	{ 8, "Spring Winder" },
	{ 12, "Kettle Whisperer" },
	{ 16, "Cogsmith" },
	{ 20, "Rig Wright" },
	{ 25, "Gadgeteer" },
	{ 30, "Steam Engineer" },
	{ 35, "Hill Surveyor" },
	{ 40, "Master Mechanic" },
	{ 45, "Chief Inventor" },
	{ 50, "Grand Tumbler" },
}

-- XP from one rank to the next: about one event at the start, about fifteen at the end
function Ranks.need(rank: number): number
	local n = rank - 1
	return math.floor((100 + 25 * n + 1.2 * n * n) / 10 + 0.5) * 10
end

function Ranks.title(rank: number): string
	local title = TITLES[1][2]
	for _, row in TITLES do
		if rank >= row[1] then
			title = row[2]
		end
	end
	return title
end

-- rank, XP into it, XP it takes. At the top the bar stays full.
function Ranks.at(xp: number): (number, number, number)
	local left = math.max(xp, 0)
	for rank = 1, Ranks.MAX - 1 do
		local need = Ranks.need(rank)
		if left < need then
			return rank, left, need
		end
		left -= need
	end
	local need = Ranks.need(Ranks.MAX - 1)
	return Ranks.MAX, need, need
end

-- coins for reaching a rank; every tenth is a big one
function Ranks.reward(rank: number): number
	return 100 + 20 * rank + (rank % 10 == 0 and 500 or 0)
end

local PLACE_XP = { 60, 40, 25 }

-- harder events (the ones that ask for a better rig) are worth up to about double
function Ranks.eventXp(def: Challenges.ChallengeDef, success: boolean, place: number?, stars: number, firstClear: boolean): number
	if not success then
		return 10
	end
	local xp = 40 + (place and PLACE_XP[place] or 0) + stars * 20 + (firstClear and 100 or 0)
	return math.floor(xp * (1 + def.ratingRequired / 300) + 0.5)
end

-- for saves from before ranks: what their clears would have earned
function Ranks.fromStars(stars: { [string]: number }): number
	local xp = 0
	for id, n in stars do
		local def = Challenges.byId[id]
		if def and n > 0 then
			xp += Ranks.eventXp(def, true, nil, n, true)
		end
	end
	return xp
end

return Ranks
