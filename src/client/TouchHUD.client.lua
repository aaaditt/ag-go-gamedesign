--!strict
-- On-screen controls for touch devices: round, thumb-sized, each with a drawn icon.
-- Writes to InputState; KartController merges it with keyboard input.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InputState = require(Shared:WaitForChild("InputState"))
local State = require(Shared:WaitForChild("DriveState"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local NerveDial = require(script.Parent:WaitForChild("NerveDial"))

local gui = K.screen("TouchHUD")
gui.Enabled = false

type Control = {
	button: TextButton,
	scale: UIScale,
	out: boolean, -- on screen and working
	turn: number,
	icon: Frame?,
	label: TextLabel?,
	x: number, -- centre, as a share of the width
	high: boolean, -- the small row above the steering
	size: number, -- share of the full thumb size
}
local controls: { Control } = {}

local function setLook(c: Control, down: boolean)
	c.button.BackgroundColor3 = down and K.INK3 or K.INK
	c.button.BackgroundTransparency = down and 0 or 0.2
	if c.out then
		if down then
			HudKit.ease(c.scale, HudKit.T.press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { Scale = 0.92 })
		else
			HudKit.ease(c.scale, HudKit.T.enter, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
		end
	end
end

-- buttons swell in and shrink away; one that is leaving no longer listens
local function setOut(c: Control, out: boolean)
	if c.out == out then
		return
	end
	c.out = out
	c.turn += 1
	local mine = c.turn
	if out then
		c.button.Visible = true
		HudKit.ease(c.scale, HudKit.T.enter, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
		return
	end
	HudKit.ease(c.scale, HudKit.T.leave, Enum.EasingStyle.Quad, Enum.EasingDirection.In, { Scale = 0 })
	task.delay(HudKit.T.leave, function()
		if c.turn == mine then
			c.button.Visible = false
		end
	end)
end

-- `icon` is "" for a button that brings its own face
local function control(icon: string, text: string?, x: number, high: boolean, size: number, color: Color3, onDown: () -> (), onUp: () -> ()): Control
	local b = K.new("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Text = "", AutoButtonColor = false, ZIndex = 2, Visible = false }, gui) :: TextButton
	K.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, b)
	K.new("UIStroke", { Color = color, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	local c: Control = {
		button = b,
		scale = K.new("UIScale", { Scale = 0 }, b),
		out = false,
		turn = 0,
		icon = icon ~= "" and HudKit.icon(b, icon, UDim2.fromScale(0.46, 0.46), UDim2.fromScale(0.5, text and 0.4 or 0.5), K.CREAM, K.INK) or nil,
		label = text and K.text(b, text, 14, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.77), Size = UDim2.fromScale(0.72, 0.2), TextScaled = true, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center }) or nil,
		x = x,
		high = high,
		size = size,
	}
	setLook(c, false)
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch and c.out then
			setLook(c, true)
			onDown()
		end
	end)
	b.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch and c.out then
			setLook(c, false)
			onUp()
		end
	end)
	table.insert(controls, c)
	return c
end

-- steering: bottom-left pair
local pressed = { left = 0, right = 0 } -- when each went down; 0: it is up
local function steer()
	-- the later thumb wins, and the other takes over again when it lifts
	InputState.steer = pressed.left == pressed.right and 0 or pressed.left > pressed.right and -1 or 1
end
for side, x in { left = 0.08, right = 0.2 } do
	control(side, nil, x, false, 1, K.TEAL, function()
		pressed[side] = os.clock()
		steer()
	end, function()
		pressed[side] = 0
		steer()
	end)
end

-- right cluster. The engine runs by itself unless braking: two thumbs can't do it all
control("brake", "BRAKE", 0.67, false, 0.85, K.BAD, function()
	InputState.brake = true
	InputState.throttle = false
end, function()
	InputState.brake = false
	InputState.throttle = true
end)
local skid = control("skid", "SKID", 0.79, false, 1, K.BRASS, function()
	InputState.drift = true
end, function()
	InputState.drift = false
end)
-- the same button does tricks in the air: say so while it does
local offRoadAt: number? = nil
local flying = false
RunService.Heartbeat:Connect(function()
	if not skid.out or not skid.label then
		return
	end
	local air = State.phase == "rolling" and not State.grounded
	offRoadAt = air and (offRoadAt or os.clock()) or nil
	local now = offRoadAt ~= nil and os.clock() - offRoadAt > Tuning.TrickAfter
	if now ~= flying then
		flying = now
		skid.label.Text = now and "FLIP" or "SKID"
		skid.button.BackgroundColor3 = now and K.TEAL or K.INK
		if now then
			skid.scale.Scale = 1.15
			HudKit.ease(skid.scale, HudKit.T.enter, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
		end
	end
end)
local function liftDown()
	InputState.launchHeld = true
	InputState.glideHeld = true
end
local function liftUp()
	InputState.launchHeld = false
	InputState.glideHeld = false
end
control("glide", "GLIDE", 0.91, false, 1, K.CORAL, liftDown, liftUp)
-- back on the road. No restart here: a resting thumb must not throw a race away
control("back", nil, 0.07, true, 0.66, K.SAND, function()
	Bus.fire("recoverDown")
	Bus.fire("recoverUp")
end, function() end)
control("horn", nil, 0.17, true, 0.66, K.SAND, function()
	Bus.fire("horn")
end, function() end)

-- the mask: its dial is the button (docs/19, 9.4)
local mask = control("", nil, 0.73, true, 1, K.BRASS, function()
	Bus.fire("maskDown")
end, function() end)
NerveDial.new(mask.button)

-- At the start line the event list covers the right side, so there is one wide button, at
-- the bottom left: in the middle the gauge would lie on top of it. The driving buttons come out once the rig is rolling.
local steam = control("steam", "HOLD FOR STEAM", 0.16, false, 1, K.CORAL, liftDown, liftUp)
if steam.icon then
	steam.icon.Size = UDim2.fromScale(0.62, 0.62)
	steam.icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
	steam.icon.Position = UDim2.fromScale(0.17, 0.5)
end
if steam.label then
	steam.label.Position = UDim2.fromScale(0.61, 0.5)
	steam.label.Size = UDim2.fromScale(0.64, 0.42)
end

-- Round needs pixels: a share of the height, but always something a thumb can hit. The
-- bottom row also has to stay under the gadget button, which ends 132 pixels up.
local GADGET_BOTTOM = 132
local function resize()
	local screen = gui.AbsoluteSize
	local thumb = math.floor(math.clamp(math.min(screen.Y * 0.19, screen.X * 0.115), 54, 104))
	local gap = math.min(screen.Y * 0.085, GADGET_BOTTOM - 6 - thumb)
	for _, c in controls do
		if c == steam then
			c.button.Position = UDim2.fromScale(c.x, 0.89)
			c.button.Size = UDim2.fromScale(0.26, 0.18)
			continue
		end
		local d = math.floor(thumb * c.size)
		local up = c.high and gap + thumb + 8 + d / 2 or gap + d / 2
		c.button.Position = UDim2.new(c.x, 0, 1, -up)
		c.button.Size = UDim2.fromOffset(d, d)
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
resize()

-- A button hidden under a thumb never reports the thumb lifting, so let go of everything
-- whenever the set of buttons changes.
local function letGo()
	pressed.left, pressed.right = 0, 0
	InputState.steer = 0
	InputState.throttle = gui.Enabled
	InputState.brake = false
	InputState.drift = false
	liftUp()
	for _, c in controls do
		setLook(c, false)
	end
end

type Stage = "waiting" | "rolling" | "over"
local function arrange(stage: Stage)
	for _, c in controls do
		setOut(c, stage == (c == steam and "waiting" or "rolling") and (c ~= mask or State.maskId ~= ""))
	end
	if gui.Enabled then -- a keyboard player's inputs are none of our business
		letGo()
	end
end
arrange("waiting")
Bus.on("launch", function()
	arrange("rolling")
end)
Bus.on("reset", function()
	arrange("waiting")
end)
Bus.on("finished", function()
	arrange("over") -- the results card has its own buttons
end)

-- visible in play mode, while the player is using the touchscreen
local playing = false
local function refresh()
	gui.Enabled = playing and Prompts.onTouch()
	GuiService.TouchControlsEnabled = not playing -- Roblox's own thumbstick is for walking
	letGo()
end
Bus.on("playMode", function(active: boolean)
	playing = active
	refresh()
end)
Prompts.watch(refresh)
