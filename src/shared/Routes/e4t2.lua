--!strict
-- Lightning Ladder

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, loopSet, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.loopSet, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(60, -12), jump(46), run(70, -8), jump(50), -- a staircase of drops
	sweep(90, -8, -60), loopSet(110),
	esses(2, 56), run(80, -12, { boostPad = true }), jump(52),
	switchback(-10), rollers(3), sweep(100, -6, 60),
	esses(3, 48), run(80, -14, { boostPad = true }), jump(54),
	switchback(-9, -1), rollers(2), esses(2, 46),
	finishRun(),
	}),
}

return route
