--!strict
-- Millrace Coil

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, spiral, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.spiral, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(60, -10), sweep(70, -8, 40),
	esses(2, 44), run(60, -16, { boostPad = true }),
	spiral(1, 80),
	sweep(64, -4, -56), rollers(3), run(70, -12),
	esses(3, 48), switchback(-9),
	run(80, -8, { boostPad = true }), jump(46),
	esses(2, 50), spiral(1, 75),
	rollers(2), switchback(-8, -1), run(84, -10),
	esses(3, 46), sweep(70, -6, 30),
	finishRun(),
	}),
}

return route
