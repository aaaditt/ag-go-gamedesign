--!strict
-- The shop (docs/19 sections 5 and 9.6). A bench on the left shows the chosen thing, large
-- and moving; the cards on the right are what there is, a page for each kind. Picking never
-- buys: the one button under the bench does. Only the player opens it, and it never makes a
-- second offer.
--
-- Prices in Robux come from Roblox while the game runs, because each player may see a
-- different one. An item whose id is 0 in GameConfig is not shown at all. Nothing is given
-- here: the server does that, and this screen only draws what the attributes say.

local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Config = require(Shared:WaitForChild("GameConfig"))
local Extras = require(Shared:WaitForChild("Extras"))
local MaskIcons = require(Shared:WaitForChild("MaskIcons"))
local Masks = require(Shared:WaitForChild("Masks"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Shop = require(Shared:WaitForChild("Shop"))
local K = require(Shared:WaitForChild("UIKit"))
local ExtraPictures = require(script.Parent:WaitForChild("ExtraPictures"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local CENTER = Enum.TextXAlignment.Center

-- ============ what there is ============
type Ware = {
	key: string,
	kind: string, -- "pass", "pack" (coins for Robux), or for coins "finish", "topper", "trail"
	name: string,
	text: string, -- under the bench
	note: string, -- on the card, where there is less room
	id: number, -- on Roblox; 0 for what costs coins
	coins: number, -- what a pack holds, or what the thing costs
	size: number, -- a pack's place in the row: its pile grows with it
	finish: Masks.Finish?,
	extra: Extras.Extra?,
	paint: string?,
}
local PASS_NOTES: { [string]: string } = { starterPack = "Mask finish and rig paint", vipDoubleCoins = "50% more coins from events" }

type Row = { title: string, wares: { Ware } }
type Page = { id: string, text: string, icon: string, rows: { Row } }
local pages: { Page } = {}
local wares: { [string]: Ware } = {}
local pageOf: { [string]: string } = {}
do
	local function extras(list: { Extras.Extra }): Row
		local row: Row = { title = "", wares = {} }
		for _, e in list do
			table.insert(row.wares, { key = e.id, kind = e.kind, name = e.name, text = e.text, note = "", id = 0, coins = e.coins or 0, size = 0, extra = e })
		end
		return row
	end
	local passes: Row = { title = "PASSES", wares = {} }
	for _, item in Shop.PASSES do
		local id = (Config.gamepasses :: { [string]: number })[item.id] or 0
		if id ~= 0 then
			table.insert(passes.wares, { key = item.id, kind = "pass", name = item.name, text = item.text, note = PASS_NOTES[item.id] or "", id = id, coins = 0, size = 0, finish = item.finish and Masks.finishById[item.finish], paint = item.paint })
		end
	end
	local packs: Row = { title = "COINS", wares = {} }
	for i, item in Shop.COINS do
		local id = Config.products[item.id] or 0
		if id ~= 0 then
			table.insert(packs.wares, { key = item.id, kind = "pack", name = item.name, text = item.text .. ", straight into your wallet.", note = K.comma(item.coins or 0), id = id, coins = item.coins or 0, size = i })
		end
	end
	local finishes: Row = { title = "", wares = {} }
	for _, f in Masks.FINISHES do
		if f.coins then
			table.insert(finishes.wares, { key = f.id, kind = "finish", name = f.name, text = "New metal for every mask you wear. It changes the look, not the speed.", note = "", id = 0, coins = f.coins, size = 0, finish = f })
		end
	end
	for _, page in {
		{ id = "topper", text = "TOPPERS", icon = "gift", rows = { extras(Extras.TOPPERS) } },
		{ id = "trail", text = "TRAILS", icon = "bolt", rows = { extras(Extras.TRAILS) } },
		{ id = "finish", text = "FINISHES", icon = "mask", rows = { finishes } },
		{ id = "robux", text = "PASSES", icon = "cart", rows = { passes, packs } }, -- only with ids in GameConfig
	} :: { Page } do
		local filled: { Row } = {}
		for _, row in page.rows do
			if #row.wares > 0 then
				table.insert(filled, row)
			end
			for _, ware in row.wares do
				wares[ware.key] = ware
				pageOf[ware.key] = page.id
			end
		end
		page.rows = filled
		if #filled > 0 then
			table.insert(pages, page)
		end
	end
end

-- ============ state ============
local function coinsNow(): number
	return (player:GetAttribute("Coins") :: number?) or 0
end
local function wornMask(): (Masks.MaskDef, boolean) -- and whether it is really theirs
	local def = Masks.byId[(player:GetAttribute("MaskId") :: string?) or ""]
	return def or Masks.list[1], def ~= nil
end
local function forCoins(ware: Ware): boolean
	return ware.kind == "finish" or ware.extra ~= nil
end
local function forSale(ware: Ware): boolean -- some toppers are only ever given
	return ware.extra == nil or ware.extra.coins ~= nil
end
local function isWorn(ware: Ware): boolean
	if ware.extra then
		return player:GetAttribute(ware.kind == "topper" and "TopperId" or "TrailId") == ware.key
	end
	return ware.kind == "finish" and player:GetAttribute("MaskFinish") == ware.key
end
local function owns(ware: Ware): boolean
	if ware.extra then
		return K.json(player:GetAttribute("ExtrasJson"))[ware.key] == true
	end
	if ware.kind == "finish" then
		return K.json(player:GetAttribute("FinishesJson"))[ware.key] == true
	elseif ware.key == "vipDoubleCoins" then
		return player:GetAttribute("VIPDoubleCoins") == true
	end
	return ware.kind == "pass" and (player:GetAttribute("HasStarterPack") == true or player:GetAttribute("StarterOwned") == true)
end

type Price = { state: string, robux: number, at: number } -- "asking", "known" or "none"
local prices: { [string]: Price } = {}
local waiting: { [string]: number } = {} -- bought, and not here yet: until when to say so
local picked = ""
local refresh: () -> ()
local queueDraw: () -> ()

local PRICE_KEEPS = 600 -- seconds
local function askPrices()
	for key, ware in wares do
		local known = prices[key]
		if ware.id ~= 0 and not (known and (known.state == "asking" or known.state == "known" and os.clock() - known.at < PRICE_KEEPS)) then
			prices[key] = { state = "asking", robux = 0, at = os.clock() }
			task.spawn(function() -- all at once: the engine puts them into one request
				local ok, info = pcall(function(): any
					return MarketplaceService:GetProductInfoAsync(ware.id, ware.kind == "pass" and Enum.InfoType.GamePass or Enum.InfoType.Product)
				end)
				local robux = ok and type(info) == "table" and tonumber(info.PriceInRobux) or nil
				-- only passes are sure to say whether they are for sale; a product off sale has no price
				local onSale = robux ~= nil and not (ware.kind == "pass" and info.IsForSale == false)
				prices[key] = { state = onSale and "known" or "none", robux = robux or 0, at = os.clock() }
				queueDraw()
			end)
		end
	end
end

-- ============ shell: 1240 x 600 ============
-- A phone is short, not narrow: this much wider still shows at the same size there.
local W, H = 1240, 600
local PRESS = 82 -- a small phone shows this at about 43
local TOP, FOOT = 94, 30
local BODY = H - TOP - FOOT - 10
local gui = K.screen("Shop", 20)
-- larger than the screen, so it also covers the strip beside Roblox's top bar
local shade = K.new("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 500, 1, 500), BackgroundColor3 = Color3.fromRGB(20, 26, 44), Text = "", AutoButtonColor = false, Selectable = false, Visible = false }, gui)
local panel = K.frame(shade, UDim2.fromOffset(W, H), UDim2.fromScale(0.5, 0.5))
panel.AnchorPoint = Vector2.new(0.5, 0.5)
K.fitIn(panel, W + 28, H + 16)
K.works(panel, W, H)

local function close()
	K.close(shade)
end
K.sign(panel, "SHOP", UDim2.fromOffset(180, 54), UDim2.fromOffset(0, 14), K.TEAL)
local purse, purseCoin, coinText = K.purse(panel, UDim2.fromOffset(196, 48), UDim2.fromOffset(204, 17))
K.button(panel, "CLOSE", UDim2.fromOffset(124, PRESS), UDim2.fromOffset(W - 124, 0), K.INK3, close).TextSize = 26
K.text(panel, "Everything that makes a rig faster can be earned by racing.", 23, { Position = UDim2.fromOffset(0, H - FOOT), Size = UDim2.fromOffset(W, FOOT), TextXAlignment = CENTER })

-- shrinks a little rather than run out of its place
local function snug(label: TextLabel, largest: number)
	label.TextScaled = true
	K.new("UITextSizeConstraint", { MaxTextSize = largest, MinTextSize = 9 }, label)
end

-- ============ pictures ============
local PILES = { { 2, 1 }, { 3, 2, 1 }, { 4, 3, 2 }, { 5, 4, 3, 2 } } -- coins in each layer, from the ground up
local function drawPile(parent: Instance, size: number, px: number)
	local pile = PILES[math.clamp(size, 1, #PILES)]
	local coin = px / (#pile > 3 and 4.2 or 3.6)
	local across, up = coin * 0.76, coin * 0.62
	local base = px / 2 + (#pile - 1) * up / 2
	for layer, n in pile do
		for i = 1, n do
			local x = px / 2 + (i - (n + 1) / 2) * across
			K.icon(parent, "coin", math.floor(coin), UDim2.fromOffset(x - coin / 2, base - (layer - 1) * up - coin / 2))
		end
	end
end
-- a pot of rig paint with the ribbon it leaves behind
local function drawPaint(parent: Instance, id: string, px: number)
	local paint = Rivals.prizeById[id]
	if not paint then
		return
	end
	local pot = K.shape(parent, px / 2, px / 2, px, px, paint.color, px // 5)
	K.shade(pot, Color3.new(1, 1, 1), Color3.fromRGB(190, 180, 190))
	K.new("UIStroke", { Color = K.CREAM, Thickness = 3 }, pot)
	for i, color in paint.ribbon do
		K.shape(pot, px / 2, px * (0.24 + 0.26 * i), px * 0.72, px * 0.14, color, px // 14, -12)
	end
end
-- `px` square: the ware as it would look on this player. Returns what moves it, if anything.
-- On a card the mask hangs in a frame made of the metal on offer, so the metals can be told
-- apart at a glance.
local function drawWare(parent: Instance, ware: Ware, px: number, framed: boolean): ExtraPictures.Step?
	if ware.extra then
		return ExtraPictures.draw(parent, ware.extra, px, not framed)
	end
	if ware.kind == "pack" then
		drawPile(parent, ware.size, px)
		return nil
	end
	local mask = wornMask()
	local f = ware.finish
	local inside = px
	if framed and f then
		local disc = K.shape(parent, px / 2, px / 2, px, px, f.color:Lerp(K.INK, 0.7), px // 2)
		K.rim(disc, f.color, px > 150 and 9 or 5)
		inside = math.floor(px * 0.74)
	end
	local edge = (px - inside) / 2
	MaskIcons.draw(parent, mask.id, UDim2.fromOffset(inside, inside), UDim2.fromOffset(edge, edge), f and f.id)
	local small = math.floor(px * 0.34)
	if ware.paint then
		drawPaint(K.frame(parent, UDim2.fromOffset(small, small), UDim2.fromOffset(px - small, px - small)), ware.paint, small)
	elseif ware.kind == "pass" then
		K.icon(parent, "coin", small, UDim2.fromOffset(px - small, px - small))
	end
	return nil
end
-- the enamel of its case: by price, and gold for what no coins can buy
local function tierOf(ware: Ware): K.Tier
	if ware.kind == "pack" then
		return K.TIERS[math.clamp(ware.size, 1, #K.TIERS)]
	elseif ware.kind == "pass" or not forSale(ware) then
		return K.TIERS[4]
	end
	return K.tierOf(ware.coins)
end
local KINDS: { [string]: string } = { topper = "TOPPER", trail = "TRAIL", finish = "FINISH", pass = "PASS", pack = "COINS" }

-- ============ the bench ============
local BENCH_W, SHOWN = 400, 192
local bench = K.frame(panel, UDim2.fromOffset(BENCH_W, BODY), UDim2.fromOffset(0, TOP), K.BLUEPRINT, 10)
bench.ClipsDescendants = true
K.shade(bench, Color3.new(1, 1, 1), Color3.fromRGB(112, 122, 154))
K.blueprint(bench, BENCH_W, BODY)
K.edge(bench, 4)
K.light(bench, Color3.fromRGB(255, 232, 178), 0.6, UDim2.fromOffset(BENCH_W + 40, 320), UDim2.fromOffset(-20, -40))
-- a turned wooden stand under whatever is shown
local stand = K.shape(bench, BENCH_W / 2, 220, 250, 18, Color3.fromRGB(150, 104, 62), 9)
local standRim = K.shape(bench, BENCH_W / 2, 212, 264, 10, K.BRASS, 5) -- in the metal being shown
-- what kind of thing it is, on a small plate in the corner
local kindText: TextLabel
do
	local plate = K.frame(bench, UDim2.fromOffset(98, 32), UDim2.fromOffset(10, 10), K.TEAL, 6)
	K.shade(plate, Color3.new(1, 1, 1), Color3.fromRGB(186, 186, 200))
	K.edge(plate, 2)
	kindText = K.text(plate, "", 22, { Size = UDim2.new(1, 0, 1, -1), FontFace = K.DISPLAY, TextXAlignment = CENTER })
end
local shown = K.frame(bench, UDim2.fromOffset(SHOWN, SHOWN), UDim2.fromOffset(BENCH_W / 2, 14 + SHOWN / 2))
shown.AnchorPoint = Vector2.new(0.5, 0.5)
K.new("UIScale", {}, shown)
local shownKey = ""
local animate: ExtraPictures.Step? = nil -- moves what is shown

-- the words stand on a dark plate: the squared paper would run through them
local card = K.frame(bench, UDim2.fromOffset(BENCH_W - 20, 126), UDim2.fromOffset(10, 234), K.INK, 8)
card.BackgroundTransparency = 0.25
K.bevel(card, 2, 7, 0.25)
local bName = K.text(bench, "", 32, { Position = UDim2.fromOffset(16, 234), Size = UDim2.fromOffset(BENCH_W - 32, 40), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = CENTER })
snug(bName, 32)
local bText = K.text(bench, "", 22, { Position = UDim2.fromOffset(20, 274), Size = UDim2.fromOffset(BENCH_W - 40, 86), TextWrapped = true, TextXAlignment = CENTER })

local mainAction: () -> ()
local main = K.button(bench, "", UDim2.fromOffset(BENCH_W - 28, 88), UDim2.fromOffset(14, BODY - 102), K.CORAL, function()
	mainAction()
end)
K.edge(main, 4)
local mainTitle = K.text(main, "", 32, { Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 4), FontFace = K.DISPLAY, TextXAlignment = CENTER })
local mainPrice = K.frame(main, UDim2.new(1, 0, 0, 32), UDim2.fromOffset(0, 46))
local mainRow = K.list(mainPrice, 8, Enum.FillDirection.Horizontal)
mainRow.HorizontalAlignment = Enum.HorizontalAlignment.Center
mainRow.VerticalAlignment = Enum.VerticalAlignment.Center
local mainCoin = K.icon(mainPrice, "coin", 26, UDim2.new())
mainCoin.LayoutOrder = 1
local mainWords = K.text(mainPrice, "", 26, { Size = UDim2.fromOffset(0, 32), AutomaticSize = Enum.AutomaticSize.X, FontFace = K.DISPLAY, LayoutOrder = 2 })
-- where the button was, once there is nothing left to press
local note = K.frame(bench, main.Size, main.Position, K.INK, 8)
K.edge(note, 2)
local noteText = K.text(note, "", 27, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, -2), FontFace = K.DISPLAY, TextWrapped = true, TextXAlignment = CENTER })

local stamp = K.text(bench, "YOURS!", 46, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(BENCH_W / 2, 122), Size = UDim2.fromOffset(210, 72), BackgroundTransparency = 0, BackgroundColor3 = K.CORAL, FontFace = K.DISPLAY, TextXAlignment = CENTER, Rotation = -8, Visible = false, ZIndex = 8 })
K.corner(stamp, 8)
K.new("UIStroke", { Color = K.CREAM, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, stamp)
local stampScale = K.new("UIScale", {}, stamp) :: UIScale
local stampRun = 0
local function celebrate()
	stampRun += 1
	local mine = stampRun
	Bus.fire("bought")
	stamp.Visible = true
	stampScale.Scale = 1.9
	K.tween(stampScale, 0.16, { Scale = 1 })
	K.burst(bench, UDim2.fromOffset(BENCH_W / 2, 150), 24)
	task.delay(1.4, function()
		if mine == stampRun then
			K.leave(stampScale, 0.2, { Scale = 0 })
			task.wait(0.2)
			if mine == stampRun then
				stamp.Visible = false
			end
		end
	end)
end

-- ============ the cards ============
type Card = { button: TextButton, chosen: { any }, picture: Frame, px: number, tag: K.Tag, drawn: string }
local cards: { [string]: Card } = {}
local pick: (key: string) -> ()

local SHELF_X = BENCH_W + 18
local SHELF_W = W - SHELF_X
local HEAD, GAP, BETWEEN = 40, 8, 12
local COLUMNS: { [string]: number } = { topper = 5, trail = 4 }

-- a case with the thing in its window, then its name, what is in it, and the tag
local function makeCard(shelf: Frame, ware: Ware, x: number, y: number, w: number, h: number)
	local tier = tierOf(ware)
	local b = K.new("TextButton", { Name = ware.key, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = tier.body, Text = "" }, shelf) :: TextButton
	K.corner(b, 10)
	K.shadow(b, 4)
	K.dress(b, 10)
	K.rim(b, tier.rim, 3)
	local beside = w > h * 1.4 -- a wide one has its window on the left
	local tagH = h < 210 and 32 or 34
	local below = 30 + (ware.note ~= "" and 26 or 0) + tagH + 22 -- the words and the tag
	local wellW, wellH = beside and h - 28 or w - 14, beside and h - 28 or h - 7 - below
	local well = K.well(b, UDim2.fromOffset(wellW, wellH), UDim2.fromOffset(beside and 10 or 7, beside and 10 or 7), tier)
	local px = math.floor(math.min(wellW, wellH) * (ware.extra and 0.98 or ware.kind == "pack" and 1.3 or 0.8))
	local picture = K.frame(well, UDim2.fromOffset(px, px), UDim2.new(0.5, -px / 2, 0.5, -px / 2))

	local left = beside and wellW + 22 or 7
	local room = w - left - (beside and 12 or 7)
	local nameY = beside and h / 2 - (ware.note ~= "" and 52 or 38) or 7 + wellH + 4
	local align = beside and Enum.TextXAlignment.Left or CENTER
	local name = K.text(b, ware.name, 25, { Position = UDim2.fromOffset(left, nameY), Size = UDim2.fromOffset(room, 30), FontFace = K.DISPLAY, TextXAlignment = align })
	snug(name, 25)
	if ware.note ~= "" then
		local words = K.text(b, ware.note, 21, { Position = UDim2.fromOffset(left, nameY + 28), Size = UDim2.fromOffset(room, 26), FontFace = K.BODY_BOLD, TextColor3 = tier.light:Lerp(K.CREAM, 0.5), TextXAlignment = align })
		snug(words, 21)
	end
	local tag = K.tag(b, UDim2.fromOffset(room - (beside and 0 or 8), tagH), UDim2.fromOffset(left + (beside and 0 or 4), beside and nameY + (ware.note ~= "" and 62 or 38) or h - tagH - 15), 22)

	-- brass round the one on the bench, and a light behind it
	local rim = K.edge(b, 5)
	local chosen = { rim, K.glow(b, K.BRASS) }
	for _, piece in chosen do
		piece.Enabled = false
	end
	cards[ware.key] = { button = b, chosen = chosen, picture = picture, px = px, tag = tag, drawn = "" }

	-- A gamepad picks by moving, so the button next to it always means the card just left.
	-- There is no preview on pointing with a mouse, for the same reason.
	b.SelectionGained:Connect(function()
		if picked ~= ware.key then
			picked = ware.key
			refresh()
		end
	end)
	b.Activated:Connect(function()
		pick(ware.key)
	end)
end

type Tab = { button: TextButton, icons: { Frame }, label: TextLabel, shelf: Frame }
local tabs: { [string]: Tab } = {}
local open = "" -- the page being shown
local show: (id: string) -> ()

for n, page in pages do
	local tabW = (SHELF_W - 124 - 10 * #pages) / #pages
	local button = K.button(panel, "", UDim2.fromOffset(tabW, PRESS), UDim2.fromOffset(SHELF_X + (n - 1) * (tabW + 10), 0), K.INK2, function()
		show(page.id)
	end)
	local iconAt = UDim2.fromOffset(12, 24)
	local icons = { K.icon(button, page.icon, 34, iconAt, K.SAND), K.icon(button, page.icon, 34, iconAt, K.INK, K.BRASS) }
	local label = K.text(button, page.text, 27, { Position = UDim2.fromOffset(54, 0), Size = UDim2.new(1, -62, 1, -4), FontFace = K.DISPLAY })
	snug(label, 27)
	local shelf = K.frame(panel, UDim2.fromOffset(SHELF_W, BODY), UDim2.fromOffset(SHELF_X, TOP))
	shelf.Visible = false
	tabs[page.id] = { button = button, icons = icons, label = label, shelf = shelf }

	local columns = COLUMNS[page.id]
	if columns then
		local list = page.rows[1].wares
		local w = (SHELF_W - BETWEEN * (columns - 1)) / columns
		local lines = math.ceil(#list / columns)
		local h = (BODY - BETWEEN * (lines - 1)) / lines
		for i, ware in list do
			makeCard(shelf, ware, (i - 1) % columns * (w + BETWEEN), (i - 1) // columns * (h + BETWEEN), w, h)
		end
		continue
	end
	local head = page.rows[1].title ~= "" and HEAD or 0
	local each = (BODY - #page.rows * head - (#page.rows - 1) * GAP) / #page.rows
	local y = 0
	for _, row in page.rows do
		if head > 0 then
			K.heading(shelf, row.title == "COINS" and "coin" or "cart", row.title, 0, y - 6, K.TEAL)
		end
		-- a row with one thing in it does not stretch it across the whole shelf
		local w = (SHELF_W - BETWEEN * (math.max(#row.wares, 2) - 1)) / math.max(#row.wares, 2)
		for i, ware in row.wares do
			makeCard(shelf, ware, (i - 1) * (w + BETWEEN), y + head, w, each)
		end
		y += head + each + GAP
	end
end
-- the row of tabs has no room for it, so it sits under the purse
local bumpers = K.text(panel, "L1  R1", 20, { Position = UDim2.fromOffset(204, 66), Size = UDim2.fromOffset(196, 24), FontFace = K.DISPLAY, TextColor3 = K.SAND, TextXAlignment = Enum.TextXAlignment.Right })
local function pad()
	bumpers.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(pad)
pad()

-- ============ buying ============
local AGAIN = 0.7 -- seconds: a second tap on BUY or WEAR must not take the thing off again
local actedAt = 0
local lastPressed: Vector2? = nil -- where bought coins fly from
mainAction = function()
	local ware = wares[picked]
	if not ware or not K.isOpen(shade) then
		return -- a press on its way out buys nothing
	end
	lastPressed = main.AbsolutePosition + main.AbsoluteSize / 2
	if forCoins(ware) then
		if os.clock() - actedAt < AGAIN then
			return
		end
		if owns(ware) then
			actedAt = os.clock()
			local off = isWorn(ware)
			if ware.extra then
				(remotes:WaitForChild("SelectExtra") :: RemoteEvent):FireServer(ware.kind, off and "" or ware.key)
			else
				(remotes:WaitForChild("SelectFinish") :: RemoteEvent):FireServer(off and "plain" or ware.key)
			end
			Bus.fire("fitted")
		elseif not forSale(ware) then
			return
		elseif coinsNow() >= ware.coins then
			actedAt = os.clock();
			(remotes:WaitForChild(ware.extra and "BuyExtra" or "BuyFinish") :: RemoteEvent):FireServer(ware.key)
		else -- the button already says how many are missing; no coins are offered here
			K.shake(purse)
		end
		return
	end
	local price = prices[ware.key]
	if owns(ware) or not price or price.state ~= "known" or (waiting[ware.key] or 0) > os.clock() then
		return
	end
	if player:GetAttribute("SaveReady") ~= true then -- they would pay now and get it only at a later visit
		Bus.fire("toast", "Your save isn't loaded, so nothing can be bought right now. Rejoin and try again.")
		return
	end
	if os.clock() - actedAt < AGAIN then
		return -- one press, one question from Roblox
	end
	actedAt = os.clock()
	local ok, err = pcall(function()
		if ware.kind == "pass" then
			MarketplaceService:PromptGamePassPurchase(player, ware.id)
		else
			MarketplaceService:PromptProductPurchase(player, ware.id)
		end
	end)
	if not ok then
		warn("[Shop] " .. tostring(err))
		Bus.fire("toast", "Roblox can't open the purchase right now. Nothing was paid.")
	end
end

-- Only for words: the server finds out by itself what was really bought. Until it has, the
-- shop must not go on asking for the price of something already paid.
local WAIT_FOR_PASS = 65
local thank: { [string]: boolean } = {} -- passes bought in this visit and not thanked for yet
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who: Instance, passId: number, bought: boolean)
	if who ~= player or not bought then
		return
	end
	for key, ware in wares do
		if ware.kind == "pass" and ware.id == passId then
			thank[key] = true
			waiting[key] = os.clock() + WAIT_FOR_PASS
			task.delay(WAIT_FOR_PASS + 0.1, queueDraw)
		end
	end
	queueDraw()
end)
local THANKS: { [string]: string } = {
	starterPack = "Thank you! Your new mask finish and rig paint are on.",
	vipDoubleCoins = "Thank you! Every event now pays half as many coins again.",
}
local function thankFor(key: string)
	if thank[key] then
		thank[key], waiting[key] = nil, nil
		Bus.fire("toast", THANKS[key])
		if K.isOpen(shade) then
			celebrate()
		end
	end
	queueDraw()
end
player:GetAttributeChangedSignal("StarterOwned"):Connect(function() -- it is on, not only paid for
	if player:GetAttribute("StarterOwned") == true then
		thankFor("starterPack")
	end
end)
player:GetAttributeChangedSignal("VIPDoubleCoins"):Connect(function()
	if player:GetAttribute("VIPDoubleCoins") == true then
		thankFor("vipDoubleCoins")
	end
end)

-- ============ drawing ============
local known: { [string]: any }? = nil -- finishes and extras owned at the last look
local shownCoins: number? = nil
local function noticeNews()
	local mine: { [string]: any } = {}
	for _, attr in { "FinishesJson", "ExtrasJson" } do
		for id, has in K.json(player:GetAttribute(attr)) do
			mine[id] = has
		end
	end
	local before = known
	known = mine
	if before then
		for id in mine do
			local ware = wares[id]
			if not before[id] and ware and forCoins(ware) then
				celebrate()
				actedAt = os.clock() -- BUY has just turned into TAKE OFF under the finger
				break
			end
		end
	end

	local now = coinsNow()
	local gain = now - (shownCoins or now)
	shownCoins = now
	if gain <= 0 then
		K.count(coinText, now)
		return
	end
	Bus.fire("bought")
	K.coins(gui, lastPressed or bench.AbsolutePosition + bench.AbsoluteSize / 2, purseCoin.AbsolutePosition + purseCoin.AbsoluteSize / 2, math.clamp(math.ceil(gain / 800), 5, 14), function()
		K.wiggle(purseCoin)
	end)
	task.delay(0.7, function() -- when the first one lands
		if shownCoins == now then
			K.count(coinText, now)
		end
	end)
end

local function priceWords(ware: Ware): string
	local price = prices[ware.key]
	local e = ware.extra
	if e and not e.coins then
		return e.rank and ("At rank %d"):format(e.rank) or "Week bonus"
	elseif forCoins(ware) then
		return K.comma(ware.coins)
	elseif not price or price.state == "asking" then
		return "..."
	end
	return price.state == "known" and K.comma(price.robux) .. " Robux" or "Not available"
end
local function drawTag(tag: K.Tag, ware: Ware)
	if owns(ware) then
		if isWorn(ware) then
			tag.set("worn", "WORN", "tick")
		else
			tag.set("yours", "YOURS", "tick")
		end
	elseif not forSale(ware) then
		tag.set("locked", priceWords(ware), "lock")
	elseif forCoins(ware) then
		tag.set(coinsNow() >= ware.coins and "price" or "short", priceWords(ware), "coin")
	else
		local price = prices[ware.key]
		tag.set(price and price.state == "known" and "price" or "plain", priceWords(ware))
	end
end

-- one button or one plain line, never both
local function setMain(title: string?, words: string?, coin: boolean, color: Color3, says: string?)
	main.Visible, note.Visible = title ~= nil, title == nil
	noteText.Text = says or ""
	mainTitle.Text = title or ""
	mainTitle.Size = UDim2.new(1, 0, 0, words and 44 or 78)
	mainPrice.Visible = words ~= nil
	mainWords.Text = words or ""
	mainCoin.Visible = coin
	main.BackgroundColor3 = color
end

local function drawBench(ware: Ware)
	local mask, theirs = wornMask()
	local key = ware.key .. "|" .. (ware.extra and "" or mask.id)
	if key ~= shownKey then
		shownKey = key
		K.clear(shown)
		animate = drawWare(shown, ware, SHOWN, false)
		stand.Visible, standRim.Visible = ware.kind ~= "trail", ware.kind ~= "trail" -- it flies, so nothing under it
		standRim.BackgroundColor3 = ware.finish and ware.finish.color or K.BRASS
		K.pop(shown)
	end
	kindText.Text = KINDS[ware.kind]
	bName.Text = ware.finish and ware.kind == "finish" and ("%s in %s"):format(mask.name, ware.name) or ware.name
	bText.Text = ware.kind == "finish" and not theirs and ("%s is your first mask. It comes after 3 events, and the new metal waits for it."):format(mask.name) or ware.text

	local mine = owns(ware)
	if forCoins(ware) then
		local e = ware.extra
		local short = ware.coins - coinsNow()
		if mine and isWorn(ware) then
			setMain("TAKE OFF", nil, false, K.INK3)
		elseif not mine and e and not e.coins then
			setMain(nil, nil, false, K.INK, e.rank and ("Yours at rank %d. You are at rank %d."):format(e.rank, (player:GetAttribute("Rank") :: number?) or 1) or "Yours with your first week bonus. See REWARDS.")
		elseif mine then
			setMain("WEAR", nil, false, K.TEAL)
		elseif short > 0 then
			setMain(K.comma(short) .. " more coins", nil, false, K.INK3)
		else
			setMain("BUY", K.comma(ware.coins), true, K.CORAL)
		end
		return
	end
	local price = prices[ware.key]
	if mine then
		setMain(nil, nil, false, K.INK, "Yours. Thank you!")
	elseif (waiting[ware.key] or 0) > os.clock() then
		setMain(nil, nil, false, K.INK, "Thank you! It will be here in a moment.")
	elseif not price or price.state == "asking" then
		setMain(nil, nil, false, K.INK, "...")
	elseif price.state == "none" then
		setMain(nil, nil, false, K.INK, "Not available right now")
	else
		setMain("BUY", priceWords(ware), false, K.CORAL)
	end
end

refresh = function()
	if not K.isOpen(shade) then
		return
	end
	noticeNews()
	local mask = wornMask()
	for key, card in cards do
		if pageOf[key] ~= open then
			continue -- drawn when its page is turned to
		end
		local ware = wares[key]
		local looks = ware.extra and "drawn" or mask.id
		if card.drawn ~= looks then
			card.drawn = looks
			K.clear(card.picture)
			drawWare(card.picture, ware, card.px, true)
		end
		drawTag(card.tag, ware)
		for _, piece in card.chosen do
			piece.Enabled = key == picked
		end
	end
	local ware = wares[picked]
	if ware then
		drawBench(ware)
	end
	-- the button a gamepad just used may be gone: step back to its card
	if GuiService.SelectedObject == main and not main.Visible and cards[picked] then
		K.select(cards[picked].button)
	end
end

-- several attributes change per purchase; draw once per frame, not once each
local queued = false
queueDraw = function()
	if queued or not K.isOpen(shade) then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		refresh()
	end)
end
for _, attr in { "Coins", "MaskId", "MaskFinish", "FinishesJson", "HasStarterPack", "ExtrasJson", "TopperId", "TrailId", "Rank" } do
	player:GetAttributeChangedSignal(attr):Connect(queueDraw)
end

-- a press picks; on a gamepad it also moves on to the button that acts
pick = function(key: string)
	picked = key
	Bus.fire("uiClick")
	refresh()
	if main.Visible then
		K.select(main)
	end
end

-- the cheapest thing on a page that can be bought and isn't owned yet
local function firstOf(id: string): string
	local best: Ware? = nil
	for key, ware in wares do
		if pageOf[key] ~= id or not forSale(ware) then
			continue
		end
		if not best or (owns(best) and not owns(ware)) or (owns(best) == owns(ware) and (ware.coins < best.coins or ware.coins == best.coins and ware.key < best.key)) then
			best = ware
		end
	end
	return best and best.key or ""
end

show = function(id: string)
	local moved = id ~= open
	open = id
	for other, t in tabs do
		local on = other == id
		t.button.BackgroundColor3 = on and K.BRASS or K.INK2
		t.icons[1].Visible, t.icons[2].Visible = not on, on
		t.label.TextColor3 = on and K.INK or K.CREAM
		t.shelf.Visible = on
	end
	if moved then
		picked = firstOf(id)
	end
	local at = GuiService.SelectedObject -- a gamepad may not stay on something no longer shown
	refresh()
	if moved and at and at:IsDescendantOf(panel) and cards[picked] then
		K.select(cards[picked].button)
	end
end
UserInputService.InputBegan:Connect(function(input)
	local by = input.KeyCode == Enum.KeyCode.ButtonL1 and -1 or input.KeyCode == Enum.KeyCode.ButtonR1 and 1 or 0
	if by == 0 or not K.isOpen(shade) then
		return
	end
	for i, page in pages do
		if page.id == open then
			Bus.fire("uiClick")
			show(pages[(i + by - 1) % #pages + 1].id)
			return
		end
	end
end)

local running: RBXScriptConnection? = nil
local function rest()
	if running then
		running:Disconnect()
		running = nil
	end
	task.delay(0.3, function() -- once it has slid away
		if not K.isOpen(shade) then
			animate = nil
			K.clear(shown)
			shownKey = ""
		end
	end)
end

local told = false
Bus.on("openShop", function()
	if K.isOpen(shade) then
		return
	end
	-- It opens on the toppers. Never on something for Robux.
	open, picked = "", ""
	known, shownCoins, shownKey = nil, nil, ""
	K.open(shade, panel, nil, rest)
	askPrices()
	show(pages[1].id)
	running = RunService.RenderStepped:Connect(function()
		if animate then
			animate(os.clock())
		end
	end)
	K.select(cards[picked].button)
	if not told then
		told = true
		local seen = remotes:WaitForChild("ShopSeen", 10)
		if seen and seen:IsA("RemoteEvent") then
			seen:FireServer()
		end
	end
end)
for _, event in { "launch", "travel", "playMode" } do -- it must not lie over a race
	Bus.on(event, close)
end
