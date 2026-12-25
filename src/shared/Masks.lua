--!strict
-- Masks: who a racer is. One ability each, paid for with Nerve, which good driving fills
-- (docs/19). A mask only ever moves its own wearer. Owned masks are worked out from what the
-- save already holds (rank, stars, days, rivals beaten), so nothing about ownership is saved.

export type Move = {
	kind: string, -- dash, hop, float, charge, grip, boil, pull, twin
	seconds: number,
	cap: number?, -- top speed for a starter rig; KartController scales it
	up: number?, -- studs a second, upwards
	fall: number?, -- fastest fall while floating
	steer: number?, -- times the usual steering
	skid: number?, -- times the usual skid charge
	idleCap: number?, -- pull: with nobody in reach
	longer: number?, -- charge: seconds each burst stack adds
	longest: number?, -- charge: at most this much added in all
	again: number?, -- twin: seconds in which the second dash may be used
}
export type MaskDef = {
	id: string,
	name: string,
	ability: string,
	blurb: string,
	passive: string?,
	color: Color3, -- its glow
	base: Color3, -- its leather, wood or lacquer
	rank: number?, -- unlocked by any one of these five
	finishes: number?, -- events finished
	days: number?, -- days played, in a row or not
	stars: number?,
	rival: string?,
	move: Move,
	start: number?, -- Nerve at the launch, if not NERVE.start
	trick: number?, -- Nerve a trick, if not NERVE.trick
	skid1: number?, -- Nerve for a stage 1 skid, if not NERVE.skid[1]
	glide: number?, -- times the usual glide fall speed
}
export type Finish = {
	id: string,
	name: string,
	color: Color3,
	free: boolean?,
	coins: number?,
	rank: number?,
	days: number?,
	pack: string?, -- "starter" or "vip": comes with that pass
}

local rgb = Color3.fromRGB
local Masks = {}

Masks.NERVE = {
	full = 100,
	start = 50,
	perSecond = 0.8,
	skid = { 7, 13, 20 },
	trick = 10,
	trickMost = 3, -- tricks counted in one flight
	air = 10,
	airTime = 1.3,
	nearMiss = 8,
	nearMissGap = 1,
	loopPerfect = 15,
	loopDone = 5,
}
Masks.FIRST_USE = 5 -- seconds after the launch
Masks.COOLDOWN = 10 -- seconds between uses
Masks.SERVER_SLACK = 1 -- the server allows both this much earlier: messages do not arrive evenly
Masks.RISES = { 1, 0.74, 0.52 } -- a hop or float with no room to land goes lower, and so shorter, before it becomes a dash
Masks.INSTEAD = { kind = "dash", seconds = 1, cap = 100 } :: Move -- a hop or float in a loop or pipe
Masks.AIR_HOP = 40 -- a hop that starts in the air

Masks.list = {
	{
		id = "bullfrog", name = "Bullfrog", ability = "Big Hop", blurb = "Jump right over trouble. Room for a trick, too!",
		passive = "Tricks give more Nerve.",
		color = rgb(140, 232, 110), base = rgb(56, 104, 66), rank = 3, finishes = 3, trick = 13,
		move = { kind = "hop", seconds = 1.6, cap = 100, up = 66 },
	},
	{
		id = "hare", name = "The Hare", ability = "Dash", blurb = "A burst of speed, anywhere.",
		passive = "Starts each race with a little more Nerve.",
		color = rgb(255, 196, 84), base = rgb(146, 92, 58), stars = 12, start = 60,
		move = { kind = "dash", seconds = 1.7, cap = 116 },
	},
	{
		id = "thistle", name = "Thistledown", ability = "Float", blurb = "Lift off and drift across the corner.",
		passive = "Glides a little longer.",
		color = rgb(214, 170, 255), base = rgb(96, 74, 122), days = 2, rank = 20, glide = 0.85,
		move = { kind = "float", seconds = 3, cap = 96, up = 46, fall = 9 },
	},
	{
		id = "ram", name = "Old Ram", ability = "Charge", blurb = "Burst through stacks. Each one keeps you charging!",
		color = rgb(255, 122, 84), base = rgb(88, 66, 58), rank = 12,
		move = { kind = "charge", seconds = 3.5, cap = 102, longer = 0.4, longest = 2 },
	},
	{
		id = "gecko", name = "Gecko", ability = "Grip", blurb = "Sharp turns, even on ice and walls.",
		color = rgb(96, 236, 200), base = rgb(38, 94, 100), stars = 30,
		move = { kind = "grip", seconds = 5, steer = 1.3 },
	},
	{
		id = "kettle", name = "Steam Kettle", ability = "Full Boil", blurb = "Skids charge twice as fast.",
		passive = "Small skids give more Nerve.",
		color = rgb(255, 236, 200), base = rgb(172, 88, 48), days = 7, rank = 28, skid1 = 10,
		move = { kind = "boil", seconds = 6, skid = 2 },
	},
	{
		id = "lodestone", name = "Lodestone", ability = "Pull", blurb = "Drawn along behind the racer ahead.",
		color = rgb(110, 176, 255), base = rgb(58, 62, 84), rival = "dunstan",
		move = { kind = "pull", seconds = 4, cap = 112, idleCap = 98 },
	},
	{
		id = "twin", name = "Twin Spark", ability = "Two Dashes", blurb = "Dash, then dash again when you choose.",
		color = rgb(255, 244, 150), base = rgb(120, 34, 52), rival = "wren",
		move = { kind = "twin", seconds = 1.1, cap = 106, again = 6 },
	},
} :: { MaskDef }

Masks.byId = {} :: { [string]: MaskDef }
for _, m in Masks.list do
	Masks.byId[m.id] = m
end

-- what each rival wears
Masks.OF_RIVAL = {
	odette = "bullfrog", bram = "hare", junia = "kettle",
	corvin = "ram", sabela = "gecko", dunstan = "lodestone",
	ingrid = "thistle", tobias = "ram", maren = "gecko",
	calla = "thistle", ferro = "hare", wren = "twin",
} :: { [string]: string }

Masks.FINISHES = {
	{ id = "plain", name = "Tin", color = rgb(186, 192, 198), free = true },
	{ id = "brass", name = "Brass", color = rgb(226, 172, 78), rank = 10 },
	{ id = "obsidian", name = "Obsidian", color = rgb(40, 36, 52), rank = 30 },
	{ id = "founders", name = "Founders' Gold", color = rgb(255, 214, 96), rank = 50 },
	{ id = "frost", name = "Frost", color = rgb(196, 236, 255), days = 21 },
	{ id = "aurora", name = "Aurora", color = rgb(116, 240, 196), days = 45 },
	{ id = "ivory", name = "Ivory", color = rgb(246, 236, 214), coins = 3000 },
	{ id = "cobalt", name = "Cobalt", color = rgb(56, 104, 214), coins = 8000 },
	{ id = "lacquer", name = "Red Lacquer", color = rgb(196, 40, 48), coins = 15000 },
	{ id = "copper", name = "Bright Copper", color = rgb(236, 136, 86), pack = "starter" },
	{ id = "rosegold", name = "Rose Gold", color = rgb(244, 172, 164), pack = "vip" },
} :: { Finish }

Masks.finishById = {} :: { [string]: Finish }
for _, f in Masks.FINISHES do
	Masks.finishById[f.id] = f
end

export type Record = { rank: number, stars: number, finishes: number, days: number, beaten: { [string]: boolean } }

function Masks.unlocked(m: MaskDef, r: Record): boolean
	return (m.rank ~= nil and r.rank >= m.rank)
		or (m.stars ~= nil and r.stars >= m.stars)
		or (m.finishes ~= nil and r.finishes >= m.finishes)
		or (m.days ~= nil and r.days >= m.days)
		or (m.rival ~= nil and r.beaten[m.rival] == true)
end

-- `bought` holds the ids paid for with coins and the starter pack's
function Masks.finishOwned(f: Finish, rank: number, days: number, bought: { [string]: boolean }, vip: boolean): boolean
	return f.free == true
		or (f.rank ~= nil and rank >= f.rank)
		or (f.days ~= nil and days >= f.days)
		or bought[f.id] == true
		or (f.pack == "vip" and vip)
end

return Masks
