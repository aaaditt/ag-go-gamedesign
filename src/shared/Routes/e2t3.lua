--!strict
-- Double Glaze

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, loopSet, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.loopSet, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(50, -5), run(80, -22, { boostPad = true }),
	loopSet(100), loopSet(100), -- double loop!
	esses(3, 48), rollers(2), switchback(-9), sweep(84, -6, 45), jump(50),
	esses(3, 50), switchback(-10, -1), rollers(3),
	sweep(74, -6, -60), run(84, -12), esses(2, 50),
	finishRun(),
	}),
}

return route
