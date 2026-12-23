--!strict
-- Lantern Glacier: warm lamps against blue ice, at night.

local Kit = require(script.Parent:WaitForChild("SceneryKit"))
local Shapes = require(script.Parent:WaitForChild("SceneryShapes"))

local decor, tint, CYL, UP = Kit.decor, Kit.tint, Kit.CYL, Kit.UP
local blob, WEDGE = Kit.ellipsoid, Kit.WEDGE
local glow, post, bar, bend = Shapes.glow, Shapes.post, Shapes.bar, Shapes.bend
local crystal, lamp, shine = Shapes.crystal, Shapes.lamp, Shapes.shine
local rgb = Color3.fromRGB
local v3 = Vector3.new

local SNOW = rgb(222, 232, 250)
local PINE = rgb(30, 74, 80)
local ICE = rgb(118, 176, 240)
local DEEP_ICE = rgb(74, 124, 208)
local ROCK = rgb(66, 74, 104)
local WOOD = rgb(112, 70, 46)
local DARK_WOOD = rgb(70, 46, 38)
local IRON = rgb(46, 48, 68)
local AMBER = rgb(255, 160, 72)
local GOLD = rgb(255, 200, 112)
local COLD_GLOW = rgb(120, 200, 255)

local FOOT = -120 -- the roadside stands on air: this far down reaches the ground
local LIT = 0.12 -- share of roadside pieces that carry a real light

local function turned(at: Vector3, rng: Random): CFrame
	return CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
end

local function warm(rng: Random): Color3
	return rng:NextNumber() < 0.6 and AMBER or GOLD
end

local function maybeShine(part: Part, rng: Random)
	if rng:NextNumber() < LIT then
		shine(part, AMBER, 46)
	end
end

-- ============ pieces ============

-- skirts of dark needles, each under its own load of snow (2 parts a tier, plus the trunk)
local function pine(folder: Folder, base: CFrame, height: number, width: number, tiers: number, trunk: number)
	local step = height * 0.8 / tiers

	for i = 0, tiers - 1 do
		local w = width * (1 - 0.74 * i / (tiers - 1))
		local y = height * 0.2 + step * i
		blob(folder, v3(w, step * 1.5, w), base * CFrame.new(0, y, 0), PINE, Enum.Material.Grass)
		blob(folder, v3(w * 0.92, step * 1.3, w * 0.92), base * CFrame.new(0, y + step * 0.38, 0), SNOW, Enum.Material.Snow).CastShadow = false
	end
	post(folder, base, v3(0, -trunk, 0), trunk + height * 0.3, math.max(width * 0.11, 2), DARK_WOOD, Enum.Material.Wood)
end

-- an alpine hut, gables at +-X (9 parts); windows are bars of light that show on both sides
local function hut(folder: Folder, base: CFrame, size: number, sink: number)
	local long, wall, deep, roof = size, size * 0.5, size * 0.75, size * 0.55
	local half = deep / 2 + size * 0.12 -- eaves overhang
	decor(folder, v3(long, wall + sink, deep), base * CFrame.new(0, (wall - sink) / 2, 0), WOOD, Enum.Material.WoodPlanks)
	Kit.gable(folder, base * CFrame.new(0, wall, 0), long * 1.02, half * 2, roof, DARK_WOOD, Enum.Material.WoodPlanks)
	local slope = math.atan2(roof, half)
	for side = -1, 1, 2 do
		local lift = size * 0.05
		decor(folder, v3(long * 1.2, size * 0.1, math.sqrt(roof * roof + half * half) + size * 0.08), base * CFrame.new(0, wall + roof / 2 + lift * math.cos(slope), side * (half / 2 + lift * math.sin(slope))) * CFrame.Angles(side * slope, 0, 0), SNOW, Enum.Material.Snow)
		glow(folder, v3(size * 0.2, size * 0.2, deep + 0.6), base * CFrame.new(side * long * 0.27, wall * 0.55, 0), AMBER)
	end
	glow(folder, v3(long * 1.02 + 0.6, size * 0.24, size * 0.2), base * CFrame.new(0, wall + roof * 0.22, 0), GOLD)
	decor(folder, v3(size * 0.14, size * 0.5, size * 0.14), base * CFrame.new(long * 0.28, wall + roof * 0.85, size * 0.12), ROCK, Enum.Material.Cobblestone)
end

-- lamps on a sagging line between two points (3n + 1 parts); pass `rng` where one may shed real light
local function lampLine(folder: Folder, base: CFrame, from: Vector3, to: Vector3, sag: number, count: number, size: number, rng: Random?)
	local points = { from }
	for i = 1, count do
		local t = i / (count + 1)
		table.insert(points, from:Lerp(to, t) - v3(0, sag * 4 * t * (1 - t), 0))
	end
	table.insert(points, to)
	bend(folder, base, points, 0.35, 0.35, IRON, Enum.Material.Metal)
	for i = 2, count + 1 do
		local body = lamp(folder, base * CFrame.new(points[i]), size, i % 2 == 0 and AMBER or GOLD, IRON)
		if rng then
			maybeShine(body, rng)
		end
	end
end

-- a cliff with its waterfall stopped in mid-pour, facing -X (5 + `columns` parts)
local function frozenFall(folder: Folder, base: CFrame, height: number, width: number, drop: number, columns: number, rng: Random)
	local deep = width * 0.5
	decor(folder, v3(deep, height + drop, width), base * CFrame.new(deep * 0.5, (height - drop) / 2, 0), ROCK, Enum.Material.Slate)
	blob(folder, v3(deep * 1.6, height * 0.2, width * 1.16), base * CFrame.new(deep * 0.4, height, 0), SNOW, Enum.Material.Snow)
	for side = -1, 1, 2 do -- lower shoulders break up the block
		local tall = height * (0.62 + side * 0.12)
		decor(folder, v3(deep * 0.9, tall + drop, width * 0.34), base * CFrame.new(deep * 0.5, (tall - drop) / 2, side * width * 0.42) * CFrame.Angles(0, side * 0.3, 0), tint(rng, ROCK, 0.12), Enum.Material.Slate)
	end
	for i = 1, columns do
		local w = width / columns * 1.15
		local long = height * rng:NextNumber(0.62, 0.98)
		local z = ((i - 0.5) / columns - 0.5) * width * 0.94
		local foot = v3(-w * 0.15 - rng:NextNumber(0, w * 0.3), height - long, z)
		if i % 3 == 2 then -- light caught in the ice
			post(folder, base, foot, long, w * 0.6, COLD_GLOW, Enum.Material.Neon).CastShadow = false
		else
			local ice = post(folder, base, foot, long, w, i % 2 == 0 and ICE or DEEP_ICE, Enum.Material.Glass)
			ice.Transparency = 0.2
			ice.CastShadow = false
		end
	end
	decor(folder, v3(width * 0.06, width * 1.15, width * 1.15), base * CFrame.new(0, 0, 0) * UP, ICE, Enum.Material.Ice, CYL)
end

local function sledge(folder: Folder, base: CFrame, size: number, rng: Random)
	for side = -1, 1, 2 do -- runners curl up at the front
		bend(folder, base, { v3(side * size * 0.28, 0.5, size * 0.6), v3(side * size * 0.28, 0.5, -size * 0.5), v3(side * size * 0.28, size * 0.35, -size * 0.8) }, size * 0.07, size * 0.07, IRON, Enum.Material.Metal)
	end
	decor(folder, v3(size * 0.75, size * 0.08, size * 1.1), base * CFrame.new(0, size * 0.2, 0), WOOD, Enum.Material.WoodPlanks)
	decor(folder, v3(size * 0.55, size * 0.4, size * 0.45), base * CFrame.new(0, size * 0.44, size * 0.22), rgb(176, 62, 54), Enum.Material.Fabric)
	blob(folder, v3(size * 0.6, size * 0.3, size * 0.5), base * CFrame.new(0, size * 0.66, size * 0.22), SNOW, Enum.Material.Snow)
	post(folder, base, v3(0, size * 0.2, -size * 0.35), size, size * 0.06, DARK_WOOD, Enum.Material.Wood)
	lamp(folder, base * CFrame.new(0, size * 1.4, -size * 0.35), size * 0.28, warm(rng), IRON)
end

local function iceCluster(folder: Folder, base: CFrame, height: number, around: number, rng: Random)
	local core = rng:NextNumber() < 0.6 and AMBER or COLD_GLOW
	crystal(folder, base * CFrame.new(0, -4, 0) * CFrame.Angles(0, 0, rng:NextNumber(-0.06, 0.06)), height, height * 0.2, ICE, core)
	for i = 1, around do
		local h = height * rng:NextNumber(0.4, 0.66)
		local spin = CFrame.Angles(0, (i + rng:NextNumber(-0.2, 0.2)) * math.pi * 2 / around, 0)
		-- the small ones lean away from the tall one, out of a shared foot
		crystal(folder, base * spin * CFrame.new(height * 0.13, -4, 0) * CFrame.Angles(0, 0, -rng:NextNumber(0.2, 0.42)), h, h * 0.24, DEEP_ICE, around > 3 and core or nil)
	end
end

-- ============ hills ============

local function lanternProp(folder: Folder, at: Vector3, rng: Random)
	local base = turned(at, rng)
	local roll = rng:NextNumber()
	if roll < 0.56 then
		local h = rng:NextNumber(24, 48)
		pine(folder, base, h, h * rng:NextNumber(0.46, 0.6), h > 36 and 4 or 3, 4)
	elseif roll < 0.74 then
		iceCluster(folder, base, rng:NextNumber(24, 44), 2, rng)
	elseif roll < 0.86 then
		hut(folder, base, rng:NextNumber(18, 25), 5)
	elseif roll < 0.95 then
		for side = -1, 1, 2 do
			post(folder, base, v3(0, -4, side * 15), 24, 1.2, DARK_WOOD, Enum.Material.Wood)
		end
		lampLine(folder, base, v3(0, 19.5, -15), v3(0, 19.5, 15), 5, 3, 4)
	else
		sledge(folder, base * CFrame.new(0, 1, 0), 16, rng)
	end
end

local function lampTower(folder: Folder, base: CFrame, rng: Random)
	local h = rng:NextNumber(54, 78)
	post(folder, base, v3(0, -6, 0), 18, 20, ROCK, Enum.Material.Cobblestone)
	post(folder, base, v3(0, 10, 0), 2, 21.5, SNOW, Enum.Material.Snow)
	post(folder, base, v3(0, 10, 0), h * 0.5, 14, tint(rng, WOOD, 0.1), Enum.Material.WoodPlanks)
	post(folder, base, v3(0, 10 + h * 0.5, 0), h * 0.5 - 10, 11, tint(rng, WOOD, 0.1), Enum.Material.WoodPlanks)
	for i = 0, 2 do -- windows climb round the stair inside
		glow(folder, v3(3.4, 5, i == 2 and 12 or 15), base * CFrame.Angles(0, i * 1.1, 0) * CFrame.new(0, 17 + i * h * 0.24, 0), AMBER)
	end
	post(folder, base, v3(0, h, 0), 2, 20, DARK_WOOD, Enum.Material.WoodPlanks)
	post(folder, base, v3(0, h + 2, 0), 12, 11, GOLD, Enum.Material.Neon).CastShadow = false
	for i = 0, 3 do
		post(folder, base * CFrame.Angles(0, i * math.pi / 2, 0), v3(6.6, h + 2, 0), 12, 1.4, IRON, Enum.Material.Metal)
	end
	blob(folder, v3(23, 13, 23), base * CFrame.new(0, h + 15, 0), IRON, Enum.Material.Metal)
	blob(folder, v3(21, 12, 21), base * CFrame.new(0, h + 16.6, 0), SNOW, Enum.Material.Snow)
	post(folder, base, v3(0, h + 21, 0), 9, 1, IRON, Enum.Material.Metal)
	bar(folder, base, v3(0, h - 5, 0), v3(18, h - 1, 0), 1.2, IRON, Enum.Material.Metal)
	lamp(folder, base * CFrame.new(17, h - 1.5, 0), 6, AMBER, IRON)
end

local function iceArch(folder: Folder, base: CFrame, rng: Random)
	local r = rng:NextNumber(26, 36)
	local points = {}
	for i = 0, 8 do
		local a = math.pi * i / 8
		table.insert(points, v3(math.cos(a) * r, math.sin(a) * r * 1.15 - 5, 0))
	end
	for i = 1, 8 do
		local mid = (points[i] + points[i + 1]) / 2
		local along = points[i + 1] - points[i]
		local thick = 7 + math.abs(i - 4.5) * 1.3 -- heavier at the feet
		local block = decor(folder, v3(along.Magnitude + thick * 0.35, thick, thick), base * CFrame.new(mid) * CFrame.Angles(0, 0, math.atan2(along.Y, along.X)) * CFrame.Angles(i * 0.5, 0, 0), i % 2 == 0 and ICE or DEEP_ICE, Enum.Material.Glacier)
		block.CastShadow = i % 2 == 0
	end
	for i = 3, 7 do -- icicles, and a great lamp where the longest would hang
		local p = points[i]
		if i == 5 then
			bar(folder, base, p, p - v3(0, 12, 0), 0.5, IRON, Enum.Material.Metal)
			lamp(folder, base * CFrame.new(p - v3(0, 12, 0)), 9, AMBER, IRON)
		else
			local long = rng:NextNumber(7, 14)
			decor(folder, v3(2.2, long, 2.2), base * CFrame.new(p - v3(0, long / 2 + 2, 0)) * CFrame.Angles(math.pi, 0, 0), SNOW, Enum.Material.Ice, WEDGE).CastShadow = false
		end
	end
	for side = -1, 1, 2 do
		blob(folder, v3(20, 9, 18), base * CFrame.new(side * r, 0, 0), SNOW, Enum.Material.Snow)
	end
end

local function lanternTree(folder: Folder, base: CFrame, rng: Random)
	local h = rng:NextNumber(44, 64)
	post(folder, base, v3(0, -4, 0), h + 4, 2.6, IRON, Enum.Material.Metal)
	blob(folder, v3(12, 6, 12), base, SNOW, Enum.Material.Snow)
	for i = 0, 4 do -- arms wind up the trunk, shorter as they climb
		local arm = base * CFrame.Angles(0, i * 2.4, 0)
		local reach, y = 18 - i * 2.6, h * (0.42 + i * 0.13)
		bar(folder, arm, v3(0, y - 5, 0), v3(reach, y, 0), 1.2, IRON, Enum.Material.Metal)
		lamp(folder, arm * CFrame.new(reach, y - 0.5, 0), 8 - i * 0.7, warm(rng), IRON)
	end
	lamp(folder, base * CFrame.new(0, h + 7, 0), 7, GOLD, IRON)
end

local function lanternLandmark(folder: Folder, at: Vector3, rng: Random)
	local base = turned(at, rng)
	local roll = rng:NextNumber()
	if roll < 0.24 then
		lampTower(folder, base, rng)
	elseif roll < 0.44 then
		iceCluster(folder, base, rng:NextNumber(60, 95), 4, rng)
	elseif roll < 0.6 then
		frozenFall(folder, base, rng:NextNumber(44, 66), 40, 14, 7, rng)
	elseif roll < 0.76 then
		iceArch(folder, base, rng)
	elseif roll < 0.92 then
		lanternTree(folder, base, rng)
	else -- a hamlet strung with lamps
		hut(folder, base * CFrame.new(-20, 0, 0) * CFrame.Angles(0, 0.3, 0), 24, 9)
		hut(folder, base * CFrame.new(20, 0, 6) * CFrame.Angles(0, 1.8, 0), 20, 9)
		lampLine(folder, base, v3(-20, 23, 0), v3(20, 20, 6), 7, 3, 4)
	end
end

-- ============ roadside ============

local function lampPost(folder: Folder, at: CFrame, rng: Random)
	local h = rng:NextNumber(24, 34)
	post(folder, at, v3(13, FOOT, 0), h - FOOT, 2, IRON, Enum.Material.Metal)
	post(folder, at, v3(13, -4, 0), 3, 5, IRON, Enum.Material.Metal)
	blob(folder, v3(5, 3, 5), at * CFrame.new(13, h, 0), SNOW, Enum.Material.Snow)
	bar(folder, at, v3(13, h - 9, 0), v3(7, h - 3, 0), 1, IRON, Enum.Material.Metal)
	bar(folder, at, v3(13, h - 3, 0), v3(6, h - 3, 0), 1, IRON, Enum.Material.Metal)
	maybeShine(lamp(folder, at * CFrame.new(7.4, h - 3.4, 0), 5.5, AMBER, IRON), rng)
	bar(folder, at, v3(13, h - 15, 0), v3(19, h - 11, 0), 1, IRON, Enum.Material.Metal)
	lamp(folder, at * CFrame.new(18.6, h - 11.4, 0), 4.5, GOLD, IRON)
end

local function lampString(folder: Folder, at: CFrame, rng: Random)
	local h = rng:NextNumber(20, 28)
	for side = -1, 1, 2 do
		post(folder, at, v3(8, FOOT, side * 13), h + 1 - FOOT, 1.6, DARK_WOOD, Enum.Material.Wood)
	end
	lampLine(folder, at, v3(8, h, -13), v3(8, h, 13), 6, 3, 4.4, rng)
end

local function roadsidePine(folder: Folder, at: CFrame, rng: Random)
	local h = rng:NextNumber(48, 62)
	local width = rng:NextNumber(22, 26)
	pine(folder, at * CFrame.new(5 + width / 2, -14, 0) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), h, width, 5, -FOOT - 14)
end

local function roadsideSpire(folder: Folder, at: CFrame, rng: Random)
	local core = rng:NextNumber() < 0.65 and AMBER or COLD_GLOW
	local w = rng:NextNumber(9, 12)
	crystal(folder, at * CFrame.new(16, FOOT, 0) * CFrame.Angles(0, 0.4, 0), rng:NextNumber(34, 56) - FOOT, w, ICE, core)
	crystal(folder, at * CFrame.new(20, -60, 6) * CFrame.Angles(0.05, 0.2, -0.06), rng:NextNumber(74, 84), 6, DEEP_ICE, core)
	crystal(folder, at * CFrame.new(14, -46, -5) * CFrame.Angles(-0.05, -0.3, 0), rng:NextNumber(50, 60), 5, DEEP_ICE, core)
end

local function roadsideFall(folder: Folder, at: CFrame, rng: Random)
	local h = rng:NextNumber(18, 32) + 40
	frozenFall(folder, at * CFrame.new(18, -40, 0), h, 22, -FOOT - 40, 5, rng)
	lamp(folder, at * CFrame.new(9.5, h - 40 - h * 0.06, 0), 5, AMBER, IRON)
end

local function stiltHut(folder: Folder, at: CFrame, rng: Random)
	local y = rng:NextNumber(4, 12)
	for side = -1, 1, 2 do
		post(folder, at, v3(16, FOOT, side * 4.5), y - FOOT, 2.4, DARK_WOOD, Enum.Material.Wood)
	end
	decor(folder, v3(21, 1.4, 18), at * CFrame.new(16, y, 0), WOOD, Enum.Material.WoodPlanks)
	hut(folder, at * CFrame.new(17, y + 0.7, 0), 17, 0)
	maybeShine(lamp(folder, at * CFrame.new(6.9, y + 17.6, 0), 3, GOLD, IRON), rng)
end

local ROADSIDE: { Kit.TracksideFn } = { lampPost, lampString, lampPost, roadsidePine, roadsideSpire, roadsideFall, stiltHut, roadsidePine }

return { prop = lanternProp, landmark = lanternLandmark, trackside = Kit.deck(ROADSIDE) } :: Kit.World
