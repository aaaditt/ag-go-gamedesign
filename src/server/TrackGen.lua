--!strict
-- Builds a course from its route. TrackShape works out where every piece goes; here they
-- become parts: what rigs drive on, lean against and are measured by. RoadArt decorates it
-- and SetPieces/<id> adds what only this course has; the road surface and the start are
-- laid first, the rest follows within a second. Takes a few frames: in one go it would hold up
-- everybody else's race. Returns the Track folder.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local TracksConfig = require(Shared:WaitForChild("Tracks"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local TrackShape = require(Shared:WaitForChild("TrackShape"))
local Kit = require(script.Parent:WaitForChild("RoadArtKit"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))
local RoadArt = require(script.Parent:WaitForChild("RoadArt"))
local SetPieces = require(script.Parent:WaitForChild("SetPieceRunner"))

local WIDTH, THICKNESS = TrackShape.WIDTH, TrackShape.THICKNESS
local RAIL_HEIGHT = 4
local OVERLAP = 2.5
local PANELS = 16 -- pieces round a pipe
local SLICE = 0.006 -- seconds of a frame that laying road may take
-- high enough that even the longest descent stays above Tuning.FallY
local START_HEIGHT = 1100
local WHITE = Color3.fromRGB(245, 245, 240)

local TrackGen = {}

function TrackGen.Build(def: TracksConfig.TrackDef, origin: Vector3, parent: Instance): Folder
	local pause = LodChunks.pacer(SLICE)
	local start = CFrame.new(origin + Vector3.new(0, START_HEIGHT, 0))
	local shape = TrackShape.walk(def.route.segments, start)
	local theme = def.theme
	local trackFolder = Instance.new("Folder")
	trackFolder.Name = "Track"
	trackFolder:SetAttribute("TrackId", def.id)
	trackFolder.Parent = parent -- the pieces go straight in: thousands at once stall a frame
	pause()

	local function makePart(size: Vector3, cf: CFrame, color: Color3, name: string): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Name = name
		p.CastShadow = false -- the road hangs in the air: its shadow lands where nobody looks
		p.Parent = trackFolder
		return p
	end
	-- an unseen part whose attachments carry positions to the clients
	local function carrier(name: string, parent: Instance): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Transparency = 1
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.Size = Vector3.one
		p.CFrame = CFrame.new(origin - Vector3.new(0, 500, 0))
		p.Parent = parent
		return p
	end
	local function drop(on: Part, name: string, cf: CFrame): Attachment
		local a = Instance.new("Attachment")
		a.Name = name
		a.Parent = on
		a.WorldCFrame = cf
		return a
	end

	-- checkpoints. "Alt" ones stand on a shortcut and count as the node of the same number.
	local nodesFolder = Instance.new("Folder")
	nodesFolder.Name = "RespawnNodes"
	nodesFolder.Parent = trackFolder
	local nodeAnchor = carrier("NodeAnchor", nodesFolder)
	for i, cf in shape.nodes do
		drop(nodeAnchor, ("Node%03d"):format(i), cf * CFrame.new(0, 4, 0))
	end
	for _, alt in shape.alts do
		drop(nodeAnchor, ("Alt%03d"):format(alt.node), alt.cf * CFrame.new(0, 4, 0))
	end

	-- the line bots drive and progress is measured on (see RaceLine), upside down included
	local function layLine(on: Part, marks: { TrackShape.Mark })
		for i, m in marks do
			local a = drop(on, ("L%04d"):format(i), m.cf * CFrame.new(0, RaceLine.HEIGHT, 0))
			a:SetAttribute("Half", m.half)
			if m.curl and m.curl > 0 then
				a:SetAttribute("Curl", m.curl)
			end
			pause()
		end
	end
	layLine(carrier("DrivingLine", trackFolder), shape.marks)
	if #shape.forks > 0 then
		local forks = Instance.new("Folder")
		forks.Name = "Forks"
		for i, fork in shape.forks do
			local on = carrier(("Fork%d"):format(i), forks)
			on:SetAttribute("Name", fork.name)
			layLine(on, fork.marks)
		end
		forks.Parent = trackFolder
	end

	local deck = Kit.styleOf(theme.propStyle).deck -- the start and finish pads match the boardwalks
	local pad = makePart(Vector3.new(WIDTH, THICKNESS, 40), start, deck.color, "StartPad")
	pad.Material = deck.material
	drop(pad, "KartSpawn", start * CFrame.new(0, 4, -5))

	-- a pipe is a ring of flat pieces; its walls are road like any other, and so is its ceiling
	local function layRing(step: TrackShape.Step, i: number): Part
		local k, wide = step.curl, step.arc * 2 / PANELS
		local middle: Part
		local lane = Kit.styleOf(theme.propStyle).lane
		-- where panel n of a ring crosses that ring's own end: side -1 is the far one
		local function rim(s: TrackShape.Step, n: number, side: number): Vector3
			local a = (n - 0.5 - PANELS / 2) * s.arc * 2 / PANELS * s.curl
			local r = 1 / math.max(s.curl, 0.0005)
			return s.mid * Vector3.new(math.sin(a) * r, THICKNESS / 2 + (1 - math.cos(a)) * r, side * s.length / 2)
		end
		-- how much further (or less far) a panel must reach to just meet the next ring's: on
		-- a bend the walls are longer outside than inside. More than that shows as a dark line
		local function short(n: number, side: number): number
			local other = shape.steps[i - side]
			if not other or other.run ~= step.run or other.curl <= 0.0005 then
				return 0.6
			end
			local d = (rim(other, n, -side) - rim(step, n, side)):Dot(step.mid.LookVector * -side)
			return math.clamp(d / 2, -1.5, 1.5) + 0.12
		end
		for n = 1, PANELS do
			local a = (n - 0.5 - PANELS / 2) * wide * k
			local at = step.mid * CFrame.new(math.sin(a) / k, THICKNESS / 2 + (1 - math.cos(a)) / k, 0) * CFrame.Angles(0, 0, a) * CFrame.new(0, -THICKNESS / 2, 0)
			local window = k * step.arc > 2.4 and math.abs(a) > 1.1 and (i // 3 + n) % 3 ~= 0
			local floor = n == PANELS // 2 or n == PANELS // 2 + 1 -- the road's middle lane runs on through
			local far, near = short(n, -1), short(n, 1)
			local size = Vector3.new(math.tan(wide * k / 2) * 2 / k + 0.5, THICKNESS, step.length + far + near)
			-- darker the higher up the wall, and every other stretch a shade down: the floor is
			-- plain to see, and the walls rush past
			local tone = (1.04 - 0.4 * (1 - math.cos(a)) / 2) * (i // 4 % 2 == 0 and 1 or 0.86)
			local color = floor and lane or Kit.shade(theme.roadColor, tone)
			local p = makePart(size, at * CFrame.new(0, 0, (near - far) / 2), color, "Road_" .. step.seg)
			p.Material = window and Enum.Material.Glass or theme.roadMaterial
			p.Transparency = window and 0.55 or 0
			if n == PANELS // 2 then
				middle = p
			end
		end
		return middle
	end

	local laid: { Kit.Step } = {}
	for i, step in shape.steps do
		pause()
		local s = step :: any
		if step.curl > 0.0005 then
			s.road, s.rails, s.stripe, s.open = layRing(step, i), {}, i % 2 == 1, { true, true }
			table.insert(laid, s)
			continue
		end
		local road = makePart(Vector3.new(step.half * 2, THICKNESS, step.length + OVERLAP), step.mid, theme.roadColor, "Road_" .. step.seg)
		road.Material = theme.roadMaterial
		if theme.ice then
			road:SetAttribute("Ice", true)
		end
		if step.kind == "ramp" then
			road:SetAttribute("Kicker", true) -- KartController guarantees launch speed off these
		end
		if step.cannon then -- and is fired off this one exactly so
			road:SetAttribute("CannonFlat", step.cannon.flat)
			road:SetAttribute("CannonUp", step.cannon.up)
			road:SetAttribute("CannonTime", step.cannon.time)
		end
		local stripe = i % 2 == 1
		local rails: { Part } = {}
		for n, side in { -1, 1 } do
			if not step.open[n] then
				table.insert(
					rails,
					makePart(
						Vector3.new(1.5, RAIL_HEIGHT, math.max(step.length, 6) + 3) + (stripe and Vector3.new(0.5, 0.4, 0) or Vector3.zero),
						step.mid * CFrame.new(side * (step.half + 0.75), RAIL_HEIGHT / 2 + THICKNESS / 2, 0),
						stripe and theme.railColor or WHITE,
						"Rail"
					)
				)
			end
		end
		s.road, s.rails, s.stripe = road, rails, stripe
		table.insert(laid, s)
	end

	for _, p in shape.pads do
		local bp = makePart(Vector3.new(p.width, 0.4, 14), p.cf, Color3.fromRGB(255, 150, 30), "BoostPad")
		bp.Transparency = 1 -- RoadArt draws the pad on the road's real slope
		bp.CanCollide = false -- the hover rays still see it (CanQuery stays on)
	end
	for _, gap in shape.gaps do
		local marker = makePart(Vector3.one, gap.cf, Color3.new(), "GapMarker")
		marker.Transparency = 1
		marker.CanCollide, marker.CanQuery, marker.CanTouch = false, false, false
		marker:SetAttribute("Length", gap.length)
	end

	local finishPad = makePart(Vector3.new(WIDTH + 20, THICKNESS, 50), shape.finish, deck.color, "FinishPad")
	finishPad.Material = deck.material

	local course: RoadArt.Course = { def = def, folder = trackFolder, steps = laid, mainSteps = shape.mainSteps, forks = shape.forks, pads = shape.pads, start = start, finish = shape.finish }
	local dressing = task.spawn(RoadArt.dress, course)
	while not course.surfaced and coroutine.status(dressing) ~= "dead" do -- dead: it broke; race on the plain road
		task.wait()
	end
	task.spawn(SetPieces.build, def, trackFolder, shape)

	trackFolder:SetAttribute("Marks", #shape.marks) -- lets clients tell when it has all arrived
	return trackFolder
end

return TrackGen
