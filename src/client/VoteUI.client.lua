--!strict
-- Group races on screen: the vote at the gate, "again?" after the race, and a small sign
-- in the yard that says when the next one starts. It only shows what MultiplayerService
-- sends and passes on what is pressed; the server decides.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local CoursePreview = require(script.Parent:WaitForChild("CoursePreview"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local voteRemote = remotes:WaitForChild("GroupVote") :: RemoteEvent
local joinRemote = remotes:WaitForChild("JoinMpQueue") :: RemoteEvent

local CENTER = Enum.TextXAlignment.Center
local phase = "none" -- none, vote, picked, again
local endsAt: number? = nil -- server time
local playing = false

local function secondsLeft(at: number): number
	return math.max(math.ceil(at - workspace:GetServerTimeNow()), 0)
end

-- a round portrait; `ring` shows what they chose
local function face(parent: Instance, id: number, px: number, ring: Color3, order: number)
	local f = K.new("ImageLabel", {
		Size = UDim2.fromOffset(px, px),
		BackgroundColor3 = K.INK3,
		Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48"):format(id),
		LayoutOrder = order,
	}, parent)
	K.corner(f, px)
	K.new("UIStroke", { Color = ring, Thickness = id == player.UserId and 4 or 2 }, f)
end

local gui = K.screen("GroupVote", 17) -- over the results, under the menus

-- ============ the vote ============
-- Up to six cards, three to a row, and SURPRISE ME beside them. With three or fewer there is
-- one row of taller cards, which also say what the course is about.
local SURPRISE = "surprise" -- what the server calls it
local MOST = 6
local W, H, H_ONE = 1120, 528, 423 -- H_ONE: with a single row
local CARD_W, GAP, TOP = 278, 13, 60
local GRID_W = CARD_W * 3 + GAP * 2
local PIC_H = 152
local SIDE_W = 196
local panel = K.panel(gui, UDim2.fromOffset(W, H), UDim2.fromScale(0.5, 0.49))
panel.AnchorPoint = Vector2.new(0.5, 0.5)
HudKit.fit(panel, 24)
local panelGlide = HudKit.glide(panel, UDim2.fromScale(0, 1.1))
local heading = K.text(panel, "", 34, { Position = UDim2.fromOffset(24, 9), Size = UDim2.fromOffset(GRID_W, 44), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local timer = K.text(panel, "", 42, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -26, 0, 7), Size = UDim2.fromOffset(90, 48), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Right })
local caption = K.text(panel, "", 22, { Position = UDim2.new(0, 24, 1, -50), Size = UDim2.fromOffset(GRID_W, 40), TextColor3 = K.SAND, TextTruncate = Enum.TextTruncate.AtEnd })
local leave = K.button(panel, "LEAVE", UDim2.fromOffset(SIDE_W, 48), UDim2.new(1, -24, 1, -14), K.INK3, function()
	voteRemote:FireServer("leave")
end)
leave.AnchorPoint = Vector2.new(1, 1)
HudKit.squash(leave)

-- who voted for this: faces in a row, closer together the more there are
type Votes = { row: Frame, list: UIListLayout, room: number, count: TextLabel }
local FACE = 30
local function votesIn(parent: Instance, x: number, y: number, room: number, count: TextLabel): Votes
	local row = K.frame(parent, UDim2.fromOffset(room, FACE + 4), UDim2.fromOffset(x, y))
	local list = K.list(row, 5, Enum.FillDirection.Horizontal)
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	return { row = row, list = list, room = room, count = count }
end
local function drawVotes(v: Votes, voters: { any }, choice: string)
	K.clear(v.row)
	local n = 0
	for order, voter in voters do
		if voter.choice == choice then
			n += 1
			face(v.row, voter.id, FACE, K.CREAM, order)
		end
	end
	v.list.Padding = UDim.new(0, n > 1 and math.min(5, math.floor((v.room - FACE) / (n - 1)) - FACE) or 5)
	v.count.Text = n > 0 and ("%d %s"):format(n, n == 1 and "vote" or "votes") or ""
end

type Card = {
	button: TextButton,
	picture: CoursePreview.Picture,
	band: Frame,
	name: TextLabel,
	world: TextLabel,
	level: Frame,
	wild: Frame,
	news: TextLabel,
	key: TextLabel,
	hook: TextLabel,
	votes: Votes,
	ring: UIStroke,
	shows: string,
}
local cards: { Card } = {}
local options: { string } = {}

local function vote(choice: string?)
	if phase == "vote" and choice then
		voteRemote:FireServer("vote", choice)
	end
end
-- the number to press, on a corner of the card; only for a keyboard
local function keyCap(parent: Instance, word: string, x: number): TextLabel
	local cap = K.text(parent, word, 20, { Position = UDim2.fromOffset(x, 10), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 0, BackgroundColor3 = K.CREAM, FontFace = K.DISPLAY, TextColor3 = K.INK, TextXAlignment = CENTER })
	K.corner(cap, 6)
	return cap
end
for i = 1, MOST do
	local b = K.button(panel, "", UDim2.fromOffset(CARD_W, 200), UDim2.fromOffset(24, TOP), K.INK2, function()
		vote(options[i])
	end)
	HudKit.squash(b) -- from here on it is placed by its middle
	local picture = CoursePreview.picture(b, 4, 4, CARD_W - 8, PIC_H, { foot = 56, line = 4, most = 44, radius = 6 })
	local ring = K.new("UIStroke", { Color = K.BRASS, Thickness = 6, Enabled = false }, picture.frame) :: UIStroke
	local band = K.frame(b, UDim2.fromOffset(CARD_W - 8, 56), UDim2.fromOffset(4, PIC_H - 52), K.INK)
	band.BackgroundTransparency = 0.18
	local wild = K.frame(b, UDim2.fromOffset(CARD_W - 50, 28), UDim2.fromOffset(10, 10))
	K.list(wild, 5, Enum.FillDirection.Horizontal)
	local news = K.text(b, "", 19, { Position = UDim2.fromOffset(10, 43), Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0, FontFace = K.DISPLAY, Visible = false })
	K.corner(news, 6)
	K.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, news)
	local count = K.text(b, "", 21, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -9), Size = UDim2.fromOffset(70, 30), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Right })
	local votes = votesIn(b, 11, 0, CARD_W - 104, count)
	votes.row.Position = UDim2.new(0, 11, 1, -43)
	cards[i] = {
		button = b,
		picture = picture,
		band = band,
		ring = ring,
		name = K.text(band, "", 25, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 0, 32), FontFace = K.DISPLAY, TextTruncate = Enum.TextTruncate.AtEnd }),
		world = K.text(band, "", 20, { Position = UDim2.fromOffset(10, 29), Size = UDim2.new(1, -110, 0, 24), FontFace = K.BODY_BOLD }),
		level = K.frame(band, UDim2.fromOffset(81, 13), UDim2.new(1, -92, 0, 35)),
		wild = wild,
		news = news,
		key = keyCap(b, tostring(i), CARD_W - 38),
		hook = K.text(b, "", 21, { Position = UDim2.fromOffset(12, PIC_H + 10), Size = UDim2.fromOffset(CARD_W - 24, 92), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top }),
		votes = votes,
		shows = "",
	}
end

local surprise = K.button(panel, "", UDim2.fromOffset(SIDE_W, 280), UDim2.fromOffset(W - 24 - SIDE_W, TOP), K.INK3, function()
	vote(SURPRISE)
end)
HudKit.squash(surprise)
local question = K.text(surprise, "?", 88, { Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, 0, 0, 100), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = CENTER })
K.wiggleOn(surprise, question)
K.text(surprise, "SURPRISE ME", 28, { Position = UDim2.fromOffset(0, 100), Size = UDim2.new(1, 0, 0, 36), FontFace = K.DISPLAY, TextXAlignment = CENTER })
local surpriseWords = K.text(surprise, "", 20, { Position = UDim2.fromOffset(12, 136), Size = UDim2.new(1, -24, 0, 56), TextWrapped = true, TextXAlignment = CENTER, TextYAlignment = Enum.TextYAlignment.Top })
local surpriseCount = K.text(surprise, "", 21, { Position = UDim2.new(0, 12, 1, -78), Size = UDim2.new(1, -24, 0, 28), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = CENTER })
local surpriseVotes = votesIn(surprise, 14, 0, SIDE_W - 28, surpriseCount)
surpriseVotes.row.Position = UDim2.new(0, 14, 1, -48)
surpriseVotes.list.HorizontalAlignment = Enum.HorizontalAlignment.Center
local surpriseKey = keyCap(surprise, "0", SIDE_W - 38)
local surpriseRing = K.new("UIStroke", { Color = K.BRASS, Thickness = 6, Enabled = false }, K.frame(surprise, UDim2.new(1, -8, 1, -8), UDim2.fromOffset(4, 4))) :: UIStroke

-- Where the cards go: 1 to 3 in one row, 4 as two and two, 5 as three and two, 6 in full rows.
local laid = 0
local function layOut(n: number)
	if n == laid or n == 0 then
		return
	end
	laid = n
	local rows = n > 3 and 2 or 1
	local high = rows == 1 and H_ONE or H
	local across = n == 4 and 2 or 3
	local cardH = (high - TOP - 51 - (rows - 1) * GAP) / rows
	panel.Size = UDim2.fromOffset(W, high)
	for i, card in cards do
		local row = (i - 1) // across
		local inRow = math.min(n - row * across, across)
		local left = 24 + (GRID_W - inRow * CARD_W - (inRow - 1) * GAP) / 2
		card.button.Size = UDim2.fromOffset(CARD_W, cardH)
		card.button.Position = UDim2.fromOffset(left + (i - 1) % across * (CARD_W + GAP) + CARD_W / 2, TOP + row * (cardH + GAP) + cardH / 2)
		card.hook.Visible = rows == 1
	end
	local sideH = high - TOP - 74
	surprise.Size = UDim2.fromOffset(SIDE_W, sideH)
	surprise.Position = UDim2.fromOffset(W - 24 - SIDE_W / 2, TOP + sideH / 2)
end

local WHY = {
	votes = "Most votes.",
	tie = "A tie, so the course was drawn at random.",
	nobody = "Nobody voted, so the course was drawn at random.",
	surprise = "Surprise!",
	rematch = "Rematch!",
}

local function deselect(inside: GuiObject)
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(inside) then
		GuiService.SelectedObject = nil
	end
end

local function mayRace(id: string): boolean
	return player:GetAttribute("AdminUnlockAll") == true or Tracks.openTo(id, (player:GetAttribute("TotalStars") :: number?) or 0)
end

local function drawCard(card: Card, id: string)
	local def = Tracks.byId[id]
	local world = Tracks.WORLDS[def.world]
	card.shows = id
	card.name.Text = def.name
	card.world.Text = world.name
	card.world.TextColor3 = world.color:Lerp(K.CREAM, 0.55)
	card.band.BackgroundColor3 = world.color:Lerp(K.INK, 0.78)
	card.hook.Text = def.hook
	card.picture.show(id)
	CoursePreview.badges(card.wild, id, 2, 28)
	CoursePreview.level(card.level, id, 13)
end

local lastVote: any = nil
local function drawVote(data: any)
	lastVote = data
	local picked = data.phase == "picked"
	local keyboard = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	options = data.options
	local mine, voted = "", 0
	for _, voter in data.voters do
		voted += voter.choice ~= "" and 1 or 0
		if voter.id == player.UserId then
			mine = voter.choice
		end
	end
	layOut(math.min(#options, MOST))
	for i, card in cards do
		local id = options[i]
		card.button.Visible = id ~= nil and Tracks.byId[id] ~= nil
		if not card.button.Visible then
			if GuiService.SelectedObject == card.button then
				K.select(cards[1].button) -- it has just gone
			end
			continue
		end
		if card.shows ~= id then
			drawCard(card, id)
		end
		local won = picked and id == data.picked
		card.picture.dim(picked and not won)
		card.ring.Enabled = won or (not picked and id == mine)
		card.ring.Color = won and K.BRASS or K.CREAM
		card.button.BackgroundColor3 = id == mine and K.TEAL:Lerp(K.INK, 0.35) or K.INK2
		card.key.Visible = keyboard and not picked
		local weekly = workspace:GetAttribute("WeeklyCourse") == id
		card.news.Visible = weekly or not mayRace(id)
		card.news.Text = weekly and "DOUBLE COINS" or "NEW TO YOU" -- a friend has it open
		card.news.BackgroundColor3 = weekly and K.CORAL or K.TEAL
		drawVotes(card.votes, data.voters, id)
	end
	drawVotes(surpriseVotes, data.voters, SURPRISE)
	surprise.Visible = data.why ~= "rematch"
	surprise.BackgroundColor3 = mine == SURPRISE and K.TEAL:Lerp(K.INK, 0.35) or K.INK3
	surpriseRing.Enabled = (picked and data.why == "surprise") or (not picked and mine == SURPRISE)
	surpriseRing.Color = picked and K.BRASS or K.CREAM
	surpriseWords.Text = ("Any one of these %d, at random"):format(#options)
	surpriseKey.Visible = keyboard and not picked
	leave.Visible = not picked
	if picked then
		local def = Tracks.byId[data.picked]
		heading.Text = def and def.name:upper() or "GET READY"
		caption.Text = (WHY[data.why] or "") .. " " .. (def and def.hook or "Get ready.")
	else
		heading.Text = "VOTE FOR A COURSE"
		if #data.voters == 1 then
			caption.Text = "Just you so far. Rivals fill the empty places."
		else
			caption.Text = ("%d of %d racers have voted."):format(voted, #data.voters)
		end
		if mine == "" then
			caption.Text ..= keyboard and (" Click one, or press 1 to %d. 0 is a surprise."):format(#options)
				or Prompts.onTouch() and " Tap the one you want."
				or " Pick one and press A."
		end
	end
end

local KEYS = {
	[Enum.KeyCode.Zero] = 0, [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5, [Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.KeypadZero] = 0, [Enum.KeyCode.KeypadOne] = 1, [Enum.KeyCode.KeypadTwo] = 2, [Enum.KeyCode.KeypadThree] = 3,
	[Enum.KeyCode.KeypadFour] = 4, [Enum.KeyCode.KeypadFive] = 5, [Enum.KeyCode.KeypadSix] = 6,
}
local DPAD = { [Enum.KeyCode.DPadUp] = true, [Enum.KeyCode.DPadDown] = true, [Enum.KeyCode.DPadLeft] = true, [Enum.KeyCode.DPadRight] = true }
UserInputService.InputBegan:Connect(function(input, processed)
	if phase ~= "vote" or K.menuOpen() then
		return -- a menu lies over the cards: nobody means them
	end
	local i = KEYS[input.KeyCode]
	if i and not processed then
		vote(i == 0 and SURPRISE or options[i])
	elseif DPAD[input.KeyCode] and not GuiService.SelectedObject then
		K.select(cards[1].button) -- B let go of the cards; this takes hold again
	end
end)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	if lastVote and (phase == "vote" or phase == "picked") then
		drawVote(lastVote)
	end
end)

-- ============ again? ============
local again = K.panel(gui, UDim2.fromOffset(372, 186), UDim2.new())
K.fit(again)
local againGlide = HudKit.glide(again, UDim2.fromScale(0, 0.6))
-- between the times board and the results card; on a small screen there is no room there,
-- so over the board
local function placeAgain()
	local cam = workspace.CurrentCamera
	local narrow = cam ~= nil and cam.ViewportSize.X < 1000
	again.AnchorPoint = Vector2.new(narrow and 0 or 0.5, 1)
	againGlide.moveTo(narrow and UDim2.new(0, 24, 1, -10) or UDim2.new(0.4, 0, 1, -16))
end
placeAgain()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeAgain)
end
local againHead = K.text(again, "RACE TOGETHER AGAIN?", 24, { Position = UDim2.fromOffset(18, 8), Size = UDim2.new(1, -70, 0, 32), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local no = K.button(again, "X", UDim2.fromOffset(40, 36), UDim2.new(1, -54, 0, 8), K.INK3, function()
	voteRemote:FireServer("answer", "no")
end)
no.TextSize = 20
local rematch = K.button(again, "REMATCH", UDim2.fromOffset(164, 60), UDim2.fromOffset(16, 46), K.CORAL, function()
	voteRemote:FireServer("answer", "rematch")
end)
local onward = K.button(again, "NEXT COURSE", UDim2.fromOffset(164, 60), UDim2.fromOffset(192, 46), K.TEAL, function()
	voteRemote:FireServer("answer", "next")
end)
rematch.TextSize, onward.TextSize = 25, 25
for _, b in { no, rematch, onward } do
	HudKit.squash(b)
end
local mates = K.frame(again, UDim2.fromOffset(340, 32), UDim2.fromOffset(18, 116))
local matesList = K.list(mates, 9, Enum.FillDirection.Horizontal)
matesList.VerticalAlignment = Enum.VerticalAlignment.Center
local status = K.text(again, "", 19, { Position = UDim2.fromOffset(18, 152), Size = UDim2.new(1, -36, 0, 26), FontFace = K.BODY_BOLD, TextColor3 = K.SAND })

local stillOut = 0
local answered = false
local function drawStatus()
	if endsAt and stillOut > 0 then
		status.Text = (answered and "%d still racing. We go in %d s at most" or "%d still racing. %d s to decide"):format(stillOut, secondsLeft(endsAt))
	elseif endsAt then
		status.Text = (answered and "Starting in %d s at the latest" or "%d s to decide"):format(secondsLeft(endsAt))
	elseif stillOut > 0 then
		status.Text = ("Waiting for %d still racing"):format(stillOut)
	else
		status.Text = ""
	end
end
local function drawAgain(data: any)
	stillOut = data.racing
	local mine = ""
	K.clear(mates)
	for i, mate in data.mates do
		local ring = K.SAND
		if mate.answer == "rematch" then
			ring = K.CORAL
		elseif mate.answer == "next" then
			ring = K.TEAL
		end
		face(mates, mate.id, 30, ring, i)
		if mate.id == player.UserId then
			mine = mate.answer
		end
	end
	answered = mine ~= ""
	-- what I chose stays bright, the other steps back
	rematch.BackgroundColor3 = mine == "next" and K.INK3 or K.CORAL
	onward.BackgroundColor3 = mine == "rematch" and K.INK3 or K.TEAL
	againHead.Text = answered and "YOU'RE IN" or "RACE TOGETHER AGAIN?"
	drawStatus()
end

-- ============ the sign in the yard ============
local sign = K.panel(gui, UDim2.fromOffset(440, 66), UDim2.new(0.5, 0, 0, 10))
sign.AnchorPoint = Vector2.new(0.5, 0)
HudKit.fit(sign, 330)
local signGlide = HudKit.glide(sign, UDim2.fromOffset(0, -190))
K.icon(sign, "people", 34, UDim2.fromOffset(20, 16), K.BRASS)
local signText = K.text(sign, "", 21, { Position = UDim2.fromOffset(68, 5), Size = UDim2.new(1, -192, 1, -10), FontFace = K.BODY_BOLD, TextWrapped = true })
K.button(sign, "JOIN", UDim2.fromOffset(100, 46), UDim2.new(1, -118, 0, 9), K.CORAL, function()
	joinRemote:FireServer(true) -- pressed, so it counts even just after leaving
end)
local function drawSign()
	local at = workspace:GetAttribute("GroupRaceAt") :: number?
	local on = (workspace:GetAttribute("GroupRacesOn") :: number?) or 0
	-- not over the title or the flight into the yard
	local wanted = not playing and not player:GetAttribute("Arriving") and phase == "none" and (at ~= nil or on > 0)
	signGlide.show(wanted)
	if not wanted then
		return
	end
	if at then
		local n = (workspace:GetAttribute("GroupRaceWaiting") :: number?) or 1
		signText.Text = ("Group race in %d s. %d waiting."):format(secondsLeft(at), n)
	else
		signText.Text = "A group race is on. Start the next one!"
	end
end

-- ============ what the server says ============
local lockToken = 0
local LOCK_MOST = 20 -- longer than the server ever waits: 8 s for the slowest course, then 3-2-1
local function unlock()
	lockToken += 1
	Bus.fire("launchLock", false)
end
-- The rig arrives a moment before the countdown does: hold the launcher from here on. The
-- countdown lets go of it; if none comes (we left, or died), so does the timer.
local function lock()
	lockToken += 1
	local mine = lockToken
	Bus.fire("launchLock", true)
	task.delay(LOCK_MOST, function()
		if lockToken == mine then
			unlock()
		end
	end)
end
Bus.on("countGo", function()
	lockToken += 1
end)

voteRemote.OnClientEvent:Connect(function(data: any)
	local was = phase
	phase = data.phase
	endsAt = data.endsAt
	local voting = phase == "vote" or phase == "picked"
	if not voting and (was == "vote" or was == "picked") then
		deselect(panel)
	end
	if was == "again" and phase ~= "again" then
		deselect(again)
	end
	panelGlide.show(voting)
	againGlide.show(phase == "again")
	if voting then
		drawVote(data)
		if was ~= "vote" and was ~= "picked" then
			Bus.fire("voteOpened")
			K.select(cards[1].button)
		end
		if phase == "picked" and was ~= "picked" then
			Bus.fire("votePicked")
			deselect(panel)
		end
	elseif phase == "again" then
		drawAgain(data)
	elseif data.why == "start" then
		K.close() -- whatever they were looking at meanwhile must not cover the countdown
		lock()
	elseif data.why == "missed" then
		Bus.fire("toast", "The group race left without you. Step up for the next one!")
	elseif data.why == "left" then
		Bus.fire("toast", "You left the group race.")
	end
	drawSign()
end)

player:GetAttributeChangedSignal("Arriving"):Connect(drawSign)
Bus.on("playMode", function(on: boolean)
	playing = on
	if not on then
		unlock()
	end
	drawSign()
end)

while true do
	task.wait(0.25)
	if panel.Visible and endsAt then
		local left = secondsLeft(endsAt)
		timer.Text = tostring(left)
		timer.TextColor3 = left <= 3 and K.CORAL or K.CREAM
	end
	if again.Visible then
		drawStatus()
	end
	drawSign()
end
