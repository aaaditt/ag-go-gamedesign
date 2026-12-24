--!strict
-- Gadgets: the equippable power-ups. Anyone can carry any gadget they have
-- unlocked; unlocks come from TOTAL STARS, so every mode moves you forward.
-- Crates on the course hold a surprise one, for that race only. Icons are drawn by GadgetIcons, by id.

export type GadgetDef = {
	id: string,
	name: string,
	blurb: string,
	reach: string, -- who it touches, in a few words (the shelf shows it)
	threat: string?, -- how a warning describes it: "<name> is <threat>"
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
	travel: number?, -- seconds between using it and the hit landing
}

local MAX_CHARGES = 3

local list: { GadgetDef } = {
	{ id = "kickvalve", name = "Kick Valve", reach = "You, for 1.4 seconds", blurb = "Dump the boiler for a hard shove forward.", color = Color3.fromRGB(255, 122, 64), starsNeeded = 0, kind = "self", charges = 1, boostCap = 124, boostDuration = 1.4 },
	{ id = "dome", name = "Glass Dome", reach = "You, for 4 seconds", blurb = "Four seconds where nothing can touch you.", color = Color3.fromRGB(92, 198, 232), starsNeeded = 3, kind = "self", charges = 1, shieldDuration = 4 },
	{ id = "clapper", name = "Thunder Clapper", reach = "Everyone within 80 studs", threat = "about to clap", travel = 0.25, blurb = "A ring of noise that shoves nearby rigs back.", color = Color3.fromRGB(242, 179, 61), starsNeeded = 7, kind = "field", charges = 1, range = 80, knockback = 34, slowTime = 0.8 },
	{ id = "slick", name = "Fizz Slick", reach = "Everyone up to 170 studs behind", threat = "spilling soap in your way", travel = 0.3, blurb = "Soapy trail. Everyone chasing you slows down.", color = Color3.fromRGB(160, 120, 240), starsNeeded = 12, kind = "field", charges = 2, range = 170, behindOnly = true, slowTime = 3 },
	{ id = "tether", name = "Magnet Tether", reach = "The rig ahead, up to 320 studs", threat = "throwing a magnet at you", travel = 0.3, blurb = "Hook the rig ahead: you speed up, they slow down.", color = Color3.fromRGB(230, 80, 90), starsNeeded = 18, kind = "field", charges = 1, range = 320, targets = 1, aheadOnly = true, slowTime = 2, boostCap = 114, boostDuration = 1.6 },
	{ id = "coldsnap", name = "Cold Snap", reach = "Everyone within 130 studs", threat = "about to freeze the road", travel = 0.3, blurb = "Stalls every engine within reach.", color = Color3.fromRGB(140, 214, 255), starsNeeded = 26, kind = "field", charges = 1, range = 130, stallTime = 2 },
	{ id = "popper", name = "Triple Popper", reach = "The rig ahead, up to 220 studs", threat = "aiming a cork at you", travel = 0.45, blurb = "Three corks, one per press, at the rig ahead.", color = Color3.fromRGB(255, 160, 190), starsNeeded = 36, kind = "field", charges = 3, range = 220, targets = 1, aheadOnly = true, knockback = 24, slowTime = 0.8 },
	{ id = "overdrive", name = "Overdrive", reach = "You, for 2.8 seconds", blurb = "Red-line the engine for a long, long burn.", color = Color3.fromRGB(255, 84, 54), starsNeeded = 50, kind = "self", charges = 1, boostCap = 134, boostDuration = 2.8 },
	{ id = "arc", name = "Arc Coil", reach = "The 3 closest rigs, any distance", threat = "charging an arc at you", travel = 0.15, blurb = "Chains between the three closest rigs.", color = Color3.fromRGB(120, 240, 214), starsNeeded = 68, kind = "field", charges = 1, targets = 3, stallTime = 2.2 },
	{ id = "stopwatch", name = "Stopwatch", reach = "Every other rig on the course", threat = "winding a stopwatch", travel = 0.35, blurb = "The whole field runs at half speed. You don't.", color = Color3.fromRGB(246, 226, 150), starsNeeded = 90, kind = "field", charges = 1, slowTime = 4 },
}

local byId: { [string]: GadgetDef } = {}
for _, g in list do
	byId[g.id] = g
end

return { list = list, byId = byId, DEFAULT = "kickvalve", MAX_CHARGES = MAX_CHARGES }
