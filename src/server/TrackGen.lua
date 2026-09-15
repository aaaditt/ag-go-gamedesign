--!strict
-- Ribbon track generator (docs/12 geometry standard), parametrized by
-- TrackDef (segments + theme). Returns the Track folder (unparented).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TracksConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tracks"))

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
-- docs/15 P4: start high enough that even the long new tracks (which descend
-- 500–800 studs) stay above Tuning.FallY (-120) for the whole lap.
local START_CF = CFrame.new(0, 1100, 0)

local TrackGen = {}

function TrackGen.Build(def: TracksConfig.TrackDef): Folder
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
	nodeAnchor.CFrame = CFrame.new(0, -500, 0)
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

	local nodeIndex = 0
	local function dropNode(cf: CFrame)
		nodeIndex += 1
		local node = Instance.new("Attachment")
		node.Name = string.format("Node%03d", nodeIndex)
		node.Parent = nodeAnchor
		node.WorldCFrame = cf * CFrame.new(0, 4, 0)
	end

	-- start pad + slingshot posts + spawns
	local pad = makePart(Vector3.new(ROAD_WIDTH, ROAD_THICKNESS, 40), START_CF, theme.padColor, "StartPad")
	local forkCF = START_CF * CFrame.new(0, 0, -8)
	makePart(Vector3.new(2, 14, 2), forkCF * CFrame.new(-8, 8, 0), Color3.fromRGB(110, 70, 40), "SlingPostL")
	makePart(Vector3.new(2, 14, 2), forkCF * CFrame.new(8, 8, 0), Color3.fromRGB(110, 70, 40), "SlingPostR")

	local kartSpawn = Instance.new("Attachment")
	kartSpawn.Name = "KartSpawn"
	kartSpawn.Parent = pad
	kartSpawn.WorldCFrame = START_CF * CFrame.new(0, 4, -5)
	dropNode(START_CF * CFrame.new(0, 0, -5))

	-- (no SpawnLocation here — players spawn in the Lobby, docs/14)

	-- ribbon walk
	local cursor = START_CF * CFrame.new(0, 0, -20)
	local currentPitch = 0
	local sinceNode = 0
	local dashToggle = false

	local function placeStep(mid: CFrame, segIdx: number, kicker: boolean?)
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
		for _, side in { -1, 1 } do
			makePart(
				Vector3.new(1.5, RAIL_HEIGHT, STEP + 3),
				mid * CFrame.new(side * (ROAD_WIDTH / 2 + 0.75), RAIL_HEIGHT / 2 + ROAD_THICKNESS / 2, 0),
				theme.railColor,
				"Rail"
			)
		end
		-- dashed centre line (cosmetic): every other step, sits on the road surface
		dashToggle = not dashToggle
		if dashToggle then
			local dash = makePart(
				Vector3.new(2.6, 0.25, (STEP + STEP_OVERLAP) * 0.55),
				mid * CFrame.new(0, ROAD_THICKNESS / 2 + 0.15, 0),
				Color3.fromRGB(245, 240, 220),
				"Dash"
			)
			dash.CanCollide = false
			dash.CanQuery = false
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
				placeStep(mid, segIdx)
				cursor = stepped * CFrame.new(0, 0, -stepLen) * CFrame.Angles(math.rad(-currentPitch), 0, 0)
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
			cursor = cursor * CFrame.new(0, -GAP_DROP, -segDef.length)
			currentPitch = LAND_PITCH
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
				placeStep(mid, segIdx, segDef.kicker)
			end
			cursor = stepped * CFrame.new(0, 0, -stepLen) * CFrame.Angles(math.rad(-currentPitch), 0, 0)
				* CFrame.Angles(0, math.rad(yawPerStep / 2), 0)
			sinceNode += stepLen
			if sinceNode >= NODE_EVERY and not segDef.gap then
				dropNode(cursor)
				sinceNode = 0
			end
		end
	end

	-- finish
	makePart(Vector3.new(ROAD_WIDTH + 20, ROAD_THICKNESS, 50), cursor * CFrame.new(0, 0, -25), Color3.fromRGB(240, 220, 100), "FinishPad")
	local banner = makePart(Vector3.new(ROAD_WIDTH, 8, 1), cursor * CFrame.new(0, 12, -25), Color3.fromRGB(60, 60, 200), "FinishBanner")
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Text = "FINISH — " .. def.name
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
	gui.Parent = banner
	dropNode(cursor * CFrame.new(0, 0, -25))

	return trackFolder
end

return TrackGen
