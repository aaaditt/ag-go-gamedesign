--!strict
-- Which course a player is on. Several courses stand side by side in
-- workspace.Courses, one folder per course id; the server sets each player's CourseId.

local Tracks = require(script.Parent:WaitForChild("Tracks"))

local Course = {}

function Course.idOf(player: Player): string
	return (player:GetAttribute("CourseId") :: string?) or Tracks.DEFAULT
end

function Course.of(player: Player): Instance?
	local courses = workspace:FindFirstChild("Courses")
	return courses and courses:FindFirstChild(Course.idOf(player))
end

-- Clients: a course just loaded arrives over several frames. Waits until its driving
-- line is complete, so nothing gets built from half a road.
function Course.waitFor(id: string, timeout: number): Instance?
	local untilTime = os.clock() + timeout
	repeat
		local courses = workspace:FindFirstChild("Courses")
		local track = courses and courses:FindFirstChild(id)
		if track and track:FindFirstChild("FinishPad") then
			local line = track:FindFirstChild("DrivingLine")
			local marks = (track:GetAttribute("Marks") :: number?) or 0
			if marks == 0 or (line and #line:GetChildren() >= marks) then
				return track
			end
		end
		task.wait(0.1)
	until os.clock() > untilTime
	return nil
end

return Course
