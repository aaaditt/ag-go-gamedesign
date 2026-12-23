--!strict
-- The one driving line everybody follows: bots, race positions, the progress strip,
-- prop placement and the autopilot. TrackGen publishes it as attachments under
-- Track.DrivingLine, INCLUDING vertical loops (respawn nodes skip those, so a line
-- built from them lets bots cut straight past every loop). Hand-made tracks without
-- a DrivingLine fall back to the respawn nodes.

local SplineUtil = require(script.Parent:WaitForChild("SplineUtil"))

local RaceLine = {}

RaceLine.HEIGHT = 4 -- studs from the road centre to the line, along the road's own up

function RaceLine.fromTrack(track: Instance?): SplineUtil.Spline?
	if not track then
		return nil
	end
	local source = track:FindFirstChild("DrivingLine")
	local perSegment = 4
	if not source then
		local nodes = track:FindFirstChild("RespawnNodes")
		source = nodes and nodes:FindFirstChild("NodeAnchor")
		perSegment = 8
	end
	if not source then
		return nil
	end
	local marks: { Attachment } = {}
	for _, child in source:GetChildren() do
		if child:IsA("Attachment") then
			table.insert(marks, child)
		end
	end
	if #marks < 2 then
		return nil
	end
	table.sort(marks, function(a, b)
		return a.Name < b.Name
	end)
	local points, ups = table.create(#marks), table.create(#marks)
	for i, mark in marks do
		points[i] = mark.WorldPosition
		ups[i] = mark.WorldCFrame.UpVector
	end
	return SplineUtil.new(points, perSegment, ups)
end

-- position and orientation on the line: looks along the road, up is the road's up
function RaceLine.frameAt(line: SplineUtil.Spline, d: number): CFrame
	local pos = line:PosAt(d)
	local tangent = line:TangentAt(math.min(d, line.total - 4.1))
	return CFrame.lookAt(pos, pos + tangent, line:UpAt(d))
end

return RaceLine
