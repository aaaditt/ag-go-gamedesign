--!strict
-- Tidepool Tumble: swallowed by the Old Lantern-Jaw. Down the whirlpool, in at the mouth,
-- along between its ribs, out through the blowhole.

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, place = Kit.run, Kit.sweep, Kit.place

local route: Kit.Route = {
	segments = Kit.chain({
		run(60, -5), run(80, -10),
		place("wave"), Kit.halfPipe(410, -7, -75), run(80, -6),
		place("jelly"), Kit.wallRide(400, -6, 175, 62, { width = 40 }), run(100, -5),
		Kit.split("reef"), run(60, -5), sweep(130, -5, -70), sweep(230, -5, 140), sweep(130, -5, -70), run(80, -5),
		Kit.merge("reef", { lane = 34, pads = { 0.45 } }),
		run(60, -5),
		place("lagoon"), run(330, -4, { width = 78 }), run(70, -5),
		place("maelstrom"), Kit.funnel(1.75, 145, 74, -9), run(70, -5),
		place("jaws"), Kit.plunge(130),
		place("ribs"), Kit.pipe(570, -5, -110), run(70, -4),
		place("blowhole"), Kit.cannon(340, 40), place("landed"), run(70, -6),
		place("tail"), Kit.barrel(420, -6), place("wake"), run(60, -5),
		Kit.finishRun(),
	}),
	hazards = {
		-- spouts on the long way round, chomping clams on the short one
		{ kind = "geyser", at = "reef", along = 315, lane = 8, period = 3 },
		{ kind = "stomper", at = "reef", along = 220, lane = -8, period = 2.6, size = 0.8, fork = true },
		{ kind = "stomper", at = "reef", along = 262, lane = 8, period = 2.6, phase = 0.5, size = 0.8, fork = true },
		{ kind = "bumpers", at = "lagoon", along = 105, lane = -14 },
		{ kind = "sweeper", at = "lagoon", along = 250, period = 5 },
		-- the whirlpool spits
		{ kind = "geyser", at = "maelstrom", along = 330, lane = -10, period = 3 },
		{ kind = "geyser", at = "maelstrom", along = 600, lane = 10, period = 3, phase = 0.35 },
		{ kind = "geyser", at = "maelstrom", along = 870, lane = -8, period = 3, phase = 0.7 },
		-- between the big moments
		{ kind = "roller", at = "wave", along = 170, period = 3.4 },
		{ kind = "bumpers", at = "wave", along = 300, lane = -22 },
		{ kind = "bumpers", at = "wave", along = 300, lane = 22 },
		{ kind = "roller", at = "jelly", along = 150, period = 3.4 },
		{ kind = "roller", at = "jelly", along = 190, period = 3.4, phase = 0.15 },
		{ kind = "roller", at = "maelstrom", along = 740, period = 3.4 },
		{ kind = "roller", at = "maelstrom", along = 780, period = 3.4, phase = 0.15 },
		{ kind = "bumpers", at = "maelstrom", along = 1030, lane = -4 },
		{ kind = "strip", at = "maelstrom", along = 1055, lane = -18 },
		{ kind = "bumpers", at = "ribs", along = 25, lane = -13 },
		{ kind = "bumpers", at = "ribs", along = 330, lane = -28 },
		{ kind = "strip", at = "ribs", along = 345, lane = 20 },
		{ kind = "roller", at = "ribs", along = 430, period = 3.4 },
		{ kind = "strip", at = "landed", along = 46, lane = 10 },
		{ kind = "roller", at = "wake", along = 35, period = 3.4 },
	},
}

return route
