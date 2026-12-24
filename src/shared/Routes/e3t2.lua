--!strict
-- Icebreaker

local Kit = require(script.Parent.Parent:WaitForChild("RouteKit"))
local run, sweep, esses, rollers, switchback, jump, loopSet, finishRun = Kit.run, Kit.sweep, Kit.esses, Kit.rollers, Kit.switchback, Kit.jump, Kit.loopSet, Kit.finishRun

local route: Kit.Route = {
	segments = Kit.chain({
	run(50, -10), run(60, -18, { boostPad = true }), jump(50),
	esses(2, 46), sweep(60, -14, -40),
	loopSet(105),
	esses(3, 48), rollers(3), jump(52), switchback(-9),
	run(80, -8, { boostPad = true }), esses(3, 50), sweep(74, -6, 60),
	rollers(2), jump(50), switchback(-10, -1),
	esses(3, 46), run(84, -12), esses(2, 50),
	finishRun(),
	}),
}

return route
