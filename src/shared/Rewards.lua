--!strict
-- What there is to come back for: gifts for time played, the week's goals, the calendar and
-- the rank road (docs/19). Only rules live here; DataService counts and pays. Missing a day
-- costs nothing.

local Shared = script.Parent
local Extras = require(Shared:WaitForChild("Extras"))
local Masks = require(Shared:WaitForChild("Masks"))
local Ranks = require(Shared:WaitForChild("Ranks"))
local Rivals = require(Shared:WaitForChild("Rivals"))

export type Gift = { minutes: number, coins: number }
export type Goal = { id: string, text: string, kind: string, goal: number, coins: number }
export type Day = { day: number, coins: number, paint: string?, finish: string?, mask: string? }
export type Step = { rank: number, coins: number, title: string?, mask: string?, finish: string?, topper: string? }

local Rewards = {}

Rewards.GIFTS = {
	{ minutes = 5, coins = 75 },
	{ minutes = 10, coins = 125 },
	{ minutes = 20, coins = 175 },
	{ minutes = 40, coins = 275 },
} :: { Gift }

-- `kind` is what DataService.workOn counts for the jobs
Rewards.WEEK = {
	{ id = "finish", text = "Finish 15 events", kind = "finish", goal = 15, coins = 300 },
	{ id = "stars", text = "Earn 15 stars", kind = "stars", goal = 15, coins = 300 },
	{ id = "podium", text = "Reach the podium 6 times", kind = "podium", goal = 6, coins = 300 },
	{ id = "weekly", text = "Finish on the course of the week 3 times", kind = "weekly", goal = 3, coins = 300 },
	{ id = "days", text = "Play on 3 days", kind = "days", goal = 3, coins = 300 },
} :: { Goal }
Rewards.WEEK_NEED = 3 -- any three bring the bonus
Rewards.WEEK_BONUS = 1000

Rewards.SEVENTH = 250 -- extra on every 7th visit

-- the week a day (Jobs.today()) is in; turns over on Monday, like WeeklyService
function Rewards.weekOf(day: number): number
	return math.floor((day - 4) / 7)
end

function Rewards.visit(n: number): Day
	local out: Day = { day = n, coins = 100 + 25 * math.min(n, 7) + (n % 7 == 0 and Rewards.SEVENTH or 0) }
	for _, p in Rivals.PRIZE_PAINTS do
		if p.days == n then
			out.paint = p.id
		end
	end
	for _, f in Masks.FINISHES do
		if f.days == n then
			out.finish = f.id
		end
	end
	for _, m in Masks.list do
		if m.days == n then
			out.mask = m.id
		end
	end
	return out
end

function Rewards.road(): { Step }
	local steps: { Step } = {}
	for rank = 2, Ranks.MAX do
		local title = Ranks.title(rank)
		local step: Step = { rank = rank, coins = Ranks.reward(rank), title = title ~= Ranks.title(rank - 1) and title or nil }
		for _, m in Masks.list do
			if m.rank == rank then
				step.mask = m.id
			end
		end
		for _, f in Masks.FINISHES do
			if f.rank == rank then
				step.finish = f.id
			end
		end
		for _, e in Extras.TOPPERS do
			if e.rank == rank then
				step.topper = e.id
			end
		end
		table.insert(steps, step)
	end
	return steps
end

-- coins of the gifts that are ready and not collected; `taken` is how many were
function Rewards.giftsReady(minutes: number, taken: number): (number, number)
	local n, coins = 0, 0
	for i, g in Rewards.GIFTS do
		if i > taken and minutes >= g.minutes then
			n += 1
			coins += g.coins
		end
	end
	return n, coins
end

return Rewards
