--!strict
-- What to aim for next: a part to buy, and the next event.

local Challenges = require(script.Parent:WaitForChild("Challenges"))
local KartParts = require(script.Parent:WaitForChild("KartParts"))
local Tracks = require(script.Parent:WaitForChild("Tracks"))
local K = require(script.Parent:WaitForChild("UIKit"))

local Goals = {}

-- How kindly a part treats somebody still learning: grip and pull help at once, top speed later
local KIND: { [string]: number } = { handling = 1.6, accel = 1.5, topSpeed = 1, drift = 0.7, tough = 0.7, air = 0.5 }
local function worth(part: any): number
	local sum = 0
	for stat, by in part.mods do
		sum += by * (KIND[stat] or 1)
	end
	return sum
end

-- the most helpful part you can pay for right now, or else the nearest one you can't
function Goals.nextPart(player: Player): any
	local owned = K.json(player:GetAttribute("OwnedJson"))
	local coins = (player:GetAttribute("Coins") :: number?) or 0
	local best = nil
	for _, slot in KartParts.SLOTS do
		for _, part in KartParts.bySlot[slot] do
			if owned[part.id] then
				continue
			end
			local can, had = part.cost <= coins, best ~= nil and best.cost <= coins
			if not best or (can and (not had or worth(part) > worth(best))) or (not can and not had and part.cost < best.cost) then
				best = part
			end
		end
	end
	return best
end

-- The order NEXT walks a world in: { course, event }. Never the same hill twice running, and
-- never two events without rivals before the first few races. The third course of a world
-- comes second: in the Vale it has the first loop.
local PLAYLIST = {
	{ 1, 1 }, { 3, 1 }, { 2, 1 }, { 1, 5 }, { 1, 6 }, { 2, 2 }, { 3, 4 }, { 1, 3 }, { 2, 5 },
	{ 3, 5 }, { 2, 6 }, { 1, 2 }, { 3, 2 }, { 2, 3 }, { 3, 6 }, { 1, 4 }, { 2, 4 }, { 3, 3 },
}

-- the first event after `id` that this player may enter and hasn't got three stars in
function Goals.nextEvent(player: Player, id: string): Challenges.ChallengeDef?
	local all = player:GetAttribute("AdminUnlockAll") == true
	local rating = (player:GetAttribute("Rating") :: number?) or 0
	local total = (player:GetAttribute("TotalStars") :: number?) or 0
	local stars = K.json(player:GetAttribute("StarsJson"))
	local list, from = {}, 0
	for w in Tracks.WORLDS do
		if all or Tracks.worldUnlocked(w, total) then
			for _, stop in PLAYLIST do
				for _, t in Tracks.list do
					if t.world == w and t.order == stop[1] then
						local def = Challenges.ladderFor(t.id)[stop[2]]
						table.insert(list, def)
						if def.id == id then
							from = #list
						end
					end
				end
			end
		end
	end
	-- one win into a Showdown: the second brings the rival's paint and hat
	local here = Challenges.byId[id]
	if here and here.mode == "Showdown" and stars[id] == 1 then
		return here
	end
	-- a world that has just opened comes before the rest of the old one
	for w = #Tracks.WORLDS, 2, -1 do
		for _, t in Tracks.list do
			local first = Challenges.byId[t.id .. "_race"]
			if t.world == w and t.order == 1 and first.id ~= id and (stars[first.id] or 0) == 0 and (all or (Tracks.worldUnlocked(w, total) and rating >= first.ratingRequired)) then
				return first
			end
		end
	end
	for step = 1, #list - 1 do
		local def = list[(from + step - 1) % #list + 1]
		if (all or rating >= def.ratingRequired) and (stars[def.id] or 0) < 3 then
			return def
		end
	end
	return nil
end

-- The most one run of this event can pay (win it, all three stars). Keep in step with the
-- finish handler in DataService. Clearing it the first time adds FIRST_CLEAR.
Goals.FIRST_CLEAR = 150
function Goals.topReward(def: Challenges.ChallengeDef): number
	if def.mode == "Showdown" then
		return 100 + 200 + 250 + 50 -- its stars count wins, so a run is paid for one
	elseif def.mode == "GrandRace" or def.mode == "Duel" then
		return 100 + 200 + 3 * 50
	end
	return 100 + 3 * 50
end

-- one line for the lobby
function Goals.line(player: Player): string
	local total = (player:GetAttribute("TotalStars") :: number?) or 0
	local coins = (player:GetAttribute("Coins") :: number?) or 0
	local part = Goals.nextPart(player)
	if part and coins >= part.cost then
		return ("You can afford the %s. It's in the Workshop."):format(part.name)
	end
	for i, world in Tracks.WORLDS do
		if not Tracks.worldUnlocked(i, total) then
			return ("%d more ★ opens %s"):format(world.stars - total, world.name)
		end
	end
	return part and ("%s coins to the %s"):format(K.comma(part.cost - coins), part.name) or "Every part owned. Now go and beat the best times."
end

return Goals
