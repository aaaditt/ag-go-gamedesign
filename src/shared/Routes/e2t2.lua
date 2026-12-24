--!strict
-- Chimney Stack: down the chimneys. Three shafts, each deeper than the last, and never the
-- same way out twice.

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place = Kit.run, Kit.sweep, Kit.place

local route: Kit.Route = {
	segments = Kit.chain({
		run(140, -4),
		place("flue1"), Kit.plunge(70), run(70, -4),
		-- round the outside of the next stack on its bricks, then up and over the canyon
		place("hug"), Kit.wallRide(420, -3, 200, 60), run(90, -3),
		place("climb"), Kit.overTop(95), place("ledge"), run(60, -4),
		sweep(170, -4, -90), run(70, -3),
		Kit.split("gantry"), run(60, -3), sweep(120, -3, 70), sweep(190, -3, -140), sweep(120, -3, 70), run(70, -3), Kit.merge("gantry", { lane = 32, pads = { 0.45 } }),
		run(80, -3),
		-- down the second one, and shot out of its side
		place("flue2"), Kit.plunge(120),
		place("breech"), Kit.cannon(340, 60), run(80, -5),
		place("helix"), Kit.spiral(-1.5, 90, -6), run(80, -5),
		place("yard"), run(270, -3, { width = 78 }), run(130, -3),
		place("flue3"), Kit.plunge(175), place("hearth"), run(100, -4),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "geyser", at = "gantry", along = 210, lane = -12, period = 3 },
		{ kind = "roller", at = "gantry", along = 300, lane = 0, period = 3.4 },
		{ kind = "stomper", at = "gantry", along = 200, lane = 6, period = 3, size = 0.8, fork = true },
		{ kind = "stomper", at = "helix", along = 250, lane = -14, period = 3 },
		{ kind = "stomper", at = "helix", along = 250, lane = 14, period = 3, phase = 0.5 },
		{ kind = "roller", at = "helix", along = 580, lane = 0, period = 3.4, phase = 0.5 },
		{ kind = "sweeper", at = "yard", along = 90, lane = 0, period = 4 },
		{ kind = "doors", at = "yard", along = 180, period = 3.4 },
		{ kind = "bumpers", at = "yard", along = 250, lane = 0 },
		-- between the big moments
		{ kind = "strip", at = "hug", along = 12, lane = 12 },
		{ kind = "bumpers", at = "hug", along = 290, lane = -17, size = 0.75 },
		{ kind = "bumpers", at = "hug", along = 290, lane = 17, size = 0.75 },
		{ kind = "strip", at = "hug", along = 490, lane = -10 },
		{ kind = "strip", at = "ledge", along = -22, lane = 10 },
		{ kind = "bumpers", at = "ledge", along = 170, lane = -13 },
		{ kind = "strip", at = "gantry", along = 600, lane = 12 },
		{ kind = "strip", at = "helix", along = -28, lane = -12 },
		{ kind = "roller", at = "hearth", along = 55, period = 4 },
		{ kind = "roller", at = "hearth", along = 95, period = 4, phase = 0.15 },
	},
}

return route
