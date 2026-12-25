--!strict
-- Your own rig in the yard, on this player's machine only: parked left of the way to the race
-- gate, nose to the spawn. It wears what the active card wears, idles, and shows off a new part
-- once you look at it. Walk up to it or click it for the Workshop. Its bay grows with your
-- rank (BAY below). The yard only marks the place: the unseen part HomeBay (server/LobbyFair).
-- RigMotion turns whatever turns on it, as on any other rig.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local KartModel = require(Shared:WaitForChild("KartModel"))
local KartParts = require(Shared:WaitForChild("KartParts"))
local Newcomer = require(Shared:WaitForChild("Newcomer"))
local Ranks = require(Shared:WaitForChild("Ranks"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local lobby = workspace:WaitForChild("Lobby")
local marker = lobby:WaitForChild("HomeBay", 30)
if not (marker and marker:IsA("BasePart")) then
	return -- a hand-made yard without a place for it
end
local HOME = (marker :: BasePart).CFrame -- on the floor; -Z is the way the rig faces

local M = Enum.Material
local v, at = Vector3.new, CFrame.new
local BRASS, WOOD, INK = Color3.fromRGB(222, 170, 72), Color3.fromRGB(150, 106, 68), Color3.fromRGB(38, 50, 78)
local GOLD, GLOW, STEEL = Color3.fromRGB(255, 200, 70), Color3.fromRGB(255, 206, 128), Color3.fromRGB(164, 168, 178)
local CLOTH = Color3.fromRGB(38, 160, 150)
local PAVING, PLANKS = 0.14, 0.36 -- how high the ground is, without and with planks

local folder = Instance.new("Folder")
folder.Name = "OwnRig"
folder.Parent = workspace

local function add(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = HOME * cf
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

-- ============ the bay ============
-- Each step adds to the ones before; all six together are 25 parts. Nothing is taller than
-- 11.6 studs: from the spawn, the Workshop gate's sign is seen just over it.
type Step = { rank: number, build: (Instance, string) -> () }
local BAY: { Step } = {
	{ rank = 1, build = function(bay) -- a chalk square
		for _, s in { -1, 1 } do
			add(bay, "Chalk", v(0.35, 0.12, 17.2), at(s * 5.7, PAVING, 0), K.CREAM, M.SmoothPlastic)
			add(bay, "Chalk", v(11.05, 0.12, 0.35), at(0, PAVING, s * 8.4), K.CREAM, M.SmoothPlastic)
		end
	end },
	{ rank = 5, build = function(bay) -- planks, and a rack of tools
		add(bay, "Planks", v(10.8, 0.3, 16.2), at(0, PLANKS - 0.15, 0), WOOD, M.WoodPlanks)
		add(bay, "Rack", v(10.8, 4.6, 0.3), at(0, 2.4, 9.1), WOOD:Lerp(INK, 0.35), M.WoodPlanks)
		add(bay, "Spanner", v(0.5, 2.8, 0.2), at(4.3, 2.9, 8.85) * CFrame.Angles(0, 0, 0.3), STEEL, M.Metal)
		add(bay, "Saw", v(2.2, 0.8, 0.2), at(-4, 3.6, 8.85) * CFrame.Angles(0, 0, -0.25), K.CORAL, M.Metal)
		add(bay, "SpareWheel", v(0.4, 2.2, 2.2), at(-4, 1.7, 8.75) * CFrame.Angles(0, math.rad(90), 0), INK, M.Rubber, Enum.PartType.Cylinder)
	end },
	{ rank = 10, build = function(bay) -- brass rails
		for _, s in { -1, 1 } do
			add(bay, "Rail", v(0.35, 0.35, 16.6), at(s * 5.7, 1.9, 0.5), BRASS, M.Metal)
			add(bay, "RailPost", v(0.45, 2.1, 0.45), at(s * 5.7, 1.05, -7.8), BRASS, M.Metal)
		end
	end },
	{ rank = 15, build = function(bay) -- lamps
		for _, s in { -1, 1 } do
			add(bay, "LampPost", v(0.35, 5, 0.35), at(s * 5.7, 2.5, -8.4), INK, M.Metal)
			add(bay, "Lamp", Vector3.one * 1.1, at(s * 5.7, 5.4, -8.4), GLOW, M.Neon, Enum.PartType.Ball)
		end
	end },
	{ rank = 20, build = function(bay, title) -- a banner with your title
		for _, s in { -1, 1 } do
			add(bay, "BannerPost", v(0.5, 10.4, 0.5), at(s * 5.6, 5.2, 9.3), INK, M.Metal)
		end
		add(bay, "BannerRod", v(12, 0.4, 0.4), at(0, 10.3, 9.2), BRASS, M.Metal)
		local cloth = add(bay, "Banner", v(10.4, 2.9, 0.2), at(0, 8.7, 9.2), CLOTH, M.Fabric)
		local gui = K.new("SurfaceGui", { Face = Enum.NormalId.Front, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = 32, LightInfluence = 0.25, MaxDistance = 200 }, cloth)
		K.text(gui, title, 60, { Size = UDim2.fromScale(0.92, 0.8), Position = UDim2.fromScale(0.04, 0.1), TextScaled = true, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
	end },
	{ rank = 30, build = function(bay) -- a gold gear rising behind it all
		local axle = at(0, 6.7, 9.9)
		add(bay, "Gear", v(0.4, 8.2, 8.2), axle * CFrame.Angles(0, math.rad(90), 0), GOLD, M.Metal, Enum.PartType.Cylinder)
		for k = 0, 2 do
			add(bay, "GearTeeth", v(1.5, 9.8, 0.36), axle * CFrame.Angles(0, 0, math.rad(k * 60)), GOLD, M.Metal)
		end
	end },
}

local bay: Folder? = nil
local bayKey = ""
local floor = PAVING -- what the rig stands on
local function drawBay()
	local rank = math.max((player:GetAttribute("Rank") :: number?) or 1, 1)
	local title = Ranks.title(rank)
	local steps = 0
	for _, step in BAY do
		steps += rank >= step.rank and 1 or 0
	end
	local key = steps .. title
	if key == bayKey then
		return
	end
	bayKey = key
	if bay then
		bay:Destroy()
	end
	local made = Instance.new("Folder")
	made.Name = "Bay"
	for i = 1, steps do
		BAY[i].build(made, title)
	end
	made.Parent = folder
	bay = made
	floor = steps >= 2 and PLANKS or PAVING
end

-- ============ the rig ============
-- For the toppers: a module Shared/Toppers with `fit(model, root, id)` puts one on. Until
-- there is one, nothing happens.
local function fitTopper(model: Model, root: BasePart)
	local id = player:GetAttribute("TopperId")
	local module = Shared:FindFirstChild("Toppers")
	if type(id) ~= "string" or id == "" or not (module and module:IsA("ModuleScript")) then
		return
	end
	local ok, problem = pcall(function()
		local toppers = (require :: any)(module)
		if type(toppers.fit) == "function" then
			toppers.fit(model, root, id)
		end
	end)
	if not ok then
		warn("[OwnRig] topper: " .. tostring(problem))
	end
end

local rig: Model? = nil
local rigKey = ""
local beam: SpotLight? = nil
local sparks: ParticleEmitter? = nil
local function drawRig(card: any, levels: { [string]: number })
	local loadout = KartParts.sanitize(card.loadout)
	local paint = card.paint or Rivals.DEFAULT_PAINT
	local key = ("%s|%s|%.2f"):format(tostring(paint), tostring(player:GetAttribute("TopperId")), floor)
	for _, slot in KartParts.SLOTS do
		key ..= "|" .. loadout[slot] .. tostring(levels[loadout[slot]] or 1)
	end
	if key == rigKey then
		return
	end
	rigKey = key
	if rig then
		rig:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "OwnRig"
	-- the box the rig is measured from; it also takes the clicks
	local root = add(model, "Chassis", v(6, 2, 9), at(0, floor + 3.5, 0), INK, M.SmoothPlastic)
	model.PrimaryPart = root
	KartModel.Build(model, root, { loadout = loadout, paint = Rivals.paintColor(paint), levels = levels, detail = false, who = player.Name }, false)
	fitTopper(model, root)
	for _, d in model:GetDescendants() do -- the light rig casts none: its largest pieces ground it
		if d:IsA("BasePart") and d.Transparency < 0.5 and math.max(d.Size.X, d.Size.Y, d.Size.Z) > 4 then
			d.CastShadow = true
		end
	end

	beam = K.new("SpotLight", { Face = Enum.NormalId.Front, Range = 22, Angle = 75, Brightness = 1.2, Color = GLOW, Shadows = false }, K.new("Attachment", { Position = v(0, 0.5, -5) }, root))
	sparks = K.new("ParticleEmitter", {
		Rate = 0,
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(GOLD, K.CREAM),
		Size = NumberSequence.new(1.1, 0),
		Lifetime = NumberRange.new(0.7, 1.3),
		Speed = NumberRange.new(10, 18),
		SpreadAngle = Vector2.new(70, 70),
		Acceleration = v(0, -16, 0),
		LightEmission = 0.7,
		LightInfluence = 0,
	}, root)
	for _, d in model:GetDescendants() do
		if d:IsA("Attachment") and d.Name == "Puff" then -- a slow breath from the engine
			K.new("ParticleEmitter", {
				Rate = 1.6,
				Texture = "rbxasset://textures/particles/smoke_main.dds",
				Color = ColorSequence.new(K.CREAM),
				Size = NumberSequence.new(0.6, 2.4),
				Transparency = NumberSequence.new(0.55, 1),
				Lifetime = NumberRange.new(1.2, 2),
				Speed = NumberRange.new(2, 3.5),
				SpreadAngle = Vector2.new(14, 14),
				LightInfluence = 0.7,
			}, d)
			break
		end
	end

	local box = add(model, "Touch", v(9, 7, 17), at(0, floor + 3.5, 0), INK, M.SmoothPlastic)
	box.Transparency = 1
	box.CanQuery = true -- for the click; it stops nobody and the camera sees through it
	local click = K.new("ClickDetector", { MaxActivationDistance = 90 }, box) :: ClickDetector
	click.MouseClick:Connect(function()
		if not K.menuOpen() and not player:GetAttribute("Covered") and not player:GetAttribute("Arriving") then
			Bus.fire("uiClick")
			Bus.fire("openGarage")
		end
	end)
	model.Parent = folder
	rig = model
end

-- ============ its sign ============
-- low, at the corner by the avenue, so that it hides neither the rig nor the gates
local post = add(folder, "SignSpot", Vector3.one, at(-4.2, 1.5, -10), INK, M.SmoothPlastic)
post.Transparency = 1
local sign = K.new("BillboardGui", { Size = UDim2.new(7.4, 24, 2.5, 10), LightInfluence = 0, MaxDistance = 90, Adornee = post, ResetOnSpawn = false }, post)
local plate = K.frame(sign, UDim2.new(1, -8, 1, -8), UDim2.fromOffset(4, 4), K.INK, 8)
K.edge(plate, 3)
local function line(top: number, height: number, color: Color3): TextLabel
	return K.text(plate, "", 30, { Position = UDim2.fromScale(0.05, top), Size = UDim2.fromScale(0.9, height), TextScaled = true, FontFace = K.DISPLAY, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Center })
end
local upper, lower = line(0.05, 0.52, K.CREAM), line(0.57, 0.36, K.BRASS)
local newsUntil = 0
local function drawSign()
	if os.clock() < newsUntil then
		return
	end
	upper.Text = Newcomer.is(player) and "THIS IS YOUR RIG" or ("YOUR RIG  %d"):format((player:GetAttribute("Rating") :: number?) or 0)
	lower.Text = "WORKSHOP"
end

-- ============ what is new on it ============
local known: { [string]: number }? = nil -- as last looked at
local news: string? = nil -- waits until somebody is looking
local function notice(levels: { [string]: number })
	local before = known
	known = levels
	for id, level in before and levels or {} do
		local was, part = (before :: any)[id], KartParts.byId[id]
		if part and level > (was or 0) then
			news = was and ("%s, level %d"):format(part.name, level) or part.name
		end
	end
end
local function flourish(model: Model, words: string)
	newsUntil = os.clock() + 4
	upper.Text, lower.Text = "NEW!", words
	if sparks then
		sparks:Emit(45)
	end
	if not GuiService.ReducedMotionEnabled then
		model:SetAttribute("Mood", "cheer") -- it hops
	end
	task.delay(2.4, function()
		model:SetAttribute("Mood", nil)
	end)
	task.delay(4.05, drawSign)
end

-- ============ keeping it up to date ============
local queued = false
local function refresh()
	if queued then
		return -- the server sets several of these together
	end
	queued = true
	task.delay(0.3, function()
		queued = false
		local cards = K.json(player:GetAttribute("CardsJson")) :: any
		local card = cards[(player:GetAttribute("ActiveCard") :: number?) or 1]
		if not card or player:GetAttribute("OwnedJson") == nil then
			return -- the save isn't here yet
		end
		local levels = K.json(player:GetAttribute("OwnedJson")) :: { [string]: number }
		drawBay()
		drawRig(card, levels)
		notice(levels)
		drawSign()
	end)
end
for _, attr in { "CardsJson", "ActiveCard", "OwnedJson", "TopperId", "Rank", "Rating", "Finishes", "BestTimesJson" } do
	player:GetAttributeChangedSignal(attr):Connect(refresh)
end
refresh()

-- ============ idling, looking and walking up ============
local racing = false
Bus.on("playMode", function(on: boolean)
	racing = on
end)

local REV_TIME = 0.9
local revAt, revUntil = os.clock() + 4, 0
local outside = false -- walked away since the last visit; one visit opens it once
local since = 0
RunService.Heartbeat:Connect(function(dt)
	since += dt
	if since < 0.15 then
		return
	end
	since = 0
	local model, cam = rig, workspace.CurrentCamera
	if not (model and cam) or racing then
		outside = false
		return
	end
	local busy = K.menuOpen() or player:GetAttribute("Covered") or player:GetAttribute("Arriving")

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local spot = HOME:PointToObjectSpace(root.Position)
		local inside = math.abs(spot.X) < 5.2 and math.abs(spot.Z) < 8.2 and spot.Y > 0 and spot.Y < 7
		if inside and outside and not busy then
			outside = false
			Bus.fire("openGarage")
			return
		end
		outside = not inside and (outside or not busy)
	end
	if busy then
		return
	end

	local now = os.clock()
	local seen, onScreen = cam:WorldToViewportPoint(HOME.Position + v(0, 4, 0))
	if not onScreen or seen.Z > 90 then
		return
	end
	if news then
		local words = news
		news = nil
		flourish(model, words)
		revAt, revUntil = now + 6, 0
	elseif revUntil > 0 and now > revUntil then
		revUntil = 0
		model:SetAttribute("Mood", nil)
	elseif now > revAt and not GuiService.ReducedMotionEnabled then -- a shiver, and the lamps flare
		revAt, revUntil = now + 5 + math.random() * 4, now + REV_TIME
		model:SetAttribute("Mood", "rev")
	end
	if beam then
		beam.Brightness = revUntil > 0 and 2.6 or 1.2
	end
end)
