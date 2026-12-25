--!strict
-- The Works League: one rival inventor per track. Beat them in their Showdown
-- (twice) and you win their paint for your own rig, and their hat to wear with it.

local HttpService = game:GetService("HttpService")

local DriverModel = require(script.Parent:WaitForChild("DriverModel"))

export type RivalDef = {
	id: string,
	name: string,
	title: string,
	paintName: string,
	color: Color3,
	finish: string, -- of the mask they wear (Masks.OF_RIVAL): two who share a mask differ in it
	look: DriverModel.Style,
	rig: { [string]: string }, -- the rig they are known for
	duel: { start: string, close: string, final: string }, -- said to you on their own course
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local function rig(frame: string, engine: string, wheels: string, nose: string, wing: string, block: string): { [string]: string }
	return { frame = frame, engine = engine, wheels = wheels, nose = nose, wing = wing, block = block }
end

local list: { RivalDef } = {
	{
		id = "odette", name = "Odette Farrow", title = "Mill keeper", paintName = "Harvest Gold", color = rgb(236, 178, 58), finish = "brass",
		look = { skin = rgb(240, 200, 166), coat = rgb(96, 122, 142), accent = rgb(200, 72, 58), hat = "straw", hatColor = rgb(232, 200, 126), face = "bare", hair = "braid", hairColor = rgb(168, 78, 42), neck = "scarf" },
		duel = { start = "Try to keep up, dear!", close = "Room for one more?", final = "Last one home does dishes!" },
		rig = rig("crate", "windup", "spools", "bare", "plank", "sandbag"),
	},
	{
		id = "bram", name = "Bram Tuck", title = "Beekeeper", paintName = "Clover", color = rgb(92, 168, 92), finish = "brass",
		look = { skin = rgb(226, 178, 142), coat = rgb(238, 232, 212), accent = rgb(240, 180, 60), hat = "bees", hatColor = rgb(226, 206, 156), face = "bare", hair = "none", hairColor = rgb(126, 78, 46), beard = "full", neck = "collar", bulk = 1.15 },
		duel = { start = "My hill, my rules!", close = "Buzz! Right here!", final = "Honey's for winners!" },
		rig = rig("beetle", "kettle", "slicks", "cone", "kite", "cork"),
	},
	{
		id = "junia", name = "Junia Peel", title = "Clockmaker", paintName = "Plum", color = rgb(126, 72, 148), finish = "copper",
		look = { skin = rgb(128, 84, 58), coat = rgb(74, 44, 88), accent = rgb(230, 180, 82), hat = "bowler", hatColor = rgb(58, 40, 66), face = "monocle", hair = "bun", hairColor = rgb(38, 28, 30), neck = "ruff" },
		duel = { start = "Tick tock!", close = "Your time's up!", final = "The final minute!" },
		rig = rig("teacup", "windup", "casters", "lamp", "hoop", "gyro"),
	},
	{
		id = "corvin", name = "Corvin Ashe", title = "Potter", paintName = "Terracotta", color = rgb(204, 98, 62), finish = "copper",
		look = { skin = rgb(182, 126, 88), coat = rgb(206, 186, 154), accent = rgb(84, 140, 140), hat = "kerchief", hatColor = rgb(188, 82, 50), face = "bare", hair = "short", hairColor = rgb(70, 48, 40), beard = "tash", neck = "scarf" },
		duel = { start = "Let's see what you're made of!", close = "Knock knock!", final = "Now for the glaze!" },
		rig = rig("bathtub", "kettle", "spools", "plough", "hoop", "anvil"),
	},
	{
		id = "sabela", name = "Sabela Roke", title = "Rope walker", paintName = "Turquoise", color = rgb(52, 178, 176), finish = "brass",
		look = { skin = rgb(204, 148, 108), coat = rgb(206, 62, 78), accent = rgb(250, 206, 96), hat = "none", hatColor = rgb(206, 62, 78), face = "bare", hair = "topknot", hairColor = rgb(40, 30, 36), neck = "scarf", bulk = 0.88 },
		duel = { start = "Don't look down!", close = "Shall we dance?", final = "No net now!" },
		rig = rig("canoe", "twin", "wire", "cone", "kite", "cork"),
	},
	{
		id = "dunstan", name = "Dunstan Vole", title = "Quarry boss", paintName = "Iron", color = rgb(98, 104, 116), finish = "obsidian",
		look = { skin = rgb(230, 184, 152), coat = rgb(112, 74, 48), accent = rgb(196, 104, 50), hat = "hard", hatColor = rgb(240, 176, 52), face = "bare", hair = "short", hairColor = rgb(44, 40, 44), beard = "long", neck = "collar", bulk = 1.3 },
		duel = { start = "Out of my quarry!", close = "Shift, pebble!", final = "I never lose here!" },
		rig = rig("bathtub", "twin", "tractor", "plough", "fins", "anvil"),
	},
	{
		id = "ingrid", name = "Ingrid Lune", title = "Lamplighter", paintName = "Lantern", color = rgb(255, 142, 74), finish = "brass",
		look = { skin = rgb(248, 214, 188), coat = rgb(52, 62, 92), accent = rgb(255, 168, 78), hat = "lantern", hatColor = rgb(44, 48, 68), face = "bare", hair = "long", hairColor = rgb(236, 206, 132), neck = "scarf" },
		duel = { start = "Chase the light!", close = "Peekaboo!", final = "Lights at the end!" },
		rig = rig("bed", "coil", "wire", "lamp", "hoop", "battery"),
	},
	{
		id = "tobias", name = "Tobias Rime", title = "Ice cutter", paintName = "Pale Ice", color = rgb(184, 222, 240), finish = "frost",
		look = { skin = rgb(236, 190, 168), coat = rgb(58, 104, 148), accent = rgb(246, 246, 250), hat = "woolly", hatColor = rgb(190, 60, 62), face = "goggles", hair = "short", hairColor = rgb(236, 238, 242), beard = "full", neck = "collar", bulk = 1.18 },
		duel = { start = "Hope you like the cold!", close = "Ice to see you!", final = "Don't slip now!" },
		rig = rig("canoe", "kettle", "tractor", "plough", "plank", "anvil"),
	},
	{
		id = "maren", name = "Maren Holt", title = "Astronomer", paintName = "Midnight", color = rgb(46, 58, 118), finish = "ivory",
		look = { skin = rgb(98, 64, 48), coat = rgb(38, 44, 92), accent = rgb(255, 226, 140), hat = "stargazer", hatColor = rgb(52, 60, 128), face = "glasses", hair = "long", hairColor = rgb(208, 210, 222), neck = "ruff" },
		duel = { start = "The stars favour me!", close = "We're aligned!", final = "It is written!" },
		rig = rig("piano", "turbine", "wire", "lamp", "biplane", "gyro"),
	},
	{
		id = "calla", name = "Calla Wick", title = "Glassblower", paintName = "Rose Glass", color = rgb(236, 118, 158), finish = "rosegold",
		look = { skin = rgb(150, 100, 70), coat = rgb(126, 80, 52), accent = rgb(120, 214, 208), hat = "none", hatColor = rgb(126, 80, 52), face = "goggles", hair = "puffs", hairColor = rgb(214, 84, 134), neck = "scarf" },
		duel = { start = "Careful, I'm sharp!", close = "Feel the heat?", final = "One clean break!" },
		rig = rig("teacup", "turbine", "slicks", "splitter", "fins", "battery"),
	},
	{
		id = "ferro", name = "Ferro Quill", title = "Storm chaser", paintName = "Voltage", color = rgb(198, 236, 74), finish = "cobalt",
		look = { skin = rgb(216, 164, 126), coat = rgb(58, 76, 84), accent = rgb(126, 100, 226), hat = "storm", hatColor = rgb(244, 196, 58), face = "goggles", hair = "short", hairColor = rgb(94, 60, 44), beard = "tash", neck = "scarf" },
		duel = { start = "Catch the lightning!", close = "Zap! Got you!", final = "Here comes the thunder!" },
		rig = rig("needle", "coil", "wire", "splitter", "fins", "battery"),
	},
	{
		id = "wren", name = "The Foundress", title = "League champion", paintName = "Founders' White", color = rgb(246, 240, 226), finish = "founders",
		look = { skin = rgb(224, 176, 144), coat = rgb(150, 38, 52), accent = rgb(255, 214, 120), hat = "crown", hatColor = rgb(240, 186, 74), face = "monocle", hair = "bun", hairColor = rgb(240, 240, 244), neck = "ruff" },
		duel = { start = "Show me why you're here.", close = "Better.", final = "Only one of us wins." },
		rig = rig("piano", "turbine", "slicks", "lamp", "biplane", "gyro"),
	},
}

local byId: { [string]: RivalDef } = {}
local byName: { [string]: RivalDef } = {}
for _, r in list do
	byId[r.id] = r
	byName[r.name] = r
end

-- paints everyone starts with
local STARTER_PAINTS = {
	{ id = "coral", name = "Workshop Coral", color = Color3.fromRGB(240, 98, 72) },
	{ id = "teal", name = "Boiler Teal", color = Color3.fromRGB(38, 142, 136) },
	{ id = "cream", name = "Primer Cream", color = Color3.fromRGB(238, 218, 180) },
}

-- Prizes: for coming back on so many days, or for medals. Each leaves a ribbon of light
-- behind the rig, in two colours, which everyone in the race can see. A day's paint also
-- brings a horn (GameConfig.horns) or a pose (VictoryPoses), called `extra` in words.
-- `duo`: group races finished with the same friend.
export type PrizePaint = {
	id: string,
	name: string,
	color: Color3,
	days: number?,
	medals: number?,
	duo: number?,
	pack: string?, -- comes with that pass from the shop
	ribbon: { Color3 },
	horn: string?,
	pose: string?,
	extra: string?,
}
local DUO_RACES = 3
local PRIZE_PAINTS: { PrizePaint } = {
	{ id = "sherbet", horn = "toot", extra = "Double Toot horn", name = "Sherbet", days = 2, color = rgb(255, 150, 176), ribbon = { rgb(255, 214, 120), rgb(255, 110, 160) } },
	{ id = "mint", pose = "salute", extra = "Salute victory pose", name = "Mint Fizz", days = 3, color = rgb(150, 230, 190), ribbon = { rgb(240, 255, 200), rgb(70, 220, 160) } },
	{ id = "firefly", horn = "bell", extra = "Night Bell horn", name = "Firefly", days = 4, color = rgb(66, 78, 52), ribbon = { rgb(255, 250, 120), rgb(120, 255, 90) } },
	{ id = "comet", pose = "banjo", extra = "Air Banjo victory pose", name = "Comet", days = 5, color = rgb(74, 92, 214), ribbon = { rgb(150, 250, 255), rgb(120, 90, 255) } },
	{ id = "blossom", horn = "kazoo", extra = "Kazoo horn", name = "Blossom", days = 6, color = rgb(250, 206, 222), ribbon = { rgb(255, 240, 246), rgb(255, 130, 180) } },
	{ id = "borealis", pose = "star", extra = "Sky Point victory pose", name = "Borealis", days = 7, color = rgb(34, 72, 92), ribbon = { rgb(110, 255, 190), rgb(180, 90, 240) } },
	{ id = "ember", horn = "whistle", extra = "Steam Whistle horn", name = "Ember", days = 10, color = rgb(150, 34, 40), ribbon = { rgb(255, 210, 90), rgb(255, 60, 30) } },
	{ id = "royal", pose = "flex", extra = "Champion victory pose", name = "Royal", days = 14, color = rgb(88, 36, 124), ribbon = { rgb(255, 214, 110), rgb(190, 90, 255) } },
	{ id = "eclipse", horn = "conch", extra = "Conch horn", name = "Eclipse", days = 30, color = rgb(26, 24, 34), ribbon = { rgb(255, 250, 230), rgb(255, 120, 40) } },
	{ id = "bronzeleaf", name = "Bronze Leaf", medals = 15, color = rgb(176, 112, 64), ribbon = { rgb(255, 190, 120), rgb(190, 96, 50) } },
	{ id = "goldleaf", name = "Gold Leaf", medals = 60, color = rgb(244, 196, 70), ribbon = { rgb(255, 244, 180), rgb(255, 176, 40) } },
	{ id = "copperline", name = "Copperline", pack = "starter", color = rgb(196, 104, 62), ribbon = { rgb(255, 206, 150), rgb(236, 110, 60) } },
	{ id = "duo", name = "Duo", duo = DUO_RACES, color = rgb(64, 156, 214), ribbon = { rgb(255, 236, 120), rgb(70, 200, 255) } },
}
local prizeById: { [string]: PrizePaint } = {}
for _, p in PRIZE_PAINTS do
	prizeById[p.id] = p
end
local function prizeWon(p: PrizePaint, days: number, medals: number, duo: number): boolean
	return (p.days ~= nil and days >= p.days) or (p.medals ~= nil and medals >= p.medals) or (p.duo ~= nil and duo >= p.duo)
end
-- the prize paint on a player's rig now, if it is one: their horn and pose come from it
local function prizeOf(player: Player): PrizePaint?
	local ok, id = pcall(function()
		local cards = HttpService:JSONDecode(player:GetAttribute("CardsJson") :: string)
		return cards[(player:GetAttribute("ActiveCard") :: number?) or 1].paint
	end)
	return ok and prizeById[id] or nil
end
-- what the next day you play brings, in words; `days` have been played so far
local function tomorrow(days: number): string
	for _, p in PRIZE_PAINTS do
		local left = (p.days or 0) - days
		if left == 1 then
			return ("Tomorrow: %s paint and the %s. Miss a day and it waits for you."):format(p.name, p.extra or "")
		elseif left > 1 then
			return ("Tomorrow: more coins. %s paint and the %s after %d more days of play."):format(p.name, p.extra or "", left)
		end
	end
	return "Tomorrow: three new jobs and more coins."
end

local function paintColor(id: string?): Color3
	for _, p in STARTER_PAINTS do
		if p.id == id then
			return p.color
		end
	end
	local prize = id and prizeById[id]
	if prize then
		return prize.color
	end
	local r = id and byId[id]
	return r and r.color or STARTER_PAINTS[1].color
end

return { PRIZE_PAINTS = PRIZE_PAINTS, prizeById = prizeById, prizeWon = prizeWon, prizeOf = prizeOf, tomorrow = tomorrow, DUO_RACES = DUO_RACES, list = list, byId = byId, byName = byName, STARTER_PAINTS = STARTER_PAINTS, DEFAULT_PAINT = "coral", paintColor = paintColor }
