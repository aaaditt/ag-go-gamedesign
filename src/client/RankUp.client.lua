--!strict
-- A new rank: a brass plate drops in over the rig once the results card has settled, says
-- what it brought and leaves by itself. It never waits for a click.
-- A new mask is the bigger moment and gets the bigger plate: its picture, what it does and
-- the button that uses it. One plate, however many masks and whether or not a rank came too.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local MaskIcons = require(Shared:WaitForChild("MaskIcons"))
local Masks = require(Shared:WaitForChild("Masks"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local Quality = require(Shared:WaitForChild("Quality"))
local Ranks = require(Shared:WaitForChild("Ranks"))

local LONGEST_WAIT = 9 -- the results are told first, but don't wait for ever
local STAYS = 4.5
local MASK_STAYS = 8 -- there is more to read, and a button

local player = Players.LocalPlayer

local gui = K.screen("RankUp", 16)
local plate = K.frame(gui, UDim2.fromOffset(372, 128), UDim2.new(), K.INK, 16)
plate.AnchorPoint = Vector2.new(0.5, 0)
K.fit(plate)
local glide = HudKit.glide(plate, UDim2.fromOffset(0, -290))
-- on the left, where the times board comes out later: never over the podium
local function place()
	local narrow = workspace.CurrentCamera.ViewportSize.X < 1000
	glide.moveTo(narrow and UDim2.fromOffset(126, 12) or UDim2.fromOffset(212, 150))
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(place)
place()
K.new("UIStroke", { Color = K.BRASS, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, plate)

-- a cog with the rank in the middle
local cog = K.frame(plate, UDim2.fromOffset(92, 92), UDim2.fromOffset(64, 64))
cog.AnchorPoint = Vector2.new(0.5, 0.5)
for i = 0, 3 do
	local teeth = K.frame(cog, UDim2.fromOffset(94, 22), UDim2.fromScale(0.5, 0.5), K.BRASS, 5)
	teeth.AnchorPoint = Vector2.new(0.5, 0.5)
	teeth.Rotation = i * 45
end
local face = K.frame(plate, UDim2.fromOffset(72, 72), UDim2.fromOffset(64, 64), K.INK2, 36)
face.AnchorPoint = Vector2.new(0.5, 0.5)
K.new("UIStroke", { Color = K.BRASS, Thickness = 6 }, face)
local number = K.text(face, "", 38, { Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })

local head = K.text(plate, "", 18, { Position = UDim2.fromOffset(128, 12), Size = UDim2.new(1, -144, 0, 24), FontFace = K.BODY_BOLD, TextColor3 = K.SAND })
local title = K.text(plate, "", 28, { Position = UDim2.fromOffset(128, 34), Size = UDim2.new(1, -144, 0, 40), FontFace = K.DISPLAY, TextScaled = true })
K.new("UITextSizeConstraint", { MaxTextSize = 30, MinTextSize = 16 }, title)
local coins = K.text(plate, "", 20, { Position = UDim2.fromOffset(128, 78), Size = UDim2.new(1, -144, 0, 30), FontFace = K.DISPLAY, TextColor3 = K.BRASS })

-- ============ the mask plate ============
local MASK_W, MASK_H, RANK_H = 440, 466, 36
local maskPlate = K.panel(gui, UDim2.fromOffset(MASK_W, MASK_H), UDim2.new())
maskPlate.AnchorPoint = Vector2.new(0.5, 0)
K.fit(maskPlate)
local maskGlide = HudKit.glide(maskPlate, UDim2.fromScale(0, -1.4))
local mHead = K.text(maskPlate, "", 28, { Position = UDim2.fromOffset(20, 8), Size = UDim2.new(1, -40, 0, 38), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Center })
local picture = K.frame(maskPlate, UDim2.fromOffset(MASK_W, 146), UDim2.fromOffset(0, 46)) -- drawn afresh for each mask
local mName = K.text(maskPlate, "", 42, { Position = UDim2.fromOffset(16, 192), Size = UDim2.new(1, -32, 0, 48), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local mAbility = K.text(maskPlate, "", 27, { Position = UDim2.fromOffset(16, 236), Size = UDim2.new(1, -32, 0, 32), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local mBlurb = K.text(maskPlate, "", 22, { Position = UDim2.fromOffset(24, 268), Size = UDim2.new(1, -48, 0, 56), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center })
-- "Press [E] in a race": the key is drawn as a key
local how = K.frame(maskPlate, UDim2.new(1, 0, 0, 42), UDim2.fromOffset(0, 326))
local howRow = K.list(how, 10, Enum.FillDirection.Horizontal)
howRow.HorizontalAlignment = Enum.HorizontalAlignment.Center
howRow.VerticalAlignment = Enum.VerticalAlignment.Center
local function word(order: number, font: Font): TextLabel
	return K.text(how, "", 25, { LayoutOrder = order, Size = UDim2.fromOffset(0, 40), AutomaticSize = Enum.AutomaticSize.X, FontFace = font })
end
local howBefore = word(1, K.BODY_BOLD)
local key = K.shape(how, 0, 0, 46, 40, K.CREAM, 8)
key.LayoutOrder = 2
K.shade(key, Color3.new(1, 1, 1), Color3.fromRGB(196, 190, 184))
local keyText = K.text(key, "", 27, { Size = UDim2.new(1, 0, 1, -3), FontFace = K.DISPLAY, TextColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center })
local howAfter = word(3, K.BODY_BOLD)
local mRank = K.text(maskPlate, "", 24, { Position = UDim2.fromOffset(16, MASK_H - 10), Size = UDim2.new(1, -32, 0, RANK_H), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Center })

local worn = true -- is the mask on the plate the one on your face?
local function drawHow()
	local input = UserInputService.PreferredInput
	local touch, pad = input == Enum.PreferredInput.Touch, input == Enum.PreferredInput.Gamepad
	key.Visible, howAfter.Visible = worn, worn
	key.Size = UDim2.fromOffset(touch and 92 or 46, 40)
	keyText.Text = touch and "MASK" or pad and "B" or "E"
	howBefore.Text = not worn and "Put it on in KIT." or touch and "Tap" or "Press"
	howAfter.Text = "in a race"
end
Prompts.watch(drawHow)

local token = 0
local onCourse, racing = false, false

local leave: () -> ()
local kitButton = K.button(maskPlate, "SEE YOUR MASKS", UDim2.fromOffset(300, 78), UDim2.fromOffset((MASK_W - 300) / 2, 374), K.TEAL, function()
	leave()
	if onCourse then -- off the results card first, as its WORKSHOP button does
		Bus.fire("forceReset")
	end
	Bus.fire("openMasks")
end)
kitButton.TextSize = 27

local lastSelected: GuiObject? = nil -- where a gamepad was before it stepped onto the plate
GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
	local now = GuiService.SelectedObject
	if now and now ~= kitButton then
		lastSelected = now
	end
end)

-- on the left of a result, as the rank plate; on the right in the yard, clear of the dock
local function placeMask(yard: boolean)
	local vp = workspace.CurrentCamera.ViewportSize
	local half = MASK_W / 2 * math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.42, 1.6)
	local narrow = vp.X < 1000
	if yard then -- on a phone it stops short of the jump button
		maskGlide.moveTo(UDim2.new(1, -half - (narrow and 104 or 24), 0, narrow and 8 or 84))
	else
		maskGlide.moveTo(UDim2.fromOffset(half + (narrow and 12 or 30), narrow and 8 or 84))
	end
end

local function drawPicture(ids: { string })
	K.clear(picture)
	local main = Masks.byId[ids[1]]
	local x = #ids > 1 and 134 or MASK_W / 2
	local rays = K.shape(picture, x, 73, 10, 10, K.INK)
	rays.BackgroundTransparency = 1
	for i = 0, 3 do
		K.shape(rays, 5, 5, 176, 20, main.color, 10, i * 45).BackgroundTransparency = 0.78
	end
	local disc = K.shape(picture, x, 73, 138, 138, main.base:Lerp(K.INK, 0.35), 69)
	K.edge(disc, 4)
	local mask = MaskIcons.draw(picture, main.id, UDim2.fromOffset(112, 112), UDim2.fromOffset(x - 56, 17))
	mask.ZIndex = 2
	for i = 2, #ids do -- the others, smaller, beside it
		local col, row = (i - 2) % 3, (i - 2) // 3
		MaskIcons.draw(picture, ids[i], UDim2.fromOffset(46, 46), UDim2.fromOffset(238 + col * 58, (#ids <= 4 and 50 or 0) + row * 50))
	end
	if Quality.fancy() and not GuiService.ReducedMotionEnabled then
		HudKit.ease(rays, MASK_STAYS, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, { Rotation = 90 })
	end
	local scale = K.new("UIScale", {}, disc) :: UIScale
	HudKit.punch(scale, 0.4, 0.5)
end

-- ============ when ============
function leave()
	token += 1
	glide.show(false)
	maskGlide.show(false)
	if GuiService.SelectedObject == kitButton then
		local back = lastSelected
		K.select(back and back.Parent and back.Visible and back or nil)
	end
end

-- What still has to be told. A rank that is not seen in time shows in the yard's wallet; a
-- mask waits, because nothing else shows it.
type News = { rank: number?, coins: number, masks: { string }, fitted: boolean }
local owed: News = { rank = nil, coins = 0, masks = {}, fitted = false }
local told = true
local finishedAt = 0
local yardFrom = 0 -- the visit's own toast has the yard's screen first

local function where(): string?
	if onCourse then
		return finishedAt > 0 and not racing and "results" or nil
	end
	return not player:GetAttribute("Arriving") and not player:GetAttribute("Covered") and "yard" or nil
end

local function showMasks(news: News, yard: boolean)
	local main = Masks.byId[news.masks[1]]
	local many = #news.masks > 1
	mHead.Text = (news.fitted and (many and "YOUR FIRST %d MASKS" or "YOUR FIRST MASK") or many and "%d NEW MASKS" or "NEW MASK"):format(#news.masks)
	mName.Text, mAbility.Text, mBlurb.Text = main.name, main.ability, main.blurb
	mAbility.TextColor3 = main.color
	worn = news.fitted or player:GetAttribute("MaskId") == main.id
	drawHow()
	mRank.Visible = news.rank ~= nil
	mRank.Text = news.rank and ("Rank %d, %s:  +%s coins"):format(news.rank, Ranks.title(news.rank), K.comma(news.coins)) or ""
	maskPlate.Size = UDim2.fromOffset(MASK_W, MASK_H + (news.rank and RANK_H or 0))
	placeMask(yard)
	drawPicture(news.masks)
	maskGlide.show(true)
	Bus.fire("rankUp", news.rank)
	task.delay(HudKit.T.enter, function()
		if maskPlate.Visible and Quality.fancy() then
			K.burst(maskPlate, UDim2.fromOffset(MASK_W / 2, 119), 24)
		end
	end)
end

local function showRank(rank: number, reward: number)
	local newTitle = Ranks.title(rank) ~= Ranks.title(rank - 1)
	number.Text = tostring(rank)
	head.Text = newTitle and "NEW TITLE" or "RANK UP"
	title.Text = Ranks.title(rank)
	coins.Text = ("+%s coins"):format(K.comma(reward))
	cog.Rotation = 0
	glide.show(true)
	Bus.fire("rankUp", rank)
	if Quality.fancy() then
		K.tween(cog, STAYS, { Rotation = 180 })
	end
end

-- tells what is owed as soon as there is a quiet moment for it; called whenever one may start
local function tell()
	local place = where()
	if not place or (not owed.rank and #owed.masks == 0) then
		return
	end
	token += 1
	local mine = token
	local from = os.clock()
	repeat
		task.wait(0.1)
		local now = os.clock()
	until token ~= mine or (place == "results" and (told or now - from > LONGEST_WAIT)) or (place == "yard" and now - from > 1 and now > yardFrom and not K.menuOpen())
	if token ~= mine or where() ~= place then
		return -- racing again already
	end
	local news = owed
	owed = { rank = nil, coins = 0, masks = {}, fitted = false }
	local big = #news.masks > 0
	if big then
		showMasks(news, place == "yard")
	elseif news.rank then
		showRank(news.rank, news.coins)
	end
	task.wait(big and MASK_STAYS or STAYS)
	while token == mine and GuiService.SelectedObject == kitButton do
		task.wait(0.2) -- somebody is about to press it
	end
	if token == mine then
		leave()
	end
end

Bus.on("finished", function()
	told, racing, finishedAt = false, false, os.clock()
end)
Bus.on("resultsTold", function()
	told = true
end)
Bus.on("playMode", function(on: boolean)
	onCourse = on
end)

local rewardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RewardFx") :: RemoteEvent
rewardRemote.OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then
		return
	end
	if data.rankUp then
		owed.rank, owed.coins = data.rankUp, data.rankCoins or 0
	end
	-- Several masks at once outside a race are an old save's: the yard's toast tells those
	-- (RaceHudResults). One alone is what that day of play brought, and worth the plate.
	local masks = type(data.masks) == "table" and data.masks or {}
	if data.finish or #masks == 1 then
		for _, id in masks do
			if Masks.byId[id] and not table.find(owed.masks, id) then
				table.insert(owed.masks, id)
			end
		end
		owed.fitted = owed.fitted or (#masks > 0 and data.maskFitted == true)
	end
	if data.daily then
		yardFrom = os.clock() + 6
	end
	tell()
end)

for _, event in { "launch", "reset", "travel" } do -- in the yard it would cover the coins it brought
	Bus.on(event, function()
		racing = event == "launch"
		finishedAt = 0
		owed.rank = nil
		leave()
		if event == "reset" then
			tell()
		end
	end)
end
for _, attr in { "Arriving", "Covered" } do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if where() == "yard" and not maskPlate.Visible then
			tell()
		end
	end)
end
