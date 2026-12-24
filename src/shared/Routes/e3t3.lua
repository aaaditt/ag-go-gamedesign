--!strict
-- The Long Dark: out of the northern lights, down a crevasse, and shot back into the sky

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place, split, merge = Kit.run, Kit.sweep, Kit.place, Kit.split, Kit.merge

local route: Kit.Route = {
	segments = Kit.chain({
		run(60, -5), run(110, -12),
		place("sky"), Kit.pipe(600, -6, -80), run(90, -6),
		place("brink"), Kit.plunge(150), run(80, -5),
		place("well"), Kit.funnel(2, 145, 80, -8, 38), run(90, -6),
		place("ledge"), sweep(220, -7, -100, { width = 48 }), run(60, -5),
		place("climb"), Kit.overTop(100), place("perch"), run(70, -8),
		split("candles"), run(70, -7), sweep(170, -7, 80), sweep(260, -7, -160), sweep(170, -7, 80), run(80, -7),
		merge("candles", { lane = 34, pads = { 0.3, 0.7 } }), place("gutter"), run(90, -6),
		place("hall"), run(200, -6, { width = 78 }), run(100, -6),
		place("black"), Kit.barrel(400, -7, -1), run(80, -7),
		place("throat"), Kit.wallRide(430, -9, 180, 68, { width = 48 }), run(100, -7),
		place("mouth"), Kit.cannon(420, 170), place("landed"), run(80, -8),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "pendulum", at = "candles", along = 200, period = 3, fork = true },
		{ kind = "pendulum", at = "candles", along = 370, period = 3, phase = 0.5, fork = true },
		{ kind = "geyser", at = "candles", along = 320, lane = -12, period = 4 },
		{ kind = "geyser", at = "candles", along = 460, lane = 12, period = 4, phase = 0.5 },
		{ kind = "stomper", at = "hall", along = 70, lane = -24, period = 3.4 },
		{ kind = "stomper", at = "hall", along = 70, lane = 0, period = 3.4, phase = 0.33 },
		{ kind = "stomper", at = "hall", along = 70, lane = 24, period = 3.4, phase = 0.66 },
		{ kind = "sweeper", at = "hall", along = 170, period = 4.5 },
		-- between the big moments
		{ kind = "roller", at = "sky", along = 200, period = 3.8 },
		{ kind = "bumpers", at = "sky", along = 360, lane = 28 },
		{ kind = "strip", at = "sky", along = 375, lane = -20 },
		{ kind = "geyser", at = "sky", along = 520, lane = -24, period = 3 },
		{ kind = "strip", at = "well", along = -40, lane = 12 },
		{ kind = "bumpers", at = "well", along = 220, lane = -17, size = 0.75 },
		{ kind = "bumpers", at = "well", along = 220, lane = 17, size = 0.75 },
		{ kind = "roller", at = "well", along = 480, period = 3.8 },
		{ kind = "bumpers", at = "well", along = 730, lane = 4 },
		{ kind = "strip", at = "well", along = 760, lane = 18 },
		{ kind = "roller", at = "well", along = 1080, period = 3.6 },
		{ kind = "roller", at = "well", along = 1120, period = 3.6, phase = 0.15 },
		{ kind = "roller", at = "ledge", along = 110, period = 3.6 },
		{ kind = "strip", at = "climb", along = 15, lane = -10 },
		{ kind = "strip", at = "perch", along = -20, lane = 10 },
		{ kind = "roller", at = "throat", along = 60, period = 3.8 },
		{ kind = "bumpers", at = "throat", along = 300, lane = 12, size = 0.8 },
		{ kind = "strip", at = "throat", along = 400, lane = -10 },
		{ kind = "bumpers", at = "landed", along = 46, lane = 13 },
	},
}

return route
