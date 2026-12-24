--!strict
-- Clay Chute: jars threaded on the road, a potter's wheel to go round, and a pot big enough
-- to finish in.

local M = Enum.Material
local rgb = Color3.fromRGB
local TERRACOTTA, DARK, CREAM = rgb(204, 98, 62), rgb(140, 62, 52), rgb(242, 222, 180)
local TEAL, INK, BRASS = rgb(52, 178, 176), rgb(52, 62, 92), rgb(222, 170, 72)
local WOOD, WET, FIRE = rgb(122, 80, 56), rgb(168, 92, 70), rgb(255, 150, 60)
local GLAZES = { TEAL, TERRACOTTA, CREAM, INK }

return function(ctx: any)
	local kit = ctx.kit
	local decor, CYL, BALL, UP = kit.decor, kit.CYL, kit.BALL, kit.UP

	-- a drum standing between two heights
	local function drum(at: CFrame, x: number, z: number, from: number, to: number, wide: number, color: Color3, material: Enum.Material): Part
		return decor(ctx.folder, Vector3.new(to - from, wide, wide), at * CFrame.new(x, (from + to) / 2, z) * UP, color, material, CYL)
	end
	-- a hollow ring about the road: `r` is the inside, `at` its middle
	local function hoop(at: CFrame, r: number, long: number, thick: number, count: number, color: Color3, material: Enum.Material)
		local wide = 2 * (r + thick) * math.tan(math.pi / count) + 0.4
		for k = 1, count do
			local turn = at * CFrame.Angles(0, 0, 2 * math.pi * k / count)
			decor(ctx.folder, Vector3.new(wide, thick, long), turn * CFrame.new(0, r + thick / 2, 0), color, material)
		end
	end
	-- how wide a pipe is at this spot: its ends open out (as in TrackShape)
	local function bore(along: number, length: number): number
		local t = math.clamp(math.min(along, length - along) / 156, 0.01, 1)
		return 34 / (t * t * (3 - 2 * t))
	end
	local function round(place: string, along: number, length: number): (CFrame, number)
		local r = bore(along, length)
		return ctx.at(place, along) * CFrame.new(0, r, 0), r
	end

	-- ============ the pour: a jug on a tower fills the trough's gutter ============
	local pour = ctx.level("trough", 60)
	for _, x in { -118, -74 } do
		for _, z in { -20, 20 } do
			decor(ctx.folder, Vector3.new(6, 170, 6), pour * CFrame.new(x, -45, z), WOOD, M.Wood)
		end
	end
	decor(ctx.folder, Vector3.new(58, 5, 54), pour * CFrame.new(-96, 42, 0), WOOD, M.WoodPlanks)
	local jug = pour * CFrame.new(-94, 72, 0) * CFrame.Angles(0, 0, math.rad(-38))
	kit.ellipsoid(ctx.folder, Vector3.new(54, 62, 54), jug, TEAL, M.SmoothPlastic)
	decor(ctx.folder, Vector3.new(22, 28, 28), jug * CFrame.new(0, 36, 0) * UP, TEAL, M.SmoothPlastic, CYL)
	decor(ctx.folder, Vector3.new(5, 36, 36), jug * CFrame.new(0, 47, 0) * UP, CREAM, M.SmoothPlastic, CYL)
	decor(ctx.folder, Vector3.new(7, 38, 7), jug * CFrame.new(-33, 8, 0), CREAM, M.SmoothPlastic)
	decor(ctx.folder, Vector3.new(6, 170, 20), pour * CFrame.new(-57, 20, 0), WET, M.SmoothPlastic)
	drum(pour, -57, 0, -70, -64, 46, WET, M.SmoothPlastic)
	-- mixing tanks further round, their paddles turning
	for i = 1, 3 do
		local at = ctx.level("trough", 130 + i * 75)
		drum(at, -78, 0, -110, 6, 40, DARK, M.Brick)
		drum(at, -78, 0, 6, 10, 44, CREAM, M.Sandstone)
		drum(at, -78, 0, 10, 11, 38, WET, M.SmoothPlastic)
		local hub = drum(at, -78, 0, 8, 30, 4, BRASS, M.Metal)
		local arm = decor(ctx.folder, Vector3.new(34, 6, 2), at * CFrame.new(-78, 13, 0), WOOD, M.Wood)
		local knob = decor(ctx.folder, Vector3.one * 7, at * CFrame.new(-78, 32, 0), GLAZES[i], M.SmoothPlastic, BALL)
		kit.spinner(ctx.folder, hub, { arm, knob }, Vector3.xAxis, 1.2)
	end
	ctx.flush()

	-- ============ the settling tank between the two roads ============
	local tank = ctx.level("sluice", 295)
	drum(tank, -62, 0, -90, -2, 44, DARK, M.Brick)
	drum(tank, -62, 0, -2, 1, 48, CREAM, M.Sandstone)
	drum(tank, -62, 0, 1, 2, 41, WET, M.SmoothPlastic)
	local post = drum(tank, -62, 0, 0, 18, 4, BRASS, M.Metal)
	local rake = decor(ctx.folder, Vector3.new(38, 2, 3), tank * CFrame.new(-62, 8, 0), WOOD, M.Wood)
	local teeth = decor(ctx.folder, Vector3.new(34, 5, 1), tank * CFrame.new(-62, 5, 0), INK, M.Metal)
	kit.spinner(ctx.folder, post, { rake, teeth }, Vector3.xAxis, 0.6)
	ctx.flush()

	-- ============ the spout: you leave by the neck of a jug ============
	for i, r in { 60, 54, 49 } do
		hoop(ctx.at("spout", -46 + i * 17) * CFrame.new(0, 16, 0), r, 17, 5, 12, TERRACOTTA, M.SmoothPlastic)
	end
	hoop(ctx.at("spout", 24) * CFrame.new(0, 16, 0), 51, 6, 8, 12, CREAM, M.SmoothPlastic)
	ctx.flush()

	-- ============ the row of jars ============
	local LONG, JAR = 540, 56
	for i = 0, 5 do
		local start = 104 + i * JAR
		local color = GLAZES[i % 4 + 1]
		for _, ring in { { 6, 7, 7, CREAM }, { 17, 14, 11, color }, { 33, 18, 16, color }, { 47, 9, 12, i % 2 == 0 and DARK or color } } :: { any } do
			local at, r = round("jars", start + ring[1], LONG)
			hoop(at, r + ring[3] - 2, ring[2], 3, 10, ring[4], M.SmoothPlastic)
		end
	end
	ctx.flush()

	-- ============ the wheel ============
	local wheel = ctx.level("wheel", 0) * CFrame.new(-90, 0, 6)
	drum(wheel, 0, 0, -230, -74, 26, DARK, M.Brick)
	drum(wheel, 0, 0, -110, -100, 60, BRASS, M.Metal)
	local disc = drum(wheel, 0, 0, -74, -66, 84, WOOD, M.WoodPlanks)
	local on: { Part } = {}
	for k = 0, 5 do -- spokes, so that you see it turn
		table.insert(on, decor(ctx.folder, Vector3.new(80, 1, 4), wheel * CFrame.new(0, -65.8, 0) * CFrame.Angles(0, k * math.pi / 6, 0), k % 2 == 0 and CREAM or WET, M.SmoothPlastic))
	end
	local y = -66
	for i, w in { 34, 46, 54, 56, 50, 40, 30, 27, 33 } do
		table.insert(on, drum(wheel, 0, 0, y, y + 11.4, w, i % 3 == 0 and CREAM or WET, M.SmoothPlastic))
		y += 11
	end
	for _, side in { -1, 1 } do
		table.insert(on, decor(ctx.folder, Vector3.new(6, 30, 7), wheel * CFrame.new(side * 27, -4, 0) * CFrame.Angles(0, 0, side * 0.35), TEAL, M.SmoothPlastic))
	end
	kit.spinner(ctx.folder, disc, on, Vector3.xAxis, 1.6)
	ctx.flush()

	-- ============ the wire cutters: frames that turn over with the road ============
	for i = 0, 9 do
		local at = ctx.at("press", 24 + i * 41)
		local color = i % 2 == 0 and TEAL or TERRACOTTA
		for k = 0, 3 do
			local side = at * CFrame.Angles(0, 0, k * math.pi / 2)
			decor(ctx.folder, Vector3.new(124, 7, 7), side * CFrame.new(0, 62, 0), color, M.SmoothPlastic)
			decor(ctx.folder, Vector3.one * 11, side * CFrame.new(62, 62, 0), BRASS, M.Metal, BALL)
		end
	end
	ctx.flush()
	-- two rolling pins stand at the door
	for _, side in { -1, 1 } do
		local at = ctx.level("press", -40) * CFrame.new(side * 62, 0, 0)
		drum(at, 0, 0, -120, -24, 14, DARK, M.Brick)
		local pin = drum(at, 0, 0, -18, 56, 30, WOOD, M.Wood)
		local parts: { Part } = { drum(at, 0, 0, -24, 66, 10, CREAM, M.Wood) }
		for k = 0, 2 do
			table.insert(parts, decor(ctx.folder, Vector3.new(31, 72, 3), at * CFrame.new(0, 19, 0) * CFrame.Angles(0, k * math.pi / 3, 0), CREAM, M.Wood))
		end
		kit.spinner(ctx.folder, pin, parts, Vector3.xAxis, side * 2)
	end
	ctx.flush()

	-- ============ the long pipe and the pot it ends in ============
	local FAR = 800
	for i = 0, 8 do
		local along = 120 + i * 58
		local at, r = round("longpipe", along, FAR)
		hoop(at, r + 5, 7, 4, 12, i % 2 == 0 and BRASS or DARK, M.Metal)
		local foot = ctx.level("longpipe", along)
		decor(ctx.folder, Vector3.new(16, 110, 9), foot * CFrame.new(0, -66, 0), DARK, M.Brick)
	end
	ctx.flush()
	for i, r in { 58, 74, 84, 86, 78, 66 } do
		hoop(ctx.at("longpipe", 640 + i * 24) * CFrame.new(0, 34, 0), r, 24, 6, 14, i % 3 == 0 and CREAM or TEAL, M.SmoothPlastic)
	end
	hoop(ctx.at("longpipe", 804) * CFrame.new(0, 34, 0), 60, 9, 14, 14, CREAM, M.SmoothPlastic)
	hoop(ctx.at("longpipe", 810) * CFrame.new(0, 34, 0), 62, 3, 4, 14, FIRE, M.Neon)
	ctx.flush()
end
