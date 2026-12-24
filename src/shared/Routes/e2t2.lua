--!strict
-- Chimney Stack

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, spiral, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.spiral, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(60, -11), sweep(50, -6, 70),
	esses(2, 46), run(50, -16, { boostPad = true }),
	spiral(1.5, 85), -- 1.5-turn corkscrew down the hoodoo
	run(50, -14), rollers(3), esses(3, 48), switchback(-9),
	run(80, -10, { boostPad = true }), jump(48),
	esses(2, 50), spiral(1, 80),
	rollers(2), switchback(-8, -1), run(84, -12),
	esses(3, 46), sweep(74, -6, -55), rollers(3),
	run(80, -10, { boostPad = true }), esses(2, 50),
	finishRun(),
	}),
}

return route
