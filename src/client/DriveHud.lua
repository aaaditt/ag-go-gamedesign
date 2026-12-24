--!strict
-- The driver's instruments: a brass speedometer, a boiler gauge for the launch and a
-- three-lamp skid meter. Reads DriveState; its short messages go through the Director.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Director = require(Shared:WaitForChild("Director"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local State = require(Shared:WaitForChild("DriveState"))
local Tuning = require(Shared:WaitForChild("Tuning"))

local Hud = {}

local CENTER = Enum.TextXAlignment.Center
local BRASS_DARK = Color3.fromRGB(150, 98, 38)
local RED = Color3.fromRGB(214, 66, 52)

local gui = K.screen("DriveHUD", 1)

-- ============ gauge parts ============
-- angles are in degrees from straight up, clockwise, like a clock hand
local function polar(center: Vector2, radius: number, angle: number): UDim2
	local a = math.rad(angle)
	return UDim2.fromOffset(center.X + math.sin(a) * radius, center.Y - math.cos(a) * radius)
end

local function metal(target: Instance)
	K.new("UIGradient", { Rotation = 60, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 232, 168)),
		ColorSequenceKeypoint.new(0.45, K.BRASS),
		ColorSequenceKeypoint.new(1, BRASS_DARK),
	}) }, target)
end

local function rim(target: GuiObject, thickness: number): UIStroke
	local stroke = K.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = thickness, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, target)
	metal(stroke)
	return stroke
end

-- a dark enamel face, a little lighter at the top as if lit
local function face(parent: Instance, size: number, pos: UDim2): Frame
	local f = K.frame(parent, UDim2.fromOffset(size, size), pos, Color3.new(1, 1, 1), size // 2)
	K.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(K.INK2, K.INK) }, f)
	return f
end

local function tick(parent: Instance, center: Vector2, radius: number, angle: number, size: Vector2, color: Color3)
	local t = K.frame(parent, UDim2.fromOffset(size.X, size.Y), polar(center, radius, angle), color)
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Rotation = angle
end

-- a coloured band, laid as short overlapping blocks
local function band(parent: Instance, center: Vector2, radius: number, from: number, to: number, thick: number, color: Color3)
	local n = math.max(math.ceil(math.abs(to - from) / 6), 1)
	local each = (to - from) / n
	for i = 1, n do
		tick(parent, center, radius, from + (i - 0.5) * each, Vector2.new(math.rad(each) * (radius + thick / 2) + 0.5, thick), color)
	end
end

-- the hand turns by rotating an empty square that carries it
local function needle(parent: Instance, center: Vector2, length: number): Frame
	local arm = K.frame(parent, UDim2.fromOffset(length * 2, length * 2), UDim2.fromOffset(center.X, center.Y), nil)
	arm.AnchorPoint = Vector2.new(0.5, 0.5)
	local hand = K.frame(arm, UDim2.new(0, 5, 0.62, 0), UDim2.fromScale(0.5, 0), K.CORAL, 3)
	hand.AnchorPoint = Vector2.new(0.5, 0)
	local cap = K.frame(parent, UDim2.fromOffset(20, 20), UDim2.fromOffset(center.X, center.Y), Color3.new(1, 1, 1), 10)
	cap.AnchorPoint = Vector2.new(0.5, 0.5)
	metal(cap)
	return arm
end

-- ============ speedometer ============
-- It hangs to the left of the gadget button. On a phone the right corner belongs to the
-- buttons, so there it moves to the middle.
local DIAL, DIAL_MAX, SWEEP = 164, 160, 125
local corner = K.frame(gui, UDim2.fromOffset(DIAL, DIAL), UDim2.new(), nil)
corner.AnchorPoint = Vector2.new(1, 1)
K.fit(corner)
local cornerGlide = HudKit.glide(corner, UDim2.fromOffset(0, 300))
local dial = face(corner, DIAL, UDim2.new())
local dialRim = rim(dial, 6)
local mid = Vector2.new(DIAL / 2, DIAL / 2)
local function speedAngle(v: number): number
	return -SWEEP + 2 * SWEEP * math.clamp(v / DIAL_MAX, 0, 1.04)
end
band(dial, mid, 72, speedAngle(110), speedAngle(DIAL_MAX), 7, RED)
for v = 0, DIAL_MAX, 10 do
	local major = v % 20 == 0
	tick(dial, mid, major and 69 or 71, speedAngle(v), Vector2.new(major and 3 or 2, major and 13 or 8), K.CREAM)
	if major then
		local n = K.text(dial, tostring(v), 14, { Size = UDim2.fromOffset(30, 16), Position = polar(mid, 51, speedAngle(v)), AnchorPoint = Vector2.new(0.5, 0.5), FontFace = K.DISPLAY, TextXAlignment = CENTER, TextColor3 = K.SAND })
		n.TextTransparency = 0.15
	end
end
local speedNeedle = needle(dial, mid, 64)
local speedLabel = K.text(dial, "0", 36, { Size = UDim2.fromOffset(80, 36), Position = UDim2.fromOffset(DIAL / 2 - 40, 101), FontFace = K.DISPLAY, TextXAlignment = CENTER })
K.text(dial, "mph", 14, { Size = UDim2.fromOffset(60, 16), Position = UDim2.fromOffset(DIAL / 2 - 30, 136), TextXAlignment = CENTER, TextColor3 = K.SAND })
local recover = K.text(corner, "", 16, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(0, -20, 1, 0), Size = UDim2.fromOffset(330, 24), TextXAlignment = Enum.TextXAlignment.Right, TextStrokeTransparency = 1, TextTransparency = 1 })

local function placeDial()
	if Prompts.onTouch() then -- low enough to stay off the road ahead
		cornerGlide.moveTo(UDim2.new(0.39, 0, 1, -8))
	else -- clear of the gadget button, which grows with the screen
		local fit = corner:FindFirstChildOfClass("UIScale")
		cornerGlide.moveTo(UDim2.new(1, -46 - 112 * (fit and fit.Scale or 1), 1, -18))
	end
end
local fitScale = corner:FindFirstChildOfClass("UIScale")
if fitScale then
	fitScale:GetPropertyChangedSignal("Scale"):Connect(placeDial)
end

-- ============ boiler gauge ============
local launch = K.frame(gui, UDim2.fromOffset(700, 180), UDim2.new(0.5, 0, 1, -8), nil)
launch.AnchorPoint = Vector2.new(0.5, 1)
K.fit(launch)
local launchGlide = HudKit.glide(launch, UDim2.fromOffset(0, 320))
local hintPlate = K.frame(launch, UDim2.fromOffset(500, 40), UDim2.fromOffset(100, 0), K.INK, 20)
hintPlate.BackgroundTransparency = 0.12
local launchHint = K.text(launch, "", 24, { Size = UDim2.new(1, 0, 0, 40), FontFace = K.DISPLAY, TextXAlignment = CENTER, TextStrokeTransparency = 0.35 })
local STEAM = 226
local boiler = K.frame(launch, UDim2.fromOffset(STEAM + 16, 132), UDim2.new(0.5, 0, 0, 48), nil)
boiler.AnchorPoint = Vector2.new(0.5, 0)
-- Half a dial: the round face is cut off by its window. Things that are rotated can't be
-- cut that way, so the marks and the needle lie on top instead of inside.
local window = K.frame(boiler, UDim2.new(1, 0, 0, 122), UDim2.new(), nil)
window.ClipsDescendants = true
local boilerFace = face(window, STEAM, UDim2.fromOffset(8, 8))
rim(boilerFace, 7)
local base = K.frame(boiler, UDim2.new(1, 0, 0, 12), UDim2.fromOffset(0, 118), Color3.new(1, 1, 1), 6)
metal(base)
local hub = Vector2.new(STEAM / 2 + 8, 112)
local function steamAngle(c: number): number
	return -78 + 156 * math.clamp(c / Tuning.LaunchOverSteam, 0, 1)
end
local sweetFrom, sweetTo = Tuning.LaunchSweetZone[1], Tuning.LaunchSweetZone[2]
band(boiler, hub, 90, steamAngle(0), steamAngle(sweetFrom), 8, K.INK3)
band(boiler, hub, 90, steamAngle(sweetFrom), steamAngle(sweetTo), 18, K.GOOD)
band(boiler, hub, 90, steamAngle(sweetTo), steamAngle(Tuning.LaunchOverSteam), 10, RED)
for i = 0, 5 do
	tick(boiler, hub, 78, steamAngle(i * 0.17), Vector2.new(2, 9), K.CREAM)
end
local steamWord = K.text(boiler, "STEAM", 18, { Size = UDim2.fromOffset(100, 20), Position = UDim2.fromOffset(hub.X - 50, 58), FontFace = K.DISPLAY, TextXAlignment = CENTER, TextColor3 = K.SAND })
local steamNeedle = needle(boiler, hub, 92)
local boilerRest = boiler.Position

-- ============ skid meter ============
local skid = K.frame(gui, UDim2.fromOffset(270, 20), UDim2.new(0.5, 0, 1, -40), K.INK, 10)
skid.AnchorPoint = Vector2.new(0.5, 1)
K.fit(skid)
local skidGlide = HudKit.glide(skid, UDim2.fromOffset(0, 90))
rim(skid, 3)
local lamps: { Frame } = {}
local lampGlow: { UIStroke } = {}
for i = 1, 3 do
	local cell = K.frame(skid, UDim2.new(1 / 3, -6, 1, -8), UDim2.new((i - 1) / 3, 3, 0, 4), K.INK2, 6)
	lamps[i] = K.frame(cell, UDim2.fromScale(0, 1), UDim2.new(), Tuning.DriftColors[i], 6)
	lampGlow[i] = K.new("UIStroke", { Color = K.CREAM, Thickness = 2, Enabled = false }, cell)
end

-- ============ messages ============
function Hud.flash(text: string, seconds: number, color: Color3?)
	Director.say({ kind = "callout", key = "drive", text = text, seconds = seconds, color = color, low = true })
end

Prompts.watch(function()
	recover.Text = Prompts.get("recover")
	launchHint.Text = Prompts.get("launch")
	placeDial()
end)

-- ============ every frame ============
local shownSpeed, shownCharge = 0, 0
local lastPhase, lastWhole, lastStage, wasBoosting = "", -1, 0, false
local wasWrong, stuckFor, helping = false, 0, false
RunService.RenderStepped:Connect(function(dt)
	local phase = State.phase
	if phase ~= lastPhase then
		lastPhase = phase
		launchGlide.show(phase == "ready")
		cornerGlide.show(phase == "rolling")
		stuckFor = 0
		if phase == "ready" then
			shownSpeed = 0
		end
	end
	local wrong = phase == "rolling" and State.wrongWay
	if wrong ~= wasWrong then
		wasWrong = wrong
		if wrong then
			Director.say({ kind = "wrongWay", key = "wrongWay", text = "WRONG WAY", icon = "back", color = RED })
		else
			Director.cancel("wrongWay")
		end
	end
	local skidding = phase == "rolling" and State.drifting and State.grounded
	skidGlide.show(skidding)
	-- the way back is only worth reading when you are going nowhere
	stuckFor = phase == "rolling" and State.speed < 8 and stuckFor + dt or 0
	local help = wrong or stuckFor > 1.2
	if help ~= helping then
		helping = help
		K.tween(recover, HudKit.T.enter, { TextTransparency = help and 0 or 1, TextStrokeTransparency = help and 0.5 or 1 })
	end

	if phase == "ready" then
		local charge = State.charging and State.charge or 0
		shownCharge += (charge - shownCharge) * (1 - math.exp(-25 * dt))
		local boiling = charge > sweetTo
		local shiver = 0
		if charge > 0 then -- a needle under pressure is never quite still
			shiver = (math.random() - 0.5) * (boiling and 7 or 1.5)
		end
		steamNeedle.Rotation = steamAngle(shownCharge) + shiver
		local text, color = "STEAM", K.SAND
		if boiling then
			text, color = "TOO HOT", K.BAD
		elseif charge >= sweetFrom then
			text, color = "NOW!", K.GOOD
		end
		if steamWord.Text ~= text then
			steamWord.Text, steamWord.TextColor3 = text, color
		end
		boiler.Position = boilerRest + UDim2.fromOffset(boiling and math.random(-2, 2) or 0, 0)
	elseif phase == "rolling" then
		shownSpeed += (State.speed - shownSpeed) * (1 - math.exp(-14 * dt))
		local boosting = State.boost > 0
		speedNeedle.Rotation = speedAngle(shownSpeed) + (boosting and (math.random() - 0.5) * 4 or 0)
		local whole = math.floor(State.speed)
		if whole ~= lastWhole then
			lastWhole = whole
			speedLabel.Text = tostring(whole)
		end
		if boosting ~= wasBoosting then
			wasBoosting = boosting
			K.tween(speedLabel, HudKit.T.quick, { TextColor3 = boosting and K.BRASS or K.CREAM })
			K.tween(dialRim, HudKit.T.quick, { Thickness = boosting and 9 or 6 })
		end
		if skidding then
			local from = 0
			for i, t in Tuning.DriftStageTimes do
				lamps[i].Size = UDim2.fromScale(math.clamp((State.driftTime - from) / (t - from), 0, 1), 1)
				from = t
			end
		end
		if State.stage ~= lastStage then
			for i, glow in lampGlow do
				glow.Enabled = i <= State.stage
			end
			if State.stage > lastStage then
				K.pop(skid)
			end
			lastStage = State.stage
		end
	end
end)

return Hud
