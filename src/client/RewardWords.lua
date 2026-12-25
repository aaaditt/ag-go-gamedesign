--!strict
-- What a RewardFx message says, worked out apart from the screens that show it: the coins a
-- finish brought, its news without the coins, and what the next days bring.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Masks = require(Shared:WaitForChild("Masks"))
local Rewards = require(Shared:WaitForChild("Rewards"))
local Rivals = require(Shared:WaitForChild("Rivals"))

local RewardWords = {}

-- All that the wallet gained at a finish. The server's `coins` is the event alone. Jobs, week
-- goals and medal milestones (`medalCoins`) are only named in their lines, each with its "+n".
function RewardWords.paid(data: any): number
	local total = (data.coins or 0) + (data.rankCoins or 0)
	for _, list in { data.jobs or {}, data.week or {} } do
		for _, text in list do
			total += tonumber(text:match("%+(%d+)")) or 0
		end
	end
	return total
end

-- the same lines without their coins, which are in the total already
function RewardWords.bare(text: string): string
	return (text:gsub("[,:] %+%d+ coins%.$", "."):gsub(": %+%d+ more!$", "!"))
end

export type Ahead = { day: number, coins: number, mask: string?, paint: string?, finish: string? }
local LOOK = 60 -- days
-- The next day that brings more than coins, or simply tomorrow when no such day is left.
-- A mask they already have, by its rank, is nothing new.
function RewardWords.ahead(day: number, owned: { [string]: any }): Ahead
	for n = day + 1, day + LOOK do
		local visit = Rewards.visit(n)
		local mask = visit.mask and not owned[visit.mask] and visit.mask or nil
		if mask or visit.paint or visit.finish then
			return { day = n, coins = visit.coins, mask = mask, paint = visit.paint, finish = visit.finish }
		end
	end
	return { day = day + 1, coins = Rewards.visit(day + 1).coins }
end

-- what today brought besides its coins, a line each
function RewardWords.today(data: any): { string }
	local visit = Rewards.visit(data.daily)
	local lines = {}
	if #(data.masks or {}) > 1 then -- a single one has a plate of its own (RankUp)
		table.insert(lines, ("%d new masks! They're in your KIT."):format(#data.masks))
	end
	local paint, finish = Rivals.prizeById[visit.paint or ""], Masks.finishById[visit.finish or ""]
	if paint then
		table.insert(lines, ("%s paint"):format(paint.name) .. (paint.extra and (" and the %s"):format(paint.extra) or ""))
	end
	if finish then
		table.insert(lines, ("%s mask finish"):format(finish.name))
	end
	if (data.gifts or 0) > 0 then
		table.insert(lines, ("Gifts you left behind: +%d coins"):format(data.gifts))
	end
	for _, text in data.week or {} do
		table.insert(lines, text)
	end
	return lines
end

return RewardWords
