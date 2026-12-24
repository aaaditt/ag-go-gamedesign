--!strict
-- Somebody who has never finished a race. Their yard shows one thing to do (YardFirst).

local K = require(script.Parent:WaitForChild("UIKit"))

local Newcomer = {}

-- false until the save is here: better a full yard for a moment than hiding a regular's
function Newcomer.is(player: Player): boolean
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
	check()
end

return Newcomer
