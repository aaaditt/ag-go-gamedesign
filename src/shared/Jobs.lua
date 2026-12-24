--!strict
-- Three jobs a day, the same three for everyone. The server counts them; missing a day
-- costs nothing.

export type Job = { id: string, text: string, kind: string, goal: number, coins: number }

local POOL: { Job } = {
	{ id = "podium", text = "Finish on the podium twice", kind = "podium", goal = 2, coins = 200 },
	{ id = "win", text = "Win a Grand Race", kind = "win", goal = 1, coins = 200 },
	{ id = "cogs", text = "Collect 30 cogs in Cog Rush", kind = "cogs", goal = 30, coins = 200 },
	{ id = "gates", text = "Pass 15 gates in Gate Runs", kind = "gates", goal = 15, coins = 200 },
	{ id = "gadgets", text = "Use 6 gadgets", kind = "gadget", goal = 6, coins = 150 },
	{ id = "clock", text = "Beat the Clock once", kind = "clock", goal = 1, coins = 150 },
	{ id = "courses", text = "Finish on 2 different courses", kind = "courses", goal = 2, coins = 150 },
	{ id = "stars", text = "Earn 4 stars", kind = "stars", goal = 4, coins = 200 },
}
local ALWAYS: Job = { id = "finish", text = "Finish 3 events", kind = "finish", goal = 3, coins = 150 }

local Jobs = {}

Jobs.ALL_DONE = 300 -- extra for clearing all three

function Jobs.today(): number
	return math.floor(os.time() / 86400)
end

function Jobs.forDay(day: number): { Job }
	local rng = Random.new(day)
	local a = rng:NextInteger(1, #POOL)
	local b = (a + rng:NextInteger(1, #POOL - 1) - 1) % #POOL + 1
	return { ALWAYS, POOL[a], POOL[b] }
end

return Jobs
