--!strict
-- The Big Wheel

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, loopSet, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.loopSet, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(50, -6), run(80, -18, { boostPad = true }),
	loopSet(95), -- first big loop of the game
	esses(2, 46), rollers(2), switchback(-10),
	run(84, -8), jump(46),
	esses(3, 48), run(80, -14, { boostPad = true }), sweep(70, -6, -50),
	rollers(3), switchback(-8, -1),
	esses(2, 50), run(84, -10), jump(48),
	finishRun(),
	}),
}

return route
