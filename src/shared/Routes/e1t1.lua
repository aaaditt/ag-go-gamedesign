--!strict
-- First Spill

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, place = Kit.run, Kit.sweep, Kit.esses, Kit.place

local route: Kit.Route = {
	segments = Kit.chain({
		run(60, -5), run(120, -14),
		place("coil"), Kit.coil(80, 2),
		sweep(130, -9, 60), run(70, -7),
		place("over"), Kit.overTop(90), run(60, -8),
		sweep(200, -8, -100), run(80, -6),
		place("pipe"), Kit.pipe(560, -8, 60), run(80, -8),
		place("plunge"), Kit.plunge(170), run(60, -4),
		place("funnel"), Kit.funnel(2, 130, 72), run(90, -6),
		place("under"), Kit.underNeath(85), run(60, -4),
		esses(1, 46), run(80, -8),
		place("cannon"), Kit.cannon(320, 120), run(80, -8),
		Kit.finishRun(),
	}),
}

return route
