--!strict
-- Icebreaker: a fleet frozen in mid-storm, and the road uses every ship of it

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place, split, merge = Kit.run, Kit.sweep, Kit.place, Kit.split, Kit.merge

local route: Kit.Route = {
	segments = Kit.chain({
		run(60, -6), run(110, -12),
		place("floes"), Kit.jump(50), run(70, -7), Kit.jump(54), run(70, -7),
		place("broadside"), Kit.wallRide(400, -8, -125, 64), run(100, -7),
		split("wreck"), run(70, -6), sweep(160, -6, 78), sweep(250, -6, -156), sweep(160, -6, 78), run(80, -6),
		merge("wreck", { lane = 38, pads = { 0.25 } }), place("adrift"), run(80, -7),
		place("bilge"), Kit.halfPipe(460, -8, 95), run(60, -7),
		place("pack"), run(270, -6, { width = 76 }), run(100, -6),
		place("keel"), Kit.upsideDown(240, -5), run(90, -7),
		place("chain"), Kit.coil(82, 2), sweep(200, -8, 90), run(80, -7),
		place("bow"), Kit.cannon(400, 170), run(80, -8),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "pendulum", at = "wreck", along = 190, period = 3.4, fork = true },
		{ kind = "pendulum", at = "wreck", along = 310, period = 3.4, phase = 0.5, fork = true },
		{ kind = "geyser", at = "wreck", along = 300, lane = 12, period = 4 },
		{ kind = "geyser", at = "wreck", along = 430, lane = -12, period = 4, phase = 0.5 },
		{ kind = "roller", at = "pack", along = 70, period = 4 },
		{ kind = "bumpers", at = "pack", along = 150, lane = -18 },
		{ kind = "bumpers", at = "pack", along = 150, lane = 18 },
		{ kind = "roller", at = "pack", along = 230, period = 4, phase = 0.5 },
	},
}

return route
