--!strict
-- The Works League: one rival inventor per track. Beat them in their Showdown
-- (twice) and you win their paint for your own rig.

export type RivalDef = { id: string, name: string, title: string, paintName: string, color: Color3 }

local list: { RivalDef } = {
	{ id = "odette", name = "Odette Farrow", title = "Mill keeper", paintName = "Harvest Gold", color = Color3.fromRGB(236, 178, 58) },
	{ id = "bram", name = "Bram Tuck", title = "Beekeeper", paintName = "Clover", color = Color3.fromRGB(92, 168, 92) },
	{ id = "junia", name = "Junia Peel", title = "Clockmaker", paintName = "Plum", color = Color3.fromRGB(126, 72, 148) },
	{ id = "corvin", name = "Corvin Ashe", title = "Potter", paintName = "Terracotta", color = Color3.fromRGB(204, 98, 62) },
	{ id = "sabela", name = "Sabela Roke", title = "Rope walker", paintName = "Turquoise", color = Color3.fromRGB(52, 178, 176) },
	{ id = "dunstan", name = "Dunstan Vole", title = "Quarry boss", paintName = "Iron", color = Color3.fromRGB(98, 104, 116) },
	{ id = "ingrid", name = "Ingrid Lune", title = "Lamplighter", paintName = "Lantern", color = Color3.fromRGB(255, 142, 74) },
	{ id = "tobias", name = "Tobias Rime", title = "Ice cutter", paintName = "Pale Ice", color = Color3.fromRGB(184, 222, 240) },
	{ id = "maren", name = "Maren Holt", title = "Astronomer", paintName = "Midnight", color = Color3.fromRGB(46, 58, 118) },
	{ id = "calla", name = "Calla Wick", title = "Glassblower", paintName = "Rose Glass", color = Color3.fromRGB(236, 118, 158) },
	{ id = "ferro", name = "Ferro Quill", title = "Storm chaser", paintName = "Voltage", color = Color3.fromRGB(198, 236, 74) },
	{ id = "wren", name = "The Foundress", title = "League champion", paintName = "Founders' White", color = Color3.fromRGB(246, 240, 226) },
}

local byId: { [string]: RivalDef } = {}
for _, r in list do
	byId[r.id] = r
end

-- paints everyone starts with
local STARTER_PAINTS = {
	{ id = "coral", name = "Workshop Coral", color = Color3.fromRGB(240, 98, 72) },
	{ id = "teal", name = "Boiler Teal", color = Color3.fromRGB(38, 142, 136) },
	{ id = "cream", name = "Primer Cream", color = Color3.fromRGB(238, 218, 180) },
}

local function paintColor(id: string?): Color3
	for _, p in STARTER_PAINTS do
		if p.id == id then
			return p.color
		end
	end
	local r = id and byId[id]
	return r and r.color or STARTER_PAINTS[1].color
end

return { list = list, byId = byId, STARTER_PAINTS = STARTER_PAINTS, DEFAULT_PAINT = "coral", paintColor = paintColor }
