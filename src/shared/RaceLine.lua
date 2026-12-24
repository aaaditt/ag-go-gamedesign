--!strict
-- The one driving line everybody follows: bots, race positions, the progress strip,
-- prop placement and the autopilot. TrackGen publishes it as attachments under
-- Track.DrivingLine, INCLUDING vertical loops (respawn nodes skip those, so a line
-- built from them lets bots cut straight past every loop). Hand-made tracks without
-- a DrivingLine fall back to the respawn nodes.
--
-- Shortcuts have lines of their own (Track.Forks). Distances down the course are always
-- measured on the main line, whichever way somebody went.

local SplineUtil = require(script.Parent:WaitForChild("SplineUtil"))

export type Fork = { line: SplineUtil.Spline, from: number, to: number }

local RaceLine = {}

RaceLine.HEIGHT = 4 -- studs from the road centre to the line, along the road's own up
RaceLine.HALF = 28 -- half the road's width where nothing else is said

local function fromMarks(source: Instance, perSegment: number, prefix: string): SplineUtil.Spline?
	local marks: { Attachment } = {}
	for _, child in source:GetChildren() do
		if child:IsA("Attachment") and child.Name:sub(1, #prefix) == prefix then
			table.insert(marks, child)
		end
	end
	if #marks < 2 then
		return nil
	end
	table.sort(marks, function(a, b)
		return a.Name < b.Name
	end)
	local points, ups, halves, curls = table.create(#marks), table.create(#marks), table.create(#marks), table.create(#marks)
	for i, mark in marks do
		points[i] = mark.WorldPosition
		ups[i] = mark.WorldCFrame.UpVector
		halves[i] = (mark:GetAttribute("Half") :: number?) or RaceLine.HALF
		curls[i] = (mark:GetAttribute("Curl") :: number?) or 0
	end
	return SplineUtil.new(points, perSegment, ups, halves, curls)
end

function RaceLine.fromTrack(track: Instance?): SplineUtil.Spline?
	if not track then
		return nil
	end
	local source = track:FindFirstChild("DrivingLine")
	if source then
		return fromMarks(source, 4, "L")
	end
	local nodes = track:FindFirstChild("RespawnNodes")
	source = nodes and nodes:FindFirstChild("NodeAnchor")
	return source and fromMarks(source, 8, "Node") or nil
end

function RaceLine.forksOf(track: Instance?, main: SplineUtil.Spline?): { Fork }
	local out: { Fork } = {}
	local folder = track and track:FindFirstChild("Forks")
	if not (folder and main) then
		return out
	end
	for _, source in folder:GetChildren() do
		local line = fromMarks(source, 3, "L")
		if line then
			local from, hint = main:NearestDist(line:PosAt(0))
			table.insert(out, { line = line, from = from, to = (main:NearestDist(line:PosAt(line.total), hint, 400)) })
		end
	end
	table.sort(out, function(a, b)
		return a.from < b.from
	end)
	return out
end

-- position and orientation on the line: looks along the road, up is the road's up
function RaceLine.frameAt(line: SplineUtil.Spline, d: number): CFrame
	local pos = line:PosAt(d)
	local tangent = line:TangentAt(math.min(d, line.total - 4.1))
	return CFrame.lookAt(pos, pos + tangent, line:UpAt(d))
end

-- `side` studs across the road from a frame on the line: round the wall where it curls up
local TOP = 1.5
function RaceLine.across(frame: CFrame, side: number, curl: number): CFrame
	if curl < 0.001 then
		return frame * CFrame.new(side, 0, 0)
	end
	local a = side * curl
	return frame
		* CFrame.new(math.sin(a) / curl, TOP - RaceLine.HEIGHT + (1 - math.cos(a)) / curl, 0)
		* CFrame.Angles(0, 0, a)
		* CFrame.new(0, RaceLine.HEIGHT - TOP, 0)
end

-- the other way round: how far across the road a point is, and the way "right" points there
function RaceLine.sideOf(frame: CFrame, curl: number, at: Vector3): (number, Vector3)
	local p = frame:PointToObjectSpace(at)
	if curl < 0.001 then
		return p.X, frame.RightVector
	end
	local a = math.atan2(p.X, 1 / curl - (p.Y + RaceLine.HEIGHT - TOP))
	return a / curl, frame.RightVector * math.cos(a) + frame.UpVector * math.sin(a)
end

-- the shortcut that runs beside distance `d`, if any, and how far down it that is
function RaceLine.forkAt(forks: { Fork }, d: number): (Fork?, number, number)
	for i, fork in forks do
		if d >= fork.from and d <= fork.to then
			return fork, fork.line.total * (d - fork.from) / math.max(fork.to - fork.from, 1), i
		end
	end
	return nil, 0, 0
end

-- how far along the driving line each checkpoint is
function RaceLine.distsOf(places: { Vector3 }, line: SplineUtil.Spline?): { number }
	local out: { number } = {}
	local hint = 1
	for i, at in places do
		if line then
			out[i], hint = line:NearestDist(at, hint, #line.samples)
		else
			out[i] = math.huge
		end
	end
	return out
end

-- The most road anybody covers in that time, with room to spare. Roads pass over and under
-- themselves, so the nearest checkpoint may be one that is a whole coil further on.
function RaceLine.couldDrive(seconds: number): number
	return 130 + 170 * seconds
end

return RaceLine
