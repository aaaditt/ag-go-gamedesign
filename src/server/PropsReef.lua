--!strict
-- Stormglass Reef: a seabed left standing on dry land, lit by its own glass.

local Kit = require(script.Parent:WaitForChild("SceneryKit"))
local Shapes = require(script.Parent:WaitForChild("SceneryShapes"))

local decor, tint, BALL, CYL, UP = Kit.decor, Kit.tint, Kit.BALL, Kit.CYL, Kit.UP
local blob = Kit.ellipsoid
local glow, post, bar, bend = Shapes.glow, Shapes.post, Shapes.bar, Shapes.bend
local crystal, lamp, shine = Shapes.crystal, Shapes.lamp, Shapes.shine
local rgb = Color3.fromRGB
local v3 = Vector3.new

local CORALS = { rgb(236, 96, 128), rgb(255, 138, 92), rgb(150, 104, 226), rgb(44, 178, 170) }
-- glass colour, and the light inside it
local GLASS = {
	{ rgb(96, 206, 208), rgb(110, 255, 226) },
	{ rgb(206, 104, 170), rgb(255, 120, 186) },
	{ rgb(126, 108, 226), rgb(160, 132, 255) },
}
local BASALT = rgb(98, 92, 132)
local BONE = rgb(232, 220, 200)
local BRASS = rgb(204, 150, 68)
local COPPER = rgb(74, 150, 134)
local IRON = rgb(50, 50, 66)
local HULL = rgb(92, 64, 56)
local DARK_HULL = rgb(62, 46, 48)
local SAIL = rgb(214, 198, 176)
local LAMP = rgb(255, 184, 96)
local SPARK = rgb(196, 226, 255)

local FOOT = -120 -- the roadside stands on air: this far down reaches the ground
local LIT = 0.1 -- share of roadside pieces that carry a real light

local function turned(at: Vector3, rng: Random): CFrame
	return CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
end

local function coral(rng: Random): Color3
	return tint(rng, CORALS[rng:NextInteger(1, #CORALS)], 0.1)
end

local function maybeShine(part: Part, color: Color3, rng: Random)
	if rng:NextNumber() < LIT then
		shine(part, color, 50)
	end
end

-- ============ pieces ============

-- arms that swing out, then reach for the light (3 parts an arm, plus 2 for the trunk)
local function branchCoral(folder: Folder, base: CFrame, height: number, arms: number, trunk: number, rng: Random)
	local color = coral(rng)
	local pale = color:Lerp(rgb(255, 240, 230), 0.45)
	local thick = height * 0.13
	post(folder, base, v3(0, -trunk, 0), trunk + height * 0.92, thick * 1.25, color, Enum.Material.Sand)
	decor(folder, Vector3.one * thick * 1.5, base * CFrame.new(0, height * 0.92, 0), pale, Enum.Material.Sand, BALL)
	for i = 1, arms do
		local spin = base * CFrame.Angles(0, i * math.pi * 2 / arms + rng:NextNumber(-0.25, 0.25), 0)
		local out = height * rng:NextNumber(0.24, 0.34)
		local fork = height * (0.06 + 0.36 * i / arms) -- staggered, or it reads as a catapult
		local top = v3(out * 1.15, fork + height * rng:NextNumber(0.46, 0.58), 0)
		bend(folder, spin, { v3(0, fork, 0), v3(out, fork + height * 0.26, 0), top }, thick, thick * 0.78, color, Enum.Material.Sand)
		decor(folder, Vector3.one * thick * 1.25, spin * CFrame.new(top), pale, Enum.Material.Sand, BALL)
	end
end

-- wide plates stepped round one stalk
local function tableCoral(folder: Folder, base: CFrame, height: number, width: number, plates: number, trunk: number, rng: Random)
	local color = coral(rng)
	post(folder, base, v3(0, -trunk, 0), trunk + height, width * 0.13, color, Enum.Material.Sand)
	for i = 1, plates do
		local w = width * (1 - 0.18 * (plates - i)) -- broadest at the top, as they grow
		local shift = base * CFrame.Angles(0, i * 2.3, 0) * CFrame.new(width * 0.12, height * i / plates, 0)
		blob(folder, v3(w, width * 0.16, w), shift, tint(rng, color, 0.12), Enum.Material.Sand)
		decor(folder, v3(width * 0.03, w * 0.8, w * 0.8), shift * CFrame.new(0, width * 0.075, 0) * UP, color:Lerp(rgb(255, 240, 230), 0.4), Enum.Material.Sand, CYL).CastShadow = false
	end
end

-- sponge chimneys with light down the throat
local function tubeSponge(folder: Folder, base: CFrame, height: number, tubes: number, rng: Random)
	local color = coral(rng)
	local light = GLASS[rng:NextInteger(1, 3)][2]
	for i = 1, tubes do
		local h = height * rng:NextNumber(0.45, 1)
		local w = height * 0.2
		local tube = base * CFrame.Angles(0, i * math.pi * 2 / tubes, 0) * CFrame.new(w * 0.7, -3, 0) * CFrame.Angles(0, 0, -rng:NextNumber(0.05, 0.22))
		post(folder, tube, Vector3.zero, h, w, tint(rng, color, 0.12), Enum.Material.Sand)
		glow(folder, v3(0.6, w * 0.66, w * 0.66), tube * CFrame.new(0, h, 0) * UP, light, CYL)
	end
end

-- basalt columns ranked by height like the pipes of an organ, along Z
local function organPipes(folder: Folder, base: CFrame, height: number, width: number, count: number, sink: number, rng: Random)
	local peak = rng:NextInteger(2, count - 1)
	local w = width / count * 1.12
	for i = 1, count do
		local h = height * (1 - 0.13 * math.abs(i - peak)) * rng:NextNumber(0.95, 1)
		local foot = v3((i % 2) * w * 0.55, -sink, ((i - 0.5) / count - 0.5) * (width - w * 0.12))
		post(folder, base, foot, h + sink, w, tint(rng, BASALT, 0.14), Enum.Material.Basalt)
	end
end

-- a giant clam, open towards -X, with a pearl of light (11 parts)
local function clam(folder: Folder, base: CFrame, size: number, rng: Random)
	local shell = rng:NextNumber() < 0.5 and rgb(246, 214, 200) or rgb(196, 176, 226)
	for half = 0, 1 do
		local tilt = half == 0 and 0.12 or 1.05 -- the lid stands up from the hinge
		for i = -2, 2 do -- fluted ribs fan out from the hinge
			local rib = base * CFrame.new(size * 0.4, size * 0.12, 0) * CFrame.Angles(0, 0, -tilt) * CFrame.Angles(0, i * 0.34, 0)
			local long = size * (1 - math.abs(i) * 0.08)
			blob(folder, v3(long, size * 0.2, size * 0.36), rib * CFrame.new(-long * 0.46, 0, 0), i % 2 == 0 and shell or shell:Lerp(CORALS[1], 0.3), Enum.Material.SmoothPlastic)
		end
	end
	glow(folder, Vector3.one * size * 0.26, base * CFrame.new(-size * 0.12, size * 0.32, 0), rgb(255, 226, 204), BALL)
end

local function divingBell(folder: Folder, base: CFrame, size: number)
	post(folder, base, v3(0, size * 0.1, 0), size * 0.62, size * 0.8, BRASS, Enum.Material.Metal)
	decor(folder, Vector3.one * size * 0.8, base * CFrame.new(0, size * 0.72, 0), BRASS, Enum.Material.Metal, BALL)
	for _, y in { 0.08, 0.66 } do -- riveted bands
		post(folder, base, v3(0, size * y, 0), size * 0.09, size * 0.92, IRON, Enum.Material.DiamondPlate)
	end
	for i = 0, 1 do -- one bar of light makes two portholes
		local across = base * CFrame.new(0, size * 0.42, 0) * CFrame.Angles(0, i * math.pi / 2, 0)
		decor(folder, v3(size * 0.86, size * 0.38, size * 0.38), across, IRON, Enum.Material.Metal, CYL).CastShadow = false
		glow(folder, v3(size * 0.9, size * 0.27, size * 0.27), across, LAMP, CYL)
	end
	post(folder, base, v3(0, size * 1.08, 0), size * 0.16, size * 0.2, IRON, Enum.Material.Metal)
end

-- a glowing float with trailing arms (3 + arms parts); `base` is the bottom of the bell
local function jelly(folder: Folder, base: CFrame, size: number, arms: number, rng: Random): Part
	local pair = GLASS[rng:NextInteger(1, 3)]
	local bell = blob(folder, v3(size, size * 0.78, size), base * CFrame.new(0, size * 0.2, 0), pair[1], Enum.Material.SmoothPlastic)
	bell.Transparency = 0.45
	bell.CastShadow = false
	local heart = blob(folder, v3(size * 0.5, size * 0.42, size * 0.5), base * CFrame.new(0, size * 0.24, 0), pair[2], Enum.Material.Neon)
	heart.CastShadow = false
	decor(folder, v3(size * 0.09, size * 1.02, size * 1.02), base * CFrame.new(0, size * 0.12, 0) * UP, pair[2], Enum.Material.SmoothPlastic, CYL).CastShadow = false
	for i = 1, arms do
		local a = i * math.pi * 2 / arms
		local rim = v3(math.cos(a), 0, math.sin(a)) * size * 0.32
		local arm = bar(folder, base, rim, rim * rng:NextNumber(0.7, 1.4) - v3(0, size * rng:NextNumber(0.9, 1.5), 0), size * 0.07, pair[2], Enum.Material.Neon)
		arm.Transparency = 0.25
		arm.CastShadow = false
	end
	return heart
end

-- a jagged bolt frozen between two points
local function bolt(folder: Folder, base: CFrame, from: Vector3, to: Vector3, rng: Random)
	local kink = 0.16 * (to - from).Magnitude
	local a = from:Lerp(to, 0.36) + v3(rng:NextNumber(0, kink), 0, kink)
	local b = from:Lerp(to, 0.62) + v3(rng:NextNumber(0, kink), 0, -kink)
	bend(folder, base, { from, a, b, to }, 0.8, 0.4, SPARK, Enum.Material.Neon)
end

local function stormglass(folder: Folder, base: CFrame, height: number, around: number, rng: Random)
	local pair = GLASS[rng:NextInteger(1, 3)]
	crystal(folder, base * CFrame.new(0, -5, 0) * CFrame.Angles(0, 0, rng:NextNumber(-0.05, 0.05)), height, height * 0.17, pair[1], pair[2])
	for i = 1, around do
		local h = height * rng:NextNumber(0.34, 0.62)
		local spin = CFrame.Angles(0, (i + rng:NextNumber(-0.2, 0.2)) * math.pi * 2 / around, 0)
		-- every shard grows out of the same foot and leans away from the tall one
		crystal(folder, base * spin * CFrame.new(height * 0.1, -5, 0) * CFrame.Angles(0, 0, -rng:NextNumber(0.18, 0.45)), h, h * 0.2, pair[1], around > 3 and pair[2] or nil)
	end
end

-- ============ hills ============

local function reefProp(folder: Folder, at: Vector3, rng: Random)
	local base = turned(at, rng)
	local roll = rng:NextNumber()
	if roll < 0.28 then
		branchCoral(folder, base, rng:NextNumber(20, 36), 3, 4, rng)
	elseif roll < 0.44 then
		tableCoral(folder, base, rng:NextNumber(14, 26), rng:NextNumber(20, 32), rng:NextInteger(2, 3), 4, rng)
	elseif roll < 0.58 then
		tubeSponge(folder, base, rng:NextNumber(18, 30), 4, rng)
	elseif roll < 0.74 then
		organPipes(folder, base, rng:NextNumber(20, 42), 30, 6, 8, rng)
	elseif roll < 0.83 then
		clam(folder, base, rng:NextNumber(16, 24), rng)
	elseif roll < 0.91 then
		stormglass(folder, base, rng:NextNumber(26, 42), 2, rng)
	elseif roll < 0.95 then
		divingBell(folder, base * CFrame.Angles(0, 0, rng:NextNumber(-0.2, 0.2)), rng:NextNumber(16, 22))
	else
		jelly(folder, base * CFrame.new(0, rng:NextNumber(30, 50), 0), rng:NextNumber(12, 20), 5, rng)
	end
end

-- a broken ship, bow to -Z, heeled over: planked forward, bare frames aft
local function shipwreck(folder: Folder, at: CFrame, rng: Random)
	local base = at * CFrame.new(0, -3, 0) * CFrame.Angles(rng:NextNumber(-0.12, -0.04), 0, rng:NextNumber(0.16, 0.3))
	decor(folder, v3(3, 4, 74), base * CFrame.new(0, 0, 0), DARK_HULL, Enum.Material.WoodPlanks)
	for side = -1, 1, 2 do
		for row = 0, 1 do -- strakes flare out as they rise, then close on the stem
			local x, y = side * (6 + row * 4.5), 5 + row * 9.5
			local lean = CFrame.Angles(0, 0, -side * (0.62 - row * 0.4))
			decor(folder, v3(1.4, 11.5, 34), base * CFrame.new(x, y, -4) * lean, tint(rng, HULL, 0.1), Enum.Material.WoodPlanks)
			local from, to = v3(x, y, -20), v3(side * 0.5, y + 3, -42)
			decor(folder, v3(1.4, 11.5, (to - from).Magnitude + 2), base * CFrame.lookAt((from + to) / 2, to) * lean, tint(rng, HULL, 0.1), Enum.Material.WoodPlanks)
		end
		for i = 0, 2 do -- bare frames where the planking has gone
			bend(folder, base, { v3(0, 1, 18 + i * 8), v3(side * 9, 7, 18 + i * 8), v3(side * (12 - i), 21 - i * 3, 18 + i * 8) }, 1.8, 1.5, DARK_HULL, Enum.Material.Wood)
		end
	end
	bar(folder, base, v3(0, 0, -35), v3(0, 25, -44), 2.4, DARK_HULL, Enum.Material.Wood)
	bar(folder, base, v3(0, 21, -40), v3(0, 31, -62), 1.6, DARK_HULL, Enum.Material.Wood)
	decor(folder, v3(20, 1, 34), base * CFrame.new(0, 14, -4), HULL, Enum.Material.WoodPlanks)
	post(folder, base, v3(0, 2, -8), 58, 2.4, DARK_HULL, Enum.Material.Wood)
	bar(folder, base, v3(-17, 47, -8), v3(17, 43, -8), 1.4, DARK_HULL, Enum.Material.Wood)
	decor(folder, v3(22, 22, 0.4), base * CFrame.new(-4, 34.5, -7) * CFrame.Angles(0.12, 0, -0.12), SAIL, Enum.Material.Fabric)
	lamp(folder, base * CFrame.new(0, 30, -61), 5, LAMP, BRASS)
end

-- the ribs of something enormous, along Z (3 parts a rib side)
local function ribcage(folder: Folder, base: CFrame, size: number, rng: Random)
	for i = 0, 3 do
		local s = size * (1 - math.abs(i - 1.2) * 0.14)
		local z = (i - 1.5) * size * 0.46
		for side = -1, 1, 2 do
			bend(folder, base, { v3(side * s * 0.42, -6, z), v3(side * s * 0.62, s * 0.42, z), v3(side * s * 0.48, s * 0.8, z + 1), v3(side * s * 0.12, s, z + 2) }, size * 0.09, size * 0.045, tint(rng, BONE, 0.05), Enum.Material.Limestone)
		end
	end
	bar(folder, base, v3(0, size * 0.98, -size * 0.86), v3(0, size * 0.9, size * 0.9), size * 0.09, BONE, Enum.Material.Limestone)
end

-- a copper mast that has caught its bolt
local function lightningTower(folder: Folder, base: CFrame, height: number, rng: Random)
	for i = 0, 2 do
		bar(folder, base * CFrame.Angles(0, i * math.pi * 2 / 3, 0), v3(height * 0.2, -5, 0), v3(0, height * 0.62, 0), 2.2, IRON, Enum.Material.CorrodedMetal)
	end
	post(folder, base, v3(0, height * 0.3, 0), height * 0.66, 2.2, COPPER, Enum.Material.Metal)
	for i = 0, 3 do
		post(folder, base, v3(0, height * (0.62 + i * 0.07), 0), 1.6, 10 - i * 1.8, i % 2 == 0 and BRASS or COPPER, Enum.Material.Metal)
	end
	decor(folder, Vector3.one * height * 0.12, base * CFrame.new(0, height, 0), BRASS, Enum.Material.Metal, BALL)
	for i = 0, 2 do
		bolt(folder, base * CFrame.Angles(0, i * 2.1, 0), v3(0, height, 0), v3(height * 0.32, height * rng:NextNumber(0.4, 0.8), 0), rng)
	end
end

local function reefLandmark(folder: Folder, at: Vector3, rng: Random)
	local base = turned(at, rng)
	local roll = rng:NextNumber()
	if roll < 0.32 then
		stormglass(folder, base, rng:NextNumber(70, 110), 4, rng)
	elseif roll < 0.5 then
		shipwreck(folder, base, rng)
	elseif roll < 0.62 then
		ribcage(folder, base, rng:NextNumber(34, 48), rng)
	elseif roll < 0.76 then
		lightningTower(folder, base, rng:NextNumber(66, 90), rng)
	elseif roll < 0.88 then
		organPipes(folder, base, rng:NextNumber(60, 90), 56, 9, 12, rng)
		organPipes(folder, base * CFrame.new(-9, 0, 4), rng:NextNumber(30, 44), 48, 7, 12, rng)
	else -- a drift of jellies
		for i = 0, 2 do
			jelly(folder, base * CFrame.Angles(0, i * 2.1, 0) * CFrame.new(16, 34 + i * 16, 0), 24 - i * 5, 5, rng)
		end
	end
end

-- ============ roadside ============

local function roadsideGlass(folder: Folder, at: CFrame, rng: Random)
	local pair = GLASS[rng:NextInteger(1, 3)]
	crystal(folder, at * CFrame.new(16, FOOT, 0) * CFrame.Angles(0, 0.5, 0), rng:NextNumber(36, 60) - FOOT, rng:NextNumber(9, 12), pair[1], pair[2])
	crystal(folder, at * CFrame.new(20, -60, 5) * CFrame.Angles(0.06, 0.2, -0.08), rng:NextNumber(74, 86), 6, pair[1], pair[2])
	crystal(folder, at * CFrame.new(14, -46, -5) * CFrame.Angles(-0.06, -0.3, 0), rng:NextNumber(50, 62), 5, pair[1], pair[2])
end

local function roadsidePipes(folder: Folder, at: CFrame, rng: Random)
	organPipes(folder, at * CFrame.new(9, 0, 0), rng:NextNumber(28, 46), 25, 6, -FOOT, rng)
	branchCoral(folder, at * CFrame.new(17, 8, 0), 26, 2, 4, rng)
end

local function lightningRod(folder: Folder, at: CFrame, rng: Random)
	local h = rng:NextNumber(40, 56)
	local base = at * CFrame.new(13, 0, 0)
	post(folder, base, v3(0, FOOT, 0), 4 - FOOT, 4.5, IRON, Enum.Material.CorrodedMetal)
	post(folder, base, v3(0, 4, 0), h - 4, 1.8, COPPER, Enum.Material.Metal)
	for i = 0, 3 do
		post(folder, base, v3(0, 4 + i * 4, 0), 1.6, 9 - i * 1.4, i % 2 == 0 and BRASS or COPPER, Enum.Material.Metal)
	end
	local ball = decor(folder, Vector3.one * 6, base * CFrame.new(0, h, 0), BRASS, Enum.Material.Metal, BALL)
	maybeShine(ball, SPARK, rng)
	bolt(folder, base, v3(0, h, 0), v3(5, h * 0.42, 6), rng)
	bolt(folder, base, v3(0, h, 0), v3(3, h * 0.5, -7), rng)
end

local function roadsideCoral(folder: Folder, at: CFrame, rng: Random)
	branchCoral(folder, at * CFrame.new(20, 0, 0), rng:NextNumber(27, 32), 4, -FOOT, rng)
end

local function roadsideTable(folder: Folder, at: CFrame, rng: Random)
	tableCoral(folder, at * CFrame.new(19, -4, 0), rng:NextNumber(30, 44), rng:NextNumber(20, 23), 4, -FOOT, rng)
end

-- floats on tethers, so they seem to have been moored there
local function roadsideJellies(folder: Folder, at: CFrame, rng: Random)
	for i = 0, 1 do
		local y = rng:NextNumber(14, 20) + i * 14
		local base = at * CFrame.new(12 + i * 5, y, -7 + i * 13)
		maybeShine(jelly(folder, base, 11 - i * 2, 3, rng), GLASS[1][2], rng)
		post(folder, base, v3(0, FOOT - y, 0), y - FOOT, 0.5, IRON, Enum.Material.Metal).CastShadow = false
	end
end

local function roadsideMast(folder: Folder, at: CFrame, rng: Random)
	local h = rng:NextNumber(44, 58)
	local base = at * CFrame.new(16, 0, 0) * CFrame.Angles(0, 0, -0.05)
	post(folder, base, v3(0, FOOT, 0), h - FOOT, 2.6, DARK_HULL, Enum.Material.Wood)
	-- yards run along the road, so the sails are read side-on
	bar(folder, base, v3(0, h * 0.82, -11), v3(0, h * 0.86, 11), 1.3, DARK_HULL, Enum.Material.Wood)
	bar(folder, base, v3(0, h * 0.38, -12.5), v3(0, h * 0.38, 12.5), 1.4, DARK_HULL, Enum.Material.Wood)
	decor(folder, v3(0.4, h * 0.42, 9), base * CFrame.new(-1.2, h * 0.61, -5), SAIL, Enum.Material.Fabric)
	decor(folder, v3(0.4, h * 0.28, 7), base * CFrame.new(-1.2, h * 0.69, 4.5) * CFrame.Angles(0.1, 0, 0), SAIL, Enum.Material.Fabric)
	post(folder, base, v3(0, h * 0.92, 0), 3, 7, HULL, Enum.Material.WoodPlanks)
	decor(folder, v3(0.3, 4, 8), base * CFrame.new(0, h - 1 + 4, 4), CORALS[1], Enum.Material.Fabric)
	post(folder, base, v3(0, h - 1, 0), 8, 0.7, DARK_HULL, Enum.Material.Wood)
	maybeShine(lamp(folder, base * CFrame.new(-7, h * 0.38 + 0.4, 0), 4.5, LAMP, BRASS), LAMP, rng)
	bar(folder, base, v3(0, h * 0.38, 0), v3(-7.5, h * 0.38 + 0.6, 0), 0.9, DARK_HULL, Enum.Material.Wood)
end

local function roadsideRibs(folder: Folder, at: CFrame, rng: Random)
	local s = rng:NextNumber(30, 40)
	local base = at * CFrame.new(20, 0, 0)
	post(folder, base, v3(0, FOOT, 0), -FOOT - 8, 9, BASALT, Enum.Material.Basalt)
	bar(folder, base, v3(0, -6, -13), v3(0, -6, 13), 4.5, BONE, Enum.Material.Limestone)
	for i = 0, 3 do -- each rib curls towards the road
		local z, k = (i - 1.5) * 7.4, 1 - math.abs(i - 1.3) * 0.12
		bend(folder, base, { v3(0, -7, z), v3(5, s * 0.42 * k, z), v3(-1, s * 0.84 * k, z), v3(-12, s * k, z) }, 3.2, 1.6, BONE, Enum.Material.Limestone)
	end
end

local function hangingBell(folder: Folder, at: CFrame, rng: Random)
	local h = rng:NextNumber(30, 40)
	post(folder, at, v3(18, FOOT, 0), h + 2 - FOOT, 2.4, IRON, Enum.Material.CorrodedMetal)
	bar(folder, at, v3(20, h, 0), v3(9, h, 0), 1.8, IRON, Enum.Material.CorrodedMetal)
	bar(folder, at, v3(18, h - 9, 0), v3(11, h, 0), 1.2, IRON, Enum.Material.CorrodedMetal)
	bar(folder, at, v3(10.5, h, 0), v3(10.5, h - 8, 0), 0.6, BRASS, Enum.Material.Metal)
	divingBell(folder, at * CFrame.new(10.5, h - 23, 0), 12)
end

local ROADSIDE: { Kit.TracksideFn } = {
	roadsideGlass,
	roadsideGlass,
	roadsidePipes,
	lightningRod,
	roadsideCoral,
	roadsideTable,
	roadsideJellies,
	roadsideMast,
	roadsideRibs,
	hangingBell,
}

return { prop = reefProp, landmark = reefLandmark, trackside = Kit.deck(ROADSIDE) } :: Kit.World
