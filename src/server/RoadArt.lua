--!strict
-- Everything you see of the road that isn't its shape. TrackGen lays the pieces rigs
-- drive on and lean against; this dresses them: surface, kerbs, rails, boost pads,
-- signs, ramps and loops. Gates, arches and supports are in RoadArtGates, the frames of the
-- wild shapes in RoadArtWild, joints and other small marks in RoadArtWear. It all goes into
-- chunks (LodChunks), so clients can put away the stretches they are far from.
--
-- Why the road has a skin: the driving pieces overlap by 2.5 studs. On a straight those
-- tops lie in exactly the same plane and flicker; on a downhill bend each piece is tilted
-- a little differently, so half of every piece's upright end stuck out facing the player,
-- and a low sun lit those ends far brighter than the road. So the driving pieces are
-- invisible, and the skin is laid like roof tiles: each tile starts just under the end of
-- the one before, which leaves no edge facing uphill. Straights are a single tile.
-- Where the road rolls over sideways flat tiles would make stairs, so it is planked instead.
--
-- Paint goes on in thin layers. The skin lies SINK under the true surface and the lane, its
-- outlines, the scuffs and the marks each a little higher, so tyres touch what you see and no
-- two layers share a plane.

local Tracks = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Tracks"))
local Kit = require(script.Parent:WaitForChild("RoadArtKit"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))
local Gates = require(script.Parent:WaitForChild("RoadArtGates"))
local Wear = require(script.Parent:WaitForChild("RoadArtWear"))
local Wild = require(script.Parent:WaitForChild("RoadArtWild"))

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
	surfaced: boolean?, -- set once the surface, the rails, the lane and the start are out
}

local TOP = 1.5 -- the driving surface, above a piece's centre
local RAIL_TOP = 5.6
local SKIN_OVER = 3 -- how much wider than the road its skin is: it runs on under the rails
local RAIL_PIECE = 5 -- steps to one stripe of a rail, where it runs straight
local MAX_PIECE = 20 -- steps one long part may cover
local CHUNK = 40 -- steps of road whose decoration clients show and hide together
local FINE, BROAD = 2.6, 7 -- what counts as detail and as big (LodChunks.split)
local SLICE = 0.004 -- seconds of a frame that decorating may take
local SURFACE_SLICE = 0.008 -- the same for the surface, which somebody is waiting for
-- a long part cuts the corner on a curve; how far it may stray from the true line
local TILE_BOW, LANE_BOW, STRIP_BOW, KERB_BOW, LOOP_BOW = 0.08, 0.08, 0.42, 0.3, 1
local POST_EVERY, DASH_EVERY, SIGN_EVERY, FLAG_EVERY, PIER_EVERY = 14, 9, 10, 11, 15
local BAND_EVERY, HOOP_EVERY = 12, 12
local PAD_STEPS = 3
local ARCH_GAP, ARCH_LATEST = 500, 700
local BOOST = Color3.fromRGB(255, 164, 52) -- the same in every world: orange chevrons mean speed
local SINK, LANE, LINE, SCUFF, MARK = 0.18, 0.14, 0.29, 0.34, 0.42 -- how far under the surface the skin is, and what lies on it over the skin
local LANE_HALF = 11
local SHORT_COURSE, LONG_COURSE, VAST_COURSE = 930, 950, 1000 -- steps; longer ones go without some small things, to stay under about 5500 parts
local EDGE_WIDE = 4.8 -- the painted band beside the rails
local TWIST, TWIST_MOST = 0.35, 11 -- degrees: of roll a step from which it counts as rolling, and what one plank may cover
local PANEL_EVERY, PANEL_LONG = 260, 5 -- studs between painted panels; steps a panel takes
local PIPE_PANELS = 16 -- flat pieces round a pipe (TrackGen)
local M = Enum.Material

local RoadArt = {}

-- Yields: run it in a thread of its own. While it lays the surface the plain road under it is
-- already unseen, so show the course to nobody before `surfaced`.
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
	local pauseSurface = LodChunks.pacer(SURFACE_SLICE)
	local rng = Random.new(course.def.world * 100 + course.def.order)
	local neon = function(color: Color3): Paint
		return { color = color, material = M.Neon }
	end
	local plain = function(color: Color3): Paint
		return { color = color, material = M.SmoothPlastic }
	end
	local world = theme.propStyle
	if not Wild.LIP_EVERY[world] then
		world = "vale"
	end
	local thrifty, vast = #steps > LONG_COURSE, #steps > VAST_COURSE
	local stripBow = thrifty and STRIP_BOW * 1.5 or STRIP_BOW

	local onPad: { [number]: boolean } = {}
	for _, pad in course.pads do
		for i = pad.first, pad.first + PAD_STEPS - 1 do
			onPad[i] = true
		end
	end

	local function joined(i: number): boolean -- does step i run straight into step i + 1?
		local a, b = steps[i], steps[i + 1]
		return a ~= nil and b ~= nil and a.run == b.run
	end

	-- degrees the road rolls between step i and the next
	local function twist(i: number): number
		if not joined(i) or steps[i].kind == "loop" or steps[i + 1].kind == "loop" then
			return 0
		end
		return math.abs((steps[i + 1].roll - steps[i].roll + 180) % 360 - 180)
	end
	local function rolling(i: number): boolean
		return steps[i].kind == "road" and steps[i].curl == 0 and math.max(twist(i), twist(i - 1)) > TWIST
	end
	-- loops and pipes are driven on bare: is step i one, or the last before one?
	local function bare(i: number): boolean
		return steps[i] ~= nil and (steps[i].kind == "loop" or steps[i].curl > 0)
	end
	local function rising(i: number): boolean
		return joined(i) and bare(i + 1) and not bare(i)
	end
	-- a bend so steep you drive on its wall: which side its tall outer lip is on, or 0
	local function lipOf(i: number): number
		local s = steps[i]
		local lean = math.min(s.roll % 360, 360 - s.roll % 360)
		if s.kind ~= "road" or s.curl > 0 or lean < 20 or lean > 80 or math.abs(s.yaw) < 0.4 then
			return 0
		end
		return s.yaw > 0 and 1 or -1 -- left turns bend round the right-hand edge
	end
	-- how high the skin lies at the start and at the end of step i
	local function levelIn(i: number): number
		return bare(i) and 0 or -SINK
	end
	local function levelOut(i: number): number
		return (bare(i) or rising(i)) and 0 or -SINK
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
	-- half the road's width where step i begins and where it ends
	local function halfIn(i: number): number
		return joined(i - 1) and (steps[i - 1].half + steps[i].half) / 2 or steps[i].half
	end
	local function halfOut(i: number): number
		return joined(i) and (steps[i].half + steps[i + 1].half) / 2 or steps[i].half
	end
	-- paint on the skin from step a to b, `over` studs above it; it may drift across from x0 to x1
	local function painted(name: string, a: number, b: number, x0: number, x1: number, over: number, width: number, look: Paint)
		local up = (steps[a].mid.UpVector + steps[b].mid.UpVector).Unit
		local turned = math.rad(math.abs(steps[a].yaw + steps[b].yaw) / 2 * (b - a + 1)) -- closes the outside of a bend
		pen:bar(name, startOf(a, x0, TOP + levelIn(a) + over - 0.42), endOf(b, x1, TOP + levelOut(b) + over - 0.4), width, 0.8, up, look, 0.1 + width / 2 * turned)
	end
	-- the same along an edge of the road, `out` studs past it, whatever its width does
	local function edge(name: string, a: number, b: number, side: number, out: number, y: number, width: number, height: number, look: Paint)
		local up = (steps[a].mid.UpVector + steps[b].mid.UpVector).Unit
		local h0, h1 = halfIn(a), halfOut(b)
		local turned = math.rad(math.min(math.abs(steps[a].yaw + steps[b].yaw) / 2 * (b - a + 1), 16)) -- closes the outside of a bend
		pen:bar(name, startOf(a, side * (h0 + out), y), endOf(b, side * (h1 + out), y), width, height, up, look, 0.1 + width * math.tan(turned / 2))
	end

	-- half the lane's width on a road half of whose width is `half`
	local function laneHalf(half: number): number
		return math.min(LANE_HALF, half * 0.4)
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
			if not surface and lipOf(first) ~= lipOf(last + 1) then
				break
			end
			if rising(last + 1) or rolling(first) ~= rolling(last + 1) or (a.curl > 0) ~= (b.curl > 0) then
				break
			end
			if a.kind ~= b.kind or a.kerb ~= b.kerb or a.crest ~= b.crest or (surface and a.roll ~= b.roll) then
				break
			end
			-- a wide tile on a bend that also falls lifts its corners: only a little of that
			if surface and (a.yaw ~= 0 or b.yaw ~= 0) then
				local round = (math.abs(a.yaw) + math.abs(b.yaw)) / 2 * (last + 2 - first)
				if round > 7 or (a.half + 1) * math.rad(round / 2) * math.abs(math.sin(math.rad(b.pitch))) > 0.23 then
					break
				end
			end
			local turned = (surface and 0.4 or 1) * math.abs(b.yaw) * (last + 1 - first) + math.abs(b.pitch - a.pitch) + math.abs((b.roll - a.roll + 180) % 360 - 180) * 1.2
			local bow = math.rad(turned) * (long + b.length) / 8 -- of the arc
			if bow > most then
				break
			end
			last, strayed, long = last + 1, bow, long + b.length
		end
		return last, strayed
	end

	-- the same for paint: a bend sideways does it no harm, a bend up or down does
	local function laneFrom(first: number): number
		local a = steps[first]
		local last, long = first, 0
		local yaw, low, high = math.abs(a.yaw), a.pitch, a.pitch
		while joined(last) and last - first + 1 < MAX_PIECE do
			local b = steps[last + 1]
			yaw += math.abs(b.yaw)
			low, high = math.min(low, b.pitch), math.max(high, b.pitch)
			long += b.length
			if b.kind ~= a.kind or bare(last + 1) or rising(last + 1) or rolling(last + 1) or onPad[last + 1] or b.open[1] or b.open[2] or a.crest ~= b.crest then
				break
			end
			if yaw > (math.abs(a.pitch) > 10 and 6 or 10) or math.rad(high - low) * (long + a.length) / 8 > LANE_BOW then
				break
			end
			last += 1
		end
		return last
	end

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

	-- is `at` clear of every road and of the air over it? Under a road is fine.
	local function free(at: Vector3): boolean
		for _, s in steps do
			local d = at - s.mid.Position
			if s.curl == 0 and d.X * d.X + d.Y * d.Y + d.Z * d.Z < 2500 then
				local up, across = d:Dot(s.mid.UpVector), math.abs(d:Dot(s.mid.RightVector))
				if up > 0.5 and up < 24 and across < s.half + 6 and math.abs(d:Dot(s.mid.LookVector)) < s.length / 2 + 1 then
					return false
				end
			end
		end
		return true
	end

	-- ============ surface ============
	local skin: { CFrame } = {} -- per step: the tile on it

	-- how far tiles must reach past the joint after step i to close the outside of a bend,
	-- and how far the later one must dive so that its end stays covered across the width
	local function bend(i: number): number
		-- tiles cover two steps or more of a gentle bend, never more than 7 degrees
		return joined(i) and math.rad(math.min(math.abs(steps[i].yaw + steps[i + 1].yaw), 7)) or 0
	end
	local function reach(i: number): number
		return 30 * math.tan(bend(i) / 2) + 0.15
	end
	local function dive(i: number): number
		return joined(i) and 0.06 + 36 * bend(i) * math.sin(math.rad(math.abs(steps[i + 1].pitch))) or 0.06
	end

	local laneColor = style.lane
	local outline = plain(Kit.shade(style.edge.color, 0.92))
	local i = 1
	local sunk = 0 -- how far under the true surface the previous tile ends
	while i <= #steps do
		local step = steps[i]
		local last, strayed = i, 0
		if bare(i) then
			-- a pipe's or loop's own pieces are what you see: inside one every piece tips
			-- towards you, so its ends are always buried
			skin[i] = step.mid
			sunk = 0
		elseif rolling(i) then
			-- planks from joint to joint: each meets the next in its middle, so the twist is
			-- shared out in small steps. Their stripes show which way the road is turning.
			local turned = twist(i)
			while turned < TWIST_MOST and last - i < 5 and rolling(last + 1) and joined(last) and not rising(last + 1) and not rising(last) and steps[last + 1].kerb == step.kerb do
				last += 1
				turned += twist(last)
				if turned > TWIST_MOST then
					turned -= twist(last)
					last -= 1
					break
				end
			end
			drawAt(i)
			local up = (step.mid.UpVector + steps[last].mid.UpVector).Unit
			local h0, h1 = halfIn(i), halfOut(last)
			local y0, y1 = TOP - 1 + levelIn(i) - 0.05, TOP - 1 + levelOut(last)
			local yaw = math.rad(math.abs(step.yaw) * (last - i + 1))
			-- the lane, the road and the painted edge are as wide as on flat road, so all three
			-- run on without a step
			local lane0, lane1 = laneHalf(h0), laneHalf(h1)
			local rim0, rim1 = h0 - EDGE_WIDE, h1 - EDGE_WIDE
			for _, side in { -1, 1 } do
				for k, plank in {
					{ 0, 0, lane0, lane1 },
					{ lane0, lane1, rim0, rim1 },
					{ rim0, rim1, h0 + SKIN_OVER / 2, h1 + SKIN_OVER / 2 },
				} do
					local wide = math.max(plank[3] - plank[1], plank[4] - plank[2])
					local look = k == 1 and plain(laneColor) or k == 2 and { color = theme.roadColor, material = style.surface } or style.edge
					-- it starts lower than the last one ends by as much as its corner sticks up
					local under = wide / 2 * math.sin(math.rad(turned + twist(i - 1)) / 2)
					pen:bar("RoadSkin", startOf(i, side * (plank[1] + plank[3]) / 2, y0 - under), endOf(last, side * (plank[2] + plank[4]) / 2, y1), wide + 0.25, 2, up, look, 0.15 + wide / 2 * yaw)
				end
				if #steps < SHORT_COURSE then -- as on the lane elsewhere
					painted("LaneLine", i, last, side * lane0, side * lane1, LINE, 1.1, outline)
				end
			end
			sunk = 0
			for k = i, last do
				skin[k] = steps[k].mid
				steps[k].road.Transparency = 1
			end
		else
			last, strayed = reachFrom(i, TILE_BOW, true)
			local up = step.mid.UpVector
			local from = step.mid * Vector3.new(0, TOP, step.length / 2 + reach(i - 1)) + up * (levelIn(i) - sunk - dive(i - 1))
			local to = steps[last].mid * Vector3.new(0, TOP, -steps[last].length / 2 - reach(last)) + up * (levelOut(last) - 0.015 - strayed)
			local look = { color = theme.roadColor, material = style.surface }
			if step.kind == "ramp" then
				look = style.deck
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
				skin[k] = tile.CFrame * CFrame.new(0, SINK, 0)
				steps[k].road.Transparency = 1
			end
		end
		i = last + 1
		pauseSurface()
	end

	-- a place on the visible surface of step n: z runs back from the middle of the step
	local function surface(n: number, x: number, y: number, z: number): CFrame
		local along = skin[n]:PointToObjectSpace(steps[n].mid * Vector3.new(0, 0, z)).Z
		return skin[n] * CFrame.new(x, TOP + y, along)
	end

	-- in a loop: the next step too, if it is the second of a pair
	local function pair(n: number): number
		return n % 2 == 0 and joined(n) and steps[n + 1].kind == "loop" and n + 1 or n
	end

	-- The rails rigs lean on are straight boxes that stick out past each other on a bend, so
	-- they are invisible too, and what you see runs from joint to joint.
	i = 1
	local striped = false
	local lipLong = Wild.LIP_LONG[world]
	local frame: Wild.Ctx = {
		pen = pen,
		style = style,
		world = world,
		sparse = vast,
		boost = BOOST,
		free = free,
		edge = edge,
		strip = strip,
	}
	while i <= #steps do
		if steps[i].curl > 0 then
			i += 1 -- a pipe has none
			continue
		end
		local loop = steps[i].kind == "loop"
		-- in a loop never more than two steps, or the corners would stand out like teeth
		local lip = lipOf(i)
		local last = loop and pair(i) or math.min(reachFrom(i, stripBow, false), i + (lip ~= 0 and lipLong or vast and RAIL_PIECE * 2 or RAIL_PIECE) - 1)
		striped = if loop then (i // 4) % 2 == 0 else not striped
		drawAt(i)
		local look = striped and { color = theme.railColor, material = M.SmoothPlastic } or style.rail
		for n, side in { -1, 1 } do
			if not steps[i].open[n] then
				if side == lip then
					local wall, cap = Wild.lipLook(frame, striped)
					local tall = Wild.LIP_TALL[world][striped and 1 or 2]
					edge("OuterLip", i, last, side, 0.85, tall / 2, striped and 1.9 or 1.7, tall + 0.4, wall)
					edge("RailCap", i, last, side, 0.75, tall + 0.25, striped and 3 or 2.8, 0.9, cap)
				else
					edge("RailFace", i, last, side, 0.85, RAIL_TOP / 2, 1.7, RAIL_TOP + 0.4, look)
				end
			end
		end
		for k = i, last do
			for _, rail in steps[k].rails do
				rail.Transparency = 1
				rail.CastShadow = false
			end
		end
		i = last + 1
		pauseSurface()
	end

	-- where everybody drives: towards the inside of a bend
	local rungs = Wild.LOOP_RUNGS[world]
	local function worn(n: number): number
		local sum = 0
		for k = n - 6, n + 6 do
			sum += steps[k] and steps[k].run == steps[n].run and steps[k].yaw or 0
		end
		return math.clamp(sum / 13 * -4, -7, 7)
	end
	i = 1
	while i <= #steps do
		local step = steps[i]
		if step.curl > 0 or step.kind == "ramp" or rolling(i) or onPad[i] or ((step.open[1] or step.open[2]) and step.kind == "road") then
			i += 1
			continue
		end
		pauseSurface()
		drawAt(i)
		if step.kind == "loop" then
			-- rungs of two tones, so you see how fast it turns; the edges run on in one piece
			painted("RoadLane", i, i, 0, 0, LANE, LANE_HALF * 2, plain((i // rungs) % 2 == 0 and laneColor or Kit.shade(laneColor, 1.16)))
			if pair(i) > i or pair(i - 1) < i then
				for _, side in { -1, 1 } do
					painted("EdgeLine", i, pair(i), side * (step.half - 2.4), side * (step.half - 2.4), LANE, 4.4, style.edge)
					painted("LaneLine", i, pair(i), side * LANE_HALF, side * LANE_HALF, LINE, 1.1, outline)
				end
			end
			i += 1
			continue
		end
		local last = laneFrom(i)
		local color = step.fork and style.flags[3] or laneColor -- a shortcut's is golden
		local wide = laneHalf(step.half)
		painted("RoadLane", i, last, 0, 0, LANE, wide * 2, plain(color))
		-- an outline on both sides, from joint to joint: it hides the corners of the lane's
		-- pieces, which stick out on the inside of a bend
		local h0, h1 = laneHalf(halfIn(i)), laneHalf(halfOut(last))
		for _, side in { -1, 1 } do
			painted("LaneLine", i, last, side * h0, side * h1, LINE, 1.1, outline)
		end
		i = last + 1
	end

	-- The surface and the start go out before anybody may come here: they are the first
	-- things anybody sees. The rest follows, nearest the start first.
	for c, folder in loose do
		loose[c] = Instance.new("Folder")
		LodChunks.send(root, folder, "Big")
		pauseSurface()
	end
	pen.folder = Instance.new("Folder")
	Gates.start(pen, style, theme, course.start, course.def.name)
	LodChunks.split(root, pen.folder, FINE, BROAD)
	course.surfaced = true
	task.wait()

	-- ============ kerbs, edge lines and rail caps ============
	i = 1
	local kerbStripe = false
	while i <= #steps do
		local a = steps[i]
		if a.curl > 0 then
			i += 1
			continue
		end
		local last = reachFrom(i, a.kind == "loop" and LOOP_BOW or (a.kerb and KERB_BOW or stripBow), false)
		kerbStripe = not kerbStripe
		drawAt(i)
		if a.kind == "loop" then
			Wild.loopRim(frame, i, last, kerbStripe)
			Wild.lattice(frame, a, steps[last], kerbStripe)
			i = last + 1
			pause()
			continue
		end
		for n, side in { -1, 1 } do
			if a.open[n] then
				continue
			end
			if side ~= lipOf(i) then -- a lip has its cap already
				edge("RailCap", i, last, side, 0.75, RAIL_TOP + 0.25, 3, 0.9, style.cap)
			end
			if a.kerb then
				-- one colour a hair higher than the other, for they overlap on the inside of a bend
				edge("Curb", i, last, side, -1.9, TOP + (kerbStripe and 0.15 or 0.11), 3.8, 1.2, plain(kerbStripe and style.kerb or style.kerb2))
				if not vast and side * a.yaw < 0 and not rolling(i) then
					-- the road's tiles meet in small steps on a bend; a clean line where the kerb
					-- on its inside stands on them
					edge("EdgeLine", i, last, side, -4.2, TOP - 0.36, 2, 0.8, style.edge)
				end
			elseif not rolling(i) then -- the outer planks are that already
				edge("EdgeLine", i, last, side, -EDGE_WIDE / 2, TOP - 0.36, EDGE_WIDE, 0.8, style.edge)
			end
		end
		i = last + 1
		pause()
	end

	-- ============ painted panels: one big picture on the road every few hundred studs ============
	local onPanel: { [number]: boolean } = {}
	local sincePanel, shown = PANEL_EVERY * 0.6, 0
	for n = 1, course.mainSteps do
		sincePanel += steps[n].length
		local fits = sincePanel > PANEL_EVERY
		for k = n - 1, n + PANEL_LONG do
			local at = steps[k]
			fits = fits and at ~= nil and at.kind == "road" and at.run == steps[n].run and math.abs(at.yaw) < 0.05 and at.half == steps[n].half and not onPad[k] and not rolling(k) and not bare(k) and not rising(k) and not at.open[1] and not at.open[2] and math.abs(at.pitch - steps[n].pitch) < 1.6
		end
		if fits then
			sincePanel = 0
			shown += 1
			for k = n, n + PANEL_LONG - 1 do
				onPanel[k] = true
			end
			drawAt(n)
			local last = n + PANEL_LONG - 1
			local from, to = startOf(n, 0, TOP - SINK), endOf(last, 0, TOP - SINK)
			local middle = CFrame.lookAt((from + to) / 2, to, steps[n + PANEL_LONG // 2].mid.UpVector)
			Gates.motif(pen, theme.propStyle, style, middle, steps[n].half - 5, MARK, shown)
		end
	end
	pause()

	-- ============ joints, and the scuffs of everybody before you ============
	local wear: Wear.Ctx = {
		pen = pen,
		style = style,
		road = theme.roadColor,
		lane = LANE_HALF,
		rng = rng,
		on = function(n: number, x: number, over: number, z: number): CFrame
			return surface(n, x, over - SINK, z)
		end,
	}
	local function smooth(n: number): boolean -- plain road, with nothing painted on it
		local s = steps[n]
		return s ~= nil and s.kind == "road" and not bare(n) and not rolling(n) and not onPad[n] and not onPanel[n] and not s.open[1] and not s.open[2]
	end
	local courseEvery = Wear.EVERY[world] + (vast and 8 or thrifty and 3 or 0)
	local scuffed = -100
	for n, step in steps do
		drawAt(n)
		if n % courseEvery == 0 and smooth(n) and smooth(n - 1) and smooth(n - 2) and smooth(n + 1) and smooth(n + 2) and smooth(n + 3) and step.half > 16 then
			Wear.course(wear, world, n, step.half, n // courseEvery)
			pause()
		end
		-- two streaks of rubber where a bend is taken, in pieces from joint to joint
		local line = worn(n)
		if n - scuffed >= (vast and 9 or thrifty and 7 or 5) and math.abs(line) > 2 and smooth(n) and smooth(n + 1) and joined(n) and math.abs(steps[n + 1].pitch - step.pitch) < 1 then
			scuffed = n
			for _, side in { -1, 1 } do
				painted("Scuff", n, n + 1, line + side * 1.9, worn(n + 1) + side * 1.9, SCUFF, side == 1 and 1 or 0.7, plain(Kit.shade(step.fork and style.flags[3] or laneColor, 0.74)))
			end
		end
	end
	pause()

	-- ============ pipes: ribbons winding round the walls, finished lips, a proud mouth ============
	-- a spot on the wall where step n begins: u runs from 0 to PIPE_PANELS over the flat pieces
	-- round it. Also which way is inwards there.
	local function wall(n: number, u: number, facet: number, over: number): (Vector3, Vector3)
		local step = steps[n]
		local r, each = 1 / step.curl, step.arc * 2 / PIPE_PANELS
		local a = (facet + 0.5 - PIPE_PANELS / 2) * each * step.curl
		local across = (u - facet - 0.5) * 2 * math.tan(each * step.curl / 2) * r
		local at = step.mid * CFrame.new(math.sin(a) * r, TOP + (1 - math.cos(a)) * r, step.length / 2) * CFrame.Angles(0, 0, a)
		return at * Vector3.new(across, over, 0), at.UpVector
	end
	local RIBBON = 3 -- steps to one piece; two pieces cross one flat of the wall
	for n, step in steps do
		if step.curl <= 0 then
			continue
		end
		local till = n + RIBBON
		if n % RIBBON == 0 and steps[till] and steps[till].curl > 0 and steps[till].run == step.run then
			drawAt(n)
			pause()
			local t = n // RIBBON
			for k = 0, Wild.RIBBONS[world] - 1 do
				local here = Wild.ribbon(world, k, t)
				if not here then
					continue
				end
				local move = (Wild.ribbon(world, k, t + 1) or here) - here
				local low = math.min(here, here + move) % PIPE_PANELS
				local u, facet = low + math.max(-move, 0), low // 1
				if facet == PIPE_PANELS // 2 or facet == PIPE_PANELS // 2 - 1 then
					continue -- not over the lane on the floor
				end
				local over = move < 0 and -0.02 or -0.15 -- where two cross
				local from, inward = wall(n, u, facet, over)
				local to = wall(till, u + move, facet, over)
				local lift = 0 -- where the wall bulges between the two, over the bulge
				for between = 1, RIBBON - 1 do
					local share = between / RIBBON
					local real = wall(n + between, u + move * share, facet, over)
					lift = math.max(lift, (real - from:Lerp(to, share)):Dot(inward))
				end
				from, to = from + inward * lift, to + inward * lift
				pen:bar("PipeRibbon", from, to, 4, 0.6, inward, k % 2 == 0 and plain(theme.railColor) or style.edge, 1)
			end
			if step.arc * step.curl < 2.9 then -- not closed: a painted lip along both edges
				for k = 0, 1 do
					local facet = k * (PIPE_PANELS - 1)
					local from, inward = wall(n, k * PIPE_PANELS, facet, -0.9)
					local to = wall(till, k * PIPE_PANELS, facet, -0.9)
					pen:bar("PipeLip", from, to, 2.4, 4.4, inward, (n // RIBBON) % 2 == 0 and style.trim or style.rail, 0.3)
					if (n // RIBBON) % 2 == 0 then
						pen:ball("PipeLamp", 1.8, CFrame.new(from + inward * 2), style.glow)
					end
				end
			end
		end
		-- the mouth: where it is as good as shut, seen from both sides
		local function tight(k: number): boolean
			local at = steps[k]
			return at ~= nil and at.run == step.run and at.curl * at.arc > 2.75
		end
		if tight(n) and (not tight(n - 1) or not tight(n + 1)) then
			drawAt(n)
			local hub = step.mid * CFrame.new(0, TOP + 1 / step.curl, 0)
			local way = tight(n + 1) and 1 or -1 -- it flares outwards
			Wild.pipeMouth(frame, hub, 1 / step.curl + 3.1, step.arc * step.curl, way)
		end
	end

	-- ============ rolling over, steep banks and plunges ============
	local plungeEvery, lipEvery = Wild.PLUNGE_EVERY[world], Wild.LIP_EVERY[world]
	for n, step in steps do
		if step.kind ~= "road" or step.curl > 0 then
			continue
		end
		drawAt(n)
		local lean = math.min(step.roll % 360, 360 - step.roll % 360) -- 0 upright, 180 on its head
		local lip = lipOf(n)
		if lean > 60 and n % (thrifty and HOOP_EVERY + 6 or HOOP_EVERY) == 0 and math.abs(step.yaw) < 0.5 and not crowded(n, step.mid.Position, 44, 44, 44, false) then
			-- hoops round the road: they stand still while it turns inside them
			local hub = step.mid * CFrame.Angles(0, 0, math.rad(-step.roll))
			pen:ring("Hoop", hub, 40, 0, math.pi * 2, 12, 2.6, 3, { style.trim, style.rail })
			for k = 0, 3 do
				pen:ball("HoopLamp", 3, hub * CFrame.Angles(0, 0, math.rad(45 + k * 90)) * CFrame.new(0, -38.6, 0), k % 2 == 0 and BOOST or style.glow)
			end
		end
		-- a bend you drive on the wall of: arrows along it
		if lip ~= 0 and n % (thrifty and 12 or 8) == 0 and not onPad[n] then
			local x = lip * step.half * 0.62
			for _, side in { -1, 1 } do
				pen:bar("BankArrow", surface(n, x + side * 4.5, -0.2, step.length * 0.5).Position, surface(n, x, -0.2, -step.length * 0.4).Position, 1.8, 0.4, step.mid.UpVector, plain(Kit.CREAM), 0.6)
			end
		end
		if step.pitch < -28 and n % plungeEvery == 0 then
			for k, side in { -1, 1 } do
				if not step.open[k] then
					Wild.plunge(frame, step, side, n // plungeEvery)
				end
			end
		end
		if lip ~= 0 and n % lipEvery == 0 and not step.open[lip == 1 and 2 or 1] then
			local after = steps[n + lipEvery]
			if after and (after.run ~= step.run or lipOf(n + lipEvery) ~= lip) then
				after = nil
			end
			Wild.lip(frame, step, after, lip, n // lipEvery)
			pause()
		end
	end
	-- where the road drops away: a lit frame before the edge, arrows over it
	for n, step in steps do
		local before = steps[n - 1]
		if step.kind == "road" and joined(n - 1) and before.kind == "road" and step.pitch <= -20 and before.pitch > -20 then
			local far = steps[math.min(n + 8, #steps)]
			if far.run == step.run and far.pitch < -38 then
				local at = steps[math.max(n - 6, 1)]
				if at.run == step.run and not crowded(n, at.mid.Position, 40, 0, 46, false) then
					local _, heading, _ = at.mid:ToOrientation()
					drawAt(n)
					Gates.warning(pen, style, CFrame.new((at.mid * CFrame.new(0, TOP, 0)).Position) * CFrame.fromOrientation(0, heading, 0), at.half, BOOST)
				end
				for k = n - 4, n + 8, 3 do
					local on = steps[k]
					if on and on.run == step.run and not onPad[k] then
						for _, side in { -1, 1 } do
							pen:bar("PlungeArrow", surface(k, side * 9, 0, on.length * 0.5).Position, surface(k, 0, 0, -on.length * 0.4).Position, 2.2, 0.4, skin[k].UpVector, neon(style.glow), 0.6)
						end
					end
				end
			end
		end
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

	local postEvery = vast and POST_EVERY + 8 or POST_EVERY
	local arrows, loopEvery = Wild.LOOP_ARROWS[world], Wild.LOOP_EVERY[world]
	for n, step in steps do
		drawAt(n)
		pause()
		if step.curl > 0 then
			if n % BAND_EVERY == 0 then -- light inside, a rib outside, an arrow on the floor
				local r = 1 / step.curl
				Wild.pipeRib(frame, step.mid * CFrame.new(0, TOP + r, 0), r, step.arc * step.curl, n // BAND_EVERY)
			elseif n % BAND_EVERY == BAND_EVERY // 2 then
				local tip = step.mid * Vector3.new(0, TOP + 0.2, -3)
				for _, side in { -1, 1 } do
					pen:bar("PipeArrow", step.mid * Vector3.new(side * 5.5, TOP + 0.2, 3), tip, 1.6, 0.3, step.mid.UpVector, plain(Kit.CREAM), 0.5)
				end
			end
			continue
		end
		if step.kind == "loop" then
			if n % arrows[1] == 0 then
				for _, side in { -1, 1 } do
					pen:bar("LoopArrow", surface(n, side * arrows[2], 0.24, step.length * 0.5).Position, surface(n, 0, 0.24, -step.length * 0.4).Position, 1.6, 0.3, skin[n].UpVector, neon(BOOST), 0.5)
				end
			end
			if n % loopEvery == 0 then
				Wild.loopRib(frame, step, n // loopEvery)
			end
			continue
		end

		if n % postEvery == 0 then
			for k, side in { -1, 1 } do
				if step.open[k] then
					continue
				end
				local at = step.mid * CFrame.new(side * (step.half + 2.3), 0, 0)
				pen:block("RailPost", Vector3.new(1.5, 8.4, 1.5), at * CFrame.new(0, 2.8, 0), style.post)
				if style.lamps and (n // postEvery % 2 == 0) == (side == 1) then
					pen:ball("RailLamp", 1.8, at * CFrame.new(0, 7.8, 0), style.glow)
				end
			end
		end

		if step.kind == "road" and n % (vast and DASH_EVERY + 5 or DASH_EVERY) == 0 and not onPad[n] and not onPanel[n] and not rolling(n) and not (step.open[1] or step.open[2]) then
			if style.dashShape == "disc" then
				pen:drum("Dash", 0.3, 3, surface(n, 0, MARK - SINK - 0.15, 0), Vector3.yAxis, style.dash)
			elseif style.dashShape == "diamond" then
				pen:block("Dash", Vector3.new(2.6, 0.3, 2.6), surface(n, 0, MARK - SINK - 0.15, 0) * CFrame.Angles(0, math.rad(45), 0), style.dash)
			else
				pen:block("Dash", Vector3.new(1.8, 0.3, 6), surface(n, 0, MARK - SINK - 0.15, 0), style.dash)
			end
		end

		if step.kerb and step.kind == "road" then
			turnSteps += 1
			if turnSteps % SIGN_EVERY == 0 and math.abs(step.roll) < 20 then
				-- left turns bend round the right-hand edge, so the board stands there
				local left = step.yaw > 0
				signBoard(n, left and 1 or -1, left and "left" or "right", 3)
			end
		end

		if n % FLAG_EVERY == 0 and (not thrifty or n % (FLAG_EVERY * 2) == 0) and not step.spiral and step.kind == "road" and math.abs(step.roll) < 25 and not (step.open[1] or step.open[2]) then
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
			pen:block("PadPlate", Vector3.new(width, 0.4, long + 0.1), surface(n, 0, -0.02, 0), { color = Kit.INK.color, material = M.SmoothPlastic })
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
			pen:block("ForkFrame", Vector3.new(step.half * 2 + 11, 1.2, 2), at * CFrame.new(0, 27.8, 0), style.trim)
			for k = -2, 2 do
				pen:ball("ForkLamp", 2, at * CFrame.new(k * step.half / 2.2, 29.2, 0), k % 2 == 0 and BOOST or style.glow)
			end
			for k = first + 1, math.min(first + 7, fork.last), 3 do
				if not onPad[k] and not (steps[k].open[1] or steps[k].open[2]) then
					for _, side in { -1, 1 } do
						pen:bar("ForkArrow", surface(k, side * 5, 0.18, steps[k].length * 0.5).Position, surface(k, 0, 0.18, -steps[k].length * 0.4).Position, 1.6, 0.3, skin[k].UpVector, neon(BOOST), 0.5)
					end
				end
			end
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
		local fired = false -- a cannon's barrel stands where the boards would
		for k = n, math.min(n + 10, #steps) do
			fired = fired or (steps[k].run == step.run and steps[k].cannon ~= nil)
		end
		if step.kind == "ramp" and not fired and (n == 1 or steps[n - 1].kind ~= "ramp") then
			drawAt(n)
			signBoard(n, -1, "up", 2)
			signBoard(n, 1, "up", 2)
		end
	end

	-- ============ cannons: a barrel round the ramp ============
	for n, step in steps do
		if step.cannon then
			drawAt(n)
			local tail = steps[math.max(n - 6, 1)]
			local from, to = (tail.run == step.run and tail or step).mid * Vector3.new(0, TOP, 0), endOf(n, 0, TOP)
			Gates.cannon(pen, style, CFrame.lookAt(from, to, step.mid.UpVector), (to - from).Magnitude, BOOST)
		end
	end

	-- ============ arches, supports, loop buttresses ============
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
					local at = CFrame.lookAt(top, top + Vector3.yAxis:Cross(step.mid.RightVector))
					local room = true -- between the turns of a coil there is none
					for down = -8, 200, 16 do
						for x = -4, 4, 8 do
							room = room and free(at * Vector3.new(x, -down, down * 0.18)) and free(at * Vector3.new(x, -down, down * -0.18))
						end
					end
					if room then
						Wild.buttress(frame, at)
					end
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
