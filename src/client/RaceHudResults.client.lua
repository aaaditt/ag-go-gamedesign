--!strict
-- After the line: your result on the right, one thing at a time: place and stars, one total
-- of all the coins, the rank bar, at most two lines of news. All of it within about 4.5
-- seconds. Only then comes a new rank or mask (RankUp), a new day (VisitCard), and last the
-- finish order and best times, one after the other on the left. The buttons work from the
-- first moment; pressing anything else skips to the end.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Challenges = require(Shared:WaitForChild("Challenges"))
local Course = require(Shared:WaitForChild("Course"))
local Director = require(Shared:WaitForChild("Director"))
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local Goals = require(Shared:WaitForChild("Goals"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local PartPicture = require(Shared:WaitForChild("PartPicture"))
local Quality = require(Shared:WaitForChild("Quality"))
local RewardWords = require(script.Parent:WaitForChild("RewardWords"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Tracks = require(Shared:WaitForChild("Tracks"))

local player = Players.LocalPlayer

local challenge: { [string]: any }? = nil
local token = 0 -- changes whenever the card closes or a new result opens
local PODIUM_STARTS, PODIUM_HOLD, PODIUM_LONGEST = 1.8, 1.4, 6 -- seconds: when it is under way by, how long the winner gets, and enough
local open = false -- a result is on screen
local told = true -- and all of it has been said
local finishedAt = 0
local cardOut = false -- the podium has had its moment and the card is up
local winnerAt = 0
local bestBefore: number? = nil -- as things stood when this race began
local rankBefore = 0

-- ============ the card ============
local gui = K.screen("Results", 15)
local CARD_AT = UDim2.new(1, -30, 0.5, 8)
local card = K.frame(gui, UDim2.fromOffset(540, 488), CARD_AT, K.INK, 20)
K.shade(card, Color3.new(1, 1, 1), Color3.fromRGB(196, 200, 222))
K.shadow(card, 10, 4)
K.edge(card, 4)
card.AnchorPoint = Vector2.new(1, 0.5)
card:AddTag("ToastClear")
HudKit.fit(card, 280)
local cardGlide = HudKit.glide(card, UDim2.fromScale(0.75, 0))
local band = K.frame(card, UDim2.new(1, -16, 0, 84), UDim2.fromOffset(8, 8), K.TEAL, 13)
K.stripes(band, K.CREAM, 0.08, 14, 13)
K.shade(band, Color3.new(1, 1, 1), Color3.fromRGB(178, 178, 198))
K.bevel(band, 3, 10, 0.45)
local title = K.text(band, "", 48, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(1, -40, 0, 58), Position = UDim2.new(0.5, 0, 0, 31), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local titleScale = HudKit.scaler(title)
local subtitle = K.text(band, "", 21, { Size = UDim2.new(1, -24, 0, 26), Position = UDim2.fromOffset(12, 54), FontFace = K.BODY_BOLD, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Center })

type Star = { label: TextLabel, scale: UIScale }
local stars: { Star } = {}
for i = 1, 3 do
	-- the socket each star drops into
	local socket = K.shape(card, 270 + (i - 2) * 66, 126, 58, 58, K.GROOVE, 29)
	K.new("UIStroke", { Color = K.INK3, Thickness = 2 }, socket)
	local label = K.text(card, "★", 60, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, (i - 2) * 66, 0, 126), Size = UDim2.fromOffset(66, 64), TextXAlignment = Enum.TextXAlignment.Center })
	K.new("UIStroke", { Color = K.GROOVE, Thickness = 2 }, label)
	stars[i] = { label = label, scale = HudKit.scaler(label) }
end

-- the stamp slams down beside the stars
local stamp = K.frame(card, UDim2.fromOffset(136, 54), UDim2.new(1, -84, 0, 126), K.CORAL, 7)
stamp.AnchorPoint = Vector2.new(0.5, 0.5)
stamp.Rotation = -9
stamp.ZIndex = 2 -- over the slots below it
stamp.Visible = false
K.new("UIStroke", { Color = K.CREAM, Thickness = 3 }, stamp)
local stampScale = HudKit.scaler(stamp)
K.text(stamp, "NEW RECORD", 21, { Size = UDim2.new(1, 0, 0, 27), Position = UDim2.fromOffset(0, 2), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local stampBy = K.text(stamp, "", 20, { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 27), FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Center })

-- a newly won medal hangs on the other side of them
local medal = K.frame(card, UDim2.fromOffset(110, 66), UDim2.fromOffset(86, 122))
medal.AnchorPoint = Vector2.new(0.5, 0.5)
medal.ZIndex = 2
medal.Visible = false
local medalScale = HudKit.scaler(medal)
K.shape(medal, 45, 12, 12, 30, K.CORAL, 2, -20)
K.shape(medal, 65, 12, 12, 30, K.CORAL, 2, 20)
local medalDisc = K.shape(medal, 55, 30, 38, 38, K.BRASS, 19)
K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, medalDisc)
K.shade(medalDisc, Color3.new(1, 1, 1), Color3.fromRGB(176, 168, 176), 60)
local medalWord = K.text(medal, "", 20, { Size = UDim2.new(1, 20, 0, 22), Position = UDim2.fromOffset(-10, 49), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })

for _, x in { 24, 276 } do -- slots for the time and the coins
	local slot = K.frame(card, UDim2.fromOffset(240, 36), UDim2.fromOffset(x, 161), K.GROOVE, 18)
	K.new("UIStroke", { Color = K.INK3, Thickness = 2 }, slot)
end
local timeLabel = K.text(card, "", 24, { Size = UDim2.fromOffset(240, 34), Position = UDim2.fromOffset(24, 161), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local coinIcon = K.icon(card, "coin", 26, UDim2.fromOffset(292, 166))
local coinScale = HudKit.scaler(coinIcon)
local coinLabel = K.text(card, "", 24, { Size = UDim2.fromOffset(180, 34), Position = UDim2.fromOffset(328, 161), FontFace = K.DISPLAY, TextColor3 = K.BRASS })

local rankRow = K.frame(card, UDim2.new(1, -48, 0, 42), UDim2.fromOffset(24, 202))
local rankLabel = K.text(rankRow, "", 21, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, -90, 0, 26), FontFace = K.BODY_BOLD })
local rankScale = HudKit.scaler(rankLabel)
local xpLabel = K.text(rankRow, "", 21, { Size = UDim2.new(1, 0, 0, 24), FontFace = K.DISPLAY, TextColor3 = K.TEAL:Lerp(K.CREAM, 0.4), TextXAlignment = Enum.TextXAlignment.Right })
local _, rankFill = K.track(rankRow, UDim2.new(1, 0, 0, 13), UDim2.fromOffset(0, 28), K.TEAL)

local newsLabels: { TextLabel } = {}
for i = 1, 2 do
	newsLabels[i] = K.text(card, "", 21, { Size = UDim2.new(1, -40, 0, 25), Position = UDim2.fromOffset(20, 223 + i * 25), TextTruncate = Enum.TextTruncate.AtEnd, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = K.GOOD, FontFace = K.BODY_BOLD })
	K.new("UITextSizeConstraint", { MaxTextSize = 21, MinTextSize = 17 }, newsLabels[i]) -- a new paint takes many words
end
-- how close the next part is
local partLabel = K.text(card, "", 21, { Size = UDim2.new(1, -108, 0, 25), Position = UDim2.fromOffset(84, 299), TextXAlignment = Enum.TextXAlignment.Left })
local partTrack, partFill = K.track(card, UDim2.new(1, -108, 0, 12), UDim2.fromOffset(84, 326), K.BRASS)
local partDisc = K.frame(card, UDim2.fromOffset(46, 46), UDim2.fromOffset(26, 296), K.INK3, 24) -- a picture of it
K.new("UIStroke", { Color = K.BRASS, Thickness = 2 }, partDisc)
local pictured = "" -- the part in the picture

-- ============ the board ============
local board = K.frame(gui, UDim2.fromOffset(290, 468), UDim2.new(0, 24, 0.5, 8), K.INK, 16)
board.AnchorPoint = Vector2.new(0, 0.5)
board.BackgroundTransparency = 0.05
K.shade(board, Color3.new(1, 1, 1), Color3.fromRGB(196, 200, 222))
K.shadow(board, 8, 3)
K.edge(board, 3)
HudKit.fit(board, 440)
local boardGlide = HudKit.glide(board, UDim2.fromScale(-0.6, 0))
local boardRows = K.frame(board, UDim2.new(1, -28, 1, -16), UDim2.fromOffset(14, 8))
K.list(boardRows, 1)

local function boardRow(n: number, left: string, right: string, color: Color3, head: boolean?)
	local mine = color == K.GOOD
	local row = K.frame(boardRows, UDim2.new(1, 0, 0, head and 32 or 26), UDim2.new(), mine and K.TEAL or nil, 5)
	row.BackgroundTransparency = mine and 0.6 or 1
	row.LayoutOrder = n
	K.text(row, left, head and 23 or 20, { Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, right ~= "" and -88 or -12, 1, 0), TextColor3 = color, FontFace = head and K.DISPLAY or K.BODY_BOLD, TextTruncate = Enum.TextTruncate.AtEnd })
	K.text(row, right, 20, { Size = UDim2.new(1, -6, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = color, FontFace = K.DISPLAY })
	if head then
		K.new("UIGradient", { Transparency = NumberSequence.new(0.2, 1) }, K.frame(row, UDim2.new(1, -6, 0, 2), UDim2.new(0, 6, 1, -2), K.BRASS))
	end
end

-- the board is only as tall as its news, so the scene behind stays in view
local function fitBoard()
	local tall, rows = 0, 0
	for _, row in boardRows:GetChildren() do
		if row:IsA("Frame") then
			tall += row.Size.Y.Offset
			rows += 1
		end
	end
	K.tween(board, HudKit.T.settle, { Size = UDim2.fromOffset(290, math.min(tall + rows + 18, 468)) })
end

-- Fetched while the result is still being told; the board itself comes out afterwards.
local function fillBoard(order: { string }?, id: string, best: number?, place: number?)
	local mine = token
	K.clear(boardRows)
	if order and #order > 1 then
		boardRow(0, "FINISH ORDER", "", K.BRASS, true)
		for i, name in order do
			local color = i <= 3 and HudKit.MEDALS[4 - i] or K.CREAM
			boardRow(i, ("%d  %s"):format(i, name), i == place and "you" or "", i == place and K.GOOD or color)
		end
	end
	boardRow(20, "BEST TIMES", "", K.BRASS, true)
	boardRow(21, "You", best and ("%.2f s"):format(best) or "none yet", K.GOOD)
	fitBoard()
	local ask = ReplicatedStorage.Remotes:FindFirstChild("GetLeaderboard")
	if ask and ask:IsA("RemoteFunction") then
		local ok, top = pcall(ask.InvokeServer, ask, id)
		if ok and type(top) == "table" and token == mine then
			for i = 1, math.min(#top, 5) do
				boardRow(21 + i, ("%d  %s"):format(top[i].rank, top[i].name), ("%.2f s"):format(top[i].ms / 1000), K.CREAM)
			end
			fitBoard()
		end
	end
end

-- ============ buttons ============
local function hide()
	token += 1
	cardGlide.show(false)
	boardGlide.show(false)
	if open then
		open = false
		Bus.fire("resultsTold")
	end
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(card) then
		GuiService.SelectedObject = nil
	end
end

local nextDef: any = nil
local function goNext()
	if not open then
		return -- a second press, while the card is leaving
	end
	local def = nextDef
	hide()
	Bus.fire("forceReset")
	if def then
		Bus.fire("pickEvent", def)
		if def.trackId ~= Course.idOf(player) then
			local select = ReplicatedStorage.Remotes:FindFirstChild("SelectTrack")
			if select and select:IsA("RemoteEvent") then
				Bus.fire("travel", "course", def.trackId, 3)
				task.wait(0.26) -- behind the shutters
				select:FireServer(def.trackId)
			end
		end
	end
end
local nextButton = K.button(card, "", UDim2.new(1, -48, 0, 58), UDim2.fromOffset(24, 348), K.CORAL, goNext)
Bus.on("resultNext", function() -- RankUp's TRY IT NOW
	if open then
		goNext()
	end
end)
nextButton.TextSize = 25
HudKit.squash(nextButton)
nextButton.TextTruncate = Enum.TextTruncate.AtEnd
-- While others of a group are still racing the server keeps you on this course, so only an
-- event of this course is offered. If there is none, a line says what NEXT is waiting for.
local nextWaits = K.text(card, "NEXT COURSE: once the whole group is home", 22, { Position = UDim2.fromOffset(24, 352), Size = UDim2.new(1, -48, 0, 52), FontFace = K.BODY_BOLD, TextColor3 = K.SAND, TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
local function eventHere(): any
	local stars = K.json(player:GetAttribute("StarsJson"))
	local rating = (player:GetAttribute("Rating") :: number?) or 0
	if Tracks.openTo(Course.idOf(player), (player:GetAttribute("TotalStars") :: number?) or 0) then
		for _, def in Challenges.ladderFor(Course.idOf(player)) do
			if (stars[def.id] or 0) < 3 and Challenges.rated(def, rating) and not (challenge and def.id == challenge.id) then
				return def
			end
		end
	end
	return nil
end
local function drawNext()
	nextDef = challenge and Goals.nextEvent(player, challenge.id)
	local held = nextDef ~= nil and nextDef.trackId ~= Course.idOf(player) and player:GetAttribute("InGroupRace") == true
	if held then
		nextDef = eventHere()
	end
	nextButton.Visible = nextDef ~= nil
	nextWaits.Visible = held and nextDef == nil
	if nextDef and challenge and nextDef.id == challenge.id then
		nextButton.Text = "REMATCH: ONE MORE WIN FOR THE PAINT"
	elseif nextDef then
		local elsewhere = challenge and nextDef.trackId ~= challenge.trackId
		nextButton.Text = "NEXT: " .. (nextDef.name .. (elsewhere and ", " .. Tracks.byId[nextDef.trackId].name or "")):upper()
	end
	local part = Goals.nextPart(player)
	local coins = (player:GetAttribute("Coins") :: number?) or 0
	partTrack.Visible = part ~= nil and told -- the coins are counted first
	partDisc.Visible = partTrack.Visible
	if part and part.id ~= pictured then
		pictured = part.id
		local old = partDisc:FindFirstChildOfClass("ViewportFrame")
		if old then
			old:Destroy()
		end
		PartPicture.draw(partDisc, part)
	end
	partLabel.Text = ""
	if part and told then
		K.tween(partFill, 0.4, { Size = UDim2.fromScale(math.clamp(coins / part.cost, 0, 1), 1) })
		partLabel.Text = coins >= part.cost and ("You can afford the %s!"):format(part.name) or ("%s coins to the %s"):format(K.comma(part.cost - coins), part.name)
	end
end

local function resultButton(text: string, x: number, event: string?): TextButton
	local b = K.button(card, text, UDim2.fromOffset(156, 54), UDim2.fromOffset(x, 416), K.INK3, function()
		if not open then
			return
		end
		hide()
		Bus.fire("forceReset")
		if event then
			Bus.fire(event)
		end
	end)
	b.TextSize = 23
	HudKit.squash(b)
	return b
end
local again = resultButton("RACE AGAIN", 24)
resultButton("WORKSHOP", 192, "openGarage")
resultButton("COURSES", 360, "openMap")

player:GetAttributeChangedSignal("InGroupRace"):Connect(function()
	if open then -- the others are home: NEXT may name another course now
		local at = GuiService.SelectedObject
		drawNext()
		if cardOut and (at == again or at == nextButton) then
			K.select(nextButton.Visible and nextButton or again)
		end
	end
end)

-- ============ celebration ============
-- paper confetti over the rig for a good result
local function confetti()
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if not chassis then
		return
	end
	local at = K.new("Attachment", { Position = Vector3.new(0, 11, 0) }, chassis)
	for _, color in { K.CORAL, K.BRASS, K.TEAL, K.CREAM } do
		local e = K.new("ParticleEmitter", {
			Texture = "rbxasset://textures/ui/LuaApp/graphic/gr-white-tile.png",
			Color = ColorSequence.new(color),
			Size = NumberSequence.new(0.45),
			Lifetime = NumberRange.new(2.2, 3.6),
			Speed = NumberRange.new(12, 26),
			SpreadAngle = Vector2.new(75, 75),
			Acceleration = Vector3.new(0, -14, 0),
			Drag = 1.5,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-260, 260),
			LightInfluence = 0,
			Enabled = false,
		}, at) :: ParticleEmitter
		e:Emit(35)
	end
	task.delay(4.5, function()
		at:Destroy()
	end)
end

-- ============ telling the result ============
local function headline(success: boolean, place: number?, failReason: string?): (string, string)
	local mode = challenge and challenge.mode or "GrandRace"
	local event = challenge and challenge.name or ""
	if not success then
		return failReason or "Not this time", "Tune the rig and take another run."
	elseif place and mode == "GrandRace" then
		return place == 1 and "First place!" or HudKit.place(place) .. " place", event
	elseif place and (mode == "Duel" or mode == "Showdown") then
		return place == 1 and "You beat them!" or "Beaten to the line", event
	end
	return "Down in one piece", event
end

local function rankShare(): number
	local need = (player:GetAttribute("RankNeed") :: number?) or 0
	local have = (player:GetAttribute("RankXp") :: number?) or 0
	return need > 0 and math.clamp(have / need, 0, 1) or 1
end
local function drawRank()
	local rank = player:GetAttribute("Rank") :: number?
	rankRow.Visible = rank ~= nil
	if rank then
		rankLabel.Text = ("Rank %d  %s"):format(rank, (player:GetAttribute("RankTitle") :: string?) or "")
		rankLabel.TextColor3 = K.CREAM
	end
end

-- waits, then says whether this result is still the one on screen; a tap ends every wait
local hurry = false
local function still(mine: number, seconds: number): boolean
	local till = os.clock() + seconds
	while token == mine and not hurry and os.clock() < till do
		task.wait()
	end
	return token == mine
end

-- something heavy comes down on the card: it falls, the card gives, scraps fly
local FALL = 0.13
local function slam(mine: number, scale: UIScale, at: UDim2?): boolean
	if hurry then
		HudKit.punch(scale, 1.12) -- also ends a fall that was cut short
		return token == mine
	end
	scale.Scale = 2.8
	HudKit.ease(scale, FALL, Enum.EasingStyle.Quad, Enum.EasingDirection.In, { Scale = 0.86 })
	if not still(mine, FALL) then
		return false
	end
	HudKit.punch(scale, 0.86)
	TweenService:Create(card, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), { Position = CARD_AT + UDim2.fromOffset(0, 7) }):Play()
	if at and Quality.fancy() then
		K.burst(card, at, 7)
	end
	return true
end

Bus.on("challenge", function(def)
	challenge = def
end)
Bus.on("launch", function()
	hide()
	local best = K.json(player:GetAttribute("BestTimesJson"))[challenge and challenge.id or ""]
	bestBefore = type(best) == "number" and best or nil
	rankBefore = rankShare()
end)
Bus.on("reset", hide)

Bus.on("finished", function(t: number, place: number?, good: boolean, success: boolean, failReason: string?)
	token += 1
	finishedAt = os.clock()
	title.Text, subtitle.Text = headline(success, place, failReason)
	band.BackgroundColor3 = good and K.TEAL or K.INK3
	for _, star in stars do
		star.label.TextColor3 = K.INK2
		star.scale.Scale = 1
	end
	stamp.Visible = false
	timeLabel.Text = ("Time  %.2f s"):format(t)
	coinLabel.Text, xpLabel.Text = "", ""
	for _, label in newsLabels do
		label.Text = ""
	end
	told = false
	coinIcon.Visible, medal.Visible = false, false
	drawRank()
	rankFill.Size = UDim2.fromScale(rankBefore, 1)
	drawNext()
	open, hurry, cardOut, winnerAt = true, false, false, 0
	if good then
		confetti()
	end
	-- a podium comes first, clear of any card. A tap brings the card at once.
	local turn = token
	while success and token == turn and not hurry and os.clock() - finishedAt < PODIUM_LONGEST do
		if winnerAt > 0 and os.clock() - winnerAt > PODIUM_HOLD then
			break
		elseif winnerAt == 0 and os.clock() - finishedAt > PODIUM_STARTS and not player:GetAttribute("CameraHeld") then
			break -- there isn't one here
		end
		task.wait()
	end
	if token ~= turn then
		return
	end
	cardOut = true
	cardGlide.show(true)
	K.select(nextButton.Visible and nextButton or again)
	-- the place comes down once the card is there to take it
	local mine = token
	title.TextTransparency = 1
	if still(mine, HudKit.T.enter) then
		title.TextTransparency = 0
		slam(mine, titleScale, good and band.Position + UDim2.new(0.5, 0, 0, 31) or nil)
	end
end)

Bus.on("podiumWinner", function()
	winnerAt = os.clock()
end)

local function maskKey(): string
	local held = UserInputService.PreferredInput
	return held == Enum.PreferredInput.Touch and "Tap MASK" or held == Enum.PreferredInput.Gamepad and "Press B" or "Press E"
end

-- What this run brought, the rarest first. The card has room for two; anything after that
-- can be found in REWARDS and KIT. New masks and ranks have a plate of their own (RankUp),
-- and the coins of all of it are in the total.
local NEWS_MOST = 2
local function newsOf(data: any): { string }
	local news = {}
	if data.world and Tracks.WORLDS[data.world] then
		local name = Tracks.WORLDS[data.world].name
		local need = math.huge
		for _, t in Tracks.list do
			if t.world == data.world then
				need = math.min(need, Challenges.ladderFor(t.id)[1].ratingRequired)
			end
		end
		local short = need > ((player:GetAttribute("Rating") :: number?) or 0)
		table.insert(news, short and ("%s is open! Bring a %d-rated rig."):format(name, need) or ("%s is open!"):format(name))
	end
	if data.paint and Rivals.byId[data.paint] then
		table.insert(news, ("%s hands over their paint: %s."):format(Rivals.byId[data.paint].name, Rivals.byId[data.paint].paintName))
	end
	if data.gadget and Gadgets.byId[data.gadget] then
		table.insert(news, (data.gadgetFitted and "New gadget: %s! It's on your rig." or "New gadget: %s! It's in your KIT."):format(Gadgets.byId[data.gadget].name))
	end
	-- coins for a round number of medals travel among the jobs, but belong with the medal
	local jobs, medals = {}, nil
	for _, text in data.jobs or {} do
		if text:find("medals collected", 1, true) then
			medals = medals or text
		else
			table.insert(jobs, text)
		end
	end
	if medals then
		table.insert(news, RewardWords.bare(medals))
	end
	for _, list in { data.week or {}, jobs } do
		for _, text in list do
			table.insert(news, RewardWords.bare(text))
		end
	end
	if data.styleRecord and (data.style or 0) > 0 then
		table.insert(news, ("Your best style here: %s!"):format(K.comma(data.style)))
	end
	if data.weekly then -- both already counted in `coins`
		table.insert(news, "Course of the week: double race coins!")
	elseif data.friend then
		table.insert(news, "A friend is here: extra race coins!")
	end
	for i = #news, NEWS_MOST + 1, -1 do
		news[i] = nil
	end
	return news
end

-- coins leave the stars and drop into the counter, which counts each one in
local COINS = 8
local FLIGHT = 0.34
local function payOut(mine: number, coins: number): boolean
	coinIcon.Visible = true
	HudKit.punch(coinScale, 0.3)
	coinLabel.Text = "+0"
	if coins <= 0 then
		return true
	end
	local landed = 0
	for i = 1, COINS do
		if hurry or token ~= mine then
			break
		end
		local coin = K.icon(card, "coin", 24, UDim2.new(0.5, math.random(-80, 60), 0, math.random(100, 128)))
		coin.ZIndex = 20
		HudKit.ease(coin, FLIGHT, Enum.EasingStyle.Back, Enum.EasingDirection.In, { Position = coinIcon.Position })
		task.delay(FLIGHT, function()
			coin:Destroy()
			if token == mine and not hurry then
				landed += 1
				coinLabel.Text = "+" .. K.comma(coins * landed / COINS)
				HudKit.punch(coinScale, 1.25, HudKit.T.quick)
				Bus.fire("coinLand", landed)
			end
		end)
		still(mine, 0.045)
	end
	return still(mine, FLIGHT + 0.05)
end

local function tell(data: any)
	local mine = token
	-- the server's word: it may have placed or judged the run differently
	local order = data.order :: { string }?
	local place = order and data.place or nil
	if data.success then
		title.Text = headline(true, place or player:GetAttribute("RacePosition") :: number?)
	elseif (data.missed or 0) > 0 then
		title.Text, subtitle.Text = "Too many missed gates", ("You missed %d. Tune the rig and take another run."):format(data.missed)
		band.BackgroundColor3 = K.INK3
	end
	local def = Challenges.byId[data.id]
	local held = def and Challenges.medalFor(def, data.best) or 0
	local par = def and def.par and def.par[held + 1]
	if data.success and (data.missed or 0) > 0 then
		subtitle.Text = ("%s.  Missed gates: %d"):format(def and def.name or "", data.missed)
	elseif data.success and par then
		subtitle.Text = ("%s.  %s medal: under %.1f s"):format(def.name, Challenges.MEDAL_NAMES[held + 1], par)
	end
	timeLabel.Text = ("Time  %.2f s"):format(data.time)
	drawNext()
	-- NEXT may have come or gone with the server's word: a gamepad always starts on it
	local at = GuiService.SelectedObject
	if cardOut and (at == nil or at == again or at == nextButton) then
		K.select(nextButton.Visible and nextButton or again)
	end
	task.spawn(fillBoard, order, data.id, data.best, place)

	-- let the card arrive and the place land first
	while token == mine and not cardOut do
		task.wait()
	end
	if not still(mine, 0.5) then
		return
	end
	for i = 1, math.min(data.stars or 0, 3) do
		local star = stars[i]
		star.label.TextColor3 = K.BRASS
		star.label.TextTransparency = 0
		if not slam(mine, star.scale, star.label.Position) then
			return
		end
		Bus.fire("star", i)
		if not still(mine, 0.18) then
			return
		end
	end
	-- `best` is the kept time: a run an admin skipped through never becomes one
	if data.success and bestBefore and data.time < bestBefore - 0.005 and data.best == data.time then
		stampBy.Text = ("%.2f s faster"):format(bestBefore - data.time)
		stamp.Visible = true
		if not slam(mine, stampScale) or not still(mine, 0.25) then
			return
		end
	end

	if data.medal and Challenges.MEDAL_NAMES[data.medal] then
		medalWord.Text = Challenges.MEDAL_NAMES[data.medal]:upper() .. " MEDAL"
		medalDisc.BackgroundColor3 = HudKit.MEDALS[data.medal]
		medal.Visible = true
		if not slam(mine, medalScale, medal.Position) then
			return
		end
		Bus.fire("star")
		if not still(mine, 0.25) then
			return
		end
	end

	local coins = data.paid or 0 -- `coins` is the event alone
	if not payOut(mine, coins) then
		return
	end
	coinLabel.Text = "+" .. K.comma(coins)

	if type(data.xp) == "number" and player:GetAttribute("Rank") then
		xpLabel.Text = ("+%d XP"):format(data.xp)
		if data.rankUp then
			K.tween(rankFill, HudKit.T.settle, { Size = UDim2.fromScale(1, 1) })
			if not still(mine, HudKit.T.settle) then
				return
			end
			drawRank()
			rankLabel.TextColor3 = K.BRASS
			HudKit.punch(rankScale, 1.3)
			Bus.fire("star")
			-- a zero-length tween, or the one above would go on filling it
			K.tween(rankFill, 0, { Size = UDim2.fromScale(0, 1) })
			task.wait()
		else
			drawRank()
		end
		K.tween(rankFill, HudKit.T.settle, { Size = UDim2.fromScale(rankShare(), 1) })
		if not still(mine, 0.3) then
			return
		end
	end

	for i, text in newsOf(data) do
		local label = newsLabels[i]
		label.Text = text
		label.TextTransparency = 1
		K.tween(label, HudKit.T.enter, { TextTransparency = 0 })
		if not still(mine, 0.25) then
			return
		end
	end
	if token == mine then
		told = true
		drawNext() -- now what the coins are good for
		Bus.fire("resultsTold")
		task.delay(6, function() -- the podium first, and whatever plate hangs on the left
			while token == mine and open do
				boardGlide.show(not player:GetAttribute("PlateUp") and not player:GetAttribute("VisitUp"))
				task.wait(0.2)
			end
		end)
	end
end

-- Pressing anything but a button shows the rest at once. The podium is only cut short on
-- purpose: keys still held from the driving don't count until the card is there.
UserInputService.InputBegan:Connect(function(input, processed)
	if not open or os.clock() - finishedAt < 0.5 or UserInputService:GetFocusedTextBox() then
		return -- the first half second still belongs to the thumbs that were driving
	end
	local kind, key = input.UserInputType, input.KeyCode
	if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
		hurry = hurry or not processed
	elseif kind == Enum.UserInputType.Keyboard or kind == Enum.UserInputType.Gamepad1 then
		local stick = key == Enum.KeyCode.Thumbstick1 or key == Enum.KeyCode.Thumbstick2
		local meant = key == Enum.KeyCode.Return or key == Enum.KeyCode.Space or key == Enum.KeyCode.ButtonA
		hurry = hurry or meant or (cardOut and not stick)
	end
end)

-- ============ what arrives outside a race ============
local function giftWords(data: any): string?
	local masks = data.masks or {}
	if data.daily then
		return nil -- VisitCard shows it
	elseif data.finishId or (data.gifts or 0) > 0 then
		return nil -- SHOP and REWARDS show these themselves
	elseif #masks > 1 then -- a regular's first visit since there are masks
		return ("%d masks are waiting for you. %s in a race!"):format(#masks, maskKey())
	elseif #masks == 1 then
		return nil -- RankUp shows it
	end
	return (data.coins or 0) > 0 and ("+%s coins"):format(K.comma(data.coins)) or nil
end

local rewardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RewardFx") :: RemoteEvent
rewardRemote.OnClientEvent:Connect(function(data)
	if data.finish then
		if open then -- not if they have already gone again
			tell(data)
		end
	else
		local text = giftWords(data)
		if not text then
			return
		end
		-- let a result be told first
		local mine, since = token, os.clock()
		while open and not told and token == mine and os.clock() - since < 15 do
			task.wait(0.1)
		end
		if not Director.toast(text) then
			Bus.fire("toast", text)
		end
	end
end)
