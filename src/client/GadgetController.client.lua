--!strict
-- The screen side of gadgets: the round button in a race, the shelf you pick one from,
-- and the words for attacks coming in and hits landed. What happens in the world is drawn
-- by GadgetFx.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local GadgetIcons = require(Shared:WaitForChild("GadgetIcons"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local Director = require(Shared:WaitForChild("Director"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local KitTabs = require(script.Parent:WaitForChild("KitTabs"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local selectRemote = remotes:WaitForChild("SelectGadget") :: RemoteEvent
local useRemote = remotes:WaitForChild("UseGadget") :: RemoteEvent
local fxRemote = remotes:WaitForChild("GadgetFx") :: RemoteEvent

local CENTER = Enum.TextXAlignment.Center
local MIDDLE = Vector2.new(0.5, 0.5)
local COOLDOWN = 0.6 -- the server's; the sweep shows it

local racing = false

local function equipped(): Gadgets.GadgetDef
	return Gadgets.byId[(player:GetAttribute("GadgetId") :: string?) or ""] or Gadgets.byId[Gadgets.DEFAULT]
end
-- what the button would do now: a find from a crate comes before their own
local function inHand(): Gadgets.GadgetDef
	return Gadgets.byId[(player:GetAttribute("CrateGadget") :: string?) or ""] or equipped()
end
local function chargesLeft(): number
	return (player:GetAttribute("GadgetCharges") :: number?) or 0
end
-- a gadget's colour, deep enough for cream drawings to stand out on it
local function enamel(g: Gadgets.GadgetDef): Color3
	return g.color:Lerp(K.INK, 0.38)
end

-- ============ race button ============
local SIZE = 112
local gui = K.screen("GadgetHUD", 2)
local btn = K.new("TextButton", {
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -28, 1, -132),
	Size = UDim2.fromOffset(SIZE, SIZE),
	BackgroundColor3 = K.CORAL,
	Text = "",
}, gui) :: TextButton
K.corner(btn, SIZE // 2)
K.dress(btn, SIZE // 2)
K.fit(btn)
HudKit.squash(btn)
local btnGlide = HudKit.glide(btn, UDim2.fromOffset(240, 0))
K.edge(btn, 6)

-- a ring of lamps inside the rim: lit while the gadget works or cools down
local TICKS = 24
local ticks: { Frame } = {}
for i = 1, TICKS do
	local a = (i - 1) / TICKS * 2 * math.pi
	local t = K.shape(btn, SIZE / 2 + math.sin(a) * 48, SIZE / 2 - math.cos(a) * 48, 4, 9, K.CREAM, 2, math.deg(a))
	t.BackgroundTransparency = 0.82
	ticks[i] = t
end

local lamps: { Frame } = {}
for i = 1, Gadgets.MAX_CHARGES do
	local lamp = K.shape(btn, SIZE / 2 + (i - 2) * 17, 86, 12, 12, K.INK, 6)
	K.new("UIStroke", { Color = Color3.fromRGB(134, 86, 34), Thickness = 1.5 }, lamp)
	lamps[i] = lamp
end

local keyHint = K.text(btn, "Q", 18, { Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, -28, 0, -4), BackgroundTransparency = 0, BackgroundColor3 = K.INK, TextXAlignment = CENTER, FontFace = K.DISPLAY })
K.corner(keyHint, 16)
local touchName = K.text(btn, "GADGET", 22, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -4), Size = UDim2.fromOffset(110, 28), FontFace = K.DISPLAY, TextXAlignment = CENTER, TextStrokeTransparency = 0.3, TextStrokeColor3 = K.INK, Visible = false })
K.new("UIStroke", { Color = K.BRASS, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, keyHint)
Prompts.watch(function()
	keyHint.Visible = not Prompts.onTouch()
	touchName.Visible = Prompts.onTouch()
	keyHint.Text = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and "X" or "Q"
end)

-- its name over it, for the first moments of a race; short enough to stay off the road
local plate = K.frame(btn, UDim2.fromOffset(146, 40), UDim2.new(0, -10, 0, -8), K.INK, 10) -- beside it: the mask's dial is above
plate.AnchorPoint = Vector2.new(1, 1)
plate.BackgroundTransparency = 1
local plateName = K.text(plate, "", 20, { Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = CENTER, TextTruncate = Enum.TextTruncate.AtEnd, TextTransparency = 1 })
local plateToken = 0
local function fadePlate(on: boolean)
	K.tween(plate, HudKit.T.enter, { BackgroundTransparency = on and 0.1 or 1 })
	K.tween(plateName, HudKit.T.enter, { TextTransparency = on and 0 or 1 })
end
local function hidePlate()
	plateToken += 1
	fadePlate(false)
end
local function showPlate(name: string, seconds: number)
	plateToken += 1
	local mine = plateToken
	plateName.Text = name
	fadePlate(true)
	task.delay(seconds, function()
		if plateToken == mine then
			hidePlate()
		end
	end)
end

local icon: Frame? = nil
local iconId = ""
local function refreshButton()
	local g, n = inHand(), chargesLeft()
	local face = n > 0 and enamel(g) or K.INK2
	local ink = n > 0 and K.CREAM or K.SAND:Lerp(K.INK2, 0.5)
	btnGlide.show(racing)
	btn.BackgroundColor3 = face
	if icon and iconId == g.id then
		GadgetIcons.tint(icon, ink, face)
	else
		if icon then
			icon:Destroy()
		end
		icon, iconId = GadgetIcons.draw(btn, g.id, UDim2.fromOffset(50, 50), UDim2.fromOffset(SIZE / 2, 48), ink, face), g.id
	end
	for i, lamp in lamps do
		lamp.BackgroundColor3 = i <= n and K.BRASS or K.INK
	end
end

local sweepFrom, sweepUntil = 0, 0
local sweeping: RBXScriptConnection? = nil
local function sweep(seconds: number)
	sweepFrom, sweepUntil = os.clock(), os.clock() + seconds
	if sweeping then
		return
	end
	local shown = -1
	sweeping = RunService.RenderStepped:Connect(function()
		local left = math.clamp((sweepUntil - os.clock()) / (sweepUntil - sweepFrom), 0, 1)
		local lit = math.ceil(left * TICKS)
		if lit ~= shown then
			shown = lit
			for i, t in ticks do
				t.BackgroundTransparency = i <= lit and 0 or 0.82
			end
		end
		if left == 0 and sweeping then
			sweeping:Disconnect()
			sweeping = nil
		end
	end)
end

-- a refill shows on the button alone: it jumps, and the new lamp flares
local function refilled(n: number)
	K.pop(btn)
	local lamp = lamps[n]
	if lamp then
		lamp.BackgroundColor3 = K.CREAM
		lamp.Size = UDim2.fromOffset(24, 24)
		K.tween(lamp, HudKit.T.settle, { BackgroundColor3 = K.BRASS, Size = UDim2.fromOffset(12, 12) })
	end
end

local lastCharges = 0
player:GetAttributeChangedSignal("GadgetCharges"):Connect(function()
	local n = chargesLeft()
	refreshButton()
	if racing and n > lastCharges and not player:GetAttribute("CrateGadget") then -- a find has its own fanfare
		Bus.fire("chargeGained")
		refilled(n)
	end
	lastCharges = n
end)
player:GetAttributeChangedSignal("GadgetId"):Connect(refreshButton)
player:GetAttributeChangedSignal("CrateGadget"):Connect(refreshButton)

local function use()
	if not racing then
		return
	end
	if chargesLeft() > 0 then
		useRemote:FireServer()
	else
		Director.say({ kind = "callout", key = "gadget", text = "Empty. Grab a crate!" })
	end
end
btn.Activated:Connect(use)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and (input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonX) then
		use()
	end
end)

-- ============ shelf ============
-- Ten gadgets on the left, the one you are looking at in large print on the right.
local shelfGui = K.screen("GadgetShelf", 20)
-- the backdrop reaches past every edge, so it also covers the strip behind Roblox's top
-- bar; it grows evenly, so the panel at its centre stays inside the safe area
local shade = K.new("TextButton", { Size = UDim2.new(1, 400, 1, 400), Position = UDim2.fromOffset(-200, -200), BackgroundColor3 = Color3.new(), BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, Selectable = false, Visible = false }, shelfGui) :: TextButton
local shelf = K.panel(shade, UDim2.fromOffset(1120, 590), UDim2.fromScale(0.5, 0.5))
shelf.AnchorPoint = MIDDLE
K.fitIn(shelf, 1150, 625)
KitTabs.draw(shelf, "GADGET")
local starCount = K.text(shelf, "", 24, { Position = UDim2.fromOffset(414, 20), Size = UDim2.fromOffset(516, 58), TextColor3 = K.CREAM, TextWrapped = true })
K.button(shelf, "CLOSE", UDim2.fromOffset(150, 54), UDim2.new(1, -178, 0, 22), K.INK3, function()
	K.close(shade)
end)
shade.Activated:Connect(function()
	K.close(shade)
end)

local TILE_W, TILE_H = 130, 222
local tilesAt = K.frame(shelf, UDim2.fromOffset(690, 460), UDim2.fromOffset(28, 98))
local detail = K.panel(shelf, UDim2.fromOffset(360, 460), UDim2.fromOffset(732, 98), K.INK2)
local looking = "" -- the tile picked out

type Tile = { button: TextButton, stroke: UIStroke, face: Frame, icon: Frame, tag: TextLabel }
local tiles: { [string]: Tile } = {}

local function isOpen(g: Gadgets.GadgetDef): boolean
	local stars = (player:GetAttribute("TotalStars") :: number?) or 0
	return stars >= g.starsNeeded or player:GetAttribute("AdminUnlockAll") == true
end

local function drawDetail()
	for _, c in detail:GetChildren() do -- everything but the plate's own trimmings
		if c.Name == "Content" then
			c:Destroy()
		end
	end
	local g = Gadgets.byId[looking] or equipped()
	local stars = (player:GetAttribute("TotalStars") :: number?) or 0
	local open, mine = isOpen(g), equipped().id == g.id
	local box = K.frame(detail, UDim2.new(1, -44, 1, -36), UDim2.fromOffset(22, 18))
	box.Name = "Content"
	local face = open and enamel(g) or K.INK3
	local disc = K.shape(box, 52, 52, 98, 98, face, 49)
	K.edge(disc, 4)
	GadgetIcons.draw(disc, g.id, UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.5, 0.5), open and K.CREAM or K.SAND, face)
	K.text(box, g.name, 34, { Position = UDim2.fromOffset(118, 0), Size = UDim2.new(1, -118, 0, 80), FontFace = K.DISPLAY, TextWrapped = true, TextColor3 = K.BRASS })
	K.pips(box, g.charges, Gadgets.MAX_CHARGES, 16, UDim2.fromOffset(120, 86))
	K.text(box, g.charges == 1 and "1 charge" or g.charges .. " charges", 20, { Position = UDim2.fromOffset(188, 80), Size = UDim2.fromOffset(130, 28), TextColor3 = K.SAND })
	K.text(box, g.blurb, 26, { Position = UDim2.fromOffset(0, 122), Size = UDim2.new(1, 0, 0, 100), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	K.text(box, "WHO IT TOUCHES", 18, { Position = UDim2.fromOffset(0, 232), Size = UDim2.new(1, 0, 0, 24), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
	K.text(box, g.reach, 24, { Position = UDim2.fromOffset(0, 256), Size = UDim2.new(1, 0, 0, 62), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	if mine then
		local held = K.frame(box, UDim2.new(1, 0, 0, 64), UDim2.new(0, 0, 1, -64), K.INK, 8)
		K.edge(held, 2)
		K.text(held, "CARRYING THIS", 26, { Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = CENTER })
	elseif open then
		K.button(box, "CARRY THIS", UDim2.new(1, 0, 0, 64), UDim2.new(0, 0, 1, -64), K.CORAL, function()
			selectRemote:FireServer(g.id)
		end).TextSize = 28
	else
		K.text(box, ("%d of %d stars"):format(stars, g.starsNeeded), 24, { Position = UDim2.new(0, 0, 1, -74), Size = UDim2.new(1, 0, 0, 30), FontFace = K.BODY_BOLD })
		local track = K.frame(box, UDim2.new(1, 0, 0, 20), UDim2.new(0, 0, 1, -32), K.INK, 10)
		K.frame(track, UDim2.fromScale(math.clamp(stars / g.starsNeeded, 0.04, 1), 1), UDim2.new(), K.BRASS, 10)
	end
end

local function drawShelf()
	starCount.Text = ("Carry one per race. Road crates hold a surprise. You have %d ★"):format((player:GetAttribute("TotalStars") :: number?) or 0)
	local mine = equipped().id
	for id, tile in tiles do
		local g = Gadgets.byId[id]
		local open = isOpen(g)
		local face = open and enamel(g) or K.INK3
		tile.button.BackgroundColor3 = id == looking and K.INK3:Lerp(K.CREAM, 0.12) or K.INK2
		tile.stroke.Color = id == looking and K.CREAM or K.BRASS
		tile.stroke.Transparency = (id == looking or id == mine) and 0 or 1
		tile.face.BackgroundColor3 = face
		GadgetIcons.tint(tile.icon, open and K.CREAM or K.SAND:Lerp(K.INK3, 0.35), face)
		if id == mine then
			tile.tag.Text, tile.tag.TextColor3 = "CARRYING", K.BRASS
		else
			tile.tag.Text = open and "" or "★ " .. g.starsNeeded
			tile.tag.TextColor3 = K.SAND
		end
	end
	drawDetail()
end

for i, g in Gadgets.list do
	local col, row = (i - 1) % 5, (i - 1) // 5
	local b = K.button(tilesAt, "", UDim2.fromOffset(TILE_W, TILE_H), UDim2.fromOffset(col * (TILE_W + 10), row * (TILE_H + 14)), K.INK2, function()
		looking = g.id
		drawShelf()
	end)
	local face = K.shape(b, TILE_W / 2, 62, 88, 88, K.INK3, 44)
	K.edge(face, 3)
	local stroke = K.new("UIStroke", { Color = K.BRASS, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, K.frame(b, UDim2.new(1, -8, 1, -8), UDim2.fromOffset(4, 4), nil, 6)) :: UIStroke
	K.text(b, g.name, 22, { Position = UDim2.fromOffset(6, 114), Size = UDim2.new(1, -12, 0, 62), FontFace = K.DISPLAY, TextWrapped = true, TextXAlignment = CENTER })
	tiles[g.id] = {
		button = b,
		stroke = stroke,
		face = face,
		icon = GadgetIcons.draw(face, g.id, UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.5, 0.5), K.CREAM, K.INK3),
		tag = K.text(b, "", 20, { Position = UDim2.new(0, 6, 1, -42), Size = UDim2.new(1, -12, 0, 30), FontFace = K.DISPLAY, TextXAlignment = CENTER }),
	}
end

for _, attr in { "GadgetId", "TotalStars", "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if K.isOpen(shade) then
			drawShelf()
		end
	end)
end
Bus.on("openGadgets", function()
	looking = equipped().id
	drawShelf()
	K.open(shade, shelf, tiles[looking].button)
end)

-- ============ attacks ============
-- One small plate under the clock (the Director draws it): what to do, or how it went. All
-- of it is one subject, so "INCOMING" turns into the outcome. Where it comes from and when
-- it lands is shown around the rig by GadgetFx.
local function attackPlate(text: string, color: Color3, seconds: number, icon: string?, cap: string?)
	Director.say({ kind = "attack", key = "attack", text = text, color = color, seconds = seconds, icon = icon, cap = cap })
end
local alarm = 0
local function warnOf(gadgetId: string?, seconds: number)
	alarm += 1
	local mineIs = inHand()
	if not ((mineIs.shieldDuration or mineIs.boostCap and mineIs.kind == "self") and chargesLeft() > 0) then
		attackPlate("INCOMING", K.CORAL, seconds, gadgetId)
		return
	end
	attackPlate(mineIs.shieldDuration and "DOME!" or "BOOST CLEAR!", K.CORAL, seconds, mineIs.id, keyHint.Visible and keyHint.Text or nil)
	local mine, till = alarm, os.clock() + seconds
	task.spawn(function() -- the button to press asks to be pressed
		while racing and alarm == mine and os.clock() < till and chargesLeft() > 0 do
			K.pop(btn)
			task.wait(0.3)
		end
	end)
end
local function callout(text: string, color: Color3)
	if racing then
		Director.say({ kind = "callout", key = "gadget", text = text, color = color })
	end
end

-- ============ race state ============
Bus.on("launch", function()
	racing = true
	K.close(shade)
	refreshButton()
	showPlate(equipped().name, 2.5)
end)
for _, e in { "reset", "finished" } do
	Bus.on(e, function()
		racing = false
		hidePlate()
		refreshButton()
	end)
end

-- ============ what the server says ============
fxRemote.OnClientEvent:Connect(function(fx: { [string]: any })
	local action = fx.action
	if action == "boost" then
		Bus.fire("powerBoost", fx.cap, fx.duration)
	elseif action == "shield" then
		Bus.fire("shield", fx.duration)
	elseif action == "found" then
		local g = Gadgets.byId[fx.gadgetId]
		if g then
			Bus.fire("foundGadget", g)
			Bus.fire("chargeGained")
			K.pop(btn)
			showPlate(g.name, 2)
		end
	elseif action == "used" then
		local g = Gadgets.byId[fx.gadgetId]
		if g then
			sweep(math.max(COOLDOWN, g.shieldDuration or g.boostDuration or 0))
			Bus.fire("gadgetUsed", g.id)
		end
	elseif action == "incoming" then
		warnOf(fx.gadgetId, fx.seconds or 1.2)
		Bus.fire("incoming")
	elseif action == "incomingOff" then
		alarm += 1
		attackPlate("SAFE", K.TEAL, 0.7)
	elseif action == "stalled" then
		alarm += 1
		local used = Gadgets.byId[fx.gadgetId]
		attackPlate(("%s's %s got you"):format(fx.from or "A rival", used and used.name or "gadget"), K.CORAL:Lerp(K.INK, 0.2), 1.2, fx.gadgetId)
		Bus.fire("playerFrozen", fx.duration or 1)
	elseif action == "hits" then
		local names = fx.names or {}
		if fx.aimed == 0 then
			callout("Nobody in range", K.SAND)
		elseif #names == 0 then
			callout("They blocked it", K.SAND)
		elseif #names <= 2 then
			callout("Got " .. table.concat(names, " and ") .. "!", K.GOOD)
		else
			callout(("Got %d rivals!"):format(#names), K.GOOD)
		end
	elseif action == "shieldBlocked" then
		alarm += 1
		attackPlate(fx.dodged and "DODGED!" or "BLOCKED!", K.TEAL, 1, fx.dodged and "kickvalve" or "dome")
		Bus.fire("shieldBlocked")
	end
end)
