--!strict
-- Event list for the loaded course, on the right of the start line.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Challenges = require(Shared:WaitForChild("Challenges"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Goals = require(Shared:WaitForChild("Goals"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local setChallengeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetChallenge") :: RemoteEvent

local gui = K.screen("EventList", 1)
local panel = K.frame(gui, UDim2.fromOffset(340, 500), UDim2.new(1, -20, 0.5, 6), K.INK, 16)
panel.AnchorPoint = Vector2.new(1, 0.5)
panel.BackgroundTransparency = 0.06
panel.Visible = false
HudKit.fit(panel, 535) -- the launch controls need the middle
local function small(): boolean -- a phone: one event at a time, in type you can read
	return workspace.CurrentCamera.ViewportSize.Y < 500
end
local title = K.text(panel, "", 28, { Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -32, 0, 36), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextTruncate = Enum.TextTruncate.AtEnd })
local weekly = K.text(panel, "DOUBLE COINS", 15, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(112, 24), BackgroundTransparency = 0, BackgroundColor3 = K.CORAL, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
K.corner(weekly, 6)
local rows = K.frame(panel, UDim2.new(1, -24, 1, -58), UDim2.fromOffset(12, 48))
K.list(rows, 6)

local chosen: string? = nil
local inPlay = false
local showAll = false -- newcomers see one event until they ask for the rest
local NEW = 9 -- stars

local raceOn = false
local kept = false -- picked in the middle of a group race
local function pick(def: Challenges.ChallengeDef)
	chosen = def.id
	if player:GetAttribute("InGroupRace") then
		kept = true -- a group race has its own event; this one waits until it is over
		return
	end
	kept = false
	setChallengeRemote:FireServer(def.id)
	Bus.fire("challenge", def)
end

-- A group race may bring you to a course you haven't opened: only its Grand Race is yours.
local function barred(def: Challenges.ChallengeDef): boolean
	return def.mode ~= "GrandRace" and not Tracks.openTo(def.trackId, (player:GetAttribute("TotalStars") :: number?) or 0)
end
local function mayEnter(def: Challenges.ChallengeDef): boolean
	return player:GetAttribute("AdminUnlockAll") == true or (Challenges.rated(def, (player:GetAttribute("Rating") :: number?) or 0) and not barred(def))
end

-- where a gamepad starts in the list, and comes back to after it is redrawn
local function start(): GuiObject?
	return rows:FindFirstChild("Start", true) :: GuiObject?
end

local draw: () -> ()
local function drawOne(trackId: string, double: boolean)
	local ladder = Challenges.ladderFor(trackId)
	local at = 1
	for i, def in ladder do
		if def.id == chosen then
			at = i
		end
	end
	local def = ladder[at]
	local got = (K.json(player:GetAttribute("StarsJson"))[def.id] :: number?) or 0
	local best = K.json(player:GetAttribute("BestTimesJson"))[def.id]
	local medal = Challenges.medalFor(def, type(best) == "number" and best or nil)
	local par = def.par and def.par[medal + 1]
	local reward = Goals.topReward(def) + (got == 0 and Goals.FIRST_CLEAR or 0)

	local b = K.frame(rows, UDim2.new(1, 0, 0, 340), UDim2.new(), K.INK2, 12)
	K.new("UIStroke", { Color = K.BRASS, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	K.text(b, def.name, 34, { Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -32, 0, 44), FontFace = K.DISPLAY, TextScaled = true })
	K.text(b, K.stars(got, 3), 40, { Position = UDim2.fromOffset(16, 54), Size = UDim2.fromOffset(140, 44), TextColor3 = K.BRASS })
	K.icon(b, "coin", 30, UDim2.new(1, -120, 0, 62))
	K.text(b, K.comma(double and reward * 2 or reward), 32, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 56), Size = UDim2.fromOffset(70, 42), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Right })
	K.text(b, def.blurb, 27, { Position = UDim2.fromOffset(16, 106), Size = UDim2.new(1, -32, 0, 100), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	K.text(b, type(best) == "number" and ("Best %.2f s"):format(best) or "No time yet", 27, { Position = UDim2.fromOffset(16, 214), Size = UDim2.new(1, -32, 0, 36), FontFace = K.BODY_BOLD, TextColor3 = HudKit.MEDALS[medal] or K.SAND })
	K.text(b, par and ("%s: under %.1f s"):format(Challenges.MEDAL_NAMES[medal + 1], par) or "Gold medal won", 27, { Position = UDim2.fromOffset(16, 254), Size = UDim2.new(1, -32, 0, 36), FontFace = K.BODY_BOLD, TextColor3 = HudKit.MEDALS[math.min(medal + 1, 3)] })
	K.text(b, ("Event %d of %d"):format(at, #ladder), 23, { Position = UDim2.fromOffset(16, 298), Size = UDim2.new(1, -32, 0, 32), TextColor3 = K.SAND })

	-- the arrows step over events you can't enter yet
	local function step(by: number)
		local i = at
		repeat
			i = (i + by - 1) % #ladder + 1
		until i == at or mayEnter(ladder[i])
		if i ~= at then
			pick(ladder[i])
		end
		draw()
		K.select(start())
	end
	local bar = K.frame(rows, UDim2.new(1, 0, 0, 84), UDim2.new())
	bar.LayoutOrder = 2
	K.button(bar, "<", UDim2.new(0.5, -5, 1, 0), UDim2.new(), K.INK3, function()
		step(-1)
	end).TextSize = 44
	local onward = K.button(bar, ">", UDim2.new(0.5, -5, 1, 0), UDim2.new(0.5, 5, 0, 0), K.INK3, function()
		step(1)
	end)
	onward.TextSize = 44
	onward.Name = "Start"
end

-- closed cards are 58 high, the chosen one 112: 5 * 58 + 112 + gaps = 432
function draw()
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(rows) then -- it is about to go, and wouldn't let go by itself
		GuiService.SelectedObject = nil
	end
	K.clear(rows)
	local trackId = Course.idOf(player)
	local rating = (player:GetAttribute("Rating") :: number?) or 0
	local stars = K.json(player:GetAttribute("StarsJson"))
	local bests = K.json(player:GetAttribute("BestTimesJson"))
	local double = workspace:GetAttribute("WeeklyCourse") == trackId
	title.Text = Tracks.byId[trackId].name:upper()
	title.Size = UDim2.new(1, double and -146 or -32, 0, 36)
	weekly.Visible = double
	if small() then
		panel.Size = UDim2.fromOffset(340, 500)
		drawOne(trackId, double)
		return
	end
	local few = not showAll and ((player:GetAttribute("TotalStars") :: number?) or 0) < NEW
	panel.Size = UDim2.fromOffset(340, few and 236 or 500)
	if few then
		local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		local more = K.button(rows, pad and "D-PAD: MORE EVENTS" or "MORE EVENTS", UDim2.new(1, 0, 0, 52), UDim2.new(), K.INK3, function()
			showAll = true
			draw()
			K.select(start())
		end)
		more.LayoutOrder = 99
		more.Name = "Start"
	end
	for i, def in Challenges.ladderFor(trackId) do
		if few and def.id ~= chosen then
			continue
		end
		local locked = not mayEnter(def)
		local on = def.id == chosen
		local got = (stars[def.id] :: number?) or 0
		local best = bests[def.id]
		local dim = locked and 0.45 or 0
		local back = on and K.INK3 or K.INK2
		local b = K.new("TextButton", { Size = UDim2.new(1, 0, 0, on and 112 or 58), LayoutOrder = i, BackgroundColor3 = back, Text = "", AutoButtonColor = not locked }, rows) :: TextButton
		K.corner(b, 10)
		if on and not few then
			b.Name = "Start"
		end
		if on then
			K.new("UIStroke", { Color = K.BRASS, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		end

		local badge = on and K.CORAL or K.INK
		local disc = K.frame(b, UDim2.fromOffset(42, 42), UDim2.fromOffset(9, 8), badge, 21)
		if locked then
			K.icon(disc, "lock", 26, UDim2.fromOffset(8, 8), K.SAND)
		else
			HudKit.icon(disc, HudKit.MODE_ICON[def.mode], UDim2.fromOffset(25, 25), UDim2.fromScale(0.5, 0.5), on and K.CREAM or K.BRASS, badge)
		end

		K.text(b, def.name, 20, { Position = UDim2.fromOffset(62, 5), Size = UDim2.new(1, -134, 0, 28), FontFace = K.DISPLAY, TextTransparency = dim, TextTruncate = Enum.TextTruncate.AtEnd })
		K.text(b, K.stars(got, 3), 19, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 6), Size = UDim2.fromOffset(66, 26), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = K.BRASS, TextTransparency = dim })
		if locked then
			K.text(b, barred(def) and "Open this world first, with stars." or ("Needs a %d-rated rig. Yours is %d."):format(def.ratingRequired, rating), 15, { Position = UDim2.fromOffset(62, 31), Size = UDim2.new(1, -72, 0, 20), TextColor3 = K.BAD })
		else
			local mine = type(best) == "number" and best or nil
			local medal = Challenges.medalFor(def, mine)
			K.text(b, mine and ("Best %.2f s"):format(mine) or "No time yet", 15, { Position = UDim2.fromOffset(62, 31), Size = UDim2.fromOffset(120, 20), FontFace = K.BODY_BOLD, TextColor3 = HudKit.MEDALS[medal] or K.SAND })
			local reward = Goals.topReward(def) + (got == 0 and Goals.FIRST_CLEAR or 0)
			K.icon(b, "coin", 16, UDim2.new(1, -116, 0, 33))
			K.text(b, "up to " .. K.comma(double and reward * 2 or reward), 15, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 31), Size = UDim2.fromOffset(90, 20), FontFace = K.BODY_BOLD, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Right })
			if on then
				K.text(b, def.blurb, 16, { Position = UDim2.fromOffset(14, 52), Size = UDim2.new(1, -28, 0, 38), TextWrapped = true, TextColor3 = K.CREAM })
				local par = def.par and def.par[medal + 1]
				K.text(b, par and ("%s medal: under %.1f s"):format(Challenges.MEDAL_NAMES[medal + 1], par) or "Gold medal won", 15, { Position = UDim2.fromOffset(14, 89), Size = UDim2.new(1, -28, 0, 18), FontFace = K.BODY_BOLD, TextColor3 = HudKit.MEDALS[math.min(medal + 1, 3)] })
			end
			b.Activated:Connect(function()
				pick(def)
				draw()
			end)
		end
	end
end

-- pick the first event when a course loads (or keep the current one if it fits)
local function sync()
	local trackId = Course.idOf(player)
	local current = chosen and Challenges.byId[chosen]
	if current and current.trackId == trackId then
		pick(current)
	else
		pick(Challenges.ladderFor(trackId)[1])
	end
	draw()
end

-- "next event" on the results card: may be on another course
Bus.on("pickEvent", function(def: Challenges.ChallengeDef)
	chosen = def.id
	if def.trackId == Course.idOf(player) then
		sync()
	end
end)

player:GetAttributeChangedSignal("CourseId"):Connect(function()
	task.delay(0.3, sync)
end)
local function redraw()
	if panel.Visible then
		draw()
	end
end
for _, attr in { "Rating", "StarsJson", "BestTimesJson", "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(attr):Connect(redraw)
end
workspace:GetAttributeChangedSignal("WeeklyCourse"):Connect(redraw)
-- The d-pad steps onto the list, B or a choice steps off it. Nothing else may stay selected
-- on the way to a race: the stick would steer an unseen cursor, and A could press LEAVE.
local DPAD = { [Enum.KeyCode.DPadUp] = true, [Enum.KeyCode.DPadDown] = true, [Enum.KeyCode.DPadLeft] = true, [Enum.KeyCode.DPadRight] = true }
UserInputService.InputBegan:Connect(function(input)
	if DPAD[input.KeyCode] and panel.Visible and not GuiService.SelectedObject then
		GuiService.SelectedObject = start()
	end
end)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(redraw)

Bus.on("playMode", function(active: boolean)
	GuiService.SelectedObject = nil
	inPlay = active
	panel.Visible = active and not player:GetAttribute("InGroupRace")
	if active and not player:GetAttribute("InGroupRace") then
		sync()
	elseif active then
		local race = Challenges.ladderFor(Course.idOf(player))[1]
		chosen = race.id -- what the list shows once the group race is over
		Bus.fire("challenge", race)
	end
end)
-- The group race is over and we are back at the line: what was picked meanwhile holds from now
-- on. Only then: choosing an event also takes you out of the crew that may race again.
local function useKept()
	if kept and inPlay and not raceOn and not player:GetAttribute("InGroupRace") then
		sync()
		panel.Visible = true
	end
end
player:GetAttributeChangedSignal("InGroupRace"):Connect(useKept)
for _, event in { "chargeStart", "launch" } do -- steam is building: show them the grid
	Bus.on(event, function()
		raceOn = true
		GuiService.SelectedObject = nil
		panel.Visible = false
	end)
end
Bus.on("reset", function()
	raceOn = false
	panel.Visible = inPlay and not player:GetAttribute("InGroupRace")
	if panel.Visible then
		draw()
		useKept()
	end
end)
