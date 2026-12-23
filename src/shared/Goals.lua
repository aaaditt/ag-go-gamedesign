--!strict
-- What to aim for next: the cheapest part you don't own yet, and the next event.

local Challenges = require(script.Parent:WaitForChild("Challenges"))
local KartParts = require(script.Parent:WaitForChild("KartParts"))
local Tracks = require(script.Parent:WaitForChild("Tracks"))
local K = require(script.Parent:WaitForChild("UIKit"))

local Goals = {}

function Goals.nextPart(player: Player): any
	local owned = K.json(player:GetAttribute("OwnedJson"))
	local best = nil
	for _, slot in KartParts.SLOTS do
		for _, part in KartParts.bySlot[slot] do
			if not owned[part.id] and (not best or part.cost < best.cost) then
				best = part
			end
		end
	end
	return best
end

-- the first event after `id` that this player may enter and hasn't got three stars in
function Goals.nextEvent(player: Player, id: string): Challenges.ChallengeDef?
	local all = player:GetAttribute("AdminUnlockAll") == true
	local rating = (player:GetAttribute("Rating") :: number?) or 0
	local total = (player:GetAttribute("TotalStars") :: number?) or 0
	local stars = K.json(player:GetAttribute("StarsJson"))
	local list, from = {}, 0
	for _, t in Tracks.list do
		if all or Tracks.worldUnlocked(t.world, total) then
			for _, def in Challenges.ladderFor(t.id) do
				table.insert(list, def)
				if def.id == id then
					from = #list
				end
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
Goals.FIRST_CLEAR = 300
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
