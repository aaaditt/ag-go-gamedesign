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
		sweep(220, -7, -100), run(60, -5),
		place("climb"), Kit.overTop(100), run(70, -8),
		split("candles"), run(70, -7), sweep(170, -7, 80), sweep(260, -7, -160), sweep(170, -7, 80), run(80, -7),
		merge("candles", { lane = 34, pads = { 0.3, 0.7 } }), place("gutter"), run(90, -6),
		place("hall"), run(200, -6, { width = 78 }), run(100, -6),
		place("black"), Kit.barrel(400, -7, -1), run(80, -7),
		place("throat"), Kit.wallRide(430, -9, 180, 68), run(100, -7),
		place("mouth"), Kit.cannon(420, 170), run(80, -8),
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
	},
}

return route
