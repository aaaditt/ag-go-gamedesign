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
local W, H, CARD_W, CARD_H = 756, 450, 230, 310
local panel = K.panel(gui, UDim2.fromOffset(W, H), UDim2.fromScale(0.5, 0.48))
panel.AnchorPoint = Vector2.new(0.5, 0.5)
HudKit.fit(panel, 24)
local panelGlide = HudKit.glide(panel, UDim2.fromScale(0, 1.1))
local heading = K.text(panel, "", 32, { Position = UDim2.fromOffset(24, 12), Size = UDim2.fromOffset(560, 42), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local timer = K.text(panel, "", 38, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -26, 0, 10), Size = UDim2.fromOffset(90, 46), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Right })
local caption = K.text(panel, "", 21, { Position = UDim2.new(0, 24, 1, -58), Size = UDim2.new(1, -200, 0, 44), TextColor3 = K.SAND, TextWrapped = true })
local leave = K.button(panel, "LEAVE", UDim2.fromOffset(130, 46), UDim2.new(1, -24, 1, -14), K.INK3, function()
	voteRemote:FireServer("leave")
end)
leave.AnchorPoint = Vector2.new(1, 1)
HudKit.squash(leave)

type Card = { button: TextButton, head: Frame, name: TextLabel, world: TextLabel, double: TextLabel, votes: TextLabel, faces: Frame, sketch: CoursePreview.Sketch, ring: UIStroke }
local cards: { Card } = {}
local options: { string } = {}

local function vote(i: number)
	if phase == "vote" and options[i] then
		voteRemote:FireServer("vote", i)
	end
end
for i = 1, 3 do
	local b = K.button(panel, "", UDim2.fromOffset(CARD_W, CARD_H), UDim2.fromOffset(24 + (i - 1) * (CARD_W + 9), 66), K.INK2, function()
		vote(i)
	end)
	HudKit.squash(b)
	local head = K.frame(b, UDim2.new(1, -8, 0, 92), UDim2.fromOffset(4, 4), K.INK3, 7)
	local ring = K.new("UIStroke", { Color = K.BRASS, Thickness = 5, Enabled = false }, head)
	cards[i] = {
		button = b,
		head = head,
		ring = ring,
		sketch = CoursePreview.sketch(b, 18, 106, CARD_W - 36, 78, 4),
		name = K.text(head, "", 26, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 56), FontFace = K.DISPLAY, TextWrapped = true }),
		world = K.text(head, "", 18, { Position = UDim2.fromOffset(12, 62), Size = UDim2.new(1, -24, 0, 24), FontFace = K.BODY_BOLD }),
		double = K.text(b, "DOUBLE COINS", 18, { Position = UDim2.fromOffset(12, 196), Size = UDim2.fromOffset(130, 28), BackgroundTransparency = 0, BackgroundColor3 = K.CORAL, FontFace = K.DISPLAY, TextXAlignment = CENTER, Visible = false }),
		votes = K.text(b, "", 22, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 194), Size = UDim2.fromOffset(80, 30), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Right }),
		faces = K.frame(b, UDim2.new(1, -20, 0, 80), UDim2.fromOffset(11, 228)),
	}
	K.corner(cards[i].double, 6)
	K.new("UIGridLayout", { CellSize = UDim2.fromOffset(36, 36), CellPadding = UDim2.fromOffset(9, 7), SortOrder = Enum.SortOrder.LayoutOrder }, cards[i].faces)
end

local WHY = {
	votes = "Most votes.",
	tie = "A tie, so the course was drawn at random.",
	nobody = "Nobody voted, so the course was drawn at random.",
	rematch = "Rematch!",
}

local function deselect(inside: GuiObject)
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(inside) then
		GuiService.SelectedObject = nil
	end
end

local function drawVote(data: any)
	local picked = data.phase == "picked"
	options = data.options
	local mine, voted = 0, 0
	for _, voter in data.voters do
		voted += voter.choice > 0 and 1 or 0
		if voter.id == player.UserId then
			mine = voter.choice
		end
	end
	for i, card in cards do
		local id = options[i]
		local def = id and Tracks.byId[id]
		card.button.Visible = def ~= nil
		if not def then
			continue
		end
		local world = Tracks.WORLDS[def.world]
		local won = picked and id == data.picked
		local dull = picked and not won
		card.name.Text = def.name
		card.sketch.show(id)
		card.world.Text = world.name
		card.head.BackgroundColor3 = world.color:Lerp(K.INK, dull and 0.8 or 0.35)
		card.button.BackgroundColor3 = i == mine and K.TEAL:Lerp(K.INK, 0.35) or K.INK2
		card.ring.Enabled = won
		card.double.Visible = workspace:GetAttribute("WeeklyCourse") == id
		K.clear(card.faces)
		local n = 0
		for order, voter in data.voters do
			if voter.choice == i then
				n += 1
				face(card.faces, voter.id, 36, K.CREAM, order)
			end
		end
		card.votes.Text = n > 0 and ("%d %s"):format(n, n == 1 and "vote" or "votes") or ""
	end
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
		if mine == 0 and not Prompts.onTouch() and UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad then
			caption.Text ..= " Click one, or press 1, 2 or 3."
		end
	end
end

local KEYS = { [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3 }
UserInputService.InputBegan:Connect(function(input, processed)
	local i = KEYS[input.KeyCode]
	if i and not processed then
		vote(i)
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
	if endsAt then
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
	joinRemote:FireServer()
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
