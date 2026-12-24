--!strict
-- The Big Wheel: every ride at the harvest fair is a piece of road.

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place = Kit.run, Kit.sweep, Kit.place

local route: Kit.Route = {
	segments = Kit.chain({
		run(70, -5), run(50, -8),
		place("rails"), Kit.rollers(2), run(80, -7),
		place("wall"), Kit.wallRide(430, -7, 200, 62), run(90, -6),
		place("lift"), Kit.overTop(85), place("perch"), run(150, -7),
		place("slide"), Kit.spiral(-1.25, 88, -12), run(80, -7),
		Kit.split("alley"),
		run(60, -6), sweep(150, -7, 75), sweep(230, -7, -150), sweep(150, -7, 75), run(70, -6),
		Kit.merge("alley", { lane = 36, pads = { 0.4 } }),
		run(60, -7), sweep(170, -8, 85), place("midway"), run(100, -7),
		place("topsy"), Kit.upsideDown(110, -9), run(60, -6),
		place("cups"), run(90, -6, { width = 80 }), sweep(360, -6, 130, { width = 80, bank = 5 }), run(100, -4),
		place("wheel"), Kit.loopSet(120), place("off"), run(80, -8),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "stomper", at = "alley", along = 230, lane = 15, period = 4 },
		{ kind = "stomper", at = "alley", along = 280, lane = 0, period = 4, phase = 0.33 },
		{ kind = "stomper", at = "alley", along = 330, lane = -15, period = 4, phase = 0.66 },
		{ kind = "pendulum", at = "alley", along = 235, fork = true, period = 4, size = 0.8 },
		{ kind = "roller", at = "midway", along = 40, period = 4 },
		{ kind = "sweeper", at = "cups", along = 130, period = 5 },
		{ kind = "bumpers", at = "cups", along = 240, lane = 18 },
		{ kind = "sweeper", at = "cups", along = 350, period = 5, phase = 0.5 },
		-- between the big moments
		{ kind = "strip", at = "rails", along = 190, lane = 12 },
		{ kind = "strip", at = "lift", along = 15, lane = 10 },
		{ kind = "geyser", at = "perch", along = 35, lane = -10, period = 4.5 },
		{ kind = "bumpers", at = "slide", along = 470, lane = 12 },
		{ kind = "strip", at = "topsy", along = 285, lane = 10 },
		{ kind = "strip", at = "wheel", along = 20, lane = -10 },
		{ kind = "bumpers", at = "off", along = 35, lane = 14 },
	},
}

return route
