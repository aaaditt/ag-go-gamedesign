--!strict
-- 12 tracks across 4 worlds. Each track: its route (Routes/<id>.lua, written with RouteKit),
-- a theme, and the rival who guards it. Worlds unlock with TOTAL STARS.

local RouteKit = require(script.Parent:WaitForChild("RouteKit"))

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
	clearTo: number, -- no haze nearer than this (studs). Keep `density` low as well: thick air that
	-- starts far out shows as a wall. The landmarks (Vistas) at 800 to 1,300 must read clearly
	blend: number, -- 0 melts what is far into the sky, 1 cuts it out sharply against it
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
	hook: string, -- the course in one line; 62 letters fit
	world: number,
	order: number,
	theme: Theme,
	rivalId: string,
	rivalCruise: number,
	timeLimit: number, -- Time Boom par
	route: RouteKit.Route,
}

local VALE: Theme = {
	roadColor = Color3.fromRGB(76, 83, 118),
	roadMaterial = Enum.Material.SmoothPlastic,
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
		density = 0.2,
		clearTo = 450,
		blend = 0.08,
		haze = 1.3,
		glare = 0.35,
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
	roadColor = Color3.fromRGB(32, 98, 112),
	roadMaterial = Enum.Material.SmoothPlastic,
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
		density = 0.19,
		clearTo = 450,
		blend = 0.08,
		haze = 1.2,
		glare = 0.3,
		airColor = Color3.fromRGB(255, 198, 150),
		airDecay = Color3.fromRGB(206, 150, 138),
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
	roadColor = Color3.fromRGB(84, 130, 196),
	roadMaterial = Enum.Material.SmoothPlastic,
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
		density = 0.21,
		clearTo = 450,
		blend = 0.08,
		haze = 1.3,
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
	roadColor = Color3.fromRGB(98, 78, 150),
	roadMaterial = Enum.Material.SmoothPlastic,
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
		density = 0.21,
		clearTo = 420,
		blend = 0.08,
		haze = 1.4,
		glare = 0.3,
		airColor = Color3.fromRGB(255, 178, 170),
		airDecay = Color3.fromRGB(136, 104, 160),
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

local function routeOf(id: string): RouteKit.Route
	return require(script.Parent:WaitForChild("Routes"):WaitForChild(id)) :: any
end

local Tracks: { TrackDef } = {
	-- ============ World 1: Windmill Vale ============
	{
		id = "e1t1", name = "First Spill", world = 1, order = 1, theme = VALE, rivalId = "odette", rivalCruise = 44, timeLimit = 68,
		hook = "Swirl down a grain funnel, then fly through a windmill!",
		route = routeOf("e1t1"),
	},
	{
		id = "e1t2", name = "Millrace Coil", world = 1, order = 2, theme = VALE, rivalId = "bram", rivalCruise = 45, timeLimit = 84,
		hook = "Flip down a waterfall, then loop three giant water wheels!",
		route = routeOf("e1t2"),
	},
	{
		id = "e1t3", name = "The Big Wheel", world = 1, order = 3, theme = VALE, rivalId = "junia", rivalCruise = 46, timeLimit = 99,
		hook = "Every ride at the fair is a road, even the giant wheel!",
		route = routeOf("e1t3"),
	},
	-- ============ World 2: Kiln Canyon ============
	{
		id = "e2t1", name = "Clay Chute", world = 2, order = 1, theme = KILN, rivalId = "corvin", rivalCruise = 48, timeLimit = 88,
		hook = "You are the clay! Get poured, spun, rolled and piped.",
		route = routeOf("e2t1"),
	},
	{
		id = "e2t2", name = "Chimney Stack", world = 2, order = 2, theme = KILN, rivalId = "sabela", rivalCruise = 49, timeLimit = 92,
		hook = "Fall down three chimneys, and get shot out of one!",
		route = routeOf("e2t2"),
	},
	{
		id = "e2t3", name = "Double Glaze", world = 2, order = 3, theme = KILN, rivalId = "dunstan", rivalCruise = 50, timeLimit = 101,
		hook = "Spin down two fiery kilns, then loop twice in a row!",
		route = routeOf("e2t3"),
	},
	-- ============ World 3: Lantern Glacier (icy, night) ============
	{
		id = "e3t1", name = "Lamplighter Lane", world = 3, order = 1, theme = LANTERN, rivalId = "ingrid", rivalCruise = 51, timeLimit = 92,
		hook = "Circle a giant lantern, flip over, then drive through it!",
		route = routeOf("e3t1"),
	},
	{
		id = "e3t2", name = "Icebreaker", world = 3, order = 2, theme = LANTERN, rivalId = "tobias", rivalCruise = 53, timeLimit = 99,
		hook = "Drive upside down under a ship, then get shot off another!",
		route = routeOf("e3t2"),
	},
	{
		id = "e3t3", name = "The Long Dark", world = 3, order = 3, theme = LANTERN, rivalId = "maren", rivalCruise = 54, timeLimit = 117,
		hook = "Drop into a dark ice canyon, then blast back into the sky!",
		route = routeOf("e3t3"),
	},
	-- ============ World 4: Stormglass Reef ============
	{
		id = "e4t1", name = "Tidepool Tumble", world = 4, order = 1, theme = REEF, rivalId = "calla", rivalCruise = 54, timeLimit = 97,
		hook = "Get swallowed by a giant fish and shot out of its blowhole!",
		route = routeOf("e4t1"),
	},
	{
		id = "e4t2", name = "Lightning Ladder", world = 4, order = 2, theme = REEF, rivalId = "ferro", rivalCruise = 55, timeLimit = 98,
		hook = "Be the lightning! Flip three times around a storm mast.",
		route = routeOf("e4t2"),
	},
	{
		id = "e4t3", name = "Founders' Fall", world = 4, order = 3, theme = REEF, rivalId = "wren", rivalCruise = 57, timeLimit = 114,
		hook = "Wind round a giant clock, fly through it, then fall and fall!",
		route = routeOf("e4t3"),
	},
}

local byId: { [string]: TrackDef } = {}
for _, t in Tracks do
	byId[t.id] = t
end

local WORLDS = {
	{ name = "Windmill Vale", blurb = "Grain chutes, water wheels and a fair", stars = 0, color = Color3.fromRGB(224, 172, 66) },
	{ name = "Kiln Canyon", blurb = "Down chimneys and round hot kilns", stars = 12, color = Color3.fromRGB(206, 96, 64) },
	{ name = "Lantern Glacier", blurb = "Slippery ice, frozen ships, dark caves", stars = 30, color = Color3.fromRGB(96, 136, 214) },
	{ name = "Stormglass Reef", blurb = "A giant fish, a storm, floating islands", stars = 54, color = Color3.fromRGB(198, 100, 168) },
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
