--!strict
-- A photograph of each course, 16:9, by course id (the files are in docs/course-pictures). Fill in an uploaded image's id, as
-- "rbxassetid://123" or just "123". "" means there is none yet: menus then show the drawn
-- road instead (CoursePreview.picture), so nothing else has to change.

local PICTURES: { [string]: string } = {
	-- Windmill Vale
	e1t1 = "rbxassetid://99829775226313", -- First Spill
	e1t2 = "rbxassetid://78636930312295", -- Millrace Coil
	e1t3 = "rbxassetid://71948619352562", -- The Big Wheel
	-- Kiln Canyon
	e2t1 = "rbxassetid://104783217949579", -- Clay Chute
	e2t2 = "rbxassetid://103550936545812", -- Chimney Stack
	e2t3 = "rbxassetid://120090519102829", -- Double Glaze
	-- Lantern Glacier
	e3t1 = "rbxassetid://73188725220902", -- Lamplighter Lane
	e3t2 = "rbxassetid://71702018753076", -- Icebreaker
	e3t3 = "rbxassetid://73428691307475", -- The Long Dark
	-- Stormglass Reef
	e4t1 = "rbxassetid://100434699832827", -- Tidepool Tumble
	e4t2 = "rbxassetid://109242070719438", -- Lightning Ladder
	e4t3 = "rbxassetid://136502786720029", -- Founders' Fall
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
