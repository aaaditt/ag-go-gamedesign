--!strict
-- The Big Wheel: the harvest fair. Every ride on the ground has a road through it, round it
-- or up it, and the biggest one turns inside the last loop.

local M = Enum.Material
local rgb = Color3.fromRGB

local WOOD, TIMBER = rgb(110, 78, 54), rgb(150, 112, 78)
local CREAM, BRASS = rgb(250, 238, 212), rgb(222, 170, 72)
local CORAL, TEAL = rgb(204, 88, 58), rgb(38, 142, 136)
local PLUM, GLOW = rgb(118, 74, 112), rgb(255, 196, 104)
local COATS = { CORAL, TEAL, BRASS, PLUM }

return function(ctx: any)
	local kit = ctx.kit
	local decor = kit.decor

	-- a beam from one spot to another
	local function beam(a: Vector3, b: Vector3, thick: number, color: Color3): BasePart
		return decor(ctx.folder, Vector3.new(thick, thick, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), color, M.Wood)
	end
	local function drum(cf: CFrame, height: number, width: number, color: Color3, material: Enum.Material?): BasePart
		return decor(ctx.folder, Vector3.new(height, width, width), cf * kit.UP, color, material or M.WoodPlanks, kit.CYL)
	end
	-- a pointed striped roof with a ball on top; `cf` is the middle of its underside
	local function canopy(cf: CFrame, width: number, height: number, steps: number, coat: Color3)
		for i = 1, steps do
			local share = (i - 1) / steps
			drum(cf * CFrame.new(0, height * (share + 0.5 / steps), 0), height / steps + 0.5, width * (1 - share), i % 2 == 0 and CREAM or coat, M.Fabric)
		end
		decor(ctx.folder, Vector3.one * width * 0.12, cf * CFrame.new(0, height + width * 0.04, 0), GLOW, M.Neon, kit.BALL)
	end
	-- a fair wheel turning round the X axis of `cf`
	local function wheel(cf: CFrame, radius: number, wide: number, count: number, speed: number)
		local hub = decor(ctx.folder, Vector3.new(wide + 8, radius * 0.22, radius * 0.22), cf, BRASS, M.Metal, kit.CYL)
		local parts: { BasePart } = {}
		local rim = radius * 0.86
		local long = 2 * rim * math.tan(math.pi / count) + 1
		for i = 1, count do
			local arm = cf * CFrame.Angles(2 * math.pi * i / count, 0, 0)
			for _, side in { -1, 1 } do
				table.insert(parts, decor(ctx.folder, Vector3.new(3, radius * 0.05, long), arm * CFrame.new(side * wide / 2, rim, 0), i % 2 == 0 and CREAM or CORAL, M.Metal))
				if i % 2 == 0 then
					table.insert(parts, decor(ctx.folder, Vector3.new(2, rim, radius * 0.03), arm * CFrame.new(side * wide / 2, rim / 2, 0), WOOD, M.Wood))
				end
			end
			-- round cabins look right whichever way up they are
			table.insert(parts, decor(ctx.folder, Vector3.new(wide * 0.8, radius * 0.17, radius * 0.17), arm * CFrame.new(0, rim, 0), COATS[i % 4 + 1], M.Metal, kit.CYL))
			table.insert(parts, decor(ctx.folder, Vector3.new(wide * 0.84, radius * 0.06, radius * 0.06), arm * CFrame.new(0, rim, 0), GLOW, M.Neon, kit.CYL))
		end
		kit.spinner(ctx.folder, hub, parts, Vector3.xAxis, speed)
	end

	-- the switchback railway: arches of lamps over the humps, trestles at the sides
	for i = 0, 3 do
		local arch = ctx.level("rails", i * 58)
		for k = 0, 8 do
			local turn = math.rad(-80 + k * 20)
			local spot = arch * CFrame.Angles(0, 0, turn) * CFrame.new(0, 46, 0)
			decor(ctx.folder, Vector3.new(17, 5, 5), spot, k % 2 == 0 and COATS[i + 1] or CREAM, M.WoodPlanks)
			decor(ctx.folder, Vector3.one * 4, spot * CFrame.new(0, 4, 0), GLOW, M.Neon, kit.BALL)
		end
		for _, side in { -1, 1 } do
			beam(arch * Vector3.new(side * 46, 8, 0), arch * Vector3.new(side * 58, -205, 0), 6, CREAM)
			beam(arch * Vector3.new(side * 47, -4, 0), arch * Vector3.new(side * 52, -80, -58), 3, WOOD)
		end
	end
	ctx.flush()

	-- the wall of death goes round the big top
	local top = ctx.level("wall", 215) * CFrame.new(-124, 0, 0)
	drum(top * CFrame.new(0, -50, 0), 190, 116, CORAL, M.Fabric)
	for i = 0, 11 do
		decor(ctx.folder, Vector3.new(14, 189, 5), top * CFrame.Angles(0, math.rad(i * 30), 0) * CFrame.new(0, -50, 57), CREAM, M.Fabric)
	end
	canopy(top * CFrame.new(0, 45, 0), 134, 62, 8, CORAL)
	ctx.flush()

	-- the lifting wheel: the road goes up one side of it and over the top
	local lift = ctx.level("lift", 70) * CFrame.new(0, 85, 0)
	wheel(lift, 57, 30, 12, 0.5)
	decor(ctx.folder, Vector3.new(104, 8, 8), lift, BRASS, M.Metal, kit.CYL)
	for _, side in { -1, 1 } do
		for _, z in { -34, 34 } do
			beam(lift * Vector3.new(side * 48, 3, 0), lift * Vector3.new(side * 52, -190, z), 8, z > 0 and CREAM or TEAL)
		end
	end
	ctx.flush()

	-- the helter-skelter: the road is the slide
	local slide = ctx.level("slide") * CFrame.new(88, 0, 0)
	for i = 0, 8 do
		drum(slide * CFrame.new(0, 40 - i * 34, 0), 34, 60 + i * 4, i % 2 == 0 and CREAM or TEAL)
	end
	drum(slide * CFrame.new(0, 60, 0), 6, 82, WOOD)
	for i = 0, 7 do
		decor(ctx.folder, Vector3.new(4, 26, 4), slide * CFrame.Angles(0, math.rad(i * 45), 0) * CFrame.new(0, 75, 30), CREAM, M.Wood)
	end
	canopy(slide * CFrame.new(0, 88, 0), 86, 52, 7, CORAL)
	ctx.flush()

	-- a carousel inside the long way round
	local split = ctx.level("alley")
	local ride = split * CFrame.new(-68, -30, -256)
	drum(ride * CFrame.new(0, -73, 0), 140, 58, WOOD)
	drum(ride, 5, 78, CORAL)
	drum(ride * CFrame.new(0, 18, 0), 34, 16, BRASS)
	local cap = drum(ride * CFrame.new(0, 37, 0), 5, 78, CREAM)
	local herd: { BasePart } = {}
	for i = 0, 7 do
		local seat = ride * CFrame.Angles(0, math.rad(i * 45), 0) * CFrame.new(0, 0, 29)
		table.insert(herd, decor(ctx.folder, Vector3.new(1.4, 34, 1.4), seat * CFrame.new(0, 18, 0), BRASS, M.Metal))
		local lie = 11 + i % 2 * 6
		table.insert(herd, kit.ellipsoid(ctx.folder, Vector3.new(12, 7, 6), seat * CFrame.new(0, lie, 0), COATS[i % 4 + 1], M.SmoothPlastic))
		table.insert(herd, kit.ellipsoid(ctx.folder, Vector3.new(5, 9, 4), seat * CFrame.new(6, lie + 5, 0) * CFrame.Angles(0, 0, -0.5), COATS[i % 4 + 1], M.SmoothPlastic))
	end
	kit.spinner(ctx.folder, cap, herd, Vector3.xAxis, 0.6)
	canopy(ride * CFrame.new(0, 40, 0), 84, 26, 5, TEAL)
	ctx.flush()

	-- the topsy-turvy house: its rooms roll over together with the road
	for i = 0, 9 do
		local room = ctx.at("topsy", 20 + i * 58)
		local coat = COATS[i % 4 + 1]
		for k = 0, 3 do
			local side = room * CFrame.Angles(0, 0, math.rad(k * 90))
			decor(ctx.folder, Vector3.new(118, 9, 14), side * CFrame.new(0, 57, 0), k % 2 == 0 and coat or CREAM, M.WoodPlanks)
			decor(ctx.folder, Vector3.new(80, 2, 3), side * CFrame.new(0, 52, 0), GLOW, M.Neon)
		end
		if i % 3 == 0 then -- blocks hold the house up
			for _, side in { -1, 1 } do
				decor(ctx.folder, Vector3.new(16, 80, 20), ctx.level("topsy", 20 + i * 58) * CFrame.new(side * 34, -96, 0), TIMBER, M.WoodPlanks)
			end
		end
		if i % 3 == 1 then -- the furniture stays on the floor, wherever that is
			for _, side in { -1, 1 } do
				decor(ctx.folder, Vector3.new(14, 2, 14), room * CFrame.new(side * 50, 10, -29), WOOD, M.Wood)
				decor(ctx.folder, Vector3.new(3, 14, 3), room * CFrame.new(side * 50, 3, -29), WOOD, M.Wood)
				decor(ctx.folder, Vector3.new(14, 2, 24), room * CFrame.new(side * 50, -4, -29), TIMBER, M.WoodPlanks)
			end
		end
	end
	ctx.flush()

	-- the teacups turn at both sides of the wide bend
	for i = 0, 5 do
		local side = i % 2 == 0 and 1 or -1
		local along = 70 + i * 66
		local cup = ctx.level("cups", along) * CFrame.new(side * (ctx.half("cups", along) + 39), -4, 0)
		local coat = COATS[i % 4 + 1]
		drum(cup * CFrame.new(0, -67, 0), 130, 20, CREAM)
		local saucer = drum(cup, 4, 48, CREAM, M.SmoothPlastic)
		local parts: { BasePart } = {
			drum(cup * CFrame.new(0, 6, 0), 9, 20, coat, M.SmoothPlastic),
			drum(cup * CFrame.new(0, 17, 0), 14, 31, coat, M.SmoothPlastic),
			drum(cup * CFrame.new(0, 25, 0), 3, 34, BRASS, M.Metal),
			drum(cup * CFrame.new(0, 26, 0), 2, 28, WOOD, M.SmoothPlastic),
			decor(ctx.folder, Vector3.new(8, 4, 4), cup * CFrame.new(18, 22, 0), coat, M.SmoothPlastic),
			decor(ctx.folder, Vector3.new(4, 14, 4), cup * CFrame.new(22, 17, 0), coat, M.SmoothPlastic),
			decor(ctx.folder, Vector3.new(8, 4, 4), cup * CFrame.new(18, 12, 0), coat, M.SmoothPlastic),
		}
		kit.spinner(ctx.folder, saucer, parts, Vector3.xAxis, side * 1.1)
	end
	ctx.flush()

	-- the Big Wheel
	local big = ctx.level("wheel", 70) * CFrame.new(34, 120, 0)
	wheel(big, 92, 38, 24, 0.35)
	decor(ctx.folder, Vector3.new(166, 14, 14), big, BRASS, M.Metal, kit.CYL)
	for _, side in { -1, 1 } do
		for _, z in { -64, 64 } do
			beam(big * Vector3.new(side * 79, 6, 0), big * Vector3.new(side * 84, -252, z), 11, z > 0 and CORAL or CREAM)
		end
		beam(big * Vector3.new(side * 81, -112, -34), big * Vector3.new(side * 81, -112, 34), 7, WOOD)
		-- a lit star on each end of the axle
		for k = 0, 3 do
			decor(ctx.folder, Vector3.new(3, 64, 7), big * CFrame.new(side * 90, 0, 0) * CFrame.Angles(math.rad(k * 45), 0, 0), k % 2 == 0 and GLOW or CREAM, k % 2 == 0 and M.Neon or M.Metal)
		end
	end
	ctx.flush()

	-- balloons tethered along the way out
	for i = 0, 5 do
		local side = i % 2 == 0 and 1 or -1
		local spot = ctx.level("wheel", 70 + 754 + 100 + i * 40) * CFrame.new(side * 62, 34 + i % 3 * 12, 0)
		kit.ellipsoid(ctx.folder, Vector3.new(26, 31, 26), spot, COATS[i % 4 + 1], M.Fabric)
		decor(ctx.folder, Vector3.new(0.8, 156, 0.8), spot * CFrame.new(0, -93, 0), CREAM, M.Fabric)
	end
end
