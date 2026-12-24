--!strict
-- Founders' Fall

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, loopSet, spiral, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.loopSet, Kit.spiral, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(50, -8), run(90, -24, { boostPad = true }),
	loopSet(115), esses(2, 50), jump(54),
	sweep(100, -8, 65), spiral(1.5, 90),
	run(90, -8), rollers(3), esses(3, 52), jump(50),
	run(80, -10, { boostPad = true }), loopSet(120),
	switchback(-11), esses(2, 48), rollers(3), jump(52),
	sweep(120, -8, -75), esses(3, 46), run(90, -18, { boostPad = true }),
	finishRun(),
	}),
}

return route
