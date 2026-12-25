--!strict
-- Looks for a rig, bought with coins: TRAILS stream out behind it while it boosts or dashes,
-- TOPPERS stand on it. They change nothing about the driving, and everybody sees them.
-- Only the list and its rules are here: TopperModel builds a topper, TrailFx draws a trail,
-- SaveRules sells them. Ids are saved, so never rename one; no two may be the same.

local Extras = {}

export type Extra = {
	id: string,
	kind: string, -- "topper" or "trail"
	name: string,
	text: string,
	coins: number?, -- nil: never sold
	rank: number?, -- everybody's from this rank on
	week: number?, -- comes with the first week bonus
}

Extras.TOPPERS = {
	{ id = "duck", kind = "topper", name = "Rubber Duck", text = "Bobs along beside you. It is not scared of water, or of corners.", coins = 600 },
	{ id = "teapot", kind = "topper", name = "Rattling Teapot", text = "Always on the boil. The lid has not come off yet.", coins = 1000 },
	{ id = "propeller", kind = "topper", name = "Little Propeller", text = "The faster you go, the faster it spins. It does not lift you up.", coins = 1400 },
	{ id = "vane", kind = "topper", name = "Weathervane", text = "A brass bird that turns with your corners.", coins = 2200 },
	{ id = "firefly", kind = "topper", name = "Firefly Jar", text = "Two fireflies chase each other round and round. The lid has air holes.", coins = 3200 },
	{ id = "pocketcuckoo", kind = "topper", name = "Pocket Cuckoo", text = "A tiny clock. Its bird pops out to see who is behind you.", coins = 4500 },
	{ id = "crane", kind = "topper", name = "Toy Crane", text = "Swings its little crate about all the way down the hill.", coins = 6500 },
	{ id = "mirrorball", kind = "topper", name = "Mirror Ball", text = "Every race is a party with this on board.", coins = 9000 },
	{ id = "rocket", kind = "topper", name = "Toy Rocket", text = "Shakes as if it will take off any second. A gift for reaching rank 14.", rank = 14 },
	{ id = "foreman", kind = "topper", name = "Golden Foreman", text = "The little boss of the Works, in solid gold. Win your first week bonus and he rides with you.", week = 1 },
} :: { Extra }

Extras.TRAILS = {
	{ id = "sparks", kind = "trail", name = "Grinder Sparks", text = "Hot orange sparks that bounce off the road when you boost.", coins = 400 },
	{ id = "leaves", kind = "trail", name = "Autumn Leaves", text = "A pile of red and gold leaves, stirred up when you boost.", coins = 800 },
	{ id = "confetti", kind = "trail", name = "Paper Confetti", text = "Bright paper scraps thrown out behind every boost.", coins = 1200 },
	{ id = "bubbles", kind = "trail", name = "Soap Bubbles", text = "Big wobbly bubbles that float up behind every boost.", coins = 1500 },
	{ id = "rings", kind = "trail", name = "Steam Rings", text = "Puffs out round rings of steam that grow as you boost away.", coins = 2500 },
	{ id = "notes", kind = "trail", name = "Music Notes", text = "Your engine hums a tune, and the notes fly out when you boost.", coins = 4000 },
	{ id = "lightning", kind = "trail", name = "Pocket Lightning", text = "Two crackling bolts chase your back wheels when you boost.", coins = 7000 },
	{ id = "golddust", kind = "trail", name = "Gold Dust", text = "A ribbon of gold light, full of glitter, behind every boost.", coins = 12000 },
} :: { Extra }

Extras.byId = {} :: { [string]: Extra }
for _, list in { Extras.TOPPERS, Extras.TRAILS } do
	for _, e in list do
		Extras.byId[e.id] = e
	end
end

-- what some rivals carry, so that others want one
Extras.OF_RIVAL = { odette = "duck", junia = "pocketcuckoo", dunstan = "crane", ferro = "vane" } :: { [string]: string }

-- `kept` holds the ids bought, and the week's
function Extras.owned(e: Extra, rank: number, kept: { [string]: boolean }): boolean
	return kept[e.id] == true or (e.rank ~= nil and rank >= e.rank)
end

return Extras
