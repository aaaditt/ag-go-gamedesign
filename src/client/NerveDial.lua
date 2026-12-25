--!strict
-- The mask's meter: its picture on a round enamel face, inside a ring of lamps. Three states:
--   filling  the picture is dim, the ring fills with Nerve
--   ready    bright, with a gentle pulse. For a mask that flies, a badge says what a press
--            would do here: a rising arrow = fly, ">>" = only a dash (State.maskFlies)
--   active   the ring runs down with the ability's time, and its name pops up beside the dial
-- MaskController hangs one over the gadget button; on a touchscreen it is the face of the
-- button itself. Everything is a share of the parent's size, so it fits both.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local MaskIcons = require(Shared:WaitForChild("MaskIcons"))
local Masks = require(Shared:WaitForChild("Masks"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local State = require(Shared:WaitForChild("DriveState"))

local player = game:GetService("Players").LocalPlayer
local TICKS = 24
local MIDDLE = Vector2.new(0.5, 0.5)
local HALF = UDim2.fromScale(0.5, 0.5)
local WORD_TIME = 0.8 -- seconds the ability's name stays up
local STEADY = 0.2 -- seconds a new "fly or dash" must hold before the badge changes

type Mode = "filling" | "ready" | "active"

local NerveDial = {}

local function round(target: GuiObject)
	K.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, target)
end
-- a stroke of an arrow, in shares of its holder
local function stroke(holder: Frame, x: number, y: number, w: number, h: number, turn: number)
	local f = K.frame(holder, UDim2.fromScale(w, h), UDim2.fromScale(x, y), K.CREAM)
	f.AnchorPoint, f.Rotation = MIDDLE, turn
	round(f)
end

-- fills `parent`, which must be square
function NerveDial.new(parent: GuiObject)
	local body = K.frame(parent, UDim2.fromScale(1, 1), HALF, K.INK) -- this shakes; the button stays put
	body.AnchorPoint = MIDDLE
	body.ZIndex = 3
	round(body)
	local rim = K.edge(body, 3)
	local halo = K.new("UIStroke", { Thickness = 5, Transparency = 1 }, K.frame(body, UDim2.new(1, 8, 1, 8), UDim2.fromOffset(-4, -4))) :: UIStroke
	K.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, halo.Parent)

	local ticks: { Frame } = {}
	for i = 1, TICKS do
		local a = (i - 1) / TICKS * 2 * math.pi
		local t = K.frame(body, UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.5 + math.sin(a) * 0.42, 0.5 - math.cos(a) * 0.42), K.CREAM)
		t.AnchorPoint, t.Rotation = MIDDLE, math.deg(a)
		ticks[i] = t
	end

	-- dims the picture until it is ready
	local veil = K.frame(body, UDim2.fromScale(0.74, 0.74), HALF, K.INK)
	veil.AnchorPoint, veil.ZIndex = MIDDLE, 3
	round(veil)

	-- what a press would do here
	local badge = K.frame(body, UDim2.fromScale(0.4, 0.4), UDim2.fromScale(0.14, 0.16), K.INK)
	badge.AnchorPoint, badge.ZIndex, badge.Visible = MIDDLE, 4, false
	round(badge)
	local badgeRim = K.new("UIStroke", { Thickness = 2 }, badge) :: UIStroke
	local up = K.frame(badge, UDim2.fromScale(1, 1), HALF)
	up.AnchorPoint = MIDDLE
	stroke(up, 0.38, 0.4, 0.42, 0.14, -45)
	stroke(up, 0.62, 0.4, 0.42, 0.14, 45)
	stroke(up, 0.5, 0.54, 0.14, 0.5, 0)
	local along = K.frame(badge, UDim2.fromScale(1, 1), HALF)
	along.AnchorPoint = MIDDLE
	for _, x in { 0.36, 0.62 } do
		stroke(along, x, 0.39, 0.34, 0.13, 45)
		stroke(along, x, 0.61, 0.34, 0.13, -45)
	end

	local picture: Frame? = nil
	local pictureScale: UIScale? = nil
	local drawnAs = ""
	local function draw()
		local id = State.maskId
		local px = math.floor(parent.Size.X.Offset * 0.6)
		local finish = (player:GetAttribute("MaskFinish") :: string?) or "plain"
		local as = ("%s %s %d"):format(id, finish, px)
		if as == drawnAs or not Masks.byId[id] or px < 8 then
			return
		end
		drawnAs = as
		if picture then
			picture:Destroy()
		end
		local p = MaskIcons.draw(body, id, UDim2.fromOffset(px, px), HALF, finish)
		p.AnchorPoint, p.Position, p.ZIndex = MIDDLE, HALF, 2
		picture, pictureScale = p, K.new("UIScale", {}, p)
	end

	-- the running ability's time
	local began, lasts = 0, 1
	-- fly or dash: what the badge says, and what it may say next
	local flies: boolean?, flipTo: boolean?, flipAt = nil, nil, 0

	local shown, shownMode, shownFlies = -1, "" :: Mode | "", nil :: boolean?
	RunService.RenderStepped:Connect(function()
		if not parent.Visible then
			return
		end
		draw()
		local def = Masks.byId[State.maskId]
		if not def then
			return
		end
		local now = os.clock()
		if State.maskFlies ~= flipTo then
			flipTo, flipAt = State.maskFlies, now
		elseif flies ~= flipTo and now - flipAt >= STEADY then
			flies = flipTo
		end

		local mode: Mode = State.mask ~= "" and "active" or State.maskReady and "ready" or "filling"
		local share = mode == "active" and math.clamp(1 - (now - began) / lasts, 0, 1) or State.nerve
		-- running down, the last lamp stays lit until it is really over
		local lit = mode == "active" and math.max(math.ceil(share * TICKS), 1) or math.floor(share * TICKS + 0.001)
		if lit ~= shown or mode ~= shownMode or flies ~= shownFlies then
			if mode == "ready" and shownMode ~= "ready" then
				K.pop(body)
			end
			if mode ~= shownMode then
				K.tween(veil, HudKit.T.quick, { BackgroundTransparency = mode == "filling" and 0.4 or 1 })
			end
			shown, shownMode, shownFlies = lit, mode, flies
			local on = mode == "active" and K.CREAM or mode == "ready" and def.color or def.color:Lerp(K.INK, 0.3)
			for i, t in ticks do
				t.BackgroundColor3 = i <= lit and on or K.CREAM
				t.BackgroundTransparency = i <= lit and 0 or 0.84
			end
			body.BackgroundColor3 = mode == "active" and def.color:Lerp(K.INK, 0.35) or mode == "ready" and def.color:Lerp(K.INK, 0.65) or K.INK
			halo.Color, badgeRim.Color = def.color, def.color
			rim.Thickness = mode == "filling" and 3 or 4
			badge.Visible = mode == "ready" and flies ~= nil
			up.Visible, along.Visible = flies == true, flies == false
		end

		local swell = 0
		if mode == "ready" then
			-- calmer where a flight would only be a dash
			local calm = flies == false
			local wave = math.sin(now * (calm and 2.5 or 5))
			halo.Transparency = calm and 0.6 + 0.15 * wave or 0.35 + 0.3 * wave
			swell = wave * (calm and 0.015 or 0.04)
			if flies then
				up.Position = UDim2.fromScale(0.5, 0.58 - 0.16 * (now * 1.4 % 1)) -- lifting
			end
		else
			halo.Transparency = mode == "active" and 0.2 or 1
		end
		if pictureScale then
			pictureScale.Scale = 1 + swell
		end
	end)

	-- the ability's name: left of the dial, or over it on a touchscreen, where other buttons
	-- stand on both sides
	local word = K.text(parent, "", 30, { Size = UDim2.fromOffset(220, 36), FontFace = K.DISPLAY, TextTransparency = 1, ZIndex = 5 })
	local wordEdge = K.new("UIStroke", { Color = K.INK, Thickness = 3, Transparency = 1 }, word) :: UIStroke
	local wordScale = HudKit.scaler(word)
	Prompts.watch(function()
		local touch = Prompts.onTouch()
		word.AnchorPoint = touch and Vector2.new(0, 1) or Vector2.new(1, 0.5)
		word.Position = touch and UDim2.fromOffset(0, -8) or UDim2.new(0, -14, 0.5, 0)
		word.TextXAlignment = touch and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right
	end)
	local wordRun = 0
	local function say(text: string, color: Color3)
		wordRun += 1
		local mine = wordRun
		word.Text, word.TextColor3 = text, color:Lerp(K.CREAM, 0.3)
		K.tween(word, 0, { TextTransparency = 0 }) -- also ends a fade still under way
		K.tween(wordEdge, 0, { Transparency = 0 })
		HudKit.punch(wordScale, 1.35)
		task.delay(WORD_TIME - HudKit.T.leave, function()
			if wordRun == mine then
				K.tween(word, HudKit.T.leave, { TextTransparency = 1 })
				K.tween(wordEdge, HudKit.T.leave, { Transparency = 1 })
			end
		end)
	end

	-- "not yet"
	Bus.on("maskNo", function()
		if parent.Visible then
			K.shake(body)
		end
	end)
	Bus.on("maskUsed", function(id: string)
		HudKit.punch(body:FindFirstChildOfClass("UIScale") :: UIScale, 1.3)
		local def = Masks.byId[id]
		if not def or State.mask == "" then
			return
		end
		-- a hop or float with no room has become a dash (KartController)
		local instead = State.mask == Masks.INSTEAD.kind and (def.move.kind == "hop" or def.move.kind == "float")
		began, lasts = os.clock(), instead and Masks.INSTEAD.seconds or def.move.seconds
		say(instead and "DASH" or def.ability:upper(), def.color)
	end)
	Bus.on("maskBurst", function(count: number) -- each stack Old Ram bursts adds time
		local def = Masks.byId[State.maskId]
		if def and def.move.longer then
			lasts = def.move.seconds + math.min(count * def.move.longer, def.move.longest or 0)
		end
	end)
	K.new("UIScale", {}, body):SetAttribute("Rest", 1) -- a pop in the middle of a punch must not keep its size
	return body
end

return NerveDial
