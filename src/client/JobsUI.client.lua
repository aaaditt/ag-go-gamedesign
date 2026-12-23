--!strict
-- The yard's screen: today's three jobs, what to aim for, and one big button to race.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Goals = require(Shared:WaitForChild("Goals"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local enterPlay = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EnterPlay") :: RemoteEvent

local gui = K.screen("Yard", 2)

-- ============ race button ============
local race = K.button(gui, "", UDim2.fromOffset(330, 72), UDim2.new(0.5, 0, 1, -26), K.CORAL, function()
	enterPlay:FireServer()
end)
race.AnchorPoint = Vector2.new(0.5, 1)
race.TextSize = 30
K.fit(race)
local goal = K.text(gui, "", 19, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -108), Size = UDim2.fromOffset(620, 28), FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.5 })
K.fit(goal)
local function drawRace()
	local new = K.json(player:GetAttribute("SettingsJson")).tutorialDone ~= true
	race.Text = new and "START YOUR FIRST RACE" or "RACE " .. Tracks.byId[Course.idOf(player)].name:upper()
	goal.Text = new and "Roll down the hill. Be first to the bottom. That's the job." or Goals.line(player)
end

-- ============ jobs ============
local panel = K.frame(gui, UDim2.fromOffset(300, 252), UDim2.new(1, -20, 0.5, 0), K.INK, 14)
panel.AnchorPoint = Vector2.new(1, 0.5)
panel.BackgroundTransparency = 0.05
K.fit(panel)
K.text(panel, "TODAY'S JOBS", 24, { Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -32, 0, 34), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local rows = K.frame(panel, UDim2.new(1, -24, 1, -52), UDim2.fromOffset(12, 46))
K.list(rows, 7)
local function drawJobs()
	K.clear(rows)
	for i, job in K.json(player:GetAttribute("JobsJson")) :: { any } do
		local done = job.have >= job.goal
		local row = K.frame(rows, UDim2.new(1, 0, 0, 59), UDim2.new(), K.INK2, 8)
		row.LayoutOrder = i
		K.text(row, job.text, 16, { Position = UDim2.fromOffset(10, 5), Size = UDim2.new(1, -20, 0, 24), FontFace = K.BODY_BOLD, TextColor3 = done and K.GOOD or K.CREAM })
		K.text(row, done and "Done!" or ("%d / %d"):format(job.have, job.goal), 14, { Position = UDim2.fromOffset(10, 28), Size = UDim2.new(1, -20, 0, 18), TextColor3 = K.SAND })
		K.text(row, ("+%d"):format(job.coins), 15, { Position = UDim2.fromOffset(10, 28), Size = UDim2.new(1, -20, 0, 18), TextXAlignment = Enum.TextXAlignment.Right, FontFace = K.DISPLAY, TextColor3 = K.BRASS })
		local track = K.frame(row, UDim2.new(1, -20, 0, 5), UDim2.new(0, 10, 1, -10), K.INK, 3)
		K.frame(track, UDim2.fromScale(job.have / job.goal, 1), UDim2.new(), done and K.GOOD or K.TEAL, 3)
	end
end

for _, attr in { "SettingsJson", "CourseId", "TotalStars", "Coins", "OwnedJson" } do
	player:GetAttributeChangedSignal(attr):Connect(drawRace)
end
player:GetAttributeChangedSignal("JobsJson"):Connect(drawJobs)
drawRace()
drawJobs()

Bus.on("playMode", function(on: boolean)
	gui.Enabled = not on
end)
