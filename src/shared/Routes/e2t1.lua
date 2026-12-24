--!strict
-- Clay Chute

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(56, -7), sweep(80, -12, -30),
	esses(3, 48), rollers(2), run(70, -15, { boostPad = true }), jump(50),
	esses(2, 52), switchback(-9), sweep(86, -6, 65),
	rollers(3), run(80, -12, { boostPad = true }),
	esses(3, 50), switchback(-10, -1), jump(48), run(84, -8),
	esses(3, 48), rollers(3), sweep(74, -6, -60), switchback(-8),
	run(90, -10, { boostPad = true }), esses(2, 50),
	finishRun(),
	}),
}

return route
