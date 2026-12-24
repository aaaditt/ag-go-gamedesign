--!strict
-- What the road is made of, and what traffic has done to it: plank joints and nails in the
-- vale, tiles and grout in the canyon, seams of ice and swept snow on the glacier, ship's
-- boards and shells on the reef. Thin marks on the skin, seen from near by only.

local Kit = require(script.Parent:WaitForChild("RoadArtKit"))

type Paint = Kit.Paint
export type Ctx = {
	pen: Kit.Pen,
	style: Kit.Style,
	road: Color3,
	lane: number, -- half its width
	rng: Random,
	-- a place on step n: `over` studs above the skin, z runs back from its middle
	on: (n: number, x: number, over: number, z: number) -> CFrame,
}

local M = Enum.Material
local THICK = 0.3
local JOINT, INLAY = 0.25, 0.33 -- how high they lie; the lane is under both, the dashes over them

local Wear = {}

-- steps from one course of marks to the next
Wear.EVERY = { vale = 6, kiln = 5, lantern = 8, reef = 6 } :: { [string]: number }

local function plain(color: Color3): Paint
	return { color = color, material = M.SmoothPlastic }
end

local MARKS: { [string]: (Ctx, number, number, number) -> () } = {
	-- a joint right across, two nail heads beside it
	vale = function(ctx, n, half, count)
		local dark = plain(Kit.shade(ctx.road, 0.66))
		ctx.pen:block("Joint", Vector3.new(half * 2 - 9, THICK, 0.45), ctx.on(n, 0, JOINT - THICK / 2, 0), dark)
		for _, side in { -1, 1 } do
			local x = side * (count % 2 == 0 and ctx.lane - 2.4 or ctx.lane + 5)
			ctx.pen:drum("Nail", THICK, 0.9, ctx.on(n, x, INLAY - THICK / 2, side * 1.5), Vector3.yAxis, Kit.BRASS)
		end
	end,
	-- grout in running bond; now and then a tile that broke
	kiln = function(ctx, n, half, count)
		local grout = plain(Kit.shade(ctx.road, 0.7))
		ctx.pen:block("Joint", Vector3.new(half * 2 - 9, THICK, 0.5), ctx.on(n, 0, JOINT - THICK / 2, 0), grout)
		local x = count % 2 == 0 and ctx.lane + 6 or 4
		for _, side in { -1, 1 } do
			ctx.pen:block("Joint", Vector3.new(0.5, THICK, 27), ctx.on(n, side * x, JOINT - 0.03 - THICK / 2, -14.5), grout)
		end
		if count % 4 == 1 then
			local side = count % 8 == 1 and -1 or 1
			local turn = CFrame.Angles(0, ctx.rng:NextNumber(0.4, 0.9), 0)
			local at = ctx.on(n, side * (ctx.lane + 6), INLAY - THICK / 2, -12)
			local crack = plain(Kit.shade(ctx.road, 0.45))
			ctx.pen:block("Joint", Vector3.new(0.5, THICK, 9), at * turn, crack)
			ctx.pen:block("Joint", Vector3.new(0.4, THICK, 5), at * turn * CFrame.new(1.4, 0.02, 1) * CFrame.Angles(0, -1, 0), crack)
		end
	end,
	-- a crooked seam, and snow swept against the kerbs
	lantern = function(ctx, n, half, count)
		local seam = plain(Kit.shade(ctx.road, 1.5))
		local bend = ctx.rng:NextNumber(-0.22, 0.22)
		local mid = ctx.rng:NextNumber(-6, 6)
		for _, side in { -1, 1 } do
			local long = half - 5 - side * mid
			ctx.pen:block("Joint", Vector3.new(long, THICK, 0.5), ctx.on(n, mid, JOINT - THICK / 2, 0) * CFrame.Angles(0, bend * side, 0) * CFrame.new(side * long / 2, side * 0.01, 0), seam)
		end
		local side = count % 2 == 0 and 1 or -1
		local wide = ctx.rng:NextNumber(3.4, 5.6)
		local at = ctx.on(n, side * (half - 3.4 - wide / 2), INLAY - THICK / 2, -10)
		local snow: Paint = { color = Color3.fromRGB(228, 237, 250), material = M.Snow }
		ctx.pen:block("Drift", Vector3.new(wide, THICK, ctx.rng:NextNumber(10, 17)), at * CFrame.Angles(0, side * 0.07, 0), snow)
		ctx.pen:block("Drift", Vector3.new(wide * 0.6, THICK, 8), at * CFrame.new(side * wide * 0.2, 0.05, 8) * CFrame.Angles(0, side * -0.2, 0), snow)
	end,
	-- long boards with staggered ends, shells let into them
	reef = function(ctx, n, half, count)
		local dark = plain(Kit.shade(ctx.road, 0.62))
		local x = ctx.lane + (half - ctx.lane) * 0.4
		for _, side in { -1, 1 } do
			ctx.pen:block("Joint", Vector3.new(0.5, THICK, 24), ctx.on(n, side * x, JOINT - THICK / 2, 0), dark)
		end
		local side = count % 2 == 0 and 1 or -1
		ctx.pen:block("Joint", Vector3.new(half - 5 - x, THICK, 0.5), ctx.on(n, side * (x + half - 5) / 2, JOINT - 0.03 - THICK / 2, 4), dark)
		if count % 2 == 0 then
			local shell = ctx.on(n, side * -(x + 3.6), INLAY - THICK / 2, -3)
			ctx.pen:drum("Shell", THICK, 4.2, shell, Vector3.yAxis, plain(ctx.style.flags[1]))
			ctx.pen:drum("Shell", THICK, 2.6, shell * CFrame.new(0, 0.06, 0.7), Vector3.yAxis, plain(ctx.style.flags[3]))
		end
	end,
}

function Wear.course(ctx: Ctx, world: string, n: number, half: number, count: number)
	(MARKS[world] or MARKS.vale)(ctx, n, half, count)
end

return Wear
