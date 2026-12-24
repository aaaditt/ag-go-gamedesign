--!strict
-- What the race screens share on top of UIKit: icons drawn from plain UI shapes (so they
-- are crisp at any size and need no image assets), a punch animation that always returns
-- to its resting size, and a fit that keeps race text readable on phones.

local TweenService = game:GetService("TweenService")
local K = require(script.Parent:WaitForChild("UIKit"))

local HudKit = {}

local PLACES = { "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th" }
function HudKit.place(n: number): string
	return PLACES[n] or tostring(n)
end

HudKit.MEDALS = { Color3.fromRGB(222, 150, 104), Color3.fromRGB(200, 212, 226), K.BRASS } -- bronze, silver, gold

-- ============ icons ============
-- Every icon is drawn in a unit square. bar(x, y, w, h, turn, back) is centred on x, y;
-- `back` paints in the background colour, to cut a hole.
type Bar = (x: number, y: number, w: number, h: number, turn: number?, back: boolean?) -> ()
type Disc = (x: number, y: number, d: number, back: boolean?) -> ()

local function squiggle(bar: Bar, x: number, y: number)
	bar(x, y, 0.28, 0.11, 112)
	bar(x, y + 0.23, 0.28, 0.11, 68)
end

local ICONS: { [string]: (Bar, Disc) -> () } = {
	left = function(bar)
		bar(0.46, 0.35, 0.5, 0.16, -45)
		bar(0.46, 0.65, 0.5, 0.16, 45)
	end,
	right = function(bar)
		bar(0.54, 0.35, 0.5, 0.16, 45)
		bar(0.54, 0.65, 0.5, 0.16, -45)
	end,
	brake = function(bar)
		bar(0.5, 0.5, 0.66, 0.66)
		for _, y in { 0.34, 0.5, 0.66 } do
			bar(0.5, y, 0.42, 0.07, 0, true)
		end
	end,
	skid = function(bar)
		for _, x in { 0.32, 0.68 } do
			squiggle(bar, x, 0.27)
			bar(x, 0.73, 0.28, 0.11, 112)
		end
	end,
	steam = function(bar)
		for _, x in { 0.26, 0.5, 0.74 } do
			squiggle(bar, x, 0.26)
		end
		bar(0.5, 0.82, 0.8, 0.16)
	end,
	glide = function(bar)
		bar(0.29, 0.36, 0.52, 0.13, -30)
		bar(0.71, 0.36, 0.52, 0.13, 30)
		bar(0.5, 0.5, 0.07, 0.46)
		bar(0.5, 0.74, 0.34, 0.09)
	end,
	back = function(bar)
		bar(0.56, 0.28, 0.42, 0.12)
		bar(0.76, 0.48, 0.12, 0.52)
		bar(0.5, 0.68, 0.56, 0.12)
		bar(0.29, 0.59, 0.28, 0.12, -45)
		bar(0.29, 0.77, 0.28, 0.12, 45)
	end,
	horn = function(bar, disc)
		disc(0.18, 0.5, 0.3)
		bar(0.42, 0.5, 0.3, 0.12)
		bar(0.6, 0.5, 0.12, 0.28)
		bar(0.72, 0.5, 0.14, 0.46)
		bar(0.85, 0.5, 0.12, 0.7)
	end,
	flag = function(bar)
		bar(0.16, 0.5, 0.09, 0.9)
		bar(0.56, 0.34, 0.64, 0.48)
		for i = 0, 5 do -- the dark squares of a 4 by 3 check
			local row = i // 2
			bar(0.32 + (i % 2) * 0.32 + (row % 2) * 0.16, 0.18 + row * 0.16, 0.16, 0.16, 0, true)
		end
	end,
	clock = function(bar, disc)
		bar(0.5, 0.09, 0.24, 0.12)
		disc(0.5, 0.56, 0.82)
		disc(0.5, 0.56, 0.6, true)
		bar(0.5, 0.46, 0.09, 0.26)
		bar(0.58, 0.57, 0.24, 0.09)
	end,
	cog = function(bar, disc)
		for i = 0, 3 do
			bar(0.5, 0.5, 0.94, 0.2, i * 45)
		end
		disc(0.5, 0.5, 0.7)
		disc(0.5, 0.5, 0.3, true)
	end,
	gate = function(bar)
		bar(0.14, 0.55, 0.13, 0.84)
		bar(0.86, 0.55, 0.13, 0.84)
		bar(0.5, 0.2, 0.8, 0.2)
		bar(0.4, 0.62, 0.32, 0.11, -45)
		bar(0.6, 0.62, 0.32, 0.11, 45)
	end,
	duel = function(bar) -- two arrowheads meeting
		bar(0.24, 0.36, 0.42, 0.14, 45)
		bar(0.24, 0.64, 0.42, 0.14, -45)
		bar(0.76, 0.36, 0.42, 0.14, -45)
		bar(0.76, 0.64, 0.42, 0.14, 45)
	end,
	crown = function(bar, disc)
		bar(0.5, 0.82, 0.76, 0.12)
		bar(0.5, 0.63, 0.76, 0.18)
		for i, x in { 0.2, 0.5, 0.8 } do
			local y = i == 2 and 0.42 or 0.5
			bar(x, y, 0.22, 0.22, 45)
			disc(x, y - 0.21, 0.14)
		end
	end,
}

HudKit.MODE_ICON = { GrandRace = "flag", BeatClock = "clock", CogRush = "cog", GateRun = "gate", Duel = "duel", Showdown = "crown" }

-- a square icon centred on `pos`; `back` must be the colour behind it
function HudKit.icon(parent: Instance, name: string, size: UDim2, pos: UDim2, color: Color3, back: Color3): Frame
	local box = K.frame(parent, size, pos)
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	local z = 0
	local function shape(x: number, y: number, w: number, h: number, turn: number, cut: boolean, corner: number)
		z += 1
		local f = K.frame(box, UDim2.fromScale(w, h), UDim2.fromScale(x, y), cut and back or color)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = turn
		f.ZIndex = z
		if corner > 0 then
			K.new("UICorner", { CornerRadius = UDim.new(corner, 0) }, f)
		end
	end
	ICONS[name](function(x, y, w, h, turn, cut)
		-- thin strokes get round ends, blocks stay crisp
		local thin = math.min(w, h) <= 0.16 and math.max(w, h) > 0.2
		shape(x, y, w, h, turn or 0, cut == true, thin and 0.35 or 0)
	end, function(x, y, d, cut)
		shape(x, y, d, d, 0, cut == true, 0.5)
	end)
	return box
end

-- ============ motion ============
-- Every race screen takes its timing from here, so they all move alike (seconds).
HudKit.T = {
	press = 0.07, -- a button going down
	quick = 0.12, -- words changing, small fades
	leave = 0.18, -- anything going away
	enter = 0.3, -- anything arriving
	settle = 0.4, -- bars, lamps and numbers coming to rest
}
local T = HudKit.T

function HudKit.ease(target: Instance, seconds: number, style: Enum.EasingStyle, way: Enum.EasingDirection, goal: { [string]: any })
	TweenService:Create(target, TweenInfo.new(seconds, style, way), goal):Play()
end

-- A panel that glides between its place and a spot off the screen, `away` from there.
export type Glide = { show: (on: boolean) -> (), moveTo: (place: UDim2) -> () }
function HudKit.glide(target: GuiObject, away: UDim2): Glide
	local rest, on, turn = target.Position, false, 0
	target.Position = rest + away
	target.Visible = false
	return {
		show = function(want: boolean)
			if want == on then
				return
			end
			on = want
			turn += 1
			local mine = turn
			if want then
				target.Visible = true
				HudKit.ease(target, T.enter, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, { Position = rest })
				return
			end
			HudKit.ease(target, T.leave, Enum.EasingStyle.Quad, Enum.EasingDirection.In, { Position = rest + away })
			task.delay(T.leave, function()
				if turn == mine then
					target.Visible = false
				end
			end)
		end,
		moveTo = function(place: UDim2)
			rest = place
			-- a zero-length tween also ends one that is still heading for the old place
			HudKit.ease(target, 0, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, { Position = on and place or place + away })
		end,
	}
end

-- A button that gives under the finger. It shrinks round its middle, so a button placed by
-- its corner is re-anchored first; don't use this on one that a layout positions.
function HudKit.squash(b: GuiButton)
	local scale = b:FindFirstChildOfClass("UIScale") :: UIScale?
	if not scale then
		local middle, size = Vector2.new(0.5, 0.5), b.Size
		local dx, dy = middle.X - b.AnchorPoint.X, middle.Y - b.AnchorPoint.Y
		b.Position += UDim2.new(size.X.Scale * dx, size.X.Offset * dx, size.Y.Scale * dy, size.Y.Offset * dy)
		b.AnchorPoint = middle
		scale = K.new("UIScale", {}, b) :: UIScale
	end
	local own = scale :: UIScale
	local down = false
	b:GetPropertyChangedSignal("GuiState"):Connect(function()
		local now = b.GuiState == Enum.GuiState.Press
		if now == down then
			return
		end
		down = now
		local rest = (own:GetAttribute("Rest") :: number?) or 1 -- K.fit keeps its size there
		if now then
			HudKit.ease(own, T.press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { Scale = rest * 0.93 })
		else
			HudKit.ease(own, T.enter, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = rest })
		end
	end)
end

-- Give the target its own UIScale first; one that K.fit uses must never be punched.
function HudKit.scaler(target: GuiObject): UIScale
	return K.new("UIScale", {}, target)
end
-- `rest` is the size it settles at: TextSize stops at 100, so bigger words need it
function HudKit.punch(scale: UIScale, from: number, seconds: number?, rest: number?)
	scale.Scale = from * (rest or 1)
	TweenService:Create(scale, TweenInfo.new(seconds or T.enter, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = rest or 1 }):Play()
end

-- ============ size ============
-- The road ahead: the middle half of the picture's width, between these shares of its
-- height. Nothing solid may sit there while driving.
HudKit.ROAD_TOP, HudKit.ROAD_BOTTOM = 0.35, 0.75

-- K.fit shrinks a panel to 57% on a phone, too small to read at speed. This one stops at
-- 70% wherever the panel still fits: `margin` is the width (screen pixels) others need.
local READABLE = 0.7
function HudKit.fit(target: GuiObject, margin: number)
	local scale = K.new("UIScale", {}, target) :: UIScale
	local cam = workspace.CurrentCamera
	local function update()
		local vp = cam.ViewportSize
		local base = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.42, 1.6)
		local size = target.Size
		local room = math.min((vp.X - margin) / size.X.Offset, (vp.Y - 72) / size.Y.Offset)
		scale.Scale = math.max(base, math.min(READABLE, room))
	end
	update()
	cam:GetPropertyChangedSignal("ViewportSize"):Connect(update)
end

return HudKit
