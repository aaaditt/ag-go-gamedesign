--!strict
-- Lightning Ladder: a storm mast with a road for a lightning bolt. Every rung ends in a flip
-- that sends you back the other way, storeys apart. Once the bolt strikes upwards.

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place = Kit.run, Kit.sweep, Kit.place

local route: Kit.Route = {
	segments = Kit.chain({
		run(50, -6), run(50, -8),
		place("drop"), Kit.plunge(110), run(60, -5),
		Kit.split("fork"), run(60, -5), sweep(120, -6, 70), sweep(220, -6, -140), sweep(120, -6, 70), run(70, -5),
		Kit.merge("fork", { lane = 34, pads = { 0.4 } }),
		run(60, -5),
		place("pistons"), run(250, -5),
		place("flip1"), Kit.underNeath(82), run(60, -6),
		place("barrel"), Kit.barrel(400, -6, -1), run(70, -5),
		place("wall"), Kit.wallRide(340, -5, 180, 66), run(90, -5),
		place("spark"), Kit.cannon(300, 50), run(60, -6),
		sweep(80, -4, 24), run(60, -4),
		place("strike"), Kit.overTop(100), run(60, -8),
		place("flip2"), Kit.underNeath(80), run(60, -6),
		sweep(130, -6, -75), place("drift"), run(260, -5),
		place("bolt"), Kit.cannon(380, 100), run(60, -8),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "geyser", at = "fork", along = 300, lane = 8, period = 3 },
		{ kind = "pendulum", at = "fork", along = 185, period = 3.2, size = 0.8, fork = true },
		{ kind = "stomper", at = "fork", along = 290, lane = -8, period = 2.6, size = 0.8, fork = true },
		{ kind = "stomper", at = "fork", along = 325, lane = 8, period = 2.6, phase = 0.5, size = 0.8, fork = true },
		-- thunder, one piston after the other
		{ kind = "stomper", at = "pistons", along = 95, lane = -16, period = 3 },
		{ kind = "stomper", at = "pistons", along = 120, lane = 0, period = 3, phase = 0.33 },
		{ kind = "stomper", at = "pistons", along = 145, lane = 16, period = 3, phase = 0.66 },
		{ kind = "roller", at = "drift", along = 110, period = 4 },
	},
}

return route
