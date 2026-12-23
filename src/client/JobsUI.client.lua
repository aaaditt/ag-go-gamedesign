--!strict
-- The yard's screen: one big fairground sign to race, what to aim for, and today's three
-- jobs as paper tickets. On a phone the tickets start folded away behind their sign.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Goals = require(Shared:WaitForChild("Goals"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local enterPlay = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EnterPlay") :: RemoteEvent

local gui = K.screen("Yard", 2)

-- ============ race sign ============
local SIGN_W, SIGN_H = 360, 96
local race = K.button(gui, "", UDim2.fromOffset(SIGN_W, SIGN_H), UDim2.new(0.5, 0, 1, -20), K.CORAL, function()
	enterPlay:FireServer()
end)
race.AnchorPoint = Vector2.new(0.5, 1)
K.fit(race)
K.edge(race, 5)
for i = 0, 11 do -- a row of bulbs along the top and the bottom, like a fairground front
	for _, y in { 11, SIGN_H - 14 } do
		K.shape(race, 20 + i * (SIGN_W - 40) / 11, y, 8, 8, (i + (y > 11 and 1 or 0)) % 2 == 0 and Color3.fromRGB(255, 236, 170) or Color3.fromRGB(255, 196, 120), 4)
	end
end
K.icon(race, "flag", 42, UDim2.fromOffset(28, 26))
local raceText = K.text(race, "", 34, { Position = UDim2.fromOffset(84, 15), Size = UDim2.new(1, -102, 0, 38), FontFace = K.DISPLAY })
local raceWhere = K.text(race, "", 22, { Position = UDim2.fromOffset(84, 51), Size = UDim2.new(1, -102, 0, 26), FontFace = K.BODY_BOLD, TextTruncate = Enum.TextTruncate.AtEnd })
local goal = K.text(gui, "", 22, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -20), Size = UDim2.fromOffset(640, 30), FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Center })
K.new("UIStroke", { Color = K.INK, Thickness = 3 }, goal)
K.fit(goal)
local function placeGoal() -- just above the sign, whatever size the sign is
	goal.Position = UDim2.new(0.5, 0, 1, -28 - race.AbsoluteSize.Y)
end
race:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeGoal)
placeGoal()
local function drawRace()
	local new = K.json(player:GetAttribute("SettingsJson")).tutorialDone ~= true
	local course = Tracks.byId[Course.idOf(player)]
	raceText.Text = new and "FIRST RACE" or "RACE"
	raceWhere.Text = course and course.name or ""
	goal.Text = new and "Roll down the hill. Be first to the bottom. That's the job." or Goals.line(player)
end

-- ============ jobs ============
local CARD_W = 316
local jobs = K.frame(gui, UDim2.fromOffset(CARD_W, 322), UDim2.new(1, -18, 0.5, -10))
jobs.AnchorPoint = Vector2.new(1, 0.5)
K.fit(jobs)
local open = true
local rows = K.frame(jobs, UDim2.new(1, 0, 1, -62), UDim2.fromOffset(0, 62))
K.list(rows, 8)
local head, headText = K.iconButton(jobs, "list", "", UDim2.fromOffset(CARD_W, 52), UDim2.new(), K.TEAL, function()
	open = not open
	rows.Visible = open
end)
K.edge(head, 3)
Prompts.watch(function()
	local touch = Prompts.onTouch()
	open = not touch
	rows.Visible = open
	-- on a phone it hangs from the top, clear of the jump button
	jobs.AnchorPoint = Vector2.new(1, touch and 0 or 0.5)
	jobs.Position = touch and UDim2.new(1, -66, 0, 10) or UDim2.new(1, -18, 0.5, -10)
end)

local function drawJobs()
	K.clear(rows)
	local list = K.json(player:GetAttribute("JobsJson")) :: { any }
	local finished = 0
	for i, job in list do
		local done = job.have >= job.goal
		finished += done and 1 or 0
		local row = K.ticket(rows, UDim2.new(1, 0, 0, 80), UDim2.new())
		row.LayoutOrder = i
		K.text(row, job.text, 21, { Position = UDim2.fromOffset(14, 6), Size = UDim2.fromOffset(212, 46), FontFace = K.BODY_BOLD, TextColor3 = K.INK, TextWrapped = true })
		local track = K.frame(row, UDim2.fromOffset(148, 12), UDim2.fromOffset(14, 58), Color3.fromRGB(214, 194, 156), 6)
		K.frame(track, UDim2.fromScale(math.clamp(job.have / job.goal, 0, 1), 1), UDim2.new(), done and K.GOOD_INK or K.TEAL, 6)
		K.text(row, ("%d/%d"):format(job.have, job.goal), 21, { Position = UDim2.fromOffset(166, 51), Size = UDim2.fromOffset(62, 26), FontFace = K.DISPLAY, TextColor3 = K.PAPER_INK, TextXAlignment = Enum.TextXAlignment.Center })
		-- the stub: what it pays, or the stamp
		K.dashes(row, 234, 2, 76, true, Color3.fromRGB(196, 176, 140))
		if done then
			K.icon(row, "tick", 34, UDim2.fromOffset(258, 10), K.GOOD_INK)
			K.text(row, "PAID", 21, { Position = UDim2.fromOffset(238, 46), Size = UDim2.fromOffset(74, 26), FontFace = K.DISPLAY, TextColor3 = K.GOOD_INK, TextXAlignment = Enum.TextXAlignment.Center })
		else
			K.icon(row, "coin", 32, UDim2.fromOffset(259, 10))
			K.text(row, ("+%d"):format(job.coins), 22, { Position = UDim2.fromOffset(238, 45), Size = UDim2.fromOffset(74, 28), FontFace = K.DISPLAY, TextColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center })
		end
	end
	headText.Text = ("TODAY'S JOBS  %d/%d"):format(finished, #list)
	jobs.Visible = #list > 0
end

for _, attr in { "SettingsJson", "CourseId", "TotalStars", "Coins", "OwnedJson", "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(attr):Connect(drawRace)
end
player:GetAttributeChangedSignal("JobsJson"):Connect(drawJobs)
drawRace()
drawJobs()

-- the d-pad steps from walking onto the buttons; B steps back off
local DPAD = { [Enum.KeyCode.DPadUp] = true, [Enum.KeyCode.DPadDown] = true, [Enum.KeyCode.DPadLeft] = true, [Enum.KeyCode.DPadRight] = true }
UserInputService.InputBegan:Connect(function(input)
	if DPAD[input.KeyCode] and gui.Enabled and not GuiService.SelectedObject then
		GuiService.SelectedObject = race
	end
end)

Bus.on("playMode", function(on: boolean)
	gui.Enabled = not on
end)
