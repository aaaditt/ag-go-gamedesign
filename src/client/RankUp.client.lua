--!strict
-- A new rank: a brass plate drops in over the rig once the results card has settled, says
-- what it brought and leaves by itself. It never waits for a click.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))
local Quality = require(Shared:WaitForChild("Quality"))
local Ranks = require(Shared:WaitForChild("Ranks"))

local AFTER_RESULTS = 1.6 -- the stars land first
local STAYS = 4.5
-- between the times board (left) and the results card (right)
local SHOWN = UDim2.new(0.39, 0, 0, 20)
local AWAY = UDim2.new(0.39, 0, 0, -200)

local gui = K.screen("RankUp", 16)
gui.Enabled = false
local plate = K.frame(gui, UDim2.fromOffset(372, 128), AWAY, K.INK, 16)
plate.AnchorPoint = Vector2.new(0.5, 0)
K.fit(plate)
K.new("UIStroke", { Color = K.BRASS, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, plate)

-- a cog with the rank in the middle
local cog = K.frame(plate, UDim2.fromOffset(92, 92), UDim2.fromOffset(64, 64))
cog.AnchorPoint = Vector2.new(0.5, 0.5)
for i = 0, 3 do
	local teeth = K.frame(cog, UDim2.fromOffset(94, 22), UDim2.fromScale(0.5, 0.5), K.BRASS, 5)
	teeth.AnchorPoint = Vector2.new(0.5, 0.5)
	teeth.Rotation = i * 45
end
local face = K.frame(plate, UDim2.fromOffset(72, 72), UDim2.fromOffset(64, 64), K.INK2, 36)
face.AnchorPoint = Vector2.new(0.5, 0.5)
K.new("UIStroke", { Color = K.BRASS, Thickness = 6 }, face)
local number = K.text(face, "", 38, { Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })

local head = K.text(plate, "", 18, { Position = UDim2.fromOffset(128, 12), Size = UDim2.new(1, -144, 0, 24), FontFace = K.BODY_BOLD, TextColor3 = K.SAND })
local title = K.text(plate, "", 28, { Position = UDim2.fromOffset(128, 34), Size = UDim2.new(1, -144, 0, 40), FontFace = K.DISPLAY, TextScaled = true })
K.new("UITextSizeConstraint", { MaxTextSize = 30, MinTextSize = 16 }, title)
local coins = K.text(plate, "", 20, { Position = UDim2.fromOffset(128, 78), Size = UDim2.new(1, -144, 0, 30), FontFace = K.DISPLAY, TextColor3 = K.BRASS })

local token = 0

local function leave()
	token += 1
	local mine = token
	if not gui.Enabled then
		return
	end
	TweenService:Create(plate, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = AWAY }):Play()
	task.delay(0.3, function()
		if token == mine then
			gui.Enabled = false
		end
	end)
end

local function show(rank: number, reward: number)
	token += 1
	local mine = token
	task.wait(AFTER_RESULTS)
	if token ~= mine then
		return -- already racing again; the new rank shows in the yard
	end
	local newTitle = Ranks.title(rank) ~= Ranks.title(rank - 1)
	number.Text = tostring(rank)
	head.Text = newTitle and "NEW TITLE" or "RANK UP"
	title.Text = Ranks.title(rank)
	coins.Text = ("+%s coins"):format(K.comma(reward))
	plate.Position = AWAY
	cog.Rotation = 0
	gui.Enabled = true
	Bus.fire("rankUp", rank)
	TweenService:Create(plate, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = SHOWN }):Play()
	if Quality.fancy() then
		TweenService:Create(cog, TweenInfo.new(STAYS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Rotation = 180 }):Play()
	end
	task.wait(STAYS)
	if token == mine then
		leave()
	end
end

local rewardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RewardFx") :: RemoteEvent
rewardRemote.OnClientEvent:Connect(function(data: any)
	if type(data) == "table" and data.rankUp then
		show(data.rankUp, data.rankCoins or 0)
	end
end)
Bus.on("launch", leave)
