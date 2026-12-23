--!strict
-- Ribbon track generator (docs/12 geometry standard), parametrized by
-- TrackDef (segments + theme). Returns the Track folder (unparented).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TracksConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tracks"))
local RaceLine = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RaceLine"))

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
-- track dressing (docs/15 P14)
local PILLAR_EVERY = 10 -- road steps between support pillars
local PILLAR_LENGTH = 120
local SIGN_EVERY = 8 -- steps between turn-arrow signs along a bend
local FLAG_EVERY = 26 -- steps between flag poles
local CURB_YAW = 0.9 -- deg per step: bends at least this sharp get red/white curbs
local WHITE = Color3.fromRGB(245, 245, 240)
local CHECKER_DARK = Color3.fromRGB(24, 24, 28)

type PillarSpot = { cf: CFrame, index: number }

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
		p.Parent = trackFolder
		return p
	end

	-- decor never collides and never counts as ground for the hover rays
	local function decorPart(size: Vector3, cf: CFrame, color: Color3, name: string, material: Enum.Material?): Part
		local p = makePart(size, cf, color, name)
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		if material then
			p.Material = material
		end
		return p
	end

	local function label(target: BasePart, face: Enum.NormalId, text: string, textColor: Color3)
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 30
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.TextScaled = true
		t.Font = Enum.Font.Oswald
		t.Text = text
		t.TextColor3 = textColor
		t.Parent = gui
		gui.Parent = target
	end

	-- a pair of black/white-or-accent striped towers joined by a banner beam
	local function archway(at: CFrame, accent: Color3, text: string, name: string)
		for _, side in { -1, 1 } do
			for i = 0, 5 do
				decorPart(
					Vector3.new(4, 4, 4),
					at * CFrame.new(side * (ROAD_WIDTH / 2 + 3), 3.5 + i * 4, 0),
					i % 2 == 0 and accent or WHITE,
					"GateTower"
				)
			end
		end
		local beam = decorPart(Vector3.new(ROAD_WIDTH + 10, 6, 2), at * CFrame.new(0, 26, 0), CHECKER_DARK, name)
		label(beam, Enum.NormalId.Back, text, WHITE)
		label(beam, Enum.NormalId.Front, text, WHITE)
		local tiles = 14
		local tileW = (ROAD_WIDTH + 10) / tiles
		for i = 0, tiles - 1 do
			decorPart(
				Vector3.new(tileW, 2, 2.2),
				at * CFrame.new(-(ROAD_WIDTH + 10) / 2 + (i + 0.5) * tileW, 22, 0),
				i % 2 == 0 and CHECKER_DARK or WHITE,
				"Checker"
			)
		end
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

	-- start pad + the steam launcher: a boiler behind the grid driving two long
	-- brass rams, with rails that point the rig down the hill
	local pad = makePart(Vector3.new(ROAD_WIDTH, ROAD_THICKNESS, 40), START_CF, theme.padColor, "StartPad")
	pad.Material = Enum.Material.WoodPlanks
	local BRASS = Color3.fromRGB(222, 170, 72)
	local INK = Color3.fromRGB(38, 44, 60)
	local alongZ = CFrame.Angles(0, math.rad(90), 0)
	local function drum(size: Vector3, cf: CFrame, color: Color3)
		decorPart(size, cf, color, "Launcher", Enum.Material.Metal).Shape = Enum.PartType.Cylinder
	end
	drum(Vector3.new(30, 13, 13), START_CF * CFrame.new(0, 8, 28), Color3.fromRGB(196, 108, 62))
	for _, x in { -10, 0, 10 } do
		drum(Vector3.new(1.2, 14, 14), START_CF * CFrame.new(x, 8, 28), INK)
	end
	for _, side in { -1, 1 } do
		drum(Vector3.new(15, 3, 3), START_CF * CFrame.new(side * 11, 20, 28) * CFrame.Angles(0, 0, math.rad(90)), INK) -- chimneys
		drum(Vector3.new(16, 2.4, 2.4), START_CF * CFrame.new(side * 2.2, 3.4, 13) * alongZ, BRASS) -- rams
		drum(Vector3.new(7, 1.2, 1.2), START_CF * CFrame.new(side * 2.2, 3.4, 4) * alongZ, WHITE)
		decorPart(Vector3.new(0.6, 0.5, 30), START_CF * CFrame.new(side * 5, ROAD_THICKNESS / 2 + 0.25, -3), BRASS, "LaunchRail", Enum.Material.Metal)
		local vent = Instance.new("ParticleEmitter")
		vent.Name = "Steam"
		vent.Rate = 5
		vent.Lifetime = NumberRange.new(2, 3.5)
		vent.Speed = NumberRange.new(5, 9)
		vent.Size = NumberSequence.new(3, 9)
		vent.Transparency = NumberSequence.new(0.55, 1)
		vent.SpreadAngle = Vector2.new(12, 12)
		local top = Instance.new("Attachment")
		top.Parent = pad
		top.WorldCFrame = START_CF * CFrame.new(side * 11, 28, 28)
		vent.Parent = top
	end
	archway(START_CF * CFrame.new(0, 0, -16), theme.railColor, def.name:upper(), "StartBeam")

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
	local dashToggle = false
	local stepCount = 0
	local roadMids: { CFrame } = {} -- every road step, for the pillar clearance pass
	local pillarSpots: { PillarSpot } = {}

	local function placeStep(mid: CFrame, segIdx: number, kicker: boolean?, inLoop: boolean?, curb: boolean?)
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
		if kicker then
			road:SetAttribute("Kicker", true) -- KartController guarantees launch speed off these
		end
		dashToggle = not dashToggle
		table.insert(roadMids, mid)
		for _, side in { -1, 1 } do
			-- barrier stripes alternate accent/white; inside loops they glow
			local rail = makePart(
				-- the coloured pieces are a little fatter: where two overlap on a bend,
				-- one clearly covers the other instead of both flickering through
				Vector3.new(1.5, RAIL_HEIGHT, STEP + 3) + (dashToggle and Vector3.new(0.5, 0.4, 0) or Vector3.zero),
				mid * CFrame.new(side * (ROAD_WIDTH / 2 + 0.75), RAIL_HEIGHT / 2 + ROAD_THICKNESS / 2, 0),
				dashToggle and theme.railColor or WHITE,
				"Rail"
			)
			if inLoop then
				rail.Material = Enum.Material.Neon
				rail.Color = dashToggle and theme.railColor or theme.padColor
			end
			if curb then
				decorPart(
					Vector3.new(3, 0.3, STEP + STEP_OVERLAP),
					mid * CFrame.new(side * (ROAD_WIDTH / 2 - 1.5), ROAD_THICKNESS / 2 + 0.15, 0),
					dashToggle and theme.railColor or WHITE,
					"Curb"
				)
			end
		end
		-- dashed centre line (cosmetic): every other step, sits on the road surface
		if dashToggle then
			decorPart(
				Vector3.new(2.6, 0.25, (STEP + STEP_OVERLAP) * 0.55),
				mid * CFrame.new(0, ROAD_THICKNESS / 2 + 0.15, 0),
				Color3.fromRGB(245, 240, 220),
				"Dash"
			)
		end
	end

	-- per-step roadside dressing on normal (non-loop) road
	local function dressStep(mid: CFrame, segDef: TracksConfig.Segment, yawPerStep: number)
		stepCount += 1
		local upright = mid.UpVector.Y > 0.9
		if not upright then
			return
		end
		local spiralLike = math.abs(segDef.yawDeg) >= 300 -- stacked levels: no pillars/flags through them
		if not spiralLike and stepCount % PILLAR_EVERY == 0 then
			table.insert(pillarSpots, { cf = mid, index = #roadMids })
		end
		if math.abs(yawPerStep) >= CURB_YAW and stepCount % SIGN_EVERY == 0 then
			-- yaw > 0 turns left, so the sign stands on the outside (right) edge
			local outer = yawPerStep > 0 and 1 or -1
			local signX = outer * (ROAD_WIDTH / 2 + 5)
			decorPart(Vector3.new(0.8, RAIL_HEIGHT + 5, 0.8), mid * CFrame.new(signX, (RAIL_HEIGHT + 5) / 2, 0), Color3.fromRGB(60, 60, 66), "SignPost", Enum.Material.Metal)
			local board = decorPart(Vector3.new(9, 5, 0.6), mid * CFrame.new(signX, RAIL_HEIGHT + 6, 0), Color3.fromRGB(255, 205, 40), "TurnSign")
			label(board, Enum.NormalId.Back, yawPerStep > 0 and "<<<" or ">>>", CHECKER_DARK)
			-- only the bend you are in: the next one may turn the other way
			;(board:FindFirstChildOfClass("SurfaceGui") :: SurfaceGui).MaxDistance = 170
		end
		if not spiralLike and stepCount % FLAG_EVERY == 0 then
			local side = (stepCount // FLAG_EVERY) % 2 == 0 and 1 or -1
			local base = (mid * CFrame.new(side * (ROAD_WIDTH / 2 + 8), 0, 0)).Position
			local _, heading, _ = mid:ToOrientation()
			local poleBase = CFrame.new(base) * CFrame.fromOrientation(0, heading, 0)
			decorPart(Vector3.new(0.8, 24, 0.8), poleBase * CFrame.new(0, 12, 0), Color3.fromRGB(230, 230, 235), "FlagPole", Enum.Material.Metal)
			decorPart(
				Vector3.new(0.2, 5, 8),
				poleBase * CFrame.new(0, 21, 4),
				(stepCount // FLAG_EVERY) % 3 == 0 and theme.padColor or theme.railColor,
				"Flag",
				Enum.Material.Fabric
			)
		end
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
				placeStep(mid, segIdx, false, true, false)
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
			bp.Material = Enum.Material.Neon
			bp.CanCollide = false -- the hover rays still see it (CanQuery stays on)
		end

		for _ = 1, steps do
			local delta = math.clamp(segDef.pitchDeg - currentPitch, -maxPitchDelta, maxPitchDelta)
			currentPitch += delta
			cursor = cursor * CFrame.Angles(0, math.rad(yawPerStep / 2), 0)
			local stepped = cursor * CFrame.Angles(math.rad(currentPitch), 0, 0)
			local mid = stepped * CFrame.new(0, 0, -stepLen / 2)
			if not segDef.gap then
				placeStep(mid, segIdx, segDef.kicker, false, math.abs(yawPerStep) >= CURB_YAW)
				dressStep(mid, segDef, yawPerStep)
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

	-- support pillars, skipping any spot where another piece of road runs underneath
	for _, spot in pillarSpots do
		local top = (spot.cf * CFrame.new(0, -ROAD_THICKNESS / 2, 0)).Position
		local blocked = false
		for j, other in roadMids do
			if math.abs(j - spot.index) > 12 then
				local o = other.Position
				local dx, dz = o.X - top.X, o.Z - top.Z
				if dx * dx + dz * dz < 44 * 44 and o.Y < top.Y and o.Y > top.Y - PILLAR_LENGTH - 10 then
					blocked = true
					break
				end
			end
		end
		if not blocked then
			local _, heading, _ = spot.cf:ToOrientation()
			decorPart(Vector3.new(6, PILLAR_LENGTH, 6), CFrame.new(top - Vector3.new(0, PILLAR_LENGTH / 2, 0)), Color3.fromRGB(150, 148, 142), "Pillar", Enum.Material.Concrete)
			decorPart(
				Vector3.new(ROAD_WIDTH * 0.7, 2.5, 7),
				CFrame.new(top - Vector3.new(0, 1.25, 0)) * CFrame.fromOrientation(0, heading, 0),
				Color3.fromRGB(130, 128, 122),
				"PillarCap",
				Enum.Material.Concrete
			)
		end
	end

	-- FINISH: wide pad, checkered line and a checkered arch
	local finishCF = cursor * CFrame.new(0, 0, -25)
	makePart(Vector3.new(ROAD_WIDTH + 20, ROAD_THICKNESS, 50), finishCF, Color3.fromRGB(240, 220, 100), "FinishPad")
	local lineTiles = 16
	local lineW = (ROAD_WIDTH + 20) / lineTiles
	for row = 0, 1 do
		for i = 0, lineTiles - 1 do
			decorPart(
				Vector3.new(lineW, 0.3, 4),
				finishCF * CFrame.new(-(ROAD_WIDTH + 20) / 2 + (i + 0.5) * lineW, ROAD_THICKNESS / 2 + 0.15, 19 + row * 4),
				(i + row) % 2 == 0 and CHECKER_DARK or WHITE,
				"FinishLine"
			)
		end
	end
	archway(finishCF * CFrame.new(0, 0, 20), theme.railColor, "FINISH", "FinishBanner")
	dropNode(cursor * CFrame.new(0, 0, -25))
	markLine(cursor * CFrame.new(0, 0, -25))

	trackFolder:SetAttribute("Marks", lineIndex) -- lets clients tell when it has all arrived
	return trackFolder
end

return TrackGen
