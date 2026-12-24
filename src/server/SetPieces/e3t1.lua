--!strict
-- Lamplighter Lane: one colossal paper lantern. The road winds down round it, turns over
-- and comes back through its foot. A brass lamplighter shows the way.

local Shapes = require(script.Parent.Parent:WaitForChild("SceneryShapes"))

local glow, post, bar, bend, lamp, shine = Shapes.glow, Shapes.post, Shapes.bar, Shapes.bend, Shapes.lamp, Shapes.shine
local rgb = Color3.fromRGB
local v3 = Vector3.new
local M = Enum.Material

local SNOW = rgb(222, 232, 250)
local ROCK = rgb(66, 74, 104)
local ICE = rgb(118, 176, 240)
local WOOD = rgb(112, 70, 46)
local DARK_WOOD = rgb(70, 46, 38)
local IRON = rgb(46, 48, 68)
local BRASS = rgb(196, 146, 70)
local COAT = rgb(52, 62, 116)
local SCARF = rgb(186, 62, 52)
local PAPER = rgb(255, 176, 92)
local PALE_PAPER = rgb(255, 208, 138)
local AMBER = rgb(255, 160, 72)
local GOLD = rgb(255, 200, 112)

local FOOT = -120

return function(ctx)
	local kit = ctx.kit
	local decor, blob, gable = kit.decor, kit.ellipsoid, kit.gable
	local rng: Random = ctx.rng

	-- lamps on a sagging line between two points of `base`
	local function lampLine(base: CFrame, from: Vector3, to: Vector3, sag: number, count: number, size: number)
		local points = { from }
		for i = 1, count do
			local t = i / (count + 1)
			table.insert(points, from:Lerp(to, t) - v3(0, sag * 4 * t * (1 - t), 0))
		end
		table.insert(points, to)
		bend(ctx.folder, base, points, 0.5, 0.5, IRON, M.Metal)
		for i = 2, count + 1 do
			lamp(ctx.folder, base * CFrame.new(points[i]), size, i % 2 == 0 and AMBER or GOLD, IRON)
		end
	end

	-- the lamplighter, as tall as a church, faces -Z and holds his wick out in front
	local function lamplighter(base: CFrame, reach: number)
		local folder = ctx.folder
		post(folder, base, v3(0, FOOT, 0), -FOOT - 34, 52, ROCK, M.Slate)
		post(folder, base, v3(0, -36, 0), 4, 58, SNOW, M.Snow)
		for side = -1, 1, 2 do
			post(folder, base, v3(side * 9, -32, 0), 34, 9, IRON, M.Metal)
			blob(folder, v3(13, 10, 22), base * CFrame.new(side * 9, -29, -4), DARK_WOOD, M.Leather)
		end
		for i = 0, 4 do -- the coat, wide at the hem
			post(folder, base, v3(0, -4 + i * 11, 0), 11.4, 40 - i * 4, i % 2 == 0 and COAT or rgb(60, 72, 130), M.Fabric)
		end
		for i = 0, 3 do
			blob(folder, v3(3.4, 3.4, 3.4), base * CFrame.new(0, 4 + i * 11, -19.4 + i * 2), BRASS, M.Metal)
		end
		blob(folder, v3(34, 16, 28), base * CFrame.new(0, 50, 0), COAT, M.Fabric)
		post(folder, base, v3(0, 54, 0), 7, 21, SCARF, M.Fabric)
		decor(folder, v3(7, 26, 3), base * CFrame.new(9, 45, -13) * CFrame.Angles(0.16, 0, 0.1), SCARF, M.Fabric)
		blob(folder, v3(23, 25, 23), base * CFrame.new(0, 71, 0), BRASS, M.Metal)
		for side = -1, 1, 2 do
			glow(folder, v3(4.4, 4.4, 3), base * CFrame.new(side * 5, 73, -10.2), GOLD)
		end
		blob(folder, v3(5, 5, 9), base * CFrame.new(0, 69, -13), BRASS, M.CorrodedMetal)
		post(folder, base, v3(0, 80, 0), 2, 38, IRON, M.Fabric)
		post(folder, base, v3(0, 82, 0), 24, 23, IRON, M.Fabric)
		post(folder, base, v3(0, 83, 0), 4, 24, SCARF, M.Fabric)
		-- arms, pole and the burning wick over the road
		local grip, low = v3(12, 52, -30), v3(-10, 36, -26)
		bar(folder, base, v3(17, 50, 0), v3(20, 40, -16), 10, COAT, M.Fabric)
		bar(folder, base, v3(20, 40, -16), grip, 9, COAT, M.Fabric)
		bar(folder, base, v3(-17, 50, 0), low, 10, COAT, M.Fabric)
		blob(folder, v3(9, 9, 9), base * CFrame.new(grip), BRASS, M.Metal)
		blob(folder, v3(9, 9, 9), base * CFrame.new(low), BRASS, M.Metal)
		local tip = v3(2, 78, -reach)
		bar(folder, base, v3(-14, 30, -14), tip, 2.6, WOOD, M.Wood)
		blob(folder, v3(12, 18, 12), base * CFrame.new(tip + v3(0, 5, 0)), AMBER, M.Neon).CastShadow = false
		local heart = blob(folder, v3(7, 11, 7), base * CFrame.new(tip + v3(0, 15, 0)), GOLD, M.Neon)
		shine(heart, AMBER, 60)
	end

	-- a tall crooked town house; `base` is at the eaves, its front to -X
	local function house(base: CFrame, wide: number, deep: number, tall: number, legs: number)
		local folder = ctx.folder
		local wall = kit.tint(rng, rng:NextNumber() < 0.5 and WOOD or rgb(92, 84, 122), 0.12)
		decor(folder, v3(deep, tall, wide), base * CFrame.new(0, -tall / 2, 0), wall, M.WoodPlanks)
		decor(folder, v3(deep * 0.9, legs, wide * 0.9), base * CFrame.new(0, -tall - legs / 2, 0), ROCK, M.Cobblestone)
		decor(folder, v3(deep + 5, 2, wide + 3), base * CFrame.new(0, -tall * 0.5, 0), DARK_WOOD, M.Wood)
		gable(folder, base, deep + 6, wide + 7, wide * 0.8, DARK_WOOD, M.WoodPlanks)
		gable(folder, base * CFrame.new(1, wide * 0.24, 0), deep + 4, (wide + 7) * 0.76, wide * 0.68, SNOW, M.Snow)
		for i = 0, 1 do
			for side = -1, 1, 2 do
				glow(folder, v3(deep + 0.8, tall * 0.2, wide * 0.2), base * CFrame.new(0, -tall * (0.24 + 0.46 * i), side * wide * 0.24), i == 0 and AMBER or GOLD)
			end
		end
		local stack = decor(folder, v3(5, wide * 0.9, 5), base * CFrame.new(deep * 0.2, wide * 0.6, wide * 0.24), ROCK, M.Cobblestone)
		stack.CastShadow = false
	end

	-- the leap, under the burning wick
	lamplighter(ctx.level("spark", 20) * CFrame.new(96, 0, -56) * CFrame.Angles(0, math.pi / 2, 0), 90)
	ctx.flush()

	-- the wall ride goes along the eaves of a town
	for i = 0, 6 do
		local wide = rng:NextNumber(30, 38)
		house(ctx.level("eaves", 30 + i * 52) * CFrame.new(-(82 + i % 2 * 12), rng:NextNumber(34, 62), 0) * CFrame.Angles(0, math.pi, rng:NextNumber(-0.04, 0.04)), wide, 34, 70, 90)
		if i % 3 == 2 then
			ctx.flush()
		end
	end
	for i = 0, 2 do -- and over roofs on the inside
		house(ctx.level("eaves", 90 + i * 90) * CFrame.new(76, -26 - i * 4, 0), 34, 34, 40, 60)
	end
	ctx.flush()

	-- the shortcut: a lane of rope and lamps
	local from, till = ctx.level("ropewalk", 0).Position, ctx.level("landing", 0).Position
	for i = 0, 7 do
		local spot = from:Lerp(till, 0.24 + i * 0.075)
		local base = CFrame.lookAlong(spot, ((till - from) * v3(1, 0, 1)).Unit)
		local high = 42 + i % 2 * 5
		for side = -1, 1, 2 do
			post(ctx.folder, base, v3(side * 27, FOOT, 0), high - FOOT, 2.6, DARK_WOOD, M.Wood)
			blob(ctx.folder, v3(6, 4, 6), base * CFrame.new(side * 27, high, 0), SNOW, M.Snow)
		end
		lampLine(base, v3(-27, high, 0), v3(27, high, 0), 3, 3, 4.6)
	end
	ctx.flush()

	-- the great lantern
	local ROUND = math.pi * (92 + 136) * 2
	local function middle(share: number): Vector3
		local r = 92 + 44 * share
		return (ctx.level("lantern", ROUND * share) * CFrame.new(-r, 0, 0)).Position
	end
	local top, foot = middle(0), middle(1)
	local near, best = ctx.level("heart", 0), math.huge -- where the pipe goes through
	for along = 0, 720, 6 do
		local cf = ctx.level("heart", along)
		local away = ((cf.Position - foot) * v3(1, 0, 1)).Magnitude
		if away < best then
			near, best = cf, away
		end
	end
	local gate = CFrame.lookAlong(v3(foot.X, near.Position.Y, foot.Z), near.LookVector)
	local floorY = near.Position.Y + 88

	local function drum(y: number, height: number, width: number, color: Color3, material: Enum.Material, neon: boolean?)
		local share = math.clamp((top.Y - y) / (top.Y - foot.Y), 0, 1)
		local at = top:Lerp(foot, share)
		local p = decor(ctx.folder, v3(height, width, width), CFrame.new(at.X, y, at.Z) * kit.UP, color, material, kit.CYL)
		p.CastShadow = not neon
		return p
	end
	-- half its width where the road leaves room for it, a bowl below that
	local function radius(y: number): number
		if y < foot.Y then
			return 62 + 30 * math.clamp((y - floorY) / (foot.Y - floorY), 0, 1)
		end
		return 92 - 44 * math.clamp((y - foot.Y) / (top.Y - foot.Y), 0, 1)
	end
	local crown = top.Y + 40
	local bands = 15
	local step = (crown - floorY) / bands
	for i = 0, bands - 1 do
		local y = floorY + (i + 0.5) * step
		local wide = radius(y) * 2
		drum(y, step - 3, wide, i % 2 == 0 and PAPER or PALE_PAPER, M.SmoothPlastic)
		drum(y - step / 2, 3.4, wide + 3, i % 3 == 0 and AMBER or IRON, i % 3 == 0 and M.Neon or M.Metal, true)
	end
	ctx.flush()
	for k = 0, 9 do -- ribs of iron down the paper
		local a = k * math.pi / 5
		local points = {}
		for i = 0, 5 do
			local y = floorY + (crown - floorY) * i / 5
			local at = top:Lerp(foot, math.clamp((top.Y - y) / (top.Y - foot.Y), 0, 1))
			local r = radius(y) + 1.2
			table.insert(points, v3(at.X + math.cos(a) * r, y, at.Z + math.sin(a) * r))
		end
		bend(ctx.folder, CFrame.identity, points, 3, 2.4, IRON, M.Metal)
	end
	ctx.flush()
	-- crown: a burning room under a snowed roof
	drum(crown + 3, 8, 124, IRON, M.Metal)
	drum(crown + 9, 5, 116, SNOW, M.Snow)
	shine(drum(crown + 42, 62, 62, GOLD, M.Neon, true), AMBER, 60)
	for k = 0, 7 do
		post(ctx.folder, CFrame.new(top.X, crown + 10, top.Z) * CFrame.Angles(0, k * math.pi / 4, 0), v3(38, 0, 0), 64, 4, BRASS, M.Metal)
	end
	for i = 0, 6 do
		drum(crown + 79 + i * 11, 11.4, 104 - i * 14.5, i % 2 == 0 and IRON or SNOW, i % 2 == 0 and M.Metal or M.Snow)
	end
	drum(crown + 172, 34, 5, BRASS, M.Metal)
	blob(ctx.folder, v3(17, 17, 17), CFrame.new(top.X, crown + 192, top.Z), AMBER, M.Neon).CastShadow = false
	ctx.flush()
	-- foot: legs and lit paper beside the pipe, the flame over it
	for side = -1, 1, 2 do
		for k = -1, 1 do
			local a = k * math.rad(43)
			post(ctx.folder, gate, v3(side * math.cos(a) * 82, FOOT, math.sin(a) * 82), 92 - FOOT, 15, ROCK, M.Cobblestone)
			post(ctx.folder, gate, v3(side * math.cos(a) * 82, 0, math.sin(a) * 82), 4, 19, BRASS, M.Metal)
		end
		for k = -1, 1, 2 do
			local panel = gate * CFrame.Angles(0, -side * k * math.rad(21.5), 0) * CFrame.new(side * 78, 30, 0)
			decor(ctx.folder, v3(3, 92, 44), panel, k == side and PAPER or PALE_PAPER, M.SmoothPlastic)
			for y = -30, 30, 30 do
				decor(ctx.folder, v3(4.4, 2.4, 45), panel * CFrame.new(0, y, 0), IRON, M.Metal)
			end
		end
	end
	decor(ctx.folder, v3(5, 178, 178), gate * CFrame.new(0, 90, 0) * kit.UP, IRON, M.Metal, kit.CYL)
	local flame = decor(ctx.folder, v3(4, 96, 96), gate * CFrame.new(0, 85.6, 0) * kit.UP, GOLD, M.Neon, kit.CYL)
	flame.CastShadow = false
	shine(flame, AMBER, 60)
	ctx.flush()
	-- strings of lamps from the crown to masts out in the snow
	for _, turn in { 22, 54, 88, 150 } do
		local a = math.rad(turn)
		local base = CFrame.new(top.X, 0, top.Z) * CFrame.Angles(0, a, 0)
		post(ctx.folder, base, v3(270, foot.Y - 380, 0), 540, 6, IRON, M.Metal)
		blob(ctx.folder, v3(13, 13, 13), base * CFrame.new(270, foot.Y + 164, 0), AMBER, M.Neon).CastShadow = false
		lampLine(base, v3(56, crown + 72, 0), v3(270, foot.Y + 158, 0), 14, 6, 12)
	end
	ctx.flush()

	-- an avenue of lamps from the lantern to the line
	for i = 0, 4 do
		local base = ctx.level("heart", 750 + i * 38)
		local x = ctx.half("heart", 750 + i * 38) + 12
		for side = -1, 1, 2 do
			post(ctx.folder, base, v3(side * x, FOOT, 0), 40 - FOOT, 2.6, IRON, M.Metal)
			bar(ctx.folder, base, v3(side * x, 40, 0), v3(side * (x - 5), 43, 0), 1.4, IRON, M.Metal)
			lamp(ctx.folder, base * CFrame.new(side * (x - 4), 42, 0), 9, i % 2 == 0 and AMBER or GOLD, IRON)
			decor(ctx.folder, v3(3, 8, 8), base * CFrame.new(side * x, 0, 0) * kit.UP, ICE, M.Ice, kit.CYL)
		end
	end
	ctx.flush()
end
