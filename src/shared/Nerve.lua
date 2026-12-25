--!strict
-- What fills a mask's meter, and by how much (docs/19, 3.2). Rules only: MaskController
-- keeps the meter, and tools/masksim.py can run this file outside Roblox.

local Masks = require(script.Parent:WaitForChild("Masks"))

type Def = Masks.MaskDef
local N = Masks.NERVE

local Nerve = {}

-- what a race starts with
function Nerve.start(def: Def): number
	return def.start or N.start
end

function Nerve.add(have: number, more: number): number
	return math.clamp(have + more, 0, N.full)
end

function Nerve.isFull(have: number): boolean
	return have >= N.full
end

function Nerve.skid(def: Def, stage: number): number
	if stage == 1 and def.skid1 then
		return def.skid1
	end
	return N.skid[math.clamp(stage, 1, #N.skid)]
end

function Nerve.tricks(def: Def, count: number): number
	return (def.trick or N.trick) * math.clamp(count, 0, N.trickMost)
end

-- a long flight with no trick in it
function Nerve.air(seconds: number, tricked: boolean): number
	return seconds >= N.airTime and not tricked and N.air or 0
end

return Nerve
