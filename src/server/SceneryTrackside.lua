--!strict
-- Finds the places beside the road where something big can stand and rush past the
-- player: upright road, away from jumps, loops, the start and the finish, and with no
-- other piece of road where the thing or its legs would be.

local RaceLine = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RaceLine"))

local EDGE = 35 -- studs from the middle of a road 56 wide; things start 4 further out, past rails, signs and flags
local MIDDLE = 16 -- a thing's middle, measured outwards from EDGE
-- marks on the driving line are about 17 studs apart
local ENDS_CLEAR = 8 -- marks kept free at the start and the finish
local GAP_CLEAR = 85 -- studs around the middle of a jump
local STRAIGHT = 3 -- marks each way that must be upright
local SAME_ROAD = 8 -- marks each way that count as the road it stands beside
local OWN_CLEAR, OTHER_CLEAR = 46, 66 -- from a thing's middle to the middle of a road
local BELOW, ABOVE = 260, 75 -- roads further under or over than this can't touch it
local MAX_SPOTS = 60 -- each is up to 15 parts
local APART = 40 -- between two things, where the road doubles back

local function flat(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local SceneryTrackside = {}
SceneryTrackside.MIDDLE = MIDDLE

function SceneryTrackside.spots(track: Instance, rng: Random): { CFrame }
	local spots: { CFrame } = {}
	local source = track:FindFirstChild("DrivingLine")
	if not source then
		return spots -- a hand-made course brings its own dressing
	end
	local named: { Attachment } = {}
	for _, child in source:GetChildren() do
		if child:IsA("Attachment") then
			table.insert(named, child)
		end
	end
	table.sort(named, function(a, b)
		return a.Name < b.Name
	end)
	local marks: { CFrame }, wider: { number } = {}, {}
	for i, a in named do
		marks[i] = a.WorldCFrame * CFrame.new(0, -RaceLine.HEIGHT, 0)
		wider[i] = math.max(((a:GetAttribute("Half") :: number?) or RaceLine.HALF) - RaceLine.HALF, 0)
	end
	-- shortcuts, the same way: nothing may stand on those
	local sideRoads: { Vector3 } = {}
	local forks = track:FindFirstChild("Forks")
	for _, a in forks and forks:GetDescendants() or {} do
		if a:IsA("Attachment") then
			table.insert(sideRoads, a.WorldPosition)
		end
	end
	local gaps: { Vector3 } = {}
	for _, child in track:GetChildren() do
		if child.Name == "GapMarker" and child:IsA("BasePart") then
			table.insert(gaps, child.Position)
		end
	end

	local function plain(i: number): boolean
		for j = math.max(1, i - STRAIGHT), math.min(#marks, i + STRAIGHT) do
			if marks[j].UpVector.Y < 0.9 then
				return false
			end
		end
		for _, gap in gaps do
			if flat(gap, marks[i].Position) < GAP_CLEAR then
				return false
			end
		end
		return true
	end

	local middles: { Vector3 } = {}
	local function free(i: number, middle: Vector3): boolean
		for j, mark in marks do
			local over = mark.Position.Y - middle.Y
			if over > -BELOW and over < ABOVE then
				local clear = OTHER_CLEAR
				if math.abs(j - i) <= SAME_ROAD then
					clear = OWN_CLEAR
				end
				if flat(mark.Position, middle) < clear then
					return false
				end
			end
		end
		for _, at in sideRoads do
			if flat(at, middle) < OWN_CLEAR and math.abs(at.Y - middle.Y) < BELOW then
				return false
			end
		end
		for _, other in middles do
			if flat(other, middle) < APART and math.abs(other.Y - middle.Y) < BELOW then
				return false
			end
		end
		return true
	end

	local side = 1
	local i = 1 + ENDS_CLEAR
	while i <= #marks - ENDS_CLEAR do
		local ahead = 1
		if plain(i) then
			-- mostly left, right, left, right, but not like clockwork
			if rng:NextNumber() < 0.3 then
				side = -side
			end
			local mark = marks[i]
			local forward = (mark.LookVector * Vector3.new(1, 0, 1)).Unit
			for _ = 1, 2 do
				-- facing back up the road on the left turns +X away from the road there too
				local at = CFrame.lookAlong(mark.Position, forward * side) * CFrame.new(EDGE + wider[i], 0, 0)
				local middle = (at * CFrame.new(MIDDLE, 0, 0)).Position
				side = -side
				if free(i, middle) then
					table.insert(spots, at)
					table.insert(middles, middle)
					ahead = rng:NextInteger(3, 4)
					break
				end
			end
		end
		i += ahead
	end
	while #spots > MAX_SPOTS do -- thin out all along, so the end isn't left bare
		table.remove(spots, rng:NextInteger(1, #spots))
	end
	return spots
end

return SceneryTrackside
