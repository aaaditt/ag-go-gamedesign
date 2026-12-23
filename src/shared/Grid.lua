--!strict
-- Where everyone waits at the start line: five across, then a second row behind.
-- Players take the first places, bots the rest. x is studs right of the centre line,
-- z studs behind the front row.

local Grid = {}

Grid.SIZE = 8
local SLOTS = {
	Vector3.new(0, 0, 0),
	Vector3.new(-11, 0, 0),
	Vector3.new(11, 0, 0),
	Vector3.new(-22, 0, 0),
	Vector3.new(22, 0, 0),
	Vector3.new(-11, 0, 16),
	Vector3.new(11, 0, 16),
	Vector3.new(-22, 0, 16),
}

function Grid.slot(place: number): Vector3
	return SLOTS[math.clamp(place, 1, #SLOTS)]
end

return Grid
