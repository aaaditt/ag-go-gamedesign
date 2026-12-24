--!strict
-- The timing play in a loop: a ring closes round the rig and meets a mark exactly at the
-- top. KartController judges the tap; this only shows when. Thin and hollow, so the road
-- shows through, and sized in studs, so it is the same share of a phone's screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))
local State = require(Shared:WaitForChild("DriveState"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local RigWords = require(script.Parent:WaitForChild("RigWords"))

local STUDS = 16
local MARK, WIDE = 0.5, 0.95 -- shares of that
local LESSONS = 3 -- how many times the words show
local POP = 0.28 -- seconds
local WINDOW: number = Tuning.LoopWindow -- a tap this near the top counts

local gui = K.new("BillboardGui", {
	Name = "LoopCue",
	Size = UDim2.fromScale(STUDS, STUDS),
	AlwaysOnTop = true,
	LightInfluence = 0,
	Enabled = false,
	ResetOnSpawn = false,
}, Players.LocalPlayer:WaitForChild("PlayerGui")) :: BillboardGui

local function circle(size: number, thick: number): (Frame, UIStroke)
	local f = K.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		BackgroundTransparency = 1,
	}, gui) :: Frame
	K.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
	return f, K.new("UIStroke", { Color = K.CREAM, Thickness = thick }, f) :: UIStroke
end
local mark, markLine = circle(MARK, 2)
local ring, ringLine = circle(WIDE, 3)
local words = K.text(gui, "TAP SKID", 14, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.1),
	Size = UDim2.fromScale(0.7, 0.14),
	FontFace = K.DISPLAY,
	TextScaled = true,
	TextColor3 = K.BRASS,
	TextStrokeColor3 = K.INK,
	TextStrokeTransparency = 0,
	TextXAlignment = Enum.TextXAlignment.Center,
})

local mode = "off" -- off, closing or pop
local startedAt, topAt = 0, 0
local shown = 0

local function off()
	mode = "off"
	gui.Enabled = false
end

Bus.on("loopCue", function(seconds: number)
	local chassis = State.chassis
	if not chassis then
		return
	end
	local now = os.clock()
	topAt = now + math.clamp(seconds, 0.05, 3)
	if mode == "closing" then
		return -- a better guess at the same top
	end
	mode, startedAt = "closing", now
	shown += 1
	words.Visible = shown <= LESSONS
	mark.Visible = true
	ringLine.Thickness = 3
	gui.Adornee = chassis
	gui.Enabled = true
end)
Bus.on("loopPerfect", function(chain: number)
	local chassis = State.chassis
	if not chassis then
		return
	end
	mode, startedAt = "pop", os.clock()
	words.Visible, mark.Visible = false, false
	ringLine.Color = K.BRASS
	gui.Adornee = chassis
	gui.Enabled = true
	RigWords.say(chain > 1 and ("PERFECT x%d"):format(chain) or "PERFECT!", K.BRASS)
end)
Bus.on("loopMissed", off)
Bus.on("reset", off)
Bus.on("recovered", off)
Bus.on("finished", off)

RunService.RenderStepped:Connect(function()
	if mode == "off" then
		return
	end
	local now = os.clock()
	if mode == "pop" then
		local t = (now - startedAt) / POP
		if t >= 1 then
			off()
			return
		end
		local size = MARK + 0.4 * (1 - (1 - t) ^ 2)
		ring.Size = UDim2.fromScale(size, size)
		ringLine.Thickness = 7 * (1 - t) + 1
		ringLine.Transparency = t * t
		return
	end
	local left = topAt - now
	if left < -WINDOW then -- too late: it just goes
		off()
		return
	end
	local share = math.clamp(left / math.max(topAt - startedAt, 0.05), 0, 1)
	local size = MARK + (WIDE - MARK) * share
	ring.Size = UDim2.fromScale(size, size)
	local clear = math.max(1 - (now - startedAt) / 0.12, left < 0 and -left / WINDOW or 0, 0)
	ringLine.Transparency = 0.1 + 0.9 * clear
	markLine.Transparency = 0.35 + 0.65 * clear
	ringLine.Color = left < WINDOW and K.BRASS or K.CREAM
end)
