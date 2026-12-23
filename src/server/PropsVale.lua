--!strict
-- Windmill Vale: golden harvest country. What grows and stands around the courses.

local Kit = require(script.Parent:WaitForChild("SceneryKit"))

local decor, tint, pillar = Kit.decor, Kit.tint, Kit.pillar
local ellipsoid, gable, spinner = Kit.ellipsoid, Kit.gable, Kit.spinner
local BALL, CYL, UP = Kit.BALL, Kit.CYL, Kit.UP
local M = Enum.Material
local rgb = Color3.fromRGB

local WOOD, TIMBER = rgb(110, 78, 54), rgb(150, 112, 78)
local CREAM, BRASS = rgb(250, 238, 212), rgb(222, 170, 72)
local CORAL, TEAL = rgb(204, 88, 58), rgb(38, 142, 136)
local STRAW, WHEAT = rgb(230, 190, 98), rgb(222, 172, 74)
local STONE, EARTH, GRASS = rgb(168, 154, 132), rgb(138, 104, 74), rgb(158, 158, 74)
local CROWNS = { rgb(226, 146, 52), rgb(196, 84, 50), rgb(150, 152, 66) }
local LEG = 120 -- how far trackside things reach below the road

local function turned(at: Vector3, rng: Random): CFrame
	return CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
end

-- ============ around the course ============
local function harvestTree(folder: Folder, at: Vector3, rng: Random)
	local h = rng:NextNumber(16, 30)
	local leaf = tint(rng, CROWNS[rng:NextInteger(1, 3)], 0.1)
	pillar(folder, at - Vector3.new(0, 2, 0), h, 3, WOOD, M.Wood)
	decor(folder, Vector3.one * h * 0.85, CFrame.new(at + Vector3.new(0, h, 0)), leaf, M.Grass, BALL)
	decor(folder, Vector3.one * h * 0.55, CFrame.new(at + Vector3.new(h * 0.34, h * 0.78, 0)), tint(rng, leaf, 0.1), M.Grass, BALL)
end

local function wheatField(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	for i = -1, 1 do -- deep enough that a slope doesn't show daylight underneath
		decor(folder, Vector3.new(15, 18, 46), yaw * CFrame.new(i * 18, -4, 0), tint(rng, WHEAT, 0.1), M.Grass)
	end
end

local function orchard(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	for _, x in { -9, 9 } do
		for _, z in { -9, 9 } do
			local foot = (yaw * CFrame.new(x, -4, z)).Position
			pillar(folder, foot, 13, 1.6, WOOD, M.Wood)
			decor(folder, Vector3.one * rng:NextNumber(10, 13), CFrame.new(foot + Vector3.new(0, 15, 0)), tint(rng, rgb(142, 150, 62), 0.12), M.LeafyGrass, BALL)
		end
	end
end

local function hedge(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	local leaf = tint(rng, rgb(112, 124, 56), 0.1)
	decor(folder, Vector3.new(44, 13, 5), yaw * CFrame.new(0, 0, 0), leaf, M.LeafyGrass)
	decor(folder, Vector3.new(5, 13, 30), yaw * CFrame.new(20, 0, 15), leaf, M.LeafyGrass)
	decor(folder, Vector3.one * 9, yaw * CFrame.new(20, 8, 0), tint(rng, leaf, 0.1), M.LeafyGrass, BALL)
end

local function hayBales(folder: Folder, at: Vector3, rng: Random)
	for _ = 1, 3 do
		local p = at + Vector3.new(rng:NextNumber(-16, 16), 3, rng:NextNumber(-16, 16))
		decor(folder, Vector3.new(6, 8, 8), turned(p, rng), tint(rng, STRAW, 0.06), M.Fabric, CYL)
	end
end

local function barn(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	decor(folder, Vector3.new(34, 22, 24), yaw * CFrame.new(0, 7, 0), tint(rng, CORAL, 0.08), M.WoodPlanks)
	gable(folder, yaw * CFrame.new(0, 18, 0), 37, 29, 13, rgb(92, 78, 74), M.WoodPlanks)
	decor(folder, Vector3.new(10, 12, 24.6), yaw * CFrame.new(0, 6, 0), CREAM, M.WoodPlanks) -- doors front and back
	pillar(folder, (yaw * CFrame.new(23, -4, 0)).Position, 34, 11, STONE, M.Brick)
	decor(folder, Vector3.one * 11, yaw * CFrame.new(23, 30, 0), BRASS, M.Metal, BALL)
end

local function hayWagon(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	decor(folder, Vector3.new(9, 2, 17), yaw * CFrame.new(0, 5, 0), TIMBER, M.WoodPlanks)
	ellipsoid(folder, Vector3.new(11, 12, 17), yaw * CFrame.new(0, 8, 0), tint(rng, STRAW, 0.06), M.Fabric)
	for _, z in { -5, 5 } do
		decor(folder, Vector3.new(11, 7, 7), yaw * CFrame.new(0, 3, z), WOOD, M.Wood, CYL)
	end
	decor(folder, Vector3.new(0.8, 0.8, 11), yaw * CFrame.new(0, 3.4, -13), TIMBER, M.Wood)
end

local function valeProp(folder: Folder, at: Vector3, rng: Random)
	local roll = rng:NextNumber()
	if roll < 0.36 then
		harvestTree(folder, at, rng)
	elseif roll < 0.54 then
		wheatField(folder, at, rng)
	elseif roll < 0.65 then
		orchard(folder, at, rng)
	elseif roll < 0.75 then
		hedge(folder, at, rng)
	elseif roll < 0.86 then
		hayBales(folder, at, rng)
	elseif roll < 0.93 then
		hayWagon(folder, at, rng)
	else
		barn(folder, at, rng)
	end
end

-- Four lattice sails on a hub; `face` looks out of the mill along its X axis
local function sails(folder: Folder, face: CFrame, reach: number, cloth: Color3, speed: number)
	local hub = decor(folder, Vector3.new(reach * 0.15, reach * 0.13, reach * 0.13), face, BRASS, M.Metal, CYL)
	local parts: { BasePart } = {}
	for k = 0, 1 do
		table.insert(parts, decor(folder, Vector3.new(1, reach * 2, reach * 0.04), face * CFrame.Angles(math.rad(k * 90), 0, 0), WOOD, M.Wood))
	end
	for k = 0, 3 do
		local arm = face * CFrame.Angles(math.rad(k * 90), 0, 0)
		table.insert(parts, decor(folder, Vector3.new(0.4, reach * 0.74, reach * 0.22), arm * CFrame.new(0, reach * 0.6, reach * 0.12), cloth, M.Fabric))
	end
	spinner(folder, hub, parts, Vector3.xAxis, speed)
end

local function windmill(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	for i = 0, 4 do -- tapering tower
		local w = 26 - i * 3.2
		decor(folder, Vector3.new(14.5, w, w), yaw * CFrame.new(0, 4 + i * 14, 0) * UP, i % 2 == 0 and CREAM or TEAL, M.WoodPlanks, CYL)
	end
	decor(folder, Vector3.one * 18, yaw * CFrame.new(0, 70, 0), CORAL, M.WoodPlanks, BALL)
	decor(folder, Vector3.new(2, 32, 32), yaw * CFrame.new(0, 20, 0) * UP, WOOD, M.WoodPlanks, CYL) -- gallery
	sails(folder, yaw * CFrame.new(-13, 68, 0), 44, rgb(255, 246, 224), rng:NextNumber(0.35, 0.7))
end

-- a balloon tied down for the harvest fair
local function fairBalloon(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	local coat = rng:NextNumber() < 0.5 and CORAL or TEAL
	ellipsoid(folder, Vector3.new(44, 50, 44), yaw * CFrame.new(0, 74, 0), coat, M.Fabric)
	ellipsoid(folder, Vector3.new(45, 51, 14), yaw * CFrame.new(0, 74, 0), CREAM, M.Fabric)
	ellipsoid(folder, Vector3.new(14, 51, 45), yaw * CFrame.new(0, 74, 0), CREAM, M.Fabric)
	decor(folder, Vector3.new(9, 7, 9), yaw * CFrame.new(0, 34, 0), WOOD, M.WoodPlanks)
	decor(folder, Vector3.new(4, 14, 4), yaw * CFrame.new(0, 44, 0), rgb(255, 178, 84), M.Neon)
	decor(folder, Vector3.new(0.6, 36, 0.6), yaw * CFrame.new(0, 14, 0), STRAW, M.Fabric)
	decor(folder, Vector3.new(26, 6, 26), yaw * CFrame.new(0, -1, 0), TIMBER, M.WoodPlanks)
end

local function valeLandmark(folder: Folder, at: Vector3, rng: Random)
	if rng:NextNumber() < 0.7 then
		windmill(folder, at, rng)
	else
		fairBalloon(folder, at, rng)
	end
end

-- ============ right beside the road (see Kit.TracksideFn) ============
-- a farm terrace: a tall block of field whose top is `top` above the road
local function terrace(folder: Folder, at: CFrame, top: number)
	decor(folder, Vector3.new(24, LEG + top, 27), at * CFrame.new(17, (top - LEG) / 2, 0), EARTH, M.Ground)
	decor(folder, Vector3.new(25, 3, 28), at * CFrame.new(17, top, 0), GRASS, M.LeafyGrass)
end

local function roadWindmill(folder: Folder, at: CFrame, rng: Random)
	local paint = rng:NextNumber() < 0.5 and TEAL or CORAL
	local function drum(from: number, to: number, w: number, color: Color3, material: Enum.Material)
		decor(folder, Vector3.new(to - from, w, w), at * CFrame.new(18, (from + to) / 2, 0) * UP, color, material, CYL)
	end
	drum(-LEG, 4, 20, STONE, M.Cobblestone)
	drum(4, 5.5, 25, WOOD, M.WoodPlanks)
	drum(5.5, 20, 16, CREAM, M.WoodPlanks)
	drum(20, 34, 13, paint, M.WoodPlanks)
	decor(folder, Vector3.one * 14, at * CFrame.new(18, 36, 0), WOOD, M.WoodPlanks, BALL)
	sails(folder, at * CFrame.new(8, 34, 0), 14, rgb(255, 246, 224), rng:NextNumber(0.6, 1.1))
end

local function waterMill(folder: Folder, at: CFrame, rng: Random)
	decor(folder, Vector3.new(17, LEG + 20, 20), at * CFrame.new(23, (20 - LEG) / 2, 0), STONE, M.Cobblestone)
	gable(folder, at * CFrame.new(23, 20, 0), 20, 25, 11, CORAL, M.WoodPlanks)
	-- the race: a trough along the mill wall, spilling over the wheel
	decor(folder, Vector3.new(5, 2, 27), at * CFrame.new(10, 24, 0), WOOD, M.WoodPlanks)
	decor(folder, Vector3.new(3.6, 0.6, 27.4), at * CFrame.new(10, 25, 0), rgb(112, 196, 202), M.Glass)
	decor(folder, Vector3.new(3.4, 74, 1), at * CFrame.new(10, -12, -13.4), rgb(176, 226, 226), M.Glass)
	local wheel = decor(folder, Vector3.new(3, 21, 21), at * CFrame.new(10, 10, 0), TIMBER, M.WoodPlanks, CYL)
	local paddles: { BasePart } = {}
	for k = 0, 3 do
		table.insert(paddles, decor(folder, Vector3.new(6, 25, 1.4), wheel.CFrame * CFrame.Angles(math.rad(k * 45), 0, 0), WOOD, M.Wood))
	end
	table.insert(paddles, decor(folder, Vector3.new(6.6, 5, 5), wheel.CFrame, BRASS, M.Metal, CYL))
	spinner(folder, wheel, paddles, Vector3.xAxis, rng:NextNumber(0.5, 0.8))
end

local function moored(folder: Folder, at: CFrame, rng: Random)
	local coat = rng:NextNumber() < 0.5 and CORAL or TEAL
	local up = rng:NextNumber(0, 10)
	local bag = at * CFrame.new(18, 38 + up, 0)
	ellipsoid(folder, Vector3.new(25, 29, 25), bag, coat, M.Fabric)
	ellipsoid(folder, Vector3.new(25.8, 29.6, 8), bag, CREAM, M.Fabric)
	ellipsoid(folder, Vector3.new(8, 29.6, 25.8), bag, CREAM, M.Fabric)
	decor(folder, Vector3.new(2.4, 9, 2.4), bag * CFrame.new(0, -17, 0), rgb(255, 178, 84), M.Neon)
	decor(folder, Vector3.new(6, 5, 6), bag * CFrame.new(0, -23, 0), WOOD, M.WoodPlanks)
	-- its landing stage, and the rope holding it there
	decor(folder, Vector3.new(0.5, 16 + up, 0.5), at * CFrame.new(18, 5 + up / 2, 0), STRAW, M.Fabric)
	decor(folder, Vector3.new(18, 2, 22), at * CFrame.new(18, -3, 0), TIMBER, M.WoodPlanks)
	decor(folder, Vector3.new(7, LEG, 7), at * CFrame.new(18, -4 - LEG / 2, 0), WOOD, M.Wood)
	for _, z in { -9, 9 } do
		decor(folder, Vector3.new(4, 5, 4), at * CFrame.new(13, 0.5, z), tint(rng, STRAW, 0.08), M.Fabric)
	end
end

local function terraceBarn(folder: Folder, at: CFrame, rng: Random)
	terrace(folder, at, 2)
	decor(folder, Vector3.new(16, 15, 18), at * CFrame.new(17, 10, 3), tint(rng, CORAL, 0.08), M.WoodPlanks)
	gable(folder, at * CFrame.new(17, 17.5, 3), 19, 22, 11, rgb(92, 78, 74), M.WoodPlanks)
	decor(folder, Vector3.new(16.6, 9, 7), at * CFrame.new(17, 8, 3), CREAM, M.WoodPlanks)
	decor(folder, Vector3.new(30, 8, 8), at * CFrame.new(17, 18, -9.5) * UP, STONE, M.Brick, CYL)
	decor(folder, Vector3.one * 8, at * CFrame.new(17, 33, -9.5), BRASS, M.Metal, BALL)
	decor(folder, Vector3.new(5, 6, 6), at * CFrame.new(7.5, 6.5, 9), tint(rng, STRAW, 0.06), M.Fabric, CYL)
end

local function greatOak(folder: Folder, at: CFrame, rng: Random)
	local leaf = tint(rng, CROWNS[rng:NextInteger(1, 3)], 0.08)
	decor(folder, Vector3.new(LEG + 20, 7, 7), at * CFrame.new(18, (20 - LEG) / 2, 0) * UP, WOOD, M.Wood, CYL)
	for _, z in { -1, 1 } do
		decor(folder, Vector3.new(20, 3, 3), at * CFrame.new(18, 21, z * 5) * CFrame.Angles(math.rad(z * 35), 0, 0) * UP, WOOD, M.Wood, CYL)
	end
	decor(folder, Vector3.one * 25, at * CFrame.new(18, 38, 0), leaf, M.Grass, BALL)
	for _, p in { Vector3.new(14, 28, -7), Vector3.new(14, 29, 7), Vector3.new(27, 31, 0) } do
		decor(folder, Vector3.one * rng:NextNumber(12, 14), at * CFrame.new(p), tint(rng, leaf, 0.1), M.Grass, BALL)
	end
	-- a tree house just above the road
	decor(folder, Vector3.new(18, 1.4, 20), at * CFrame.new(16, 4, 0), TIMBER, M.WoodPlanks)
	decor(folder, Vector3.new(9, 9, 10), at * CFrame.new(16, 9, 0), CREAM, M.WoodPlanks)
	gable(folder, at * CFrame.new(16, 13.5, 0), 11, 13, 6, TEAL, M.WoodPlanks)
	decor(folder, Vector3.new(9.4, 3, 3), at * CFrame.new(16, 10, 0), rgb(255, 206, 130), M.Neon)
end

local function bunting(folder: Folder, at: CFrame, rng: Random)
	local colors = { CORAL, CREAM, TEAL, BRASS }
	local first = rng:NextInteger(0, 3)
	for _, z in { -13, 13 } do
		decor(folder, Vector3.new(1.8, LEG + 32, 1.8), at * CFrame.new(8, (32 - LEG) / 2, z), CREAM, M.Wood)
		decor(folder, Vector3.one * 3.4, at * CFrame.new(8, 33, z), BRASS, M.Metal, BALL)
	end
	for row = 0, 1 do
		local y = 29 - row * 9
		decor(folder, Vector3.new(0.4, 0.4, 26), at * CFrame.new(8, y, 0), WOOD, M.Fabric)
		for k = 0, 3 do
			local cloth = colors[(first + k + row) % 4 + 1]
			decor(folder, Vector3.new(0.3, 5.5, 4.4), at * CFrame.new(8, y - 2.9, -9 + k * 6), cloth, M.Fabric)
		end
	end
end

local function scarecrowField(folder: Folder, at: CFrame, rng: Random)
	terrace(folder, at, 0)
	for i = -1, 1 do
		decor(folder, Vector3.new(6, 9, 26), at * CFrame.new(17 + i * 7.5, 5, 0), tint(rng, WHEAT, 0.09), M.Grass)
	end
	local lean = at * CFrame.new(9.2, 0, rng:NextNumber(-6, 6)) * CFrame.Angles(math.rad(rng:NextNumber(-7, 7)), 0, 0)
	decor(folder, Vector3.new(1, 22, 1), lean * CFrame.new(0, 10, 0), WOOD, M.Wood)
	decor(folder, Vector3.new(2, 2, 13), lean * CFrame.new(0, 16, 0), CORAL, M.Fabric)
	decor(folder, Vector3.new(2.6, 8, 5), lean * CFrame.new(0, 13.5, 0), CORAL, M.Fabric)
	decor(folder, Vector3.one * 4.6, lean * CFrame.new(0, 20.5, 0), STRAW, M.Fabric, BALL)
	decor(folder, Vector3.new(0.7, 8, 8), lean * CFrame.new(0, 22.4, 0) * UP, TEAL, M.Fabric, CYL)
	decor(folder, Vector3.new(3, 4, 4), lean * CFrame.new(0, 24.4, 0) * UP, TEAL, M.Fabric, CYL)
end

return {
	prop = valeProp,
	landmark = valeLandmark,
	trackside = Kit.deck({ roadWindmill, waterMill, moored, terraceBarn, greatOak, bunting, scarecrowField }),
} :: Kit.World
