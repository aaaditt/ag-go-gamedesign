--!strict
-- The yard's screen: one big fairground sign to race, what to aim for, and today's three
-- jobs as paper tickets. On a phone the tickets start folded away behind their sign.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Goals = require(Shared:WaitForChild("Goals"))
local Newcomer = require(Shared:WaitForChild("Newcomer"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local enterPlay = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EnterPlay") :: RemoteEvent

local gui = K.screen("Yard", 2)
local inPlay = false
-- on foot, with nothing in front: neither the title's flight nor the shutters
local function onShow(): boolean
	return not inPlay and not player:GetAttribute("Arriving") and not player:GetAttribute("Covered")
end

-- ============ race sign ============
local SIGN_W, SIGN_H = 360, 96
local RACE_AT = UDim2.new(0.5, 0, 1, -20)
local race = K.button(gui, "", UDim2.fromOffset(SIGN_W, SIGN_H), RACE_AT, K.CORAL, function()
	Bus.fire("travel", "course")
	task.wait(0.26) -- the shutters close first, so nobody sees the jump
	enterPlay:FireServer()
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
K.wiggleOn(race, K.icon(race, "flag", 42, UDim2.fromOffset(28, 26)))
local raceText = K.text(race, "", 34, { Position = UDim2.fromOffset(84, 15), Size = UDim2.new(1, -102, 0, 38), FontFace = K.DISPLAY })
local raceWhere = K.text(race, "", 22, { Position = UDim2.fromOffset(84, 51), Size = UDim2.new(1, -102, 0, 26), FontFace = K.BODY_BOLD, TextTruncate = Enum.TextTruncate.AtEnd })
local goal = K.text(gui, "", 22, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -20), Size = UDim2.fromOffset(640, 30), FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Center })
local goalEdge = K.new("UIStroke", { Color = K.INK, Thickness = 3 }, goal) :: UIStroke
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
local jobs = K.frame(gui, UDim2.fromOffset(CARD_W, 392), UDim2.new(1, -18, 0.5, -10))
jobs.AnchorPoint = Vector2.new(1, 0.5)
K.fit(jobs)
local jobsAt = jobs.Position
local open = true
local rows = K.frame(jobs, UDim2.new(1, 0, 1, -62), UDim2.fromOffset(0, 62))
K.list(rows, 8)
local ROWS_IN, ROWS_OUT = UDim2.fromOffset(0, 62), UDim2.fromOffset(CARD_W + 90, 62)
local folding = 0
local function fold(out: boolean) -- the tickets slide in from the edge and back
	open = not out
	folding += 1
	local mine = folding
	if open then
		if not rows.Visible then
			rows.Position = ROWS_OUT
			rows.Visible = true
		end
		K.spring(rows, 0.32, { Position = ROWS_IN })
		return
	end
	K.leave(rows, 0.24, { Position = ROWS_OUT })
	task.delay(0.26, function()
		if folding == mine then
			rows.Visible = false
		end
	end)
end
local head, headText = K.iconButton(jobs, "list", "", UDim2.fromOffset(CARD_W, 52), UDim2.new(), K.TEAL, function()
	fold(open)
end)
K.edge(head, 3)
Prompts.watch(function()
	local touch = Prompts.onTouch()
	if open == touch then
		fold(touch)
	end
	-- on a phone it hangs from the top, clear of the jump button
	jobs.AnchorPoint = Vector2.new(1, touch and 0 or 0.5)
	jobsAt = touch and UDim2.new(1, -66, 0, 10) or UDim2.new(1, -18, 0.5, -10)
	jobs.Position = jobsAt
end)

-- a finished job gets punched: the price turns into the stamp and its coins fly off
local function punch(row: Frame, pay: Frame, paid: Frame, wait: number)
	paid.Visible = false
	task.delay(wait, function()
		if not row.Parent then
			return -- drawn again meanwhile, already stamped
		end
		local at = row.AbsolutePosition + row.AbsoluteSize * Vector2.new(0.87, 0.5)
		pay.Visible = false
		paid.Visible = true
		local scale = K.new("UIScale", { Scale = 2.4 }, paid) :: UIScale
		paid.Rotation = -26
		K.spring(scale, 0.3, { Scale = 1 })
		K.spring(paid, 0.3, { Rotation = -7 })
		row.Rotation = 1.6
		K.spring(row, 0.4, { Rotation = 0 })
		K.burst(row, UDim2.fromOffset(275, 38), 12)
		Bus.fire("jobDone", at)
	end)
end

-- how far each job had got when you last saw it: what is new since then moves
local seen: { [string]: number } = {}
local function drawJobs()
	if not onShow() then
		return -- drawn when you are back to see it
	end
	K.clear(rows)
	local list = K.json(player:GetAttribute("JobsJson")) :: { any }
	local finished, news = 0, 0
	for i, job in list do
		local done = job.have >= job.goal
		local before = math.min(seen[job.text] or job.have, job.have) -- a new day starts lower
		seen[job.text] = job.have
		finished += done and 1 or 0
		local row = K.ticket(rows, UDim2.new(1, 0, 0, 80), UDim2.new())
		row.LayoutOrder = i
		K.text(row, job.text, 21, { Position = UDim2.fromOffset(14, 6), Size = UDim2.fromOffset(212, 46), FontFace = K.BODY_BOLD, TextColor3 = K.INK, TextWrapped = true })
		local track = K.frame(row, UDim2.fromOffset(148, 12), UDim2.fromOffset(14, 58), Color3.fromRGB(214, 194, 156), 6)
		local bar = K.frame(track, UDim2.fromScale(math.clamp(before / job.goal, 0, 1), 1), UDim2.new(), done and K.GOOD_INK or K.TEAL, 6)
		if before < job.have then
			K.tween(bar, 0.6, { Size = UDim2.fromScale(math.clamp(job.have / job.goal, 0, 1), 1) })
		end
		K.text(row, ("%d/%d"):format(job.have, job.goal), 21, { Position = UDim2.fromOffset(166, 51), Size = UDim2.fromOffset(62, 26), FontFace = K.DISPLAY, TextColor3 = K.PAPER_INK, TextXAlignment = Enum.TextXAlignment.Center })
		-- the stub: what it pays, or the stamp
		K.dashes(row, 234, 2, 76, true, Color3.fromRGB(196, 176, 140))
		local pay, paid = K.frame(row, UDim2.fromOffset(74, 70), UDim2.fromOffset(238, 5)), K.frame(row, UDim2.fromOffset(74, 70), UDim2.fromOffset(238, 5))
		pay.Visible, paid.Visible = not done, done
		paid.Rotation = -7
		K.icon(paid, "tick", 34, UDim2.fromOffset(20, 5), K.GOOD_INK)
		K.text(paid, "PAID", 21, { Position = UDim2.fromOffset(0, 41), Size = UDim2.fromOffset(74, 26), FontFace = K.DISPLAY, TextColor3 = K.GOOD_INK, TextXAlignment = Enum.TextXAlignment.Center })
		K.icon(pay, "coin", 32, UDim2.fromOffset(21, 5))
		K.text(pay, ("+%d"):format(job.coins), 22, { Position = UDim2.fromOffset(0, 40), Size = UDim2.fromOffset(74, 28), FontFace = K.DISPLAY, TextColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center })
		if done and before < job.goal then
			news += 1
			pay.Visible = true
			punch(row, pay, paid, 0.35 + news * 0.3)
		end
	end
	local note = K.frame(rows, UDim2.new(1, 0, 0, 62), UDim2.new(), K.INK, 10)
	note.LayoutOrder = 10
	note.BackgroundTransparency = 0.15
	K.text(note, Rivals.tomorrow((player:GetAttribute("DaysVisited") :: number?) or 1), 16, { Position = UDim2.fromOffset(12, 3), Size = UDim2.new(1, -24, 1, -6), FontFace = K.BODY_BOLD, TextWrapped = true })
	if news > 0 and not open then -- on a phone: come out for it, then go back
		fold(false)
		local mine = folding
		task.delay(4, function()
			if folding == mine then
				fold(true)
			end
		end)
	end
	headText.Text = ("TODAY'S JOBS  %d/%d"):format(finished, #list)
	jobs.Visible = #list > 0 and not Newcomer.is(player) -- first the race, then the jobs
end

for _, attr in { "SettingsJson", "CourseId", "TotalStars", "Coins", "OwnedJson", "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(attr):Connect(drawRace)
end
player:GetAttributeChangedSignal("JobsJson"):Connect(drawJobs)
player:GetAttributeChangedSignal("DaysVisited"):Connect(drawJobs)
Newcomer.watch(player, drawJobs)
drawRace()
drawJobs()

-- the d-pad steps from walking onto the buttons; B steps back off
local DPAD = { [Enum.KeyCode.DPadUp] = true, [Enum.KeyCode.DPadDown] = true, [Enum.KeyCode.DPadLeft] = true, [Enum.KeyCode.DPadRight] = true }
UserInputService.InputBegan:Connect(function(input)
	if DPAD[input.KeyCode] and gui.Enabled and not GuiService.SelectedObject then
		GuiService.SelectedObject = race
	end
end)

-- ============ coming and going ============
-- The sign rises and the tickets swing in when the yard first comes into view, and again
-- each time the shutters open on it.
local shown = false
local function update()
	local now = onShow()
	gui.Enabled = not inPlay and not player:GetAttribute("Arriving")
	if now == shown then
		return
	end
	shown = now
	if now then
		race.Position = RACE_AT + UDim2.fromOffset(0, 190)
		K.spring(race, 0.45, { Position = RACE_AT })
		goal.TextTransparency, goalEdge.Transparency = 1, 1
		K.tween(goal, 0.6, { TextTransparency = 0 })
		K.tween(goalEdge, 0.6, { Transparency = 0 })
		jobs.Position = jobsAt + UDim2.fromOffset(CARD_W + 90, 0)
		K.spring(jobs, 0.45, { Position = jobsAt })
		drawJobs()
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
