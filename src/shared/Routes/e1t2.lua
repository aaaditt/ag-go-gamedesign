--!strict
-- Millrace Coil: the road is the river. Flume, weir, millpond, waterfall, water screw, and
-- three times round the great water wheels.

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place = Kit.run, Kit.sweep, Kit.place

local route: Kit.Route = {
	segments = Kit.chain({
		run(70, -5), run(60, -8),
		place("flume"), Kit.halfPipe(420, -9, 70), run(90, -7),
		place("weir"), Kit.leap(84, 44), run(70, -7),
		Kit.split("sluice"),
		run(60, -6), sweep(130, -6, -90), sweep(310, -6, 180), sweep(130, -6, -90), run(70, -6),
		Kit.merge("sluice", { lane = 36, pads = { 0.5 } }),
		run(70, -5),
		place("fall"), Kit.underNeath(88), place("outfall"), run(60, -7),
		sweep(130, -8, 40), place("tailrace"), run(130, -7),
		place("screw"), Kit.barrel(400, -9), sweep(140, -7, -55),
		place("coil"), Kit.coil(85, 3), place("out"),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "geyser", at = "flume", along = 140, period = 4 },
		{ kind = "geyser", at = "flume", along = 270, period = 4, phase = 0.5 },
		{ kind = "stomper", at = "sluice", along = 220, lane = -16, period = 4 },
		{ kind = "stomper", at = "sluice", along = 262, lane = 0, period = 4, phase = 0.33 },
		{ kind = "stomper", at = "sluice", along = 304, lane = 16, period = 4, phase = 0.66 },
		{ kind = "bumpers", at = "sluice", along = 460, lane = 12 },
		{ kind = "roller", at = "sluice", along = 245, fork = true, period = 4.5, size = 0.7 },
		{ kind = "pendulum", at = "tailrace", along = 30, period = 4 },
		-- between the big moments
		{ kind = "strip", at = "flume", along = 360, lane = 22 },
		{ kind = "strip", at = "fall", along = 14, lane = -12 },
		{ kind = "strip", at = "outfall", along = 22, lane = 12 },
		{ kind = "roller", at = "screw", along = 430, period = 5.5 },
		{ kind = "strip", at = "coil", along = 5, lane = 10 },
		{ kind = "bumpers", at = "out", along = 36, lane = -13 },
	},
}

return route
