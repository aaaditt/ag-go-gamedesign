--!strict
-- A new rank: a brass plate drops in over the rig once the results card has settled, says
-- what it brought and leaves by itself. It never waits for a click.
-- A new mask is the bigger moment and gets the bigger plate: its picture, what it does and
-- the button that uses it. One plate, however many masks and whether or not a rank came too.
-- While one is up or still owed, the player's PlateUp attribute is true: VisitCard waits for it.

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
local PlatePlace = require(script.Parent:WaitForChild("PlatePlace"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local Quality = require(Shared:WaitForChild("Quality"))
local Ranks = require(Shared:WaitForChild("Ranks"))

local LONGEST_WAIT = 14 -- the results are told first, but don't wait for ever
local STAYS = 4.5
local MASK_STAYS = 8 -- there is more to read, and a button

local player = Players.LocalPlayer

local gui = K.screen("RankUp", 16)
local RANK_W = 372
local plate = K.panel(gui, UDim2.fromOffset(RANK_W, 128), UDim2.new())
plate.Active = false -- what is behind it still gets every press
plate.AnchorPoint = Vector2.new(0.5, 0)
K.fit(plate)
local glide = HudKit.glide(plate, UDim2.fromOffset(0, -290))
plate:AddTag("ToastClear")
K.light(plate, Color3.fromRGB(255, 222, 130), 0.4, UDim2.fromOffset(176, 122), UDim2.fromOffset(-14, 3))

-- a cog with the rank in the middle
local cog = K.frame(plate, UDim2.fromOffset(92, 92), UDim2.fromOffset(64, 64))
cog.AnchorPoint = Vector2.new(0.5, 0.5)
for i = 0, 3 do
	local teeth = K.frame(cog, UDim2.fromOffset(94, 22), UDim2.fromScale(0.5, 0.5), K.BRASS, 5)
	teeth.AnchorPoint = Vector2.new(0.5, 0.5)
	teeth.Rotation = i * 45
	K.shade(teeth, Color3.new(1, 1, 1), Color3.fromRGB(214, 190, 160), -i * 45)
end
local face = K.frame(plate, UDim2.fromOffset(72, 72), UDim2.fromOffset(64, 64), K.INK2, 36)
face.AnchorPoint = Vector2.new(0.5, 0.5)
K.shade(face, Color3.new(1, 1, 1), Color3.fromRGB(170, 174, 200))
K.new("UIStroke", { Color = K.BRASS, Thickness = 6 }, face)
local number = K.text(face, "", 38, { Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })

local head = K.text(plate, "", 22, { Position = UDim2.fromOffset(128, 12), Size = UDim2.new(1, -150, 0, 26), FontFace = K.BODY_BOLD, TextColor3 = K.SAND })
local title = K.text(plate, "", 28, { Position = UDim2.fromOffset(128, 38), Size = UDim2.new(1, -150, 0, 38), FontFace = K.DISPLAY, TextScaled = true })
K.new("UITextSizeConstraint", { MaxTextSize = 30, MinTextSize = 16 }, title)
local ahead = K.text(plate, "", 21, { Position = UDim2.fromOffset(128, 80), Size = UDim2.new(1, -150, 0, 30), FontFace = K.DISPLAY, TextColor3 = K.SAND })

-- ============ the mask plate ============
local MASK_W, MASK_H, RANK_H = 440, 466, 36
local maskPlate = K.panel(gui, UDim2.fromOffset(MASK_W, MASK_H), UDim2.new())
maskPlate.AnchorPoint = Vector2.new(0.5, 0)
maskPlate:AddTag("ToastClear")
maskPlate.ZIndex = 2
local behind = K.frame(gui, UDim2.fromScale(1, 1), UDim2.new()) -- scraps fly out from under the plate, never over the picture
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

local worn = true -- it is on your face, or the button here puts it there
local function drawHow()
	local input = UserInputService.PreferredInput
	local touch, pad = input == Enum.PreferredInput.Touch, input == Enum.PreferredInput.Gamepad
	key.Visible, howAfter.Visible = worn, worn
	key.Size = UDim2.fromOffset(touch and 92 or 46, 40)
	keyText.Text = touch and "MASK" or pad and "B" or "E"
	howBefore.Text = not worn and "Put one on in KIT." or touch and "Tap" or "Press"
	howAfter.Text = "in a race"
end
Prompts.watch(drawHow)

local token = 0
local onCourse, racing = false, false

local up = false
local leave: () -> ()
local function seeMasks()
	if not up then
		return -- a second press: the plate is already leaving
	end
	leave()
	if onCourse then -- off the results card first, as its WORKSHOP button does
		Bus.fire("forceReset")
	end
	Bus.fire("openMasks")
end

-- One main button. `use` is what it does: "try" the mask they have on in the next event,
-- "wear" the new one, or "see" them all. Nothing while it is on its way or has gone.
local use, offered = "see", ""
local MAIN_Y = 374
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local mainButton: TextButton
local function wear()
	if use ~= "wear" then
		return -- a second press
	end
	use = "wait"
	mainButton.Text = "ONE MOMENT"
	local mine = token
	local remote = remotes:FindFirstChild("SelectMask")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireServer(offered)
	end
	local till = os.clock() + 3
	while player:GetAttribute("MaskId") ~= offered and os.clock() < till do
		task.wait()
	end
	if token ~= mine then
		return
	elseif player:GetAttribute("MaskId") ~= offered then
		use = "wear"
		mainButton.Text = "TRY AGAIN"
		return
	end
	mainButton.Text = "WEARING IT!"
	mainButton.BackgroundColor3 = K.INK3
	Bus.fire("fitted")
	task.wait(1.1)
	if token == mine then
		leave()
	end
end
mainButton = K.button(maskPlate, "", UDim2.fromOffset(300, 78), UDim2.fromOffset((MASK_W - 300) / 2, MAIN_Y), K.TEAL, function()
	if use == "try" then
		leave()
		Bus.fire("resultNext") -- the result card's NEXT button
	elseif use == "see" then
		seeMasks()
	else
		wear()
	end
end)
mainButton.TextSize = 27
local allButton = K.button(maskPlate, "ALL MASKS", UDim2.fromOffset(128, 58), UDim2.fromOffset(284, MAIN_Y + 10), K.INK3, seeMasks)

local function setUse(to: string, id: string)
	use, offered = to, id
	mainButton.Text = to == "try" and "TRY IT NOW" or to == "wear" and "WEAR IT" or "SEE YOUR MASKS"
	mainButton.BackgroundColor3 = to == "see" and K.TEAL or K.CORAL
	local beside = to == "wear"
	allButton.Visible = beside
	mainButton.Size = UDim2.fromOffset(beside and 246 or 300, 78)
	mainButton.Position = UDim2.fromOffset(beside and 28 or (MASK_W - 300) / 2, MAIN_Y)
end
local function onPlate(target: Instance?): boolean
	return target ~= nil and target:IsDescendantOf(maskPlate)
end

local lastSelected: GuiObject? = nil -- where a gamepad was before it stepped onto the plate
GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
	local now = GuiService.SelectedObject
	if now and not onPlate(now) then
		lastSelected = now
	end
end)

local function drawPicture(ids: { string })
	K.clear(picture)
	local main = Masks.byId[ids[1]]
	local x = #ids > 1 and 134 or MASK_W / 2
	K.light(picture, main.color, 0.55, UDim2.fromOffset(330, 200), UDim2.fromOffset(x - 165, -27))
	local rays = K.shape(picture, x, 73, 10, 10, K.INK)
	rays.BackgroundTransparency = 1
	for i = 0, 3 do
		K.shape(rays, 5, 5, 190, 26, main.color, 3, i * 45).BackgroundTransparency = 0.78
	end
	local disc = K.shape(picture, x, 73, 138, 138, main.base:Lerp(K.INK, 0.35), 69)
	K.shade(disc, Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 176))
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
-- What still has to be told. A rank that is not seen in time shows in the yard's wallet; a
-- mask waits, because nothing else shows it.
type News = { rank: number?, masks: { string }, fitted: boolean }
local owed: News = { rank = nil, masks = {}, fitted = false }
local function flag()
	player:SetAttribute("PlateUp", (up or owed.rank ~= nil or #owed.masks > 0) or nil)
end

function leave()
	token += 1
	up, use = false, "gone"
	flag()
	glide.show(false)
	maskGlide.show(false)
	if onPlate(GuiService.SelectedObject) then
		local back = lastSelected
		K.select(back and back.Parent and back.Visible and back or nil)
	end
end

local told = true
local finishedAt = 0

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
	local on = news.fitted or player:GetAttribute("MaskId") == main.id
	worn = on or not many
	setUse(many and "see" or not on and "wear" or yard and "see" or "try", main.id)
	drawHow()
	mRank.Visible = news.rank ~= nil
	mRank.Text = news.rank and ("Rank %d, %s"):format(news.rank, Ranks.title(news.rank)) or "" -- its coins are in the result's total
	maskPlate.Size = UDim2.fromOffset(MASK_W, MASK_H + (news.rank and RANK_H or 0))
	PlatePlace(maskGlide, MASK_W, yard)
	drawPicture(news.masks)
	maskGlide.show(true)
	Bus.fire("rankUp", news.rank)
	task.delay(HudKit.T.enter, function()
		if up and maskPlate.Visible and Quality.fancy() then
			local at, size = maskPlate.AbsolutePosition - gui.AbsolutePosition, maskPlate.AbsoluteSize
			for x = 0, 1 do
				for y = 1, 2 do
					K.burst(behind, UDim2.fromOffset(at.X + x * size.X, at.Y + y * size.Y / 3), 9)
				end
			end
		end
	end)
end

local function nextTitle(rank: number): string
	for later = rank + 1, Ranks.MAX do
		if Ranks.title(later) ~= Ranks.title(rank) then
			return ("%s at rank %d"):format(Ranks.title(later), later)
		end
	end
	return "The highest title there is!"
end
local function showRank(rank: number, yard: boolean)
	local newTitle = Ranks.title(rank) ~= Ranks.title(rank - 1)
	number.Text = tostring(rank)
	head.Text = newTitle and "NEW TITLE" or "RANK UP"
	title.Text = Ranks.title(rank)
	ahead.Text = nextTitle(rank)
	PlatePlace(glide, RANK_W, yard)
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
		local waited = os.clock() - from
		local free = place == "results" and (told or waited > LONGEST_WAIT) or place == "yard" and waited > 1 and not K.menuOpen()
	until token ~= mine or where() ~= place or (free and not player:GetAttribute("VisitUp"))
	if token ~= mine or where() ~= place then
		return -- racing again already
	end
	local news = owed
	owed = { rank = nil, masks = {}, fitted = false }
	up = true
	local big = #news.masks > 0
	if big then
		showMasks(news, place == "yard")
	elseif news.rank then
		showRank(news.rank, place == "yard")
	end
	task.wait(big and MASK_STAYS or STAYS)
	while token == mine and (onPlate(GuiService.SelectedObject) or use == "wait") do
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
		owed.rank = data.rankUp
	end
	-- Several masks at once outside a race are an old save's: a toast (RaceHudResults) or
	-- the day's card (VisitCard) tells those. One alone is what that day of play brought, and
	-- worth the plate.
	local masks = type(data.masks) == "table" and data.masks or {}
	if data.finish or #masks == 1 then
		for _, id in masks do
			if Masks.byId[id] and not table.find(owed.masks, id) then
				table.insert(owed.masks, id)
			end
		end
		owed.fitted = owed.fitted or (#masks > 0 and data.maskFitted == true)
	end
	flag()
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
