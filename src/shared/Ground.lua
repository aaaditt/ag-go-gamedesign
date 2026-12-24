--!strict
-- Ground and water colours of each world. Terrain colours are global, so each player's
-- Atmosphere script applies the ones for the course they are on.

local rgb = Color3.fromRGB

export type Water = { color: Color3, clear: number, shine: number, waves: number, waveSpeed: number }
export type GroundDef = { water: Water?, colors: { [Enum.Material]: Color3 } }

local byStyle: { [string]: GroundDef } = {
	vale = {
		water = { color = rgb(42, 128, 132), clear = 0.35, shine = 0.7, waves = 0.1, waveSpeed = 8 },
		colors = {
			[Enum.Material.Grass] = rgb(216, 174, 82), -- the grass blades take this too, so it reads as ripe wheat
			[Enum.Material.LeafyGrass] = rgb(150, 152, 70),
			[Enum.Material.Ground] = rgb(146, 106, 72),
		},
	},
	kiln = {
		colors = {
			[Enum.Material.Ground] = rgb(172, 80, 52),
			[Enum.Material.Sandstone] = rgb(214, 126, 82),
			[Enum.Material.Rock] = rgb(100, 54, 60),
		},
	},
	lantern = {
		colors = {
			[Enum.Material.Snow] = rgb(224, 230, 244),
			[Enum.Material.Glacier] = rgb(142, 178, 216),
			[Enum.Material.Slate] = rgb(92, 96, 132),
		},
	},
	reef = {
		water = { color = rgb(48, 44, 108), clear = 0.12, shine = 0.45, waves = 0.8, waveSpeed = 24 },
		colors = {
			[Enum.Material.Sand] = rgb(168, 134, 166),
			[Enum.Material.Basalt] = rgb(70, 60, 104),
			[Enum.Material.Slate] = rgb(126, 104, 156),
		},
	},
}

return { byStyle = byStyle }
