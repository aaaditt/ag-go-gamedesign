--!strict
-- Settings: the gear in the top-right corner. Two volumes, three switches and "replay
-- tutorial". Saved through SaveSettings; whoever uses a setting reads it back from the
-- SettingsJson attribute.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Quality = require(Shared:WaitForChild("Quality"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local saveRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SaveSettings") :: RemoteEvent

-- ============ current settings ============
-- `fancy` stays out of here until the player touches it, so the device decides
local settings: { [string]: any } = { music = 0.6, sfx = 0.8, shake = true, ghost = true, tutorialDone = false }
local KINDS = { music = "number", sfx = "number", shake = "boolean", ghost = "boolean", fancy = "boolean", tutorialDone = "boolean" }
local function pull()
	local saved = K.json(player:GetAttribute("SettingsJson"))
	for k, kind in KINDS do
		if type(saved[k]) == kind then
			settings[k] = saved[k]
		end
	end
end
pull()
local function push()
	saveRemote:FireServer(HttpService:JSONEncode(settings))
end

-- ============ shell ============
local gui = K.screen("SettingsGui", 6)
local gear: TextButton
local W, H = 440, 508
local panel = K.panel(gui, UDim2.fromOffset(W, H), UDim2.new(1, -10, 0, 62))
panel.AnchorPoint = Vector2.new(1, 0)
panel.Visible = false
K.fitIn(panel, 1240, 620)
local PANEL_IN, PANEL_OUT = panel.Position, UDim2.new(1, W * 1.8 + 40, 0, 62)
local shown = false
local function show(on: boolean)
	if on == shown then
		return
	end
	shown = on
	if on then
		panel.Position = PANEL_OUT
		panel.Visible = true
		K.spring(panel, 0.32, { Position = PANEL_IN })
	else
		K.leave(panel, 0.22, { Position = PANEL_OUT })
		task.delay(0.24, function()
			if not shown then
				panel.Visible = false
			end
		end)
		local selected = GuiService.SelectedObject
		if not (selected and selected:IsDescendantOf(panel)) then
			return -- a menu that opened meanwhile keeps its place
		end
	end
	K.select(on and panel:FindFirstChild("First") :: GuiObject? or nil)
end
gear = K.button(gui, "", UDim2.fromOffset(44, 44), UDim2.new(1, -54, 0, 8), K.INK2, function()
	show(not shown)
end)
K.wiggleOn(gear, K.icon(gear, "gear", 28, UDim2.fromOffset(8, 7)))
K.heading(panel, "gear", "SETTINGS", 28, 16, K.TEAL)
K.button(panel, "CLOSE", UDim2.fromOffset(104, 42), UDim2.fromOffset(W - 130, 14), K.INK3, function()
	show(false)
end)

local redraws: { () -> () } = {}
local function redraw()
	for _, fn in redraws do
		fn()
	end
end

-- ============ volumes: drag the bar, or press - and + ============
local dragging: ((x: number) -> ())? = nil
local heldBy: InputObject? = nil -- the finger or button that took hold; no other moves it
local function slider(y: number, name: string, key: string, first: boolean?)
	K.text(panel, name, 23, { Position = UDim2.fromOffset(28, y), Size = UDim2.fromOffset(200, 30), FontFace = K.DISPLAY })
	local value = K.text(panel, "", 23, { Position = UDim2.fromOffset(W - 128, y), Size = UDim2.fromOffset(100, 30), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Right })
	local function step(by: number)
		return function()
			settings[key] = math.clamp(math.round((settings[key] + by) * 10) / 10, 0, 1)
			redraw()
			push()
		end
	end
	local less = K.button(panel, "-", UDim2.fromOffset(46, 42), UDim2.fromOffset(28, y + 32), K.INK3, step(-0.1))
	less.TextSize = 30
	if first then
		less.Name = "First"
	end
	K.button(panel, "+", UDim2.fromOffset(46, 42), UDim2.fromOffset(W - 74, y + 32), K.INK3, step(0.1)).TextSize = 30

	-- a tall invisible strip to grab, with a slim groove drawn inside
	local grab = K.new("TextButton", { Position = UDim2.fromOffset(94, y + 32), Size = UDim2.fromOffset(W - 188, 42), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Selectable = false }, panel) :: TextButton
	local groove, fill = K.track(grab, UDim2.new(1, 0, 0, 16), UDim2.new(0, 0, 0.5, -8), K.TEAL)
	local knob = K.frame(groove, UDim2.fromOffset(28, 28), UDim2.fromScale(0, 0.5), K.CREAM, 14)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	K.shade(knob, Color3.new(1, 1, 1), Color3.fromRGB(206, 190, 178))
	K.shadow(knob, 2)
	K.edge(knob, 4)
	table.insert(redraws, function()
		fill.Size = UDim2.fromScale(settings[key], 1)
		knob.Position = UDim2.fromScale(settings[key], 0.5)
		value.Text = ("%d%%"):format(math.round(settings[key] * 100))
	end)
	grab.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local function to(x: number)
				settings[key] = math.clamp((x - grab.AbsolutePosition.X) / math.max(grab.AbsoluteSize.X, 1), 0, 1)
				redraw()
			end
			dragging, heldBy = to, input
			to(input.Position.X)
		end
	end)
end
UserInputService.InputChanged:Connect(function(input)
	if dragging and heldBy and (input == heldBy or (input.UserInputType == Enum.UserInputType.MouseMovement and heldBy.UserInputType == Enum.UserInputType.MouseButton1)) then
		dragging(input.Position.X)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if dragging and heldBy and (input == heldBy or (input.UserInputType == Enum.UserInputType.MouseButton1 and heldBy.UserInputType == Enum.UserInputType.MouseButton1)) then
		dragging, heldBy = nil, nil
		push()
	end
end)

-- ============ switches ============
local function switch(y: number, name: string, isOn: () -> boolean, flip: (on: boolean) -> ())
	local row = K.button(panel, "", UDim2.fromOffset(W - 56, 52), UDim2.fromOffset(28, y), K.INK2, function()
		flip(not isOn())
		redraw()
		push()
	end)
	K.text(row, name, 23, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -170, 1, -3), FontFace = K.DISPLAY })
	local word = K.text(row, "", 22, { Position = UDim2.new(1, -140, 0, 0), Size = UDim2.new(0, 46, 1, -3), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Right })
	local slot = K.frame(row, UDim2.fromOffset(66, 30), UDim2.new(1, -80, 0.5, -16), K.TEAL, 15)
	K.new("UIStroke", { Color = K.GROOVE, Thickness = 2 }, slot)
	local knob = K.frame(slot, UDim2.fromOffset(24, 24), UDim2.fromOffset(3, 3), K.CREAM, 12)
	K.shade(knob, Color3.new(1, 1, 1), Color3.fromRGB(206, 190, 178))
	table.insert(redraws, function()
		local on = isOn()
		word.Text = on and "On" or "Off"
		word.TextColor3 = on and K.CREAM or K.SAND
		K.tween(slot, 0.12, { BackgroundColor3 = on and K.TEAL or K.GROOVE })
		K.tween(knob, 0.12, { Position = UDim2.fromOffset(on and 39 or 3, 3) })
	end)
end
local function saved(key: string): (() -> boolean, (boolean) -> ())
	return function()
		return settings[key] == true
	end, function(on: boolean)
		settings[key] = on
	end
end

slider(60, "Music", "music", true)
slider(142, "Sounds", "sfx")
switch(232, "Fancy graphics", function()
	if settings.fancy == nil then
		return Quality.fancy() -- what this device gets by itself
	end
	return settings.fancy
end, function(on)
	settings.fancy = on
end)
switch(292, "Ghost racer", saved("ghost"))
switch(352, "Camera shake", saved("shake"))
K.button(panel, "REPLAY THE TUTORIAL", UDim2.fromOffset(W - 56, 52), UDim2.fromOffset(28, 428), K.INK3, function()
	settings.tutorialDone = false
	push()
	show(false)
	Bus.fire("toast", "The tips will show again in your next race.")
end)
redraw()

player:GetAttributeChangedSignal("SettingsJson"):Connect(function()
	if not dragging then -- don't fight the finger on the slider
		pull()
		redraw()
	end
end)
Quality.watch(redraw)
Bus.on("launch", function()
	show(false)
end)
UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.ButtonB then
		show(false)
	end
end)
