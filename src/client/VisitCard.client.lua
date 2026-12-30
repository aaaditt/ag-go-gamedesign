--!strict
-- A new day: what today brought, and a picture of what the next one brings. It hangs where
-- RankUp's plate does, after that plate has gone and the result has been told, and leaves by
-- itself or at a click. It takes no input from anything behind it. A race sends it away.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local MaskIcons = require(Shared:WaitForChild("MaskIcons"))
local Masks = require(Shared:WaitForChild("Masks"))
local PlatePlace = require(script.Parent:WaitForChild("PlatePlace"))
local RewardWords = require(script.Parent:WaitForChild("RewardWords"))
local Rivals = require(Shared:WaitForChild("Rivals"))

local STAYS = 7
local CALM = 0.5 -- seconds without a plate or menu before it comes
local LONGEST_WAIT = 14 -- for a result to be told
local MOST_LINES = 3

local player = Players.LocalPlayer
local CENTER = Enum.TextXAlignment.Center

-- ============ the card ============
local W, PICTURE = 440, 112
local gui = K.screen("VisitCard", 16)
local card = K.panel(gui, UDim2.fromOffset(W, 400), UDim2.new())
card.AnchorPoint = Vector2.new(0.5, 0)
card.Active = false -- what is behind it still gets every press
card:AddTag("ToastClear")
K.fit(card)
local glide = HudKit.glide(card, UDim2.fromScale(0, -1.4))
local body = K.frame(card, UDim2.fromScale(1, 1), UDim2.new()) -- drawn afresh for each day

local function line(y: number, height: number, text: string, size: number, color: Color3, font: Font?): number
	K.text(body, text, size, { Position = UDim2.fromOffset(20, y), Size = UDim2.new(1, -40, 0, height), TextColor3 = color, FontFace = font or K.DISPLAY, TextXAlignment = CENTER, TextWrapped = true })
	return y + height
end

local function draw(data: any)
	K.clear(body)
	local day = data.daily :: number
	K.sign(body, ("DAY %d"):format(day), UDim2.fromOffset(190, 44), UDim2.fromOffset(W / 2 - 95, 14), K.TEAL, 30)
	local y = 64
	-- the coin sits just before the number
	local row = K.frame(body, UDim2.new(1, 0, 0, 38), UDim2.fromOffset(0, y))
	local list = K.list(row, 8, Enum.FillDirection.Horizontal)
	list.HorizontalAlignment, list.VerticalAlignment = Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center
	K.icon(row, "coin", 30, UDim2.new()).LayoutOrder = 1
	K.text(row, ("+%s coins"):format(K.comma(data.coins or 0)), 30, { LayoutOrder = 2, Size = UDim2.fromOffset(0, 38), AutomaticSize = Enum.AutomaticSize.X, FontFace = K.DISPLAY })
	y += 42
	for i, text in RewardWords.today(data) do
		if i <= MOST_LINES then
			-- about 38 letters fit on a line
			y = line(y, #text > 38 and 50 or 27, text, 22, K.GOOD, K.BODY_BOLD)
		end
	end
	y += 10
	K.dashes(body, 24, y, W - 48, false, K.INK3)
	y += 8

	local ahead = RewardWords.ahead(day, K.json(player:GetAttribute("MasksJson")))
	local mask, paint, finish = Masks.byId[ahead.mask or ""], Rivals.prizeById[ahead.paint or ""], Masks.finishById[ahead.finish or ""]
	local soon = ahead.day == day + 1
	y = line(y, 34, soon and "TOMORROW" or ("DAY %d"):format(ahead.day), 27, K.SAND)
	local middle = y + PICTURE / 2 + 2
	local name, kind
	local shine = mask and mask.color or paint and paint.color or finish and finish.color or K.BRASS
	K.light(body, shine:Lerp(Color3.new(1, 1, 1), 0.3), 0.6, UDim2.fromOffset(W - 60, PICTURE + 70), UDim2.fromOffset(30, middle - PICTURE / 2 - 35))
	if mask then
		local disc = K.shape(body, W / 2, middle, PICTURE, PICTURE, mask.base:Lerp(K.INK, 0.35), PICTURE / 2)
		K.shade(disc, Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 176))
		K.edge(disc, 4)
		MaskIcons.draw(body, mask.id, UDim2.fromOffset(90, 90), UDim2.fromOffset(W / 2 - 45, middle - 45)).ZIndex = 2
		name, kind = mask.name, paint and ("A new mask, and %s paint"):format(paint.name) or "A new mask"
	elseif paint then -- a painted plate with the two colours of its ribbon
		local plate = K.shape(body, W / 2, middle, PICTURE + 30, PICTURE - 8, paint.color, 14)
		K.shade(plate, Color3.new(1, 1, 1), Color3.fromRGB(186, 182, 200))
		K.edge(plate, 4)
		for i, color in paint.ribbon do
			K.shape(plate, (PICTURE + 30) / 2, PICTURE / 2 - 25 + i * 14, PICTURE + 30, 14, color)
		end
		name, kind = paint.name .. " paint", paint.extra and ("With the %s"):format(paint.extra) or "For your rig"
	elseif finish then
		local tin = K.shape(body, W / 2, middle, PICTURE - 8, PICTURE - 8, finish.color, PICTURE / 2)
		K.shade(tin, Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 160), 60)
		K.edge(tin, 4)
		name, kind = finish.name, "A finish for your masks"
	else
		K.icon(body, "coin", 92, UDim2.fromOffset(W / 2 - 46, middle - 46))
		name, kind = ("+%s coins"):format(K.comma(ahead.coins)), nil
	end
	y = line(y + PICTURE + 6, 44, name, 36, K.CREAM)
	if kind then
		y = line(y, 28, kind, 22, K.CREAM, K.BODY_BOLD)
	end
	if soon then
		y = line(y + 4, 28, "Come back tomorrow for it.", 23, K.BRASS, K.BODY_BOLD)
	end
	y = line(y, 27, "Miss a day and it waits.", 21, K.SAND, K.BODY_BOLD)
	card.Size = UDim2.fromOffset(W, y + 14)
end

-- ============ when ============
local pending: any = nil
local waiting, showing = false, false
local onCourse, racing, told = false, false, true
local finishedAt = 0

local function where(): string?
	if onCourse then
		return finishedAt > 0 and not racing and "results" or nil
	end
	return not player:GetAttribute("Arriving") and not player:GetAttribute("Covered") and not K.menuOpen() and "yard" or nil
end

local function leave()
	if showing then
		showing = false
		glide.show(false)
		task.delay(HudKit.T.leave, function() -- others may come once it is really gone
			if not showing then
				player:SetAttribute("VisitUp", nil)
			end
		end)
	end
end

-- waits for a quiet moment, however long that takes, then shows what is pending
local function show()
	if waiting then
		return
	end
	waiting = true
	local calmSince = os.clock()
	local place: string? = nil
	repeat
		task.wait(0.1)
		local now = where()
		local free = now ~= nil
			and not showing
			and not player:GetAttribute("PlateUp")
			and (now == "yard" or told or os.clock() - finishedAt > LONGEST_WAIT)
		if not free or now ~= place then
			calmSince = os.clock()
		end
		place = now
	until os.clock() - calmSince >= CALM
	waiting = false
	local data = pending
	pending = nil
	draw(data)
	PlatePlace(glide, W, place == "yard")
	showing = true
	player:SetAttribute("VisitUp", true) -- RankUp and the times board wait for it
	glide.show(true)
	Bus.fire("giftClaim")
	local from = os.clock()
	while showing and os.clock() - from < STAYS and where() == place do
		task.wait(0.1)
	end
	leave()
end

card.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		leave()
	end
end)

Bus.on("finished", function()
	told, racing, finishedAt = false, false, os.clock()
end)
Bus.on("resultsTold", function()
	told = true
end)
Bus.on("playMode", function(on: boolean)
	onCourse = on
end)
for _, event in { "launch", "reset", "travel", "chargeStart" } do
	Bus.on(event, function()
		racing = event == "launch"
		finishedAt = 0
		leave()
	end)
end

local rewardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RewardFx") :: RemoteEvent
rewardRemote.OnClientEvent:Connect(function(data: any)
	if type(data) == "table" and data.daily then
		pending = data
		show()
	end
end)
