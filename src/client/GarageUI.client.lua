--!strict
-- The Workshop. A lit turntable with your rig on it, a tray of parts, and one ticket that
-- says what the chosen part does and what to press. Point at a part (or tap it) and the
-- rig wears it and the stat bars show the difference before you pay. For a part that is on the
-- rig the same plate shows the PLAN: what the next level changes on the road, before and after,
-- and the knacks that come at levels 3 and 5.
-- Built once; everything after that only changes colours, words and sizes.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local KartParts = require(Shared:WaitForChild("KartParts"))
local Knacks = require(Shared:WaitForChild("Knacks"))
local KartModel = require(Shared:WaitForChild("KartModel"))
local PartPicture = require(Shared:WaitForChild("PartPicture"))
local Goals = require(Shared:WaitForChild("Goals"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local Quality = require(Shared:WaitForChild("Quality"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local buyRemote = remotes:WaitForChild("BuyPart") :: RemoteEvent
local equipRemote = remotes:WaitForChild("EquipPart") :: RemoteEvent
local upgradeRemote = remotes:WaitForChild("UpgradePart") :: RemoteEvent
local cardRemote = remotes:WaitForChild("SelectCard") :: RemoteEvent
local paintRemote = remotes:WaitForChild("SelectPaint") :: RemoteEvent

-- ============ state (all of it published by the server) ============
local function owned(): { [string]: number }
	return K.json(player:GetAttribute("OwnedJson"))
end
local function coinsNow(): number
	return (player:GetAttribute("Coins") :: number?) or 0
end
local function activeIndex(): number
	return (player:GetAttribute("ActiveCard") :: number?) or 1
end
local function cards(): { any }
	return K.json(player:GetAttribute("CardsJson")) :: any
end
local function activeCard(): { loadout: { [string]: string }, paint: string }
	local c = cards()[activeIndex()]
	return { loadout = KartParts.sanitize(c and c.loadout), paint = c and c.paint or Rivals.DEFAULT_PAINT }
end

-- what the player is looking at
local slot = "frame" -- a part slot, or "paint"
local picked: string? = nil -- part or paint id; nil = whatever is on the rig
local hovered: string? = nil
local flipped = false -- ALL STATS instead of the plan, or the other way round
local upgradeFocus = false -- pointing at UPGRADE: show what the next level gives
local refresh: () -> ()
local pick: (id: string) -> ()

-- ============ shell: 1240 x 640 ============
local W, H = 1240, 640
local TOP = 68
local gui = K.screen("Workshop", 21)
-- larger than the screen, so it also covers the strip beside Roblox's top bar
local shade = K.new("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 500, 1, 500), BackgroundColor3 = Color3.fromRGB(20, 26, 44), Text = "", AutoButtonColor = false, Selectable = false, Visible = false }, gui) :: TextButton
local panel = K.frame(shade, UDim2.fromOffset(W, H), UDim2.fromScale(0.5, 0.5))
panel.AnchorPoint = Vector2.new(0.5, 0.5)
K.fitIn(panel, W + 28, H + 16)

local function close()
	K.close(shade)
end

K.sign(panel, "WORKSHOP", UDim2.fromOffset(214, 52), UDim2.fromOffset(0, 2), K.TEAL)
local purse = K.frame(panel, UDim2.fromOffset(196, 46), UDim2.new(1, -340, 0, 5), K.INK, 23)
K.edge(purse, 2)
K.icon(purse, "coin", 32, UDim2.fromOffset(9, 7))
local coinText = K.text(purse, "", 28, { Position = UDim2.fromOffset(50, 0), Size = UDim2.new(1, -60, 1, -2), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local starPlate = K.frame(panel, UDim2.fromOffset(118, 46), UDim2.new(1, -470, 0, 5), K.INK, 23)
K.edge(starPlate, 2)
local starText = K.text(starPlate, "", 27, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Center })
local doneButton = K.button(panel, "DONE", UDim2.fromOffset(124, 50), UDim2.new(1, -124, 0, 3), K.CORAL, close)
doneButton.TextSize = 27

-- three rigs you can keep and swap between
type RigTab = { button: TextButton, chip: Frame, rim: UIStroke, label: TextLabel }
local rigTabs: { RigTab } = {}
for i = 1, KartParts.CARD_COUNT do
	local b = K.button(panel, "", UDim2.fromOffset(130, 48), UDim2.fromOffset(236 + (i - 1) * 142, 4), K.INK2, function()
		picked, hovered = nil, nil
		cardRemote:FireServer(i)
	end)
	local chip = K.shape(b, 24, 23, 18, 26, K.CORAL, 5)
	local label = K.text(b, ("Rig %d"):format(i), 24, { Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -48, 1, -3), FontFace = K.DISPLAY })
	local rim = K.edge(b, 4)
	rigTabs[i] = { button = b, chip = chip, rim = rim, label = label }
end

-- ============ slot rail ============
type SlotTab = { button: TextButton, icons: { Frame }, label: TextLabel }
local slotTabs: { [string]: SlotTab } = {}
local SLOT_IDS = table.clone(KartParts.SLOTS)
table.insert(SLOT_IDS, "paint")
for i, id in SLOT_IDS do
	local b = K.button(panel, "", UDim2.fromOffset(150, 74), UDim2.fromOffset(0, TOP + 4 + (i - 1) * 82), K.INK2, function()
		if slot ~= id then
			slot, picked, hovered, flipped = id, nil, nil, false
			refresh()
		end
	end)
	-- one drawing per state: recolouring every piece of an icon isn't worth it
	local icons = { K.icon(b, id, 38, UDim2.fromOffset(12, 17), K.SAND), K.icon(b, id, 38, UDim2.fromOffset(12, 17), K.INK, K.BRASS) }
	for _, icon in icons do
		K.wiggleOn(b, icon)
	end
	local label = K.text(b, id == "paint" and "Paint" or KartParts.SLOT_LABELS[id], 24, { Position = UDim2.fromOffset(60, 0), Size = UDim2.new(1, -62, 1, -4), FontFace = K.DISPLAY })
	slotTabs[id] = { button = b, icons = icons, label = label }
end

-- ============ the stage ============
local STAGE_W, STAGE_H = 540, 356
local stage = K.new("TextButton", { Position = UDim2.fromOffset(166, TOP + 4), Size = UDim2.fromOffset(STAGE_W, STAGE_H), BackgroundColor3 = K.BLUEPRINT, Text = "", AutoButtonColor = false, Selectable = false, ClipsDescendants = true }, panel) :: TextButton
K.corner(stage, 10)
K.shade(stage, Color3.new(1, 1, 1), Color3.fromRGB(120, 130, 160))
K.edge(stage, 4)
K.blueprint(stage, STAGE_W, STAGE_H)
-- the pool of lamplight behind the rig
local lamp = K.frame(stage, UDim2.fromOffset(500, 420), UDim2.fromOffset(20, -50), Color3.fromRGB(255, 232, 178))
local lampFade = K.new("UIGradient", {
	Rotation = 90,
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.5, 0.78), NumberSequenceKeypoint.new(1, 1) }),
}, lamp)
pcall(function() -- a recent addition; without it the light simply falls from above
	lampFade.Type = Enum.GradientType.Elliptical
end)

local LIGHT = Color3.fromRGB(255, 240, 214)
local SHADE = Color3.fromRGB(112, 117, 142) -- the side away from the lamp
local view = K.new("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = SHADE, LightColor = LIGHT, LightDirection = Vector3.new(-1, -1.6, -0.8) }, stage) :: ViewportFrame
local viewCam = K.new("Camera", { FieldOfView = 32 }, view) :: Camera
view.CurrentCamera = viewCam

local function standPart(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Parent = view
	return p
end
local LYING = CFrame.Angles(0, 0, math.rad(90)) -- cylinders run along X; the rig's road is at y = -3.5
standPart(Vector3.new(0.8, 24, 24), CFrame.new(0, -3.9, 0) * LYING, Color3.fromRGB(150, 104, 62), Enum.Material.Wood, Enum.PartType.Cylinder)
standPart(Vector3.new(1.1, 25.6, 25.6), CFrame.new(0, -4.25, 0) * LYING, Color3.fromRGB(222, 170, 72), Enum.Material.Metal, Enum.PartType.Cylinder)
standPart(Vector3.new(0.05, 15, 15), CFrame.new(0, -3.46, 0) * LYING, Color3.fromRGB(40, 28, 24), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder).Transparency = 0.6
for i = 1, 14 do
	local a = i / 14 * 2 * math.pi
	standPart(Vector3.one * 0.8, CFrame.new(math.cos(a) * 12.8, -4.25, math.sin(a) * 12.8), Color3.fromRGB(255, 206, 104), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
end

local previewKey = ""
local function drawPreview(loadout: { [string]: string }, paint: string, levels: { [string]: number })
	local topper = player:GetAttribute("TopperId") :: string?
	local key = paint .. "|" .. (topper or "")
	for _, s in KartParts.SLOTS do
		key ..= "|" .. loadout[s] .. tostring(levels[loadout[s]] or 1) -- a level changes its metal
	end
	if key == previewKey then
		return
	end
	previewKey = key
	local old = view:FindFirstChild("Rig")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Rig"
	local root = Instance.new("Part")
	root.Size = Vector3.new(6, 2, 9)
	root.Anchored = true
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	KartModel.Build(model, root, { loadout = loadout, paint = Rivals.paintColor(paint), levels = levels, topper = topper }, false)
	for _, d in model:GetDescendants() do
		if d:IsA("SurfaceGui") and d.Parent and d.Parent:IsA("BasePart") then
			d.Parent.Transparency = 1 -- a picture shows no writing, and a race number is nothing without it
		end
	end
	model.Parent = view
end

-- turning: drag, right stick, or leave it alone and it goes round by itself
local angle, height, spin = 0.6, 12, 0
local idleAt, punch, stick = 0, 0, 0
local dragging: InputObject? = nil
local dragFrom = Vector2.zero
stage.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = input
		dragFrom = Vector2.new(input.Position.X, input.Position.Y)
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stick = math.abs(input.Position.X) > 0.2 and input.Position.X or 0
	elseif dragging and (input == dragging or (dragging.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)) then
		local at = Vector2.new(input.Position.X, input.Position.Y)
		local moved = at - dragFrom
		dragFrom = at
		angle -= moved.X * 0.011
		height = math.clamp(height + moved.Y * 0.06, 2, 24)
		spin = -moved.X * 0.25
		idleAt = os.clock() + 2.5
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input == dragging or (dragging and input.UserInputType == Enum.UserInputType.MouseButton1) then
		dragging = nil
	end
end)
-- a band of light crosses each showpiece card now and then
local glints: { [string]: { UIGradient } } = {} -- by slot
local GLINT_EVERY, GLINT_TAKES = 4.5, 1.8
local function shine()
	local list = glints[slot]
	if not list or GuiService.ReducedMotionEnabled then
		return
	end
	for i, g in list do
		local t = (os.clock() - i * 0.35) % GLINT_EVERY / GLINT_TAKES
		g.Offset = Vector2.new(math.min(t, 1) * 2.4 - 1.2, 0)
	end
end
local function turn(dt: number)
	shine()
	if stick ~= 0 then
		spin = -stick * 2.6
		idleAt = os.clock() + 2.5
	end
	if not dragging then
		local rest = os.clock() > idleAt and 0.35 or 0
		spin += (rest - spin) * (1 - math.exp(-4 * dt))
		angle += spin * dt
	end
	punch *= math.exp(-7 * dt)
	viewCam.FieldOfView = 32 - punch * 7
	local around = math.sqrt(36 * 36 - height * height)
	viewCam.CFrame = CFrame.lookAt(Vector3.new(math.sin(angle) * around, height, math.cos(angle) * around), Vector3.new(0, 0.7, 0))
	-- the lamp hangs over your left shoulder, so there is a lit side and a dark one all the way round
	view.LightDirection = viewCam.CFrame:VectorToWorldSpace(Vector3.new(0.65, -0.9, -0.9))
end

local ratingPlate = K.frame(stage, UDim2.fromOffset(258, 40), UDim2.fromOffset(12, 12), K.INK, 8)
K.edge(ratingPlate, 2)
local ratingText = K.text(ratingPlate, "", 25, { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(170, 38), FontFace = K.DISPLAY })
local ratingDiff = K.text(ratingPlate, "", 25, { Position = UDim2.fromOffset(180, 0), Size = UDim2.fromOffset(68, 38), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Right })
local showPlate = K.frame(stage, UDim2.fromOffset(170, 40), UDim2.new(1, -182, 0, 12), K.BRASS, 8)
K.edge(showPlate, 2)
K.text(showPlate, "SHOWPIECE", 25, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center })
showPlate.Visible = false
local turnHint = K.text(stage, "", 21, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(204, 30), BackgroundTransparency = 0.25, BackgroundColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center })
K.corner(turnHint, 15)
Prompts.watch(function()
	turnHint.Text = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and "Right stick turns it" or "Drag to turn it"
end)

-- ============ stat bars ============
local statBox = K.panel(panel, UDim2.fromOffset(STAGE_W, 196), UDim2.fromOffset(166, H - 196))
local statTitle = K.text(statBox, "", 22, { Position = UDim2.fromOffset(26, 8), Size = UDim2.new(1, -190, 0, 28), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextTruncate = Enum.TextTruncate.AtEnd })
local flip = K.button(statBox, "", UDim2.fromOffset(128, 38), UDim2.new(1, -146, 0, 5), K.INK3, function()
	flipped = not flipped
	refresh()
end)
flip.TextSize = 21
local barPage = K.frame(statBox, UDim2.fromScale(1, 1), UDim2.new())
local planPage = K.frame(statBox, UDim2.fromScale(1, 1), UDim2.new())
planPage.Visible = false
type Bar = { base: Frame, diff: Frame, value: TextLabel }
local bars: { [string]: Bar } = {}
for i, s in KartParts.STATS do
	local x = (i - 1) % 2 * 252 + 26
	local y = (i - 1) // 2 * 49 + 38
	K.text(barPage, KartParts.STAT_LABELS[s], 21, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(150, 28) })
	local value = K.text(barPage, "", 23, { Position = UDim2.fromOffset(x + 130, y), Size = UDim2.fromOffset(104, 28), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Right })
	local track = K.frame(barPage, UDim2.fromOffset(234, 12), UDim2.fromOffset(x, y + 29), Color3.fromRGB(12, 16, 28), 6)
	local diff = K.frame(track, UDim2.fromScale(0, 1), UDim2.new(), K.GOOD, 6)
	local base = K.frame(track, UDim2.fromScale(0, 1), UDim2.new(), K.CREAM, 6)
	base.ZIndex = 2
	bars[s] = { base = base, diff = diff, value = value }
end
local function frac(x: number): number
	return math.clamp((x - 0.7) / 1.4, 0.02, 1) -- the furthest any stat goes is 2.1
end
local function drawStats(now: KartParts.Stats, would: KartParts.Stats?)
	for _, s in KartParts.STATS do
		local a = (now :: any)[s] :: number
		local b = would and (would :: any)[s] :: number or a
		local bar = bars[s]
		-- cream shows what you keep; green is gained, red is lost
		K.tween(bar.base, 0.2, { Size = UDim2.fromScale(frac(math.min(a, b)), 1) })
		K.tween(bar.diff, 0.2, { Size = UDim2.fromScale(frac(math.max(a, b)), 1) })
		bar.diff.BackgroundColor3 = b >= a and K.GOOD or K.BAD
		local d = math.round((b - a) * 100)
		bar.value.Text = d == 0 and tostring(math.round(a * 100)) or ("%d  %+d"):format(math.round(b * 100), d)
		bar.value.TextColor3 = d == 0 and K.CREAM or d > 0 and K.GOOD or K.BAD
	end
	K.count(ratingText, now.rating, function(n)
		return ("Rig rating %d"):format(n)
	end)
	local d = would and would.rating - now.rating or 0
	ratingDiff.Text = d == 0 and "" or ("%+d"):format(d)
	ratingDiff.TextColor3 = d >= 0 and K.GOOD or K.BAD
end

-- ============ the plan: what a level changes on the road ============
type PlanRow = { label: TextLabel, base: Frame, diff: Frame, value: TextLabel }
local planRows: { PlanRow } = {}
for i = 1, 2 do
	local y = 16 + i * 30
	local label = K.text(planPage, "", 21, { Position = UDim2.fromOffset(26, y), Size = UDim2.fromOffset(206, 28) })
	local track = K.frame(planPage, UDim2.fromOffset(104, 14), UDim2.fromOffset(236, y + 8), Color3.fromRGB(12, 16, 28), 7)
	local diff = K.frame(track, UDim2.fromScale(0, 1), UDim2.new(), K.GOOD, 7)
	local base = K.frame(track, UDim2.fromScale(0, 1), UDim2.new(), K.CREAM, 7)
	base.ZIndex = 2
	local value = K.text(planPage, "", 23, { Position = UDim2.fromOffset(346, y), Size = UDim2.fromOffset(170, 28), RichText = true, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Right })
	planRows[i] = { label = label, base = base, diff = diff, value = value }
end
-- five steps along a brass rail; the two that bring a knack carry its name
type Step = { lamp: Frame, number: TextLabel, plate: Frame?, name: TextLabel? }
local steps: { Step } = {}
K.shape(planPage, 270, 124, 480, 4, Color3.fromRGB(134, 86, 34), 2)
for i, x in { 38, 78, 104, 294, 320 } do
	local plate, name: TextLabel? = nil :: Frame?, nil
	if Knacks.of("frame", i) then
		plate = K.frame(planPage, UDim2.fromOffset(172, 30), UDim2.fromOffset(x, 109), K.INK2, 15)
		name = K.text(plate :: Frame, "", 20, { Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -40, 1, -1), FontFace = K.DISPLAY, TextTruncate = Enum.TextTruncate.AtEnd })
		x += 15
	end
	local lamp = K.shape(planPage, x, 124, 26, 26, K.INK2, 13)
	lamp.ZIndex = 2
	K.new("UIStroke", { Color = Color3.fromRGB(214, 160, 70), Thickness = 2 }, lamp)
	local number = K.text(lamp, tostring(i), 19, { Size = UDim2.new(1, 0, 1, -1), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
	steps[i] = { lamp = lamp, number = number, plate = plate, name = name }
end
local planNote = K.text(planPage, "", 21, { Position = UDim2.fromOffset(26, 142), Size = UDim2.new(1, -52, 0, 50), RichText = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, LineHeight = 0.92 })

type Fitting = { loadout: { [string]: string }, levels: { [string]: number } }
local function factsOf(rig: Fitting): { Knacks.Fact }
	return Knacks.facts(slot, KartParts.computeStats(rig.loadout, rig.levels), Knacks.work(rig.loadout, rig.levels))
end
-- `level` is the part's own, before anything is paid; `coming` is one more, or nil
local function drawPlan(before: Fitting, after: Fitting, level: number, coming: number?)
	local a, b = factsOf(before), factsOf(after)
	-- the bars are full at what a top level part does here
	local full = table.clone(after.levels)
	full[after.loadout[slot]] = KartParts.MAX_LEVEL
	local best = factsOf({ loadout = after.loadout, levels = full })
	for i, row in planRows do
		local was, is, top = a[i], b[i], best[i]
		local function share(f: Knacks.Fact): number
			return math.clamp(f.less and top.value / f.value or f.value / top.value, 0.04, 1)
		end
		local x, y = share(was), share(is)
		row.label.Text = is.label
		K.tween(row.base, 0.2, { Size = UDim2.fromScale(math.min(x, y), 1) })
		K.tween(row.diff, 0.2, { Size = UDim2.fromScale(math.max(x, y), 1) })
		local color = (is.value < was.value) == (is.less == true) and K.GOOD or K.BAD
		row.diff.BackgroundColor3 = color
		row.value.Text = was.words == is.words and is.words or ('<font color="#%s">%s →</font> <font color="#%s">%s</font>'):format(K.SAND:ToHex(), was.words, color:ToHex(), is.words)
	end
	for i, step in steps do
		local lit, next = i <= level, i == coming
		step.lamp.BackgroundColor3 = lit and K.BRASS or next and K.GOOD or K.INK2
		step.number.TextColor3 = (lit or next) and K.INK or K.SAND
		local knack = Knacks.of(slot, i)
		if step.plate and step.name and knack then
			step.plate.BackgroundColor3 = lit and Color3.fromRGB(116, 74, 30) or next and Color3.fromRGB(34, 92, 70) or K.INK2
			step.name.Text = knack.name
			step.name.TextColor3 = (lit or next) and K.CREAM or K.SAND
		end
	end
	local knack, at = Knacks.ahead(slot, level)
	local lead = knack and (at == coming and "NEW" or ("At level %d"):format(at)) or "Yours"
	knack = knack or Knacks.of(slot, Knacks.SECOND)
	if knack then
		planNote.Text = ('<font color="#%s">%s: %s.</font> %s'):format((at == coming and K.GOOD or K.BRASS):ToHex(), lead, knack.name, knack.text)
	end
end

-- ============ trays: one per slot, built the first time it is opened ============
local TRAY_X, TRAY_W = 722, 518
type Card = { button: TextButton, rim: UIStroke, name: TextLabel, holder: Frame, fancy: boolean?, foot: Frame, footKey: string, part: KartParts.Part?, tab: Frame }
type Tray = { frame: Frame, cards: { [string]: Card }, order: { string } }
local trays: { [string]: Tray } = {}

-- a showpiece's card: velvet, a gold rim, its name in lights
local VELVET = Color3.fromRGB(82, 30, 48)
local GLINT = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.38, 1),
	NumberSequenceKeypoint.new(0.5, 0.5),
	NumberSequenceKeypoint.new(0.62, 1),
	NumberSequenceKeypoint.new(1, 1),
})
local function gild(card: Card, part: KartParts.Part)
	local b = card.button
	b.BackgroundColor3 = VELVET
	card.name.TextColor3 = K.BRASS
	card.rim.Enabled = true
	local band = K.frame(b, UDim2.fromScale(1, 1), UDim2.new(), Color3.fromRGB(255, 236, 190), 8)
	band.ZIndex = 2
	local glint = K.new("UIGradient", { Transparency = GLINT, Rotation = 20, Offset = Vector2.new(-1.2, 0) }, band) :: UIGradient
	local list = glints[part.slot] or {}
	glints[part.slot] = list
	table.insert(list, glint)
	local flag = K.frame(b, UDim2.fromOffset(84, 20), UDim2.fromOffset(6, 6), K.BRASS, 4)
	flag.ZIndex = 3
	K.text(flag, "SHOWPIECE", 16, { Size = UDim2.new(1, 0, 1, -1), FontFace = K.DISPLAY, TextColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center })
end

local function makeCard(tray: Tray, id: string, name: string, w: number, h: number, cols: number, gap: number): Card
	local i = #tray.order
	local b = K.new("TextButton", { Name = id, Position = UDim2.fromOffset(i % cols * (w + gap), i // cols * (h + gap)), Size = UDim2.fromOffset(w, h), BackgroundColor3 = K.PAPER, Text = "" }, tray.frame) :: TextButton
	K.corner(b, 8)
	local holder = K.frame(b, UDim2.new(1, -8, 0, h - 65), UDim2.fromOffset(4, 4))
	local label = K.text(b, name, 22, { Position = UDim2.new(0, 6, 1, -63), Size = UDim2.new(1, -12, 0, 26), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })
	local foot = K.frame(b, UDim2.new(1, 0, 0, 26), UDim2.new(0, 0, 1, -37)) -- clear of the lip
	foot.ZIndex = 3 -- over the lip that `dress` adds
	K.dress(b, 8)
	local rim = K.edge(b, 4)
	rim.Enabled = false
	-- hung on the part that is on the rig now
	local tab = K.shape(b, w - 16, 16, 26, 26, K.TEAL, 13)
	K.icon(tab, "tick", 18, UDim2.fromOffset(4, 4))
	tab.ZIndex = 3
	local card: Card = { button = b, rim = rim, name = label, holder = holder, fancy = nil, foot = foot, footKey = "", part = nil, tab = tab }
	tray.cards[id] = card
	table.insert(tray.order, id)

	local function look()
		hovered = id
		refresh()
	end
	local function lookAway()
		if hovered == id then
			hovered = nil
			refresh()
		end
	end
	b.MouseEnter:Connect(function()
		if not Prompts.onTouch() then -- a finger "enters" but never leaves
			look()
		end
	end)
	b.MouseLeave:Connect(lookAway)
	b.SelectionGained:Connect(look)
	b.SelectionLost:Connect(lookAway)
	b.Activated:Connect(function()
		pick(id)
	end)
	return card
end

local function trayFor(which: string): Tray
	local made = trays[which]
	if made then
		return made
	end
	local tray: Tray = { frame = K.frame(panel, UDim2.fromOffset(TRAY_W, 376), UDim2.fromOffset(TRAY_X, TOP + 4)), cards = {}, order = {} }
	tray.frame.Visible = false
	trays[which] = tray
	if which == "paint" then
		local function pot(id: string, name: string, color: Color3)
			local card = makeCard(tray, id, name, 79, 68, 6, 8)
			card.name.Visible = false -- the ticket below says it, larger
			card.holder.Size = UDim2.new(1, -8, 1, -34)
			card.foot.Position = UDim2.new(0, 0, 1, -29)
			card.holder.BackgroundTransparency = 0
			card.holder.BackgroundColor3 = color
			K.corner(card.holder, 6)
		end
		for _, p in Rivals.STARTER_PAINTS do
			pot(p.id, p.name, p.color)
		end
		for _, p in Rivals.PRIZE_PAINTS do
			if not p.pack then
				pot(p.id, p.name, p.color)
			end
		end
		for _, r in Rivals.list do
			pot(r.id, r.paintName, r.color)
		end
		for _, p in Rivals.PRIZE_PAINTS do -- last, so nobody sees a gap where one is hidden
			if p.pack then
				pot(p.id, p.name, p.color)
			end
		end
	else
		for _, part in KartParts.bySlot[which] do
			local card = makeCard(tray, part.id, part.name, 166, 119, 3, 10)
			card.part = part
			if part.showpiece then
				gild(card, part)
			end
		end
	end
	return tray
end

-- pictures come in one per frame, so opening a tray never hitches
local pictureRun = 0
local function fillPictures(tray: Tray)
	local fancy = Quality.fancy()
	pictureRun += 1
	local mine = pictureRun
	task.spawn(function()
		for _, id in tray.order do
			local card = tray.cards[id]
			local part = card.part
			if part and card.fancy ~= fancy then
				if fancy then
					RunService.Heartbeat:Wait()
					if mine ~= pictureRun or not K.isOpen(shade) then
						return
					end
				end
				card.fancy = fancy
				K.clear(card.holder)
				if fancy then
					PartPicture.draw(card.holder, part)
				else
					local disc = K.shape(card.holder, 79, 31, 58, 58, part.color, 29)
					K.icon(disc, part.slot, 40, UDim2.fromOffset(9, 9), K.INK)
				end
			end
		end
	end)
end

-- ============ the ticket: what it is, what it does, what to press ============
local ticket = K.ticket(panel, UDim2.fromOffset(TRAY_W, 182), UDim2.fromOffset(TRAY_X, H - 182), shade.BackgroundColor3)
local tName = K.text(ticket, "", 30, { Position = UDim2.fromOffset(22, 8), Size = UDim2.fromOffset(310, 36), FontFace = K.DISPLAY, TextColor3 = K.INK, TextTruncate = Enum.TextTruncate.AtEnd })
local tMods = K.text(ticket, "", 21, { Position = UDim2.fromOffset(22, 46), Size = UDim2.fromOffset(310, 58), RichText = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, FontFace = K.BODY_BOLD, TextColor3 = K.PAPER_INK })
local tBlurb = K.text(ticket, "", 21, { Position = UDim2.fromOffset(22, 108), Size = UDim2.fromOffset(310, 64), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = K.PAPER_INK })
K.dashes(ticket, 342, 8, 166, true, Color3.fromRGB(196, 176, 140))

type PriceButton = { button: TextButton, title: TextLabel, price: TextLabel, row: Frame }
local function priceButton(y: number, onClick: () -> ()): PriceButton
	local b = K.button(ticket, "", UDim2.fromOffset(150, 72), UDim2.fromOffset(355, y), K.CORAL, onClick)
	local title = K.text(b, "", 26, { Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 4), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
	local row = K.frame(b, UDim2.new(1, 0, 0, 28), UDim2.fromOffset(0, 36))
	K.icon(row, "coin", 24, UDim2.fromOffset(28, 1))
	local price = K.text(row, "", 23, { Position = UDim2.fromOffset(58, 0), Size = UDim2.new(1, -60, 1, 0), FontFace = K.DISPLAY })
	return { button = b, title = title, price = price, row = row }
end
local function setButton(b: PriceButton, title: string?, price: number?, color: Color3)
	b.button.Visible = title ~= nil
	if title then
		b.title.Text = title
		b.row.Visible = price ~= nil
		b.title.Size = UDim2.new(1, 0, 0, price and 34 or 60)
		b.price.Text = price and K.comma(price) or ""
		b.button.BackgroundColor3 = color
	end
end
local stateNote = K.text(ticket, "", 25, { Position = UDim2.fromOffset(355, 14), Size = UDim2.fromOffset(150, 66), FontFace = K.DISPLAY, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = K.GOOD_INK })
local levelNote = K.text(ticket, "", 23, { Position = UDim2.fromOffset(355, 96), Size = UDim2.fromOffset(150, 66), FontFace = K.DISPLAY, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = K.PAPER_INK })

-- how much of a showpiece's price is saved already
local savedTrack = K.frame(ticket, UDim2.fromOffset(134, 10), UDim2.fromOffset(363, 162), Color3.fromRGB(206, 184, 144), 5)
local savedFill = K.frame(savedTrack, UDim2.fromScale(0, 1), UDim2.new(), K.CORAL, 5)

local function shortBy(cost: number): boolean
	local short = cost - coinsNow()
	if short > 0 then
		K.shake(purse)
		Bus.fire("toast", ("You need %s more coins. Races and jobs pay."):format(K.comma(short)))
	end
	return short > 0
end
local function pickedId(): string
	local card = activeCard()
	return picked or (slot == "paint" and card.paint or card.loadout[slot])
end
local main = priceButton(12, function()
	local id = pickedId()
	if slot == "paint" then
		paintRemote:FireServer(id)
		Bus.fire("fitted")
		return
	end
	local part = KartParts.byId[id]
	if owned()[id] then
		equipRemote:FireServer(slot, id)
		Bus.fire("fitted")
	elseif not shortBy(part.cost) then
		buyRemote:FireServer(id)
		equipRemote:FireServer(slot, id)
	end
end)
local upgrade = priceButton(96, function()
	local part = KartParts.byId[pickedId()]
	local level = part and owned()[part.id]
	if level and level < KartParts.MAX_LEVEL and not shortBy(KartParts.upgradeCost(part, level)) then
		upgradeRemote:FireServer(part.id)
	end
end)
local function focusUpgrade(on: boolean)
	return function()
		upgradeFocus = on
		refresh()
	end
end
upgrade.button.MouseEnter:Connect(focusUpgrade(true))
upgrade.button.MouseLeave:Connect(focusUpgrade(false))
upgrade.button.SelectionGained:Connect(focusUpgrade(true))
upgrade.button.SelectionLost:Connect(focusUpgrade(false))

local function modLine(part: KartParts.Part): string
	local bits = {}
	for _, s in KartParts.STATS do
		local m = part.mods[s]
		if m then
			-- no-break spaces keep "+20% Pull" on one line
			local words = ("%+d%% %s"):format(math.round(m * 100), KartParts.STAT_LABELS[s]):gsub(" ", "\u{A0}")
			table.insert(bits, ('<font color="#%s">%s</font>'):format((m > 0 and K.GOOD_INK or K.BAD_INK):ToHex(), words))
		end
	end
	return #bits > 0 and table.concat(bits, "   ") or "No strengths, no weaknesses."
end

-- ============ the moment something is really yours ============
-- The server's answer sets this off, not the click.
local stamp = K.text(stage, "", 44, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(STAGE_W / 2, 92), Size = UDim2.fromOffset(300, 70), BackgroundTransparency = 0, BackgroundColor3 = K.CORAL, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, Rotation = -7, Visible = false, ZIndex = 5 })
K.corner(stamp, 8)
K.new("UIStroke", { Color = K.CREAM, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, stamp)
local stampScale = K.new("UIScale", {}, stamp) :: UIScale
local stampRun = 0
local function celebrate(text: string, id: string)
	stampRun += 1
	local mine = stampRun
	stamp.Text = text
	stamp.Visible = true
	stampScale.Scale = 1.9
	K.tween(stampScale, 0.16, { Scale = 1 })
	punch = 1
	view.LightColor = Color3.new(1, 1, 1)
	view.Ambient = Color3.new(1, 1, 1)
	K.tween(view, 0.5, { LightColor = LIGHT, Ambient = SHADE })
	K.burst(stage, UDim2.fromOffset(STAGE_W / 2, 190), 24)
	local tray = trays[slot]
	local card = tray and tray.cards[id]
	if card then
		K.burst(tray.frame, card.button.Position + UDim2.fromOffset(83, 60), 10)
	end
	task.delay(1.3, function()
		if mine ~= stampRun then
			return
		end
		K.leave(stampScale, 0.2, { Scale = 0 })
		task.wait(0.2)
		if mine == stampRun then
			stamp.Visible = false
		end
	end)
end
local known: { [string]: number }? = nil
local function noticeNews(levels: { [string]: number })
	local before = known
	known = levels
	if not before then
		return
	end
	for id, level in levels do
		local was = before[id]
		if not was then
			Bus.fire("bought")
			local part = KartParts.byId[id]
			celebrate(part and part.showpiece and "SHOWPIECE!" or "NEW PART!", id)
		elseif level > was then
			Bus.fire("bought")
			local part = KartParts.byId[id]
			local knack = part and Knacks.of(part.slot, level)
			celebrate(knack and knack.name:upper() .. "!" or ("LEVEL %d!"):format(level), id)
		end
	end
end

-- ============ drawing ============
-- a card's bottom line only changes when its key does
local function setFoot(card: Card, key: string, draw: (Frame) -> ())
	if card.footKey ~= key then
		card.footKey = key
		K.clear(card.foot)
		draw(card.foot)
	end
end

local function refreshParts(tray: Tray, card: any, levels: { [string]: number }, coins: number)
	for id, c in tray.cards do
		local part = c.part :: KartParts.Part
		local level = levels[id]
		local afford = coins >= part.cost
		-- paper = yours or within reach; dark = not yet
		local bright = level ~= nil or afford
		c.button.BackgroundColor3 = level and K.PAPER or afford and Color3.fromRGB(226, 206, 168) or K.INK2
		c.name.TextColor3 = bright and K.INK or K.SAND
		c.tab.Visible = card.loadout[part.slot] == id
		local on = pickedId() == id
		if part.showpiece then -- always gold; thicker when it is the one picked
			c.button.BackgroundColor3 = on and VELVET:Lerp(K.CORAL, 0.35) or VELVET
			c.name.TextColor3 = K.BRASS
			c.rim.Thickness = on and 6 or 2
		else
			c.rim.Enabled = on
		end
		if level then
			setFoot(c, "L" .. level, function(foot)
				K.pips(foot, level, KartParts.MAX_LEVEL, 13, UDim2.new(0.5, -41, 0, 6), Color3.fromRGB(214, 194, 156))
			end)
		elseif part.showpiece then
			local have = math.clamp(coins, 0, part.cost)
			setFoot(c, "S" .. have, function(foot)
				local track = K.frame(foot, UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 1), Color3.fromRGB(36, 14, 24), 6)
				if have > 0 then
					K.frame(track, UDim2.fromScale(math.max(have / part.cost, 0.06), 1), UDim2.new(), afford and K.BRASS or Color3.fromRGB(176, 112, 40), 6)
				end
				local coin = K.icon(track, "coin", 18, UDim2.fromOffset(4, 2))
				coin.ZIndex = 2
				K.text(track, afford and K.comma(part.cost) or ("%s / %s"):format(K.comma(have), K.comma(part.cost)), 18, { Position = UDim2.fromOffset(20, 0), Size = UDim2.new(1, -24, 1, -1), ZIndex = 2, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = afford and K.INK or K.CREAM })
			end)
		else
			setFoot(c, afford and "yes" or "no", function(foot)
				K.icon(foot, "coin", 22, UDim2.new(0.5, -40, 0, 2))
				K.text(foot, K.comma(part.cost), 22, { Position = UDim2.new(0.5, -13, 0, 0), Size = UDim2.fromOffset(80, 26), FontFace = K.DISPLAY, TextColor3 = afford and K.INK or K.SAND })
			end)
		end
	end
end

-- A paint from the shop is only here once it is yours: anywhere else it would be an advert
local function packOwned(): boolean
	return player:GetAttribute("StarterOwned") == true
end
local function paintInfo(id: string): (string, string, boolean, string)
	for _, p in Rivals.STARTER_PAINTS do
		if p.id == id then
			return p.name, "Yours from the start.", true, "Yours"
		end
	end
	local prize = Rivals.prizeById[id]
	if prize and prize.pack then
		return prize.name, "It leaves two ribbons of light behind your rig.", packOwned(), packOwned() and "Yours" or ""
	elseif prize then
		local days = (player:GetAttribute("DaysVisited") :: number?) or 0
		local medals = (player:GetAttribute("MedalTotal") :: number?) or 0
		local duo = (player:GetAttribute("DuoRaces") :: number?) or 0
		local got, need = prize.days and days or prize.duo and duo or medals, prize.days or prize.duo or prize.medals or 0
		if Rivals.prizeWon(prize, days, medals, duo) or player:GetAttribute("AdminUnlockAll") == true then
			local with = prize.extra and (" It brings the %s."):format(prize.extra) or ""
			return prize.name, "It leaves two ribbons of light behind your rig." .. with, true, "Yours"
		end
		local how = prize.days and ("Play on %d different days"):format(need) or prize.duo and ("Finish %d group races with the same friend"):format(need) or ("Collect %d medals"):format(need)
		return prize.name, ("%s to win it, with ribbons of light%s."):format(how, prize.extra and " and the " .. prize.extra or prize.duo and " for you both" or ""), false, ("%d of %d"):format(got, need)
	end
	local r = Rivals.byId[id]
	local wins = K.json(player:GetAttribute("RivalWinsJson"))[id] or 0
	local open = wins >= 2 or player:GetAttribute("AdminUnlockAll") == true
	if open then
		return r.paintName, (r.look.hat == "none" and "Won from %s." or "Won from %s. You wear their hat with it."):format(r.name), true, "Yours"
	end
	return r.paintName, (r.look.hat == "none" and "Beat %s twice in a Showdown to win this paint. %d of 2 so far." or "Beat %s twice in a Showdown to win this paint and their hat. %d of 2 so far."):format(r.name, wins), false, ("%d of 2"):format(wins)
end

local function refreshPaint(tray: Tray, card: any)
	for id, c in tray.cards do
		local prize = Rivals.prizeById[id]
		c.button.Visible = not (prize and prize.pack) or packOwned()
		local _, _, open, short = paintInfo(id)
		c.button.BackgroundColor3 = open and K.PAPER or K.INK2
		c.holder.BackgroundTransparency = open and 0 or 0.55
		c.tab.Visible = card.paint == id
		c.rim.Enabled = pickedId() == id
		setFoot(c, short, function(foot)
			if not open then
				K.icon(foot, "lock", 14, UDim2.fromOffset(5, 6), K.SAND)
			end
			K.text(foot, short, 16, { Position = UDim2.fromOffset(open and 0 or 18, 0), Size = UDim2.new(1, open and 0 or -18, 1, 0), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = open and K.PAPER_INK or K.SAND })
		end)
	end
end

local function refreshTicket(id: string, card: any, levels: { [string]: number }, coins: number)
	stateNote.Text, levelNote.Text = "", ""
	savedTrack.Visible, showPlate.Visible = false, false
	if slot == "paint" then
		local name, note, open = paintInfo(id)
		tName.Text, tMods.Text, tBlurb.Text = name, "", note
		tBlurb.Position = UDim2.fromOffset(22, 48)
		local on = card.paint == id
		setButton(main, open and not on and "PAINT IT" or nil, nil, K.TEAL)
		setButton(upgrade, nil, nil, K.INK)
		stateNote.TextColor3 = on and K.GOOD_INK or K.BAD_INK
		stateNote.Text = on and "ON YOUR RIG" or not open and "LOCKED" or ""
		return
	end
	local part = KartParts.byId[id]
	local level = levels[id]
	tName.Text, tMods.Text, tBlurb.Text = part.name, modLine(part), part.blurb
	tBlurb.Position = UDim2.fromOffset(22, 108)
	stateNote.TextColor3 = K.GOOD_INK
	showPlate.Visible = part.showpiece == true
	if not level then
		local can = coins >= part.cost
		setButton(main, "BUY", part.cost, can and K.CORAL or K.INK3)
		setButton(upgrade, nil, nil, K.INK)
		savedTrack.Visible = part.showpiece == true and not can
		savedFill.Size = UDim2.fromScale(math.clamp(coins / part.cost, 0, 1), 1)
		levelNote.Text = can and "" or ("%s coins short"):format(K.comma(part.cost - coins))
		return
	end
	local on = card.loadout[slot] == id
	setButton(main, not on and "FIT" or nil, nil, K.TEAL)
	stateNote.Text = on and "ON YOUR RIG" or ""
	if level < KartParts.MAX_LEVEL then
		local cost = KartParts.upgradeCost(part, level)
		setButton(upgrade, "UPGRADE", cost, coins >= cost and K.CORAL or K.INK3)
	else
		setButton(upgrade, nil, nil, K.INK)
		levelNote.Text = "TOP LEVEL"
	end
end

refresh = function()
	if not K.isOpen(shade) then
		return
	end
	local card = activeCard()
	local levels, coins = owned(), coinsNow()
	local id = hovered or pickedId()
	noticeNews(levels)

	K.count(coinText, coins)
	starText.Text = ("★ %d"):format((player:GetAttribute("TotalStars") :: number?) or 0)
	local saved = cards()
	for i, tab in rigTabs do
		local on = i == activeIndex()
		tab.button.BackgroundColor3 = on and K.INK3 or K.INK2
		tab.rim.Enabled = on
		tab.label.TextColor3 = on and K.CREAM or K.SAND
		tab.chip.BackgroundColor3 = Rivals.paintColor(saved[i] and saved[i].paint)
	end
	for tabId, tab in slotTabs do
		local on = tabId == slot
		tab.button.BackgroundColor3 = on and K.BRASS or K.INK2
		tab.icons[1].Visible, tab.icons[2].Visible = not on, on
		tab.label.TextColor3 = on and K.INK or K.CREAM
	end

	local tray = trayFor(slot)
	for which, t in trays do
		if which == slot and not t.frame.Visible then -- pulled out like a drawer
			t.frame.Position = UDim2.fromOffset(TRAY_X + 46, TOP + 4)
			K.spring(t.frame, 0.28, { Position = UDim2.fromOffset(TRAY_X, TOP + 4) })
		end
		t.frame.Visible = which == slot
	end
	fillPictures(tray)
	if slot == "paint" then
		refreshPaint(tray, card)
	else
		refreshParts(tray, card, levels, coins)
	end
	refreshTicket(id, card, levels, coins)
	-- the button a gamepad just used may be gone: step to the next one
	local at = GuiService.SelectedObject
	if at and not at.Visible and (at == main.button or at == upgrade.button) then
		K.select(upgrade.button.Visible and upgrade.button or main.button.Visible and main.button or tray.cards[pickedId()].button)
	end

	-- the rig as it would be
	local now = KartParts.computeStats(card.loadout, levels)
	if slot == "paint" then
		drawPreview(card.loadout, id, levels)
		drawStats(now, nil)
		statTitle.Text = "Your rig"
		barPage.Visible, planPage.Visible, flip.Visible = true, false, false
		return
	end
	local part = KartParts.byId[id]
	local level = levels[id]
	local fitted = card.loadout[slot] == id
	local shown = card.loadout
	if not fitted then
		shown = table.clone(card.loadout)
		shown[slot] = id
	end
	-- a finger can't point without pressing, so touch always sees the next level
	local ahead = level ~= nil and level < KartParts.MAX_LEVEL and (upgradeFocus or (fitted and Prompts.onTouch()))
	local wouldLevels = levels
	if ahead then
		wouldLevels = table.clone(levels)
		wouldLevels[id] = level + 1
	end
	drawPreview(shown, card.paint, wouldLevels)
	drawStats(now, (ahead or not fitted) and KartParts.computeStats(shown, wouldLevels) or nil)
	statTitle.Text = ahead and ("With the %s at level %d"):format(part.name, level + 1) or fitted and "Your rig" or ("With the %s"):format(part.name)

	-- a part on the rig (or one whose UPGRADE is pointed at) shows its plan, any other the six stats
	local plan = (fitted or ahead) ~= flipped
	barPage.Visible, planPage.Visible, flip.Visible = not plan, plan, true
	flip.Text = plan and "ALL STATS" or fitted and "UPGRADES" or "ON THE ROAD"
	if plan then
		local own = level or 1
		local coming = (fitted or ahead) and own < KartParts.MAX_LEVEL and own + 1 or nil
		local after = levels
		if coming then
			after = table.clone(levels)
			after[id] = coming
			statTitle.Text = ("%s: level %d to %d"):format(part.name, own, coming)
		elseif fitted then
			statTitle.Text = part.name .. ": top level"
		end
		drawPlan({ loadout = coming and shown or card.loadout, levels = levels }, { loadout = shown, levels = after }, own, coming)
	elseif not fitted then
		-- a knack belongs to the part that earned it
		local worn = Knacks.of(slot, (levels[card.loadout[slot]] or 1) >= Knacks.SECOND and Knacks.SECOND or Knacks.FIRST)
		if worn and (levels[card.loadout[slot]] or 1) >= Knacks.FIRST and (level or 1) < Knacks.FIRST then
			statTitle.Text ..= (", no %s yet"):format(worn.name)
		end
	end
end

-- a press picks the part; on a gamepad it also moves on to the button that acts
pick = function(id: string)
	picked, upgradeFocus = id, false -- a finger that pressed UPGRADE never "left" it
	Bus.fire("uiClick")
	refresh()
	if main.button.Visible then
		K.select(main.button)
	elseif upgrade.button.Visible then
		K.select(upgrade.button)
	end
end

-- several attributes change per purchase; draw once per frame, not once each
local queued = false
local function queueDraw()
	if queued or not K.isOpen(shade) then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		refresh()
	end)
end
for _, attr in { "Coins", "OwnedJson", "CardsJson", "ActiveCard", "RivalWinsJson", "AdminUnlockAll", "TotalStars", "StarterOwned", "TopperId" } do
	player:GetAttributeChangedSignal(attr):Connect(queueDraw)
end

local turning: RBXScriptConnection? = nil
local function closed()
	if turning then
		turning:Disconnect()
		turning = nil
	end
	hovered, dragging, upgradeFocus = nil, nil, false
	known = nil
	pictureRun += 1
end
Bus.on("openGarage", function()
	if K.isOpen(shade) then
		return
	end
	picked = nil
	-- something worth buying within reach: land on it. (No save yet looks like owning nothing.)
	local best: KartParts.Part? = nil
	if player:GetAttribute("OwnedJson") ~= nil then
		best = Goals.nextPart(player)
	end
	local land = best ~= nil and best.cost > 0 and best.cost <= coinsNow()
	if best and land then
		slot, picked = best.slot, best.id
	end
	K.open(shade, panel, slotTabs[slot].button, closed)
	turning = RunService.RenderStepped:Connect(turn)
	refresh()
	if land then
		K.select(main.button) -- a gamepad starts on BUY
	end
end)
Bus.on("launch", close)
Quality.watch(queueDraw)
