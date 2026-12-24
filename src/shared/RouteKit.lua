--!strict
-- The words a course is written in. A route (Routes/<id>.lua) is a list of segments made
-- with these; TrackShape turns it into road. docs/18-course-kit.md explains each one and
-- its limits, and tools/tracklint.py checks and draws every course.

export type Segment = {
	length: number,
	pitchDeg: number,
	yawDeg: number, -- > 0 turns left
	gap: boolean?,
	drop: number?, -- a gap: how much lower the far side is
	boostPad: boolean?,
	loop: boolean?, -- full vertical loop (length ignored; uses radius)
	radius: number?,
	kicker: boolean?, -- jump ramp: pitch may change fast so the lip really points up
	turns: number?, -- a loop: how many in a row, side by side like a spring
	half: boolean?, -- half a loop: upright it goes up and over, on your head it drops away under you
	steep: boolean?, -- pitch may change as fast as in a loop
	cannon: boolean?, -- a gap you are shot across
	pipe: number?, -- the road curls up at the sides: degrees each side, 180 closes it
	endRadius: number?, -- a bend that tightens (or widens) from `radius` to this
	bank: number?, -- degrees leaned into the bend; left out, every bend leans a little
	roll: number?, -- turns the road over sideways by this much along the way (barrel roll)
	width: number?, -- 56 unless it says so
	place: string?, -- no road: names this spot for set pieces and hazards
	split: string?, -- no road: a shortcut leaves here ...
	merge: string?, -- ... and comes back here
	lane: number?, -- on a merge: how wide the shortcut is
	pads: { number }?, -- on a merge: boost pads on the shortcut, as fractions of its length
}

export type Opts = {
	boostPad: boolean?,
	bank: number?,
	width: number?,
}

-- Something that moves on the road. Kinds and their settings are in docs/18.
export type Hazard = {
	kind: string,
	at: string, -- the place it is measured from
	along: number?, -- studs further down
	lane: number?, -- studs right of the middle
	period: number?, -- seconds for one round
	phase: number?, -- 0 to 1, where in the round it starts
	size: number?, -- 1 is normal
	fork: boolean?, -- `at` names a split: it stands on the shortcut
}

export type Route = { segments: { Segment }, hazards: { Hazard }? }

local Kit = {}

local function seg(length: number, pitchDeg: number, yawDeg: number, opts: Opts?): Segment
	local s: Segment = { length = length, pitchDeg = pitchDeg, yawDeg = yawDeg }
	if opts then
		s.boostPad, s.bank, s.width = opts.boostPad, opts.bank, opts.width
	end
	return s
end

function Kit.chain(parts: { { Segment } }): { Segment }
	local out: { Segment } = {}
	for _, part in parts do
		for _, s in part do
			table.insert(out, s)
		end
	end
	return out
end

-- a straight
function Kit.run(length: number, pitchDeg: number, opts: Opts?): { Segment }
	return { seg(length, pitchDeg, 0, opts) }
end

-- one long bend
function Kit.sweep(length: number, pitchDeg: number, yawDeg: number, opts: Opts?): { Segment }
	return { seg(length, pitchDeg, yawDeg, opts) }
end

-- S-bends: n pairs
function Kit.esses(n: number, amp: number, pitchDeg: number?, opts: Opts?): { Segment }
	local out: { Segment } = {}
	for _ = 1, n do
		table.insert(out, seg(62, pitchDeg or -7, amp, opts))
		table.insert(out, seg(62, pitchDeg or -7, -amp, opts))
	end
	return out
end

-- humps to float over
function Kit.rollers(n: number, opts: Opts?): { Segment }
	local out: { Segment } = {}
	for _ = 1, n do
		table.insert(out, seg(44, -15, 0, opts))
		table.insert(out, seg(34, 9, 0, opts))
	end
	return out
end

-- two hairpins; dir = -1 starts left
function Kit.switchback(pitchDeg: number, dir: number?): { Segment }
	local d = dir or 1
	return { seg(72, pitchDeg, -70 * d), seg(72, pitchDeg, 70 * d) }
end

-- ramp, gap of 40 to 54 studs, landing slope
function Kit.jump(gapLen: number): { Segment }
	return {
		{ length = 36, pitchDeg = 16, yawDeg = 0, boostPad = true, kicker = true },
		{ length = gapLen, pitchDeg = 0, yawDeg = 0, gap = true },
		seg(60, -10, 0),
	}
end

-- a canyon leap: gap up to 90, far side up to 56 lower. tracklint says whether it clears.
function Kit.leap(gapLen: number, drop: number): { Segment }
	return {
		{ length = 42, pitchDeg = 18, yawDeg = 0, boostPad = true, kicker = true },
		{ length = gapLen, pitchDeg = 0, yawDeg = 0, gap = true, drop = drop },
		seg(80, -12, 0),
	}
end

function Kit.loop(radius: number, turns: number?): { Segment }
	return { { length = 0, pitchDeg = 0, yawDeg = 0, loop = true, radius = radius, turns = turns } }
end

-- a spring lying on its side: 2 to 5 loops, one after the other
function Kit.coil(radius: number, turns: number): { Segment }
	return Kit.chain({ Kit.run(70, -2), Kit.loop(radius, turns), Kit.run(60, -7, { boostPad = true }) })
end

-- up and over: half a loop, a stretch on your head going back the other way, then the road
-- rolls you upright. Ends 2 x radius higher and facing back.
function Kit.overTop(radius: number, dir: number?): { Segment }
	return {
		{ length = 70, pitchDeg = -2, yawDeg = 0, boostPad = true },
		{ length = 0, pitchDeg = 0, yawDeg = 0, loop = true, half = true, radius = radius },
		{ length = 260, pitchDeg = -4, yawDeg = 0, roll = 180 * (dir or 1) },
		seg(60, -6, 0),
	}
end

-- the other way round: the road rolls you onto your head, then drops away in half a loop.
-- Ends 2 x radius lower and facing back.
function Kit.underNeath(radius: number, dir: number?): { Segment }
	return {
		seg(60, -3, 0),
		{ length = 260, pitchDeg = -3, yawDeg = 0, roll = 180 * (dir or 1) },
		{ length = 0, pitchDeg = 0, yawDeg = 0, loop = true, half = true, radius = radius },
		{ length = 80, pitchDeg = -5, yawDeg = 0, boostPad = true },
	}
end

-- rolls onto its head, stays there for `hold` studs, and rolls on round
function Kit.upsideDown(hold: number, pitchDeg: number, dir: number?): { Segment }
	local d = dir or 1
	return {
		{ length = 230, pitchDeg = pitchDeg, yawDeg = 0, roll = 180 * d },
		{ length = hold, pitchDeg = pitchDeg, yawDeg = 0, roll = 0 },
		{ length = 230, pitchDeg = pitchDeg, yawDeg = 0, roll = 180 * d },
	}
end

-- nearly straight down for about `depth` studs, and out again
function Kit.plunge(depth: number, steepness: number?): { Segment }
	local down = math.min(steepness or 78, 85)
	return {
		{ length = depth + 130, pitchDeg = -down, yawDeg = 0, steep = true },
		{ length = 150, pitchDeg = -4, yawDeg = 0, steep = true, boostPad = false },
	}
end

-- water going down a plughole: `turns` rounds, tightening from one radius to the other
function Kit.funnel(turns: number, radius: number, endRadius: number, pitchDeg: number?, bank: number?): { Segment }
	local s = seg(math.pi * (radius + endRadius) * math.abs(turns), pitchDeg or -8, 360 * turns)
	s.radius, s.endRadius, s.bank = radius, endRadius, bank or 34
	return { s }
end

-- A road that curls up into a pipe: drive up the walls and over the ceiling. The ends open
-- out by themselves. It may bend and slope: { yaw = 60 }.
function Kit.pipe(length: number, pitchDeg: number, yawDeg: number?): { Segment }
	return { { length = length, pitchDeg = pitchDeg, yawDeg = yawDeg or 0, pipe = 180, bank = 0 } }
end
-- the same, open at the top
function Kit.halfPipe(length: number, pitchDeg: number, yawDeg: number?): { Segment }
	return { { length = length, pitchDeg = pitchDeg, yawDeg = yawDeg or 0, pipe = 80, bank = 0 } }
end

-- fires the rig over a gap of 150 to 420 studs, landing `drop` lower (0 to 260)
function Kit.cannon(gapLen: number, drop: number): { Segment }
	return {
		{ length = 48, pitchDeg = 20, yawDeg = 0, boostPad = true, kicker = true },
		{ length = gapLen, pitchDeg = 0, yawDeg = 0, gap = true, cannon = true, drop = drop },
		{ length = 110, pitchDeg = -10, yawDeg = 0, width = 72 },
	}
end

-- flat way in, loop, boosted way out
function Kit.loopSet(radius: number): { Segment }
	return Kit.chain({ Kit.run(70, -2), Kit.loop(radius), Kit.run(54, -7, { boostPad = true }) })
end

-- a corkscrew down, sized by radius (75 to 95)
function Kit.spiral(turns: number, radius: number, pitchDeg: number?, opts: Opts?): { Segment }
	local s = seg(2 * math.pi * radius * math.abs(turns), pitchDeg or -6, 360 * turns, opts)
	s.boostPad = true
	return { s }
end

-- a bend so steep you drive on the wall: angle 40 to 72
function Kit.wallRide(length: number, pitchDeg: number, yawDeg: number, angle: number, opts: Opts?): { Segment }
	local s = seg(length, pitchDeg, yawDeg, opts)
	s.bank = angle
	return { s }
end

-- the whole road rolls over once while running straight; dir = 1 rolls left. 380 studs or more
function Kit.barrel(length: number, pitchDeg: number, dir: number?): { Segment }
	local s = seg(length, pitchDeg, 0)
	s.roll = 360 * (dir or 1)
	return { s }
end

-- names this spot for set pieces and hazards
function Kit.place(name: string): { Segment }
	return { { length = 0, pitchDeg = 0, yawDeg = 0, place = name } }
end

-- A shortcut: a narrow road straight from here to the merge of the same name, while the main
-- road goes the long way round between them.
function Kit.split(name: string): { Segment }
	return { { length = 0, pitchDeg = 0, yawDeg = 0, split = name } }
end
function Kit.merge(name: string, opts: { lane: number?, pads: { number }? }?): { Segment }
	return { { length = 0, pitchDeg = 0, yawDeg = 0, merge = name, lane = opts and opts.lane, pads = opts and opts.pads } }
end

function Kit.finishRun(): { Segment }
	return { seg(70, -10, 0, { boostPad = true }), seg(90, -4, 0), seg(64, -1, 0) }
end

return Kit
