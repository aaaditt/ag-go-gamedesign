--!strict
-- A new rank: a brass plate drops in over the rig once the results card has settled, says
-- what it brought and leaves by itself. It never waits for a click.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local Quality = require(Shared:WaitForChild("Quality"))
local Ranks = require(Shared:WaitForChild("Ranks"))

local LONGEST_WAIT = 9 -- the results are told first, but don't wait for ever
local STAYS = 4.5

local gui = K.screen("RankUp", 16)
local plate = K.frame(gui, UDim2.fromOffset(372, 128), UDim2.new(), K.INK, 16)
plate.AnchorPoint = Vector2.new(0.5, 0)
K.fit(plate)
local glide = HudKit.glide(plate, UDim2.fromOffset(0, -290))
-- on the left, where the times board comes out later: never over the podium
local function place()
	local narrow = workspace.CurrentCamera.ViewportSize.X < 1000
	glide.moveTo(narrow and UDim2.fromOffset(126, 12) or UDim2.fromOffset(212, 150))
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(place)
place()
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
	glide.show(false)
end

local told = true
Bus.on("finished", function()
	told = false
end)
Bus.on("resultsTold", function()
	told = true
end)

local function show(rank: number, reward: number)
	token += 1
	local mine = token
	local waited = 0
	repeat
		waited += task.wait(0.1)
	until told or waited > LONGEST_WAIT or token ~= mine
	if token ~= mine then
		return -- already racing again; the new rank shows in the yard
	end
	local newTitle = Ranks.title(rank) ~= Ranks.title(rank - 1)
	number.Text = tostring(rank)
	head.Text = newTitle and "NEW TITLE" or "RANK UP"
	title.Text = Ranks.title(rank)
	coins.Text = ("+%s coins"):format(K.comma(reward))
	cog.Rotation = 0
	glide.show(true)
	Bus.fire("rankUp", rank)
	if Quality.fancy() then
		K.tween(cog, STAYS, { Rotation = 180 })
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
for _, event in { "launch", "reset", "travel" } do -- in the yard it would cover the coins it brought
	Bus.on(event, leave)
end
