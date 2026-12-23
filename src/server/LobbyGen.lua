--!strict
-- The Works yard: the walk-around lobby. Runs ONCE; if a Lobby exists in the
-- saved place (hand-designed) it is never touched. Scripts only need the named
-- anchor parts: SpawnPlatform, PlayPortal, GaragePortal, MultiplayerPortal,
-- MapBoard, GadgetStand.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local KartModel = require(Shared:WaitForChild("KartModel"))
local Rivals = require(Shared:WaitForChild("Rivals"))

-- a terrace in the open air, looking down on the first course's start line
local LOBBY_CF = CFrame.new(0, 1300, 700)
local INK = Color3.fromRGB(38, 50, 78)
local CREAM = Color3.fromRGB(255, 244, 220)
local BRASS = Color3.fromRGB(222, 170, 72)
local CORAL = Color3.fromRGB(242, 92, 66)
local TEAL = Color3.fromRGB(38, 160, 150)
local WOOD = Color3.fromRGB(150, 106, 68)
local UP = CFrame.Angles(0, 0, math.rad(90))
local CYL = Enum.PartType.Cylinder
local M = Enum.Material

local LobbyGen = {}

local function label(target: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(0.94, 0.8)
	t.Position = UDim2.fromScale(0.03, 0.1)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
	t.Text = text
	t.TextColor3 = color
	t.Parent = gui
	gui.Parent = target
end

function LobbyGen.Build(): Folder
	local lobby = Instance.new("Folder")
	lobby.Name = "Lobby"

	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.Name = name
		p.Size = size
		p.CFrame = LOBBY_CF * cf
		p.Color = color
		p.Material = material or M.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = lobby
		return p
	end

	-- a round toothed plate on the wall or floor, turning slowly
	local function gear(cf: CFrame, radius: number, color: Color3, speed: number)
		local model = Instance.new("Model")
		model.Name = "Gear"
		local disc = part("Disc", Vector3.new(1, radius * 2, radius * 2), cf, color, M.Metal, CYL)
		disc.CanCollide = false
		disc.Parent = model
		model.PrimaryPart = disc
		for k = 0, 5 do
			local tooth = part("Tooth", Vector3.new(1, radius * 2.35, radius * 0.32), cf * CFrame.Angles(math.rad(k * 30), 0, 0), color, M.Metal)
			tooth.CanCollide = false
			tooth.Parent = model
		end
		local hub = part("Hub", Vector3.new(1.4, radius * 0.7, radius * 0.7), cf, INK, M.Metal, CYL)
		hub.CanCollide = false
		hub.Parent = model
		model:SetAttribute("SpinAxis", Vector3.xAxis)
		model:SetAttribute("SpinSpeed", speed)
		model.Parent = lobby
		CollectionService:AddTag(model, "Spinner")
	end

	-- floating round yard: cobbles, a brass rim, planked inner ring
	part("PlazaFloor", Vector3.new(6, 150, 150), CFrame.new(0, -3, 0) * UP, Color3.fromRGB(150, 140, 146), M.Cobblestone, CYL)
	part("Rim", Vector3.new(3, 154, 154), CFrame.new(0, -3, 0) * UP, BRASS, M.Metal, CYL)
	part("Under", Vector3.new(16, 110, 110), CFrame.new(0, -14, 0) * UP, INK, M.Metal, CYL)
	part("Inner", Vector3.new(0.4, 60, 60), CFrame.new(0, 0.1, 0) * UP, WOOD, M.WoodPlanks, CYL)

	-- railing and lamp posts round the edge
	for k = 0, 31 do
		local a = CFrame.Angles(0, math.rad(k * 11.25), 0)
		part("Rail", Vector3.new(14.6, 1, 1), a * CFrame.new(0, 4, 73), BRASS, M.Metal)
		part("Guard", Vector3.new(14.6, 9, 0.5), a * CFrame.new(0, 4.5, 73.4), CREAM, M.Glass).Transparency = 0.88
		part("Post", Vector3.new(1.2, 5, 1.2), a * CFrame.new(7.2, 2.5, 73), INK, M.Metal)
		if k % 4 == 2 then
			part("LampPost", Vector3.new(16, 1, 1), a * CFrame.new(0, 8, 70) * UP, INK, M.Metal, CYL)
			local bulb = part("Lamp", Vector3.one * 3.4, a * CFrame.new(0, 17, 70), Color3.fromRGB(255, 220, 150), M.Neon, Enum.PartType.Ball)
			local light = Instance.new("PointLight")
			light.Color = bulb.Color
			light.Range = 30
			light.Parent = bulb
		end
	end

	-- spawn
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "SpawnPlatform"
	spawnLoc.Size = Vector3.new(12, 1, 12)
	spawnLoc.CFrame = LOBBY_CF * CFrame.new(0, 0.3, 44)
	spawnLoc.Anchored = true
	spawnLoc.Neutral = true
	spawnLoc.Duration = 0
	spawnLoc.Color = TEAL
	spawnLoc.Material = M.Metal
	spawnLoc.TopSurface = Enum.SurfaceType.Smooth
	spawnLoc.Parent = lobby

	-- turntable with a show rig on it
	part("Turntable", Vector3.new(2, 24, 24), CFrame.new(0, 1.2, 0) * UP, INK, M.Metal, CYL)
	part("TurntableRim", Vector3.new(0.5, 25, 25), CFrame.new(0, 1.9, 0) * UP, BRASS, M.Metal, CYL)
	local show = Instance.new("Model")
	show.Name = "ShowRig"
	local root = Instance.new("Part")
	root.Name = "Chassis"
	root.Size = Vector3.new(6, 2, 9)
	root.Anchored = true
	root.CFrame = LOBBY_CF * CFrame.new(0, 5.8, 0)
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

	-- gateways: two pillars, a sign, a glowing doorway (the doorway is the anchor)
	local function gateway(cf: CFrame, name: string, text: string, color: Color3)
		for _, s in { -1, 1 } do
			part("GatePillar", Vector3.new(15, 4, 4), cf * CFrame.new(s * 9, 7.5, 0) * UP, color, M.Metal, CYL)
			part("GateFoot", Vector3.new(6, 2, 6), cf * CFrame.new(s * 9, 1, 0), INK, M.Metal)
			part("GateCap", Vector3.one * 5, cf * CFrame.new(s * 9, 16, 0), BRASS, M.Metal, Enum.PartType.Ball)
		end
		local sign = part("GateSign", Vector3.new(24, 5.5, 1.4), cf * CFrame.new(0, 18.5, 0), INK, M.Metal)
		label(sign, Enum.NormalId.Front, text, CREAM)
		label(sign, Enum.NormalId.Back, text, CREAM)
		part("SignTrim", Vector3.new(25, 6.5, 1), cf * CFrame.new(0, 18.5, 0), color, M.Metal)
		local door = part(name, Vector3.new(14, 14, 3), cf * CFrame.new(0, 7, 0), color, M.ForceField)
		door.CanCollide = false
		door.Transparency = 0.4
	end
	gateway(CFrame.new(0, 0, -58), "PlayPortal", "RACE", CORAL)
	gateway(CFrame.new(-55, 0, -18) * CFrame.Angles(0, math.rad(72), 0), "GaragePortal", "WORKSHOP", BRASS)
	gateway(CFrame.new(55, 0, -18) * CFrame.Angles(0, math.rad(-72), 0), "MultiplayerPortal", "GROUP RACE", TEAL)

	-- the works itself, behind the race gate
	part("Hall", Vector3.new(58, 34, 20), CFrame.new(0, 14, -86), Color3.fromRGB(176, 92, 70), M.Brick)
	for i = -1, 1 do -- saw-tooth roof
		local roof = Instance.new("WedgePart")
		roof.Anchored = true
		roof.Size = Vector3.new(20, 10, 19)
		roof.CFrame = LOBBY_CF * CFrame.new(i * 19, 36, -86) * CFrame.Angles(0, math.rad(90), 0)
		roof.Color = INK
		roof.Material = M.Metal
		roof.Parent = lobby
	end
	for _, x in { -20, 20 } do
		part("Window", Vector3.new(11, 13, 1), CFrame.new(x, 13, -75.8), Color3.fromRGB(255, 214, 140), M.Neon)
		part("Mullion", Vector3.new(0.8, 13, 1.4), CFrame.new(x, 13, -75.8), INK, M.Metal)
		part("Mullion", Vector3.new(11, 0.8, 1.4), CFrame.new(x, 13, -75.8), INK, M.Metal)
	end
	local title = part("Title", Vector3.new(50, 7, 1), CFrame.new(0, 27, -75.6), INK, M.Metal)
	label(title, Enum.NormalId.Back, "TUMBLEDOWN WORKS", BRASS)
	local faceOut = CFrame.Angles(0, math.rad(90), 0)
	gear(CFrame.new(-36, 24, -76) * faceOut, 9, BRASS, 0.5)
	gear(CFrame.new(-26.5, 37, -76) * faceOut, 6, TEAL, -0.75)
	gear(CFrame.new(36, 26, -76) * faceOut, 8, CORAL, -0.55)

	-- course board + gadget stand, angled at the spawn
	local board = part("MapBoard", Vector3.new(18, 11, 1.2), CFrame.new(34, 8, 34) * CFrame.Angles(0, math.rad(48), 0), INK, M.Metal)
	label(board, Enum.NormalId.Front, "COURSES", CREAM)
	label(board, Enum.NormalId.Back, "COURSES", CREAM)
	local stand = part("GadgetStand", Vector3.new(18, 11, 1.2), CFrame.new(-34, 8, 34) * CFrame.Angles(0, math.rad(-48), 0), INK, M.Metal)
	label(stand, Enum.NormalId.Front, "GADGETS", CREAM)
	label(stand, Enum.NormalId.Back, "GADGETS", CREAM)
	for _, b in { board, stand } do
		local base = LOBBY_CF:ToObjectSpace(b.CFrame)
		part("BoardTrim", Vector3.new(19.4, 12.4, 0.8), base, BRASS, M.Metal)
		for _, s in { -1, 1 } do
			part("BoardLeg", Vector3.new(1.2, 8, 1.2), base * CFrame.new(s * 7, -7, 0), WOOD, M.Wood)
		end
	end

	return lobby
end

LobbyGen.LOBBY_CF = LOBBY_CF

return LobbyGen
