--!strict
-- The MASK half of the kit: eight masks on the left, the one you are looking at in large
-- print on the right, and the finishes for its metal below. The server decides what may be
-- worn or bought (DataService); this only asks.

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
type Card = { button: TextButton, stroke: UIStroke, tag: TextLabel, face: Frame, picture: Frame?, drawnAs: string }
local cards: { [string]: Card } = {}
for i, m in Masks.list do
	local col, row = (i - 1) % 4, (i - 1) // 4
	local b = K.button(cardsAt, "", UDim2.fromOffset(CARD_W, CARD_H), UDim2.fromOffset(col * (CARD_W + GAP), row * (CARD_H + GAP)), K.INK2, function()
		looking, trying = m.id, nil
		redraw()
	end)
	local stroke = K.new("UIStroke", { Color = K.BRASS, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, K.frame(b, UDim2.new(1, -8, 1, -8), UDim2.fromOffset(4, 4), nil, 6)) :: UIStroke
	local face = K.frame(b, UDim2.fromOffset(CARD_W, 90), UDim2.fromOffset(0, 8))
	K.text(b, m.name, 23, { Position = UDim2.fromOffset(6, 98), Size = UDim2.new(1, -12, 0, 30), FontFace = K.DISPLAY, TextXAlignment = CENTER })
	local tag = K.text(b, "", 21, { Position = UDim2.fromOffset(6, 128), Size = UDim2.new(1, -12, 0, 28), TextXAlignment = CENTER, TextScaled = true })
	K.new("UITextSizeConstraint", { MaxTextSize = 21 }, tag) -- one rival's name is long
	cards[m.id] = {
		button = b,
		stroke = stroke,
		face = face,
		tag = tag,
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
		card.stroke.Color = id == looking and K.CREAM or K.BRASS
		card.stroke.Transparency = (id == looking or mine) and 0 or 1
		card.tag.Text = mine and "WEARING" or open and m.ability or waysTo(m)[1]
		card.tag.TextColor3 = mine and K.BRASS or open and K.CREAM or K.SAND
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
local function drawDetail()
	for _, c in detail:GetChildren() do -- everything but the plate's own trimmings
		if c.Name == "Content" then
			c:Destroy()
		end
	end
	local m = Masks.byId[looking]
	local open, mine = maskOpen(m.id), worn() == m.id
	local box = K.frame(detail, UDim2.new(1, -44, 1, -32), UDim2.fromOffset(22, 16))
	box.Name = "Content"
	picture(box, m.id, 120, UDim2.fromOffset(62, 60), trying or finishOn(), not open)
	K.text(box, m.name, 32, { Position = UDim2.fromOffset(134, 10), Size = UDim2.new(1, -134, 0, 66), FontFace = K.DISPLAY, TextWrapped = true, TextColor3 = K.BRASS })
	K.text(box, m.ability, 25, { Position = UDim2.fromOffset(134, 78), Size = UDim2.new(1, -134, 0, 32), FontFace = K.BODY_BOLD })
	local words = K.frame(box, UDim2.new(1, 0, 0, 230), UDim2.fromOffset(0, 130))
	K.list(words, 10)
	local function line(text: string, size: number, color: Color3)
		K.text(words, text, size, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextColor3 = color, LayoutOrder = #words:GetChildren() })
	end
	line(m.blurb, 25, K.CREAM)
	if m.passive then
		line(m.passive, 23, K.BRASS)
	end
	line("Skids, tricks, loops and near misses fill its Nerve. Use it when the ring is full.", 22, K.SAND)
	if mine then
		local held = K.frame(box, UDim2.new(1, 0, 0, 64), UDim2.new(0, 0, 1, -64), K.INK, 8)
		K.edge(held, 2)
		K.text(held, "WEARING THIS", 26, { Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = CENTER })
	elseif open then
		K.button(box, "WEAR", UDim2.new(1, 0, 0, 64), UDim2.new(0, 0, 1, -64), K.CORAL, function()
			(remotes:WaitForChild("SelectMask") :: RemoteEvent):FireServer(m.id)
		end).TextSize = 28
	else
		local ways = waysTo(m)
		K.icon(box, "lock", 34, UDim2.new(0, 4, 1, -52), K.SAND, K.INK2)
		K.text(box, table.concat(ways, " or "), 25, { Position = UDim2.new(0, 50, 1, -70), Size = UDim2.new(1, -50, 0, 68), FontFace = K.BODY_BOLD, TextWrapped = true })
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
type Swatch = { button: TextButton, tin: Frame, ring: UIStroke, tag: TextLabel }
local swatches: { [string]: Swatch } = {}

local function pressFinish(f: Masks.Finish)
	if finishOpen(f) then
		trying = nil
		if finishOn() ~= f.id then
			(remotes:WaitForChild("SelectFinish") :: RemoteEvent):FireServer(f.id)
		end
	elseif trying == f.id and f.coins and os.clock() < sureUntil then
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
	local tin = K.shape(b, (CELL_W - 8) / 2, 34, 50, 50, f.color, 25)
	K.shade(tin, Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 160), 60)
	swatches[f.id] = {
		button = b,
		tin = tin,
		ring = K.new("UIStroke", { Color = K.BRASS, Thickness = 4 }, tin) :: UIStroke,
		tag = K.text(b, "", 21, { Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, 0, 0, 28), TextXAlignment = CENTER }),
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
		s.tag.Text = id == on and "ON" or open and "" or id == trying and f.coins and asking and coins >= f.coins and "BUY?" or priceOf(f)
		s.tag.TextColor3 = id == on and K.BRASS or open and K.CREAM or K.SAND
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
