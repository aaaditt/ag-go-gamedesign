--!strict
-- Founders' Fall: islands adrift in the storm light, chained together, with the works'
-- founders standing on them in stone and brass. The great coil is wound inside their clock.

local Shapes = require(script.Parent.Parent:WaitForChild("SceneryShapes"))
local glow, post, bar, bend, crystal, shine = Shapes.glow, Shapes.post, Shapes.bar, Shapes.bend, Shapes.crystal, Shapes.shine

local rgb = Color3.fromRGB
local v3 = Vector3.new

local ROCK = rgb(98, 92, 132)
local DARK_ROCK = rgb(72, 64, 104)
local MOSS = rgb(150, 104, 170)
local STONE = rgb(206, 190, 196)
local COAT = rgb(150, 134, 158)
local BRASS = rgb(204, 150, 68)
local COPPER = rgb(74, 150, 134)
local IRON = rgb(50, 50, 66)
local LAMP = rgb(255, 196, 108)
local WATER = rgb(110, 210, 226)
local TEAL = rgb(110, 255, 226)
local PINK = rgb(255, 120, 186)
local VIOLET = rgb(160, 132, 255)
local METAL = Enum.Material.Metal
local BASALT = Enum.Material.Basalt

return function(ctx)
	local kit = ctx.kit
	local decor, blob = kit.decor, kit.ellipsoid

	-- a floating island: `top` is the middle of its flat top
	local function island(top: CFrame, wide: number, long: number, deep: number)
		blob(ctx.folder, v3(wide, 18, long), top * CFrame.new(0, -9, 0), MOSS, Enum.Material.Sand)
		blob(ctx.folder, v3(wide * 0.94, deep * 0.7, long * 0.94), top * CFrame.new(0, -deep * 0.36 - 5, 0), ROCK, BASALT)
		for i = 0, 4 do -- roots of rock
			local spin = CFrame.Angles(0, i * 1.3 + 0.4, 0)
			local out = i == 0 and v3(0, 0, 0) or v3(wide * 0.26 * math.cos(i * 1.6), 0, long * 0.26 * math.sin(i * 1.6))
			local down = deep * (i == 0 and 1 or 0.5 + (i % 3) * 0.13)
			local girth = math.min(wide, long) * (i == 0 and 0.42 or 0.3)
			blob(ctx.folder, v3(girth, down * 1.1, girth), top * CFrame.new(out - v3(0, down * 0.55 + 6, 0)) * spin, i % 2 == 0 and DARK_ROCK or ROCK, BASALT)
		end
	end

	-- a founder, `h` studs tall from boots to hat, looking along -Z with a lamp held up
	local function founder(feet: CFrame, h: number, light: Color3, hand: number)
		local u = h / 10
		local function block(x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3, material: Enum.Material?)
			return decor(ctx.folder, v3(sx, sy, sz) * u, feet * CFrame.new(v3(x, y, z) * u), color, material or Enum.Material.Limestone)
		end
		block(0, -0.4, 0, 4, 0.8, 3.4, ROCK, BASALT) -- the plinth
		block(0, -0.1, 0, 3.4, 0.3, 2.9, BRASS, METAL)
		for side = -1, 1, 2 do
			block(side * 0.62, 0.3, -0.25, 0.95, 0.6, 1.5, IRON, METAL)
			block(side * 0.6, 1.7, 0, 0.85, 2.4, 0.95, STONE)
		end
		block(0, 3.3, 0.1, 2.7, 2.2, 1.7, COAT) -- the skirts of a long coat
		block(0, 5.3, 0, 2.5, 2.4, 1.5, COAT)
		block(0, 4.2, -0.05, 2.75, 0.3, 1.8, BRASS, METAL)
		block(0, 5.4, -0.8, 0.9, 2, 0.12, STONE)
		post(ctx.folder, feet * CFrame.new(v3(0.75, 5.8, -0.7) * u) * CFrame.Angles(math.pi / 2, 0, 0), v3(0, 0, 0), 0.3 * u, 0.9 * u, BRASS, METAL) -- a gear for a medal
		block(0, 6.7, 0, 1, 0.5, 0.9, STONE)
		blob(ctx.folder, v3(1.5, 1.7, 1.5) * u, feet * CFrame.new(v3(0, 7.6, 0) * u), STONE, Enum.Material.Limestone)
		blob(ctx.folder, v3(1.1, 1.2, 0.7) * u, feet * CFrame.new(v3(0, 7, -0.55) * u), COAT, Enum.Material.Limestone) -- beard
		for side = -1, 1, 2 do -- goggles, lit from inside
			glow(ctx.folder, v3(0.3, 0.55, 0.55) * u, feet * CFrame.new(v3(side * 0.34, 7.75, -0.72) * u) * CFrame.Angles(0, math.pi / 2, 0), light, kit.CYL)
		end
		post(ctx.folder, feet, v3(0, 8.2, 0) * u, 0.2 * u, 2.5 * u, BRASS, METAL)
		post(ctx.folder, feet, v3(0, 8.35, 0) * u, 1.4 * u, 1.5 * u, IRON, METAL)
		-- one arm up with the lamp, the other on a great spanner
		bend(ctx.folder, feet, { v3(hand * 1.3, 6.2, 0) * u, v3(hand * 2.1, 7.4, -0.5) * u, v3(hand * 1.9, 9.5, -0.9) * u }, 0.8 * u, 0.65 * u, COAT, Enum.Material.Limestone)
		bend(ctx.folder, feet, { v3(-hand * 1.3, 6.2, 0) * u, v3(-hand * 1.9, 4.9, -0.3) * u, v3(-hand * 1.6, 3.9, -1.3) * u }, 0.8 * u, 0.65 * u, COAT, Enum.Material.Limestone)
		bar(ctx.folder, feet, v3(-hand * 1.6, 0.1, -1.45) * u, v3(-hand * 1.6, 4.5, -1.45) * u, 0.35 * u, COPPER, METAL)
		local flame = glow(ctx.folder, Vector3.one * 1.2 * u, feet * CFrame.new(v3(hand * 1.9, 10.3, -0.9) * u), light, kit.BALL)
		post(ctx.folder, feet, v3(hand * 1.9, 9.5, -0.9) * u, 0.3 * u, 1.3 * u, BRASS, METAL)
		post(ctx.folder, feet, v3(hand * 1.9, 10.8, -0.9) * u, 0.3 * u, 1.3 * u, BRASS, METAL)
		return flame
	end

	-- a chain hung between two islands
	local function chain(from: Vector3, to: Vector3, sag: number)
		local points = {}
		for i = 0, 8 do
			local t = i / 8
			table.insert(points, from:Lerp(to, t) - v3(0, sag * 4 * t * (1 - t), 0))
		end
		bend(ctx.folder, CFrame.new(), points, 4, 4, IRON, METAL)
		for i = 2, 8, 2 do
			decor(ctx.folder, Vector3.one * 8, CFrame.new(points[i]), BRASS, METAL, kit.BALL)
		end
	end

	-- the first two islands, either side of the leap
	local near, far = ctx.level("leap", -30), ctx.level("leap", 130)
	island(near * CFrame.new(0, -14, 24), 150, 110, 100)
	island(far * CFrame.new(0, -26, 0), 170, 130, 110)
	for side = -1, 1, 2 do
		chain(near * v3(side * 66, -20, -10), far * v3(side * 74, -32, 30), 26)
		crystal(ctx.folder, far * CFrame.new(side * 62, -34, -8) * CFrame.Angles(0, 0, -side * 0.12), 96, 17, rgb(96, 206, 208), TEAL)
		crystal(ctx.folder, near * CFrame.new(side * 58, -22, 20) * CFrame.Angles(0, 0, -side * 0.1), 70, 13, rgb(206, 104, 170), PINK)
	end
	ctx.flush()

	-- you hang under this one: the road is bolted to its belly
	local belly = ctx.level("belly", 305)
	blob(ctx.folder, v3(190, 30, 150), belly * CFrame.new(0, 22, 0), DARK_ROCK, BASALT)
	blob(ctx.folder, v3(220, 60, 170), belly * CFrame.new(0, 46, 0), ROCK, BASALT)
	blob(ctx.folder, v3(226, 26, 176), belly * CFrame.new(0, 66, 0), MOSS, Enum.Material.Sand)
	for i = 0, 5 do
		local spin = belly * CFrame.Angles(0, i * math.pi / 3 + 0.3, 0)
		local pink = i % 2 == 0
		crystal(ctx.folder, spin * CFrame.new(54, 68, 0) * CFrame.Angles(0, 0, -0.15), 60 + (i % 3) * 22, 15, pink and rgb(206, 104, 170) or rgb(126, 108, 226), pink and PINK or VIOLET)
	end
	for side = -1, 1, 2 do
		for i = -1, 1 do -- water runs off its edge, past the road
			local fall = decor(ctx.folder, v3(5, 170 - math.abs(i) * 40, 26), belly * CFrame.new(side * 96, -34 + math.abs(i) * 20, i * 30), WATER, Enum.Material.Glass)
			fall.Transparency = 0.35
			fall.CastShadow = false
		end
	end
	ctx.flush()

	-- the First Founder, with the spiral wound about them
	local ground = ctx.level("founder", 0) * CFrame.new(92, -100, 0)
	island(ground, 108, 108, 110)
	shine(founder(ground * CFrame.new(0, 10, 0) * CFrame.Angles(0, math.pi, 0), 170, LAMP, 1), LAMP, 60)
	ctx.flush()

	-- a lighthouse where the road parts
	local isle = ctx.level("gate", 312) * CFrame.new(62, -10, 0)
	island(isle, 48, 66, 90)
	for i = 0, 4 do
		post(ctx.folder, isle, v3(0, -4 + i * 17, 0), 17, 25 - i * 2.5, i % 2 == 0 and STONE or PINK, Enum.Material.Limestone)
	end
	post(ctx.folder, isle, v3(0, 81, 0), 3, 24, BRASS, METAL)
	local flame = glow(ctx.folder, v3(14, 14, 14), isle * CFrame.new(0, 92, 0), LAMP, kit.BALL)
	shine(flame, LAMP, 60)
	post(ctx.folder, isle, v3(0, 100, 0), 4, 20, COPPER, METAL)
	local beams: { BasePart } = {}
	for side = -1, 1, 2 do
		local beam = glow(ctx.folder, v3(80, 3, 5), isle * CFrame.new(side * 48, 92, 0), rgb(255, 228, 170))
		beam.Transparency = 0.6
		table.insert(beams, beam)
	end
	kit.spinner(ctx.folder, decor(ctx.folder, v3(3, 3, 3), isle * CFrame.new(0, 92, 0), BRASS, METAL), beams, Vector3.yAxis, 0.8)
	ctx.flush()

	-- the founders' clock: a wheel at each end of the coil, turning against each other
	local axle = ctx.level("coil", 70) * CFrame.new(102, 88, 0)
	for side = -1, 1, 2 do
		local face = axle * CFrame.new(side * 168, 0, 0)
		local parts: { BasePart } = {}
		for i = 1, 20 do
			local spin = face * CFrame.Angles(i * math.pi / 10, 0, 0)
			table.insert(parts, decor(ctx.folder, v3(12, 18, 44), spin * CFrame.new(0, 132, 0), i % 2 == 0 and BRASS or COPPER, METAL))
			table.insert(parts, decor(ctx.folder, v3(14, 16, 18), spin * CFrame.new(0, 148, 0), BRASS, METAL))
			table.insert(parts, glow(ctx.folder, v3(14, 4, 26), spin * CFrame.new(0, 126, 0), side == 1 and TEAL or PINK))
		end
		local hub = decor(ctx.folder, v3(2, 2, 2), face, BRASS, METAL)
		hub.Transparency = 1
		kit.spinner(ctx.folder, hub, parts, Vector3.xAxis, side * 0.18)
	end
	ctx.flush()

	-- the last two founders light the way over the edge
	local brink = ctx.level("fall", 10)
	for side = -1, 1, 2 do
		local stand = brink * CFrame.new(side * 104, -30, -30)
		island(stand, 100, 110, 120)
		founder(stand * CFrame.new(0, 12, 0) * CFrame.Angles(0, math.pi - side * 0.35, 0), 190, side == 1 and TEAL or PINK, side)
		ctx.pause()
	end
	ctx.flush()
	-- and the falls go down beside you
	for i = 0, 6 do
		local base = ctx.at("fall", 70 + i * 44)
		for side = -1, 1, 2 do
			local fall = decor(ctx.folder, v3(26, 6, 47), base * CFrame.new(side * (54 + i), -8, 0), WATER, Enum.Material.Glass)
			fall.Transparency = 0.3
			fall.CastShadow = false
			glow(ctx.folder, v3(3, 7, 36), base * CFrame.new(side * (46 + (i % 3) * 6), -7, 0), i % 2 == 0 and TEAL or rgb(236, 252, 250))
			if i == 6 then
				for k = 0, 2 do
					decor(ctx.folder, Vector3.one * (30 - k * 6), base * CFrame.new(side * (62 + k * 16), -14, -18 - k * 12), rgb(236, 252, 250), Enum.Material.SmoothPlastic, kit.BALL)
				end
			end
		end
	end
	ctx.flush()

	-- small islands chained along the run home
	local last: Vector3? = nil
	for i = 0, 3 do
		local side = i % 2 == 0 and 1 or -1
		local top = ctx.level("fall", 450 + i * 60) * CFrame.new(side * 104, -10 - i * 6, 0)
		island(top, 70, 74, 64)
		crystal(ctx.folder, top * CFrame.new(0, -6, 0) * CFrame.Angles(0, i, -side * 0.08), 74 + i * 8, 15, rgb(96, 206, 208), i % 2 == 0 and TEAL or VIOLET)
		local ring = top * v3(-side * 30, -16, 0)
		if last then
			chain(last, ring, 34)
		end
		last = ring
	end
	ctx.flush()
end
