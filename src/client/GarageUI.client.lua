--!strict
-- The Workshop: three rig cards, six part slots, paint, a live 3D preview and
-- stat bars that show what a part WOULD do before you buy it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local KartParts = require(Shared:WaitForChild("KartParts"))
local KartModel = require(Shared:WaitForChild("KartModel"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local buyRemote = remotes:WaitForChild("BuyPart") :: RemoteEvent
local equipRemote = remotes:WaitForChild("EquipPart") :: RemoteEvent
local upgradeRemote = remotes:WaitForChild("UpgradePart") :: RemoteEvent
local cardRemote = remotes:WaitForChild("SelectCard") :: RemoteEvent
local paintRemote = remotes:WaitForChild("SelectPaint") :: RemoteEvent

-- ============ state (all of it published by the server) ============
local slot = "frame"
local hovered: KartParts.Part? = nil

local function owned(): { [string]: number }
	return K.json(player:GetAttribute("OwnedJson"))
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

-- ============ shell ============
local gui = K.screen("Workshop", 21)
local shade = K.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = K.INK, BackgroundTransparency = 0.25, Text = "", AutoButtonColor = false, Visible = false }, gui)
local panel = K.frame(shade, UDim2.fromOffset(1220, 660), UDim2.fromScale(0.5, 0.5), K.INK, 18)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
K.fit(panel)

K.text(panel, "WORKSHOP", 40, { Position = UDim2.fromOffset(28, 14), Size = UDim2.fromOffset(200, 48), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local cardTabs = K.frame(panel, UDim2.fromOffset(450, 44), UDim2.fromOffset(236, 18))
K.list(cardTabs, 8, Enum.FillDirection.Horizontal)
local coinText = K.text(panel, "", 24, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -164, 0, 18), Size = UDim2.fromOffset(240, 44), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = K.BRASS })
local function close()
	shade.Visible = false
	hovered = nil
end
K.button(panel, "DONE", UDim2.fromOffset(112, 44), UDim2.new(1, -140, 0, 18), K.CORAL, close)

local slotTabs = K.frame(panel, UDim2.fromOffset(150, 560), UDim2.fromOffset(28, 80))
K.list(slotTabs, 8)

-- ============ preview ============
local bay = K.frame(panel, UDim2.fromOffset(440, 330), UDim2.fromOffset(194, 80), K.INK2, 14)
local view = K.new("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 150, 165), LightColor = Color3.fromRGB(255, 240, 214), LightDirection = Vector3.new(-1, -1.6, -0.8) }, bay) :: ViewportFrame
local viewCam = K.new("Camera", { FieldOfView = 32 }, view) :: Camera
view.CurrentCamera = viewCam
local ratingText = K.text(bay, "", 26, { Position = UDim2.fromOffset(16, 10), Size = UDim2.fromOffset(200, 34), FontFace = K.DISPLAY })
local previewKey = ""
local function drawPreview(loadout: { [string]: string }, paint: string)
	local key = paint
	for _, s in KartParts.SLOTS do
		key ..= "|" .. loadout[s]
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
	KartModel.Build(model, root, { loadout = loadout, paint = Rivals.paintColor(paint) }, false)
	model.Parent = view
end
local angle = 0.6
RunService.RenderStepped:Connect(function(dt)
	if shade.Visible then
		angle += dt * 0.45
		viewCam.CFrame = CFrame.lookAt(Vector3.new(math.sin(angle) * 34, 13, math.cos(angle) * 34), Vector3.new(0, 1.4, 0))
	end
end)

-- ============ stat bars ============
local statBox = K.frame(panel, UDim2.fromOffset(440, 218), UDim2.fromOffset(194, 422), K.INK2, 14)
type Bar = { base: Frame, diff: Frame, value: TextLabel }
local bars: { [string]: Bar } = {}
for i, s in KartParts.STATS do
	local y = 12 + (i - 1) * 33
	K.text(statBox, KartParts.STAT_LABELS[s], 17, { Position = UDim2.fromOffset(16, y), Size = UDim2.fromOffset(100, 28) })
	local track = K.frame(statBox, UDim2.fromOffset(230, 12), UDim2.fromOffset(122, y + 8), K.INK, 6)
	local diff = K.frame(track, UDim2.fromScale(0, 1), UDim2.new(), K.GOOD, 6)
	local base = K.frame(track, UDim2.fromScale(0, 1), UDim2.new(), K.CREAM, 6)
	base.ZIndex = 2
	local value = K.text(statBox, "", 17, { Position = UDim2.fromOffset(360, y), Size = UDim2.fromOffset(66, 28), FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Right })
	bars[s] = { base = base, diff = diff, value = value }
end
local function frac(x: number): number
	return math.clamp((x - 0.7) / 0.95, 0.02, 1)
end
local function drawStats(now: KartParts.Stats, would: KartParts.Stats?)
	for _, s in KartParts.STATS do
		local a = (now :: any)[s] :: number
		local b = would and (would :: any)[s] :: number or a
		local bar = bars[s]
		-- cream shows what you keep; green is gained, red is lost
		bar.base.Size = UDim2.fromScale(frac(math.min(a, b)), 1)
		bar.diff.Size = UDim2.fromScale(frac(math.max(a, b)), 1)
		bar.diff.BackgroundColor3 = b >= a and K.GOOD or K.BAD
		local d = math.round((b - a) * 100)
		bar.value.Text = d == 0 and tostring(math.round(a * 100)) or ("%+d"):format(d)
		bar.value.TextColor3 = d == 0 and K.CREAM or d > 0 and K.GOOD or K.BAD
	end
	local r = would and would.rating or now.rating
	ratingText.Text = ("Rating %d"):format(r)
	ratingText.TextColor3 = r > now.rating and K.GOOD or r < now.rating and K.BAD or K.CREAM
end

-- ============ part list ============
local listBox = K.new("ScrollingFrame", { Size = UDim2.fromOffset(552, 560), Position = UDim2.fromOffset(648, 80), BackgroundTransparency = 1, ScrollBarThickness = 6, ScrollBarImageColor3 = K.INK3, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, panel) :: ScrollingFrame
K.list(listBox, 9)

local function refreshRig()
	local card = activeCard()
	local levels = owned()
	local now = KartParts.computeStats(card.loadout, levels)
	local would: KartParts.Stats? = nil
	local shown = card.loadout
	if hovered and card.loadout[hovered.slot] ~= hovered.id then
		shown = table.clone(card.loadout)
		shown[hovered.slot] = hovered.id
		would = KartParts.computeStats(shown, levels)
	end
	drawPreview(shown, card.paint)
	drawStats(now, would)
end

local function modLine(part: KartParts.Part): string
	local bits = {}
	for _, s in KartParts.STATS do
		local m = part.mods[s]
		if m then
			local color = m > 0 and "#6ED68C" or "#FF8070"
			table.insert(bits, ('<font color="%s">%+d %s</font>'):format(color, math.round(m * 100), KartParts.STAT_LABELS[s]))
		end
	end
	return #bits > 0 and table.concat(bits, "   ") or "Plain and dependable"
end

local function drawParts()
	local card = activeCard()
	local levels = owned()
	local coins = (player:GetAttribute("Coins") :: number?) or 0
	for i, part in KartParts.bySlot[slot] do
		local level = levels[part.id]
		local on = card.loadout[slot] == part.id
		local row = K.new("TextButton", { Size = UDim2.new(1, -14, 0, 104), LayoutOrder = i, BackgroundColor3 = on and K.INK3 or K.INK2, Text = "", AutoButtonColor = false }, listBox) :: TextButton
		K.corner(row, 12)
		K.frame(row, UDim2.fromOffset(10, 80), UDim2.fromOffset(12, 12), part.color, 5)
		K.text(row, part.name, 24, { Position = UDim2.fromOffset(34, 8), Size = UDim2.fromOffset(220, 30), FontFace = K.DISPLAY })
		if level then
			K.text(row, string.rep("●", level) .. string.rep("○", KartParts.MAX_LEVEL - level), 16, { Position = UDim2.fromOffset(250, 10), Size = UDim2.fromOffset(110, 26), TextColor3 = K.BRASS })
		end
		K.text(row, part.blurb, 16, { Position = UDim2.fromOffset(34, 38), Size = UDim2.fromOffset(330, 24), TextColor3 = K.SAND })
		K.text(row, modLine(part), 15, { Position = UDim2.fromOffset(34, 66), Size = UDim2.fromOffset(350, 26), RichText = true, FontFace = K.BODY_BOLD })

		local size, top, bottom = UDim2.fromOffset(136, 38), UDim2.new(1, -150, 0, 10), UDim2.new(1, -150, 0, 55)
		if not level then
			local can = coins >= part.cost
			local b = K.button(row, ("BUY  %s"):format(K.comma(part.cost)), size, UDim2.new(1, -150, 0, 33), can and K.CORAL or K.INK, function()
				if ((player:GetAttribute("Coins") :: number?) or 0) >= part.cost then
					buyRemote:FireServer(part.id)
					equipRemote:FireServer(part.slot, part.id)
					Bus.fire("bought")
				else
					Bus.fire("toast", ("You need %s more coins for that."):format(K.comma(part.cost - coins)))
				end
			end)
			b.TextTransparency = can and 0 or 0.4
		else
			if on then
				K.text(row, "FITTED", 20, { Size = size, Position = top, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = K.BRASS })
			else
				K.button(row, "FIT", size, top, K.TEAL, function()
					equipRemote:FireServer(part.slot, part.id)
					Bus.fire("fitted")
				end)
			end
			if level < KartParts.MAX_LEVEL then
				local cost = KartParts.upgradeCost(part, level)
				local can = coins >= cost
				local b = K.button(row, ("UPGRADE  %s"):format(K.comma(cost)), size, bottom, can and K.INK3:Lerp(K.CREAM, 0.12) or K.INK, function()
					if ((player:GetAttribute("Coins") :: number?) or 0) >= cost then
						upgradeRemote:FireServer(part.id)
						Bus.fire("bought")
					else
						Bus.fire("toast", ("You need %s more coins to upgrade."):format(K.comma(cost - coins)))
					end
				end)
				b.TextSize = 17
				b.TextTransparency = can and 0 or 0.4
			else
				K.text(row, "MAXED", 18, { Size = size, Position = bottom, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = K.GOOD })
			end
		end
		-- point at (or tap) a part to preview it on the rig
		local function preview()
			hovered = part
			refreshRig()
		end
		row.MouseEnter:Connect(preview)
		row.Activated:Connect(preview)
		row.MouseLeave:Connect(function()
			if hovered == part then
				hovered = nil
				refreshRig()
			end
		end)
	end
end

local function drawPaint()
	local card = activeCard()
	local wins = K.json(player:GetAttribute("RivalWinsJson"))
	local all = player:GetAttribute("AdminUnlockAll") == true
	local holder = K.frame(listBox, UDim2.new(1, -14, 0, 560), UDim2.new())
	K.new("UIGridLayout", { CellSize = UDim2.fromOffset(172, 100), CellPadding = UDim2.fromOffset(9, 9), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
	local function swatch(order: number, id: string, name: string, color: Color3, open: boolean, note: string)
		local b = K.new("TextButton", { LayoutOrder = order, BackgroundColor3 = K.INK2, Text = "", AutoButtonColor = open }, holder) :: TextButton
		K.corner(b, 10)
		local chip = K.frame(b, UDim2.new(1, -16, 0, 40), UDim2.fromOffset(8, 8), color, 7)
		chip.BackgroundTransparency = open and 0 or 0.65
		K.text(b, name, 18, { Position = UDim2.fromOffset(10, 50), Size = UDim2.new(1, -20, 0, 24), FontFace = K.DISPLAY })
		K.text(b, card.paint == id and "On your rig" or note, 13, { Position = UDim2.fromOffset(10, 73), Size = UDim2.new(1, -16, 0, 20), TextColor3 = card.paint == id and K.BRASS or K.SAND, TextTruncate = Enum.TextTruncate.AtEnd })
		if open then
			b.Activated:Connect(function()
				paintRemote:FireServer(id)
				Bus.fire("fitted")
			end)
		end
	end
	for i, p in Rivals.STARTER_PAINTS do
		swatch(i, p.id, p.name, p.color, true, "Yours")
	end
	for i, r in Rivals.list do
		local n = wins[r.id] or 0
		local open = all or n >= 2
		swatch(10 + i, r.id, r.paintName, r.color, open, open and "Won from " .. r.name or ("Beat %s %d/2"):format(r.name, n))
	end
end

-- ============ tabs + redraw ============
local drawAll: () -> ()
local function drawTabs()
	K.clear(slotTabs)
	K.clear(cardTabs)
	local card = activeCard()
	local ids = table.clone(KartParts.SLOTS)
	table.insert(ids, "paint")
	for i, id in ids do
		local on = id == slot
		local b = K.new("TextButton", { Size = UDim2.new(1, 0, 0, 68), LayoutOrder = i, BackgroundColor3 = on and K.BRASS or K.INK2, Text = "" }, slotTabs) :: TextButton
		K.corner(b, 10)
		K.text(b, id == "paint" and "Paint" or KartParts.SLOT_LABELS[id], 22, { Position = UDim2.fromOffset(14, 9), Size = UDim2.new(1, -20, 0, 28), FontFace = K.DISPLAY, TextColor3 = on and K.INK or K.CREAM })
		local current = id ~= "paint" and KartParts.byId[card.loadout[id]].name or "Colour"
		K.text(b, current, 14, { Position = UDim2.fromOffset(14, 37), Size = UDim2.new(1, -20, 0, 20), TextColor3 = on and K.INK or K.SAND, TextTruncate = Enum.TextTruncate.AtEnd })
		b.Activated:Connect(function()
			slot = id
			hovered = nil
			listBox.CanvasPosition = Vector2.zero
			drawAll()
		end)
	end
	for i, c in cards() do
		local on = i == activeIndex()
		local b = K.new("TextButton", { Size = UDim2.fromOffset(136, 44), LayoutOrder = i, BackgroundColor3 = on and K.INK3 or K.INK2, Text = "" }, cardTabs) :: TextButton
		K.corner(b, 9)
		if on then
			K.new("UIStroke", { Color = K.BRASS, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		end
		K.frame(b, UDim2.fromOffset(16, 24), UDim2.fromOffset(10, 10), Rivals.paintColor(c.paint), 4)
		K.text(b, ("Rig card %d"):format(i), 18, { Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -36, 1, 0), FontFace = K.DISPLAY })
		b.Activated:Connect(function()
			cardRemote:FireServer(i)
		end)
	end
end

drawAll = function()
	coinText.Text = ("%s coins"):format(K.comma((player:GetAttribute("Coins") :: number?) or 0))
	drawTabs()
	K.clear(listBox)
	if slot == "paint" then
		drawPaint()
	else
		drawParts()
	end
	refreshRig()
end

-- several attributes change per purchase; draw once per frame, not once each
local queued = false
local function queueDraw()
	if queued or not shade.Visible then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		if shade.Visible then
			drawAll()
		end
	end)
end
for _, attr in { "Coins", "OwnedJson", "CardsJson", "ActiveCard", "RivalWinsJson", "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(attr):Connect(queueDraw)
end

Bus.on("openGarage", function()
	shade.Visible = true
	drawAll()
	K.pop(panel)
end)
Bus.on("launch", close)
