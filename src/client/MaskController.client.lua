--!strict
-- Keeps the mask's meter and decides when its ability may start (docs/19, section 3). Good
-- driving fills it, KartController does the driving, the server only counts.
--
-- Fires "maskMove"(move) for KartController, "maskUsed"(id), "maskFull" as it becomes ready
-- and "maskNo" for a press that came too early: that one costs nothing.
--
-- For testing, in Studio only: the player attribute TestMask, set on the server, uses the
-- mask by itself whenever it can. `true` does it with the worn mask, a mask's id with that
-- one. TestNerve adds so much Nerve a second, and TestMaskLog tells what came of each use.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Company = require(Shared:WaitForChild("Company"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local InputState = require(Shared:WaitForChild("InputState"))
local K = require(Shared:WaitForChild("UIKit"))
local Masks = require(Shared:WaitForChild("Masks"))
local Nerve = require(Shared:WaitForChild("Nerve"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local State = require(Shared:WaitForChild("DriveState"))
local NerveDial = require(script.Parent:WaitForChild("NerveDial"))

local player = Players.LocalPlayer
local useRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseMask") :: RemoteEvent

local PULL_FROM, PULL_TO = 20, 250 -- studs ahead at which the Lodestone can hold somebody
local AFTER_MENU = 0.25 -- the B that closed a menu must not use the mask as well
local TEST = RunService:IsStudio()

-- ============ which mask ============
local def: Masks.MaskDef? = nil
local function readMask()
	local id = (player:GetAttribute("MaskId") :: string?) or ""
	local test = TEST and player:GetAttribute("TestMask")
	if type(test) == "string" and Masks.byId[test] then
		id = test
	end
	def = Masks.byId[id]
	State.maskId = def and id or ""
end
readMask()
player:GetAttributeChangedSignal("MaskId"):Connect(readMask)
player:GetAttributeChangedSignal("TestMask"):Connect(readMask)

-- ============ the meter ============
local racing = false
local nerve = 0
local readyAt = 0 -- the pause between two uses
local againUntil = 0 -- Twin Spark's second dash is waiting
local lastNear = 0
local airFor, tricked, borrowed = 0, false, false -- this flight; borrowed: a mask or a cannon began it

local function gain(amount: number)
	if racing and State.mask == "" then
		nerve = Nerve.add(nerve, amount)
	end
end
local function fresh()
	nerve = def and Nerve.start(def) or 0
	readyAt, againUntil, lastNear = 0, 0, 0
	airFor, tricked, borrowed = 0, false, false
	State.nerve, State.maskReady = nerve / Masks.NERVE.full, false
end

Bus.on("launch", function()
	readMask()
	fresh()
	racing = def ~= nil
end)
for _, event in { "reset", "finished" } do
	Bus.on(event, function()
		racing = false
		fresh()
	end)
end
Bus.on("recovered", function()
	airFor, tricked, borrowed = 0, false, false -- falling off is not flying
end)
Bus.on("skidBoost", function(stage: number)
	if def then
		gain(Nerve.skid(def, stage))
	end
end)
Bus.on("trick", function()
	tricked = true
end)
Bus.on("trickLanded", function(count: number)
	if def and not borrowed and not State.maskFlight then
		gain(Nerve.tricks(def, count))
	end
end)
Bus.on("cannon", function()
	borrowed = true
end)
Bus.on("nearMiss", function()
	if os.clock() - lastNear >= Masks.NERVE.nearMissGap then
		lastNear = os.clock()
		gain(Masks.NERVE.nearMiss)
	end
end)
Bus.on("loopPerfect", function()
	gain(Masks.NERVE.loopPerfect)
end)
Bus.on("loopDone", function()
	gain(Masks.NERVE.loopDone)
end)

-- ============ using it ============
local uses = 0
local function start(d: Masks.MaskDef)
	Bus.fire("maskMove", d.move)
	Bus.fire("maskUsed", d.id) -- after it, so that State.mask already says what it became
	if TEST then
		uses += 1
		local chassis = State.chassis
		local at = chassis and chassis.Position or Vector3.zero
		player:SetAttribute("TestMaskLog", ("%d: %s gave %s at %d, %d, %d, speed %d"):format(uses, d.id, State.mask, at.X, at.Y, at.Z, State.speed))
	end
end

local menuAt = -math.huge
local function press()
	local d = def
	if not (racing and d) or K.menuOpen() or os.clock() - menuAt < AFTER_MENU then
		return
	end
	local now = os.clock()
	if not State.maskOk then
		Bus.fire("maskNo")
	elseif now < againUntil then
		againUntil = 0
		start(d)
	elseif not Nerve.isFull(nerve) or now < readyAt then
		Bus.fire("maskNo")
	else
		nerve = 0
		readyAt = now + Masks.COOLDOWN
		againUntil = d.move.again and now + d.move.seconds + d.move.again or 0
		start(d)
		useRemote:FireServer()
	end
end
Bus.on("maskDown", press) -- the button on a touchscreen

-- keyboard and gamepad. The context is off whenever E or B means something else
local chatBar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
local context = K.new("InputContext", { Name = "MaskInput", Enabled = false }, nil) :: InputContext
local action = K.new("InputAction", { Name = "UseMask", Type = Enum.InputActionType.Bool }, context) :: InputAction
for _, code in { Enum.KeyCode.E, Enum.KeyCode.ButtonB } do
	K.new("InputBinding", { KeyCode = code }, action)
end
local inputs = ReplicatedStorage:FindFirstChild("Inputs") or K.new("Folder", { Name = "Inputs" }, ReplicatedStorage)
context.Parent = inputs
action.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() == nil and not (chatBar and chatBar.IsFocused) then
		press()
	end
end)

-- ============ the dial ============
local SIZE = 84
local gui = K.screen("MaskHUD", 2)
local btn = K.new("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(SIZE, SIZE), BackgroundTransparency = 1, Text = "" }, gui) :: TextButton
K.fit(btn)
local glide = HudKit.glide(btn, UDim2.fromOffset(240, 0))
NerveDial.new(btn)
btn.Activated:Connect(press)
-- straight over the gadget button, which grows and shrinks around a middle 188 px up
local function place()
	local scale = (btn:FindFirstChildOfClass("UIScale") :: UIScale):GetAttribute("Rest") :: number
	glide.moveTo(UDim2.new(1, -84, 1, -188 - math.floor(110 * scale)))
end
place()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	task.defer(place) -- once K.fit has set the new size
end)
local keyHint = K.text(btn, "E", 18, { Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -24, 0, -4), ZIndex = 4, BackgroundTransparency = 0, BackgroundColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center, FontFace = K.DISPLAY })
K.corner(keyHint, 15)
K.new("UIStroke", { Color = K.BRASS, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, keyHint)
Prompts.watch(function()
	keyHint.Text = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and "B" or "E"
end)

-- ============ every step ============
RunService.Heartbeat:Connect(function(dt)
	if K.menuOpen() then
		menuAt = os.clock()
	end
	local listening = racing and not K.menuOpen()
	if context.Enabled ~= listening then
		context.Enabled = listening
	end
	glide.show(racing and not Prompts.onTouch())
	keyHint.Visible = State.maskReady -- the key only shows when pressing it does something
	local d = def
	if not (racing and d) then
		InputState.racerAhead = false
		return
	end

	if State.phase == "rolling" then
		gain(Masks.NERVE.perSecond * dt)
		if State.grounded then
			if airFor > 0 and not borrowed then
				gain(Nerve.air(airFor, tricked))
			end
			airFor, tricked, borrowed = 0, false, false
		else
			airFor += dt
			borrowed = borrowed or State.maskFlight
		end
	end

	local ahead = false
	if State.mask == "pull" then
		for _, near in Company.near do
			ahead = ahead or (near.gap > PULL_FROM and near.gap < PULL_TO)
		end
	end
	InputState.racerAhead = ahead

	local now = os.clock()
	local test = TEST and player:GetAttribute("TestMask")
	if TEST then
		gain(((player:GetAttribute("TestNerve") :: number?) or 0) * dt)
	end
	local again = now < againUntil and State.mask == ""
	local ready = State.mask == "" and (again or Nerve.isFull(nerve) and now >= readyAt)
	State.nerve = again and 1 or nerve / Masks.NERVE.full
	if ready and not State.maskReady then
		Bus.fire("maskFull")
	end
	State.maskReady = ready
	-- the second of two dashes waits a little, or a test would see one long one
	if test and ready and State.maskOk and (not again or againUntil - now < (d.move.again or 0) - 2) then
		press()
	end
end)
