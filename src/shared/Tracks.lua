--!strict
-- 12 tracks across 4 worlds. Each track: segment list for the ribbon generator,
-- a theme, and the rival who guards it. Worlds unlock with TOTAL STARS.
--
-- docs/15 P3: tracks are now composed from reusable MOTIFS (esses, rollers,
-- switchbacks, jumps, loops, spirals) so every track is long enough to last
-- ≥60 s at the casual (half-speed) tuning, and varied in pacing. Loops are big
-- (radius 95–120) set-pieces with flat lead-ins (see loopSet).

export type Segment = {
	length: number,
	pitchDeg: number,
	yawDeg: number,
	gap: boolean?,
	boostPad: boolean?,
	loop: boolean?, -- full vertical loop (length ignored; uses radius)
	radius: number?,
	kicker: boolean?, -- jump ramp: pitch may change fast so the lip really points up
}

export type Opts = { gap: boolean?, boostPad: boolean?, loop: boolean?, radius: number?, kicker: boolean? }

-- The light and sky of a world, applied on each player's machine by Atmosphere.client.
export type Atmosphere = {
	clockTime: number, -- after about 18.5 the moon is the light and the stars come out
	brightness: number, -- of the sun or moon
	sunTint: Color3, -- added to surfaces facing the sun or moon
	ambient: Color3,
	outdoorAmbient: Color3,
	exposure: number,
	shadowSoftness: number,
	-- air
	density: number,
	clearTo: number, -- no haze nearer than this (studs), so the road ahead stays crisp
	haze: number,
	glare: number,
	airColor: Color3,
	airDecay: Color3, -- air colour away from the sun
	-- sky
	cloudCover: number,
	cloudDensity: number,
	cloudColor: Color3,
	wind: Vector3,
	stars: number,
	sunSize: number,
	moonSize: number,
	-- finish
	bloom: number,
	bloomThreshold: number,
	sunRays: number,
	saturation: number,
	contrast: number,
	tint: Color3,
}

export type Theme = {
	roadColor: Color3,
	roadMaterial: Enum.Material,
	railColor: Color3,
	padColor: Color3,
	ice: boolean?,
	propStyle: string, -- "vale" | "kiln" | "lantern" | "reef"
	groundColor: Color3, -- valley-floor / ocean tint for the world
	atmosphere: Atmosphere,
}

export type TrackDef = {
	id: string,
	name: string,
	world: number,
	order: number,
	theme: Theme,
	rivalId: string,
	rivalCruise: number,
	timeLimit: number, -- Time Boom par
	segments: { Segment },
}

local VALE: Theme = {
	roadColor = Color3.fromRGB(112, 104, 112),
	roadMaterial = Enum.Material.Cobblestone,
	railColor = Color3.fromRGB(38, 142, 136),
	padColor = Color3.fromRGB(236, 190, 92),
	propStyle = "vale",
	groundColor = Color3.fromRGB(206, 168, 84),
	atmosphere = {
		-- golden harvest morning: a low sun, long soft shadows
		clockTime = 8.6,
		brightness = 3,
		sunTint = Color3.fromRGB(46, 30, 8),
		ambient = Color3.fromRGB(140, 128, 116),
		outdoorAmbient = Color3.fromRGB(176, 164, 150),
		exposure = 0.4,
		shadowSoftness = 0.35,
		density = 0.3,
		clearTo = 220,
		haze = 1.7,
		glare = 0.45,
		airColor = Color3.fromRGB(250, 218, 166),
		airDecay = Color3.fromRGB(182, 150, 122),
		cloudCover = 0.52,
		cloudDensity = 0.22,
		cloudColor = Color3.fromRGB(255, 238, 214),
		wind = Vector3.new(9, 0, 5),
		stars = 0,
		sunSize = 16,
		moonSize = 0,
		bloom = 0.4,
		bloomThreshold = 1.5,
		sunRays = 0.13,
		saturation = 0.2,
		contrast = 0.08,
		tint = Color3.fromRGB(255, 248, 234),
	},
}
local KILN: Theme = {
	roadColor = Color3.fromRGB(236, 206, 168),
	roadMaterial = Enum.Material.Brick,
	railColor = Color3.fromRGB(48, 112, 140),
	padColor = Color3.fromRGB(240, 196, 120),
	propStyle = "kiln",
	groundColor = Color3.fromRGB(150, 70, 48),
	atmosphere = {
		-- late sun under a turquoise sky: red rock needs something cool to stand against
		clockTime = 16.8,
		brightness = 3.2,
		sunTint = Color3.fromRGB(50, 27, 6),
		ambient = Color3.fromRGB(132, 116, 132),
		outdoorAmbient = Color3.fromRGB(166, 146, 158),
		exposure = 0.35,
		shadowSoftness = 0.2,
		density = 0.27,
		clearTo = 200,
		haze = 1.25,
		glare = 0.35,
		airColor = Color3.fromRGB(255, 198, 150),
		airDecay = Color3.fromRGB(120, 110, 160),
		cloudCover = 0.6,
		cloudDensity = 0.3,
		cloudColor = Color3.fromRGB(255, 216, 192),
		wind = Vector3.new(14, 0, -6),
		stars = 0,
		sunSize = 24,
		moonSize = 0,
		bloom = 0.45,
		bloomThreshold = 1.4,
		sunRays = 0.18,
		saturation = 0.12,
		contrast = 0.12,
		tint = Color3.fromRGB(255, 248, 240),
	},
}
local LANTERN: Theme = {
	roadColor = Color3.fromRGB(190, 212, 234),
	roadMaterial = Enum.Material.Ice,
	railColor = Color3.fromRGB(255, 142, 74),
	padColor = Color3.fromRGB(255, 206, 120),
	ice = true,
	propStyle = "lantern",
	groundColor = Color3.fromRGB(40, 56, 96),
	atmosphere = {
		-- the blue hour: a rose horizon, the first stars, and the northern lights over the road.
		-- Neutral ambient, so snow is white and lamps are gold instead of everything being blue
		clockTime = 18.25,
		brightness = 2.8,
		sunTint = Color3.fromRGB(24, 20, 26),
		ambient = Color3.fromRGB(126, 126, 150),
		outdoorAmbient = Color3.fromRGB(154, 154, 184),
		exposure = 0.5,
		shadowSoftness = 0.3,
		density = 0.29,
		clearTo = 320,
		haze = 1.5,
		glare = 0,
		airColor = Color3.fromRGB(196, 150, 190),
		airDecay = Color3.fromRGB(78, 84, 150),
		cloudCover = 0.4,
		cloudDensity = 0.12,
		cloudColor = Color3.fromRGB(150, 130, 186),
		wind = Vector3.new(6, 0, 3),
		stars = 5000,
		sunSize = 0,
		moonSize = 15,
		bloom = 0.6,
		bloomThreshold = 1.2,
		sunRays = 0,
		saturation = 0,
		contrast = 0.09,
		tint = Color3.fromRGB(252, 250, 255),
	},
}
local REEF: Theme = {
	roadColor = Color3.fromRGB(182, 172, 206),
	roadMaterial = Enum.Material.Concrete,
	railColor = Color3.fromRGB(236, 118, 158),
	padColor = Color3.fromRGB(120, 240, 214),
	propStyle = "reef",
	groundColor = Color3.fromRGB(46, 60, 110),
	atmosphere = {
		-- a storm breaking up at sunset: pink cloud over teal, so the coral has a sky to glow against
		clockTime = 17.6,
		brightness = 2.6,
		sunTint = Color3.fromRGB(42, 17, 20),
		ambient = Color3.fromRGB(134, 126, 142),
		outdoorAmbient = Color3.fromRGB(172, 162, 184),
		exposure = 0.45,
		shadowSoftness = 0.6,
		density = 0.3,
		clearTo = 260,
		haze = 1.8,
		glare = 0.3,
		airColor = Color3.fromRGB(255, 178, 170),
		airDecay = Color3.fromRGB(96, 84, 150),
		cloudCover = 0.62,
		cloudDensity = 0.45,
		cloudColor = Color3.fromRGB(236, 172, 190),
		wind = Vector3.new(34, 0, 14),
		stars = 0,
		sunSize = 0,
		moonSize = 0,
		bloom = 0.55,
		bloomThreshold = 1.2,
		sunRays = 0,
		saturation = 0.06,
		contrast = 0.1,
		tint = Color3.fromRGB(255, 248, 250),
	},
}

local function seg(length: number, pitchDeg: number, yawDeg: number, opts: Opts?): Segment
	local s: Segment = { length = length, pitchDeg = pitchDeg, yawDeg = yawDeg }
	if opts then
		s.gap = opts.gap
		s.boostPad = opts.boostPad
		s.loop = opts.loop
		s.radius = opts.radius
		s.kicker = opts.kicker
	end
	return s
end

local function loop(radius: number): Segment
	return seg(0, 0, 0, { loop = true, radius = radius })
end

-- ============ motif builders (docs/15 P3) ============
-- Each returns a { Segment } chunk; tracks are assembled with chain{ ... }.

local function chain(parts: { { Segment } }): { Segment }
	local out: { Segment } = {}
	for _, part in parts do
		for _, s in part do
			table.insert(out, s)
		end
	end
	return out
end

-- a single descending straight (or a gentle climb if pitch > 0)
local function run(length: number, pitchDeg: number, opts: Opts?): { Segment }
	return { seg(length, pitchDeg, 0, opts) }
end

-- one long sweeping turn
local function sweep(length: number, pitchDeg: number, yawDeg: number, opts: Opts?): { Segment }
	return { seg(length, pitchDeg, yawDeg, opts) }
end

-- S-bends: n pairs of opposite sweepers
local function esses(n: number, amp: number, pitchDeg: number?): { Segment }
	local p = pitchDeg or -7
	local out: { Segment } = {}
	for _ = 1, n do
		table.insert(out, seg(62, p, amp))
		table.insert(out, seg(62, p, -amp))
	end
	return out
end

-- rollers: alternating dip/rise "whoops"
local function rollers(n: number): { Segment }
	local out: { Segment } = {}
	for _ = 1, n do
		table.insert(out, seg(44, -15, 0))
		table.insert(out, seg(34, 9, 0))
	end
	return out
end

-- hairpin switchback (down-left then down-right; flip with dir = -1)
local function switchback(pitchDeg: number, dir: number?): { Segment }
	local d = dir or 1
	return { seg(72, pitchDeg, -70 * d), seg(72, pitchDeg, 70 * d) }
end

-- kicker ramp + gap jump + landing ramp (docs/15 P12). The kicker really points
-- up (16°), the gap lands 16 studs LOWER, and the landing is a downslope, so
-- tools/tracklint.py proves every gap clears at every speed. Keep gaps 40–54.
local function jump(gapLen: number): { Segment }
	return {
		seg(36, 16, 0, { boostPad = true, kicker = true }),
		seg(gapLen, 0, 0, { gap = true }),
		seg(60, -10, 0),
	}
end

-- big vertical loop set-piece: flat lead-in (clean entry) + loop + boosted runout
local function loopSet(radius: number): { Segment }
	return { seg(70, -2, 0), loop(radius), seg(54, -7, 0, { boostPad = true }) }
end

-- descending corkscrew spiral, sized by RADIUS (docs/15 P12). The old
-- length-based version produced ~35-stud radii — tighter than the road is wide.
-- Radius 75–90 gives a steerable curve and ~50 studs between stacked levels.
local function spiral(turns: number, radius: number, pitchDeg: number?): { Segment }
	return { seg(2 * math.pi * radius * turns, pitchDeg or -6, 360 * turns, { boostPad = true }) }
end

-- gentle finishing runout into the FinishPad
local function finishRun(): { Segment }
	return { seg(70, -10, 0, { boostPad = true }), seg(90, -4, 0), seg(64, -1, 0) }
end

local Tracks: { TrackDef } = {
	-- ============ World 1: Windmill Vale ============
	{
		id = "e1t1", name = "First Spill", world = 1, order = 1, theme = VALE, rivalId = "odette", rivalCruise = 44, timeLimit = 95,
		segments = chain({
			run(60, -5), run(90, -13),
			esses(2, 46), run(70, -8, { boostPad = true }),
			rollers(2), switchback(-10),
			run(84, -6), jump(44), run(80, -14),
			esses(2, 52), sweep(74, -8, -44),
			rollers(2), switchback(-8, -1),
			run(92, -10, { boostPad = true }), esses(3, 46), sweep(74, -6, 30),
			rollers(3), run(84, -12), jump(48),
			esses(2, 50), switchback(-8),
			finishRun(),
		}),
	},
	{
		id = "e1t2", name = "Millrace Coil", world = 1, order = 2, theme = VALE, rivalId = "bram", rivalCruise = 45, timeLimit = 95,
		segments = chain({
			run(60, -10), sweep(70, -8, 40),
			esses(2, 44), run(60, -16, { boostPad = true }),
			spiral(1, 80),
			sweep(64, -4, -56), rollers(3), run(70, -12),
			esses(3, 48), switchback(-9),
			run(80, -8, { boostPad = true }), jump(46),
			esses(2, 50), spiral(1, 75),
			rollers(2), switchback(-8, -1), run(84, -10),
			esses(3, 46), sweep(70, -6, 30),
			finishRun(),
		}),
	},
	{
		id = "e1t3", name = "The Big Wheel", world = 1, order = 3, theme = VALE, rivalId = "junia", rivalCruise = 46, timeLimit = 110,
		segments = chain({
			run(50, -6), run(80, -18, { boostPad = true }),
			loopSet(95), -- first big loop of the game
			esses(2, 46), rollers(2), switchback(-10),
			run(84, -8), jump(46),
			esses(3, 48), run(80, -14, { boostPad = true }), sweep(70, -6, -50),
			rollers(3), switchback(-8, -1),
			esses(2, 50), run(84, -10), jump(48),
			finishRun(),
		}),
	},
	-- ============ World 2: Kiln Canyon ============
	{
		id = "e2t1", name = "Clay Chute", world = 2, order = 1, theme = KILN, rivalId = "corvin", rivalCruise = 48, timeLimit = 110,
		segments = chain({
			run(56, -7), sweep(80, -12, -30),
			esses(3, 48), rollers(2), run(70, -15, { boostPad = true }), jump(50),
			esses(2, 52), switchback(-9), sweep(86, -6, 65),
			rollers(3), run(80, -12, { boostPad = true }),
			esses(3, 50), switchback(-10, -1), jump(48), run(84, -8),
			esses(3, 48), rollers(3), sweep(74, -6, -60), switchback(-8),
			run(90, -10, { boostPad = true }), esses(2, 50),
			finishRun(),
		}),
	},
	{
		id = "e2t2", name = "Chimney Stack", world = 2, order = 2, theme = KILN, rivalId = "sabela", rivalCruise = 49, timeLimit = 115,
		segments = chain({
			run(60, -11), sweep(50, -6, 70),
			esses(2, 46), run(50, -16, { boostPad = true }),
			spiral(1.5, 85), -- 1.5-turn corkscrew down the hoodoo
			run(50, -14), rollers(3), esses(3, 48), switchback(-9),
			run(80, -10, { boostPad = true }), jump(48),
			esses(2, 50), spiral(1, 80),
			rollers(2), switchback(-8, -1), run(84, -12),
			esses(3, 46), sweep(74, -6, -55), rollers(3),
			run(80, -10, { boostPad = true }), esses(2, 50),
			finishRun(),
		}),
	},
	{
		id = "e2t3", name = "Double Glaze", world = 2, order = 3, theme = KILN, rivalId = "dunstan", rivalCruise = 50, timeLimit = 140,
		segments = chain({
			run(50, -5), run(80, -22, { boostPad = true }),
			loopSet(100), loopSet(100), -- double loop!
			esses(3, 48), rollers(2), switchback(-9), sweep(84, -6, 45), jump(50),
			esses(3, 50), switchback(-10, -1), rollers(3),
			sweep(74, -6, -60), run(84, -12), esses(2, 50),
			finishRun(),
		}),
	},
	-- ============ World 3: Lantern Glacier (icy, night) ============
	{
		id = "e3t1", name = "Lamplighter Lane", world = 3, order = 1, theme = LANTERN, rivalId = "ingrid", rivalCruise = 51, timeLimit = 125,
		segments = chain({
			run(50, -8), sweep(70, -14, 35),
			esses(2, 46), run(50, -3, { boostPad = true }),
			spiral(1.25, 80), -- icy corkscrew
			sweep(70, -14, -45), rollers(3), run(50, -10),
			loopSet(95),
			esses(3, 48), switchback(-9), run(80, -8, { boostPad = true }), jump(48),
			esses(2, 50), rollers(3), switchback(-8, -1), sweep(74, -6, 55),
			esses(3, 46), run(84, -10),
			finishRun(),
		}),
	},
	{
		id = "e3t2", name = "Icebreaker", world = 3, order = 2, theme = LANTERN, rivalId = "tobias", rivalCruise = 53, timeLimit = 125,
		segments = chain({
			run(50, -10), run(60, -18, { boostPad = true }), jump(50),
			esses(2, 46), sweep(60, -14, -40),
			loopSet(105),
			esses(3, 48), rollers(3), jump(52), switchback(-9),
			run(80, -8, { boostPad = true }), esses(3, 50), sweep(74, -6, 60),
			rollers(2), jump(50), switchback(-10, -1),
			esses(3, 46), run(84, -12), esses(2, 50),
			finishRun(),
		}),
	},
	{
		id = "e3t3", name = "The Long Dark", world = 3, order = 3, theme = LANTERN, rivalId = "maren", rivalCruise = 54, timeLimit = 155,
		segments = chain({
			run(46, -8), run(86, -26, { boostPad = true }), -- monster dive
			loopSet(120),
			sweep(60, -8, -55), spiral(1, 80),
			esses(3, 48), rollers(3), jump(54), switchback(-12),
			run(80, -10, { boostPad = true }), esses(3, 50),
			loopSet(110),
			rollers(3), switchback(-10, -1), jump(52),
			esses(3, 46), sweep(74, -8, 60), rollers(2),
			esses(2, 50), sweep(90, -20, 25),
			finishRun(),
		}),
	},
	-- ============ World 4: Stormglass Reef ============
	{
		id = "e4t1", name = "Tidepool Tumble", world = 4, order = 1, theme = REEF, rivalId = "calla", rivalCruise = 54, timeLimit = 130,
		segments = chain({
			run(60, -8), sweep(90, -10, 50),
			rollers(2), esses(2, 54), run(70, -14, { boostPad = true }), jump(50),
			sweep(120, -7, -80), rollers(2), spiral(1.25, 85),
			run(90, -8), esses(3, 44), jump(48),
			switchback(-9, -1), run(80, -12, { boostPad = true }), rollers(3),
			sweep(110, -7, 70), jump(52), esses(2, 50),
			finishRun(),
		}),
	},
	{
		id = "e4t2", name = "Lightning Ladder", world = 4, order = 2, theme = REEF, rivalId = "ferro", rivalCruise = 55, timeLimit = 140,
		segments = chain({
			run(60, -12), jump(46), run(70, -8), jump(50), -- a staircase of drops
			sweep(90, -8, -60), loopSet(110),
			esses(2, 56), run(80, -12, { boostPad = true }), jump(52),
			switchback(-10), rollers(3), sweep(100, -6, 60),
			esses(3, 48), run(80, -14, { boostPad = true }), jump(54),
			switchback(-9, -1), rollers(2), esses(2, 46),
			finishRun(),
		}),
	},
	{
		id = "e4t3", name = "Founders' Fall", world = 4, order = 3, theme = REEF, rivalId = "wren", rivalCruise = 57, timeLimit = 175,
		segments = chain({
			run(50, -8), run(90, -24, { boostPad = true }),
			loopSet(115), esses(2, 50), jump(54),
			sweep(100, -8, 65), spiral(1.5, 90),
			run(90, -8), rollers(3), esses(3, 52), jump(50),
			run(80, -10, { boostPad = true }), loopSet(120),
			switchback(-11), esses(2, 48), rollers(3), jump(52),
			sweep(120, -8, -75), esses(3, 46), run(90, -18, { boostPad = true }),
			finishRun(),
		}),
	},
}

local byId: { [string]: TrackDef } = {}
for _, t in Tracks do
	byId[t.id] = t
end

local WORLDS = {
	{ name = "Windmill Vale", blurb = "Harvest hills and creaking sails", stars = 0, color = Color3.fromRGB(224, 172, 66) },
	{ name = "Kiln Canyon", blurb = "Brick chutes between smoking chimneys", stars = 12, color = Color3.fromRGB(206, 96, 64) },
	{ name = "Lantern Glacier", blurb = "Slippery ice under the northern lights", stars = 30, color = Color3.fromRGB(96, 136, 214) },
	{ name = "Stormglass Reef", blurb = "Glowing crystal on a violet coast", stars = 54, color = Color3.fromRGB(198, 100, 168) },
}

local function worldUnlocked(world: number, totalStars: number): boolean
	local w = WORLDS[world]
	return w ~= nil and totalStars >= w.stars
end

-- the course of the week is open to everybody, whatever world it is in
local function openTo(id: string, totalStars: number): boolean
	local t = byId[id]
	return t ~= nil and (worldUnlocked(t.world, totalStars) or workspace:GetAttribute("WeeklyCourse") == id)
end

return {
	openTo = openTo,
	list = Tracks,
	byId = byId,
	DEFAULT = "e1t1",
	WORLDS = WORLDS,
	worldUnlocked = worldUnlocked,
}
