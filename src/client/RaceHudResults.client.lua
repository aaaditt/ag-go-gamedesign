--!strict
-- After the line: your result, told in beats (place, stars, coins, rank, news) on the
-- right, and then the finish order and best times on the left. Until then the left of the
-- screen belongs to the scene behind. The buttons work from the first moment; a tap
-- anywhere else skips to the end.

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
local Masks = require(Shared:WaitForChild("Masks"))
local PartPicture = require(Shared:WaitForChild("PartPicture"))
local Quality = require(Shared:WaitForChild("Quality"))
local Rewards = require(Shared:WaitForChild("Rewards"))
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
card.AnchorPoint = Vector2.new(1, 0.5)
HudKit.fit(card, 280)
local cardGlide = HudKit.glide(card, UDim2.fromScale(0.75, 0))
local band = K.frame(card, UDim2.new(1, 0, 0, 94), UDim2.new(), K.TEAL, 20)
local title = K.text(band, "", 48, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(1, -40, 0, 58), Position = UDim2.new(0.5, 0, 0, 35), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local titleScale = HudKit.scaler(title)
local subtitle = K.text(band, "", 18, { Size = UDim2.new(1, -40, 0, 26), Position = UDim2.fromOffset(20, 62), TextXAlignment = Enum.TextXAlignment.Center })

type Star = { label: TextLabel, scale: UIScale }
local stars: { Star } = {}
for i = 1, 3 do
	local label = K.text(card, "★", 60, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, (i - 2) * 66, 0, 126), Size = UDim2.fromOffset(66, 64), TextXAlignment = Enum.TextXAlignment.Center })
	stars[i] = { label = label, scale = HudKit.scaler(label) }
end

-- the stamp slams down beside the stars
local stamp = K.frame(card, UDim2.fromOffset(136, 50), UDim2.new(1, -86, 0, 126), K.CORAL, 7)
stamp.AnchorPoint = Vector2.new(0.5, 0.5)
stamp.Rotation = -9
stamp.Visible = false
K.new("UIStroke", { Color = K.CREAM, Thickness = 3 }, stamp)
local stampScale = HudKit.scaler(stamp)
K.text(stamp, "NEW RECORD", 21, { Size = UDim2.new(1, 0, 0, 27), Position = UDim2.fromOffset(0, 2), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local stampBy = K.text(stamp, "", 15, { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 28), FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Center })

-- a newly won medal hangs on the other side of them
local medal = K.frame(card, UDim2.fromOffset(110, 66), UDim2.fromOffset(86, 126))
medal.AnchorPoint = Vector2.new(0.5, 0.5)
medal.Visible = false
local medalScale = HudKit.scaler(medal)
K.shape(medal, 45, 12, 12, 30, K.CORAL, 2, -20)
K.shape(medal, 65, 12, 12, 30, K.CORAL, 2, 20)
local medalDisc = K.shape(medal, 55, 30, 38, 38, K.BRASS, 19)
K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, medalDisc)
local medalWord = K.text(medal, "", 15, { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 50), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })

local timeLabel = K.text(card, "", 24, { Size = UDim2.fromOffset(230, 32), Position = UDim2.fromOffset(24, 162), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local coinIcon = K.icon(card, "coin", 26, UDim2.fromOffset(299, 165))
local coinScale = HudKit.scaler(coinIcon)
local double = K.text(card, "x2", 18, { Size = UDim2.fromOffset(36, 26), Position = UDim2.fromOffset(257, 165), BackgroundTransparency = 0, BackgroundColor3 = K.CORAL, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
K.corner(double, 6)
local doubleScale = HudKit.scaler(double)
local coinLabel = K.text(card, "", 24, { Size = UDim2.fromOffset(200, 32), Position = UDim2.fromOffset(332, 162), FontFace = K.DISPLAY, TextColor3 = K.BRASS })

local rankRow = K.frame(card, UDim2.new(1, -48, 0, 40), UDim2.fromOffset(24, 198))
local rankLabel = K.text(rankRow, "", 17, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, -90, 0, 24), FontFace = K.BODY_BOLD })
local rankScale = HudKit.scaler(rankLabel)
local xpLabel = K.text(rankRow, "", 17, { Size = UDim2.new(1, 0, 0, 24), FontFace = K.DISPLAY, TextColor3 = K.TEAL:Lerp(K.CREAM, 0.4), TextXAlignment = Enum.TextXAlignment.Right })
local rankTrack = K.frame(rankRow, UDim2.new(1, 0, 0, 10), UDim2.fromOffset(0, 27), K.INK2, 5)
local rankFill = K.frame(rankTrack, UDim2.fromScale(0, 1), UDim2.new(), K.TEAL, 5)

local styleLabel = K.text(card, "", 18, { Size = UDim2.new(1, -48, 0, 24), Position = UDim2.fromOffset(24, 237), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = K.BRASS })
local styleScale = HudKit.scaler(styleLabel)
local newsLabels: { TextLabel } = {}
for i = 1, 2 do
	newsLabels[i] = K.text(card, "", 16, { Size = UDim2.new(1, -40, 0, 21), Position = UDim2.fromOffset(20, 240 + i * 21), TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = K.GOOD, FontFace = K.BODY_BOLD })
end
-- how close the next part is
local partLabel = K.text(card, "", 16, { Size = UDim2.new(1, -108, 0, 22), Position = UDim2.fromOffset(84, 298), TextXAlignment = Enum.TextXAlignment.Left })
local partTrack = K.frame(card, UDim2.new(1, -108, 0, 10), UDim2.fromOffset(84, 323), K.INK2, 5)
local partDisc = K.frame(card, UDim2.fromOffset(48, 48), UDim2.fromOffset(26, 291), K.INK3, 24) -- a picture of it
K.new("UIStroke", { Color = K.BRASS, Thickness = 2 }, partDisc)
local pictured = "" -- the part in the picture
local partFill = K.frame(partTrack, UDim2.fromScale(0, 1), UDim2.new(), K.BRASS, 4)

-- ============ the board ============
local board = K.frame(gui, UDim2.fromOffset(290, 468), UDim2.new(0, 24, 0.5, 8), K.INK, 16)
board.AnchorPoint = Vector2.new(0, 0.5)
board.BackgroundTransparency = 0.05
HudKit.fit(board, 440)
local boardGlide = HudKit.glide(board, UDim2.fromScale(-0.6, 0))
local boardRows = K.frame(board, UDim2.new(1, -28, 1, -16), UDim2.fromOffset(14, 8))
K.list(boardRows, 1)

local function boardRow(n: number, left: string, right: string, color: Color3, head: boolean?)
	local row = K.frame(boardRows, UDim2.new(1, 0, 0, head and 30 or 22), UDim2.new())
	row.LayoutOrder = n
	K.text(row, left, head and 20 or 16, { Size = UDim2.new(1, right ~= "" and -66 or 0, 1, 0), TextColor3 = color, FontFace = head and K.DISPLAY or K.BODY_BOLD, TextTruncate = Enum.TextTruncate.AtEnd })
	K.text(row, right, 16, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = color })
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
local nextButton = K.button(card, "", UDim2.new(1, -48, 0, 58), UDim2.fromOffset(24, 348), K.CORAL, function()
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
end)
nextButton.TextSize = 25
HudKit.squash(nextButton)
nextButton.TextTruncate = Enum.TextTruncate.AtEnd
local function drawNext()
	nextDef = challenge and Goals.nextEvent(player, challenge.id)
	nextButton.Visible = nextDef ~= nil
	if nextDef and challenge and nextDef.id == challenge.id then
		nextButton.Text = "REMATCH: ONE MORE WIN FOR THE PAINT"
	elseif nextDef then
		local elsewhere = challenge and nextDef.trackId ~= challenge.trackId
		nextButton.Text = "NEXT: " .. (nextDef.name .. (elsewhere and ", " .. Tracks.byId[nextDef.trackId].name or "")):upper()
	end
	local part = Goals.nextPart(player)
	local coins = (player:GetAttribute("Coins") :: number?) or 0
	partTrack.Visible = part ~= nil
	partDisc.Visible = part ~= nil
	if part and part.id ~= pictured then
		pictured = part.id
		local old = partDisc:FindFirstChildOfClass("ViewportFrame")
		if old then
			old:Destroy()
		end
		PartPicture.draw(partDisc, part)
	end
	partLabel.Text = ""
	if part then
		K.tween(partFill, 0.4, { Size = UDim2.fromScale(math.clamp(coins / part.cost, 0, 1), 1) })
		partLabel.Text = coins >= part.cost and ("You can afford the %s!"):format(part.name) or ("%s coins to the %s"):format(K.comma(part.cost - coins), part.name)
	end
end

local function resultButton(text: string, x: number, event: string?): TextButton
	local b = K.button(card, text, UDim2.fromOffset(156, 52), UDim2.fromOffset(x, 418), K.INK3, function()
		hide()
		Bus.fire("forceReset")
		if event then
			Bus.fire(event)
		end
	end)
	b.TextSize = 20
	HudKit.squash(b)
	return b
end
local again = resultButton("RACE AGAIN", 24)
resultButton("WORKSHOP", 192, "openGarage")
resultButton("COURSES", 360, "openMap")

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
	coinLabel.Text, xpLabel.Text, styleLabel.Text = "", "", ""
	for _, label in newsLabels do
		label.Text = ""
	end
	told = false
	coinIcon.Visible, double.Visible, medal.Visible = false, false, false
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
		slam(mine, titleScale, good and band.Position + UDim2.new(0.5, 0, 0, 35) or nil)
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
-- can be found in REWARDS and KIT.
local NEWS_MOST = 2
local function newsOf(data: any): { string }
	local news = {}
	local masks = data.masks or {}
	local mask = Masks.byId[masks[1] or ""]
	if #masks > 1 then
		table.insert(news, ("%d new masks! They're in your KIT."):format(#masks))
	elseif mask then
		table.insert(news, data.maskFitted and ("New mask: %s! %s in a race."):format(mask.name, maskKey()) or ("New mask: %s! It's in your KIT."):format(mask.name))
	end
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
	if medals or (data.medal and Challenges.MEDAL_NAMES[data.medal]) then
		table.insert(news, medals or ("A new %s medal!"):format(Challenges.MEDAL_NAMES[data.medal]:lower()))
	end
	for _, list in { data.week or {}, jobs } do
		for _, text in list do
			table.insert(news, text)
		end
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
		still(mine, 0.055)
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
		local short = (data.best or data.time) - par
		local metal = Challenges.MEDAL_NAMES[held + 1]
		subtitle.Text = short < 10 and ("%s.  %.2f s short of the %s medal"):format(def.name, math.max(short, 0.01), metal:lower())
			or ("%s.  %s medal: under %.1f s"):format(def.name, metal, par)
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
	if not still(mine, 0.6) then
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
		if not still(mine, 0.24) then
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

	local coins = data.coins or 0
	if not payOut(mine, coins) then
		return
	end
	if data.weekly then -- the course of the week: already counted in `coins`
		double.Visible = true
		HudKit.punch(doubleScale, 1.6)
	end
	coinLabel.Text = ("+%s%s"):format(K.comma(coins), data.friend and " (friend)" or "")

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

	local style = data.style or 0
	if style > 0 then
		local words = data.styleRecord and "your best here!" or ("your best here: %s"):format(K.comma(data.styleBest or style))
		styleLabel.Text = ("Style %s, %s"):format(K.comma(style), words)
		HudKit.punch(styleScale, data.styleRecord and 1.3 or 1.1)
		if not still(mine, 0.25) then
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
		Bus.fire("resultsTold")
		task.delay(6, function() -- the podium and any new rank first
			if token == mine and open then
				boardGlide.show(true)
			end
		end)
	end
end

-- a tap anywhere but on a button shows the rest at once
UserInputService.InputBegan:Connect(function(input, processed)
	if not open or processed or os.clock() - finishedAt < 0.5 then
		return -- the first half second still belongs to the thumbs that were driving
	end
	local kind, key = input.UserInputType, input.KeyCode
	if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 or key == Enum.KeyCode.Return or key == Enum.KeyCode.Space then
		hurry = true
	end
end)

-- ============ what arrives outside a race ============
local function visitWords(data: any): string
	local day = data.daily :: number
	local visit, after = Rewards.visit(day), Rewards.visit(day + 1)
	local paint, finish = Rivals.prizeById[visit.paint or ""], Masks.finishById[visit.finish or ""]
	local got = {}
	local masks = data.masks or {}
	local mask = Masks.byId[masks[1] or ""]
	if #masks > 1 then
		table.insert(got, ("%d new masks"):format(#masks))
	elseif mask then
		table.insert(got, ("the %s mask"):format((mask.name:gsub("^The ", ""))))
	end
	if paint then
		table.insert(got, paint.name .. " paint" .. (paint.extra and (" with the %s"):format(paint.extra) or ""))
	end
	if finish then
		table.insert(got, ("the %s mask finish"):format(finish.name))
	end
	local text = ("Day %d: +%s coins"):format(day, K.comma(data.coins or 0)) .. (#got > 0 and (", %s!"):format(table.concat(got, ", ")) or ".")
	if (data.gifts or 0) > 0 then
		text ..= (" Gifts you left behind: +%s."):format(K.comma(data.gifts))
	end
	-- something to come back for
	local nextMask = Masks.byId[after.mask or ""]
	local nextPaint, nextFinish = Rivals.prizeById[after.paint or ""], Masks.finishById[after.finish or ""]
	if nextMask and not K.json(player:GetAttribute("MasksJson"))[nextMask.id] then
		return text .. (" Tomorrow: %s, a new mask!"):format(nextMask.name)
	elseif nextPaint then
		return text .. (" Tomorrow: %s paint!"):format(nextPaint.name)
	elseif nextFinish then
		return text .. (" Tomorrow: the %s mask finish!"):format(nextFinish.name)
	end
	return text .. (" Tomorrow: +%d."):format(after.coins)
end
local function giftWords(data: any): string?
	if data.daily then
		return visitWords(data)
	end
	local finish, masks = Masks.finishById[data.finishId or ""], data.masks or {}
	local mask = Masks.byId[masks[1] or ""]
	if finish then
		return ("New mask finish: %s!"):format(finish.name)
	elseif (data.gifts or 0) > 0 then
		return ("Gifts collected: +%s coins!"):format(K.comma(data.gifts))
	elseif #masks > 1 then -- a regular's first visit since there are masks
		return ("%d masks are waiting for you. %s in a race!"):format(#masks, maskKey())
	elseif mask then
		return ("New mask: %s! %s in a race."):format(mask.name, maskKey())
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
		-- the first day's welcome comes with the first result: let that be told first
		local mine, since = token, os.clock()
		while open and not told and token == mine and os.clock() - since < 15 do
			task.wait(0.1)
		end
		if not Director.toast(text) then
			Bus.fire("toast", text)
		end
	end
end)
