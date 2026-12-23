--!strict
-- M8 W8.4: on-screen controls for touch devices. Writes to InputState;
-- KartController merges it with keyboard input.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InputState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("InputState"))
local Prompts = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Prompts"))
local Bus = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClientBus"))

local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "TouchHUD"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function holdButton(text: string, pos: UDim2, size: UDim2, color: Color3, onDown: () -> (), onUp: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = color
	b.BackgroundTransparency = 0.35
	b.TextScaled = true
	b.Font = Enum.Font.GothamBold
	b.TextColor3 = Color3.new(1, 1, 1)
	b.AutoButtonColor = true
	b.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.3, 0)
	c.Parent = b
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			onDown()
		end
	end)
	b.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			onUp()
		end
	end)
	return b
end

-- steering: bottom-left pair
holdButton("◀", UDim2.new(0.03, 0, 0.74, 0), UDim2.new(0.1, 0, 0.16, 0), Color3.fromRGB(70, 90, 130), function()
	InputState.steer = -1
end, function()
	if InputState.steer < 0 then
		InputState.steer = 0
	end
end)
holdButton("▶", UDim2.new(0.15, 0, 0.74, 0), UDim2.new(0.1, 0, 0.16, 0), Color3.fromRGB(70, 90, 130), function()
	InputState.steer = 1
end, function()
	if InputState.steer > 0 then
		InputState.steer = 0
	end
end)

-- right cluster. The engine runs by itself unless braking: two thumbs can't do it all
holdButton("BRAKE", UDim2.new(0.62, 0, 0.77, 0), UDim2.new(0.1, 0, 0.13, 0), Color3.fromRGB(120, 60, 60), function()
	InputState.brake = true
	InputState.throttle = false
end, function()
	InputState.brake = false
	InputState.throttle = true
end)
holdButton("SKID", UDim2.new(0.74, 0, 0.74, 0), UDim2.new(0.1, 0, 0.16, 0), Color3.fromRGB(150, 110, 60), function()
	InputState.drift = true
end, function()
	InputState.drift = false
end)
local steam = holdButton("STEAM", UDim2.new(0.86, 0, 0.74, 0), UDim2.new(0.1, 0, 0.16, 0), Color3.fromRGB(180, 80, 80), function()
	InputState.launchHeld = true
	InputState.glideHeld = true
end, function()
	InputState.launchHeld = false
	InputState.glideHeld = false
end)
-- tap: back on the road; hold: restart
holdButton("BACK", UDim2.new(0.03, 0, 0.6, 0), UDim2.new(0.08, 0, 0.1, 0), Color3.fromRGB(58, 74, 110), function()
	Bus.fire("recoverDown")
end, function()
	Bus.fire("recoverUp")
end)
holdButton("HORN", UDim2.new(0.13, 0, 0.6, 0), UDim2.new(0.08, 0, 0.1, 0), Color3.fromRGB(150, 110, 60), function()
	Bus.fire("horn")
end, function() end)
-- At the start line the event list covers the right side, so there is one button, in the
-- middle under the gauge. The driving buttons come out once the rig is rolling.
local function arrange(rolling: boolean)
	for _, b in gui:GetChildren() do
		if b:IsA("TextButton") then
			b.Visible = rolling or b == steam
		end
	end
	steam.Text = rolling and "GLIDE" or "STEAM"
	steam.Position = rolling and UDim2.fromScale(0.86, 0.74) or UDim2.fromScale(0.39, 0.85)
	steam.Size = rolling and UDim2.fromScale(0.1, 0.16) or UDim2.fromScale(0.22, 0.14)
end
arrange(false)
Bus.on("launch", function()
	arrange(true)
end)
Bus.on("reset", function()
	arrange(false)
end)

-- visible in play mode, while the player is using the touchscreen
local playing = false
local function refresh()
	gui.Enabled = playing and Prompts.onTouch()
	GuiService.TouchControlsEnabled = not playing -- Roblox's own thumbstick is for walking
	InputState.steer = 0
	InputState.throttle = gui.Enabled
	InputState.brake = false
	InputState.drift = false
	InputState.launchHeld = false
	InputState.glideHeld = false
end
Bus.on("playMode", function(active: boolean)
	playing = active
	refresh()
end)
Prompts.watch(refresh)
