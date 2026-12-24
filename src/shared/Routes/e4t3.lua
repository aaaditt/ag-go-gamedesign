--!strict
-- Founders' Fall: floating islands on a string. The road winds itself into a great coil, and
-- comes back to be shot clean through the middle of it.

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place = Kit.run, Kit.sweep, Kit.place

local route: Kit.Route = {
	segments = Kit.chain({
		run(60, -8), run(60, -10),
		place("leap"), Kit.leap(84, 40), run(60, -8), place("isle"),
		sweep(150, -8, 55), run(60, -7),
		place("belly"), Kit.upsideDown(150, -8), run(70, -8),
		place("founder"), Kit.spiral(-1.25, 92, -9, { width = 40 }), run(70, -7),
		Kit.split("gate"), run(60, -6), sweep(120, -6, 65), sweep(200, -6, -130), sweep(120, -6, 65), run(70, -6),
		Kit.merge("gate", { lane = 36, pads = { 0.45 } }),
		run(60, -5),
		place("coil"), Kit.coil(88, 3), run(40, -7),
		place("turn"), sweep(320, -7, -180, { width = 76 }), run(20, -7), sweep(126, -7, 90), run(130, -6, { width = 40 }),
		place("over"), Kit.overTop(92), place("perch"), run(60, -8),
		place("thread"), Kit.cannon(340, 40), place("landed"), run(60, -8),
		place("fall"), Kit.plunge(260), place("floor"), run(80, -6),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "geyser", at = "founder", along = 200, lane = -10, period = 3 },
		{ kind = "stomper", at = "founder", along = 430, lane = -12, period = 3 },
		{ kind = "stomper", at = "founder", along = 460, lane = 12, period = 3, phase = 0.5 },
		{ kind = "geyser", at = "gate", along = 290, lane = 8, period = 3 },
		{ kind = "pendulum", at = "gate", along = 230, period = 3.2, size = 0.8, fork = true },
		{ kind = "bumpers", at = "turn", along = 170, lane = 14 },
		{ kind = "geyser", at = "turn", along = 330, lane = -8, period = 3 },
		{ kind = "roller", at = "turn", along = 440, period = 4 },
		-- between the big moments
		{ kind = "roller", at = "isle", along = 60, period = 3.6 },
		{ kind = "bumpers", at = "belly", along = 300, lane = 8, size = 0.8 },
		{ kind = "strip", at = "belly", along = 300, lane = -13 },
		{ kind = "roller", at = "founder", along = 590, period = 3.4 },
		{ kind = "roller", at = "founder", along = 630, period = 3.4, phase = 0.15 },
		{ kind = "roller", at = "coil", along = -40, period = 3.4 },
		{ kind = "strip", at = "coil", along = 10, lane = -10 },
		{ kind = "roller", at = "turn", along = 60, period = 3.4 },
		{ kind = "roller", at = "turn", along = 530, period = 3.4 },
		{ kind = "strip", at = "over", along = 10, lane = 10 },
		{ kind = "strip", at = "perch", along = -50, lane = -8 },
		{ kind = "strip", at = "landed", along = 46, lane = 10 },
		{ kind = "roller", at = "floor", along = 48, period = 3.4 },
		{ kind = "roller", at = "floor", along = 88, period = 3.4, phase = 0.15 },
	},
}

return route
