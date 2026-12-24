--!strict
-- The model marble run that hangs beside the yard: a real course at a fifth of the size.
-- LobbyRun (server) builds the road out of this and YardRun.client drives little rigs along
-- it, so both work out the same shape. Everything is relative to the yard's middle.

local RouteKit = require(script.Parent:WaitForChild("RouteKit"))
local TrackShape = require(script.Parent:WaitForChild("TrackShape"))

local YardRun = {}

YardRun.SCALE = 0.2
YardRun.DECK = Vector3.new(104.8, -8, -70) -- the lookout deck, under the funnel's eye

local S = YardRun.SCALE
local START = CFrame.new(177.5, 50, -122.5) * CFrame.Angles(0, math.rad(50), 0) -- found by trying: puts the funnel round DECK

local R = RouteKit
YardRun.segments = R.chain({
	R.run(30, -3),
	{ { length = 340, pitchDeg = -4, yawDeg = 0, pipe = 180, bank = 0 } },
	R.run(20, -4),
	R.sweep(290, -3, 180, { bank = 20 }),
	R.run(30, -2),
	R.loop(64, 2),
	R.run(24, -3),
	{
		{ length = 48, pitchDeg = 20, yawDeg = 0, kicker = true },
		{ length = 160, pitchDeg = 0, yawDeg = 0, gap = true, cannon = true, drop = 40 },
	},
	R.run(30, -10),
	R.funnel(-2, 115, 78, -7, 30),
	R.run(20, -3),
	R.sweep(130, -2, 75, { bank = 14 }),
	R.run(20, 0),
})

-- from the course's own numbers to the yard's
function YardRun.place(cf: CFrame): CFrame
	return START * (cf - cf.Position + cf.Position * S)
end

function YardRun.shape(): TrackShape.Shape
	return TrackShape.walk(YardRun.segments, CFrame.new())
end

-- the lip of the cannon: level, looking the way it fires
function YardRun.lip(shape: TrackShape.Shape): CFrame
	local gap = shape.gaps[1]
	return YardRun.place(gap.cf * CFrame.new(0, gap.drop / 2, gap.length / 2))
end

-- the chain lift: from the turntable at the end of the road to the one at its start
function YardRun.lift(shape: TrackShape.Shape): (Vector3, Vector3)
	return YardRun.place(shape.finish).Position, START.Position
end

-- ============ the way round, by time ============
export type Knot = { cf: CFrame, at: number, curl: number }
export type Path = { knots: { Knot }, lap: number, fire: number, land: number }

local ROAD, FLIGHT, LIFT = 27, 34, 12 -- studs/s
local LOAD = 0.5 -- s in the barrel before it fires

function YardRun.path(shape: TrackShape.Shape): Path
	local places: { { cf: CFrame, curl: number } } = {}
	local function add(cf: CFrame, curl: number)
		local last = places[#places]
		if not last or (last.cf.Position - cf.Position).Magnitude > 0.4 then
			table.insert(places, { cf = cf, curl = curl })
		end
	end
	for _, mark in shape.marks do
		add(YardRun.place(mark.cf), (mark.curl or 0) / S)
	end
	local foot, top = YardRun.lift(shape)
	local climbs = #places
	for _, t in { 0.06, 0.94, 1 } do
		add(CFrame.new(foot:Lerp(top, t)), 0)
	end

	local gap = shape.gaps[1]
	local lip = YardRun.lip(shape).Position
	local far = YardRun.place(gap.cf * CFrame.new(0, -gap.drop / 2, -gap.length / 2)).Position
	local knots: { Knot } = {}
	local clock, fire, land = 0, 0, 0
	local flying = false
	local count = #places
	for i, here in places do
		local p = here.cf.Position
		local before, after = places[(i - 2) % count + 1].cf.Position, places[i % count + 1].cf.Position
		-- the lift is steep and the turntables turn on the spot: there, look where it goes next
		local way = (i >= climbs or i == 1) and after - p or after - before
		local cf = CFrame.lookAt(p, p + way, here.cf.UpVector)
		table.insert(knots, { cf = cf, at = clock, curl = here.curl })
		if (p - lip).Magnitude < 0.5 then
			clock += LOAD
			fire, flying = clock, true
			table.insert(knots, { cf = cf, at = clock, curl = 0 })
		elseif (p - far).Magnitude < 0.5 then
			land, flying = clock, false
		end
		clock += (after - p).Magnitude / (flying and FLIGHT or i >= climbs and LIFT or ROAD)
	end
	local first = knots[1]
	table.insert(knots, { cf = first.cf, at = clock, curl = first.curl })
	return { knots = knots, lap = clock, fire = fire, land = land }
end

return YardRun
