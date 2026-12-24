--!strict
-- First Spill: the granary loft, the hopper with its great spindle, the chute, and the Eye
-- Mills, whose sails turn round a hole you drive (and later fly) through.

local M = Enum.Material
local rgb = Color3.fromRGB

local WOOD, TIMBER = rgb(110, 78, 54), rgb(150, 112, 78)
local CREAM, BRASS = rgb(250, 238, 212), rgb(222, 170, 72)
local CORAL, TEAL = rgb(204, 88, 58), rgb(38, 142, 136)
local STRAW, GRAIN = rgb(230, 190, 98), rgb(238, 186, 76)
local SLATE, GLOW = rgb(92, 78, 74), rgb(255, 178, 84)

return function(ctx: any)
	local kit = ctx.kit
	local decor = kit.decor

	-- a beam from one spot to another
	local function beam(a: Vector3, b: Vector3, thick: number, color: Color3, material: Enum.Material): BasePart
		return decor(ctx.folder, Vector3.new(thick, thick, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), color, material)
	end
	-- a ring of straight pieces standing across `cf`, which looks through it
	local function ring(cf: CFrame, radius: number, count: number, thick: number, deep: number, colors: { Color3 }, material: Enum.Material): { BasePart }
		local out = {}
		local long = 2 * (radius + thick / 2) * math.tan(math.pi / count)
		for i = 1, count do
			local spot = cf * CFrame.Angles(0, 0, 2 * math.pi * i / count) * CFrame.new(0, radius, 0)
			table.insert(out, decor(ctx.folder, Vector3.new(long, thick, deep), spot, colors[i % #colors + 1], material))
		end
		return out
	end
	-- sails round a hole: nothing in the middle but air
	local function eyeSails(cf: CFrame, hole: number, reach: number, count: number, cloth: Color3, speed: number)
		local hub = decor(ctx.folder, Vector3.one, cf, BRASS, M.Metal)
		hub.Transparency = 1
		local parts = ring(cf, hole + 4, 16, 6, 6, { BRASS, WOOD }, M.Metal)
		local span = reach - hole
		for i = 1, count do
			local arm = cf * CFrame.Angles(0, 0, 2 * math.pi * i / count)
			table.insert(parts, decor(ctx.folder, Vector3.new(span * 0.05, span, 3), arm * CFrame.new(0, hole + span / 2 + 4, 0), WOOD, M.Wood))
			table.insert(parts, decor(ctx.folder, Vector3.new(span * 0.26, span * 0.72, 1), arm * CFrame.new(span * 0.16, hole + span * 0.62, 0), i % 2 == 0 and cloth or CREAM, M.Fabric))
			table.insert(parts, decor(ctx.folder, Vector3.new(span * 0.3, span * 0.03, 2), arm * CFrame.new(span * 0.16, hole + span * 0.98, 0), WOOD, M.Wood))
		end
		kit.spinner(ctx.folder, hub, parts, Vector3.zAxis, speed)
	end

	-- the loft: a barn over the road, open at both ends, with the floor falling away behind it.
	-- Its walls are only waist high: through it you see the hopper, the mills and the great windmill
	local loft = ctx.level("loft", -34)
	for _, side in { -1, 1 } do
		decor(ctx.folder, Vector3.new(6, 20, 70), loft * CFrame.new(side * 41, -8, 0), CORAL, M.WoodPlanks)
		for _, z in { -34, 0, 34 } do
			decor(ctx.folder, Vector3.new(7, 415, 7), loft * CFrame.new(side * 47, -135, z), CREAM, M.Wood)
		end
		decor(ctx.folder, Vector3.new(7, 4, 76), loft * CFrame.new(side * 41, 4, 0), CREAM, M.Wood)
	end
	kit.gable(ctx.folder, loft * CFrame.new(0, 72, 0) * CFrame.Angles(0, math.pi / 2, 0), 84, 104, 34, SLATE, M.WoodPlanks)
	decor(ctx.folder, Vector3.new(94, 5, 5), loft * CFrame.new(0, 70, -36), CREAM, M.Wood)
	beam(loft * Vector3.new(0, 83, -30), loft * Vector3.new(0, 83, -66), 5, WOOD, M.Wood) -- the hoist
	for i, x in { -32, 32 } do
		decor(ctx.folder, Vector3.new(0.8, 6, 0.8), loft * CFrame.new(x, 68, -30 + i * 20), STRAW, M.Fabric)
		kit.ellipsoid(ctx.folder, Vector3.new(8, 9, 8), loft * CFrame.new(x, 62, -30 + i * 20), rgb(214, 186, 140), M.Fabric)
	end
	-- grain runs down beside you
	for i = 0, 13 do
		for _, side in { -1, 1 } do
			local spot = ctx.at("loft", i * 20 + 4)
			decor(ctx.folder, Vector3.new(11, 5, 24), spot * CFrame.new(side * 41, -1 + ctx.rng:NextNumber(-1, 1), 0), kit.tint(ctx.rng, GRAIN, 0.07), M.Sand)
		end
	end
	ctx.flush()

	-- the hopper: a grain spindle with cogs down the middle, an open timber drum round it
	local mouth = ctx.level("hopper")
	local drain = ctx.level("chute", -80)
	local core = drain * Vector3.new(-86, 0, 0)
	local top, low = mouth.Position.Y + 70, drain.Position.Y - 140
	local stem = CFrame.new(core.X, 0, core.Z)
	decor(ctx.folder, Vector3.new(top - low, 22, 22), stem * CFrame.new(0, (top + low) / 2, 0) * kit.UP, GRAIN, M.Sand, kit.CYL)
	for i = 0, 3 do
		local y = drain.Position.Y + 20 + i * 62
		local hub = decor(ctx.folder, Vector3.new(9, 34, 34), stem * CFrame.new(0, y, 0) * kit.UP, BRASS, M.Metal, kit.CYL)
		local parts = {}
		for k = 1, 8 do
			table.insert(parts, decor(ctx.folder, Vector3.new(6, 5, 10), stem * CFrame.new(0, y, 0) * CFrame.Angles(0, math.rad(k * 45), 0) * CFrame.new(0, 0, 20), k % 2 == 0 and CORAL or WOOD, M.Wood))
		end
		kit.spinner(ctx.folder, hub, parts, Vector3.xAxis, i % 2 == 0 and 0.8 or -0.8)
	end
	decor(ctx.folder, Vector3.new(16, 50, 50), stem * CFrame.new(0, top + 8, 0) * kit.UP, TEAL, M.WoodPlanks, kit.CYL)
	kit.ellipsoid(ctx.folder, Vector3.new(50, 40, 50), stem * CFrame.new(0, top + 16, 0), CORAL, M.WoodPlanks)
	ctx.flush()
	local drum = CFrame.new((mouth * CFrame.new(-145, 0, 0)).Position)
	local tall = mouth.Position.Y - drain.Position.Y + 240
	for i = 0, 15 do
		local rib = drum * CFrame.Angles(0, math.rad(i * 22.5 + 11.25), 0) * CFrame.new(0, 60 - tall / 2, 200)
		local toRoad = mouth:PointToObjectSpace(rib.Position)
		local toChute = (rib.Position - ctx.level("chute", 40).Position) * Vector3.new(1, 0, 1)
		-- leave a door for the road in and the road out
		if (math.abs(toRoad.X) > 48 or toRoad.Z < -60) and toChute.Magnitude > 125 then
			decor(ctx.folder, Vector3.new(12, tall, 8), rib, i % 2 == 0 and CREAM or CORAL, M.WoodPlanks)
		end
	end
	ring(drum * CFrame.new(0, 66, 0) * CFrame.Angles(math.pi / 2, 0, 0), 200, 16, 10, 9, { WOOD, TIMBER }, M.Wood)
	ctx.flush()

	-- hoops and silos along the chute
	for _, along in { 172, 220, 268 } do
		ring(ctx.at("chute", along) * CFrame.new(0, 34, 0), 47, 14, 6, 8, { BRASS, TEAL }, M.Metal)
	end
	for i, along in { 90, 220, 350 } do
		local foot = ctx.level("chute", along) * Vector3.new(i % 2 == 0 and -112 or 112, -140, 0)
		kit.pillar(ctx.folder, foot, 206, 44, CREAM, M.Brick)
		for k = 1, 3 do
			kit.pillar(ctx.folder, foot + Vector3.new(0, k * 58, 0), 6, 47, CORAL, M.WoodPlanks)
		end
		decor(ctx.folder, Vector3.one * 45, CFrame.new(foot + Vector3.new(0, 206, 0)), BRASS, M.Metal, kit.BALL)
	end
	ctx.flush()

	-- the small Eye Mill: you drive through the middle of its sails
	local gate = ctx.level("gate", 150) * CFrame.new(0, 24, 0)
	eyeSails(gate, 52, 118, 8, CORAL, 0.5)
	ring(gate * CFrame.new(0, 0, 11), 60, 16, 9, 9, { CREAM, TEAL }, M.WoodPlanks)
	for _, side in { -1, 1 } do
		beam(gate * Vector3.new(side * 58, 14, 12), gate * Vector3.new(side * 94, -156, 14), 10, WOOD, M.Wood)
		beam(gate * Vector3.new(side * 58, 14, 14), gate * Vector3.new(side * 76, -156, 58), 8, TIMBER, M.Wood)
	end
	ctx.flush()

	-- the shortcut runs through a barn
	local split = ctx.level("sack")
	local barn = split * CFrame.new(0, -30, -255)
	for _, side in { -1, 1 } do
		decor(ctx.folder, Vector3.new(5, 74, 76), barn * CFrame.new(side * 32, 0, 0), CORAL, M.WoodPlanks)
		for _, z in { -37, 37 } do
			decor(ctx.folder, Vector3.new(7, 190, 5), barn * CFrame.new(side * 32, -57, z), CREAM, M.Wood)
		end
	end
	kit.gable(ctx.folder, barn * CFrame.new(0, 36, 0) * CFrame.Angles(0, math.pi / 2, 0), 88, 80, 26, SLATE, M.WoodPlanks)
	ctx.flush()

	-- The great Eye Mill: a tower with a hole through it, and you are shot through the hole.
	-- The flight is the one TrackShape reckons for the cannon: 330 studs, 130 down, at 135 a second.
	local lip = ctx.level("eye", 48)
	local function flight(away: number): CFrame
		local whole, t = 330 / 135, away / 135
		local up = (40 * whole * whole - 130) / whole
		return lip * CFrame.new(0, up * t - 40 * t * t + 8, -away)
	end
	local mill = flight(180)
	local hole = 62
	for i = -10, 5 do
		local y = i * 28 + 14
		local wide = 124 - i * 5
		local open = math.abs(y) < hole + 14 and math.sqrt(math.max((hole + 14) ^ 2 - (math.max(math.abs(y) - 14, 0)) ^ 2, 0)) or 0
		local coat = i % 2 == 0 and CREAM or TEAL
		if open > 0 then
			for _, side in { -1, 1 } do
				decor(ctx.folder, Vector3.new(wide - open, 28, 64), mill * CFrame.new(side * (wide + open) / 2, y, 0), coat, M.WoodPlanks)
			end
		else
			decor(ctx.folder, Vector3.new(wide * 2, 28, 64), mill * CFrame.new(0, y, 0), coat, M.WoodPlanks)
		end
	end
	kit.ellipsoid(ctx.folder, Vector3.new(214, 130, 96), mill * CFrame.new(0, 166, 0), CORAL, M.WoodPlanks)
	decor(ctx.folder, Vector3.one * 24, mill * CFrame.new(0, 238, 0), BRASS, M.Metal, kit.BALL)
	for _, z in { -30, 0, 30 } do
		ring(mill * CFrame.new(0, 0, z), hole + 5, 20, 8, 12, z == 0 and { GLOW } or { WOOD, BRASS }, z == 0 and M.Neon or M.Metal)
	end
	eyeSails(mill * CFrame.new(0, 0, 44), hole, 205, 8, CORAL, 0.42)
	eyeSails(mill * CFrame.new(0, 0, -44), hole, 180, 6, TEAL, -0.55)
	ctx.flush()

	-- soft landing: hay heaped up on both sides
	for i = 0, 4 do
		for _, side in { -1, 1 } do
			local spot = ctx.level("eye", 62 + i * 26) * CFrame.new(side * (66 + i % 2 * 8), -8, 0)
			kit.ellipsoid(ctx.folder, Vector3.new(34, 44 - i * 4, 34), spot, kit.tint(ctx.rng, STRAW, 0.08), M.Fabric)
		end
	end
end
