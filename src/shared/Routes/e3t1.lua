--!strict
-- Lamplighter Lane

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, loopSet, spiral, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.loopSet, Kit.spiral, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(50, -8), sweep(70, -14, 35),
	esses(2, 46), run(50, -3, { boostPad = true }),
	spiral(1.25, 80), -- icy corkscrew
	sweep(70, -14, -45), rollers(3), run(50, -10),
	loopSet(95),
	esses(3, 48), switchback(-9), run(80, -8, { boostPad = true }), jump(48),
	esses(2, 50), rollers(3), switchback(-8, -1), sweep(74, -6, 55),
	esses(3, 46), run(84, -10),
	finishRun(),
	}),
}

return route
