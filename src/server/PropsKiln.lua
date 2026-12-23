--!strict
-- Kiln Canyon: potters' country, all terracotta and glaze. What stands around the courses.

local Kit = require(script.Parent:WaitForChild("SceneryKit"))

local decor, tint, pillar = Kit.decor, Kit.tint, Kit.pillar
local BALL, CYL, WEDGE, UP = Kit.BALL, Kit.CYL, Kit.WEDGE, Kit.UP
local M = Enum.Material
local rgb = Color3.fromRGB

local BRICK, DARK_BRICK = rgb(184, 84, 60), rgb(140, 62, 52)
local STONE, CREAM = rgb(196, 112, 80), rgb(242, 222, 180)
local INK, BRASS, WOOD = rgb(52, 62, 92), rgb(222, 170, 72), rgb(122, 80, 56)
local FIRE, WATER = rgb(255, 150, 60), rgb(112, 196, 202)
local CACTUS = rgb(96, 132, 88)
local GLAZES = { rgb(52, 178, 176), rgb(204, 98, 62), CREAM, INK }
local LEG = 120 -- how far trackside things reach below the road

local function turned(at: Vector3, rng: Random): CFrame
	return CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
end

local function glazeOf(rng: Random): Color3
	return GLAZES[rng:NextInteger(1, #GLAZES)]
end

-- ============ around the course ============
local function giantPot(folder: Folder, at: Vector3, rng: Random)
	local s = rng:NextNumber(8, 17)
	local glaze = glazeOf(rng)
	decor(folder, Vector3.one * s, CFrame.new(at + Vector3.new(0, s * 0.42, 0)), glaze, M.SmoothPlastic, BALL)
	pillar(folder, at + Vector3.new(0, s * 0.82, 0), s * 0.3, s * 0.55, glaze, M.SmoothPlastic)
	pillar(folder, at + Vector3.new(0, s * 1.08, 0), s * 0.1, s * 0.75, CREAM, M.SmoothPlastic)
end

local function brickStack(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	for i = 0, rng:NextInteger(1, 3) do
		decor(folder, Vector3.new(14 - i * 3, 5, 9 - i), yaw * CFrame.new(i, 2 + i * 5, 0), tint(rng, rgb(190, 88, 62), 0.12), M.Brick)
	end
end

local function wornArch(folder: Folder, at: Vector3, rng: Random)
	local h, w = rng:NextNumber(26, 52), rng:NextNumber(20, 38)
	local yaw = turned(at, rng)
	local tone = tint(rng, STONE, 0.08)
	for _, side in { -1, 1 } do
		decor(folder, Vector3.new(10, h, 12), yaw * CFrame.new(side * w / 2, h / 2 - 3, 0) * CFrame.Angles(0, 0, side * 0.12), tone, M.Sandstone)
	end
	decor(folder, Vector3.new(w + 14, 9, 13), yaw * CFrame.new(0, h, 0), tone, M.Sandstone)
end

local function cactus(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	local h = rng:NextNumber(14, 26)
	local green = tint(rng, CACTUS, 0.1)
	pillar(folder, at - Vector3.new(0, 2, 0), h, 3.6, green, M.Grass)
	for _, side in { -1, 1 } do
		local y = h * rng:NextNumber(0.35, 0.55)
		decor(folder, Vector3.new(6, 2.4, 2.4), yaw * CFrame.new(side * 3, y, 0), green, M.Grass, CYL)
		decor(folder, Vector3.new(h * 0.34, 2.6, 2.6), yaw * CFrame.new(side * 5.6, y + h * 0.15, 0) * UP, green, M.Grass, CYL)
	end
end

-- a spire of layered rock with a harder stone balanced on top
local function hoodoo(folder: Folder, at: Vector3, rng: Random)
	local y, w = -4, rng:NextNumber(15, 22)
	for i = 1, 3 do
		local h = rng:NextNumber(11, 19)
		pillar(folder, at + Vector3.new(0, y, 0), h, w, i % 2 == 0 and CREAM or tint(rng, STONE, 0.08), M.Sandstone)
		y += h
		w *= 0.74
	end
	pillar(folder, at + Vector3.new(0, y, 0), 8, w * 1.9, DARK_BRICK, M.Rock)
end

local function kilnProp(folder: Folder, at: Vector3, rng: Random)
	local roll = rng:NextNumber()
	if roll < 0.3 then
		giantPot(folder, at, rng)
	elseif roll < 0.42 then
		brickStack(folder, at, rng)
	elseif roll < 0.58 then
		wornArch(folder, at, rng)
	elseif roll < 0.8 then
		cactus(folder, at, rng)
	else
		hoodoo(folder, at, rng)
	end
end

local function bottleKiln(folder: Folder, at: Vector3, rng: Random)
	local k = rng:NextNumber(0.8, 1.5)
	local widths = { 40, 43, 41, 34, 25, 18, 15, 15 }
	for i, w in widths do
		pillar(folder, at + Vector3.new(0, (i - 1) * 9 * k - 5, 0), 9.4 * k, w * k, i % 3 == 0 and DARK_BRICK or BRICK, M.Brick)
	end
	local yaw = turned(at, rng)
	decor(folder, Vector3.new(12 * k, 14 * k, 44 * k), yaw * CFrame.new(0, 4 * k, 0), FIRE, M.Neon) -- fire doors
	decor(folder, Vector3.new(43 * k, 5 * k, 5 * k), yaw * CFrame.new(0, 22 * k, 0), FIRE, M.Neon) -- spy holes
	Kit.smoke(pillar(folder, at + Vector3.new(0, 66 * k, 0), 3, 17 * k, INK, M.Metal), rgb(214, 190, 180), 10)
end

local function aqueduct(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	for i = -1, 1 do
		decor(folder, Vector3.new(9, 90, 11), yaw * CFrame.new(i * 34, 5, 0), BRICK, M.Brick)
	end
	for _, x in { -17, 17 } do -- each arch is two brick haunches
		for _, side in { -1, 1 } do
			decor(folder, Vector3.new(11, 12, 12), yaw * CFrame.new(x + side * 6.5, 44, 0) * CFrame.Angles(0, side * math.pi / 2, math.pi), DARK_BRICK, M.Brick, WEDGE)
		end
	end
	decor(folder, Vector3.new(92, 7, 13), yaw * CFrame.new(0, 53.5, 0), BRICK, M.Brick)
	decor(folder, Vector3.new(92.4, 1.4, 8), yaw * CFrame.new(0, 57, 0), WATER, M.Glass)
end

local function clayCrane(folder: Folder, at: Vector3, rng: Random)
	local yaw = turned(at, rng)
	decor(folder, Vector3.new(18, 12, 18), yaw * CFrame.new(0, 1, 0), BRICK, M.Brick)
	decor(folder, Vector3.new(5, 64, 5), yaw * CFrame.new(0, 34, 0), WOOD, M.Wood)
	decor(folder, Vector3.new(62, 4, 4), yaw * CFrame.new(12, 64, 0), WOOD, M.Wood)
	decor(folder, Vector3.new(34, 2, 2), yaw * CFrame.new(12, 53, 0) * CFrame.Angles(0, 0, math.rad(40)), INK, M.Metal)
	decor(folder, Vector3.new(9, 9, 9), yaw * CFrame.new(-16, 59, 0), INK, M.Metal)
	decor(folder, Vector3.new(0.7, 26, 0.7), yaw * CFrame.new(38, 50, 0), CREAM, M.Fabric)
	decor(folder, Vector3.one * 13, yaw * CFrame.new(38, 32, 0), glazeOf(rng), M.SmoothPlastic, BALL)
	decor(folder, Vector3.new(4, 8, 8), yaw * CFrame.new(38, 39, 0) * UP, CREAM, M.SmoothPlastic, CYL)
end

local function kilnLandmark(folder: Folder, at: Vector3, rng: Random)
	local roll = rng:NextNumber()
	if roll < 0.55 then
		bottleKiln(folder, at, rng)
	elseif roll < 0.8 then
		aqueduct(folder, at, rng)
	else
		clayCrane(folder, at, rng)
	end
end

-- ============ right beside the road (see Kit.TracksideFn) ============
-- a standing drum between two heights, `x` out from the edge
local function drum(folder: Folder, at: CFrame, x: number, z: number, from: number, to: number, w: number, color: Color3, material: Enum.Material): Part
	return decor(folder, Vector3.new(to - from, w, w), at * CFrame.new(x, (from + to) / 2, z) * UP, color, material, CYL)
end

local function roadKiln(folder: Folder, at: CFrame, rng: Random)
	local k = rng:NextNumber(0.85, 1.1)
	drum(folder, at, 18, 0, -LEG, 0, 26, DARK_BRICK, M.Brick)
	local y = 0
	for i, w in { 23, 24, 19, 13, 9 } do
		drum(folder, at, 18, 0, y, y + 9 * k, w, i % 2 == 0 and tint(rng, BRICK, 0.06) or BRICK, M.Brick)
		y += 9 * k
	end
	-- fire doors towards the road and both ways along it, and spy holes above
	decor(folder, Vector3.new(25, 8, 6), at * CFrame.new(18, 5, 0), FIRE, M.Neon)
	decor(folder, Vector3.new(6, 8, 25), at * CFrame.new(18, 5, 0), FIRE, M.Neon)
	decor(folder, Vector3.new(20.4, 2.4, 2.4), at * CFrame.new(18, 22 * k, 0), FIRE, M.Neon)
	Kit.smoke(drum(folder, at, 18, 0, y, y + 2, 11, INK, M.Metal), rgb(214, 190, 180), 6)
end

local function roadAqueduct(folder: Folder, at: CFrame, _rng: Random)
	for _, z in { -11, 11 } do
		decor(folder, Vector3.new(9, LEG + 22, 6), at * CFrame.new(12, (22 - LEG) / 2, z), BRICK, M.Brick)
		decor(folder, Vector3.new(10.5, 2, 7.4), at * CFrame.new(12, 13, z), CREAM, M.Sandstone)
	end
	-- the wedges' tall sides stand against the piers
	decor(folder, Vector3.new(8, 8, 8), at * CFrame.new(12, 18, 4) * CFrame.Angles(math.pi, math.pi, 0), DARK_BRICK, M.Brick, WEDGE)
	decor(folder, Vector3.new(8, 8, 8), at * CFrame.new(12, 18, -4) * CFrame.Angles(math.pi, 0, 0), DARK_BRICK, M.Brick, WEDGE)
	decor(folder, Vector3.new(11, 6, 28), at * CFrame.new(12, 25, 0), BRICK, M.Brick)
	decor(folder, Vector3.new(7, 1.2, 28.3), at * CFrame.new(12, 28, 0), WATER, M.Glass)
	for _, x in { 7.2, 16.8 } do
		decor(folder, Vector3.new(1.6, 2.6, 28), at * CFrame.new(x, 29, 0), CREAM, M.Sandstone)
	end
	decor(folder, Vector3.new(1, 90, 5), at * CFrame.new(18.4, -17, 0), WATER, M.Glass) -- a leak nobody has fixed
end

local function roadCrane(folder: Folder, at: CFrame, rng: Random)
	decor(folder, Vector3.new(14, LEG, 14), at * CFrame.new(18, -LEG / 2, 0), BRICK, M.Brick)
	decor(folder, Vector3.new(3.4, 44, 3.4), at * CFrame.new(18, 22, 0), WOOD, M.Wood)
	decor(folder, Vector3.new(10, 9, 9), at * CFrame.new(18, 4.5, 0), INK, M.WoodPlanks)
	decor(folder, Vector3.new(10.4, 3, 5), at * CFrame.new(18, 6, 0), rgb(255, 206, 130), M.Neon)
	decor(folder, Vector3.new(2.6, 2.6, 27), at * CFrame.new(18, 43, 0), WOOD, M.Wood)
	decor(folder, Vector3.new(1.4, 1.4, 14), at * CFrame.new(18, 37.5, 5) * CFrame.Angles(math.rad(-45), 0, 0), BRASS, M.Metal)
	decor(folder, Vector3.new(5, 6, 5), at * CFrame.new(18, 39, -11), DARK_BRICK, M.Brick)
	-- the turning pulley at the end of the arm, and its load
	local pulley = decor(folder, Vector3.new(1.6, 7, 7), at * CFrame.new(15.6, 43, 10), BRASS, M.Metal, CYL)
	local spoke = decor(folder, Vector3.new(2, 6, 1.2), pulley.CFrame, INK, M.Metal)
	Kit.spinner(folder, pulley, { spoke }, Vector3.xAxis, rng:NextNumber(0.8, 1.6))
	local drop = rng:NextNumber(12, 20)
	decor(folder, Vector3.new(0.5, drop, 0.5), at * CFrame.new(15.6, 43 - drop / 2, 10), CREAM, M.Fabric)
	decor(folder, Vector3.one * 7.4, at * CFrame.new(15.6, 40 - drop, 10), glazeOf(rng), M.SmoothPlastic, BALL)
	drum(folder, at, 15.6, 10, 42.6 - drop, 45 - drop, 4.6, CREAM, M.SmoothPlastic)
end

local function potTotem(folder: Folder, at: CFrame, rng: Random)
	drum(folder, at, 17, 0, -LEG, -1, 15, STONE, M.Sandstone)
	drum(folder, at, 17, 0, -1, 1, 20, CREAM, M.Sandstone)
	local y = 1
	local first = rng:NextInteger(0, 3)
	for i, s in { 17, 14, 11.5, 9 } do -- a wobbly pile, each pot in the mouth of the last
		local z = rng:NextNumber(-0.8, 0.8)
		decor(folder, Vector3.one * s, at * CFrame.new(17, y + s * 0.42, z), GLAZES[(first + i) % 4 + 1], M.SmoothPlastic, BALL)
		drum(folder, at, 17, z, y + s * 0.82, y + s * 0.98, s * 0.66, GLAZES[(first + i + 2) % 4 + 1], M.SmoothPlastic)
		y += s * 0.92
	end
	drum(folder, at, 17, 0, y, y + 5, 2.4, CACTUS, M.Grass) -- something has moved in at the top
end

local function roadHoodoo(folder: Folder, at: CFrame, rng: Random)
	drum(folder, at, 18, 0, -LEG, -30, 27, DARK_BRICK, M.Sandstone)
	drum(folder, at, 18, 0, -30, 2, 24, STONE, M.Sandstone)
	drum(folder, at, 19, 1, 2, 14, 15, CREAM, M.Sandstone)
	drum(folder, at, 19, 1, 14, 28, 11, tint(rng, STONE, 0.08), M.Sandstone)
	drum(folder, at, 19, 1, 28, 36, 20, DARK_BRICK, M.Rock)
	-- a cactus on the ledge, on the road side
	local z = rng:NextNumber(-4, 4)
	drum(folder, at, 9.5, z, 1, 15, 3, CACTUS, M.Grass)
	for _, side in { -1, 1 } do
		decor(folder, Vector3.new(2, 2, 4), at * CFrame.new(9.5, 7 + side, z + side * 2), CACTUS, M.Grass)
		drum(folder, at, 9.5, z + side * 3.6, 6.4 + side, 12 + side, 2.2, CACTUS, M.Grass)
	end
end

local function dryingRack(folder: Folder, at: CFrame, rng: Random)
	for _, z in { -12, 12 } do
		decor(folder, Vector3.new(6, LEG + 27, 1.8), at * CFrame.new(12, (27 - LEG) / 2, z), WOOD, M.Wood)
	end
	for shelf = 0, 1 do
		local y = 2 + shelf * 12
		decor(folder, Vector3.new(9, 1.2, 27), at * CFrame.new(12, y, 0), rgb(168, 118, 80), M.WoodPlanks)
		for k = -1, 1 do
			local s = rng:NextNumber(5, 7)
			local z = k * 7.4
			decor(folder, Vector3.one * s, at * CFrame.new(12, y + 0.4 + s / 2, z), glazeOf(rng), M.SmoothPlastic, BALL)
			if shelf == 1 then
				drum(folder, at, 12, z, y + s * 0.92, y + s * 0.92 + 1.8, s * 0.6, CREAM, M.SmoothPlastic)
			end
		end
	end
	decor(folder, Vector3.new(14, 0.6, 28), at * CFrame.new(12, 28, 0) * CFrame.Angles(0, 0, math.rad(-12)), rgb(222, 120, 78), M.Fabric)
end

return {
	prop = kilnProp,
	landmark = kilnLandmark,
	trackside = Kit.deck({ roadKiln, roadAqueduct, roadCrane, potTotem, roadHoodoo, dryingRack }),
} :: Kit.World
