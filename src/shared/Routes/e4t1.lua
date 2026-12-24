--!strict
-- Tidepool Tumble

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, spiral, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.spiral, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(60, -8), sweep(90, -10, 50),
	rollers(2), esses(2, 54), run(70, -14, { boostPad = true }), jump(50),
	sweep(120, -7, -80), rollers(2), spiral(1.25, 85),
	run(90, -8), esses(3, 44), jump(48),
	switchback(-9, -1), run(80, -12, { boostPad = true }), rollers(3),
	sweep(110, -7, 70), jump(52), esses(2, 50),
	finishRun(),
	}),
}

return route
