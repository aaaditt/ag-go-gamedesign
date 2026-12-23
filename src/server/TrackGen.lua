--!strict
-- Ribbon track generator (docs/12 geometry standard), parametrized by
-- TrackDef (segments + theme). Returns the Track folder (unparented). Only the shape is
-- made here: what rigs drive on, lean against and are measured by. RoadArt decorates it;
-- the road surface and the start are there at once, the rest follows within a second.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TracksConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tracks"))
local RaceLine = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RaceLine"))
local Kit = require(script.Parent:WaitForChild("RoadArtKit"))
local RoadArt = require(script.Parent:WaitForChild("RoadArt"))

-- KEEP IN SYNC with tools/tracklint.py (GEN), which validates every track offline.
local ROAD_WIDTH = 56 -- widened from 42 (playtest feedback)
local ROAD_THICKNESS = 3
local RAIL_HEIGHT = 4
local STEP = 6
local STEP_OVERLAP = 2.5
local MAX_YAW_PER_STEP = 4
local MAX_PITCH_DELTA_PER_STEP = 1.5
-- Jumps (docs/15 P12). The old kicker was capped at 1.5°/step, so a 40-stud ramp
-- off a downhill only reached ~+4° and the far side of the gap sat HIGHER than
-- the lip — unclearable at any speed. Ramps now tilt fast, gaps drop, landings slope.
local KICK_PITCH_DELTA_PER_STEP = 6
local GAP_DROP = 16
local LAND_PITCH = -10
local NODE_EVERY = 50
local LINE_EVERY = 17 -- driving-line marks: close enough to trace a loop smoothly
-- docs/15 P4: start high enough that even the long new tracks (which descend
-- 500–800 studs) stay above Tuning.FallY (-120) for the whole lap.
local START_HEIGHT = 1100
local CURB_YAW = 0.9 -- deg per step: bends at least this sharp get kerbs and turn signs
local WHITE = Color3.fromRGB(245, 245, 240)

local TrackGen = {}

function TrackGen.Build(def: TracksConfig.TrackDef, origin: Vector3): Folder
	local START_CF = CFrame.new(origin + Vector3.new(0, START_HEIGHT, 0))
	local theme = def.theme
	local trackFolder = Instance.new("Folder")
	trackFolder.Name = "Track"
	trackFolder:SetAttribute("TrackId", def.id)

	local nodesFolder = Instance.new("Folder")
	nodesFolder.Name = "RespawnNodes"
	nodesFolder.Parent = trackFolder

	local nodeAnchor = Instance.new("Part")
	nodeAnchor.Name = "NodeAnchor"
	nodeAnchor.Anchored = true
	nodeAnchor.Transparency = 1
	nodeAnchor.CanCollide = false
	nodeAnchor.Size = Vector3.one
	nodeAnchor.CFrame = CFrame.new(origin - Vector3.new(0, 500, 0))
	nodeAnchor.Parent = nodesFolder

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

	local nodeIndex = 0
	local function dropNode(cf: CFrame)
		nodeIndex += 1
		local node = Instance.new("Attachment")
		node.Name = string.format("Node%03d", nodeIndex)
		node.Parent = nodeAnchor
		node.WorldCFrame = cf * CFrame.new(0, 4, 0)
	end

	-- the line bots drive and progress is measured on (see RaceLine). Unlike the
	-- respawn nodes it runs through the loops, upside down included.
	local lineAnchor = Instance.new("Part")
	lineAnchor.Name = "DrivingLine"
	lineAnchor.Anchored = true
	lineAnchor.Transparency = 1
	lineAnchor.CanCollide, lineAnchor.CanQuery, lineAnchor.CanTouch = false, false, false
	lineAnchor.Size = Vector3.one
	lineAnchor.CFrame = CFrame.new(origin - Vector3.new(0, 500, 0))
	lineAnchor.Parent = trackFolder
	local lineIndex, sinceMark = 0, 0
	local function markLine(cf: CFrame)
		lineIndex += 1
		sinceMark = 0
		local mark = Instance.new("Attachment")
		mark.Name = string.format("L%04d", lineIndex)
		mark.Parent = lineAnchor
		mark.WorldCFrame = cf * CFrame.new(0, RaceLine.HEIGHT, 0)
	end

	local deck = Kit.styleOf(theme.propStyle).deck -- the start and finish pads match the boardwalks
	local pad = makePart(Vector3.new(ROAD_WIDTH, ROAD_THICKNESS, 40), START_CF, deck.color, "StartPad")
	pad.Material = deck.material

	local kartSpawn = Instance.new("Attachment")
	kartSpawn.Name = "KartSpawn"
	kartSpawn.Parent = pad
	kartSpawn.WorldCFrame = START_CF * CFrame.new(0, 4, -5)
	dropNode(START_CF * CFrame.new(0, 0, -5))
	markLine(START_CF * CFrame.new(0, 0, -5))

	-- (no SpawnLocation here — players spawn in the Lobby, docs/14)

	-- ribbon walk
	local cursor = START_CF * CFrame.new(0, 0, -20)
	local currentPitch = 0
	local sinceNode = 0
	local stripe = false
	local run = 1 -- counts the stretches of road between gaps
	local laid: { Kit.Step } = {}
	local pads: { { first: number, wide: boolean } } = {}

	local function placeStep(mid: CFrame, segIdx: number, segDef: TracksConfig.Segment, length: number, yaw: number, pitch: number)
		local road = makePart(
			Vector3.new(ROAD_WIDTH, ROAD_THICKNESS, STEP + STEP_OVERLAP),
			mid,
			theme.roadColor,
			"Road_" .. segIdx
		)
		road.Material = theme.roadMaterial
		if theme.ice then
			road:SetAttribute("Ice", true)
		end
		if segDef.kicker then
			road:SetAttribute("Kicker", true) -- KartController guarantees launch speed off these
		end
		stripe = not stripe
		local rails: { Part } = {}
		for _, side in { -1, 1 } do
			table.insert(
				rails,
				makePart(
					-- the striped pieces are a little fatter: where two overlap on a bend,
					-- one clearly covers the other instead of both flickering through
					Vector3.new(1.5, RAIL_HEIGHT, STEP + 3) + (stripe and Vector3.new(0.5, 0.4, 0) or Vector3.zero),
					mid * CFrame.new(side * (ROAD_WIDTH / 2 + 0.75), RAIL_HEIGHT / 2 + ROAD_THICKNESS / 2, 0),
					stripe and theme.railColor or WHITE,
					"Rail"
				)
			)
		end
		table.insert(laid, {
			mid = mid,
			length = length,
			yaw = yaw,
			pitch = pitch,
			kind = segDef.loop and "loop" or (segDef.kicker and "ramp" or "road"),
			run = run,
			stripe = stripe,
			kerb = math.abs(yaw) >= CURB_YAW,
			crest = segDef.pitchDeg > 0 and not segDef.kicker,
			spiral = math.abs(segDef.yawDeg) >= 300,
			road = road,
			rails = rails,
		})
	end

	for segIdx, segDef in def.segments do
		-- ============ vertical LOOP segments (docs/15 P2: grand + integrated) ============
		-- A clean vertical loop: pitch a full 360° so the EXIT heading stays
		-- parallel to the entry (reads as "properly integrated", no off-axis
		-- drift). The whole loop marches sideways by a FIXED amount so the exit
		-- road clears the entry road regardless of how big the loop is. Step
		-- count scales with radius so even a 140-stud loop stays smooth.
		if segDef.loop then
			local radius = segDef.radius or 90
			local steps = math.clamp(math.round(radius * 0.7), 28, 80)
			local anglePer = 360 / steps
			local stepLen = 2 * math.pi * radius / steps
			local sidePerStep = (ROAD_WIDTH + 12) / steps -- exit clears entry, radius-independent
			local loopStart = currentPitch
			for _ = 1, steps do
				currentPitch += anglePer
				cursor = cursor * CFrame.new(sidePerStep, 0, 0) -- uniform sideways drift
				local stepped = cursor * CFrame.Angles(math.rad(currentPitch), 0, 0)
				local mid = stepped * CFrame.new(0, 0, -stepLen / 2)
				placeStep(mid, segIdx, segDef, stepLen, 0, currentPitch)
				cursor = stepped * CFrame.new(0, 0, -stepLen) * CFrame.Angles(math.rad(-currentPitch), 0, 0)
				sinceMark += stepLen
				if sinceMark >= LINE_EVERY then
					markLine(stepped * CFrame.new(0, 0, -stepLen))
				end
				sinceNode += stepLen
				-- respawn nodes only on the right-side-up (bottom) part of the loop
				local p = (currentPitch - loopStart) % 360
				if sinceNode >= NODE_EVERY and (p < 45 or p > 315) then
					dropNode(cursor)
					sinceNode = 0
				end
			end
			currentPitch -= 360 -- full circle: back to the incoming pitch
			continue
		end

		-- ============ GAP (docs/15 P12) ============
		-- No road here: the (level) cursor jumps straight ahead and DROPS, and the
		-- landing road starts as a downslope. tools/tracklint.py proves the arc clears.
		if segDef.gap then
			local gapMarker = makePart(Vector3.one, cursor * CFrame.new(0, -GAP_DROP / 2, -segDef.length / 2), Color3.new(), "GapMarker")
			gapMarker.Transparency = 1
			gapMarker.CanCollide = false
			gapMarker.CanQuery = false
			gapMarker.CanTouch = false
			markLine(cursor)
			cursor = cursor * CFrame.new(0, -GAP_DROP, -segDef.length)
			currentPitch = LAND_PITCH
			run += 1
			markLine(cursor)
			sinceNode = 0
			continue
		end

		local steps = math.max(1, math.ceil(segDef.length / STEP))
		if math.abs(segDef.yawDeg) / steps > MAX_YAW_PER_STEP then
			steps = math.ceil(math.abs(segDef.yawDeg) / MAX_YAW_PER_STEP)
		end
		local stepLen = segDef.length / steps
		local yawPerStep = segDef.yawDeg / steps
		local maxPitchDelta = segDef.kicker and KICK_PITCH_DELTA_PER_STEP or MAX_PITCH_DELTA_PER_STEP

		if segDef.boostPad then
			-- lie flush on the road's current pitch (the old level pad floated or sank
			-- on slopes); kicker pads sit at the ramp foot and span the road
			local padAhead = segDef.kicker and -3 or -10
			local bp = makePart(
				Vector3.new(ROAD_WIDTH * (segDef.kicker and 0.92 or 0.6), 0.4, 14),
				cursor * CFrame.Angles(math.rad(currentPitch), 0, 0) * CFrame.new(0, ROAD_THICKNESS / 2 + 0.2, padAhead),
				Color3.fromRGB(255, 150, 30),
				"BoostPad"
			)
			bp.Transparency = 1 -- RoadArt draws the pad on the road's real slope
			bp.CanCollide = false -- the hover rays still see it (CanQuery stays on)
			table.insert(pads, { first = #laid + 1, wide = segDef.kicker == true })
		end

		for _ = 1, steps do
			local delta = math.clamp(segDef.pitchDeg - currentPitch, -maxPitchDelta, maxPitchDelta)
			currentPitch += delta
			cursor = cursor * CFrame.Angles(0, math.rad(yawPerStep / 2), 0)
			local stepped = cursor * CFrame.Angles(math.rad(currentPitch), 0, 0)
			local mid = stepped * CFrame.new(0, 0, -stepLen / 2)
			if not segDef.gap then
				placeStep(mid, segIdx, segDef, stepLen, yawPerStep, currentPitch)
			end
			cursor = stepped * CFrame.new(0, 0, -stepLen) * CFrame.Angles(math.rad(-currentPitch), 0, 0)
				* CFrame.Angles(0, math.rad(yawPerStep / 2), 0)
			sinceMark += stepLen
			if sinceMark >= LINE_EVERY then
				markLine(cursor * CFrame.Angles(math.rad(currentPitch), 0, 0))
			end
			sinceNode += stepLen
			if sinceNode >= NODE_EVERY and not segDef.gap then
				dropNode(cursor)
				sinceNode = 0
			end
		end
	end

	-- FINISH: a wide pad
	local finishCF = cursor * CFrame.new(0, 0, -25)
	local finishPad = makePart(Vector3.new(ROAD_WIDTH + 20, ROAD_THICKNESS, 50), finishCF, deck.color, "FinishPad")
	finishPad.Material = deck.material
	dropNode(cursor * CFrame.new(0, 0, -25))
	markLine(cursor * CFrame.new(0, 0, -25))

	task.spawn(RoadArt.dress, { def = def, folder = trackFolder, steps = laid, pads = pads, start = START_CF, finish = finishCF })

	trackFolder:SetAttribute("Marks", lineIndex) -- lets clients tell when it has all arrived
	return trackFolder
end

return TrackGen
