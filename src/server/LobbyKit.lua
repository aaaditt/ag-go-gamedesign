--!strict
-- Building blocks for the yard (LobbyGen, LobbyWorks, LobbyFair). Every CFrame here is
-- relative to the middle of the plaza floor; the race gate is towards -Z.

local CollectionService = game:GetService("CollectionService")

local LodChunks = require(script.Parent:WaitForChild("LodChunks"))

local SHADOW_GIRTH = 4 -- thinner things don't earn a shadow
local LOBBY_CF = CFrame.new(0, 1300, 700)
local M = Enum.Material

local Kit = {}

Kit.LOBBY_CF = LOBBY_CF
Kit.INK = Color3.fromRGB(38, 50, 78)
Kit.CREAM = Color3.fromRGB(255, 244, 220)
Kit.BRASS = Color3.fromRGB(222, 170, 72)
Kit.CORAL = Color3.fromRGB(242, 92, 66)
Kit.TEAL = Color3.fromRGB(38, 160, 150)
Kit.WOOD = Color3.fromRGB(150, 106, 68)
Kit.STONE = Color3.fromRGB(196, 184, 166)
Kit.IRON = Color3.fromRGB(74, 80, 96)
Kit.GLOW = Color3.fromRGB(255, 206, 128)
Kit.BALL = Enum.PartType.Ball
Kit.CYL = Enum.PartType.Cylinder
Kit.UP = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder upright

local DISPLAY = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local BODY = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.ExtraBold)

local function dress(p: BasePart, parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?)
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = LOBBY_CF * cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	LodChunks.trimShadow(p, SHADOW_GIRTH)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
end

-- decoration: walked through, never touched
function Kit.part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	if shape then
		p.Shape = shape
	end
	dress(p, parent, name, size, cf, color, material)
	return p
end

-- the same, but you can stand on it or bump into it
function Kit.solid(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Kit.part(parent, name, size, cf, color, material, shape)
	p.CanCollide = true
	p.CanQuery = true
	return p
end

-- an upright cylinder, `at` is the middle of its foot
function Kit.drum(parent: Instance, name: string, at: Vector3, height: number, width: number, color: Color3, material: Enum.Material?, solid: boolean?): Part
	local make = solid and Kit.solid or Kit.part
	return make(parent, name, Vector3.new(height, width, width), CFrame.new(at + Vector3.new(0, height / 2, 0)) * Kit.UP, color, material, Kit.CYL)
end

-- high side towards +Z
function Kit.wedge(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): WedgePart
	local p = Instance.new("WedgePart")
	dress(p, parent, name, size, cf, color, material)
	return p
end

-- a ball mesh can stretch; PartType.Ball cannot
function Kit.egg(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Kit.part(parent, name, size, cf, color, material)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

function Kit.model(parent: Instance, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- moving models must arrive whole
	model.Parent = parent
	return model
end

-- a round toothed plate; `cf` points its axle along X. speed 0 = stands still
function Kit.gear(parent: Instance, cf: CFrame, radius: number, color: Color3, speed: number)
	local model = Kit.model(parent, "Gear")
	model.PrimaryPart = Kit.part(model, "Disc", Vector3.new(1, radius * 2, radius * 2), cf, color, M.Metal, Kit.CYL)
	for k = 0, 5 do
		Kit.part(model, "Tooth", Vector3.new(0.9, radius * 2.35, radius * 0.32), cf * CFrame.Angles(math.rad(k * 30), 0, 0), color, M.Metal)
	end
	Kit.part(model, "Ring", Vector3.new(1.3, radius * 1.35, radius * 1.35), cf, Kit.INK, M.Metal, Kit.CYL)
	Kit.part(model, "Hub", Vector3.new(1.8, radius * 0.6, radius * 0.6), cf, color, M.Metal, Kit.CYL)
	if speed ~= 0 then
		model:SetAttribute("SpinAxis", Vector3.xAxis)
		model:SetAttribute("SpinSpeed", speed)
		CollectionService:AddTag(model, "Spinner")
	end
end

-- LobbyLife turns these on near the camera. `always` keeps one on light graphics too.
function Kit.steam(at: BasePart, rate: number, size: number, speed: number, always: boolean?): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Steam"
	e.Enabled = false
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(250, 246, 240), Color3.fromRGB(214, 214, 224))
	e.Size = NumberSequence.new(size * 0.4, size)
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.5, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Rate = rate
	e.Lifetime = NumberRange.new(2.5, 4)
	e.Speed = NumberRange.new(speed * 0.8, speed)
	e.SpreadAngle = Vector2.new(9, 9)
	e.RotSpeed = NumberRange.new(-25, 25)
	e.LightInfluence = 0.7
	e.EmissionDirection = Enum.NormalId.Right -- cylinders stand on their X axis
	e:SetAttribute("Always", always)
	e.Parent = at
	CollectionService:AddTag(e, "LobbySteam")
	return e
end

function Kit.light(at: BasePart, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = Kit.GLOW
	light.Range = range
	light.Brightness = brightness
	light.Parent = at
	CollectionService:AddTag(light, "LobbyLamp")
end

-- ============ lettering ============
local function surface(target: BasePart, face: Enum.NormalId): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Face"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 32
	gui.LightInfluence = 0.25 -- readable in shade
	gui.MaxDistance = 400
	gui.Parent = target
	return gui
end

local function text(gui: SurfaceGui, name: string, words: string, color: Color3, top: number, height: number, font: Font): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.Size = UDim2.fromScale(0.92, height)
	t.Position = UDim2.fromScale(0.04, top)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.FontFace = font
	t.Text = words
	t.TextColor3 = color
	t.Parent = gui
	return t
end

function Kit.label(target: BasePart, face: Enum.NormalId, words: string, color: Color3, under: string?): TextLabel
	local gui = surface(target, face)
	if under then
		text(gui, "Under", under, Kit.BRASS, 0.7, 0.24, BODY)
		return text(gui, "Words", words, color, 0.02, 0.7, DISPLAY)
	end
	return text(gui, "Words", words, color, 0.08, 0.84, DISPLAY)
end

-- A notice board on legs, read from its -Z side. The panel carries `name`; its rows are
-- labels called Row1, Row2... `cf` is on the ground.
function Kit.board(parent: Instance, name: string, cf: CFrame, title: string, color: Color3, rows: { string }, foot: string): Part
	local W, H, MID = 15, 10, 7.4
	local panel = Kit.solid(parent, name, Vector3.new(W, H, 0.8), cf * CFrame.new(0, MID, 0), Kit.INK, M.Metal)
	Kit.part(parent, "BoardTrim", Vector3.new(W + 1, H + 1, 0.5), cf * CFrame.new(0, MID, 0.2), Kit.BRASS, M.Metal)
	for _, s in { -1, 1 } do
		Kit.solid(parent, "BoardLeg", Vector3.new(1, 13.4, 1), cf * CFrame.new(s * (W / 2 + 0.7), 6.7, 0.1), Kit.WOOD, M.Wood)
		Kit.part(parent, "BoardFoot", Vector3.new(1.8, 0.8, 4), cf * CFrame.new(s * (W / 2 + 0.7), 0.4, 0.1), Kit.IRON, M.Metal)
		local roof = CFrame.new(s * (W / 4 + 0.6), 14, 0) * CFrame.Angles(0, 0, math.rad(-s * 13))
		Kit.part(parent, "BoardRoof", Vector3.new(W / 2 + 2, 0.5, 4.4), cf * roof, color, M.WoodPlanks)
	end
	for _, x in { -3.5, 3.5 } do
		Kit.part(parent, "BoardLamp", Vector3.one * 0.9, cf * CFrame.new(x, 13, -1.2), Kit.GLOW, M.Neon, Kit.BALL)
	end

	local gui = surface(panel, Enum.NormalId.Front)
	local plank = Kit.part(parent, "BoardHead", Vector3.new(W, 2.2, 0.3), cf * CFrame.new(0, MID + H / 2 - 1.1, -0.45), color, M.SmoothPlastic)
	Kit.label(plank, Enum.NormalId.Front, title, Kit.CREAM)
	local each = 0.62 / #rows
	for i, row in rows do
		local t = text(gui, "Row" .. i, row, Kit.CREAM, 0.245 + (i - 1) * each, each * 0.86, BODY)
		t.TextXAlignment = Enum.TextXAlignment.Left
	end
	text(gui, "Foot", foot, Kit.BRASS, 0.88, 0.09, BODY)
	return panel
end

-- ============ strings of lights and flags ============
local FLAGS = { Kit.CORAL, Kit.CREAM, Kit.TEAL, Kit.BRASS }

local function hook(anchor: BasePart, from: Vector3, towards: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.CFrame = CFrame.lookAt(from, from + towards) * CFrame.Angles(0, math.rad(90), 0) -- a Beam leaves along +X
	a.Parent = anchor
	return a
end

-- a rope hanging from a to b, `sag` studs low in the middle, with `count` things on it
function Kit.rope(anchor: BasePart, a: Vector3, b: Vector3, sag: number, count: number, kind: "lamps" | "flags" | "bare")
	local third, drop = (b - a) / 3, Vector3.new(0, -sag * 4 / 3, 0)
	local beam = Instance.new("Beam")
	beam.Attachment0 = hook(anchor, a, third + drop)
	beam.Attachment1 = hook(anchor, b, third - drop)
	beam.CurveSize0 = (third + drop).Magnitude
	beam.CurveSize1 = (third - drop).Magnitude
	beam.Width0, beam.Width1 = 0.16, 0.16
	beam.Segments = 12
	beam.FaceCamera = true
	beam.Color = ColorSequence.new(Kit.INK)
	beam.Transparency = NumberSequence.new(0)
	beam.LightInfluence = 1
	beam.Parent = anchor
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	for i = 1, count do
		local t = (i - 0.5) / count
		local p = a:Lerp(b, t) - Vector3.new(0, 4 * t * (1 - t) * sag, 0)
		if kind == "lamps" then
			Kit.part(anchor, "Bulb", Vector3.one * 0.8, CFrame.new(p - Vector3.new(0, 0.4, 0)), Kit.GLOW, M.Neon, Kit.BALL)
		elseif kind == "flags" then
			local along = CFrame.lookAt(p, p + flat) * CFrame.new(0, -1, 0) * CFrame.Angles(0, 0, math.rad(180))
			Kit.wedge(anchor, "Flag", Vector3.new(0.12, 2, 1.7), along, FLAGS[i % #FLAGS + 1], M.Fabric)
		end
	end
end

return Kit
