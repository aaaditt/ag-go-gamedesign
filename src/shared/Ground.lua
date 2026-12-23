--!strict
-- Ground and water colours of each world. Terrain colours are global, so each player's
-- Atmosphere script applies the ones for the course they are on.

local rgb = Color3.fromRGB

export type GroundDef = { water: Color3?, colors: { [Enum.Material]: Color3 } }

local byStyle: { [string]: GroundDef } = {
	vale = {
		water = rgb(46, 132, 138),
		colors = {
			[Enum.Material.Grass] = rgb(212, 172, 84),
			[Enum.Material.LeafyGrass] = rgb(158, 158, 74),
			[Enum.Material.Ground] = rgb(150, 112, 78),
		},
	},
	kiln = {
		colors = {
			[Enum.Material.Ground] = rgb(168, 86, 60),
			[Enum.Material.Sandstone] = rgb(206, 128, 92),
			[Enum.Material.Rock] = rgb(112, 66, 66),
		},
	},
	lantern = {
		colors = {
			[Enum.Material.Snow] = rgb(176, 196, 232),
			[Enum.Material.Glacier] = rgb(92, 132, 190),
			[Enum.Material.Slate] = rgb(62, 70, 104),
		},
	},
	reef = {
		water = rgb(70, 60, 150),
		colors = {
			[Enum.Material.Sand] = rgb(196, 150, 176),
			[Enum.Material.Basalt] = rgb(78, 66, 110),
			[Enum.Material.Slate] = rgb(140, 112, 164),
		},
	},
}

return { byStyle = byStyle }
