--!strict
-- What holds up and frames the wild shapes (loops, funnels, pipes, plunges), a different
-- structure in every world so that you know where you are from the outline alone:
-- a mill wheel in the vale, brick arcades in the canyon, iron lattice hung with paper lanterns
-- on the glacier, a sea beast's bones on the reef.
--
-- Beside the road nothing stands nearer than ASIDE studs past its edge. Whatever rises
-- above a road's surface is asked about first (`free`), because in a coil the next turn is close.

local Kit = require(script.Parent:WaitForChild("RoadArtKit"))

type Paint = Kit.Paint
type Step = Kit.Step

export type Ctx = {
	pen: Kit.Pen,
	style: Kit.Style,
	world: string,
	sparse: boolean, -- a very long course: leave out what is least missed
	boost: Color3,
	free: (at: Vector3) -> boolean, -- clear of every road, and of the air over it
	-- a bar along the road from step a to b: `out` studs past its edge on that side, `y` over its middle
	edge: (name: string, a: number, b: number, side: number, out: number, y: number, width: number, height: number, look: Paint) -> (),
	strip: (name: string, a: number, b: number, x: number, y: number, width: number, height: number, look: Paint) -> (),
}

local M = Enum.Material
local WEDGE = Enum.PartType.Wedge
local UP = Vector3.yAxis
local INK, CREAM = Kit.INK, Kit.CREAM
local ASIDE = 7.6

local BONE: Paint = { color = Color3.fromRGB(240, 228, 214), material = M.Limestone }
local BONE_DARK: Paint = { color = Color3.fromRGB(206, 188, 190), material = M.Limestone }
local ICE: Paint = { color = Color3.fromRGB(196, 226, 250), material = M.Ice }
local BRICK_DARK: Paint = { color = Color3.fromRGB(118, 58, 46), material = M.Brick }
local TIMBER: Paint = { color = Color3.fromRGB(158, 106, 62), material = M.WoodPlanks }

local Wild = {}

local function neon(color: Color3): Paint
	return { color = color, material = M.Neon }
end
local function plain(color: Color3): Paint
	return { color = color, material = M.SmoothPlastic }
end

-- a beam between two spots, if there is room for it. `across` must not run along it.
local function beam(ctx: Ctx, name: string, from: Vector3, to: Vector3, width: number, height: number, across: Vector3, look: Paint): boolean
	if ctx.free(from) and ctx.free(to) and ctx.free((from + to) / 2) then
		ctx.pen:bar(name, from, to, width, height, across, look)
		return true
	end
	return false
end

-- the same with a sharp end
local function spike(ctx: Ctx, name: string, from: Vector3, to: Vector3, width: number, thick: number, across: Vector3, look: Paint)
	if ctx.free(from) and ctx.free(to) and ctx.free((from + to) / 2) then
		ctx.pen:block(name, Vector3.new(width, thick, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to, across), look, WEDGE)
	end
end

-- a paper lantern hanging upright
local function paper(ctx: Ctx, at: Vector3, wide: number, color: Color3)
	if ctx.free(at) and ctx.free(at - UP * wide) then
		ctx.pen:drum("Paper", wide * 1.15, wide, CFrame.new(at), UP, neon(color))
		if ctx.sparse then
			return
		end
		ctx.pen:drum("PaperCap", wide * 0.35, wide * 1.15, CFrame.new(at + UP * wide * 0.65), UP, INK)
	end
end

local function icicle(ctx: Ctx, at: Vector3, long: number, along: Vector3)
	spike(ctx, "Icicle", at, at - UP * long, 2.2, 2.2, math.abs(along.Y) > 0.9 and Vector3.xAxis or along, ICE)
end

-- ============ loops ============
Wild.LOOP_EVERY = { vale = 4, kiln = 6, lantern = 6, reef = 5 } :: { [string]: number }
-- how the arrows up a loop are spaced and spread, and how many steps its lane keeps a tone
Wild.LOOP_ARROWS = { vale = { 5, 8 }, kiln = { 8, 10 }, lantern = { 4, 5 }, reef = { 6, 10 } } :: { [string]: { number } }
Wild.LOOP_RUNGS = { vale = 3, kiln = 2, lantern = 6, reef = 5 } :: { [string]: number }

-- the parts that run on round the wheel, from step a to b
function Wild.loopRim(ctx: Ctx, a: number, b: number, odd: boolean)
	local style = ctx.style
	if ctx.world == "kiln" then
		-- a thick barrel vault of brick
		ctx.strip("LoopSpine", a, b, 0, -5.6, 42, 8, odd and style.pier or BRICK_DARK)
		for _, side in { -1, 1 } do
			ctx.edge("LoopRim", a, b, side, 3.1, 0, 3, 10, odd and style.trim or style.rail)
		end
	elseif ctx.world == "lantern" then
		-- two iron girders: thin chords with a zigzag between
		for _, side in { -1, 1 } do
			ctx.edge("LoopRim", a, b, side, 2.6, 1.6, 1.6, 2.6, ctx.style.trim)
		end
	elseif ctx.world == "reef" then
		if not ctx.sparse then
			ctx.strip("LoopSpine", a, b, 0, -4.4, 9, 5, odd and BONE or BONE_DARK)
		end
		for _, side in { -1, 1 } do
			ctx.edge("LoopRim", a, b, side, 2.5, odd and 0.4 or -1.4, 1.9, odd and 9 or 6, odd and style.trim or plain(style.flags[1]))
		end
	else
		-- a mill wheel: two wooden felloes at the road, a third far out under the paddles
		ctx.strip("LoopSpine", a, b, 0, -15, 12, 2.4, odd and style.frame or style.trim)
		for _, side in { -1, 1 } do
			ctx.edge("LoopRim", a, b, side, 2.6, -0.6, 2, 9, odd and TIMBER or style.cap)
		end
	end
end

-- the zigzag of the girders, from the start of step a to the end of step b
function Wild.lattice(ctx: Ctx, a: Step, b: Step, odd: boolean)
	if ctx.world ~= "lantern" then
		return
	end
	for _, side in { -1, 1 } do
		local x = side * (a.half + 2.6)
		local from = a.mid * Vector3.new(x, odd and 0 or -14.5, a.length / 2)
		local to = b.mid * Vector3.new(x, odd and -14.5 or 0, -b.length / 2)
		local low0, low1 = a.mid * Vector3.new(x, -15, a.length / 2), b.mid * Vector3.new(x, -15, -b.length / 2)
		if beam(ctx, "LoopRim", low0, low1, 1.4, 1.8, a.mid.RightVector, ctx.style.frame) then
			ctx.pen:bar("Lattice", from, to, 0.9, 0.9, a.mid.RightVector, ctx.style.frame)
		end
	end
end

-- what comes round every few steps; `count` goes up by one each time
function Wild.loopRib(ctx: Ctx, step: Step, count: number)
	local pen, style, at, half = ctx.pen, ctx.style, step.mid, step.half
	local look, right = at.LookVector, at.RightVector
	local even = count % 2 == 0
	-- where a coil comes down beside its own way in, nothing may hang below it
	for x = -1, 1 do
		if not (ctx.free(at * Vector3.new(x * (half + 11), -16, 0)) and ctx.free(at * Vector3.new(x * (half + 11), -6, 0))) then
			return
		end
	end
	if ctx.world == "kiln" then
		pen:block("Voussoir", Vector3.new(half * 2 + 11, 9, 9), at * CFrame.new(0, -11, 0), style.pier)
		for _, side in { -1, 1 } do
			local x = side * (half + ASIDE + 2.6)
			if ctx.free(at * Vector3.new(x - side * 2.6, 10, 0)) then
				pen:block("Voussoir", Vector3.new(5.4, 27, 9), at * CFrame.new(x, -3, 0), even and style.pier or BRICK_DARK)
				pen:block("Voussoir", Vector3.new(7, 2.4, 11), at * CFrame.new(x + side * 0.6, 11.4, 0), style.rail)
				pen:block("Vent", Vector3.new(2.4, 9, 9.6), at * CFrame.new(x, 3, 0), neon(even and ctx.boost or style.glow))
			end
		end
	elseif ctx.world == "lantern" then
		pen:bar("Lattice", at * Vector3.new(-half - 2.6, -14.8, 0), at * Vector3.new(half + 2.6, -14.8, 0), 1.4, 1.4, look, style.frame)
		for _, side in { -1, 1 } do
			local foot, hook = at * Vector3.new(side * (half + ASIDE), -9, 0), at * Vector3.new(side * (half + ASIDE + 3), 11, 0)
			if beam(ctx, "Lattice", foot, hook, 1, 1, look, style.frame) then
				paper(ctx, hook - UP * 3.4, even and 4.6 or 3.6, (even == (side == 1)) and style.glow or style.flags[1])
				if at.UpVector.Y < 0.4 then
					icicle(ctx, foot - UP * 0.4, even and 11 or 7, look)
				end
			end
		end
	elseif ctx.world == "reef" then
		pen:drum("Vertebra", 7, even and 15 or 12, at * CFrame.new(0, -9.4, 0), Vector3.zAxis, even and BONE or BONE_DARK)
		pen:bar("Bone", at * Vector3.new(-half - 8, -7.4, 0), at * Vector3.new(half + 8, -7.4, 0), 3.4, 3, look, BONE)
		spike(ctx, "Bone", at * Vector3.new(0, -14, 0), at * Vector3.new(0, even and -30 or -24, -5), 3.4, 6, right, even and BONE or neon(style.flags[1]))
		for _, side in { -1, 1 } do
			-- a rib curls up beside the road and in at its tip
			local knee = at * Vector3.new(side * (half + 11), 3, 0)
			if beam(ctx, "Bone", at * Vector3.new(side * (half + 8), -8, 0), knee, 3, 3, look, BONE) then
				spike(ctx, "Bone", knee, at * Vector3.new(side * (half + ASIDE), even and 19 or 15, -3), 2.6, 3, look, even and BONE or neon(style.glow))
			end
		end
	else
		-- a paddle board under the road, and its cheeks standing up on both sides
		local board = even and TIMBER or style.deck
		pen:block("Paddle", Vector3.new(half * 2 + 13, 11, 1.8), at * CFrame.new(0, -9.4, 0), board)
		for _, side in { -1, 1 } do
			local x = side * (half + ASIDE + 1.6)
			if ctx.free(at * Vector3.new(x - side * 1.6, even and 14 or 8, 0)) then
				pen:block("Paddle", Vector3.new(even and 7 or 5, even and 29 or 23, 1.8), at * CFrame.new(x + side * 1.8, even and -0.5 or -3.5, 0), even and board or plain(CREAM))
				if count % 4 == 0 then
					pen:ball("LoopLamp", 2.8, at * CFrame.new(x + side * 1.8, 15.6, 0), style.glow)
				end
			end
		end
	end
end

-- a tower at the side of a loop. `at` is level with the hub, X points across the road
function Wild.buttress(ctx: Ctx, at: CFrame)
	local pen, style = ctx.pen, ctx.style
	local TALL = 250
	if ctx.world == "kiln" then -- three tiers of brick, each wider
		for k, tier in { { 78, 11 }, { 84, 19 }, { 96, 29 } } do
			local top = k == 1 and 8 or k == 2 and -70 or -154
			pen:block("Buttress", Vector3.new(7, tier[1], tier[2]), at * CFrame.new(0, top - tier[1] / 2, 0), k % 2 == 1 and style.pier or BRICK_DARK)
			pen:block("Buttress", Vector3.new(8, 3, tier[2] + 3), at * CFrame.new(0, top, 0), style.cap)
		end
		pen:drum("Buttress", 13, 13, at, Vector3.xAxis, BRICK_DARK)
		pen:drum("Buttress", 13.6, 8, at, Vector3.xAxis, neon(style.glow))
	elseif ctx.world == "lantern" then -- a pylon
		for _, way in { -1, 1 } do
			pen:bar("Buttress", at * Vector3.new(0, 6, way * 3), at * Vector3.new(0, -TALL, way * 30), 2.2, 2.2, Vector3.xAxis, style.frame)
		end
		for k = 0, 4 do
			local y0, y1, way = -k * 46, -(k + 1) * 46, k % 2 == 0 and 1 or -1
			pen:bar("Buttress", at * Vector3.new(0, y0, way * (3.6 - y0 * 0.105)), at * Vector3.new(0, y1, -way * (3.6 - y1 * 0.105)), 1.4, 1.4, Vector3.xAxis, style.frame)
		end
		pen:drum("Buttress", 13, 7, at, Vector3.xAxis, style.trim)
	elseif ctx.world == "reef" then -- a stem of basalt with shelves of coral
		pen:drum("Buttress", TALL, 7, at * CFrame.new(0, -TALL / 2 + 6, 0), UP, style.pier)
		for k, wide in { 13, 20, 26 } do
			pen:block("Buttress", Vector3.new(7.4, 4, wide), at * CFrame.new(0, -k * 34 + 14, k % 2 * 8 - 4) * CFrame.Angles(k % 2 * 0.3 - 0.15, 0, 0), k % 2 == 1 and plain(style.flags[1]) or style.cap)
		end
		pen:drum("Buttress", 13, 12, at, Vector3.xAxis, BONE)
		pen:drum("Buttress", 13.8, 5, at, Vector3.xAxis, neon(style.glow))
	else -- a trestle of heavy timber
		for _, way in { -1, 1 } do
			pen:bar("Buttress", at * Vector3.new(0, 8, way * 2.5), at * Vector3.new(0, -TALL, way * 46), 5, 5, Vector3.xAxis, style.frame)
		end
		for k = 1, 3 do
			pen:block("Buttress", Vector3.new(3.4, 4, 12 + k * 21), at * CFrame.new(0, -k * 52, 0), TIMBER)
		end
		pen:drum("Buttress", 13, 11, at, Vector3.xAxis, Kit.BRASS)
		pen:drum("Buttress", 13.8, 5, at, Vector3.xAxis, INK)
	end
end

-- ============ steep bends: what stands along their tall outer lip ============
Wild.LIP_EVERY = { vale = 6, kiln = 8, lantern = 9, reef = 7 } :: { [string]: number }
-- how high the lip's stripes stand, one after the other, and how many steps each covers at most
Wild.LIP_TALL = { vale = { 13, 13 }, kiln = { 13.6, 10 }, lantern = { 11, 11 }, reef = { 13.6, 11.4 } } :: { [string]: { number } }
Wild.LIP_LONG = { vale = 2, kiln = 3, lantern = 5, reef = 2 } :: { [string]: number }

function Wild.lipLook(ctx: Ctx, odd: boolean): (Paint, Paint)
	local style = ctx.style
	if ctx.world == "kiln" then
		return odd and style.pier or style.rail, style.cap
	elseif ctx.world == "lantern" then
		return odd and ICE or style.rail, style.cap
	elseif ctx.world == "reef" then
		return odd and plain(style.flags[1]) or style.rail, odd and style.trim or BONE
	end
	return odd and TIMBER or plain(style.flags[1]), style.trim
end

-- `next` is the step where the following one stands, if the bend goes on till there
function Wild.lip(ctx: Ctx, step: Step, after: Step?, side: number, count: number)
	local pen, style, at = ctx.pen, ctx.style, step.mid
	local x = side * (step.half + ASIDE)
	local along = at.LookVector
	local right = at.RightVector
	local far = after and after.mid
	local even = count % 2 == 0
	if ctx.world == "kiln" then
		-- an arcade: brick piers joined by arches, a fire in every other one
		local pier = at * CFrame.new(x + side * 5, 4, 0)
		if not (ctx.free(pier * Vector3.new(0, 17, 0)) and ctx.free(pier.Position)) then
			return
		end
		pen:block("Arcade", Vector3.new(5, 38, 6), pier, style.pier)
		pen:block("Arcade", Vector3.new(6.6, 2, 8), pier * CFrame.new(0, 11.4, 0), style.rail)
		if far then
			local fx = side * (after :: Step).half + side * (ASIDE + 5)
			local a, b = at * Vector3.new(x + side * 5, 24, 0), far * Vector3.new(fx, 24, 0)
			local crown = (a + b) / 2 - at.UpVector * 2.4
			if beam(ctx, "Arcade", a, b, 5.6, 4.4, at.UpVector, style.pier) then
				beam(ctx, "Arcade", at * Vector3.new(x + side * 5, 14, 0), crown, 4.4, 3.4, right, BRICK_DARK)
				beam(ctx, "Arcade", far * Vector3.new(fx, 14, 0), crown, 4.4, 3.4, right, BRICK_DARK)
				if even then
					pen:ball("Vent", 4.6, CFrame.new((a + b) / 2 + at.UpVector * 5), style.glow)
				end
			end
		end
	elseif ctx.world == "lantern" then
		-- iron masts with a cable slung between, lanterns and icicles on it
		local foot, top = at * Vector3.new(x, -8, 0), at * Vector3.new(x + side * 2, 25, 0)
		if not beam(ctx, "Lattice", foot, top, 1.6, 1.6, along, style.frame) then
			return
		end
		paper(ctx, top + UP * 2.4, 5, even and style.glow or style.flags[1])
		if far then
			local b = far * Vector3.new(side * ((after :: Step).half + ASIDE + 2), 23, 0)
			local low = (top + b) / 2 - UP * 7
			if beam(ctx, "Lattice", top, low, 0.6, 0.6, UP, INK) and beam(ctx, "Lattice", low, b, 0.6, 0.6, UP, INK) then
				if even then
					paper(ctx, low - UP * 2.4, 3.4, style.flags[2])
				else
					icicle(ctx, low, 9, along)
				end
			end
		end
	elseif ctx.world == "reef" then
		-- great ribs that rise behind the lip and close over it
		local knee, shoulder = at * Vector3.new(x + side * 5, 8, 0), at * Vector3.new(x + side * 2.6, 25, -1)
		if beam(ctx, "Bone", at * Vector3.new(x, -10, 0), knee, 4, 4, along, BONE) and beam(ctx, "Bone", knee, shoulder, 3.4, 3.6, along, BONE) then
			spike(ctx, "Bone", shoulder, at * Vector3.new(side * (step.half - 5), 36, -4), 2.8, 3.4, along, BONE)
		end
		if far then
			local mid = (at * Vector3.new(x + side * 4, -2, 0) + far * Vector3.new(side * ((after :: Step).half + ASIDE + 4), -2, 0)) / 2
			spike(ctx, "Crystal", mid, mid + at.UpVector * (even and 25 or 18) + right * side * 4, 4, 4, along, even and neon(style.glow) or neon(style.flags[1]))
		end
	else
		-- mill timbers: tall posts, a handrail, and a bucket on every other one
		local top = even and 27 or 20
		if not beam(ctx, "Paddle", at * Vector3.new(x, -12, 0), at * Vector3.new(x + side * 2.5, top, 0), 2.6, 2.6, along, style.frame) then
			return
		end
		if even then
			local bucket = at * CFrame.new(x + side * 5, top - 3, 0) * CFrame.Angles(0, 0, side * -0.35)
			if ctx.free(bucket.Position) then
				pen:block("Paddle", Vector3.new(7, 7, 9), bucket, TIMBER)
				pen:block("Paddle", Vector3.new(7.6, 1.4, 9.6), bucket * CFrame.new(0, 1.6, 0), style.trim)
			end
		end
		if far then
			beam(ctx, "Paddle", at * Vector3.new(x + side * 1.6, 17, 0), far * Vector3.new(side * ((after :: Step).half + ASIDE + 1.6), 17, 0), 1.5, 2.2, at.UpVector, plain(CREAM))
		end
	end
end

-- ============ pipes ============
-- where stripe k on the wall lies at its t-th piece, counted in flats round the pipe; nil for
-- none. It may move half a flat from one piece to the next.
Wild.RIBBONS = { vale = 4, kiln = 4, lantern = 4, reef = 3 } :: { [string]: number }
function Wild.ribbon(world: string, k: number, t: number): number?
	if world == "kiln" then -- straight courses of long bricks, staggered
		return (t + k) % 2 == 0 and ({ 2.5, 5.5, 10.5, 13.5 })[k + 1] or nil
	elseif world == "lantern" then -- two one way and two the other: a net
		return k < 2 and t / 2 + k * 8 or -t / 2 + k * 8 + 4
	elseif world == "reef" then -- they swing to and fro like weed
		return k * 5 + math.abs(t % 14 - 7) / 2
	end
	return t / 2 + k * 4
end

-- a hoop round the pipe every few steps. `hub` is its axis, `r` its inside, `a` the half angle
-- its wall covers from straight down.
function Wild.pipeRib(ctx: Ctx, hub: CFrame, r: number, a: number, count: number)
	local pen, style = ctx.pen, ctx.style
	local even = count % 2 == 0
	local lamp = neon(even and ctx.boost or style.glow)
	if ctx.world == "kiln" then
		-- vents in the wall, brick teeth outside
		pen:ring("PipeBand", hub, r - 0.25, -a, a, 14, 0.5, 1.7, { lamp }, 2)
		pen:ring("PipeRib", hub, r + 3.2, -a, a, 11, even and 7 or 4.6, 7, { style.pier, style.pier, style.rail }, even and 2 or 1)
	elseif ctx.world == "lantern" then
		-- bulbs inside, a six-sided iron frame standing off the wall, lanterns below
		for k = 0, 7 do
			pen:ball("PipeBand", 2, hub * CFrame.Angles(0, 0, (k - 3.5) / 4 * a) * CFrame.new(0, -r + 0.6, 0), even and style.glow or style.flags[1])
		end
		pen:ring("PipeRib", hub, r + 7, -a, a, 6, 1.6, 1.8, { style.frame })
		for k = 0, ctx.sparse and -1 or 5 do
			local turn = hub * CFrame.Angles(0, 0, (k - 2.5) / 3 * a)
			pen:bar("Lattice", turn * Vector3.new(0, -r - 3, 0), turn * Vector3.new(0, -r - 7.4, 0), 1.2, 1.2, hub.LookVector, style.trim)
		end
	elseif ctx.world == "reef" then
		-- half a ring of light, one side and then the other; ribs that leave the belly open
		pen:ring("PipeBand", hub, r - 0.25, even and a * 0.08 or -a, even and a or -a * 0.08, 7, 0.5, 0.8, { lamp })
		for _, side in { -1, 1 } do
			for k = 0, 2 do
				pen:ring("PipeRib", hub, r + 3.1, side * a * (0.22 + k * 0.26), side * a * (0.48 + k * 0.26), 1, 5 - k * 1.2, 4 - k * 0.6, { BONE })
			end
			local tip = hub * CFrame.Angles(0, 0, side * a * 0.97)
			spike(ctx, "Bone", tip * Vector3.new(0, -r - 3, 0), tip * Vector3.new(side * -3, -r - (even and 20 or 13), 0), 3, 3.4, hub.LookVector, even and BONE or neon(style.flags[1]))
		end
	else
		-- a full ring of light, and heavy staves in a five-sided frame
		pen:ring("PipeBand", hub, r - 0.25, -a, a, math.max(7, math.ceil(a * 3.4)), 0.5, 0.7, { lamp }) -- thin: the rig drives right over it
		pen:ring("PipeRib", hub, r + 3.2, -a, a, 5, 3, 4, { even and TIMBER or style.frame })
	end
end

-- round its open end; `way` is 1 where that faces back up the road, else -1
function Wild.pipeMouth(ctx: Ctx, hub: CFrame, r: number, a: number, way: number)
	local pen, style = ctx.pen, ctx.style
	local function round(share: number): CFrame -- from -1 to 1 round the ring, Y inwards
		return hub * CFrame.Angles(0, 0, share * a)
	end
	if ctx.world == "kiln" then -- a brick arch, every other stone proud
		pen:ring("PipeMouth", hub, r, -a, a, 16, 6, 8, { style.pier, style.rail })
		pen:ring("PipeMouth", hub, r + 6, -a, a, 17, 6, 11, { BRICK_DARK }, 2)
		for k = 0, 7 do
			pen:block("Vent", Vector3.new(4.4, 2.6, 0.8), round((k - 3.5) / 4) * CFrame.new(0, -r - 3, way * 4.2), neon(k % 2 == 0 and ctx.boost or style.glow))
		end
	elseif ctx.world == "lantern" then -- an iron hexagon in a hexagon, strutted
		pen:ring("PipeMouth", hub, r, -a, a, 16, 2.4, 4, { style.cap })
		pen:ring("PipeMouth", hub, r + 14, -a, a, 6, 2, 2.4, { style.frame })
		for k = 0, 11 do
			local from, to = round((k - 5.8) / 6), round((k + (k % 2 == 0 and 1 or -1) * 0.5 - 5.8) / 6)
			pen:bar("Lattice", from * Vector3.new(0, -r - 2, 0), to * Vector3.new(0, -r - 15, 0), 1.2, 1.2, hub.LookVector, style.frame)
		end
		for k = 0, 5 do
			local hang = round((k - 2.5) / 3) * Vector3.new(0, -r - 19, way * 2)
			paper(ctx, hang, 5.4, k % 2 == 0 and style.glow or style.flags[1])
			if hang.Y > hub.Position.Y then
				icicle(ctx, hang - UP * 4 + hub.RightVector * 3, 10, hub.LookVector)
			end
		end
	elseif ctx.world == "reef" then -- jaws: a gum of shell and teeth all round
		pen:ring("PipeMouth", hub, r, -a, a, 16, 5, 6, { plain(style.flags[1]), style.rail })
		for k = 0, 14 do
			local on = round((k - 7) / 7.4)
			local long = k % 3 == 0 and 21 or k % 3 == 1 and 12 or 15
			spike(ctx, "Bone", on * Vector3.new(0, -r - 4, 0), on * Vector3.new(0, -r - 4 - long, way * 7), 5, 4.4, hub.LookVector, k % 3 == 0 and neon(style.glow) or BONE)
		end
	else -- a mill wheel on edge
		pen:ring("PipeMouth", hub, r, -a, a, 16, 4, 7, { style.trim, TIMBER })
		for k = 0, 10 do
			local on = round((k - 5) / 5.4)
			pen:block("Paddle", Vector3.new(2, k % 2 == 0 and 15 or 11, 11), on * CFrame.new(0, -r - (k % 2 == 0 and 11 or 9), 0), k % 2 == 0 and TIMBER or style.frame)
			if k % 2 == 1 then
				pen:ball("PipeLamp", 3, on * CFrame.new(0, -r - 16, 0), style.glow)
			end
		end
	end
end

-- ============ plunges ============
Wild.PLUNGE_EVERY = { vale = 5, kiln = 6, lantern = 5, reef = 4 } :: { [string]: number }
function Wild.plunge(ctx: Ctx, step: Step, side: number, count: number)
	local pen, style, at = ctx.pen, ctx.style, step.mid
	local x = side * (step.half + ASIDE)
	local even = count % 2 == 0
	local lamp = even and ctx.boost or style.glow
	if ctx.world == "kiln" then -- fire holes
		local pier = at * CFrame.new(x + side * 2.4, 1, 0)
		if ctx.free(pier * Vector3.new(0, 9, 0)) then
			pen:block("Voussoir", Vector3.new(5, 20, 8), pier, style.pier)
			pen:block("Voussoir", Vector3.new(6.4, 2.2, 9.6), pier * CFrame.new(0, 10, 0), style.rail)
			pen:block("Vent", Vector3.new(2.4, 7, 8.6), pier * CFrame.new(0, 3, 0), neon(lamp))
		end
	elseif ctx.world == "lantern" then
		local hook = at * Vector3.new(x + side * 3, 13, 0)
		if beam(ctx, "Lattice", at * Vector3.new(x, -5, 0), hook, 1.1, 1.1, at.LookVector, style.frame) then
			paper(ctx, hook - UP * 3.4, 4, even and style.glow or style.flags[1])
		end
	elseif ctx.world == "reef" then
		spike(ctx, even and "Crystal" or "Bone", at * Vector3.new(x, -6, 0), at * Vector3.new(x + side * 6, even and 17 or 11, 5), 3.6, 4, at.LookVector, even and neon(style.glow) or BONE)
	else -- the ladder of buckets that lifts the grain
		local board = at * CFrame.new(x + side * 2.6, 3, 0) * CFrame.Angles(even and 0.5 or -0.5, 0, 0)
		if ctx.free(board * Vector3.new(0, 7, 0)) then
			pen:block("Paddle", Vector3.new(5.4, 15, 1.8), board, even and TIMBER or plain(CREAM))
			pen:ball("PlungeLamp", 2.4, board * CFrame.new(0, 8.6, 0), lamp)
		end
	end
end

return Wild
