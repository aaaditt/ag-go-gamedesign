--!strict
-- Gadget button (in race), the gadget shelf (pick one before launching), and the
-- on-screen side of every gadget effect: boosts, domes, incoming warnings.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local selectRemote = remotes:WaitForChild("SelectGadget") :: RemoteEvent
local useRemote = remotes:WaitForChild("UseGadget") :: RemoteEvent
local fxRemote = remotes:WaitForChild("GadgetFx") :: RemoteEvent

local racing = false

local function equipped(): Gadgets.GadgetDef
	return Gadgets.byId[(player:GetAttribute("GadgetId") :: string?) or ""] or Gadgets.byId[Gadgets.DEFAULT]
end

-- ============ race button ============
local gui = K.screen("GadgetHUD", 2)
local btn = K.new("TextButton", {
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -28, 1, -132),
	Size = UDim2.fromOffset(112, 112),
	BackgroundColor3 = K.CORAL,
	Text = "",
	Visible = false,
}, gui) :: TextButton
K.corner(btn, 56)
K.fit(btn)
local ring = K.new("UIStroke", { Color = K.CREAM, Thickness = 5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, btn)
local glyph = K.text(btn, "", 30, { Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 22), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local pips = K.text(btn, "", 18, { Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 62), TextXAlignment = Enum.TextXAlignment.Center })
local keyHint = K.text(btn, "Q", 16, { Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -28, 0, 0), BackgroundTransparency = 0, BackgroundColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center, FontFace = K.DISPLAY })
K.corner(keyHint, 14)
Prompts.watch(function()
	keyHint.Visible = not Prompts.onTouch()
	keyHint.Text = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and "X" or "Q"
end)

local function refreshButton()
	local g = equipped()
	local n = (player:GetAttribute("GadgetCharges") :: number?) or 0
	btn.Visible = racing
	btn.BackgroundColor3 = n > 0 and g.color:Lerp(K.INK, 0.15) or K.INK2
	ring.Transparency = n > 0 and 0 or 0.7
	glyph.Text = g.glyph
	glyph.TextTransparency = n > 0 and 0 or 0.5
	pips.Text = string.rep("●", n) .. string.rep("○", Gadgets.MAX_CHARGES - n)
end
local lastCharges = 0
player:GetAttributeChangedSignal("GadgetCharges"):Connect(function()
	local n = (player:GetAttribute("GadgetCharges") :: number?) or 0
	refreshButton()
	if racing and n > lastCharges then
		Bus.fire("chargeGained")
		K.pop(btn)
	end
	lastCharges = n
end)
player:GetAttributeChangedSignal("GadgetId"):Connect(refreshButton)

local function use()
	if racing and ((player:GetAttribute("GadgetCharges") :: number?) or 0) > 0 then
		useRemote:FireServer()
	end
end
btn.Activated:Connect(use)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and (input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonX) then
		use()
	end
end)

-- ============ shelf ============
local shelfGui = K.screen("GadgetShelf", 20)
local shade = K.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(), BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, Visible = false }, shelfGui)
local shelf = K.frame(shade, UDim2.fromOffset(1080, 580), UDim2.fromScale(0.5, 0.5), K.INK, 18)
shelf.AnchorPoint = Vector2.new(0.5, 0.5)
K.fit(shelf)
K.text(shelf, "GADGETS", 40, { Position = UDim2.fromOffset(32, 18), Size = UDim2.fromOffset(300, 48), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local starCount = K.text(shelf, "", 20, { Position = UDim2.fromOffset(240, 26), Size = UDim2.fromOffset(560, 36), TextColor3 = K.SAND })
K.button(shelf, "CLOSE", UDim2.fromOffset(110, 42), UDim2.new(1, -142, 0, 22), K.INK3, function()
	shade.Visible = false
end)
local grid = K.frame(shelf, UDim2.new(1, -64, 1, -100), UDim2.fromOffset(32, 82))
K.new("UIGridLayout", { CellSize = UDim2.fromOffset(196, 224), CellPadding = UDim2.fromOffset(9, 14), SortOrder = Enum.SortOrder.LayoutOrder }, grid)

local function drawShelf()
	K.clear(grid)
	local stars = (player:GetAttribute("TotalStars") :: number?) or 0
	local all = player:GetAttribute("AdminUnlockAll") == true
	starCount.Text = ("Carry one per race. You have %d ★. Crates on the course refill it."):format(stars)
	for i, g in Gadgets.list do
		local open = all or stars >= g.starsNeeded
		local mine = equipped().id == g.id
		local card = K.frame(grid, UDim2.new(), UDim2.new(), mine and K.INK3 or K.INK2, 12)
		card.LayoutOrder = i
		if mine then
			K.new("UIStroke", { Color = K.BRASS, Thickness = 3 }, card)
		end
		local disc = K.text(card, open and g.glyph or "★" .. g.starsNeeded, 20, { Size = UDim2.fromOffset(64, 64), Position = UDim2.fromOffset(14, 14), BackgroundTransparency = 0, BackgroundColor3 = open and g.color:Lerp(K.INK, 0.15) or K.INK, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
		K.corner(disc, 32)
		K.text(card, string.rep("●", g.charges), 16, { Size = UDim2.fromOffset(90, 20), Position = UDim2.fromOffset(92, 36), TextColor3 = K.SAND })
		K.text(card, g.name, 22, { Size = UDim2.new(1, -28, 0, 28), Position = UDim2.fromOffset(14, 84), FontFace = K.DISPLAY })
		K.text(card, g.blurb, 15, { Size = UDim2.new(1, -28, 0, 58), Position = UDim2.fromOffset(14, 112), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = K.SAND })
		if mine then
			K.text(card, "CARRYING", 18, { Size = UDim2.new(1, -28, 0, 34), Position = UDim2.new(0, 14, 1, -46), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
		elseif open then
			K.button(card, "CARRY THIS", UDim2.new(1, -28, 0, 34), UDim2.new(0, 14, 1, -46), K.TEAL, function()
				selectRemote:FireServer(g.id)
			end)
		else
			K.text(card, ("%d more ★"):format(g.starsNeeded - stars), 18, { Size = UDim2.new(1, -28, 0, 34), Position = UDim2.new(0, 14, 1, -46), FontFace = K.DISPLAY, TextColor3 = K.SAND })
		end
	end
end
for _, attr in { "GadgetId", "TotalStars", "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if shade.Visible then
			drawShelf()
		end
	end)
end
Bus.on("openGadgets", function()
	shade.Visible = true
	drawShelf()
	K.pop(shelf)
end)

-- ============ race state ============
Bus.on("launch", function()
	racing = true
	shade.Visible = false
	refreshButton()
end)
for _, e in { "reset", "finished" } do
	Bus.on(e, function()
		racing = false
		refreshButton()
	end)
end

-- ============ effects ============
local warn = K.text(gui, "", 34, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.23), Size = UDim2.fromOffset(620, 60), BackgroundTransparency = 0.1, BackgroundColor3 = K.CORAL, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
K.corner(warn, 10)
K.fit(warn)
local warnToken = 0
local function banner(text: string, color: Color3, seconds: number)
	warnToken += 1
	local mine = warnToken
	warn.Text = text
	warn.BackgroundColor3 = color
	warn.Visible = true
	K.pop(warn)
	task.delay(seconds, function()
		if warnToken == mine then
			warn.Visible = false
		end
	end)
end

local function chassisOf(p: Player): BasePart?
	local kart = workspace:FindFirstChild(p.Name .. "_Kart")
	local c = kart and kart:FindFirstChild("Chassis")
	return (c and c:IsA("BasePart")) and c or nil
end

-- an expanding ring in the gadget's colour, visible to everyone nearby
local function pulse(p: Player, color: Color3)
	local c = chassisOf(p)
	if not c then
		return
	end
	local ringPart = Instance.new("Part")
	ringPart.Shape = Enum.PartType.Ball
	ringPart.Size = Vector3.one * 8
	ringPart.Color = color
	ringPart.Material = Enum.Material.ForceField
	ringPart.Anchored = true
	ringPart.CanCollide = false
	ringPart.CanQuery = false
	ringPart.CanTouch = false
	ringPart.CFrame = c.CFrame
	ringPart.Parent = workspace
	K.tween(ringPart, 0.55, { Size = Vector3.one * 90, Transparency = 1 })
	task.delay(0.6, function()
		ringPart:Destroy()
	end)
end

fxRemote.OnClientEvent:Connect(function(fx: { [string]: any })
	if fx.action == "boost" then
		Bus.fire("powerBoost", fx.cap, fx.duration)
	elseif fx.action == "shield" then
		Bus.fire("shield", fx.duration)
	elseif fx.action == "used" then
		local p = Players:GetPlayerByUserId(fx.userId)
		local g = Gadgets.byId[fx.gadgetId]
		if p and g then
			if g.kind == "field" then
				pulse(p, g.color)
			end
			if p == player then
				Bus.fire("gadgetUsed", g.id)
			end
		end
	elseif fx.action == "incoming" then
		banner(("%s is aiming at you!"):format(fx.from or "Someone"), K.BRASS:Lerp(K.INK, 0.35), fx.seconds or 1.2)
		Bus.fire("incoming")
	elseif fx.action == "stalled" then
		banner(("Zapped by %s"):format(fx.from or "a rival"), K.CORAL, 1.2)
		Bus.fire("playerFrozen", fx.duration or 1)
	elseif fx.action == "hits" then
		local names = fx.names or {}
		if #names == 0 then
			banner("Nobody in range", K.INK3, 1.2)
		elseif #names <= 3 then
			banner("Got " .. table.concat(names, ", ") .. "!", K.TEAL, 1.6)
		else
			banner(("Got %d rivals!"):format(#names), K.TEAL, 1.6)
		end
	elseif fx.action == "shieldBlocked" then
		banner("Blocked!", K.TEAL, 1)
		Bus.fire("shieldBlocked")
	end
end)
