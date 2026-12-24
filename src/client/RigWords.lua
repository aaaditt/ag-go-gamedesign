--!strict
-- A word or two beside our own rig, off the road: "PERFECT x2", "CLOSE! x3". One at a time.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local State = require(Shared:WaitForChild("DriveState"))

local STAYS = 0.75 -- seconds

local gui = K.new("BillboardGui", {
	Name = "RigWords",
	Size = UDim2.fromScale(10, 2.5), -- studs, so it is the same share of any screen
	StudsOffset = Vector3.new(9.5, 2.5, 0),
	AlwaysOnTop = true,
	LightInfluence = 0,
	Enabled = false,
	ResetOnSpawn = false,
}, Players.LocalPlayer:WaitForChild("PlayerGui")) :: BillboardGui
local label = K.text(gui, "", 14, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.9, 0.8),
	FontFace = K.DISPLAY,
	TextScaled = true,
	TextStrokeColor3 = K.INK,
	TextStrokeTransparency = 0,
})
local scale = HudKit.scaler(label)
local turn = 0

local RigWords = {}

function RigWords.say(text: string, color: Color3)
	local chassis = State.chassis
	if not chassis then
		return
	end
	turn += 1
	local mine = turn
	label.Text, label.TextColor3 = text, color
	gui.Adornee, gui.Enabled = chassis, true
	HudKit.punch(scale, 1.5)
	task.delay(STAYS, function()
		if turn ~= mine then
			return
		end
		HudKit.ease(scale, HudKit.T.leave, Enum.EasingStyle.Quad, Enum.EasingDirection.In, { Scale = 0 })
		task.wait(HudKit.T.leave)
		if turn == mine then
			gui.Enabled = false
		end
	end)
end

Bus.on("reset", function()
	turn += 1
	gui.Enabled = false
end)

return RigWords
