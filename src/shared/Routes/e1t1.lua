--!strict
-- First Spill: you are the grain. Tipped off the loft, down the hopper, along the chute, and
-- shot through the hole in the middle of the Eye Mill.

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place = Kit.run, Kit.sweep, Kit.place

local route: Kit.Route = {
	segments = Kit.chain({
		run(70, -4), run(60, -4),
		place("loft"), Kit.plunge(110, 62), run(90, -5),
		place("hopper"), Kit.funnel(1.75, 145, 85, -8), run(80, -6),
		place("chute"), Kit.pipe(440, -9, 70), run(90, -6),
		place("gate"), run(230, -7, { boostPad = true }),
		Kit.split("sack"),
		run(60, -6), sweep(150, -7, -75), sweep(230, -7, 150), sweep(150, -7, -75), run(70, -6),
		Kit.merge("sack", { lane = 38, pads = { 0.45 } }),
		run(60, -8), place("bend"), Kit.wallRide(290, -9, 110, 44), run(100, -6),
		place("eye"), Kit.cannon(330, 130), place("landed"), run(60, -8),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "pendulum", at = "gate", along = 60, period = 4.5 },
		{ kind = "geyser", at = "sack", along = 200, lane = -10, period = 4 },
		{ kind = "geyser", at = "sack", along = 330, lane = 10, period = 4, phase = 0.5 },
		{ kind = "bumpers", at = "sack", along = 480, lane = 14 },
		-- between the big moments
		{ kind = "strip", at = "loft", along = 445, lane = 14 },
		{ kind = "bumpers", at = "hopper", along = 330, lane = -14 },
		{ kind = "roller", at = "hopper", along = 900, period = 5.5 },
		{ kind = "geyser", at = "chute", along = 150, lane = -22, period = 4.5 },
		{ kind = "strip", at = "bend", along = 130, lane = -12 },
		{ kind = "bumpers", at = "bend", along = 276, lane = 10, size = 0.8 },
		{ kind = "bumpers", at = "landed", along = 50, lane = 14 },
	},
}

return route
