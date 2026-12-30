--!strict
-- Rig part catalog + stat maths. Six slots, any part goes with any other part.
--
-- Design rule: past the starter set, every part gives something up. Upgrading a
-- part grows its STRENGTHS only; its weaknesses stay fixed. So there is no single
-- best rig, only rigs that suit a course and a driver.
-- What a level does besides these numbers, slot by slot, is in Knacks.lua.
--
-- SHOWPIECES (5,000 coins and up) are paid for in looks: their strengths add up to no more,
-- and they are rated no higher, than the best ordinary parts of the same slot.

export type StatName = "topSpeed" | "accel" | "handling" | "drift" | "air" | "tough"
export type Part = {
	id: string,
	slot: string,
	name: string,
	blurb: string,
	cost: number, -- 0 = starter
	rating: number,
	color: Color3,
	mods: { [string]: number }, -- +0.10 = +10 %
	showpiece: boolean?, -- dear because of how it looks, not what it does
}

local STATS = { "topSpeed", "accel", "handling", "drift", "air", "tough" }
local STAT_LABELS: { [string]: string } = {
	topSpeed = "Top speed",
	accel = "Pull",
	handling = "Steering",
	drift = "Skid charge",
	air = "Air time",
	tough = "Toughness",
}

local SLOTS = { "frame", "engine", "wheels", "nose", "wing", "block" }
local SLOT_LABELS: { [string]: string } = {
	frame = "Frame",
	engine = "Engine",
	wheels = "Wheels",
	nose = "Nose",
	wing = "Wing",
	block = "Block",
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local list: { Part } = {
	-- FRAME: the body shape
	{ id = "crate", slot = "frame", name = "Packing Crate", blurb = "Four planks and a dream. Upgrades add skid charge.", cost = 0, rating = 16, color = rgb(170, 126, 78), mods = {} },
	{ id = "bathtub", slot = "frame", name = "Cast-Iron Tub", blurb = "Hard to stop. Hard to start.", cost = 500, rating = 24, color = rgb(226, 230, 232), mods = { tough = 0.22, topSpeed = 0.05, accel = -0.08 } },
	{ id = "canoe", slot = "frame", name = "Split Canoe", blurb = "Long, light and floaty.", cost = 750, rating = 27, color = rgb(150, 92, 52), mods = { air = 0.2, topSpeed = 0.05, tough = -0.1 } },
	{ id = "needle", slot = "frame", name = "Needle Shell", blurb = "Slips through the wind. Hates corners.", cost = 1400, rating = 34, color = rgb(214, 64, 58), mods = { topSpeed = 0.15, handling = -0.07, tough = -0.08 } },
	{ id = "beetle", slot = "frame", name = "Beetle Pod", blurb = "Round, low and very willing to turn.", cost = 1600, rating = 35, color = rgb(58, 150, 120), mods = { handling = 0.14, drift = 0.1, topSpeed = -0.04 } },
	{ id = "teacup", slot = "frame", name = "Runaway Teacup", blurb = "Spins like the fairground it came from.", cost = 1100, rating = 31, color = rgb(250, 240, 222), mods = { drift = 0.2, handling = 0.05, topSpeed = -0.05 } },
	{ id = "bed", slot = "frame", name = "Four-Poster", blurb = "The canopy catches the wind. You catch some sleep.", cost = 1900, rating = 37, color = rgb(120, 74, 48), mods = { air = 0.18, tough = 0.12, handling = -0.05 } },
	{ id = "piano", slot = "frame", name = "Grand Piano", blurb = "Heavy, loud and going downhill in C major.", cost = 2200, rating = 39, color = rgb(92, 58, 40), mods = { topSpeed = 0.14, tough = 0.16, accel = -0.1 } },
	{ id = "whale", slot = "frame", name = "Brass Whale", blurb = "Lifts its tail and blows when it gets going.", cost = 15000, rating = 38, color = rgb(214, 160, 66), mods = { tough = 0.17, air = 0.11, accel = -0.07 }, showpiece = true },
	-- ENGINE: pull vs top end
	{ id = "windup", slot = "engine", name = "Wind-Up Spring", blurb = "Give the key a few turns. Upgrades add pull.", cost = 0, rating = 16, color = rgb(186, 160, 96), mods = {} },
	{ id = "kettle", slot = "engine", name = "Kettle Boiler", blurb = "Whistles when it's happy. Great pull.", cost = 450, rating = 24, color = rgb(196, 108, 62), mods = { accel = 0.18, topSpeed = -0.03 } },
	{ id = "twin", slot = "engine", name = "Twin Piston", blurb = "An honest all-rounder.", cost = 900, rating = 29, color = rgb(120, 126, 138), mods = { accel = 0.08, topSpeed = 0.07, air = -0.05 } },
	{ id = "turbine", slot = "engine", name = "Jar Turbine", blurb = "Slow to spool, then it never stops.", cost = 1500, rating = 36, color = rgb(92, 180, 206), mods = { topSpeed = 0.18, accel = -0.1 } },
	{ id = "coil", slot = "engine", name = "Storm Coil", blurb = "Instant snap. Rattles the bolts loose.", cost = 1800, rating = 37, color = rgb(150, 110, 236), mods = { accel = 0.24, drift = 0.08, tough = -0.14 } },
	{ id = "cuckoo", slot = "engine", name = "Cuckoo Clock", blurb = "The faster you go, the more often it is lunchtime.", cost = 10000, rating = 35, color = rgb(134, 84, 48), mods = { accel = 0.14, handling = 0.07, topSpeed = -0.04 }, showpiece = true },
	-- WHEELS: grip vs skid
	{ id = "spools", slot = "wheels", name = "Cable Spools", blurb = "They were round enough. Upgrades add steering.", cost = 0, rating = 16, color = rgb(158, 116, 70), mods = {} },
	{ id = "slicks", slot = "wheels", name = "Soft Slicks", blurb = "Sticky rubber for tidy lines.", cost = 400, rating = 24, color = rgb(232, 88, 70), mods = { handling = 0.14, drift = -0.06 } },
	{ id = "casters", slot = "wheels", name = "Trolley Casters", blurb = "They'd rather go sideways.", cost = 700, rating = 27, color = rgb(196, 200, 208), mods = { drift = 0.24, handling = -0.05 } },
	{ id = "tractor", slot = "wheels", name = "Tractor Lugs", blurb = "Rolls over trouble.", cost = 1000, rating = 31, color = rgb(238, 176, 48), mods = { tough = 0.2, accel = 0.06, topSpeed = -0.05 } },
	{ id = "wire", slot = "wheels", name = "Wire Racers", blurb = "Thin, fast and fragile.", cost = 1500, rating = 34, color = rgb(80, 196, 190), mods = { topSpeed = 0.1, handling = 0.06, tough = -0.12 } },
	{ id = "lantern", slot = "wheels", name = "Lantern Wheels", blurb = "Four caged lanterns. Mind the paper.", cost = 6500, rating = 33, color = rgb(255, 172, 66), mods = { drift = 0.12, handling = 0.08, tough = -0.06 }, showpiece = true },
	-- NOSE: front aero
	{ id = "bare", slot = "nose", name = "Bare Board", blurb = "Flat. Honest. Draughty. Upgrades add top speed.", cost = 0, rating = 16, color = rgb(150, 116, 76), mods = {} },
	{ id = "cone", slot = "nose", name = "Paper Cone", blurb = "Cheap way to cheat the wind.", cost = 350, rating = 23, color = rgb(246, 226, 180), mods = { topSpeed = 0.06, tough = -0.04 } },
	{ id = "plough", slot = "nose", name = "Snow Plough", blurb = "Shrugs off stalls and shoves.", cost = 600, rating = 26, color = rgb(238, 168, 44), mods = { tough = 0.18, topSpeed = -0.03 } },
	{ id = "splitter", slot = "nose", name = "Low Splitter", blurb = "Pins the front wheels down.", cost = 950, rating = 30, color = rgb(56, 62, 76), mods = { handling = 0.12, air = -0.08 } },
	{ id = "lamp", slot = "nose", name = "Lighthouse Lens", blurb = "Smooth glass, smoother air.", cost = 1300, rating = 33, color = rgb(255, 226, 130), mods = { topSpeed = 0.07, drift = 0.07, accel = -0.04 } },
	{ id = "gramophone", slot = "nose", name = "Gramophone", blurb = "Plays to the whole hill. Shoves the wind about.", cost = 7500, rating = 32, color = rgb(224, 166, 62), mods = { drift = 0.09, tough = 0.06, topSpeed = -0.04 }, showpiece = true },
	-- WING: rear aero
	{ id = "hoop", slot = "wing", name = "Roll Hoop", blurb = "It's there if you need it. Upgrades add air time.", cost = 0, rating = 16, color = rgb(160, 164, 172), mods = {} },
	{ id = "plank", slot = "wing", name = "Plank Spoiler", blurb = "Presses the back end into the road.", cost = 400, rating = 24, color = rgb(172, 118, 66), mods = { handling = 0.09, topSpeed = -0.02 } },
	{ id = "kite", slot = "wing", name = "Box Kite", blurb = "Hang in the air like you mean it.", cost = 700, rating = 27, color = rgb(238, 96, 84), mods = { air = 0.28, handling = -0.04 } },
	{ id = "fins", slot = "wing", name = "Twin Fins", blurb = "Holds a slide steady while it charges.", cost = 1000, rating = 30, color = rgb(70, 110, 190), mods = { drift = 0.18, topSpeed = 0.03, air = -0.05 } },
	{ id = "biplane", slot = "wing", name = "Biplane Stack", blurb = "Two wings. Twice the opinion.", cost = 1500, rating = 34, color = rgb(206, 60, 72), mods = { air = 0.16, handling = 0.1, topSpeed = -0.05 } },
	{ id = "stainedglass", slot = "wing", name = "Stained-Glass Wings", blurb = "Folded when you park. The wind opens them.", cost = 12000, rating = 34, color = rgb(28, 104, 214), mods = { air = 0.19, drift = 0.06, tough = -0.06 }, showpiece = true },
	-- BLOCK: what you bolt on for weight
	{ id = "sandbag", slot = "block", name = "Sandbag", blurb = "Sits there. Does its job. Upgrades add toughness.", cost = 0, rating = 16, color = rgb(206, 186, 140), mods = {} },
	{ id = "anvil", slot = "block", name = "Anvil", blurb = "Gravity's best friend.", cost = 500, rating = 25, color = rgb(74, 78, 90), mods = { topSpeed = 0.1, tough = 0.08, accel = -0.08, air = -0.08 } },
	{ id = "cork", slot = "block", name = "Cork Crate", blurb = "Weighs nothing. Bounces off things.", cost = 600, rating = 26, color = rgb(210, 160, 104), mods = { accel = 0.12, air = 0.1, tough = -0.08 } },
	{ id = "gyro", slot = "block", name = "Gyro Drum", blurb = "Keeps you pointing the right way.", cost = 1100, rating = 31, color = rgb(230, 180, 70), mods = { handling = 0.1, air = 0.08, accel = -0.05 } },
	{ id = "battery", slot = "block", name = "Pickle Battery", blurb = "Feeds the skid charge. Smells odd.", cost = 1300, rating = 33, color = rgb(120, 190, 84), mods = { drift = 0.2, accel = 0.06, topSpeed = -0.04 } },
	{ id = "snowglobe", slot = "block", name = "Snow Globe", blurb = "A small town where it never stops snowing.", cost = 5000, rating = 31, color = rgb(190, 228, 244), mods = { air = 0.1, handling = 0.08, tough = -0.06 }, showpiece = true },
	{ id = "organ", slot = "block", name = "Pipe Organ", blurb = "Nine pipes and one very long note.", cost = 9000, rating = 33, color = rgb(108, 62, 44), mods = { tough = 0.12, topSpeed = 0.06, air = -0.06 }, showpiece = true },
}

local byId: { [string]: Part } = {}
local bySlot: { [string]: { Part } } = {}
for _, slot in SLOTS do
	bySlot[slot] = {}
end
for _, p in list do
	byId[p.id] = p
	table.insert(bySlot[p.slot], p)
end

local DEFAULT_LOADOUT: { [string]: string } =
	{ frame = "crate", engine = "windup", wheels = "spools", nose = "bare", wing = "hoop", block = "sandbag" }
local MAX_LEVEL = 5
local LEVEL_MOD_BONUS = 0.2 -- each level past 1 adds this share to a part's strengths
local LEVEL_FLAT = 0.006 -- and this much of every stat
-- What a part is best at grows at least this much a level: a fifth of a small strength was too
-- little to feel, and an upgraded starter part used to overtake the one you paid for.
local LEVEL_GROWTH = 0.045
-- a starter part has no strengths to grow, so each level gives it one
local STARTER_STAT: { [string]: string } =
	{ crate = "drift", windup = "accel", spools = "handling", bare = "topSpeed", hoop = "air", sandbag = "tough" }
local LEVEL_RATING = 0.35

-- How far a stat goes: it counts in full up to `full`, and from there it creeps towards `most`.
-- There used to be a wall at 1.7. A rig built for speed hit it with its first upgrades, and the
-- rest of them did nothing.
local REACH: { [string]: { full: number, most: number } } = {
	topSpeed = { full = 1.63, most = 1.78 }, -- RaceState.MAX_AVERAGE_SPEED: see tools/test_upgrades.py
	handling = { full = 1.63, most = 1.78 },
	accel = { full = 1.7, most = 2.1 },
	drift = { full = 1.7, most = 1.9 },
	air = { full = 1.7, most = 1.9 },
	tough = { full = 1.7, most = 2.1 },
}
local LEAST = 0.7
local function within(s: string, x: number): number
	local reach = REACH[s]
	if x <= reach.full then
		return math.max(x, LEAST)
	end
	local room = reach.most - reach.full
	return reach.full + room * (1 - math.exp(-(x - reach.full) / room))
end

local mainOf: { [string]: string } = {} -- the stat each part is best at
for _, p in list do
	local best = 0
	for _, s in STATS do
		if (p.mods[s] or 0) > best then
			mainOf[p.id], best = s, p.mods[s]
		end
	end
	mainOf[p.id] = mainOf[p.id] or STARTER_STAT[p.id]
end

-- a showpiece is upgraded at the price of the dearest ordinary part, not of its looks
local UPGRADE_CAP = 2200

local function upgradeCost(part: Part, level: number): number
	return math.floor((150 + math.min(part.cost, UPGRADE_CAP) * 0.25) * level)
end

export type Stats = {
	topSpeed: number,
	accel: number,
	handling: number,
	drift: number,
	air: number,
	tough: number,
	rating: number,
}

local function computeStats(loadout: { [string]: string }, levels: { [string]: number }): Stats
	local out: { [string]: number } = { rating = 0 }
	for _, s in STATS do
		out[s] = 1
	end
	for _, slot in SLOTS do
		local part = byId[loadout[slot] or ""] or byId[DEFAULT_LOADOUT[slot]]
		local level = math.clamp(levels[part.id] or 1, 1, MAX_LEVEL)
		for _, s in STATS do
			local m = part.mods[s] or 0
			local grow = math.max(m, 0) * LEVEL_MOD_BONUS
			if mainOf[part.id] == s then
				grow = math.max(grow, LEVEL_GROWTH)
			end
			out[s] += m + (level - 1) * (grow + LEVEL_FLAT)
		end
		out.rating += part.rating * (1 + (level - 1) * LEVEL_RATING)
	end
	for _, s in STATS do
		out[s] = within(s, out[s])
	end
	out.rating = math.floor(out.rating + 0.5)
	return (out :: any) :: Stats
end

-- a safe loadout from anything (old saves, bad data): unknown or misplaced parts
-- fall back to the starter for that slot
local function sanitize(raw: any): { [string]: string }
	local out = table.clone(DEFAULT_LOADOUT)
	if type(raw) == "table" then
		for _, slot in SLOTS do
			local part = byId[raw[slot]]
			if part and part.slot == slot then
				out[slot] = part.id
			end
		end
	end
	return out
end

return {
	list = list,
	byId = byId,
	bySlot = bySlot,
	STATS = STATS,
	STAT_LABELS = STAT_LABELS,
	SLOTS = SLOTS,
	SLOT_LABELS = SLOT_LABELS,
	DEFAULT_LOADOUT = DEFAULT_LOADOUT,
	MAX_LEVEL = MAX_LEVEL,
	mainOf = mainOf,
	CARD_COUNT = 3,
	upgradeCost = upgradeCost,
	computeStats = computeStats,
	sanitize = sanitize,
}
