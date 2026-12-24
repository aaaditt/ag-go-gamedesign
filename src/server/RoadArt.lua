--!strict
-- Everything you see of the road that isn't its shape. TrackGen lays the pieces rigs
-- drive on and lean against; this dresses them: surface, kerbs, rails, boost pads,
-- signs, ramps and loops. Gates, arches and supports are in RoadArtGates. It all goes into
-- chunks (LodChunks), so clients can put away the stretches they are far from.
--
-- Why the road has a skin: the driving pieces overlap by 2.5 studs. On a straight those
-- tops lie in exactly the same plane and flicker; on a downhill bend each piece is tilted
-- a little differently, so half of every piece's upright end stuck out facing the player,
-- and a low sun lit those ends far brighter than the road. So the driving pieces are
-- invisible, and the skin is laid like roof tiles: each tile starts just under the end of
-- the one before, which leaves no edge facing uphill. Straights are a single tile.

local Tracks = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Tracks"))
local Kit = require(script.Parent:WaitForChild("RoadArtKit"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))
local Gates = require(script.Parent:WaitForChild("RoadArtGates"))

type Step = Kit.Step
type Paint = Kit.Paint
export type Course = {
	def: Tracks.TrackDef,
	folder: Folder,
	steps: { Step },
	mainSteps: number, -- the steps after these are shortcuts
	forks: { { name: string, first: number, last: number } },
	pads: { { first: number, wide: boolean, width: number } }, -- the step each boost pad starts on
	start: CFrame,
	finish: CFrame,
}

local TOP = 1.5 -- the driving surface, above a piece's centre
local RAIL_TOP = 5.6
local SKIN_OVER = 3 -- how much wider than the road its skin is: it runs on under the rails
local RAIL_PIECE = 3 -- steps to one stripe of a rail, where it runs straight
local MAX_PIECE = 20 -- steps one long part may cover
local CHUNK = 40 -- steps of road whose decoration clients show and hide together
local FINE, BROAD = 2.6, 7 -- what counts as detail and as big (LodChunks.split)
local SLICE = 0.004 -- seconds of a frame that decorating may take
-- a long part cuts the corner on a curve; how far it may stray from the true line
local TILE_BOW, STRIP_BOW, KERB_BOW, LOOP_BOW = 0.08, 0.2, 0.15, 1
local POST_EVERY, DASH_EVERY, SIGN_EVERY, FLAG_EVERY, PIER_EVERY = 10, 9, 10, 11, 15
local PAD_STEPS = 3
local ARCH_GAP, ARCH_LATEST = 500, 700
local BOOST = Color3.fromRGB(255, 164, 52) -- the same in every world: orange chevrons mean speed
local M = Enum.Material

local RoadArt = {}

-- yields once the surface and the start are done: run it in a thread of its own
function RoadArt.dress(course: Course)
	local steps, theme = course.steps, course.def.theme
	local style = Kit.styleOf(theme.propStyle)
	local root = LodChunks.root(course.folder, "Dressing")
	local loose: { Folder } = {} -- per chunk, what has been drawn but not sent yet
	for c = 0, #steps // CHUNK do
		loose[c] = Instance.new("Folder")
	end
	local pen = Kit.pen(loose[0])
	local function drawAt(n: number)
		pen.folder = loose[n // CHUNK]
	end
	local pause = LodChunks.pacer(SLICE)
	local rng = Random.new(course.def.world * 100 + course.def.order)
	local dark = Kit.shade(style.frame.color, 0.8)
	local neon = function(color: Color3): Paint
		return { color = color, material = M.Neon }
	end

	local function joined(i: number): boolean -- does step i run straight into step i + 1?
		local a, b = steps[i], steps[i + 1]
		return a ~= nil and b ~= nil and a.run == b.run
	end

	-- a point where step i meets the next, x across and y up from the road's centre.
	-- Neighbouring pieces disagree a little there; the average makes strips continuous.
	local function joint(i: number, x: number, y: number): Vector3
		local before = steps[i] and steps[i].mid * Vector3.new(x, y, -steps[i].length / 2)
		local after = steps[i + 1] and steps[i + 1].mid * Vector3.new(x, y, steps[i + 1].length / 2)
		if before and after and joined(i) then
			return (before + after) / 2
		end
		return (before or after) :: Vector3
	end

	-- the start of step i, even when a gap lies before it
	local function startOf(i: number, x: number, y: number): Vector3
		return joined(i - 1) and joint(i - 1, x, y) or steps[i].mid * Vector3.new(x, y, steps[i].length / 2)
	end
	local function endOf(i: number, x: number, y: number): Vector3
		return joined(i) and joint(i, x, y) or steps[i].mid * Vector3.new(x, y, -steps[i].length / 2)
	end

	local function strip(name: string, a: number, b: number, x: number, y: number, width: number, height: number, look: Paint)
		local up = (steps[a].mid.UpVector + steps[b].mid.UpVector).Unit
		pen:bar(name, startOf(a, x, y), endOf(b, x, y), width, height, up, look, 0.1)
	end
	-- the same along an edge of the road, `out` studs past it, whatever its width does
	local function edge(name: string, a: number, b: number, side: number, out: number, y: number, width: number, height: number, look: Paint)
		local up = (steps[a].mid.UpVector + steps[b].mid.UpVector).Unit
		local before, after = steps[a - 1], steps[b + 1]
		local h0 = before and joined(a - 1) and (before.half + steps[a].half) / 2 or steps[a].half
		local h1 = after and joined(b) and (after.half + steps[b].half) / 2 or steps[b].half
		pen:bar(name, startOf(a, side * (h0 + out), y), endOf(b, side * (h1 + out), y), width, height, up, look, 0.1)
	end

	-- the last step one part starting at step `first` can cover, and how far it strays
	local function reachFrom(first: number, most: number, surface: boolean): (number, number)
		local a = steps[first]
		local last, strayed, long = first, 0, a.length
		while joined(last) and last - first + 1 < MAX_PIECE do
			local b = steps[last + 1]
			if a.half ~= b.half or a.open[1] ~= b.open[1] or a.open[2] ~= b.open[2] then
				break
			end
			if a.kind ~= b.kind or a.kerb ~= b.kerb or a.crest ~= b.crest or (surface and (a.yaw ~= 0 or b.yaw ~= 0 or a.roll ~= b.roll)) then
				break
			end
			local turned = math.abs(b.yaw) * (last + 1 - first) + math.abs(b.pitch - a.pitch) + math.abs(b.roll - a.roll) * 6
			local bow = math.rad(turned) * (long + b.length) / 8
			if bow > most then
				break
			end
			last, strayed, long = last + 1, bow, long + b.length
		end
		return last, strayed
	end

	-- ============ surface ============
	local skin: { CFrame } = {} -- per step: the tile on it
	local onPad: { [number]: boolean } = {}
	for _, pad in course.pads do
		for i = pad.first, pad.first + PAD_STEPS - 1 do
			onPad[i] = true
		end
	end

	-- how far tiles must reach past the joint after step i to close the outside of a bend,
	-- and how far the later one must dive so that its end stays covered across the width
	local function bend(i: number): number
		return joined(i) and math.rad(math.abs(steps[i].yaw + steps[i + 1].yaw) / 2) or 0
	end
	local function reach(i: number): number
		return 30 * math.tan(bend(i) / 2) + 0.15
	end
	local function dive(i: number): number
		return joined(i) and 0.06 + 36 * bend(i) * math.sin(math.rad(math.abs(steps[i + 1].pitch))) or 0.06
	end

	local i = 1
	local sunk = 0 -- how far under the true surface the previous tile ends
	while i <= #steps do
		local step = steps[i]
		local last, strayed = i, 0
		if step.curl > 0 then
			skin[i] = step.mid -- a pipe's own pieces are what you see
		elseif step.kind == "loop" then
			-- inside a loop every piece tips towards you, so its ends are always buried
			skin[i] = step.mid
			if not theme.ice then
				step.road.Material = M.DiamondPlate
			end
			step.road.Color = Kit.shade(theme.roadColor, 0.94)
		else
			last, strayed = reachFrom(i, TILE_BOW, true)
			local up = step.mid.UpVector
			local from = step.mid * Vector3.new(0, TOP, step.length / 2 + reach(i - 1)) - up * (sunk + dive(i - 1))
			local to = steps[last].mid * Vector3.new(0, TOP, -steps[last].length / 2 - reach(last)) - up * (0.015 + strayed)
			local look = { color = theme.roadColor, material = theme.roadMaterial }
			if step.crest or step.kind == "ramp" then
				look = style.deck
			end
			if not theme.ice then -- on a smooth pale sheet every tile would show
				look = { color = Kit.shade(look.color, rng:NextNumber(0.96, 1.04)), material = look.material }
			end
			drawAt(i)
			local tile = pen:block(
				"RoadSkin",
				Vector3.new(step.half * 2 + SKIN_OVER, 3, (to - from).Magnitude),
				CFrame.lookAt((from + to) / 2, to, up) * CFrame.new(0, -TOP, 0),
				look
			)
			sunk = 0.015 + strayed
			for k = i, last do
				skin[k] = tile.CFrame
				steps[k].road.Transparency = 1
			end
		end
		i = last + 1
	end

	-- a place on the visible surface of step n: z runs back from the middle of the step
	local function surface(n: number, x: number, y: number, z: number): CFrame
		local along = skin[n]:PointToObjectSpace(steps[n].mid * Vector3.new(0, 0, z)).Z
		return skin[n] * CFrame.new(x, TOP + y, along)
	end

	-- The rails rigs lean on are straight boxes that stick out past each other on a bend, so
	-- they are invisible too, and what you see runs from joint to joint.
	i = 1
	local painted = false
	while i <= #steps do
		local loop = steps[i].kind == "loop"
		-- in a loop every step has its own piece, or the corners would stand out like teeth
		local last = loop and i or math.min(reachFrom(i, STRIP_BOW, false), i + RAIL_PIECE - 1)
		painted = if loop then (i // RAIL_PIECE) % 2 == 0 else not painted
		drawAt(i)
		local look = { color = painted and theme.railColor or (loop and Kit.BRASS.color or style.rail.color), material = loop and M.Metal or style.rail.material }
		for n, side in { -1, 1 } do
			if not steps[i].open[n] then
				edge("RailFace", i, last, side, 0.85, RAIL_TOP / 2, 1.7, RAIL_TOP + 0.4, look)
			end
		end
		for k = i, last do
			for _, rail in steps[k].rails do
				rail.Transparency = 1
				rail.CastShadow = false
			end
		end
		i = last + 1
	end

	-- The surface and the start go out with the shape itself: they are the first things
	-- anybody sees. The rest may take a few frames, nearest the start first.
	for c, folder in loose do
		loose[c] = Instance.new("Folder")
		LodChunks.send(root, folder, "Big")
	end
	pen.folder = Instance.new("Folder")
	Gates.start(pen, style, theme, course.start, course.def.name)
	LodChunks.split(root, pen.folder, FINE, BROAD)
	task.wait()

	-- ============ kerbs, edge lines and rail caps ============
	i = 1
	local kerbStripe = false
	while i <= #steps do
		local a = steps[i]
		local last = reachFrom(i, a.kind == "loop" and LOOP_BOW or (a.kerb and KERB_BOW or STRIP_BOW), false)
		kerbStripe = not kerbStripe
		drawAt(i)
		if a.kind == "loop" then
			-- a big loop's pieces don't quite meet: iron behind them, so no sky shows through
			strip("LoopBack", i, last, 0, -TOP - 1, a.half * 2, 1, { color = Kit.shade(theme.roadColor, 0.72), material = M.SmoothPlastic })
		end
		for n, side in { -1, 1 } do
			if a.open[n] then
				continue
			end
			if a.kind == "loop" then
				-- the wheel's rim, and lamps running round it
				edge("LoopRim", i, last, side, 1.6, -2.4, 2, 5.4, kerbStripe and Kit.BRASS or style.frame)
				if kerbStripe == (side == 1) then
					pen:ball("LoopLamp", 1.6, steps[(i + last) // 2].mid * CFrame.new(side * (a.half + 0.75), RAIL_TOP + 0.6, 0), style.glow)
				end
			else
				edge("RailCap", i, last, side, 0.75, RAIL_TOP + 0.25, 3, 0.9, style.cap)
				if a.kerb then
					edge("Curb", i, last, side, -1.5, TOP + 0.15, 3, 1.2, { color = kerbStripe and style.kerb or style.kerb2, material = M.Concrete })
				else
					edge("EdgeLine", i, last, side, -1.6, TOP - 0.2, 1, 0.8, style.edge)
				end
			end
		end
		i = last + 1
		pause()
	end

	-- ============ per step: posts, centre marks, signs, flags ============
	local turnSteps, flagSide = 0, 1
	local function signBoard(n: number, side: number, way: string, chevrons: number)
		if steps[n].open[side == 1 and 2 or 1] then
			return
		end
		local at = steps[n].mid * CFrame.new(side * (steps[n].half + 3.3), 0, 0)
		pen:block("SignPost", Vector3.new(1.1, 16, 1.1), at * CFrame.new(0, 5.5, 0), style.frame)
		local face = at * CFrame.new(side * 2.6, 10.6, 0) * CFrame.Angles(0, math.rad(side * -8), 0)
		Kit.chevrons(pen:block("TurnSign", Vector3.new(11.5, 6.4, 0.6), face, style.board), chevrons, way, style.ink)
	end

	for n, step in steps do
		drawAt(n)
		pause()
		if step.curl > 0 then
			-- bands of light round the pipe, and arrows along its floor
			if n % 9 == 0 then
				local k, count = step.curl, 12
				for r = 1, count do
					local a = (r - 0.5 - count / 2) * step.arc * 2 / count * k
					local at = step.mid * CFrame.new(math.sin(a) / k, TOP + (1 - math.cos(a)) / k, 0) * CFrame.Angles(0, 0, a)
					local wide = math.tan(step.arc / count * k) * 2 / k + 0.2
					pen:block("PipeBand", Vector3.new(wide, 0.5, 1.2), at, neon(n % 18 == 0 and BOOST or style.glow))
					pen:block("PipeRib", Vector3.new(wide + 2, 2.4, 3), at * CFrame.new(0, -4, 0), style.frame)
				end
			end
			continue
		end
		if step.kind == "loop" then
			-- a run of arrows up the middle and a painted line down each side
			if n % 4 == 0 then
				for _, side in { -1, 1 } do
					pen:bar("LoopArrow", surface(n, side * 8, 0.1, step.length * 0.5).Position, surface(n, 0, 0.1, -step.length * 0.4).Position, 1.6, 0.3, skin[n].UpVector, neon(BOOST), 0.5)
				end
			end
			for _, side in { -1, 1 } do
				strip("LoopLine", n, n, side * 23, TOP - 0.3, 1.2, 0.9, { color = Kit.CREAM, material = M.SmoothPlastic })
			end
			if n % 6 == 0 then
				pen:block("LoopRib", Vector3.new(61, 3.4, 1.8), step.mid * CFrame.new(0, -TOP - 1.7, 0), style.frame)
			end
			continue
		end

		if n % POST_EVERY == 0 then
			for k, side in { -1, 1 } do
				if step.open[k] then
					continue
				end
				local at = step.mid * CFrame.new(side * (step.half + 2.3), 0, 0)
				pen:block("RailPost", Vector3.new(1.5, 8.4, 1.5), at * CFrame.new(0, 2.8, 0), style.post)
				if style.lamps and (n // POST_EVERY % 2 == 0) == (side == 1) then
					pen:ball("RailLamp", 1.8, at * CFrame.new(0, 7.8, 0), style.glow)
				end
			end
		end

		if step.kind == "road" and n % DASH_EVERY == 0 and not onPad[n] then
			if style.dashShape == "disc" then
				pen:drum("Dash", 0.3, 3, surface(n, 0, -0.08, 0), Vector3.yAxis, style.dash)
			elseif style.dashShape == "diamond" then
				pen:block("Dash", Vector3.new(2.6, 0.3, 2.6), surface(n, 0, -0.08, 0) * CFrame.Angles(0, math.rad(45), 0), style.dash)
			else
				pen:block("Dash", Vector3.new(1.8, 0.3, 6), surface(n, 0, -0.08, 0), style.dash)
			end
		end

		if theme.ice and step.kind == "road" and n % 2 == 0 and not onPad[n] then -- marks of other people's runners
			local x = rng:NextNumber(-22, 22)
			for k = 0, 1 do
				pen:block("Skate", Vector3.new(0.35, 0.3, rng:NextNumber(9, 16)), surface(n, x + k * 1.7, -0.1, 0) * CFrame.Angles(0, math.rad(rng:NextNumber(-5, 5)), 0), { color = Kit.shade(theme.roadColor, 1.16), material = M.SmoothPlastic })
			end
		end

		if step.kerb and step.kind == "road" then
			turnSteps += 1
			if turnSteps % SIGN_EVERY == 0 then
				-- left turns bend round the right-hand edge, so the board stands there
				local left = step.yaw > 0
				signBoard(n, left and 1 or -1, left and "left" or "right", 3)
			end
		end

		if n % FLAG_EVERY == 0 and not step.spiral and step.kind == "road" and math.abs(step.roll) < 25 and not (step.open[1] or step.open[2]) then
			flagSide = -flagSide
			local _, heading, _ = step.mid:ToOrientation()
			local base = CFrame.new((step.mid * CFrame.new(flagSide * (step.half + 4), 0, 0)).Position) * CFrame.fromOrientation(0, heading, 0)
			pen:block("FlagPole", Vector3.new(0.8, 27, 0.8), base * CFrame.new(0, 11.5, 0), style.frame)
			-- streams back up the course
			pen:pennant("Flag", 10, 5, base * CFrame.new(0, 21.5, 0.4) * CFrame.Angles(0, math.pi, 0), style.flags[(n // FLAG_EVERY) % #style.flags + 1])
		end
	end

	-- ============ boost pads ============
	-- Drawn on the road itself, piece by piece: the flat pad that rigs react to sinks into
	-- a road that changes slope beneath it.
	for _, pad in course.pads do
		drawAt(pad.first)
		local width = pad.width * (pad.wide and 0.98 or 1)
		local last = math.min(pad.first + PAD_STEPS - 1, #steps)
		local spread = math.min(pad.wide and 12 or 8, width / 2 - 2) -- narrow enough to read as arrows from a low camera
		for n = pad.first, last do
			local long = steps[n].length
			pen:block("PadPlate", Vector3.new(width, 0.4, long + 0.1), surface(n, 0, -0.02, 0), { color = Kit.INK.color, material = M.DiamondPlate })
			for _, side in { -1, 1 } do
				local tip = surface(n, 0, 0.22, -long * 0.4).Position
				local tail = surface(n, side * spread, 0.22, long * 0.4).Position
				pen:bar("PadChevron", tail, tip, 2, 0.3, skin[n].UpVector, neon(BOOST), 0.6)
			end
		end
		for _, side in pad.wide and {} or { -1, 1 } do -- ramps bend too sharply for a straight edge
			local from = surface(pad.first, side * width / 2, 0.15, steps[pad.first].length / 2).Position
			local to = surface(last, side * width / 2, 0.15, -steps[last].length / 2).Position
			pen:bar("PadFrame", from, to, 1, 0.8, skin[pad.first].UpVector, Kit.BRASS)
		end
		pen:block("PadFrame", Vector3.new(width + 1, 0.8, 1), surface(pad.first, 0, 0.1, steps[pad.first].length / 2), Kit.BRASS)
		pen:block("PadFrame", Vector3.new(width + 1, 0.8, 1), surface(last, 0, 0.1, -steps[last].length / 2), Kit.BRASS)
	end

	-- ============ shortcuts: a lit frame over the way in, and a post between the two ways ============
	for _, fork in course.forks do
		local first: number? = nil
		for n = fork.first, fork.last do
			if not steps[n].open[1] and not steps[n].open[2] then
				first = n
				break
			end
		end
		if first then
			drawAt(first)
			local step = steps[first]
			local at = CFrame.lookAlong(step.mid.Position, step.mid.LookVector * Vector3.new(1, 0, 1))
			for _, side in { -1, 1 } do
				pen:block("ForkPost", Vector3.new(2.4, 24, 2.4), at * CFrame.new(side * (step.half + 3), 10, 0), style.frame)
				pen:block("ForkGlow", Vector3.new(0.7, 17, 0.7), at * CFrame.new(side * (step.half + 1.6), 11, 1), neon(BOOST))
			end
			local board = pen:block("ForkBoard", Vector3.new(step.half * 2 + 9, 6.5, 1.4), at * CFrame.new(0, 24, 0), style.board)
			Kit.chevrons(board, 5, "up", BOOST)
			pen:block("ForkGlow", Vector3.new(step.half * 2 + 4, 0.7, 0.7), at * CFrame.new(0, 20, 1), neon(BOOST))
		end
	end

	-- ============ ramps: striped lip and landing, boards at the foot ============
	for n, step in steps do
		local lip = step.kind == "ramp" and not joined(n)
		local landing = n > 1 and steps[n - 1].kind == "ramp" and not joined(n - 1)
		if lip or landing then
			-- wraps over the edge, so it reads from the road and from the air
			drawAt(n)
			local z = lip and -step.length / 2 - 1 or step.length / 2 + 0.6
			local at = step.mid * CFrame.new(0, 0.1, z)
			local across = step.half * 2 + SKIN_OVER
			pen:block("Lip", Vector3.new(across, 3.4, 2.6), at, { color = Kit.CREAM, material = M.SmoothPlastic })
			for k = -1, 1 do
				pen:block("Lip", Vector3.new(across / 7, 3.5, 2.8), at * CFrame.new(k * across * 2 / 7, 0, 0), { color = theme.railColor, material = M.SmoothPlastic })
			end
		end
		if step.kind == "ramp" and (n == 1 or steps[n - 1].kind ~= "ramp") then
			drawAt(n)
			signBoard(n, -1, "up", 2)
			signBoard(n, 1, "up", 2)
		end
	end

	-- ============ cannons: a barrel round the ramp ============
	for n, step in steps do
		if step.cannon then
			drawAt(n)
			for back = 0, 5 do
				local ring = steps[math.max(n - back, 1)].mid * CFrame.new(0, 12, 0)
				local r = back == 0 and 37 or 35
				for k = 0, 15 do
					local a = math.rad(k * 22.5)
					local deep = steps[math.max(n - back, 1)].length + 0.4
					if math.sin(a) > -0.75 then -- open underneath, where the road is
						pen:block("CannonBarrel", Vector3.new(r * 0.41, back == 0 and 5 or 3, deep), ring * CFrame.Angles(0, 0, a) * CFrame.new(r, 0, 0) * CFrame.Angles(0, 0, math.rad(90)), back == 0 and Kit.BRASS or (back % 2 == 0 and style.frame or { color = Kit.shade(style.frame.color, 0.75), material = M.Metal }))
					end
					if back == 0 and k % 2 == 0 then
						pen:ball("CannonLamp", 2.6, ring * CFrame.Angles(0, 0, a) * CFrame.new(r - 2, 0, -deep / 2 - 0.6), BOOST)
					end
				end
			end
		end
	end

	-- ============ arches, supports, loop buttresses ============
	-- is another part of the course within `radius` sideways, and between these heights?
	local function crowded(n: number, at: Vector3, radius: number, below: number, above: number, sameLoop: boolean): boolean
		for j, other in steps do
			if math.abs(j - n) > 16 and not (sameLoop and other.kind == "loop" and math.abs(j - n) < 90) then
				local o = other.mid.Position
				local dx, dz = o.X - at.X, o.Z - at.Z
				if dx * dx + dz * dz < radius * radius and o.Y > at.Y - below and o.Y < at.Y + above then
					return true
				end
			end
		end
		return false
	end

	local total = 0
	for n = 1, course.mainSteps do
		total += steps[n].length
	end
	-- rigs fly after ramps and crests, and need a clear view of what's coming at speed
	local function clearRoad(n: number, ahead: number): boolean
		for k = math.max(1, n - 4), n + ahead do
			local s = steps[k]
			if not s or s.kind ~= "road" or s.spiral or s.crest or not joined(k) or s.half ~= 28 or math.abs(s.roll) > 16 or s.open[1] or s.open[2] then
				return false
			end
		end
		return not crowded(n, steps[n].mid.Position, 78, 20, 60, false)
	end

	local along, lastArch, sinceAir, arches, halfway = 0, 0, 1000, 0, false
	local level = CFrame.identity
	for n, step in steps do
		drawAt(n)
		pause()
		along += step.length
		sinceAir += step.length
		if step.kind == "ramp" or step.kind == "loop" then
			sinceAir = 0
		end
		local due = along - lastArch
		if n <= course.mainSteps and due > ARCH_GAP and sinceAir > 260 and total - along > 220 and (step.yaw == 0 or due > ARCH_LATEST) and clearRoad(n, 10) then
			lastArch = along
			arches += 1
			local ribs = arches % 3 == 2 and clearRoad(n + 16, 8)
			for k = 0, ribs and 4 or 0 do
				local mid = steps[n + k * 4].mid
				local _, heading, _ = mid:ToOrientation()
				level = CFrame.new((mid * CFrame.new(0, TOP, 0)).Position) * CFrame.fromOrientation(0, heading, 0)
				if ribs then
					Gates.rib(pen, style, level)
				else
					Gates.arch(pen, style, theme.propStyle, level)
				end
			end
			if not halfway and along > total * 0.42 then
				halfway = true
				Gates.banner(pen, style, level, "HALFWAY")
			end
		end

		if n % PIER_EVERY == 0 and not step.spiral and step.kind ~= "loop" and math.abs(step.roll) < 20 then
			local top = (step.mid * CFrame.new(0, -TOP - 0.1, 0)).Position
			if not crowded(n, top, 58, Gates.PIER_LENGTH + 10, 0, false) then
				local _, heading, _ = step.mid:ToOrientation()
				Gates.pier(pen, style, theme, CFrame.new(top) * CFrame.fromOrientation(0, heading, 0), step.pitch)
			end
		end

		-- two buttresses hold each loop where it is widest: the far side by its left edge,
		-- the near side by its right, which keeps both clear of the way in and out
		local nextStep = steps[n + 1]
		if step.kind == "loop" and nextStep then
			local here, there = step.mid.UpVector.Y, nextStep.mid.UpVector.Y
			local side = here > 0 and there <= 0 and -1 or (here <= 0 and there > 0 and 1 or 0)
			if side ~= 0 then
				local top = (step.mid * CFrame.new(side * (step.half + 10), 0, 0)).Position
				if not crowded(n, top, 36, 400, 0, true) then
					local right = step.mid.RightVector
					Gates.buttress(pen, style, CFrame.lookAt(top, top + Vector3.yAxis:Cross(right)))
				end
			end
		end
	end

	Gates.finish(pen, style, theme, course.finish)
	for c = 0, #steps // CHUNK do
		if root:GetAttribute("Leaving") then
			return
		end
		LodChunks.split(root, loose[c], FINE, BROAD)
		task.wait()
	end
end

return RoadArt
