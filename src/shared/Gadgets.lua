--!strict
-- Gadgets: the equippable power-ups. Anyone can carry any gadget they have
-- unlocked; unlocks come from TOTAL STARS, so every mode moves you forward.
-- Crates on the course refill charges mid-race.

export type GadgetDef = {
	id: string,
	name: string,
	blurb: string,
	glyph: string, -- short label for the round button
	color: Color3,
	starsNeeded: number,
	kind: "self" | "field",
	charges: number,
	-- self gadgets
	boostCap: number?,
	boostDuration: number?,
	shieldDuration: number?,
	-- field gadgets (hit other racers)
	range: number?, -- studs along the track; nil = whole course
	targets: number?, -- nearest N; nil = everyone in range
	aheadOnly: boolean?,
	behindOnly: boolean?,
	stallTime: number?, -- full stop
	slowTime: number?, -- half speed
	knockback: number?, -- studs pushed back along the course
}

local MAX_CHARGES = 3

local list: { GadgetDef } = {
	{ id = "kickvalve", name = "Kick Valve", glyph = "KICK", blurb = "Dump the boiler for a hard shove forward.", color = Color3.fromRGB(255, 122, 64), starsNeeded = 0, kind = "self", charges = 1, boostCap = 92, boostDuration = 1.4 },
	{ id = "dome", name = "Glass Dome", glyph = "DOME", blurb = "Four seconds where nothing can touch you.", color = Color3.fromRGB(92, 198, 232), starsNeeded = 3, kind = "self", charges = 1, shieldDuration = 4 },
	{ id = "clapper", name = "Thunder Clapper", glyph = "CLAP", blurb = "A ring of noise that shoves nearby rigs back.", color = Color3.fromRGB(242, 179, 61), starsNeeded = 7, kind = "field", charges = 1, range = 80, knockback = 34, slowTime = 0.8 },
	{ id = "slick", name = "Fizz Slick", glyph = "FIZZ", blurb = "Soapy trail. Everyone chasing you slows down.", color = Color3.fromRGB(160, 120, 240), starsNeeded = 12, kind = "field", charges = 2, range = 170, behindOnly = true, slowTime = 3 },
	{ id = "tether", name = "Magnet Tether", glyph = "PULL", blurb = "Hook the rig ahead: you speed up, they slow down.", color = Color3.fromRGB(230, 80, 90), starsNeeded = 18, kind = "field", charges = 1, range = 320, targets = 1, aheadOnly = true, slowTime = 2, boostCap = 86, boostDuration = 1.6 },
	{ id = "coldsnap", name = "Cold Snap", glyph = "COLD", blurb = "Stalls every engine within reach.", color = Color3.fromRGB(140, 214, 255), starsNeeded = 26, kind = "field", charges = 1, range = 130, stallTime = 2 },
	{ id = "popper", name = "Triple Popper", glyph = "POP", blurb = "Three corks, one per press, at the rig ahead.", color = Color3.fromRGB(255, 160, 190), starsNeeded = 36, kind = "field", charges = 3, range = 220, targets = 1, aheadOnly = true, knockback = 24, slowTime = 0.8 },
	{ id = "overdrive", name = "Overdrive", glyph = "OVER", blurb = "Red-line the engine for a long, long burn.", color = Color3.fromRGB(255, 84, 54), starsNeeded = 50, kind = "self", charges = 1, boostCap = 100, boostDuration = 2.8 },
	{ id = "arc", name = "Arc Coil", glyph = "ARC", blurb = "Chains between the three closest rigs.", color = Color3.fromRGB(120, 240, 214), starsNeeded = 68, kind = "field", charges = 1, targets = 3, stallTime = 2.2 },
	{ id = "stopwatch", name = "Stopwatch", glyph = "TICK", blurb = "The whole field runs at half speed. You don't.", color = Color3.fromRGB(246, 226, 150), starsNeeded = 90, kind = "field", charges = 1, slowTime = 4 },
}

local byId: { [string]: GadgetDef } = {}
for _, g in list do
	byId[g.id] = g
end

return { list = list, byId = byId, DEFAULT = "kickvalve", MAX_CHARGES = MAX_CHARGES }
