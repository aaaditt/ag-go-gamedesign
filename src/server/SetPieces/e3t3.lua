--!strict
-- The Long Dark: from the northern lights down a crevasse where only lanterns burn, round a
-- paper moon, and out through a ring of light into the open sky.

local Shapes = require(script.Parent.Parent:WaitForChild("SceneryShapes"))

local glow, post, bar, bend = Shapes.glow, Shapes.post, Shapes.bar, Shapes.bend
local crystal, lamp, shine = Shapes.crystal, Shapes.lamp, Shapes.shine
local rgb = Color3.fromRGB
local v3 = Vector3.new
local M = Enum.Material

local SNOW = rgb(222, 232, 250)
local ICE = rgb(118, 176, 240)
local DEEP_ICE = rgb(74, 124, 208)
local NIGHT = rgb(56, 64, 108)
local NIGHT_ICE = rgb(66, 98, 164)
local IRON = rgb(46, 48, 68)
local BRASS = rgb(196, 146, 70)
local WAX = rgb(232, 214, 184)
local PAPER = rgb(255, 176, 92)
local PALE_PAPER = rgb(255, 222, 164)
local AMBER = rgb(255, 160, 72)
local GOLD = rgb(255, 200, 112)
local GREEN = rgb(96, 255, 178)
local VIOLET = rgb(170, 112, 255)

return function(ctx)
	local kit = ctx.kit
	local decor, blob = kit.decor, kit.ellipsoid
	local rng: Random = ctx.rng

	-- a hoop round -Z of `base`; `thick` may depend on the angle (0 is right, a quarter turn is up)
	local function hoop(base: CFrame, radius: number, cuts: number, thick: (number) -> number, color: Color3, material: Enum.Material)
		for i = 1, cuts do
			local a, b = (i - 1) / cuts * math.pi * 2, i / cuts * math.pi * 2
			local p = bar(ctx.folder, base, v3(math.cos(a), math.sin(a), 0) * radius, v3(math.cos(b), math.sin(b), 0) * radius, thick((a + b) / 2), color, material)
			p.CastShadow = false
		end
	end

	-- a paper lantern hung by its middle: ribs of iron, light between them
	local function paperLantern(at: CFrame, wide: number, color: Color3)
		local folder = ctx.folder
		blob(folder, v3(wide, wide * 0.86, wide), at, color, M.SmoothPlastic).CastShadow = false
		for i = -1, 1 do
			local w = wide * (i == 0 and 1.02 or 0.86)
			local band = decor(folder, v3(wide * 0.05, w, w), at * CFrame.new(0, i * wide * 0.23, 0) * kit.UP, i == 0 and AMBER or IRON, i == 0 and M.Neon or M.Metal, kit.CYL)
			band.CastShadow = false
		end
		for side = -1, 1, 2 do
			decor(folder, v3(wide * 0.1, wide * 0.42, wide * 0.42), at * CFrame.new(0, side * wide * 0.42, 0) * kit.UP, BRASS, M.Metal, kit.CYL)
		end
	end

	-- curtains of northern light; `side` is how far off the road, `y` how high
	local function aurora(place: string, first: number, step: number, count: number, side: number, y: number, tall: number)
		local last: Vector3? = nil
		for i = 0, count do
			local here = (ctx.level(place, first + i * step) * CFrame.new(side + math.sin(i * 1.3) * 34, y + math.sin(i * 0.8) * 18, 0)).Position
			if last then
				local cf = CFrame.lookAt((here + last) / 2, here)
				local size = v3(1, tall, (here - last).Magnitude + 1)
				local low = glow(ctx.folder, size, cf, GREEN:Lerp(VIOLET, i / count))
				local high = glow(ctx.folder, size * v3(1, 0.8, 1), cf * CFrame.new(0, tall * 0.85, 0), VIOLET)
				low.Transparency, high.Transparency = 0.62, 0.84
			end
			last = here
		end
	end

	-- the pipe of ice under the lights
	aurora("sky", 60, 62, 9, -120, 190, 90)
	aurora("sky", 60, 62, 9, 90, 240, 110)
	ctx.flush()
	for i = 0, 5 do
		local cf = ctx.at("sky", 162 + i * 55)
		hoop(cf * CFrame.new(0, 34, 0), 48, 12, function() return 5 end, i % 2 == 0 and ICE or DEEP_ICE, M.Glacier)
		lamp(ctx.folder, cf * CFrame.new(0, 96, 0), 12, i % 2 == 0 and AMBER or GOLD, IRON)
		for side = -1, 1, 2 do
			crystal(ctx.folder, ctx.level("sky", 162 + i * 55) * CFrame.new(side * 62, -110, 0) * CFrame.Angles(0, 0.4, side * 0.06), 150 + i % 3 * 24, 15, i % 2 == 0 and DEEP_ICE or ICE, i % 3 == 0 and AMBER or nil)
		end
	end
	ctx.flush()

	-- the crevasse opens: walls on both sides of the plunge
	local brink = ctx.level("brink", 0)
	for i = 0, 4 do
		for side = i > 2 and 1 or -1, 1, 2 do -- the well turns off to the left
			local tall = 400 + rng:NextNumber(-20, 20)
			local lift = 62 - i * 14 + rng:NextNumber(-10, 10)
			local wall = brink * CFrame.new(side * (74 + rng:NextNumber(0, 10)), lift - tall / 2, -14 - i * 56) * CFrame.Angles(0, side * rng:NextNumber(-0.1, 0.1), -side * 0.03)
			decor(ctx.folder, v3(48, tall, 64), wall, i % 2 == 0 and NIGHT or NIGHT_ICE, i % 2 == 0 and M.Slate or M.Glacier)
			blob(ctx.folder, v3(60, 18, 74), wall * CFrame.new(0, tall / 2, 0), SNOW, M.Snow)
			for k = 0, 2 do -- lamps on iron arms, deeper and deeper
				local spot = wall * CFrame.new(-side * 26, tall / 2 - 80 - i * 34 - k * 62, rng:NextNumber(-16, 16))
				lamp(ctx.folder, spot, 10 - k, k == 1 and GOLD or AMBER, IRON)
			end
		end
	end
	ctx.flush()

	-- the well: a shaft of dark ice with a string of paper lanterns down its middle
	local ROUND = math.pi * (145 + 80) * 2
	local function middle(share: number): Vector3
		return (ctx.level("well", ROUND * share) * CFrame.new(-(145 - 65 * share), 0, 0)).Position
	end
	local top, foot = middle(0), middle(1)
	local roads: { Vector3 } = {}
	for along = -520, ROUND + 1500, 9 do
		table.insert(roads, ctx.at("well", along).Position)
	end
	local SIDES, SHAFT = 18, 212
	for i = 0, SIDES - 1 do
		local base = CFrame.new((top + foot) / 2) * CFrame.Angles(0, i / SIDES * math.pi * 2, 0) * CFrame.new(SHAFT + i % 3 * 6, 0, 0)
		local high, low = top.Y + 70 + i % 4 * 16, foot.Y - 120
		-- leave holes where the road comes in and goes out
		local cuts = {}
		for _, p in roads do
			if ((p - base.Position) * v3(1, 0, 1)).Magnitude < 90 then
				table.insert(cuts, p.Y)
			end
		end
		table.sort(cuts)
		local from = low
		local function wall(a: number, b: number)
			if b - a > 24 then
				decor(ctx.folder, v3(40, b - a, 80), CFrame.new(0, (a + b) / 2 - base.Position.Y, 0) * base, i % 2 == 0 and NIGHT or NIGHT_ICE, i % 2 == 0 and M.Slate or M.Glacier)
			end
		end
		for _, y in cuts do
			if y - 38 > from then
				wall(from, y - 38)
			end
			from = math.max(from, y + 62)
		end
		wall(from, high)
		if from < high - 24 then
			blob(ctx.folder, v3(54, 16, 88), CFrame.new(0, high - base.Position.Y, 0) * base, SNOW, M.Snow)
		end
	end
	ctx.flush()
	for i = 0, 6 do
		local share = i / 6
		local at = top:Lerp(foot, share) + v3(0, 26, 0)
		paperLantern(CFrame.new(at), 74 - 34 * share, i % 2 == 0 and PAPER or PALE_PAPER)
		if i == 1 or i == 4 then
			shine(blob(ctx.folder, v3(6, 6, 6), CFrame.new(at - v3(0, 36, 0)), GOLD, M.Neon), AMBER, 60)
		end
	end
	bar(ctx.folder, CFrame.identity, top + v3(0, 130, 0), foot, 2.4, IRON, M.Metal)
	for turn = 0, 1 do
		bar(ctx.folder, CFrame.new(top + v3(0, 128, 0)) * CFrame.Angles(0, turn * math.pi / 2 + 0.5, 0), v3(-215, -14, 0), v3(215, -14, 0), 9, NIGHT_ICE, M.Glacier)
	end
	ctx.flush()

	-- a paper moon: the half loop goes round it
	local moon = ctx.level("climb", 70) * CFrame.new(0, 100, 0)
	blob(ctx.folder, v3(108, 108, 108), moon, PALE_PAPER, M.SmoothPlastic).CastShadow = false
	for i = -2, 2 do -- seams of light
		local w = 108 * math.cos(i * 0.52) + 1.6
		decor(ctx.folder, v3(i == 0 and 4 or 2.4, w, w), moon * CFrame.new(math.sin(i * 0.52) * 54, 0, 0), i % 2 == 0 and GOLD or BRASS, i % 2 == 0 and M.Neon or M.Metal, kit.CYL).CastShadow = false
	end
	for i = 0, 9 do -- craters of thicker paper
		local turn = CFrame.Angles(i * 2.4, 0, 0) * CFrame.Angles(0, 0, math.rad(-54 + i * 12))
		local w = 12 + i % 3 * 6
		blob(ctx.folder, v3(w, 5, w), moon * turn * CFrame.new(0, 53, 0), PAPER, M.SmoothPlastic).CastShadow = false
	end
	bar(ctx.folder, moon, v3(-104, 0, 0), v3(104, 0, 0), 7, BRASS, M.Metal)
	for side = -1, 1, 2 do
		decor(ctx.folder, v3(34, 250, 44), moon * CFrame.new(side * 112, -104, 0) * CFrame.Angles(0, 0.3, 0), NIGHT_ICE, M.Glacier)
		blob(ctx.folder, v3(46, 18, 56), moon * CFrame.new(side * 112, 22, 0), SNOW, M.Snow)
	end
	shine(blob(ctx.folder, v3(10, 10, 10), moon * CFrame.new(0, -62, 0), GOLD, M.Neon), AMBER, 60)
	ctx.flush()

	-- the shortcut: candles as thick as chimneys
	local from, till = ctx.level("candles", 0).Position, ctx.level("gutter", 0).Position
	local ahead = ((till - from) * v3(1, 0, 1)).Unit
	for i = 0, 6 do
		local base = CFrame.lookAlong(from:Lerp(till, 0.37 + i * 0.041), ahead)
		for side = -1, 1, 2 do
			local w, h = rng:NextNumber(9, 13), rng:NextNumber(8, 34)
			post(ctx.folder, base, v3(side * 32, -120, 0), 120 + h, w, WAX, M.SmoothPlastic)
			post(ctx.folder, base, v3(side * 32, h - 5, 0), 4, w + 2, PALE_PAPER, M.SmoothPlastic)
			blob(ctx.folder, v3(w * 0.5, w, w * 0.5), base * CFrame.new(side * 32, h + w * 0.55, 0), i % 2 == 0 and AMBER or GOLD, M.Neon).CastShadow = false
			if i % 2 == 0 then
				post(ctx.folder, base, v3(side * 40, -120, 7), 108 + h * 0.4, w * 0.7, WAX, M.SmoothPlastic)
				blob(ctx.folder, v3(4, 8, 4), base * CFrame.new(side * 40, h * 0.4 - 8, 7), AMBER, M.Neon).CastShadow = false
			end
		end
	end
	ctx.flush()

	-- the hall: a roof of icicles, high over the wide road
	for i = 0, 4 do
		local base = ctx.level("hall", 20 + i * 44)
		for side = -1, 1, 2 do
			decor(ctx.folder, v3(22, 210, 38), base * CFrame.new(side * 72, -32, 0) * CFrame.Angles(0, i * 0.4, side * 0.03), i % 2 == 0 and NIGHT or NIGHT_ICE, M.Glacier)
			lamp(ctx.folder, base * CFrame.new(side * 51, 34, 0), 9, i % 2 == 0 and AMBER or GOLD, IRON)
		end
		decor(ctx.folder, v3(150, 18, 46), base * CFrame.new(0, 82, 0) * CFrame.Angles(0, 0, i % 2 * 0.08 - 0.04), i % 2 == 0 and NIGHT_ICE or NIGHT, M.Glacier)
		for k = -2, 2 do
			local long = rng:NextNumber(10, 22)
			decor(ctx.folder, v3(7, long, 7), base * CFrame.new(k * 22, 74 - long / 2, rng:NextNumber(-12, 12)) * CFrame.Angles(math.pi, 0, 0), ICE, M.Ice, kit.WEDGE).CastShadow = false
		end
	end
	ctx.flush()

	-- hoops of black ice round the roll
	for i = 0, 4 do
		local ring = ctx.level("black", 40 + i * 80)
		hoop(ring, 64, 12, function() return 8 end, i % 2 == 0 and NIGHT_ICE or DEEP_ICE, M.Glacier)
		for k = 0, 5 do
			local a = k * math.pi / 3 + i * 0.35
			blob(ctx.folder, v3(8, 8, 8), ring * CFrame.new(math.cos(a) * 60, math.sin(a) * 60, 0), k % 2 == 0 and AMBER or GOLD, M.Neon).CastShadow = false
		end
	end
	ctx.flush()

	-- the throat: frozen falls behind the wall, a lit spire in the middle of the bend
	for i = 0, 6 do
		local base = ctx.level("throat", 30 + i * 61)
		decor(ctx.folder, v3(40, 260, 74), base * CFrame.new(108, -20, 0), i % 2 == 0 and NIGHT or NIGHT_ICE, M.Slate)
		blob(ctx.folder, v3(56, 20, 84), base * CFrame.new(106, 110, 0), SNOW, M.Snow)
		for k = 0, 3 do
			local long = rng:NextNumber(120, 190)
			local lit = (i + k) % 4 == 1
			local column = post(ctx.folder, base, v3(87 - k % 2 * 4, 108 - long, -27 + k * 18), long, lit and 7 or 16, lit and AMBER or (k % 2 == 0 and ICE or DEEP_ICE), lit and M.Neon or M.Glacier)
			column.CastShadow = false
		end
	end
	ctx.flush()
	local core = ctx.level("throat", 215) * CFrame.new(-430 / math.pi, 0, 0)
	crystal(ctx.folder, core * CFrame.new(0, -130, 0), 270, 44, DEEP_ICE, AMBER)
	for i = 0, 4 do
		local turn = core * CFrame.Angles(0, i * math.pi * 0.4, 0)
		crystal(ctx.folder, turn * CFrame.new(26, -130, 0) * CFrame.Angles(0, 0, -0.1), 150 + i * 16, 20, ICE, i % 2 == 0 and GOLD or nil)
	end
	shine(blob(ctx.folder, v3(12, 12, 12), core * CFrame.new(0, 150, 0), GOLD, M.Neon), AMBER, 60)
	ctx.flush()

	-- the mouth: teeth of ice, then the shot through a ring of paper moonlight
	local lip = ctx.level("mouth", 40)
	for side = -1, 1, 2 do
		for i = 0, 2 do
			local z = 20 - i * 34
			decor(ctx.folder, v3(36, 230, 40), lip * CFrame.new(side * (72 + i * 8), -44 + i * 6, z) * CFrame.Angles(0, i * 0.3, side * 0.1), i % 2 == 0 and NIGHT or NIGHT_ICE, M.Glacier)
			crystal(ctx.folder, lip * CFrame.new(side * (62 + i * 8), 34, z) * CFrame.Angles(0, 0, side * 0.24), 92 - i * 14, 18, ICE, i == 1 and AMBER or nil)
		end
	end
	ctx.flush()
	local ring = ctx.level("mouth", 47) * CFrame.new(0, 18, -210)
	hoop(ring, 84, 22, function(a) return 8 + 13 * (1 - math.sin(a)) end, PALE_PAPER, M.SmoothPlastic)
	hoop(ring, 68, 22, function() return 2.4 end, AMBER, M.Neon)
	for side = -1, 1, 2 do
		crystal(ctx.folder, ring * CFrame.new(side * 56, -270, 0) * CFrame.Angles(0, 0, -side * 0.12), 224, 30, DEEP_ICE, AMBER)
	end
	ctx.flush()
	aurora("mouth", 480, 46, 6, -150, 60, 80)
	aurora("mouth", 480, 46, 6, 150, 90, 90)
	ctx.flush()
end
