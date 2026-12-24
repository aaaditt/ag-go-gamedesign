--!strict
-- Lightning Ladder: one storm mast with the whole course wound about it. Every flip runs
-- between the wheels of a dynamo, and what they make leaps from the mast to the road.

local Shapes = require(script.Parent.Parent:WaitForChild("SceneryShapes"))
local glow, post, bar, bend, crystal, shine = Shapes.glow, Shapes.post, Shapes.bar, Shapes.bend, Shapes.crystal, Shapes.shine

local rgb = Color3.fromRGB
local v3 = Vector3.new

local IRON = rgb(50, 50, 66)
local BRASS = rgb(204, 150, 68)
local COPPER = rgb(74, 150, 134)
local SPARK = rgb(196, 226, 255)
local VIOLET = rgb(160, 132, 255)
local PINK = rgb(255, 120, 186)
local CLOUD = rgb(92, 78, 122)
local PALE = rgb(170, 134, 170)
local METAL = Enum.Material.Metal
local RUST = Enum.Material.CorrodedMetal

return function(ctx)
	local kit = ctx.kit
	local decor, blob = kit.decor, kit.ellipsoid

	-- a jagged bolt between two places in the world
	local function bolt(from: Vector3, to: Vector3, thick: number, color: Color3)
		local reach = to - from
		local side = reach:Cross(Vector3.yAxis).Unit
		local points = { from }
		for i = 1, 5 do
			local kink = (i % 2 == 0 and 1 or -1) * reach.Magnitude * 0.06
			table.insert(points, from + reach * (i / 6 + (i % 2) * 0.04) + side * kink)
		end
		table.insert(points, to)
		bend(ctx.folder, CFrame.new(), points, thick, thick * 0.5, color, Enum.Material.Neon)
	end

	-- storm cloud: `cf` is its middle
	local function cloud(cf: CFrame, size: number)
		for i = 0, 3 do
			local k = 1 - i * 0.13
			local spot = cf * CFrame.Angles(0, i * 2.2, 0) * CFrame.new(i == 0 and 0 or size * 0.3, (i % 2) * size * 0.16, 0)
			blob(ctx.folder, v3(size * k, size * 0.62 * k, size * k), spot, i % 2 == 0 and CLOUD or PALE, Enum.Material.SmoothPlastic)
		end
	end

	-- two great wheels, one either side of a half loop; `middle` is the loop's own middle
	local function dynamo(middle: CFrame, radius: number, color: Color3)
		for side = -1, 1, 2 do
			local face = middle * CFrame.new(side * 68, 0, 0)
			local parts: { BasePart } = {}
			for i = 1, 12 do
				local spin = face * CFrame.Angles(i * math.pi / 6, 0, 0)
				table.insert(parts, decor(ctx.folder, v3(10, 11, radius * 0.56), spin * CFrame.new(0, radius, 0), i % 2 == 0 and COPPER or BRASS, METAL))
				if i % 2 == 0 then
					table.insert(parts, decor(ctx.folder, v3(6, radius, 7), spin * CFrame.new(0, radius * 0.5, 0), IRON, RUST))
				else
					table.insert(parts, glow(ctx.folder, v3(12, 7, radius * 0.24), spin * CFrame.new(0, radius + 7, 0), color))
				end
			end
			local hub = decor(ctx.folder, v3(16, radius * 0.4, radius * 0.4), face, BRASS, METAL, kit.CYL)
			kit.spinner(ctx.folder, hub, parts, Vector3.xAxis, side * 0.7)
		end
		ctx.flush()
	end

	-- a cloud with a hole in it, and the road drops through the hole
	for i = 0, 2 do
		for side = -1, 1, 2 do
			local down = ctx.level("drop", 60 + i * 80)
			cloud(down * CFrame.new(side * (96 + i * 8), 6, 0), 84)
			bolt(down * v3(side * 74, -12, 0), down * v3(side * (62 + i * 8), -110, -30), 3, i == 1 and PINK or SPARK)
		end
	end
	ctx.flush()

	-- the mast
	local mast = ctx.start * CFrame.new(108, -1100, -1200) -- heights on it are the world's own
	local FOOT, TOP, TIERS = 250, 1090, 7
	local tall = (TOP - FOOT) / TIERS
	local function wide(y: number): number
		return 34 - 24 * (y - FOOT) / (TOP - FOOT)
	end
	for t = 0, TIERS - 1 do
		local low, high = FOOT + t * tall, FOOT + (t + 1) * tall
		local a, b = wide(low), wide(high)
		for i = 0, 3 do
			local spin = mast * CFrame.Angles(0, i * math.pi / 2, 0)
			bar(ctx.folder, spin, v3(a, low, a), v3(b, high, b), 8 - t * 0.5, IRON, RUST)
			bar(ctx.folder, spin, v3(a, low, a), v3(b, high, -b), 3.5, COPPER, METAL)
			bar(ctx.folder, spin, v3(a, low, -a), v3(b, high, b), 3.5, IRON, RUST)
		end
		post(ctx.folder, mast, v3(0, high - 4, 0), 8, b * 3.1, t % 2 == 0 and BRASS or COPPER, METAL)
		glow(ctx.folder, v3(3, b * 3.2, b * 3.2), mast * CFrame.new(0, high, 0) * kit.UP, t % 2 == 0 and VIOLET or SPARK, kit.CYL)
	end
	post(ctx.folder, mast, v3(0, FOOT, 0), TOP - FOOT, 9, VIOLET, Enum.Material.Neon)
	for i = 0, 4 do
		post(ctx.folder, mast, v3(0, TOP + i * 12, 0), 7, 56 - i * 8, i % 2 == 0 and BRASS or COPPER, METAL)
	end
	local ball = decor(ctx.folder, Vector3.one * 62, mast * CFrame.new(0, TOP + 88, 0), BRASS, METAL, kit.BALL)
	shine(ball, SPARK, 60)
	for i = 0, 5 do
		local spin = mast * CFrame.Angles(0, i * math.pi / 3, 0)
		bolt(spin * v3(26, TOP + 96, 0), spin * v3(130 + (i % 2) * 50, TOP + 170 - (i % 3) * 40, 0), 5, i % 2 == 0 and SPARK or PINK)
	end
	ctx.flush()

	-- a rod split like the road
	local isle = ctx.level("fork", 315) * CFrame.new(66, 0, 0)
	post(ctx.folder, isle, v3(0, -120, 0), 150, 12, IRON, RUST)
	for side = -1, 1, 2 do
		bend(ctx.folder, isle, { v3(0, 28, 0), v3(0, 46, side * 24), v3(0, 110, side * 30) }, 7, 5, COPPER, METAL)
		for i = 0, 2 do
			post(ctx.folder, isle, v3(0, 60 + i * 14, side * (25 + i * 2)), 5, 20 - i * 4, BRASS, METAL)
		end
		glow(ctx.folder, Vector3.one * 15, isle * CFrame.new(0, 116, side * 30), SPARK, kit.BALL)
	end
	bolt(isle * v3(0, 116, -24), isle * v3(0, 116, 24), 3, PINK)
	ctx.flush()

	dynamo(ctx.level("flip1", 320) * CFrame.new(0, -82, 0), 92, VIOLET)

	-- coils round the road that rolls over
	for i = 0, 5 do
		local base = ctx.at("barrel", 40 + i * 64)
		local lit = i % 2 == 0
		for k = 1, 12 do
			local spin = base * CFrame.Angles(0, 0, k * math.pi / 6)
			local tangent = 2 * 64 * math.tan(math.pi / 12) + 1
			if lit then
				decor(ctx.folder, v3(tangent, 7, 12), spin * CFrame.new(0, 64, 0), COPPER, METAL)
			else
				glow(ctx.folder, v3(tangent, 4, 5), spin * CFrame.new(0, 64, 0), k % 2 == 0 and SPARK or VIOLET)
			end
		end
	end
	ctx.flush()

	-- the storm's eye, inside the wall ride
	local storm = ctx.level("wall", 170) * CFrame.new(-108, 0, 0)
	cloud(storm * CFrame.new(0, 60, 0), 92)
	cloud(storm * CFrame.new(0, -46, 0), 80)
	glow(ctx.folder, Vector3.one * 34, storm * CFrame.new(0, 8, 0), PINK, kit.BALL)
	for i = 1, 4 do
		local spin = storm * CFrame.Angles(0, i * math.pi / 2, 0)
		bolt(spin * v3(20, 44, 0), spin * v3(14, -36, 0), 3.5, i % 2 == 0 and SPARK or VIOLET)
	end
	ctx.flush()

	dynamo(ctx.level("strike", 70) * CFrame.new(0, 100, 0), 110, PINK)
	dynamo(ctx.level("flip2", 320) * CFrame.new(0, -80, 0), 90, SPARK)

	-- the last gap: you are the spark between two poles
	for i, z in { -70, -300 } do
		for side = -1, 1, 2 do
			local pole = ctx.level("bolt", 40) * CFrame.new(side * 78, 0, z)
			post(ctx.folder, pole, v3(0, -150, 0), 240, 16, IRON, RUST)
			for k = 0, 4 do
				post(ctx.folder, pole, v3(0, 10 + k * 16, 0), 8, 38 - k * 4, k % 2 == 0 and BRASS or COPPER, METAL)
			end
			decor(ctx.folder, Vector3.one * 40, pole * CFrame.new(0, 104, 0), BRASS, METAL, kit.BALL)
		end
		local mid = ctx.level("bolt", 40) * CFrame.new(0, 0, z)
		bend(ctx.folder, mid, { v3(-60, 112, 0), v3(-34, 138, 6), v3(-16, 118, -4), v3(10, 144, 4), v3(30, 122, -6), v3(60, 112, 0) }, 6, 4, i == 1 and SPARK or PINK, Enum.Material.Neon)
	end
	for side = -1, 1, 2 do
		crystal(ctx.folder, ctx.level("bolt", 480) * CFrame.new(side * 100, -110, -60), 230, 34, rgb(126, 108, 226), VIOLET)
	end
	ctx.flush()

	-- and what the mast throws at its road
	local head = mast * v3(0, TOP + 60, 0)
	bolt(head + v3(-20, -10, -10), ctx.level("flip1", 320) * v3(-68, 14, 0), 6, SPARK)
	bolt(mast * v3(14, 640, -10), ctx.level("strike", 70) * v3(-80, 120, 0), 6, PINK)
	bolt(mast * v3(16, 560, 0), ctx.level("flip2", 320) * v3(68, 14, 0), 6, SPARK)
	ctx.flush()
end
