--!strict
-- Clay Chute: you are the clay. Poured down a trough, squeezed through a row of jars, thrown
-- on the wheel, rolled out, and sent through the longest pipe in the canyon.

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place = Kit.run, Kit.sweep, Kit.place

local route: Kit.Route = {
	segments = Kit.chain({
		run(110, -7),
		place("trough"), Kit.halfPipe(440, -10, -80), run(80, -4),
		Kit.split("sluice"), run(60, -4), sweep(130, -4, -75), sweep(210, -4, 150), sweep(130, -4, -75), run(70, -4), Kit.merge("sluice", { lane = 34, pads = { 0.45 } }),
		run(80, -6),
		place("spout"), Kit.leap(84, 52), run(60, -6),
		place("jars"), Kit.pipe(540, -8, 120), run(90, -6),
		-- the wheel throws you outward: wider every round
		place("wheel"), Kit.funnel(1.5, 84, 128, -9, 30), run(90, -6),
		place("belt"), run(230, -7, { width = 76 }), run(110, -6),
		place("press"), Kit.barrel(420, -8, -1), run(80, -8),
		place("longpipe"), Kit.pipe(800, -10, -215), run(100, -8),
		Kit.finishRun(),
	}),
	hazards = {
		{ kind = "geyser", at = "sluice", along = 215, lane = 12, period = 3 },
		{ kind = "stomper", at = "sluice", along = 300, lane = -14, period = 3.2 },
		{ kind = "stomper", at = "sluice", along = 300, lane = 14, period = 3.2, phase = 0.5 },
		{ kind = "roller", at = "sluice", along = 220, lane = 0, period = 3.6, size = 0.7, fork = true },
		{ kind = "stomper", at = "belt", along = 60, lane = -22, period = 3 },
		{ kind = "stomper", at = "belt", along = 60, lane = 0, period = 3, phase = 0.33 },
		{ kind = "stomper", at = "belt", along = 60, lane = 22, period = 3, phase = 0.66 },
		{ kind = "sweeper", at = "belt", along = 180, lane = 0, period = 4 },
		{ kind = "geyser", at = "sluice", along = 390, lane = -12, period = 3, phase = 0.5 },
		-- between the big moments
		{ kind = "roller", at = "trough", along = 230, period = 4.5 },
		{ kind = "roller", at = "jars", along = 90, period = 4 },
		{ kind = "bumpers", at = "jars", along = 300, lane = -26 },
		{ kind = "roller", at = "wheel", along = 690, period = 4 },
		{ kind = "roller", at = "wheel", along = 730, period = 4, phase = 0.15 },
		{ kind = "strip", at = "belt", along = 300, lane = 12 },
		{ kind = "bumpers", at = "longpipe", along = 130, lane = 24 },
		{ kind = "roller", at = "longpipe", along = 330, lane = -20, period = 4 },
		{ kind = "roller", at = "longpipe", along = 370, lane = 20, period = 4 },
		{ kind = "geyser", at = "longpipe", along = 570, lane = 28, period = 3 },
	},
}

return route
