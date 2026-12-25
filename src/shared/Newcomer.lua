--!strict
-- Somebody who has never finished a race: their yard shows one thing to do (YardFirst).
-- And what comes after: the dock's buttons arrive one race at a time, each when it has
-- something to offer.

local K = require(script.Parent:WaitForChild("UIKit"))

local Newcomer = {}

-- false until the save is here: better a full yard for a moment than hiding a regular's
function Newcomer.is(player: Player): boolean
	if ((player:GetAttribute("Finishes") :: number?) or 0) > 0 then
		return false -- a first race with a lift sets no best time
	end
	return player:GetAttribute("BestTimesJson") ~= nil
		and next(K.json(player:GetAttribute("BestTimesJson"))) == nil
		and ((player:GetAttribute("TotalStars") :: number?) or 0) == 0
end

-- runs now, and again whenever the answer changes
function Newcomer.watch(player: Player, fn: (boolean) -> ())
	local last: boolean? = nil
	local function check()
		local now = Newcomer.is(player)
		if now ~= last then
			last = now
			fn(now)
		end
	end
	player:GetAttributeChangedSignal("BestTimesJson"):Connect(check)
	player:GetAttributeChangedSignal("TotalStars"):Connect(check)
	player:GetAttributeChangedSignal("Finishes"):Connect(check)
	check()
end

-- ============ the dock, step by step (docs/19, section 0 point 13) ============
export type Facts = {
	finishes: number,
	gadgets: number, -- how many are open to them
	mask: boolean, -- has at least one
	gifts: number, -- ready or collected today
	regular: boolean, -- had finished a race before this visit
	all: boolean, -- an admin with everything open
}
export type Steps = { courses: boolean, workshop: boolean, kit: boolean, rewards: boolean, shop: boolean, friend: boolean, invite: boolean }

function Newcomer.steps(f: Facts): Steps
	local begun = f.finishes >= 1 or f.regular or f.all
	return {
		courses = begun,
		workshop = begun,
		friend = begun, -- only shown while a friend is about
		-- regulars had this button from the start: nobody loses one
		kit = begun and (f.mask or f.gadgets >= 2 or f.regular or f.all),
		rewards = begun and (f.finishes >= 3 or f.gifts > 0 or f.all),
		invite = f.finishes >= 4 or f.regular or f.all,
		shop = f.finishes >= 5 or f.all,
	}
end

return Newcomer
