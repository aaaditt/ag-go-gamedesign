--!strict
-- What you see from each start line: one huge landmark straight ahead that says what the
-- ride is about. Its middle stands at the height of the start, between the gate's two
-- towers, 800 to 1,300 studs off, and well away from every stretch of road (tracklint's map
-- shows where there is room). SceneryGen keeps the hills out of the way.
-- Budget: 60 parts and two turning things a course. No shadows: they are too far off.

local Kit = require(script.Parent:WaitForChild("SceneryKit"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))
local Shapes = require(script.Parent:WaitForChild("SceneryShapes"))

local bar, bend = Shapes.bar, Shapes.bend
local ellipsoid, spinner = Kit.ellipsoid, Kit.spinner
local BALL, CYL, WEDGE = Kit.BALL, Kit.CYL, Kit.WEDGE
local M = Enum.Material
local PLAIN, NEON = M.SmoothPlastic, M.Neon
local v3 = Vector3.new
local rgb = Color3.fromRGB
local FACING = CFrame.Angles(0, math.rad(90), 0) -- turns a cylinder's flat end to the start line

local CREAM, BRASS, WOOD = rgb(250, 238, 212), rgb(222, 170, 72), rgb(110, 78, 54)
local CORAL, TEAL, GLOW = rgb(214, 88, 58), rgb(38, 142, 136), rgb(255, 196, 104)
local BRICK, DARK, FIRE = rgb(196, 88, 60), rgb(140, 62, 52), rgb(255, 150, 60)
local SNOW, ICE, IRON = rgb(226, 234, 250), rgb(118, 176, 240), rgb(46, 48, 68)
local PINK, VIOLET, SPARK = rgb(255, 120, 186), rgb(160, 132, 255), rgb(196, 226, 255)

-- `at` is the landmark's middle, level, +Z towards the start line; `foot` is how high the
-- bottom of the valley lies from there (a long way down)
type Builder = (folder: Folder, at: CFrame, foot: number) -> ()

local function box(folder: Folder, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	return Kit.decor(folder, size, cf, color, material or PLAIN)
end
-- an upright drum between two heights
local function drum(folder: Folder, at: CFrame, from: number, to: number, wide: number, color: Color3, material: Enum.Material?): Part
	return Kit.decor(folder, v3(to - from, wide, wide), at * CFrame.new(0, (from + to) / 2, 0) * Kit.UP, color, material or PLAIN, CYL)
end
-- a round plate that faces the start line
local function plate(folder: Folder, cf: CFrame, thick: number, wide: number, color: Color3, material: Enum.Material?): Part
	return Kit.decor(folder, v3(thick, wide, wide), cf * FACING, color, material or PLAIN, CYL)
end
-- a hoop that faces the start line
local function hoop(folder: Folder, cf: CFrame, radius: number, count: number, thick: number, deep: number, colors: { Color3 }, material: Enum.Material?): { BasePart }
	local out: { BasePart } = {}
	local long = 2 * (radius + thick / 2) * math.tan(math.pi / count)
	for i = 1, count do
		local spot = cf * CFrame.Angles(0, 0, 2 * math.pi * i / count) * CFrame.new(0, radius, 0)
		table.insert(out, box(folder, v3(long, thick, deep), spot, colors[i % #colors + 1], material))
	end
	return out
end
-- a tower of drums, wide at the foot, in two colours
local function tower(folder: Folder, at: CFrame, from: number, to: number, wide: number, top: number, count: number, a: Color3, b: Color3)
	local each = (to - from) / count
	for i = 0, count - 1 do
		drum(folder, at, from + i * each, from + (i + 1) * each, wide + (top - wide) * i / math.max(count - 1, 1), i % 2 == 0 and a or b)
	end
end
-- the invisible middle of something that turns
local function pin(folder: Folder, cf: CFrame): Part
	local p = box(folder, Vector3.one, cf, BRASS)
	p.Transparency = 1
	return p
end

local function bottleKiln(folder: Folder, at: CFrame, foot: number, k: number, glaze: Color3, dark: Color3)
	drum(folder, at, foot, -90 * k, 150 * k, DARK)
	for i, w in { 164, 172, 160, 128, 92, 66 } do
		drum(folder, at, (i * 36 - 126) * k, (i * 36 - 90) * k, w * k, i % 2 == 0 and glaze or dark)
	end
	drum(folder, at, 126 * k, 138 * k, 84 * k, CREAM)
	drum(folder, at, 138 * k, 142 * k, 62 * k, FIRE, NEON)
	-- the fire door, and the spy holes over it
	plate(folder, at * CFrame.new(0, -48 * k, 78 * k), 24 * k, 62 * k, FIRE, NEON)
	box(folder, v3(90, 8, 8) * k, at * CFrame.new(0, 22 * k, 78 * k), FIRE, NEON)
end

local BUILD: { [string]: Builder } = {}

-- ============ Windmill Vale ============
-- the greatest windmill in the Vale
BUILD.e1t1 = function(folder, at, foot)
	tower(folder, at, foot, 14, 180, 108, 7, CREAM, TEAL)
	drum(folder, at, -112, -100, 190, WOOD)
	ellipsoid(folder, v3(130, 120, 136), at * CFrame.new(0, 20, 0), CORAL, PLAIN)
	for _, y in { -74, -150, -230 } do
		box(folder, v3(24, 36, 8), at * CFrame.new(0, y, 58 - y * 0.06), GLOW, NEON)
	end
	local face = at * CFrame.new(0, 16, 84)
	plate(folder, at * CFrame.new(0, 16, 62), 46, 22, WOOD)
	local hub = Kit.decor(folder, Vector3.one * 42, face, BRASS, PLAIN, BALL)
	local parts: { BasePart } = {}
	for k = 0, 1 do
		table.insert(parts, box(folder, v3(10, 460, 7), face * CFrame.Angles(0, 0, k * math.pi / 2), WOOD))
	end
	for k = 0, 3 do
		local arm = face * CFrame.Angles(0, 0, k * math.pi / 2)
		table.insert(parts, box(folder, v3(56, 168, 3), arm * CFrame.new(32, 134, 0), k % 2 == 0 and TEAL or CORAL))
		table.insert(parts, box(folder, v3(58, 9, 5), arm * CFrame.new(32, 134, 0), CREAM))
		table.insert(parts, box(folder, v3(60, 8, 5), arm * CFrame.new(32, 221, 0), CREAM))
	end
	spinner(folder, hub, parts, Vector3.zAxis, 0.38)
	-- two of its children, further down the hill
	for _, side in { -1, 1 } do
		local small = at * CFrame.new(side * 136, -190, -40)
		drum(folder, small, foot + 190, 0, 44, side < 0 and TEAL or CREAM)
		Kit.decor(folder, Vector3.one * 50, small, CORAL, PLAIN, BALL)
		for k = 0, 1 do
			box(folder, v3(12, 150, 3), small * CFrame.new(0, 0, 32) * CFrame.Angles(0, 0, (k + 0.3) * math.pi / 2), CREAM)
		end
	end
end

-- a mill wheel as high as a hill, with a river falling on it
BUILD.e1t2 = function(folder, at, foot)
	local stone, water, foam = rgb(184, 166, 138), rgb(70, 176, 184), rgb(226, 246, 242)
	local parts = hoop(folder, at, 140, 16, 18, 40, { CORAL, CREAM })
	for k = 0, 3 do
		table.insert(parts, box(folder, v3(10, 280, 12), at * CFrame.Angles(0, 0, k * math.pi / 4), WOOD))
	end
	for k = 0, 7 do
		table.insert(parts, box(folder, v3(8, 34, 48), at * CFrame.Angles(0, 0, (k + 0.5) * math.pi / 4) * CFrame.new(0, 156, 0), WOOD))
	end
	spinner(folder, plate(folder, at, 60, 44, BRASS), parts, Vector3.xAxis, -0.3)
	-- the piers it hangs between, and the aqueduct over it
	for _, side in { -1, 1 } do
		box(folder, v3(34, 190 - foot, 60), at * CFrame.new(side * 208, (190 + foot) / 2, 0), stone)
		box(folder, v3(46, 14, 72), at * CFrame.new(side * 208, 150, 0), CREAM)
	end
	box(folder, v3(40, 170 - foot, 30), at * CFrame.new(0, (foot - 170) / 2 + 85, -52), stone)
	box(folder, v3(470, 20, 64), at * CFrame.new(0, 192, 0), stone)
	box(folder, v3(470, 6, 50), at * CFrame.new(0, 205, 0), water)
	-- the fall runs off the end, all the way down
	box(folder, v3(58, 205 - foot, 10), at * CFrame.new(146, (205 + foot) / 2, 34), water)
	for i = -1, 1 do
		box(folder, v3(6, 196 - foot, 12), at * CFrame.new(146 + i * 17, (196 + foot) / 2, 35), foam)
	end
end

-- the fair's giant wheel, with the lights on
BUILD.e1t3 = function(folder, at, foot)
	local coats = { CORAL, TEAL, BRASS, rgb(148, 88, 138) }
	local parts = hoop(folder, at, 148, 16, 9, 26, { CREAM, CORAL })
	for k = 0, 3 do
		table.insert(parts, box(folder, v3(7, 290, 8), at * CFrame.Angles(0, 0, k * math.pi / 4), k % 2 == 0 and CREAM or BRASS))
	end
	for k = 0, 7 do
		local spot = at * CFrame.Angles(0, 0, k * math.pi / 4) * CFrame.new(0, 148, 0)
		table.insert(parts, plate(folder, spot, 34, 42, coats[k % 4 + 1]))
		table.insert(parts, plate(folder, spot, 38, 20, GLOW, NEON))
	end
	spinner(folder, plate(folder, at, 44, 46, GLOW, NEON), parts, Vector3.xAxis, 0.3)
	for _, side in { -1, 1 } do
		bar(folder, at, v3(0, 0, -24), v3(side * 130, -190, -24), 16, CORAL, PLAIN)
	end
	drum(folder, at, foot, -190, 210, WOOD)
	drum(folder, at, -190, -182, 312, CREAM)
	for i, side in { -1, 1 } do -- tents on the platform
		local tent = at * CFrame.new(side * 100, 0, 60)
		drum(folder, tent, -182, -150, 62, CREAM)
		drum(folder, tent, -150, -138, 70, coats[i])
		drum(folder, tent, -138, -122, 44, CREAM)
		drum(folder, tent, -122, -104, 20, coats[i])
	end
end

-- ============ Kiln Canyon ============
-- a pot the size of a palace, turning on its wheel
BUILD.e2t1 = function(folder, at, foot)
	local teal, wet = rgb(52, 178, 176), rgb(204, 98, 62)
	drum(folder, at, foot, -170, 120, DARK)
	drum(folder, at, -170, -156, 210, BRASS)
	local disc = drum(folder, at, -150, -132, 290, WOOD)
	local on: { BasePart } = {}
	for i, w in { 120, 176, 214, 226, 208, 164, 112, 92, 128 } do
		table.insert(on, drum(folder, at, -160 + i * 28, -131 + i * 28, w, i % 4 == 0 and CREAM or i % 2 == 0 and teal or wet))
	end
	for k = 0, 2 do -- painted diamonds, so that you see it turn
		table.insert(on, box(folder, v3(50, 50, 230), at * CFrame.new(0, -34, 0) * CFrame.Angles(0, k * math.pi / 3, math.pi / 4), k == 0 and BRASS or CREAM))
	end
	for _, side in { -1, 1 } do
		table.insert(on, bar(folder, at, v3(side * 52, 78, 0), v3(side * 122, 50, 0), 18, teal, PLAIN))
		table.insert(on, bar(folder, at, v3(side * 122, 50, 0), v3(side * 104, -20, 0), 18, teal, PLAIN))
	end
	spinner(folder, disc, on, Vector3.xAxis, 0.5)
	-- buttes on both sides, in layers
	for _, side in { -1, 1 } do
		local butte = at * CFrame.new(side * 250, 0, -60)
		tower(folder, butte, foot, side < 0 and 40 or -30, 170, 110, 5, BRICK, rgb(226, 150, 100))
	end
end

-- three chimneys, all alight
BUILD.e2t2 = function(folder, at, foot)
	for i, s in { { -92, 60, 66, -30 }, { 0, 170, 84, 0 }, { 88, 20, 58, 30 } } do
		local x, top, wide = s[1], s[2], s[3]
		local stack = at * CFrame.new(x, 0, s[4])
		tower(folder, stack, foot, top, wide * 1.5, wide, 8, BRICK, i == 2 and CREAM or DARK)
		drum(folder, stack, top, top + 14, wide * 1.35, CREAM)
		drum(folder, stack, top + 14, top + 18, wide * 0.9, FIRE, NEON)
		box(folder, v3(14, 60, 6), stack * CFrame.new(0, top - 70, wide * 0.56), FIRE, NEON)
	end
	-- a crown of vanes over the tallest
	local crown = at * CFrame.new(0, 206, 0)
	local vanes: { BasePart } = {}
	for k = 0, 5 do
		table.insert(vanes, box(folder, v3(8, 34, 54), crown * CFrame.Angles(0, k * math.pi / 3, 0) * CFrame.new(0, 0, 40) * CFrame.Angles(0, 0.6, 0), k % 2 == 0 and rgb(52, 178, 176) or BRASS))
	end
	spinner(folder, drum(folder, crown, -20, 24, 26, BRASS), vanes, Vector3.xAxis, 0.9)
end

-- the twin kilns, one of each glaze, and pots going round between them
BUILD.e2t3 = function(folder, at, foot)
	local teal, amber = rgb(52, 178, 176), rgb(232, 146, 52)
	bottleKiln(folder, at * CFrame.new(-84, 0, 0), foot, 0.94, teal, rgb(30, 116, 124))
	bottleKiln(folder, at * CFrame.new(84, -30, -20), foot + 30, 0.86, amber, rgb(176, 88, 40))
	local ride = at * CFrame.new(0, 40, 92)
	local pots: { BasePart } = {}
	for k = 0, 7 do
		local spot = ride * CFrame.Angles(0, 0, k * math.pi / 4) * CFrame.new(0, 78, 0)
		table.insert(pots, Kit.decor(folder, Vector3.one * 30, spot, k % 2 == 0 and teal or amber, PLAIN, BALL))
	end
	for k = 0, 3 do
		table.insert(pots, box(folder, v3(5, 156, 5), ride * CFrame.Angles(0, 0, k * math.pi / 4), CREAM))
	end
	spinner(folder, plate(folder, ride, 16, 34, BRASS), pots, Vector3.xAxis, 0.45)
end

-- ============ Lantern Glacier ============
-- a paper lantern on a crook, as big as a church
BUILD.e3t1 = function(folder, at, foot)
	local paper, pale, gold = rgb(255, 170, 88), rgb(255, 212, 146), rgb(255, 200, 112)
	local crook = at * CFrame.new(118, 0, -30)
	drum(folder, crook, foot, -120, 120, rgb(96, 110, 156))
	drum(folder, crook, -120, -108, 140, SNOW)
	drum(folder, crook, -108, 120, 20, IRON)
	bend(folder, at, { v3(118, 116, -30), v3(98, 166, -24), v3(56, 192, -12), v3(14, 180, 0), v3(0, 140, 0) }, 18, 12, IRON, PLAIN)
	for i, w in { 92, 138, 164, 164, 138, 92 } do
		drum(folder, at, -154 + i * 34, -120 + i * 34, w, i % 2 == 0 and paper or pale, NEON).Transparency = 0.12
	end
	for i = 0, 6 do -- the ribs
		drum(folder, at, -123 + i * 34, -117 + i * 34, 168 - math.abs(i - 3) ^ 2 * 8, i % 6 == 0 and BRASS or DARK)
	end
	drum(folder, at, 86, 112, 56, IRON)
	drum(folder, at, -150, -120, 44, IRON)
	drum(folder, at, -208, -150, 14, CORAL)
	-- moths of light go round it
	local moths: { BasePart } = {}
	for k = 0, 5 do
		table.insert(moths, Kit.decor(folder, Vector3.one * 16, at * CFrame.Angles(0, k * math.pi / 3, 0) * CFrame.new(0, (k % 3) * 44 - 50, 132), gold, NEON, BALL))
	end
	spinner(folder, pin(folder, at), moths, Vector3.yAxis, 0.3)
end

-- a ship the ice has lifted clean out of the sea
BUILD.e3t2 = function(folder, at, foot)
	local timber, sail, lamp = rgb(150, 88, 56), rgb(236, 222, 204), rgb(255, 190, 100)
	drum(folder, at, foot, -130, 190, rgb(96, 140, 206))
	ellipsoid(folder, v3(330, 90, 200), at * CFrame.new(0, -128, 0), ICE, PLAIN)
	ellipsoid(folder, v3(300, 40, 180), at * CFrame.new(0, -100, 0), SNOW, PLAIN)
	-- she lies broadside to the start line, bow up
	local ship = at * CFrame.new(0, -52, 10) * CFrame.Angles(0, -0.35, 0.14)
	box(folder, v3(200, 44, 62), ship, timber)
	box(folder, v3(190, 30, 40), ship * CFrame.new(0, -34, 0), IRON)
	for _, side in { -1, 1 } do -- each cheek of the bow is a wedge lying on its side
		Kit.decor(folder, v3(44, 31, 70), ship * CFrame.fromMatrix(v3(135, 0, side * 15.5), v3(0, -side, 0), v3(0, 0, side), v3(-1, 0, 0)), timber, PLAIN, WEDGE)
	end
	box(folder, v3(206, 6, 66), ship * CFrame.new(0, 22, 0), BRASS)
	box(folder, v3(54, 40, 60), ship * CFrame.new(-74, 42, 0), timber)
	box(folder, v3(58, 6, 66), ship * CFrame.new(-74, 64, 0), BRASS)
	for i = 0, 2 do
		box(folder, v3(13, 15, 64), ship * CFrame.new(-92 + i * 18, 42, 0), lamp, NEON)
	end
	bar(folder, ship, v3(150, 18, 0), v3(226, 56, 0), 8, IRON, PLAIN)
	for i, x in { -52, 18, 88 } do
		local tall = i == 2 and 230 or 185
		bar(folder, ship, v3(x, 20, 0), v3(x, tall, 0), 9, IRON, PLAIN)
		for k = 0, 1 do
			local wide = (i == 2 and 74 or 60) - k * 18
			box(folder, v3(wide, 58, 5), ship * CFrame.new(x, tall - 104 + k * 66, 8), sail)
			box(folder, v3(wide + 12, 5, 6), ship * CFrame.new(x, tall - 74 + k * 66, 6), IRON)
		end
	end
	-- the lookout's lamp still sweeps the sky
	local top = ship * CFrame.new(18, 238, 0)
	local beam = box(folder, v3(190, 7, 7), top, rgb(255, 228, 170), NEON)
	beam.Transparency = 0.55
	spinner(folder, Kit.decor(folder, Vector3.one * 20, top, lamp, NEON, BALL), { beam }, Vector3.yAxis, 0.5)
	for i, x in { -170, 168, 130 } do -- ice has come up all round her
		local spike = at * CFrame.new(x, 0, i == 3 and 74 or -20) * CFrame.Angles(0, i, (x < 0 and 0.2 or -0.2))
		box(folder, v3(34, 150, 34), spike * CFrame.new(0, -90, 0), ICE)
		Kit.decor(folder, v3(34, 50, 34), spike * CFrame.new(0, 10, 0), SNOW, PLAIN, WEDGE)
	end
end

-- the paper moon, inside a ring of light
BUILD.e3t3 = function(folder, at, foot)
	local pale, shade = rgb(255, 232, 186), rgb(226, 190, 146)
	Kit.decor(folder, Vector3.one * 210, at * CFrame.new(0, 10, -20), pale, NEON, BALL).Transparency = 0.08
	for _, c in { { -40, 50, 44 }, { 34, 14, 58 }, { -26, -42, 36 }, { 54, 62, 26 }, { 22, -56, 24 } } do
		local x, y = c[1], c[2]
		plate(folder, at * CFrame.new(x, y + 10, math.sqrt(105 ^ 2 - x * x - y * y) - 22), 5, c[3], shade)
	end
	local ring = hoop(folder, at * CFrame.new(0, 10, 0), 152, 20, 9, 12, { rgb(96, 255, 178), VIOLET, SPARK, VIOLET }, NEON)
	spinner(folder, pin(folder, at * CFrame.new(0, 10, 0)), ring, Vector3.zAxis, 0.22)
	-- two hands of ice hold it up
	drum(folder, at, math.min(foot, -300), -250, 170, rgb(66, 98, 164))
	for _, side in { -1, 1 } do
		bend(folder, at, { v3(side * 40, -270, -10), v3(side * 150, -190, -10), v3(side * 186, -70, -10), v3(side * 172, 30, -10) }, 44, 16, ICE, PLAIN)
		Kit.decor(folder, v3(18, 60, 18), at * CFrame.new(side * 168, 58, -10) * CFrame.Angles(0, 0, side * 0.12), SNOW, PLAIN, WEDGE)
	end
end

-- ============ Stormglass Reef ============
-- a cousin of the Old Lantern-Jaw, leaping
BUILD.e4t1 = function(folder, at, foot)
	local skin, belly, bone = rgb(70, 150, 176), rgb(255, 196, 176), rgb(236, 226, 206)
	local fish = at * CFrame.Angles(0, -0.5, 0.42) -- nose up to the right, turned a little this way
	ellipsoid(folder, v3(250, 132, 110), fish, skin, PLAIN)
	ellipsoid(folder, v3(210, 92, 100), fish * CFrame.new(8, -26, 0), belly, PLAIN)
	ellipsoid(folder, v3(70, 58, 84), fish * CFrame.new(100, 4, 0), rgb(120, 36, 72), PLAIN) -- the open mouth
	ellipsoid(folder, v3(96, 34, 96), fish * CFrame.new(88, 36, 0) * CFrame.Angles(0, 0, 0.3), skin, PLAIN)
	ellipsoid(folder, v3(110, 30, 100), fish * CFrame.new(88, -36, 0) * CFrame.Angles(0, 0, -0.35), skin, PLAIN)
	for i = -2, 2 do
		for _, side in { -1, 1 } do
			local flip = CFrame.Angles(0, 0, side > 0 and math.pi or 0)
			Kit.decor(folder, v3(12, 24, 12), fish * CFrame.new(118 - math.abs(i) * 8, side * 24, i * 17) * flip, bone, PLAIN, WEDGE)
		end
	end
	for _, side in { -1, 1 } do
		Kit.decor(folder, Vector3.one * 30, fish * CFrame.new(58, 34, side * 44), rgb(255, 240, 190), NEON, BALL)
		Kit.decor(folder, Vector3.one * 16, fish * CFrame.new(64, 36, side * 54), IRON, PLAIN, BALL)
		Kit.decor(folder, v3(8, 62, 74), fish * CFrame.new(-8, -34, side * 66) * CFrame.Angles(side * 0.7, 0.4, 0), CORAL, PLAIN, WEDGE)
		-- the two halves of the tail
		ellipsoid(folder, v3(110, 38, 14), fish * CFrame.new(-156, side * 34, 0) * CFrame.Angles(0, 0, -side * 0.75), CORAL, PLAIN)
	end
	for i = 0, 3 do -- a comb of fins along the back
		box(folder, v3(26, 46 - i * 6, 7), fish * CFrame.new(28 - i * 34, 74 - i * 9, 0) * CFrame.Angles(0, 0, 0.5), CORAL)
	end
	bend(folder, fish, { v3(72, 56, 0), v3(92, 112, 0), v3(138, 124, 0), v3(166, 92, 0) }, 8, 5, skin, PLAIN)
	Kit.decor(folder, Vector3.one * 36, fish * CFrame.new(168, 76, 0), rgb(255, 214, 120), NEON, BALL)
	-- the column of water it came out of
	local each = (-90 - foot) / 3
	for i, w in { 150, 112, 78 } do
		drum(folder, at * CFrame.new(-96, 0, 0), foot + (i - 1) * each, foot + i * each, w, i == 2 and rgb(110, 200, 214) or rgb(58, 112, 176))
	end
	local spray: { BasePart } = {}
	for k = 0, 7 do
		table.insert(spray, Kit.decor(folder, Vector3.one * (k % 2 == 0 and 34 or 22), at * CFrame.new(-96, -104 + k % 3 * 16, 0) * CFrame.Angles(0, k * math.pi / 4, 0) * CFrame.new(0, 0, 66), rgb(226, 246, 244), PLAIN, BALL))
	end
	spinner(folder, pin(folder, at * CFrame.new(-96, -100, 0)), spray, Vector3.yAxis, 0.5)
end

-- the storm mast is there already (SetPieces/e4t2): this is the storm it has caught
BUILD.e4t2 = function(folder, at, _foot)
	for i, r in { 120, 164 } do
		local ring = hoop(folder, at, r, 14, 9, 12, i == 1 and { SPARK, IRON } or { PINK, BRASS }, i == 1 and NEON or PLAIN)
		spinner(folder, pin(folder, at), ring, Vector3.zAxis, i == 1 and 0.55 or -0.35)
	end
	for k = 0, 6 do -- cloud piled up behind it
		local a = math.rad(k * 30)
		ellipsoid(folder, v3(170, 96, 90), at * CFrame.new(math.cos(a) * 190, math.sin(a) * 96 - 10, -80), k % 2 == 0 and rgb(122, 100, 152) or rgb(196, 146, 184), PLAIN)
	end
end

-- the founders' clock, on an island of its own
BUILD.e4t3 = function(folder, at, _foot)
	local copper, rock = rgb(74, 170, 148), rgb(98, 92, 132)
	plate(folder, at * CFrame.new(0, 0, -12), 40, 290, copper)
	plate(folder, at * CFrame.new(0, 0, -4), 40, 266, BRASS)
	plate(folder, at * CFrame.new(0, 0, 2), 40, 240, CREAM)
	for h = 0, 11 do
		local big = h % 3 == 0
		box(folder, v3(big and 15 or 8, big and 32 or 18, 6), at * CFrame.Angles(0, 0, h * math.pi / 6) * CFrame.new(0, 98, 23), big and CORAL or IRON)
	end
	for h = 0, 7 do -- it is a gear as well
		box(folder, v3(44, 34, 34), at * CFrame.Angles(0, 0, (h + 0.5) * math.pi / 4) * CFrame.new(0, 152, -12), copper)
	end
	for i, long in { 66, 100 } do
		local face = at * CFrame.new(0, 0, 24 + i * 5)
		local hand = box(folder, v3(17 - i * 4, long, 4), face * CFrame.Angles(0, 0, i * 2) * CFrame.new(0, long / 2, 0), i == 1 and CORAL or IRON)
		spinner(folder, plate(folder, face, 5, 34 - i * 8, BRASS), { hand }, Vector3.xAxis, i == 1 and 0.06 or 0.5)
	end
	for _, side in { -1, 1 } do
		bar(folder, at, v3(side * 88, -112, -20), v3(side * 128, -196, -20), 30, copper, PLAIN)
		Kit.decor(folder, Vector3.one * 34, at * CFrame.new(side * 150, -168, 40), rgb(255, 196, 108), NEON, BALL)
	end
	ellipsoid(folder, v3(400, 46, 220), at * CFrame.new(0, -204, 0), rgb(150, 104, 170), PLAIN)
	ellipsoid(folder, v3(350, 150, 200), at * CFrame.new(0, -256, 0), rock, PLAIN)
	ellipsoid(folder, v3(170, 260, 130), at * CFrame.new(20, -330, 0), rgb(72, 64, 104), PLAIN)
end

-- Where: right of the start line, up from it, and ahead. At least 60 studs clear of every
-- road that comes near its height.
local PLACES: { [string]: Vector3 } = {
	e1t1 = v3(-30, 30, -960), e1t2 = v3(60, 10, -1010), e1t3 = v3(650, 20, -1200),
	e2t1 = v3(0, 20, -900), e2t2 = v3(20, -50, -1240), e2t3 = v3(420, -5, -830),
	e3t1 = v3(-50, 6, -1020), e3t2 = v3(-270, 0, -1090), e3t3 = v3(-330, 50, -960),
	e4t1 = v3(-480, 40, -1000), e4t2 = v3(108, 78, -1200), e4t3 = v3(0, 40, -960),
}

local Vistas = {}
Vistas.ROOM = 330 -- balloons and airships keep this far from its middle

-- `start` is the middle of the start pad
function Vistas.at(id: string, start: Vector3): Vector3?
	local place = PLACES[id]
	return place and start + place
end

-- `valley` is the height of the ground below it
function Vistas.build(id: string, root: Instance, start: Vector3, valley: number)
	local at, build = Vistas.at(id, start), BUILD[id]
	if not at or not build then
		return
	end
	local folder = Instance.new("Folder")
	build(folder, CFrame.new(at), valley - 60 - at.Y)
	for _, p in folder:GetDescendants() do
		if p:IsA("BasePart") then
			p.CastShadow = false
		end
	end
	LodChunks.send(root, folder, "Big") -- whole, so it never shows without its small parts
end

return Vistas
