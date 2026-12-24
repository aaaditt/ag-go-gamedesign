--!strict
-- Icebreaker: a fleet that froze in mid-storm. The road runs along one ship, through
-- another, inside the ribs of a third, on its head under the keel of a fourth, and is shot
-- off the bow of the last.

local Shapes = require(script.Parent.Parent:WaitForChild("SceneryShapes"))

local glow, post, bar, bend = Shapes.glow, Shapes.post, Shapes.bar, Shapes.bend
local crystal, lamp, shine = Shapes.crystal, Shapes.lamp, Shapes.shine
local rgb = Color3.fromRGB
local v3 = Vector3.new
local M = Enum.Material

local SNOW = rgb(222, 232, 250)
local ICE = rgb(118, 176, 240)
local DEEP_ICE = rgb(74, 124, 208)
local ROCK = rgb(66, 74, 104)
local TIMBER = rgb(124, 76, 48)
local DARK_WOOD = rgb(70, 46, 38)
local IRON = rgb(46, 48, 68)
local BRASS = rgb(196, 146, 70)
local SAIL = rgb(206, 190, 176)
local AMBER = rgb(255, 160, 72)
local GOLD = rgb(255, 200, 112)

type Hull = {
	long: number, beam: number, deep: number, -- beam is half the width
	color: Color3,
	bow: boolean?, stern: boolean?, -- pointed at the front, closed behind with lit windows
	deck: boolean?,
}

return function(ctx)
	local kit = ctx.kit
	local decor, blob = kit.decor, kit.ellipsoid
	local rng: Random = ctx.rng

	-- a flat board through four corners: a and b in front, c and d behind them
	local function board(base: CFrame, a: Vector3, b: Vector3, c: Vector3, d: Vector3, thick: number, color: Color3, material: Enum.Material): Part
		local along, over = (c + d - a - b) / 2, (b + d - a - c) / 2
		local back = along.Unit
		local right = (over - back * over:Dot(back)).Unit
		local size = v3(math.max((b - a).Magnitude, (d - c).Magnitude) + thick * 0.4, thick, along.Magnitude + 1)
		return decor(ctx.folder, size, base * CFrame.fromMatrix((a + b + c + d) / 4, right, back:Cross(right), back), color, material)
	end

	-- a ship's hull: the middle of its deck at `base`, the bow to -Z, the keel `deep` below
	local function hull(base: CFrame, h: Hull)
		local stations = {} -- distance from the bow, width, how far the bow lifts
		local cuts = 6
		for i = 0, cuts do
			local t = i / cuts
			local w = 1
			if h.bow then
				w = math.min(1, 0.06 + math.sin(math.min(t / 0.55, 1) * math.pi / 2))
			end
			if h.stern then
				w *= 1 - 0.22 * math.max(0, t - 0.7) / 0.3
			end
			table.insert(stations, { z = (t - 0.5) * h.long, w = w * h.beam, deep = h.bow and h.deep * (1 - 0.45 * (1 - math.min(t / 0.3, 1))) or h.deep })
		end
		for i = 1, cuts do
			local f, b = stations[i], stations[i + 1]
			for side = -1, 1, 2 do
				local function at(s, wide: number, down: number): Vector3
					return v3(side * s.w * wide, -s.deep * down, s.z)
				end
				local shade = kit.tint(rng, h.color, 0.08)
				board(base, at(f, 1, 0), at(f, 0.86, 0.55), at(b, 1, 0), at(b, 0.86, 0.55), 2.4, shade, M.WoodPlanks)
				board(base, at(f, 0.86, 0.55), at(f, 0.04, 1), at(b, 0.86, 0.55), at(b, 0.04, 1), 2.4, kit.tint(rng, DARK_WOOD, 0.1), M.WoodPlanks)
				bar(ctx.folder, base, at(f, 1.02, -0.02), at(b, 1.02, -0.02), 3, BRASS, M.Metal)
			end
			if h.deck then
				board(base, v3(-f.w, -2, f.z), v3(f.w, -2, f.z), v3(-b.w, -2, b.z), v3(b.w, -2, b.z), 2, TIMBER, M.WoodPlanks)
			end
		end
		bar(ctx.folder, base, v3(0, -h.deep, -h.long * 0.2), v3(0, -h.deep, h.long * 0.5), 4, IRON, M.Metal)
		if h.bow then
			bar(ctx.folder, base, v3(0, 0, -h.long / 2), v3(0, -h.deep, -h.long * 0.2), 4, IRON, M.Metal)
		end
		if h.stern then
			local w, z = h.beam * 0.78, h.long / 2
			decor(ctx.folder, v3(w * 2, h.deep * 0.6, 3), base * CFrame.new(0, -h.deep * 0.3, z), DARK_WOOD, M.WoodPlanks)
			for k = -1, 1 do
				glow(ctx.folder, v3(w * 0.42, h.deep * 0.2, 4), base * CFrame.new(k * w * 0.58, -h.deep * 0.22, z), k == 0 and GOLD or AMBER)
			end
		end
	end

	-- a mast with stiff frozen sails; its foot at `base`, the yards along X
	local function mast(base: CFrame, tall: number, wide: number)
		post(ctx.folder, base, v3(0, 0, 0), tall, 4, DARK_WOOD, M.Wood)
		for i = 0, 1 do
			local y, w = tall * (0.92 - i * 0.4), wide * (0.7 + i * 0.3)
			bar(ctx.folder, base, v3(-w / 2, y, 0), v3(w / 2, y, 0), 2.4, DARK_WOOD, M.Wood)
			decor(ctx.folder, v3(w * 0.9, tall * 0.26, 1.4), base * CFrame.new(0, y - tall * 0.14, -2) * CFrame.Angles(0.16, 0, 0), SAIL, M.Fabric)
			decor(ctx.folder, v3(w, 2.4, 4), base * CFrame.new(0, y + 1.6, 0), SNOW, M.Snow).CastShadow = false
			lamp(ctx.folder, base * CFrame.new(w / 2, y - 1, 0), 6, AMBER, IRON)
			lamp(ctx.folder, base * CFrame.new(-w / 2, y - 1, 0), 6, GOLD, IRON)
		end
		blob(ctx.folder, v3(8, 8, 8), base * CFrame.new(0, tall + 2, 0), GOLD, M.Neon).CastShadow = false
	end

	-- pack ice shoved up around a foot
	local function shards(base: CFrame, tall: number, spread: number, count: number)
		for i = 1, count do
			local turn = CFrame.Angles(0, (i + rng:NextNumber(-0.2, 0.2)) * math.pi * 2 / count, 0)
			local h = tall * rng:NextNumber(0.6, 1)
			crystal(ctx.folder, base * turn * CFrame.new(spread, 0, 0) * CFrame.Angles(0, 0, -rng:NextNumber(0.08, 0.3)), h, h * 0.2, i % 2 == 0 and ICE or DEEP_ICE, i % 3 == 1 and AMBER or nil)
		end
	end

	-- the jumps: broken floes standing on edge beside the gaps, dark water between
	for _, along in { 60, 240 } do
		local base = ctx.level("floes", along)
		decor(ctx.folder, v3(190, 5, 130), base * CFrame.new(0, -64, 0), rgb(24, 40, 82), M.Glass)
		for side = -1, 1, 2 do
			for i = 0, 2 do
				local size = rng:NextNumber(48, 74)
				decor(ctx.folder, v3(9, size * 1.6, size), base * CFrame.new(side * (76 + i * 17), -24 + i * 6, (i - 1) * 42) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), 0, -side * (0.12 + i * 0.07)), i % 2 == 0 and ICE or SNOW, M.Glacier)
			end
			post(ctx.folder, base, v3(side * 44, -70, 0), 104, 3, DARK_WOOD, M.Wood) -- marker poles
			lamp(ctx.folder, base * CFrame.new(side * 44, 34, 0), 11, AMBER, IRON)
		end
	end
	ctx.flush()

	-- 1: the wall ride along the side of the first ship
	local first = ctx.level("broadside", 200) * CFrame.new(-128, 38, 0) * CFrame.Angles(0, 0, 0.07)
	hull(first, { long = 300, beam = 44, deep = 92, color = TIMBER, bow = true, stern = true, deck = true })
	for i = -1, 1 do
		mast(first * CFrame.new(0, 0, i * 74 + 14), 116 - math.abs(i) * 18, 78)
	end
	bar(ctx.folder, first, v3(0, 0, -146), v3(0, 34, -212), 4, DARK_WOOD, M.Wood)
	shine(lamp(ctx.folder, first * CFrame.new(0, 32, -208), 14, AMBER, IRON), AMBER, 60)
	for i = -3, 3 do -- gun ports lit from inside
		glow(ctx.folder, v3(3, 8, 9), first * CFrame.new(42.6, -22, i * 26 + 40), i % 2 == 0 and AMBER or GOLD)
	end
	shards(first * CFrame.new(-10, -140, 0), 110, 76, 7)
	ctx.flush()

	-- 2: the shortcut goes in through the torn side of a wreck and out of the other end
	local from, till = ctx.level("wreck", 0).Position, ctx.level("adrift", 0).Position
	local through = CFrame.lookAt(from:Lerp(till, 0.5), till)
	local wreck = through * CFrame.new(0, 36, 8)
	hull(wreck, { long = 130, beam = 47, deep = 72, color = rgb(112, 62, 50) })
	for i = 0, 5 do -- bare ribs reach over the road where the planks are gone
		local z = -64 + i * 25.6
		for side = -1, 1, 2 do
			bend(ctx.folder, wreck, { v3(side * 49, -4, z), v3(side * 50, 14, z), v3(side * 40, 32 - i % 2 * 9, z) }, 4.4, 2.6, DARK_WOOD, M.Wood)
		end
		if i % 2 == 0 then
			bar(ctx.folder, wreck, v3(-48, 0, z), v3(48, 0, z), 4, TIMBER, M.Wood)
			lamp(ctx.folder, wreck * CFrame.new(-15, 0, z), 4, AMBER, IRON)
			lamp(ctx.folder, wreck * CFrame.new(15, 0, z), 4, GOLD, IRON)
		end
	end
	shine(blob(ctx.folder, v3(9, 9, 9), wreck * CFrame.new(0, 9, 0), GOLD, M.Neon), AMBER, 60)
	for side = -1, 1, 2 do
		shards(wreck * CFrame.new(side * 44, -196, side * 24), 150, 12, 3)
	end
	ctx.flush()

	-- 3: the half pipe is the hold of a ship still being built: ribs and gunwales
	local LONG, OPENS, ROUND = 460, 156, 34 -- as the road curls up and opens out again
	for i = 0, 9 do
		local along = 50 + i * 40
		local t = math.min(along, LONG - along, OPENS) / OPENS
		local w = t * t * (3 - 2 * t)
		local r = ROUND / w
		local most = (28 + (math.rad(80) * ROUND - 28) * w + 16) / r
		local cf = ctx.at("bilge", along) * CFrame.new(0, r, 0)
		for side = -1, 1, 2 do
			local points = {}
			for k = 0, 5 do
				local a = most * k / 5
				table.insert(points, v3(side * math.sin(a) * (r + 13), -math.cos(a) * (r + 13), 0))
			end
			local tip = points[6] + v3(side * 4, 16, 0)
			table.insert(points, tip)
			bend(ctx.folder, cf, points, 6, 3.4, i % 2 == 0 and DARK_WOOD or TIMBER, M.Wood)
			blob(ctx.folder, v3(7, 9, 7), cf * CFrame.new(tip + v3(0, 5, 0)), i % 2 == 0 and AMBER or GOLD, M.Neon).CastShadow = false
		end
		bar(ctx.folder, cf, v3(0, -r - 14, 21), v3(0, -r - 14, -21), 5, IRON, M.Metal)
	end
	ctx.flush()

	-- 4: a ship hung in the ice; the road rolls over and runs on its head along the keel
	local hung = ctx.at("keel", 362) * CFrame.Angles(0, 0, math.pi) * CFrame.new(0, 82, 0)
	hull(hung, { long = 236, beam = 50, deep = 70, color = rgb(70, 82, 128), bow = true, stern = true, deck = true })
	mast(hung * CFrame.new(0, 0, -34), 104, 84)
	mast(hung * CFrame.new(0, 0, 48), 122, 92)
	for side = -1, 1, 2 do -- the ice that holds it
		for i = 0, 2 do
			local z = (i - 1) * 74 + 10
			local foot = hung * CFrame.new(side * (90 + i % 2 * 10), -210, z)
			decor(ctx.folder, v3(26, 262, 34), foot * CFrame.new(0, 80, 0) * CFrame.Angles(0, i * 0.5, side * 0.07), i % 2 == 0 and ICE or DEEP_ICE, M.Glacier)
			bar(ctx.folder, hung, v3(side * 84, -8, z), v3(side * 46, -20, z), 20, ICE, M.Glacier)
			blob(ctx.folder, v3(40, 14, 46), hung * CFrame.new(side * (80 + i % 2 * 10), 2, z), SNOW, M.Snow)
			lamp(ctx.folder, hung * CFrame.new(side * 66, -26, z), 11, AMBER, IRON)
		end
	end
	ctx.flush()

	-- 5: the double loop winds round a colossal anchor chain
	local eye = ctx.level("chain", 70) * CFrame.new(68, 82, 0)
	local LINK = 40
	for i = -4, 4 do
		local sag = 14 - i * i * 0.9
		local link = eye * CFrame.new(i * LINK * 0.72, -sag + 8, 0) * CFrame.Angles(i % 2 == 0 and 0.4 or 0.4 + math.pi / 2, 0, 0)
		local points = {}
		for k = 0, 8 do
			local a = k * math.pi / 4
			table.insert(points, v3(math.cos(a) * LINK * 0.56, math.sin(a) * LINK * 0.36, 0))
		end
		bend(ctx.folder, link, points, 7, 7, i % 3 == 0 and BRASS or IRON, M.Metal)
	end
	for side = -1, 1, 2 do -- it hangs between two towers of ice
		local foot = eye * CFrame.new(side * 158, -210, 0)
		decor(ctx.folder, v3(44, 270, 58), foot * CFrame.new(0, 110, 0) * CFrame.Angles(0, 0.3, 0), DEEP_ICE, M.Glacier)
		decor(ctx.folder, v3(34, 200, 74), foot * CFrame.new(side * 14, 70, 0) * CFrame.Angles(0, -0.2, 0), ICE, M.Glacier)
		blob(ctx.folder, v3(60, 22, 72), foot * CFrame.new(0, 246, 0), SNOW, M.Snow)
		post(ctx.folder, foot, v3(0, 246, 0), 26, 20, BRASS, M.Metal)
		blob(ctx.folder, v3(26, 26, 26), foot * CFrame.new(0, 284, 0), AMBER, M.Neon).CastShadow = false
	end
	ctx.flush()

	-- 6: the last ship points her bow at the sky, and the road is her deck
	local last = ctx.level("bow", 0) * CFrame.new(0, -9, -4)
	hull(last, { long = 190, beam = 44, deep = 78, color = rgb(150, 58, 48), bow = true })
	for side = -1, 1, 2 do
		for i = 0, 2 do
			post(ctx.folder, last, v3(side * 41, 0, 14 + i * 30), 26, 2.4, BRASS, M.Metal)
			lamp(ctx.folder, last * CFrame.new(side * 41, 34, 14 + i * 30), 9, i % 2 == 0 and AMBER or GOLD, IRON)
		end
		mast(last * CFrame.new(side * 74, -30, 40), 150, 54)
		bar(ctx.folder, last, v3(side * 42, -20, 40), v3(side * 74, -26, 40), 6, DARK_WOOD, M.Wood)
	end
	bar(ctx.folder, last, v3(0, -4, -92), v3(0, 2, -150), 5, DARK_WOOD, M.Wood)
	shine(blob(ctx.folder, v3(16, 16, 16), last * CFrame.new(0, 2, -154), AMBER, M.Neon), AMBER, 60)
	shards(last * CFrame.new(0, -190, 0), 130, 62, 7)
	ctx.flush()

	-- where the shot comes down: a ring of lamps on broken ice
	for i = 0, 3 do
		local along = 470 + i * 30
		for side = -1, 1, 2 do
			local x = side * (ctx.half("bow", along) + 16)
			crystal(ctx.folder, ctx.level("bow", along) * CFrame.new(x, -110, 0) * CFrame.Angles(0, 0.4, -side * 0.05), 138 + i % 2 * 16, 15, i % 2 == 0 and ICE or DEEP_ICE, AMBER)
		end
	end
	ctx.flush()
end
