--!strict
-- What racers in one heat tell each other about their rigs, one word at a time: a trick, a
-- landing, a boost. Looks only. The server passes on these words and no others.

local RigMoments = {}

RigMoments.TRICKS = { rollLeft = true, rollRight = true, front = true, back = true }
RigMoments.BOOSTS = { boost0 = 0, boost1 = 1, boost2 = 2, boost3 = 3 } -- by skid stage; 0 is a pad or a gadget

local known: { [string]: boolean } = { land = true, slam = true }
for name in RigMoments.TRICKS do
	known[name] = true
end
for name in RigMoments.BOOSTS do
	known[name] = true
end
RigMoments.KNOWN = known -- "launch" is not here: only the server says that

local MOST = 4
-- true when one more may go: never more than MOST in any `seconds`
function RigMoments.limiter(seconds: number): () -> boolean
	local times = table.create(MOST, -math.huge)
	local oldest = 1
	return function()
		local now = os.clock()
		if now - times[oldest] < seconds then
			return false
		end
		times[oldest] = now
		oldest = oldest % MOST + 1
		return true
	end
end

return RigMoments
