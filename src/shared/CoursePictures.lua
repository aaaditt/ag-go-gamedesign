--!strict
-- A photograph of each course, 16:9, by course id. Fill in an uploaded image's id, as
-- "rbxassetid://123" or just "123". "" means there is none yet: menus then show the drawn
-- road instead (CoursePreview.picture), so nothing else has to change.

local PICTURES: { [string]: string } = {
	-- Windmill Vale
	e1t1 = "", -- First Spill
	e1t2 = "", -- Millrace Coil
	e1t3 = "", -- The Big Wheel
	-- Kiln Canyon
	e2t1 = "", -- Clay Chute
	e2t2 = "", -- Chimney Stack
	e2t3 = "", -- Double Glaze
	-- Lantern Glacier
	e3t1 = "", -- Lamplighter Lane
	e3t2 = "", -- Icebreaker
	e3t3 = "", -- The Long Dark
	-- Stormglass Reef
	e4t1 = "", -- Tidepool Tumble
	e4t2 = "", -- Lightning Ladder
	e4t3 = "", -- Founders' Fall
}

local CoursePictures = {}

-- what an ImageLabel takes, or nil when there is no picture of this course
function CoursePictures.of(id: string): string?
	local picture = PICTURES[id]
	if not picture or picture == "" then
		return nil
	end
	return picture:match("^%d+$") and "rbxassetid://" .. picture or picture
end

return CoursePictures
