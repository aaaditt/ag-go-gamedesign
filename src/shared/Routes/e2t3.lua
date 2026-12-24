--!strict
-- Double Glaze: everything is dipped twice. Two kilns, one wound left and one wound right;
-- two hops; and a double loop you first drive through the eye of.

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place = Kit.run, Kit.sweep, Kit.place

local route: Kit.Route = {
	segments = Kit.chain({
		run(190, -6),
		place("teal"), Kit.funnel(1.25, 126, 74, -9, 32), place("between"), run(190, -6),
		place("amber"), Kit.funnel(-1.5, 126, 74, -9, 32), run(90, -4),
		Kit.split("rim"), run(60, -4), sweep(120, -4, 70), sweep(190, -4, -140), sweep(120, -4, 70), run(70, -4), Kit.merge("rim", { lane = 34, pads = { 0.45 } }),
		run(80, -4),
		place("hops"), Kit.jump(50), run(60, -4), Kit.jump(50), run(70, -4),
		place("dip"), Kit.underNeath(85), place("drain"), run(150, -5),
		-- through the eye, round, and back under it: the double loop stands about the road above
		place("eye"), run(100, -8), sweep(471, -9, 270), run(30, -4),
		place("double"), Kit.coil(82, 2), place("out"), run(80, -6),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "pendulum", at = "between", along = 100, lane = 0, period = 3.4 },
		{ kind = "geyser", at = "rim", along = 200, lane = 12, period = 3 },
		{ kind = "roller", at = "rim", along = 290, lane = 0, period = 3.6 },
		{ kind = "stomper", at = "rim", along = 220, lane = 7, period = 3, size = 0.8, fork = true },
		{ kind = "stomper", at = "eye", along = 290, lane = -14, period = 3 },
		{ kind = "stomper", at = "eye", along = 290, lane = 14, period = 3, phase = 0.5 },
		{ kind = "geyser", at = "eye", along = 370, lane = 10, period = 3 },
		{ kind = "roller", at = "eye", along = 420, lane = 0, period = 3.4 },
		-- between the big moments
		{ kind = "bumpers", at = "teal", along = 250, lane = -17, size = 0.75 },
		{ kind = "bumpers", at = "teal", along = 250, lane = 17, size = 0.75 },
		{ kind = "roller", at = "teal", along = 560, period = 4 },
		{ kind = "roller", at = "teal", along = 600, period = 4, phase = 0.15 },
		{ kind = "strip", at = "amber", along = 640, lane = -13 },
		{ kind = "bumpers", at = "amber", along = 640, lane = 12 },
		{ kind = "strip", at = "rim", along = 480, lane = 12 },
		{ kind = "strip", at = "dip", along = 18, lane = -10 },
		{ kind = "roller", at = "drain", along = 35, period = 4 },
		{ kind = "roller", at = "drain", along = 75, period = 4, phase = 0.15 },
		{ kind = "strip", at = "double", along = 10, lane = 10 },
		{ kind = "bumpers", at = "out", along = 55, lane = -17, size = 0.75 },
		{ kind = "bumpers", at = "out", along = 55, lane = 17, size = 0.75 },
	},
}

return route
