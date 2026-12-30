--!strict
-- The MASK half of the kit: eight masks on the left, the one you are looking at in large
-- print on the right, and the finishes for its metal below. The server decides what may be
-- worn or bought (DataService); this only asks.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))
local MaskIcons = require(Shared:WaitForChild("MaskIcons"))
local Masks = require(Shared:WaitForChild("Masks"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local KitTabs = require(script.Parent:WaitForChild("KitTabs"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local CENTER = Enum.TextXAlignment.Center
local MIDDLE = Vector2.new(0.5, 0.5)
local SURE = 4 -- seconds in which the second press of a price buys
local THINK = 0.5 -- but not sooner than this: a double tap is one press

local function worn(): string
	return (player:GetAttribute("MaskId") :: string?) or ""
end
local function finishOn(): string
	return (player:GetAttribute("MaskFinish") :: string?) or "plain"
end
local function maskOpen(id: string): boolean
	return player:GetAttribute("AdminUnlockAll") == true or K.json(player:GetAttribute("MasksJson"))[id] == true
end
local function finishOpen(f: Masks.Finish): boolean
	return f.free == true or K.json(player:GetAttribute("FinishesJson"))[f.id] == true
end

-- how to get it: the ways in, the usual one first
local function waysTo(m: Masks.MaskDef): { string }
	local ways = {}
	if m.stars then
		table.insert(ways, ("%d stars"):format(m.stars))
	end
	if m.finishes then
		table.insert(ways, ("Finish %d races"):format(m.finishes))
	end
	if m.days then
		table.insert(ways, ("Play on %d days"):format(m.days))
	end
	if m.rival then
		local rival = Rivals.byId[m.rival]
		table.insert(ways, "Beat " .. (rival and (rival.name:match("^The .+") or rival.name:match("^%S+")) or "a rival"))
	end
	if m.rank then
		table.insert(ways, ("Rank %d"):format(m.rank))
	end
	return ways
end
local function priceOf(f: Masks.Finish): string
	if f.coins then
		return K.comma(f.coins)
	elseif f.rank then
		return "Rank " .. f.rank
	elseif f.days then
		return f.days .. " days"
	end
	return f.pack == "vip" and "VIP" or "Starter"
end

-- ============ the frame, as the gadget shelf has it ============
local gui = K.screen("MaskPicker", 20)
local shade = K.new("TextButton", { Size = UDim2.new(1, 400, 1, 400), Position = UDim2.fromOffset(-200, -200), BackgroundColor3 = Color3.new(), BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, Selectable = false, Visible = false }, gui) :: TextButton
local panel = K.panel(shade, UDim2.fromOffset(1120, 590), UDim2.fromScale(0.5, 0.5))
panel.AnchorPoint = MIDDLE
K.fitIn(panel, 1150, 625)
KitTabs.draw(panel, "MASK")
K.text(panel, "One mask, one ability. Good driving powers it.", 24, { Position = UDim2.fromOffset(414, 20), Size = UDim2.fromOffset(516, 58), TextWrapped = true })
K.button(panel, "CLOSE", UDim2.fromOffset(150, 54), UDim2.new(1, -178, 0, 22), K.INK3, function()
	K.close(shade)
end)
shade.Activated:Connect(function()
	K.close(shade)
end)

local CARD_W, CARD_H, GAP = 165, 168, 10
local cardsAt = K.frame(panel, UDim2.fromOffset(690, 346), UDim2.fromOffset(28, 92))
local detail = K.panel(panel, UDim2.fromOffset(360, 470), UDim2.fromOffset(732, 92), K.INK2)
local looking = Masks.list[1].id
local trying: string? = nil -- a finish looked at but not owned: shown on the large picture
local sureUntil = 0

local redraw: () -> ()

-- ============ the cards ============
-- each mask hangs in a case of its own colours
local function wellOf(m: Masks.MaskDef): K.Tier
	return { rim = m.color, body = m.base:Lerp(K.INK, 0.5), light = m.color }
end
type Card = { button: TextButton, chosen: { any }, tag: K.Tag, face: Frame, picture: Frame?, drawnAs: string }
local cards: { [string]: Card } = {}
for i, m in Masks.list do
	local col, row = (i - 1) % 4, (i - 1) // 4
	local b = K.button(cardsAt, "", UDim2.fromOffset(CARD_W, CARD_H), UDim2.fromOffset(col * (CARD_W + GAP), row * (CARD_H + GAP)), K.INK2, function()
		looking, trying = m.id, nil
		redraw()
	end)
	K.rim(b, K.INK3:Lerp(K.CREAM, 0.15), 3)
	local face = K.well(b, UDim2.fromOffset(CARD_W - 16, 88), UDim2.fromOffset(8, 8), wellOf(m))
	K.text(b, m.name, 23, { Position = UDim2.fromOffset(6, 97), Size = UDim2.new(1, -12, 0, 30), FontFace = K.DISPLAY, TextXAlignment = CENTER })
	cards[m.id] = {
		button = b,
		chosen = { K.edge(b, 5), K.glow(b, K.BRASS) },
		face = face,
		tag = K.tag(b, UDim2.fromOffset(CARD_W - 16, 28), UDim2.fromOffset(8, 127), 22),
		picture = nil,
		drawnAs = "",
	}
end

local function picture(parent: Instance, id: string, px: number, pos: UDim2, finish: string, dark: boolean): Frame
	local p = MaskIcons.draw(parent, id, UDim2.fromOffset(px, px), pos, finish, dark)
	p.AnchorPoint, p.Position = MIDDLE, pos
	return p
end

local function drawCards()
	local finish = finishOn()
	for id, card in cards do
		local m = Masks.byId[id]
		local open, mine = maskOpen(id), worn() == id
		card.button.BackgroundColor3 = id == looking and K.INK3:Lerp(K.CREAM, 0.12) or K.INK2
		for _, piece in card.chosen do
			piece.Enabled = id == looking
		end
		card.tag.set(mine and "worn" or open and "yours" or "locked", mine and "WEARING" or open and m.ability or waysTo(m)[1])
		local as = finish .. tostring(open)
		if card.drawnAs ~= as then
			card.drawnAs = as
			if card.picture then
				card.picture:Destroy()
			end
			card.picture = picture(card.face, id, 84, UDim2.fromScale(0.5, 0.5), finish, not open)
		end
	end
end

-- ============ the large one ============
-- what can be done with it, at the foot. These stay: a button made afresh at every change
-- would drop the gamepad standing on it.
local FOOT, FOOT_AT = UDim2.new(1, -56, 0, 68), UDim2.new(0, 28, 1, -98)
local held = K.frame(detail, FOOT, FOOT_AT, K.INK, 8)
K.edge(held, 2)
K.text(held, "WEARING THIS", 26, { Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = CENTER })
local wear = K.button(detail, "WEAR", FOOT, FOOT_AT, K.CORAL, function()
	(remotes:WaitForChild("SelectMask") :: RemoteEvent):FireServer(looking)
end)
wear.TextSize = 28
local locked = K.frame(detail, FOOT, FOOT_AT, K.GROOVE, 8)
K.new("UIStroke", { Color = K.INK3, Thickness = 2 }, locked)
K.icon(locked, "lock", 34, UDim2.fromOffset(12, 17), K.SAND, K.GROOVE)
local lockedText = K.text(locked, "", 23, { Position = UDim2.fromOffset(58, 0), Size = UDim2.new(1, -66, 1, 0), FontFace = K.BODY_BOLD, TextWrapped = true })
local function drawDetail()
	for _, c in detail:GetChildren() do -- everything but the plate's own trimmings
		if c.Name == "Content" then
			c:Destroy()
		end
	end
	local m = Masks.byId[looking]
	local open, mine = maskOpen(m.id), worn() == m.id
	local box = K.frame(detail, UDim2.new(1, -56, 1, -128), UDim2.fromOffset(28, 20))
	box.Name = "Content"
	picture(K.well(box, UDim2.fromOffset(122, 122), UDim2.new(), wellOf(m)), m.id, 108, UDim2.fromScale(0.5, 0.5), trying or finishOn(), not open)
	K.text(box, m.name, 32, { Position = UDim2.fromOffset(136, 6), Size = UDim2.new(1, -136, 0, 70), FontFace = K.DISPLAY, TextWrapped = true, TextColor3 = K.BRASS })
	K.text(box, m.ability, 25, { Position = UDim2.fromOffset(136, 80), Size = UDim2.new(1, -136, 0, 32), FontFace = K.BODY_BOLD, TextColor3 = m.color:Lerp(K.CREAM, 0.35) })
	local words = K.frame(box, UDim2.new(1, 0, 0, 220), UDim2.fromOffset(0, 134))
	K.list(words, 10)
	local function line(text: string, size: number, color: Color3)
		K.text(words, text, size, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextColor3 = color, LayoutOrder = #words:GetChildren() })
	end
	line(m.blurb, 25, K.CREAM)
	if m.passive then
		line(m.passive, 23, K.BRASS)
	end
	line("Skids, tricks, loops and near misses fill its Nerve. Use it when the ring is full.", 22, K.SAND)
	held.Visible, wear.Visible, locked.Visible = mine, open and not mine, not open and not mine
	lockedText.Text = table.concat(waysTo(m), " or ")
	if not wear.Visible and GuiService.SelectedObject == wear then
		K.select(cards[looking].button) -- a gamepad never stands on nothing
	end
end

-- ============ finishes ============
local finishWords = K.text(panel, "", 23, { Position = UDim2.fromOffset(28, 442), Size = UDim2.fromOffset(690, 28) })
local CELL_W, CELL_H = 92, 98
local rail = K.new("ScrollingFrame", {
	Position = UDim2.fromOffset(28, 472),
	Size = UDim2.fromOffset(690, CELL_H + 6),
	CanvasSize = UDim2.fromOffset(#Masks.FINISHES * CELL_W, 0),
	ScrollingDirection = Enum.ScrollingDirection.X,
	ScrollBarThickness = 5,
	ScrollBarImageColor3 = K.BRASS,
	BackgroundTransparency = 1,
}, panel) :: ScrollingFrame
type Swatch = { button: TextButton, tin: Frame, ring: UIStroke, tag: K.Tag }
local swatches: { [string]: Swatch } = {}

local function pressFinish(f: Masks.Finish)
	if finishOpen(f) then
		trying = nil
		if finishOn() ~= f.id then
			(remotes:WaitForChild("SelectFinish") :: RemoteEvent):FireServer(f.id)
		end
	elseif trying == f.id and f.coins and os.clock() < sureUntil then
		if sureUntil - os.clock() > SURE - THINK then
			return -- nobody has read the price yet
		end
		if ((player:GetAttribute("Coins") :: number?) or 0) >= f.coins then
			(remotes:WaitForChild("BuyFinish") :: RemoteEvent):FireServer(f.id)
			trying = nil
		else
			K.shake(finishWords)
		end
	else
		trying, sureUntil = f.id, os.clock() + SURE
		if f.coins then
			task.delay(SURE + 0.05, function() -- the question is withdrawn again
				if K.isOpen(shade) and trying == f.id and os.clock() >= sureUntil then
					redraw()
				end
			end)
		end
	end
	redraw()
end

for i, f in Masks.FINISHES do
	local b = K.button(rail, "", UDim2.fromOffset(CELL_W - 8, CELL_H - 4), UDim2.fromOffset((i - 1) * CELL_W, 0), K.INK2, function()
		pressFinish(f)
	end)
	K.shape(b, (CELL_W - 8) / 2, 33, 56, 56, K.GROOVE, 28) -- the hole it lies in
	local tin = K.shape(b, (CELL_W - 8) / 2, 33, 46, 46, f.color, 23)
	K.shade(tin, Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 160), 60)
	swatches[f.id] = {
		button = b,
		tin = tin,
		ring = K.new("UIStroke", { Color = K.BRASS, Thickness = 4 }, tin) :: UIStroke,
		tag = K.tag(b, UDim2.fromOffset(CELL_W - 14, 25), UDim2.fromOffset(3, 63), 22),
	}
end

local function drawFinishes()
	local on = finishOn()
	local coins = (player:GetAttribute("Coins") :: number?) or 0
	local asking = os.clock() < sureUntil
	for id, s in swatches do
		local f = Masks.finishById[id]
		local open = finishOpen(f)
		s.ring.Transparency = (id == on or id == trying) and 0 or 1
		s.ring.Color = id == trying and K.CREAM or K.BRASS
		s.tin.BackgroundTransparency = open and 0 or 0.45
		local buying = id == trying and asking and f.coins ~= nil and coins >= f.coins
		s.tag.frame.Visible = id == on or not open
		s.tag.set(id == on and "worn" or f.coins and (coins >= f.coins and "price" or "short") or "locked", id == on and "ON" or buying and "BUY?" or priceOf(f))
	end
	local f = Masks.finishById[trying or on] or Masks.FINISHES[1]
	local words = ("Finish: %s"):format(f.name)
	if trying and f.coins then
		if coins < f.coins then
			words = ("%s costs %s coins. You have %s."):format(f.name, K.comma(f.coins), K.comma(coins))
		elseif asking then
			words = ("%s: buy for %s? Press it again."):format(f.name, K.comma(f.coins))
		else
			words = ("%s: %s coins"):format(f.name, K.comma(f.coins))
		end
	elseif trying and f.rank then
		words = ("%s comes at rank %d"):format(f.name, f.rank)
	elseif trying and f.days then
		words = ("%s comes after playing on %d days"):format(f.name, f.days)
	elseif trying then
		words = ("%s comes with the %s"):format(f.name, f.pack == "vip" and "VIP pass" or "Starter Pack")
	end
	finishWords.Text = words
end

redraw = function()
	drawCards()
	drawDetail()
	drawFinishes()
end

for _, attr in { "MaskId", "MaskFinish", "MasksJson", "FinishesJson", "AdminUnlockAll", "Coins" } do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if K.isOpen(shade) then
			redraw()
		end
	end)
end
Bus.on("openMasks", function()
	looking = Masks.byId[worn()] and worn() or Masks.list[1].id
	trying = nil
	redraw()
	K.open(shade, panel, cards[looking].button)
end)
Bus.on("launch", function()
	K.close(shade)
end)
