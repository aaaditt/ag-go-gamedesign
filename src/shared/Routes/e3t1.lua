--!strict
-- Lamplighter Lane: down round the great lantern, then back through its heart

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place, split, merge = Kit.run, Kit.sweep, Kit.place, Kit.split, Kit.merge

local route: Kit.Route = {
	segments = Kit.chain({
		run(60, -5), run(90, -12), run(70, -5),
		place("spark"), Kit.leap(84, 48), run(80, -7),
		place("eaves"), Kit.wallRide(360, -8, -100, 60, { width = 48 }), run(90, -7),
		split("ropewalk"), run(60, -6), sweep(160, -6, -75), sweep(240, -6, 150), sweep(160, -6, -75), run(70, -6),
		merge("ropewalk", { lane = 36, pads = { 0.4 } }), place("landing"), run(90, -7),
		place("market"), run(250, -7, { width = 76 }), run(90, -7),
		place("lantern"), Kit.funnel(2, 92, 136, -8, 30), run(90, -6),
		place("under"), Kit.underNeath(85), -- the pipe bends right through the foot of the tower
		place("heart"), Kit.pipe(720, -5, -90), run(90, -7),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "pendulum", at = "ropewalk", along = 200, period = 3.2, fork = true },
		{ kind = "pendulum", at = "ropewalk", along = 330, period = 3.2, phase = 0.5, fork = true },
		{ kind = "geyser", at = "ropewalk", along = 270, lane = 12, period = 4 },
		{ kind = "geyser", at = "ropewalk", along = 400, lane = -12, period = 4, phase = 0.5 },
		{ kind = "stomper", at = "market", along = 80, lane = -24, period = 3.6 },
		{ kind = "stomper", at = "market", along = 80, lane = 0, period = 3.6, phase = 0.33 },
		{ kind = "stomper", at = "market", along = 80, lane = 24, period = 3.6, phase = 0.66 },
		{ kind = "bumpers", at = "market", along = 190, lane = -16 },
		{ kind = "bumpers", at = "market", along = 220, lane = 17 },
		-- between the big moments
		{ kind = "roller", at = "eaves", along = 135, period = 4 },
		{ kind = "roller", at = "lantern", along = 250, period = 3.8 },
		{ kind = "bumpers", at = "lantern", along = 520, lane = -17, size = 0.75 },
		{ kind = "bumpers", at = "lantern", along = 520, lane = 17, size = 0.75 },
		{ kind = "bumpers", at = "lantern", along = 760, lane = 4 },
		{ kind = "strip", at = "lantern", along = 790, lane = 18 },
		{ kind = "roller", at = "lantern", along = 1120, period = 3.6 },
		{ kind = "roller", at = "lantern", along = 1160, period = 3.6, phase = 0.15 },
		{ kind = "strip", at = "under", along = 18, lane = 10 },
		{ kind = "roller", at = "heart", along = 35, period = 4 },
		{ kind = "bumpers", at = "heart", along = 260, lane = -28 },
		{ kind = "strip", at = "heart", along = 280, lane = 20 },
		{ kind = "roller", at = "heart", along = 520, period = 3.6 },
	},
}

return route
