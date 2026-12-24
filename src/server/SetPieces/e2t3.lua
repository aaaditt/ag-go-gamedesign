--!strict
-- Double Glaze: two bottle kilns, a teal one and an amber one, vats of the same two glazes
-- under everything that jumps or dives, and tiled wheels round the eye of the double loop.

local M = Enum.Material
local rgb = Color3.fromRGB
local TEAL, AMBER, CREAM = rgb(52, 178, 176), rgb(232, 146, 52), rgb(242, 222, 180)
local DEEP, RUST = rgb(30, 116, 124), rgb(176, 88, 40)
local BRICK, INK, BRASS, WOOD = rgb(140, 62, 52), rgb(52, 62, 92), rgb(222, 170, 72), rgb(122, 80, 56)
local FIRE = rgb(255, 150, 60)

return function(ctx: any)
	local kit = ctx.kit
	local decor, CYL, BALL, UP = kit.decor, kit.CYL, kit.BALL, kit.UP

	local function drum(at: CFrame, from: number, to: number, wide: number, color: Color3, material: Enum.Material): Part
		return decor(ctx.folder, Vector3.new(to - from, wide, wide), at * CFrame.new(0, (from + to) / 2, 0) * UP, color, material, CYL)
	end

	-- the road through both kilns, to leave doors in the walls for it
	local path: { Vector3 } = {}
	for along = -190, 2500, 14 do
		table.insert(path, ctx.at("teal", along).Position)
	end
	local function blocked(at: Vector3, tall: number, reach: number): boolean
		for _, p in path do
			local dy = p.Y - at.Y
			if dy > -tall / 2 - 30 and dy < tall / 2 + 12 and Vector2.new(p.X - at.X, p.Z - at.Z).Magnitude < reach then
				return true
			end
		end
		return false
	end

	-- ============ the kilns: walls outside the funnel, a bottle neck over it, fire below ============
	local function kiln(place: string, side: number, glaze: Color3, dark: Color3, twin: Vector3?)
		local at = ctx.level(place, 0) * CFrame.new(side * 122, 0, 0)
		local STAVES = 20
		-- how far out, from, to, leaning in by
		for i, w in { { 178, -62, -6, 0 }, { 178, -6, 50, 0 }, { 166, 50, 100, 24 }, { 138, 98, 146, 36 }, { 104, 142, 188, 36 }, { 74, 184, 226, 24 }, { 64, 226, 262, 0 } } do
			local r, from, to = w[1], w[2], w[3]
			local count = i > 5 and 10 or STAVES
			local tall = (to - from) / math.cos(math.rad(w[4]))
			for k = 1, count do
				local stave = at * CFrame.new(0, (from + to) / 2, 0) * CFrame.Angles(0, 2 * math.pi * (k + i % 2 / 2) / count, 0) * CFrame.new(0, 0, -r)
				local wide = 2 * math.pi * r / count * 0.93
				local inTwin = twin and Vector2.new(stave.Position.X - twin.X, stave.Position.Z - twin.Z).Magnitude < 182 and to < 200
				if not inTwin and not blocked(stave.Position, to - from, 44 + wide / 2) then
					decor(ctx.folder, Vector3.new(wide, tall, 7), stave * CFrame.Angles(math.rad(w[4]), 0, 0), i % 2 == 0 and glaze or dark, i < 3 and M.Brick or M.SmoothPlastic)
				end
			end
			ctx.pause()
		end
		for k = 1, 10 do -- the lip
			decor(ctx.folder, Vector3.new(47, 9, 13), at * CFrame.new(0, 266, 0) * CFrame.Angles(0, math.pi * k / 5, 0) * CFrame.new(0, 0, -67), CREAM, M.SmoothPlastic)
		end
		-- the firebox: three rings of heat at the bottom of the plughole
		local fire = drum(at, -152, -140, 62, INK, M.Metal)
		kit.smoke(fire, FIRE, 6)
		drum(at, -140, -139, 56, rgb(214, 70, 34), M.Neon)
		drum(at, -139, -138, 40, FIRE, M.Neon)
		drum(at, -138, -137, 20, rgb(255, 226, 150), M.Neon)
		drum(at, -250, -152, 34, BRICK, M.Brick)
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = FIRE, 60, 3
		light.Parent = fire
		-- a pot being fired over it
		local pot = decor(ctx.folder, Vector3.one * 34, at * CFrame.new(0, -100, 0), glaze, M.SmoothPlastic, BALL)
		local neck = drum(at, -88, -76, 18, glaze, M.SmoothPlastic)
		local lip = drum(at, -76, -72, 25, CREAM, M.SmoothPlastic)
		local parts: { Part } = { neck, lip }
		for k = 0, 2 do
			table.insert(parts, decor(ctx.folder, Vector3.new(35.4, 4, 6), at * CFrame.new(0, -100, 0) * CFrame.Angles(0, k * math.pi / 3, 0), CREAM, M.SmoothPlastic))
		end
		kit.spinner(ctx.folder, pot, parts, Vector3.yAxis, side * 0.9)
		drum(at, -138, -116, 5, INK, M.Metal)
		ctx.flush()
	end
	kiln("teal", -1, TEAL, DEEP)
	-- they stand wall in wall: the amber one leaves out what would be inside the teal one
	kiln("amber", 1, AMBER, RUST, (ctx.level("teal", 0) * CFrame.new(-122, 0, 0)).Position)

	-- a round vat of glaze on a brick foot, its surface at `y`
	local function vat(at: CFrame, y: number, wide: number, glaze: Color3, deep: number)
		drum(at, y - deep, y - 12, wide * 0.7, BRICK, M.Brick)
		drum(at, y - 12, y - 0.6, wide, CREAM, M.Sandstone)
		drum(at, y - 0.6, y, wide - 6, glaze, M.SmoothPlastic)
		for k = 0, 3 do -- runs down the side
			decor(ctx.folder, Vector3.new(wide + 1, 9 + k * 3, 5), at * CFrame.new(0, y - 6 - k * 1.5, 0) * CFrame.Angles(0, k * math.pi / 4, 0), glaze, M.SmoothPlastic)
		end
	end

	-- ============ the dipping crane in the bend of the shortcut ============
	local yard = ctx.level("rim", 260) * CFrame.new(60, 0, 0)
	vat(yard, 0, 38, TEAL, 100)
	local mast = drum(yard, -12, 58, 5, WOOD, M.Wood)
	local hung: { Part } = { decor(ctx.folder, Vector3.new(30, 4, 4), yard * CFrame.new(0, 56, 0), WOOD, M.Wood) }
	for _, side in { -1, 1 } do
		table.insert(hung, decor(ctx.folder, Vector3.new(0.8, 32, 0.8), yard * CFrame.new(side * 12, 39, 0), CREAM, M.Fabric))
		table.insert(hung, decor(ctx.folder, Vector3.one * 13, yard * CFrame.new(side * 12, 18, 0), side < 0 and TEAL or AMBER, M.SmoothPlastic, BALL))
	end
	kit.spinner(ctx.folder, mast, hung, Vector3.xAxis, 0.8)
	ctx.flush()

	-- ============ two hops over two vats ============
	for i, along in { 30, 186 } do
		vat(ctx.level("hops", along) * CFrame.new(0, 0, -30), -48, 78, i == 1 and TEAL or AMBER, 90)
		ctx.flush()
	end

	-- ============ the dip ============
	-- hoops round the road as it rolls over, one glaze and then the other
	for i = 0, 5 do
		local at = ctx.at("dip", 70 + i * 46)
		for k = 1, 14 do
			local turn = at * CFrame.Angles(0, 0, 2 * math.pi * k / 14)
			decor(ctx.folder, Vector3.new(30.5, 6, 9), turn * CFrame.new(0, 63, 0), (i + k // 7) % 2 == 0 and TEAL or AMBER, M.SmoothPlastic)
		end
	end
	ctx.flush()
	-- and the pool it dives at
	vat(ctx.level("eye", -256), -36, 116, AMBER, 110)
	ctx.flush()

	-- ============ the eye: tiled wheels on both sides of the double loop ============
	for i, along in { 52, -184 } do
		local at = ctx.at("eye", along) * CFrame.new(0, 14, 0)
		local hub: Part? = nil
		local tiles: { Part } = {}
		for k = 1, 16 do
			local turn = at * CFrame.Angles(0, 0, math.pi * k / 8)
			local tile = decor(ctx.folder, Vector3.new(19, 14, 5), turn * CFrame.new(0, 52, 0), k % 2 == 0 and TEAL or AMBER, M.SmoothPlastic)
			table.insert(tiles, tile)
			table.insert(tiles, decor(ctx.folder, Vector3.one * 5, turn * CFrame.new(0, 60, 0), CREAM, M.SmoothPlastic, BALL))
		end
		-- turns about a pin at its middle that nobody sees
		hub = decor(ctx.folder, Vector3.one, at, INK, M.Metal)
		;(hub :: Part).Transparency = 1
		kit.spinner(ctx.folder, hub, tiles, Vector3.zAxis, i == 1 and 0.7 or -0.7)
	end
	ctx.flush()
	-- glaze jars down both sides of the way to the line
	for i = 0, 2 do
		for _, side in { -1, 1 } do
			local at = ctx.level("out", 30 + i * 62) * CFrame.new(side * 58, 0, 0)
			drum(at, -110, 0, 20, BRICK, M.Brick)
			decor(ctx.folder, Vector3.one * 30, at * CFrame.new(0, 13, 0), side < 0 and TEAL or AMBER, M.SmoothPlastic, BALL)
			drum(at, 26, 36, 16, side < 0 and TEAL or AMBER, M.SmoothPlastic)
			drum(at, 36, 39, 23, BRASS, M.Metal)
		end
	end
	ctx.flush()
end
