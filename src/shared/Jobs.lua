--!strict
-- Three jobs a day: one easy, one medium, one hard. The server picks a player's three once a
-- day, saves which they are and counts them; missing a day costs nothing. All of them can be
-- done on the first course with a starter rig, except "two courses".

local RunService = game:GetService("RunService")

export type Job = { id: string, text: string, kind: string, goal: number, coins: number, level: number }

-- the order of the first eight matters to Jobs.before
local POOL: { Job } = {
	{ id = "podium", text = "Finish on the podium twice", kind = "podium", goal = 2, coins = 200, level = 3 },
	{ id = "win", text = "Win a Grand Race", kind = "win", goal = 1, coins = 200, level = 3 },
	{ id = "cogs", text = "Collect 30 cogs in Cog Rush", kind = "cogs", goal = 30, coins = 200, level = 3 },
	{ id = "gates", text = "Pass 15 gates in Gate Runs", kind = "gates", goal = 15, coins = 200, level = 3 },
	{ id = "gadgets", text = "Use 6 gadgets", kind = "gadget", goal = 6, coins = 150, level = 2 },
	{ id = "clock", text = "Beat the Clock once", kind = "clock", goal = 1, coins = 150, level = 2 },
	{ id = "courses", text = "Finish on 2 different courses", kind = "courses", goal = 2, coins = 150, level = 2 },
	{ id = "stars", text = "Earn 4 stars", kind = "stars", goal = 4, coins = 200, level = 2 },
	{ id = "mask", text = "Use your mask 5 times", kind = "mask", goal = 5, coins = 150, level = 2 },
}
local OLD_POOL = 8
local ALWAYS: Job = { id = "finish", text = "Finish 3 events", kind = "finish", goal = 3, coins = 150, level = 1 }

local Jobs = {}

Jobs.ALL_DONE = 300 -- extra for clearing all three
Jobs.COUNT = 3

Jobs.byId = { [ALWAYS.id] = ALWAYS } :: { [string]: Job }
for _, job in POOL do
	Jobs.byId[job.id] = job
end

-- In Studio, workspace.TestDayOffset moves the calendar on (the admin panel's "next day").
function Jobs.today(): number
	local day = math.floor(os.time() / 86400)
	if RunService:IsStudio() then
		local offset = workspace:GetAttribute("TestDayOffset")
		if type(offset) == "number" then
			day += math.floor(offset)
		end
	end
	return day
end

-- The day's three for somebody who has a mask, and has played a second course. Without them
-- the next job of the same level takes the place of the one they couldn't do.
function Jobs.forDay(day: number, hasMask: boolean?, twoCourses: boolean?): { Job }
	local rng = Random.new(day)
	local out = { ALWAYS }
	for level = 2, 3 do
		local all = {}
		for _, job in POOL do
			if job.level == level then
				table.insert(all, job)
			end
		end
		local at = rng:NextInteger(1, #all)
		while (all[at].id == "mask" and not hasMask) or (all[at].id == "courses" and not twoCourses) do
			at = at % #all + 1
		end
		table.insert(out, all[at])
	end
	return out
end

-- How the three were picked before they were saved: only for a day begun under that rule.
function Jobs.before(day: number): { string }
	local rng = Random.new(day)
	local a = rng:NextInteger(1, OLD_POOL)
	local b = (a + rng:NextInteger(1, OLD_POOL - 1) - 1) % OLD_POOL + 1
	return { ALWAYS.id, POOL[a].id, POOL[b].id }
end

return Jobs
