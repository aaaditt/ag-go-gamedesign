--!strict
-- The yard's screen: one big fairground sign that names the next event and starts exactly
-- that one, with what to aim for above it. Jobs, gifts and the calendar are in RewardsUI.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Challenges = require(Shared:WaitForChild("Challenges"))
local Course = require(Shared:WaitForChild("Course"))
local Goals = require(Shared:WaitForChild("Goals"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local enterPlay = remotes:WaitForChild("EnterPlay") :: RemoteEvent
local selectTrack = remotes:WaitForChild("SelectTrack") :: RemoteEvent
local rewardRemote = remotes:WaitForChild("RewardFx") :: RemoteEvent

local gui = K.screen("Yard", 2)
local inPlay = false
-- on foot, with nothing in front: neither the title's flight nor the shutters
local function onShow(): boolean
	return not inPlay and not player:GetAttribute("Arriving") and not player:GetAttribute("Covered")
end

-- ============ which event ============
-- The same rule as NEXT on the results card: what follows the event you last finished. Before
-- the first one of a visit it carries on from the course the save remembers.
local lastDone: string? = nil
rewardRemote.OnClientEvent:Connect(function(data: any)
	if type(data) == "table" and data.finish and Challenges.byId[data.id] then
		lastDone = data.id
	end
end)
local function mayEnter(def: Challenges.ChallengeDef): boolean -- what the server will ask
	return player:GetAttribute("AdminUnlockAll") == true
		or (Tracks.openTo(def.trackId, (player:GetAttribute("TotalStars") :: number?) or 0) and Challenges.rated(def, (player:GetAttribute("Rating") :: number?) or 0))
end
local function nextUp(): Challenges.ChallengeDef
	local from = Challenges.ladderFor(Course.idOf(player))[1]
	if not lastDone and mayEnter(from) and (K.json(player:GetAttribute("StarsJson"))[from.id] or 0) == 0 then
		return from
	end
	-- A Showdown rematch may ask for a better rig than the one now fitted: the server would
	-- refuse it and start something else, so the sign never names what may not be entered.
	local def = Goals.nextEvent(player, lastDone or from.id)
	if def and mayEnter(def) then
		return def
	end
	-- three stars in everything, say: this course's Grand Race again
	return mayEnter(from) and from or Challenges.ladderFor(Tracks.DEFAULT)[1]
end

-- ============ race sign ============
local SIGN_W, SIGN_H = 440, 96
local named = nextUp() -- what the sign says, and so what it starts
local going = false
local queueDraw: () -> ()
-- The order matters. The event list picks a course's first event whenever it finds itself on
-- another course than its chosen event, so the course has to have changed on this machine
-- before the event is chosen, and both before the rig is asked for.
local function start(def: Challenges.ChallengeDef)
	local elsewhere = def.trackId ~= Course.idOf(player)
	Bus.fire("travel", "course", def.trackId, elsewhere and 4 or nil)
	task.wait(0.26) -- the shutters close first, so nobody sees the jump
	if elsewhere then
		selectTrack:FireServer(def.trackId)
		local till = os.clock() + 3
		while Course.idOf(player) ~= def.trackId do
			if os.clock() > till then -- refused, or no answer: better nothing than another event
				Bus.fire("toast", "Couldn't get to that course. Try once more.")
				return
			end
			task.wait()
		end
	end
	Bus.fire("pickEvent", def) -- the event list picks it and sends SetChallenge
	enterPlay:FireServer()
end
local RACE_AT = UDim2.new(0.5, 0, 1, -20)
local race = K.button(gui, "", UDim2.fromOffset(SIGN_W, SIGN_H), RACE_AT, K.CORAL, function()
	if going then
		return
	end
	going = true
	start(named)
	task.wait(1)
	going = false
	queueDraw() -- the yard again, if the trip came to nothing
end)
race.AnchorPoint = Vector2.new(0.5, 1)
K.fit(race)
K.edge(race, 5)
-- bulbs along the top and back along the bottom, like a fairground front; the light runs round
local LIT, UNLIT = Color3.fromRGB(255, 240, 186), Color3.fromRGB(176, 84, 52)
local bulbs: { Frame } = {}
for i = 0, 23 do
	local top = i < 12
	local x = top and i or 23 - i
	bulbs[i + 1] = K.shape(race, 20 + x * (SIGN_W - 40) / 11, top and 11 or SIGN_H - 14, 8, 8, UNLIT, 4)
end
task.spawn(function()
	local lit = 0
	while true do
		task.wait(0.14)
		if gui.Enabled then
			lit += 1
			for i, bulb in bulbs do
				bulb.BackgroundColor3 = (i - lit) % 3 == 0 and UNLIT or LIT
			end
		end
	end
end)
-- it breathes: a warm ring that swells and fades. (Scaling the sign itself would redraw its
-- lettering at a new size every frame.)
local halo = K.frame(race, UDim2.new(1, 14, 1, 14), UDim2.fromOffset(-7, -7))
K.corner(halo, 14)
local glow = K.new("UIStroke", { Color = Color3.fromRGB(255, 214, 130), Thickness = 2, Transparency = 0.25 }, halo) :: UIStroke
TweenService:Create(glow, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Thickness = 12, Transparency = 0.85 }):Play()
K.stripes(race, K.CREAM, 0.07, 12, 8)
K.wiggleOn(race, K.medal(race, "flag", 62, UDim2.fromOffset(52, 47), K.TEAL))
do -- where to, on a dark strip
	local strip = K.frame(race, UDim2.new(1, -110, 0, 28), UDim2.fromOffset(92, 51), K.CORAL:Lerp(K.INK, 0.65), 6)
	strip.BackgroundTransparency = 0.25
end
local raceText = K.text(race, "", 34, { Position = UDim2.fromOffset(98, 14), Size = UDim2.new(1, -116, 0, 38), FontFace = K.DISPLAY })
local raceWhere = K.text(race, "", 22, { Position = UDim2.fromOffset(100, 51), Size = UDim2.new(1, -126, 0, 27), FontFace = K.BODY_BOLD, TextTruncate = Enum.TextTruncate.AtEnd })
-- What to aim for, just above the sign. When it is a part you can pay for, the line is a
-- button to the Workshop (which opens at that same part), with a small arrow to say so.
local GOAL_H, FINGER = 36, 44 -- the line itself, and the least a thumb can hit on the screen
local buyable = false
local goal = K.new("TextButton", { AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(0, GOAL_H), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Active = false, Selectable = false }, gui) :: TextButton
local goalRow = K.list(goal, 10, Enum.FillDirection.Horizontal)
goalRow.VerticalAlignment = Enum.VerticalAlignment.Bottom
-- the words stand on a dark plate of their own; the button may reach higher, for a thumb
local PLAQUE = 0.12
local goalText = K.text(goal, "", 22, { Size = UDim2.fromOffset(0, GOAL_H), AutomaticSize = Enum.AutomaticSize.X, FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Center, BackgroundColor3 = K.INK, BackgroundTransparency = PLAQUE })
K.corner(goalText, 9)
K.new("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) }, goalText)
local plaqueRim = K.new("UIStroke", { Color = K.BRASS, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, goalText) :: UIStroke
local goalEdge = K.new("UIStroke", { Color = K.INK, Thickness = 2 }, goalText) :: UIStroke
local goalArrow = K.frame(goal, UDim2.fromOffset(18, GOAL_H), UDim2.new())
goalArrow.LayoutOrder = 1
goalArrow.Visible = false
for _, s in { -1, 1 } do
	local leg = K.shape(goalArrow, 9, GOAL_H / 2 + 1 + s * 4, 15, 5, K.BRASS, 2, -s * 45)
	K.new("UIStroke", { Color = K.INK, Thickness = 2 }, leg)
end
K.wiggleOn(goal, goalArrow)
goal.Activated:Connect(function()
	if buyable and not going then
		Bus.fire("uiClick")
		Bus.fire("openGarage")
	end
end)
K.fit(goal)
local function placeGoal() -- just above the sign, whatever size the sign is
	goal.Position = UDim2.new(0.5, 0, 1, -28 - race.AbsoluteSize.Y)
	-- it grows upwards only: the words stay where they are and RACE is never covered
	local scale = goal:FindFirstChildOfClass("UIScale") :: UIScale
	goal.Size = UDim2.fromOffset(0, buyable and math.max(math.ceil(FINGER / scale.Scale), GOAL_H) or GOAL_H)
end
race:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeGoal)
;(goal:FindFirstChildOfClass("UIScale") :: UIScale):GetPropertyChangedSignal("Scale"):Connect(placeGoal)
placeGoal()
local function drawRace()
	if going then
		return -- the sign keeps the name it was pressed with
	end
	local new = K.json(player:GetAttribute("SettingsJson")).tutorialDone ~= true
	named = nextUp()
	raceText.Text = new and "FIRST RACE" or "RACE"
	raceWhere.Text = ("%s, %s"):format(Tracks.byId[named.trackId].name, named.name)
	goalText.Text = new and "Roll down the hill. Be first to the bottom. That's the job." or Goals.line(player)
	local part = not new and Goals.nextPart(player) or nil -- the part that line names
	buyable = part ~= nil and part.cost <= ((player:GetAttribute("Coins") :: number?) or 0)
	goal.Active, goal.Selectable, goalArrow.Visible = buyable, buyable, buyable
	placeGoal()
end

local queued = false
function queueDraw() -- the server sets several of these together
	if queued then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		drawRace()
	end)
end
for _, attr in { "SettingsJson", "CourseId", "TotalStars", "StarsJson", "Rating", "Coins", "OwnedJson", "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(attr):Connect(queueDraw)
end
drawRace()

-- the d-pad steps from walking onto the buttons; B steps back off
local DPAD = { [Enum.KeyCode.DPadUp] = true, [Enum.KeyCode.DPadDown] = true, [Enum.KeyCode.DPadLeft] = true, [Enum.KeyCode.DPadRight] = true }
UserInputService.InputBegan:Connect(function(input)
	if DPAD[input.KeyCode] and gui.Enabled and not K.menuOpen() and not GuiService.SelectedObject then
		GuiService.SelectedObject = race
	end
end)

-- ============ coming and going ============
-- The sign rises when the yard first comes into view, and again each time the shutters open
-- on it.
local shown = false
local function update()
	local now = onShow()
	gui.Enabled = not inPlay and not player:GetAttribute("Arriving")
	if now == shown then
		return
	end
	shown = now
	if now then
		drawRace()
		race.Position = RACE_AT + UDim2.fromOffset(0, 190)
		K.spring(race, 0.45, { Position = RACE_AT })
		goalText.TextTransparency, goalEdge.Transparency = 1, 1
		goalText.BackgroundTransparency, plaqueRim.Transparency = 1, 1
		K.tween(goalText, 0.6, { TextTransparency = 0, BackgroundTransparency = PLAQUE })
		K.tween(goalEdge, 0.6, { Transparency = 0 })
		K.tween(plaqueRim, 0.6, { Transparency = 0 })
	end
end
Bus.on("playMode", function(on: boolean)
	inPlay = on
	update()
end)
for _, attr in { "Arriving", "Covered" } do
	player:GetAttributeChangedSignal(attr):Connect(update)
end
update()
