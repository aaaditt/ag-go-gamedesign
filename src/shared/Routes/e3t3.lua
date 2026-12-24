--!strict
-- The Long Dark

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, loopSet, spiral, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.loopSet, Kit.spiral, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(46, -8), run(86, -26, { boostPad = true }), -- monster dive
	loopSet(120),
	sweep(60, -8, -55), spiral(1, 80),
	esses(3, 48), rollers(3), jump(54), switchback(-12),
	run(80, -10, { boostPad = true }), esses(3, 50),
	loopSet(110),
	rollers(3), switchback(-10, -1), jump(52),
	esses(3, 46), sweep(74, -8, 60), rollers(2),
	esses(2, 50), sweep(90, -20, 25),
	finishRun(),
	}),
}

return route
