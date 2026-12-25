--!strict
-- What stands on the plaza: the winner's stage, the clock tower in its fountain, display
-- bays, stalls, notice boards, and the things to play with while waiting.
-- LobbyLife (client) runs everything tagged Lobby*; the parts here only mark the places.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local Jobs = require(Shared:WaitForChild("Jobs"))
local KartModel = require(Shared:WaitForChild("KartModel"))
local Masks = require(Shared:WaitForChild("Masks"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Kit = require(script.Parent:WaitForChild("LobbyKit"))

local part, solid, drum = Kit.part, Kit.solid, Kit.drum
local M = Enum.Material
local v = Vector3.new
local at = CFrame.new
local LEAF = Color3.fromRGB(92, 142, 74)
local WATER = Color3.fromRGB(96, 190, 206)

local Fair = {}

-- where a rig's chassis centre goes in each bay, nearest the race gate first
local BAY_ANGLES = { -72, 72, -93, 93, -114, 114, -135, 135 }
local BAY_TOP = 0.6
local bays: { CFrame } = {}
for i, a in BAY_ANGLES do
	-- the rig faces -Z, so half a turn points it at the middle
	bays[i] = CFrame.Angles(0, math.rad(-a), 0) * at(0, BAY_TOP + 3.5, -61) * CFrame.Angles(0, math.pi, 0)
end
Fair.BAYS = bays

-- Where each player's own rig stands, seen by nobody else (client/OwnRig builds it): left of
-- the way to the race gate, nose to the spawn. On the floor, -Z is the way the rig faces.
local HOME = CFrame.lookAt(v(-17.2, 0, 19.5), v(-17.2, 0, 30)) -- further left or nearer and the dock covers it

-- ============ the stage ============
local STAGE = v(-38, 0, 8.5) -- far enough left to leave the workshop gate clear from spawn
local function stage(lobby: Folder, anchor: BasePart)
	drum(lobby, "StageStep", STAGE, 0.7, 27, Kit.WOOD, M.WoodPlanks, true)
	drum(lobby, "StageDeck", STAGE, 1.4, 24, Kit.INK, M.WoodPlanks, true)
	drum(lobby, "TurntableRim", STAGE, 1.9, 17, Kit.BRASS, M.Metal, true)
	drum(lobby, "Turntable", STAGE, 2.1, 16, Kit.IRON, M.DiamondPlate, true)
	for k = 0, 5 do
		local spot = CFrame.new(STAGE) * CFrame.Angles(0, math.rad(k * 60 + 30), 0)
		solid(lobby, "StagePost", v(0.8, 16, 0.8), spot * at(0, 8, -11), Kit.BRASS, M.Metal)
		part(lobby, "StageLamp", Vector3.one * 1.3, spot * at(0, 15, -10.2), Kit.GLOW, M.Neon, Kit.BALL)
	end
	-- a striped big top
	for i, w in { 26, 21, 15.5, 9.5, 4 } do
		drum(lobby, "Canopy", STAGE + v(0, 14.6 + i * 1.3, 0), 1.4, w, i % 2 == 1 and Kit.CORAL or Kit.CREAM, M.Fabric)
	end
	for k = 0, 15 do
		local hem = CFrame.new(STAGE) * CFrame.Angles(0, math.rad(k * 22.5), 0) * at(0, 15.2, -12.8)
		part(lobby, "Hem", v(3.4, 1.8, 0.3), hem, k % 2 == 0 and Kit.CREAM or Kit.CORAL, M.Fabric)
	end
	part(lobby, "CanopyTop", Vector3.one * 2, at(STAGE + v(0, 23.5, 0)), Kit.BRASS, M.Metal, Kit.BALL)
	local bulb = part(lobby, "StageBulb", Vector3.one * 1.6, at(STAGE + v(0, 15.4, 0)), Kit.GLOW, M.Neon, Kit.BALL)
	Kit.light(bulb, 24, 1.6)
	local face = CFrame.new(STAGE) * CFrame.Angles(0, math.rad(-140), 0)
	local plaque = part(lobby, "StagePlaque", v(12, 2.4, 0.6), face * at(0, 17.4, -13.2), Kit.INK, M.Metal)
	Kit.label(plaque, Enum.NormalId.Front, "WINNER'S STAGE", Kit.CREAM)
	part(lobby, "StagePlaqueTrim", v(12.8, 3.2, 0.4), face * at(0, 17.4, -13), Kit.BRASS, M.Metal)

	-- until somebody wins, the Works shows its own rig
	local show = Instance.new("Model")
	show.Name = "ShowRig"
	local root = Instance.new("Part")
	root.Name = "Chassis"
	root.Size = v(6, 2, 9)
	root.Anchored = true
	root.CanCollide = false
	root.CFrame = Kit.LOBBY_CF * at(STAGE + v(0, 5.6, 0)) * CFrame.Angles(0, math.rad(-140), 0)
	root.Parent = show
	show.PrimaryPart = root
	KartModel.Build(show, root, {
		loadout = { frame = "beetle", engine = "turbine", wheels = "wire", nose = "lamp", wing = "biplane", block = "gyro" },
		paint = Rivals.paintColor("coral"),
		driver = true,
	}, false)
	show:SetAttribute("SpinAxis", Vector3.yAxis)
	show:SetAttribute("SpinSpeed", 0.4)
	show.Parent = lobby
	CollectionService:AddTag(show, "Spinner")

	Kit.rope(anchor, STAGE + v(0, 23, 0), v(-46, 25, -39), 3, 9, "flags")
end

-- ============ the clock tower ============
local TOWER = v(36, 0, 2)
local function hand(lobby: Folder, face: CFrame, per: string, length: number)
	local h = part(lobby, "Hand", v(0.5, length, 0.2), face * at(0, length / 2, 0.25), Kit.INK, M.Metal)
	h:SetAttribute("Per", per)
	h:SetAttribute("Face", Kit.LOBBY_CF * face)
	CollectionService:AddTag(h, "LobbyHand")
end

local function clockTower(lobby: Folder, anchor: BasePart)
	drum(lobby, "BasinStep", TOWER, 0.6, 27, Kit.STONE, M.Slate, true)
	drum(lobby, "Basin", TOWER, 2.6, 23, Kit.STONE, M.Limestone, true)
	drum(lobby, "BasinRim", TOWER + v(0, 2.2, 0), 0.6, 24, Kit.BRASS, M.Metal)
	drum(lobby, "Water", TOWER + v(0, 2, 0), 0.9, 21.5, WATER, M.Glass)
	solid(lobby, "TowerBase", v(8, 7, 8), at(TOWER + v(0, 3.5, 0)), Kit.STONE, M.Limestone)
	solid(lobby, "TowerShaft", v(6, 12, 6), at(TOWER + v(0, 12, 0)), Color3.fromRGB(166, 84, 64), M.Brick)
	part(lobby, "TowerBand", v(7.4, 0.9, 7.4), at(TOWER + v(0, 17.6, 0)), Kit.CREAM, M.Limestone)
	part(lobby, "ClockCase", v(8.4, 8.4, 8.4), at(TOWER + v(0, 22, 0)), Kit.INK, M.Metal)
	for k = 0, 3 do
		local face = CFrame.new(TOWER + v(0, 22, 0)) * CFrame.Angles(0, math.rad(k * 90), 0) * at(0, 0, 4.3)
		local flat = CFrame.Angles(0, math.rad(90), 0)
		part(lobby, "ClockRim", v(0.4, 8, 8), face * flat, Kit.BRASS, M.Metal, Kit.CYL)
		part(lobby, "ClockFace", v(0.4, 7, 7), face * at(0, 0, 0.1) * flat, Kit.CREAM, M.SmoothPlastic, Kit.CYL)
		for h = 0, 3 do
			part(lobby, "ClockMark", v(0.4, 0.9, 0.2), face * CFrame.Angles(0, 0, math.rad(h * 90)) * at(0, 2.8, 0.25), Kit.CORAL, M.SmoothPlastic)
		end
		hand(lobby, face, "minute", 2.9)
		hand(lobby, face, "hour", 1.9)

		-- belfry posts, and a spout under each face
		part(lobby, "BelfryPost", v(0.9, 5, 0.9), at(TOWER) * CFrame.Angles(0, math.rad(k * 90), 0) * at(3.3, 28.6, 3.3), Kit.WOOD, M.Wood)
		local out = CFrame.Angles(0, math.rad(k * 90 + 45), 0)
		part(lobby, "Spout", v(0.8, 0.8, 2.6), at(TOWER) * out * at(0, 6, 5.6), Kit.BRASS, M.Metal)
		local jet = Instance.new("Beam")
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		-- a Beam leaves and arrives along its attachments' +X: out, then straight down
		a0.CFrame = at(TOWER) * out * at(0, 6, 6.9) * CFrame.Angles(0, math.rad(-90), 0)
		a1.CFrame = at(TOWER) * out * at(0, 2.8, 9.6) * CFrame.Angles(0, 0, math.rad(-90))
		a0.Parent, a1.Parent = anchor, anchor
		jet.Attachment0, jet.Attachment1 = a0, a1
		jet.CurveSize0, jet.CurveSize1 = 2, 2
		jet.Width0, jet.Width1 = 0.6, 1.3
		jet.FaceCamera = true
		jet.Color = ColorSequence.new(Color3.fromRGB(214, 244, 250))
		jet.Transparency = NumberSequence.new(0.25, 0.5)
		jet.Parent = anchor
	end
	part(lobby, "BelfryFloor", v(9.2, 0.8, 9.2), at(TOWER + v(0, 26.4, 0)), Kit.CREAM, M.Limestone)
	for i, w in { 9.6, 7.2, 4.8, 2.4 } do
		part(lobby, "BelfryRoof", v(w, 1.5, w), at(TOWER + v(0, 30.4 + i * 1.4, 0)), Kit.TEAL, M.Metal)
	end
	part(lobby, "Weathervane", v(0.4, 4, 0.4), at(TOWER + v(0, 38.4, 0)), Kit.BRASS, M.Metal)
	part(lobby, "WeathervaneArrow", v(4, 0.5, 0.3), at(TOWER + v(0, 39.4, 0)), Kit.CORAL, M.Metal)

	local bell = Kit.model(lobby, "Bell")
	local yoke = at(TOWER + v(0, 31, 0))
	bell.PrimaryPart = part(bell, "Yoke", v(6.4, 0.5, 0.5), yoke, Kit.IRON, M.Metal)
	Kit.egg(bell, "Dome", v(3, 3.6, 3), yoke * at(0, -1.7, 0), Kit.BRASS, M.Metal)
	drum(bell, "Skirt", TOWER + v(0, 27.6, 0), 1.4, 3.5, Kit.BRASS, M.Metal)
	drum(bell, "Lip", TOWER + v(0, 27.3, 0), 0.5, 4.1, Kit.BRASS, M.Metal)
	part(bell, "Clapper", Vector3.one, at(TOWER + v(0, 27.2, 0)), Kit.INK, M.Metal, Kit.BALL)
	CollectionService:AddTag(bell, "LobbyBell")

	-- the lever that rings it (LobbyBoards adds the prompt)
	solid(lobby, "LeverBox", v(2.4, 2.6, 2.4), at(20.6, 1.3, 4), Kit.IRON, M.Metal)
	part(lobby, "LeverArm", v(0.5, 3.4, 0.5), at(20.6, 3.8, 4) * CFrame.Angles(0, 0, math.rad(20)), Kit.BRASS, M.Metal)
	part(lobby, "BellLever", Vector3.one * 1.2, at(20, 5.5, 4), Kit.CORAL, M.SmoothPlastic, Kit.BALL)
	Kit.light(part(lobby, "ClockLamp", v(1.6, 0.8, 1.6), at(TOWER + v(0, 26, 5.4)), Kit.GLOW, M.Neon), 26, 1)
	Kit.rope(anchor, TOWER + v(0, 31, 0), v(46, 25, -39), 3, 9, "flags")
end

-- ============ display bays ============
local function bay(lobby: Folder, i: number)
	local centre = bays[i] * at(0, -BAY_TOP - 3.5, 0) -- on the floor, -Z towards the middle
	local color = i % 4 < 2 and Kit.TEAL or Kit.CORAL
	solid(lobby, "BayEdge", v(13, 0.4, 15), centre * at(0, 0.2, 0), Kit.BRASS, M.Metal)
	solid(lobby, "BayFloor", v(12, 0.6, 14), centre * at(0, 0.3, 0), Kit.IRON, M.DiamondPlate)
	for _, s in { -1, 1 } do
		solid(lobby, "BayPost", v(0.8, 11, 0.8), centre * at(s * 6, 5.5, 6.6), Kit.WOOD, M.Wood)
		part(lobby, "BayStripe", v(0.7, 0.05, 13), centre * at(s * 5, 0.63, 0), Kit.CREAM, M.SmoothPlastic)
	end
	part(lobby, "BayCloth", v(11, 7, 0.3), centre * at(0, 6.6, 6.7), color, M.Fabric)
	part(lobby, "BayBeam", v(13.6, 0.9, 1.2), centre * at(0, 10.8, 6.6), Kit.WOOD, M.Wood)
	part(lobby, "BayAwning", v(13, 0.4, 5), centre * at(0, 11.2, 4.6) * CFrame.Angles(math.rad(-14), 0, 0), Kit.CREAM, M.Fabric)
	part(lobby, "BayLamp", v(1, 0.8, 1), centre * at(0, 10.2, 3.4), Kit.GLOW, M.Neon)
	solid(lobby, "PlateStand", v(0.5, 2.2, 0.5), centre * at(5.4, 1.1, -7), Kit.INK, M.Metal)
	local plate = part(lobby, "BayPlate", v(2.6, 2.2, 0.3), centre * at(5.4, 3, -7) * CFrame.Angles(math.rad(20), 0, 0), Kit.BRASS, M.Metal)
	Kit.label(plate, Enum.NormalId.Front, tostring(i), Kit.INK)
end

-- ============ stalls and workbenches ============
local function stall(lobby: Folder, cf: CFrame, name: string, color: Color3, goods: (CFrame) -> ())
	solid(lobby, "StallCounter", v(10, 3.2, 2.6), cf * at(0, 1.6, -2.4), Kit.WOOD, M.WoodPlanks)
	part(lobby, "StallTop", v(10.8, 0.4, 3.4), cf * at(0, 3.4, -2.4), Kit.CREAM, M.Wood)
	solid(lobby, "StallBack", v(10, 8, 0.5), cf * at(0, 4, 3), Kit.WOOD, M.WoodPlanks)
	for _, s in { -1, 1 } do
		solid(lobby, "StallPost", v(0.6, 9, 0.6), cf * at(s * 5, 4.5, -3.4), Kit.WOOD, M.Wood)
	end
	for k = -2, 2 do
		local tint = k % 2 == 0 and color or Kit.CREAM
		part(lobby, "StallAwning", v(2.3, 0.3, 8.6), cf * at(k * 2.3, 9.2, -0.6) * CFrame.Angles(math.rad(-10), 0, 0), tint, M.Fabric)
		part(lobby, "StallHem", v(2.3, 1.2, 0.25), cf * at(k * 2.3, 7.8, -4.9), tint, M.Fabric)
	end
	local sign = part(lobby, "StallSign", v(8, 1.8, 0.3), cf * at(0, 1.9, -3.85), Kit.INK, M.Metal)
	Kit.label(sign, Enum.NormalId.Front, name, Kit.CREAM)
	goods(cf * at(0, 3.6, -2.4))
end

local function stalls(lobby: Folder)
	local left = CFrame.lookAt(v(-20.5, 0, -30), v(-8, 0, 20))
	stall(lobby, left, "SPARE WHEELS", Kit.CORAL, function(top)
		for i, w in { 1.8, 2.4, 1.5 } do
			local spot = top * at(-5.2 + i * 2.6, w / 2, 0) * CFrame.Angles(0, math.rad(70), 0)
			part(lobby, "Wheel", v(0.7, w, w), spot, Kit.IRON, M.Rubber, Kit.CYL)
			part(lobby, "WheelHub", v(0.9, w * 0.5, w * 0.5), spot, Kit.BRASS, M.Metal, Kit.CYL)
		end
		part(lobby, "WallWheel", v(0.8, 4.4, 4.4), left * at(0, 6, 2.5) * CFrame.Angles(0, math.rad(90), 0), Kit.IRON, M.Rubber, Kit.CYL)
		part(lobby, "WallHub", v(1, 2.6, 2.6), left * at(0, 6, 2.4) * CFrame.Angles(0, math.rad(90), 0), Kit.CREAM, M.Wood, Kit.CYL)
	end)
	local right = CFrame.lookAt(v(20.5, 0, -30), v(8, 0, 20))
	stall(lobby, right, "ODDS & SPRINGS", Kit.TEAL, function(top)
		for i, c in { WATER, Kit.CORAL, Kit.BRASS, LEAF } do -- jars
			local spot = (top * at(-5 + i * 2, 0.8, 0))
			part(lobby, "Jar", v(1.6, 1.2, 1.2), spot * Kit.UP, c, M.Glass, Kit.CYL)
			part(lobby, "JarLid", v(0.3, 1.3, 1.3), spot * at(0, 0.9, 0) * Kit.UP, Kit.IRON, M.Metal, Kit.CYL)
		end
		Kit.gear(lobby, right * at(-2.2, 6, 2.4) * CFrame.Angles(0, math.rad(90), 0), 1.6, Kit.BRASS, 0.8)
		Kit.gear(lobby, right * at(1.2, 6, 2.4) * CFrame.Angles(0, math.rad(90), 0), 1.6, Kit.CORAL, -0.8)
	end)
end

local function workbench(lobby: Folder, cf: CFrame, drawing: string)
	solid(lobby, "Bench", v(9, 0.5, 4), cf * at(0, 3, 0), Kit.WOOD, M.WoodPlanks)
	for _, s in { -1, 1 } do
		solid(lobby, "BenchLeg", v(0.8, 2.8, 3.4), cf * at(s * 3.8, 1.4, 0), Kit.WOOD, M.Wood)
	end
	local easel = cf * at(0, 5.6, 1.5) * CFrame.Angles(math.rad(12), 0, 0)
	local sheet = part(lobby, "Blueprint", v(6.4, 4.4, 0.15), easel, Color3.fromRGB(42, 88, 150), M.SmoothPlastic)
	Kit.label(sheet, Enum.NormalId.Front, drawing, Color3.fromRGB(206, 228, 250), "Plan no. " .. #drawing)
	part(lobby, "BlueprintBoard", v(7, 5, 0.3), easel * at(0, 0, 0.25), Kit.WOOD, M.Wood)
	part(lobby, "Vise", v(1.4, 1.3, 1), cf * at(-3.6, 3.9, -1), Kit.IRON, M.Metal)
	part(lobby, "Oilcan", v(1.4, 1, 1), cf * at(3.7, 3.9, -0.8) * Kit.UP, Kit.CORAL, M.Metal, Kit.CYL)
	part(lobby, "Spanner", v(2, 0.2, 0.5), cf * at(1.4, 3.4, -1) * CFrame.Angles(0, 0.5, 0), Kit.IRON, M.Metal)
end

-- ============ greenery and clutter ============
local function planter(lobby: Folder, x: number, z: number)
	solid(lobby, "Planter", v(3, 1.8, 6), at(x, 0.9, z), Kit.STONE, M.Limestone)
	part(lobby, "PlanterTrim", v(3.3, 0.4, 6.3), at(x, 1.7, z), Kit.BRASS, M.Metal)
	Kit.egg(lobby, "Bush", v(3, 2.8, 5.8), at(x, 2.4, z), LEAF, M.Grass)
	for k = -1, 1 do
		part(lobby, "Flower", Vector3.one * 0.8, at(x + k * 0.6, 3.6, z + k * 1.7), k == 0 and Kit.CREAM or Kit.CORAL, M.SmoothPlastic, Kit.BALL)
	end
end

local function clutter(lobby: Folder, angle: number, radius: number)
	local spot = CFrame.Angles(0, math.rad(-angle), 0) * at(0, 0, -radius)
	solid(lobby, "Crate", v(3.6, 3.6, 3.6), spot * at(-2, 1.8, 0), Kit.WOOD, M.WoodPlanks)
	part(lobby, "CrateBand", v(3.8, 0.5, 3.8), spot * at(-2, 3.2, 0), Kit.IRON, M.Metal)
	solid(lobby, "Crate", v(2.6, 2.6, 2.6), spot * at(-2.2, 4.9, 0.2) * CFrame.Angles(0, 0.5, 0), Color3.fromRGB(176, 130, 84), M.WoodPlanks)
	local cask = (spot * at(1.9, 0, 0.4)).Position
	drum(lobby, "Barrel", cask, 4, 3, Color3.fromRGB(134, 84, 52), M.Wood, true)
	for _, y in { 0.7, 2.8 } do
		drum(lobby, "Hoop", cask + v(0, y, 0), 0.4, 3.2, Kit.IRON, M.Metal)
	end
end

-- ============ things to play with ============
-- A LobbyPad throws whoever steps on it: `Rise` studs up, landing on `LandAt` if it has one.
local function pad(lobby: Folder, x: number, z: number, width: number, rise: number, landAt: Vector3?): Part
	drum(lobby, "PadRim", v(x, 0, z), 0.5, width + 1.4, Kit.BRASS, M.Metal, true)
	local plate = drum(lobby, "Pad", v(x, 0, z), 0.7, width, landAt and Kit.IRON or Kit.CORAL, landAt and M.DiamondPlate or M.Fabric, true)
	plate:SetAttribute("Rise", rise)
	plate:SetAttribute("Width", width)
	if landAt then
		plate:SetAttribute("LandAt", Kit.LOBBY_CF:PointToWorldSpace(landAt))
	end
	Kit.steam(plate, 0, 5, 16)
	CollectionService:AddTag(plate, "LobbyPad")
	return plate
end

local function toys(lobby: Folder)
	-- behind the cannon: across the avenue is where your own rig stands
	pad(lobby, 15.5, 7.5, 7, 22)
	drum(lobby, "BounceDot", v(15.5, 0.68, 7.5), 0.08, 3, Kit.CREAM, M.Fabric)

	local cushion = v(-15.5, 0, -13)
	pad(lobby, 14, 26, 6, 30, cushion + v(0, 5, 0))
	drum(lobby, "Cushion", cushion, 2.2, 12, Kit.TEAL, M.Fabric, true)
	drum(lobby, "CushionRing", cushion, 2.3, 7, Kit.CREAM, M.Fabric, true)
	drum(lobby, "CushionDot", cushion, 2.4, 3, Kit.CORAL, M.Fabric, true)
	-- two brass barrels lean the way you will fly
	local aim = CFrame.lookAt(v(14, 0, 26), v(-15.5, 0, -13))
	for _, s in { -1, 1 } do
		local tube = aim * at(s * 4.6, 2.6, 0) * CFrame.Angles(math.rad(50), 0, 0)
		part(lobby, "CannonTube", v(6.5, 1.8, 1.8), tube * CFrame.Angles(0, math.rad(90), 0), Kit.BRASS, M.Metal, Kit.CYL)
		part(lobby, "CannonLip", v(0.8, 2.3, 2.3), tube * at(0, 0, -3) * CFrame.Angles(0, math.rad(90), 0), Kit.INK, M.Metal, Kit.CYL)
		solid(lobby, "CannonFoot", v(2.2, 1.4, 3), aim * at(s * 4.6, 0.7, 0.8), Kit.IRON, M.Metal)
	end
	for words, spot in { BOUNCE = v(15.5, 1, 12.7), ["STEAM CANNON"] = v(14, 1, 31.2) } do -- in front: the barrels hid it
		local sign = part(lobby, "ToySign", v(7, 1.7, 0.3), at(spot) * CFrame.Angles(math.rad(-30), 0, 0), Kit.INK, M.Metal)
		Kit.label(sign, Enum.NormalId.Back, words, Kit.CREAM)
	end

	-- the steam organ: one floor key per pipe, a major scale
	local SCALE = { 1, 9 / 8, 5 / 4, 4 / 3, 3 / 2, 5 / 3, 15 / 8, 2 }
	solid(lobby, "OrganCase", v(24, 5, 3), at(0, 2.5, 66.5), Kit.WOOD, M.WoodPlanks)
	part(lobby, "OrganTrim", v(24.8, 0.7, 3.8), at(0, 5.2, 66.5), Kit.BRASS, M.Metal)
	local sign = part(lobby, "OrganSign", v(13, 2.2, 0.3), at(0, 2.8, 64.8), Kit.INK, M.Metal)
	Kit.label(sign, Enum.NormalId.Front, "STEAM ORGAN: STEP ON THE KEYS", Kit.CREAM)
	for i, note in SCALE do
		local x = (i - 4.5) * 2.8
		local key = solid(lobby, "OrganKey", v(2.6, 0.5, 5), at(x, 0.25, 59), i % 2 == 0 and Kit.TEAL or Kit.CREAM, M.SmoothPlastic)
		local pipe = drum(lobby, "OrganPipe", v(x, 5, 66.5), 13 - i, 1.8, Kit.BRASS, M.Metal)
		drum(lobby, "OrganMouth", v(x, 6.4, 66.5), 0.6, 2.1, Kit.INK, M.Metal)
		Kit.steam(pipe, 0, 2.5, 7)
		key:SetAttribute("Note", note)
		local link = Instance.new("ObjectValue")
		link.Name = "Pipe"
		link.Value = pipe
		link.Parent = key
		CollectionService:AddTag(key, "LobbyKey")
	end
	Kit.light(part(lobby, "OrganLamp", Vector3.one * 1.4, at(0, 6.4, 64.6), Kit.GLOW, M.Neon, Kit.BALL), 22, 1)
end

-- ============ notice boards ============
-- MapBoard and GadgetStand (the KIT board) open their screens when walked into (LobbyService);
-- LobbyBoards keeps the other two up to date.
local function boards(lobby: Folder)
	local worlds, kits, jobs = {}, {}, {}
	for i, world in Tracks.WORLDS do
		worlds[i] = world.stars == 0 and ("%s: open to all"):format(world.name) or ("%s: ★ %d"):format(world.name, world.stars)
	end
	for i = 1, 3 do
		local gadget = Gadgets.list[i]
		kits[i] = gadget.starsNeeded == 0 and ("%s: yours already"):format(gadget.name) or ("%s: ★ %d"):format(gadget.name, gadget.starsNeeded)
	end
	for i = 1, 2 do -- the first two masks, below the gadgets
		local mask = Masks.list[i]
		table.insert(kits, ("%s mask: %s"):format(mask.name, mask.rank and ("rank %d"):format(mask.rank) or ("★ %d"):format(mask.stars or 0)))
	end
	for i, job in Jobs.forDay(Jobs.today()) do
		jobs[i] = ("%s  +%d"):format(job.text, job.coins)
	end
	local function facing(x: number, z: number, tx: number, tz: number): CFrame
		return CFrame.lookAt(v(x, 0, z), v(tx, 0, tz))
	end
	Kit.board(lobby, "MapBoard", facing(27, 39, 4, 24), "COURSES", Kit.TEAL, worlds, "Walk into the board to pick a course")
	Kit.board(lobby, "GadgetStand", facing(-27, 39, -4, 24), "KIT", Kit.CORAL, kits, "Walk into the board to choose gadget and mask")
	Kit.board(lobby, "JobsBoard", facing(-22, 60, 0, 38), "TODAY'S JOBS", Kit.CORAL, jobs, ("All three: +%d more"):format(Jobs.ALL_DONE))
	Kit.board(lobby, "TopBoard", facing(22, 60, 0, 38), "TOP BUILDERS", Kit.TEAL, { "", "", "", "", "" }, "Most stars in this yard")
	-- under the marquee, on the way to the balcony; each player's LobbyLife fills it in
	local times = { "No times yet.", "Race this week's course", "to be the first name here.", "", "", "" }
	Kit.board(lobby, "WeeklyBoard", facing(-11.9, -87, 0, -87), "THIS WEEK'S BEST", Kit.BRASS:Lerp(Kit.INK, 0.35), times, "This week's course pays double coins")
end

function Fair.build(lobby: Folder, anchor: BasePart)
	stage(lobby, anchor)
	clockTower(lobby, anchor)
	for i = 1, #bays do
		bay(lobby, i)
	end
	stalls(lobby)
	part(lobby, "HomeBay", Vector3.one, HOME, Kit.INK).Transparency = 1
	workbench(lobby, CFrame.lookAt(v(-17.2, 0, 6), v(-17.2, 0, 30)), "BATHTUB + KITE") -- behind your own rig
	workbench(lobby, CFrame.lookAt(v(22, 0, 19.5), v(0, 0, 34)), "PIANO ON WHEELS")
	for _, s in { -1, 1 } do
		for _, z in { 12, -4, -20, -42 } do
			planter(lobby, s * 9.6, z)
		end
	end
	-- none at 58: the way down to the lookout deck
	for _, a in { -58, -82.5, 82.5, -103.5, 103.5, -124.5, 124.5 } do
		clutter(lobby, a, 68)
	end
	toys(lobby)
	boards(lobby)
end

return Fair
