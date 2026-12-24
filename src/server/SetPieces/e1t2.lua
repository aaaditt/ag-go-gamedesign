--!strict
-- Millrace Coil: the road is the river, and everything beside it is what a river drives:
-- the aqueduct, the weir, the millpond, the water screw and the three great wheels.

local M = Enum.Material
local rgb = Color3.fromRGB

local WOOD, TIMBER = rgb(110, 78, 54), rgb(150, 112, 78)
local CREAM, BRASS = rgb(250, 238, 212), rgb(222, 170, 72)
local CORAL, TEAL = rgb(204, 88, 58), rgb(38, 142, 136)
local STONE, SLATE = rgb(168, 154, 132), rgb(92, 78, 74)
local WATER, FOAM = rgb(70, 176, 184), rgb(226, 246, 242)

return function(ctx: any)
	local kit = ctx.kit
	local decor = kit.decor

	-- a beam from one spot to another
	local function beam(a: Vector3, b: Vector3, thick: number, color: Color3): BasePart
		return decor(ctx.folder, Vector3.new(thick, thick, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), color, M.Wood)
	end
	-- a sheet of falling water; `cf` is the middle of its top edge
	local function fall(cf: CFrame, wide: number, tall: number)
		local sheet = decor(ctx.folder, Vector3.new(wide, tall, 2), cf * CFrame.new(0, -tall / 2, 0), WATER, M.Glass)
		sheet.Transparency = 0.25
		for i = 1, 4 do
			local x = wide * (i - 2.5) / 4 + ctx.rng:NextNumber(-3, 3)
			decor(ctx.folder, Vector3.new(wide * 0.07, tall * 0.96, 2.8), cf * CFrame.new(x, -tall / 2, 0), FOAM, M.SmoothPlastic).Transparency = 0.35
		end
	end
	-- a water wheel turning round the X axis of `cf`
	local function wheel(cf: CFrame, radius: number, wide: number, count: number, rim: Color3, speed: number)
		local hub = decor(ctx.folder, Vector3.new(wide + 6, radius * 0.3, radius * 0.3), cf, BRASS, M.Metal, kit.CYL)
		local parts: { BasePart } = {}
		local long = 2 * radius * math.tan(math.pi / count)
		for i = 1, count do
			local arm = cf * CFrame.Angles(2 * math.pi * i / count, 0, 0)
			for _, side in { -1, 1 } do
				table.insert(parts, decor(ctx.folder, Vector3.new(3, radius * 0.12, long), arm * CFrame.new(side * wide / 2, radius * 0.9, 0), rim, M.WoodPlanks))
			end
			table.insert(parts, decor(ctx.folder, Vector3.new(wide, radius * 0.2, 1.6), arm * CFrame.new(0, radius * 0.88, 0), i % 2 == 0 and TIMBER or CREAM, M.WoodPlanks))
		end
		for i = 0, 3 do
			for _, side in { -1, 1 } do
				table.insert(parts, decor(ctx.folder, Vector3.new(2.4, radius * 1.7, radius * 0.07), cf * CFrame.Angles(math.rad(i * 45), 0, 0) * CFrame.new(side * wide / 2, 0, 0), WOOD, M.Wood))
			end
		end
		kit.spinner(ctx.folder, hub, parts, Vector3.xAxis, speed)
	end

	-- the flume stands on a brick aqueduct
	for i = 0, 6 do
		local pier = ctx.level("flume", 20 + i * 62)
		local tall = i == 6 and 610 or 132 -- the last one stands down in the lower valley
		decor(ctx.folder, Vector3.new(34, tall, 14), pier * CFrame.new(0, -8 - tall / 2, 0), STONE, M.Brick)
		decor(ctx.folder, Vector3.new(48, 8, 24), pier * CFrame.new(0, -12, 0), CREAM, M.Brick)
		for _, z in { -17, 17 } do -- the shoulders of the arches
			decor(ctx.folder, Vector3.new(30, 7, 32), pier * CFrame.new(0, -30, z) * CFrame.Angles(math.rad(z > 0 and -38 or 38), 0, 0), STONE, M.Brick)
		end
	end
	for _, along in { 90, 210, 330 } do -- and spills over its rim
		local spot = ctx.level("flume", along)
		for _, side in { -1, 1 } do
			local out = spot * CFrame.new(side * 70, 20, 0) * CFrame.Angles(0, math.pi / 2, 0)
			decor(ctx.folder, Vector3.new(24, 4, 10), out * CFrame.new(0, 1, 0), TIMBER, M.WoodPlanks)
			fall(out, 20, 165)
			decor(ctx.folder, Vector3.new(6, 165, 6), spot * CFrame.new(side * 78, -63, 0), WOOD, M.Wood)
		end
	end
	ctx.flush()

	-- the weir: water drops away under the leap, between two lifting towers
	local lip = ctx.level("weir", 40)
	fall(lip * CFrame.new(0, -7, -8), 92, 690)
	decor(ctx.folder, Vector3.new(100, 680, 14), lip * CFrame.new(0, -354, 6), STONE, M.Brick)
	for _, side in { -1, 1 } do
		local tower = lip * CFrame.new(side * 50, 0, 0)
		decor(ctx.folder, Vector3.new(24, 740, 26), tower * CFrame.new(0, -328, 0), STONE, M.Brick)
		decor(ctx.folder, Vector3.new(28, 6, 30), tower * CFrame.new(0, 40, 0), CREAM, M.Brick)
		kit.gable(ctx.folder, tower * CFrame.new(0, 43, 0), 32, 36, 20, CORAL, M.WoodPlanks)
		wheel(tower * CFrame.new(side * 26, 0, 0), 26, 12, 10, TEAL, 0.9)
		kit.ellipsoid(ctx.folder, Vector3.new(50, 22, 36), lip * CFrame.new(side * 26, -690, -12), FOAM, M.SmoothPlastic)
	end
	beam(lip * Vector3.new(-50, 50, 0), lip * Vector3.new(50, 50, 0), 7, WOOD)
	ctx.flush()

	-- the millpond lies inside the long way round, with a wheel standing in it
	local split = ctx.level("sluice")
	local pond = split * CFrame.new(92, -56, -242)
	decor(ctx.folder, Vector3.new(6, 110, 110), pond * kit.UP, WATER, M.Glass, kit.CYL).Transparency = 0.15
	decor(ctx.folder, Vector3.new(30, 116, 116), pond * CFrame.new(0, -17, 0) * kit.UP, STONE, M.Brick, kit.CYL)
	decor(ctx.folder, Vector3.new(420, 46, 46), pond * CFrame.new(0, -235, 0) * kit.UP, STONE, M.Brick, kit.CYL)
	wheel(pond * CFrame.new(0, 26, 0) * CFrame.Angles(0, 0.5, 0), 42, 18, 12, CORAL, 0.6)
	for _, side in { -1, 1 } do
		decor(ctx.folder, Vector3.new(5, 34, 12), pond * CFrame.Angles(0, 0.5, 0) * CFrame.new(side * 15, 14, 0), WOOD, M.Wood)
	end
	-- the sluice over the shortcut
	local sluice = split * CFrame.new(0, -34, -295)
	for _, side in { -1, 1 } do
		decor(ctx.folder, Vector3.new(8, 540, 10), sluice * CFrame.new(side * 32, -210, 0), WOOD, M.Wood)
	end
	decor(ctx.folder, Vector3.new(74, 14, 8), sluice * CFrame.new(0, 52, 0), TIMBER, M.WoodPlanks)
	ctx.flush()

	-- the great fall: you roll over the brink and drop behind the wheel, inside the water
	local brink = ctx.at("fall", 318)
	local ahead = ctx.level("fall", 318)
	local eye = CFrame.lookAlong(brink.Position + Vector3.new(0, -88, 0), ahead.LookVector)
	wheel(eye, 54, 40, 14, TEAL, -0.7)
	for _, side in { -1, 1 } do
		beam(eye * Vector3.new(side * 52, 4, 0), eye * Vector3.new(side * 62, -214, 40), 8, WOOD)
		beam(eye * Vector3.new(side * 52, 4, 0), eye * Vector3.new(side * 62, -214, -40), 8, TIMBER)
	end
	decor(ctx.folder, Vector3.new(112, 9, 9), eye, BRASS, M.Metal, kit.CYL)
	fall(eye * CFrame.new(0, 90, -124), 120, 290)
	decor(ctx.folder, Vector3.new(136, 14, 26), eye * CFrame.new(0, 96, -132), STONE, M.Brick)
	for _, side in { -1, 1 } do
		decor(ctx.folder, Vector3.new(20, 320, 30), eye * CFrame.new(side * 70, -56, -132), STONE, M.Brick)
		kit.ellipsoid(ctx.folder, Vector3.new(60, 30, 40), eye * CFrame.new(side * 30, -196, -130), FOAM, M.SmoothPlastic)
	end
	ctx.flush()

	-- the water screw turns round the rolling road
	local from, till = ctx.level("screw", 36).Position, ctx.level("screw", 372).Position
	local axis = CFrame.lookAt((from + till) / 2, till)
	local long = (till - from).Magnitude
	local hub = decor(ctx.folder, Vector3.one, axis, BRASS, M.Metal)
	hub.Transparency = 1
	local blades: { BasePart } = {}
	local count = 60
	for i = 0, count - 1 do
		local spot = axis * CFrame.new(0, 0, long * (0.5 - i / (count - 1))) * CFrame.Angles(0, 0, i / count * math.pi * 6)
		table.insert(blades, decor(ctx.folder, Vector3.new(24, 13, 4), spot * CFrame.new(0, 60, 0) * CFrame.Angles(0, 0.26, 0), i % 2 == 0 and TEAL or CREAM, M.WoodPlanks))
	end
	kit.spinner(ctx.folder, hub, blades, Vector3.zAxis, 0.7)
	for _, z in { -0.5, 0, 0.5 } do
		for i = 1, 16 do
			local spot = axis * CFrame.new(0, 0, long * z) * CFrame.Angles(0, 0, i * math.pi / 8)
			decor(ctx.folder, Vector3.new(30, 6, 9), spot * CFrame.new(0, 72, 0), i % 2 == 0 and BRASS or WOOD, M.Metal)
		end
		for _, side in { -1, 1 } do
			beam(axis * Vector3.new(side * 66, -30, long * z), axis * Vector3.new(side * 92, -150, long * z), 9, WOOD)
		end
	end
	ctx.flush()

	-- three great wheels on one axle, and the road winds round all of them
	local foot = ctx.level("coil", 70)
	local mid = foot * CFrame.new(102, 85, 0)
	decor(ctx.folder, Vector3.new(330, 12, 12), mid, BRASS, M.Metal, kit.CYL)
	for i, coat in { CORAL, TEAL, CORAL } do
		wheel(mid * CFrame.new((i - 2) * 68, 0, 0), 54, 30, 16, coat, i == 2 and -0.5 or 0.5)
	end
	for _, side in { -1, 1 } do
		for _, z in { -46, 46 } do
			beam(mid * Vector3.new(side * 154, 4, 0), mid * Vector3.new(side * 158, -205, z), 10, WOOD)
		end
	end
	ctx.flush()

	-- the mill they drive, with a race pouring past its end
	local mill = mid * CFrame.new(212, 0, 0)
	decor(ctx.folder, Vector3.new(80, 250, 96), mill * CFrame.new(0, -90, 0), CREAM, M.WoodPlanks)
	decor(ctx.folder, Vector3.new(84, 60, 100), mill * CFrame.new(0, -178, 0), STONE, M.Brick)
	kit.gable(ctx.folder, mill * CFrame.new(0, 35, 0), 92, 116, 52, CORAL, M.WoodPlanks)
	for _, z in { -49, 49 } do
		for _, x in { -22, 22 } do
			for _, y in { -70, -20 } do
				decor(ctx.folder, Vector3.new(16, 22, 2), mill * CFrame.new(x, y, z), rgb(255, 178, 84), M.Neon)
			end
		end
		decor(ctx.folder, Vector3.new(82, 6, 3), mill * CFrame.new(0, -44, z), WOOD, M.Wood)
	end
	local stack = kit.pillar(ctx.folder, mill * Vector3.new(22, 40, 20), 70, 16, SLATE, M.Brick)
	kit.smoke(stack, FOAM, 10)
	decor(ctx.folder, Vector3.new(20, 8, 150), mill * CFrame.new(56, 60, 0), TIMBER, M.WoodPlanks)
	fall(mill * CFrame.new(56, 60, -78), 18, 268)
	fall(mill * CFrame.new(56, 60, 78), 18, 268)
end
