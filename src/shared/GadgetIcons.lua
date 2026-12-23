--!strict
-- One icon per gadget, drawn from plain UI shapes: crisp at any size, no image assets.
-- Everything is placed in a unit square; a shape painted in `back` cuts a hole.

local K = require(script.Parent:WaitForChild("UIKit"))

type Bar = (x: number, y: number, w: number, h: number, turn: number?, back: boolean?) -> ()
type Disc = (x: number, y: number, d: number, back: boolean?) -> ()

local ICONS: { [string]: (Bar, Disc) -> () } = {
	kickvalve = function(bar, disc) -- a valve wheel on its pipe, blowing steam
		disc(0.62, 0.5, 0.66)
		disc(0.62, 0.5, 0.46, true)
		bar(0.62, 0.5, 0.52, 0.09, 45)
		bar(0.62, 0.5, 0.52, 0.09, -45)
		disc(0.62, 0.5, 0.2)
		bar(0.14, 0.32, 0.24, 0.08)
		bar(0.1, 0.5, 0.2, 0.08)
		bar(0.14, 0.68, 0.24, 0.08)
	end,
	dome = function(bar, disc) -- a cloche with a glint
		disc(0.5, 0.52, 0.84)
		disc(0.5, 0.52, 0.68, true)
		bar(0.5, 0.86, 1, 0.32, 0, true)
		bar(0.5, 0.74, 0.96, 0.11)
		disc(0.5, 0.08, 0.15)
		bar(0.36, 0.4, 0.07, 0.24, 35)
	end,
	clapper = function(bar) -- two cymbals and the noise between them
		bar(0.3, 0.56, 0.11, 0.74, 12)
		bar(0.7, 0.56, 0.11, 0.74, -12)
		bar(0.16, 0.56, 0.16, 0.12, 12)
		bar(0.84, 0.56, 0.16, 0.12, -12)
		bar(0.5, 0.12, 0.07, 0.2)
		bar(0.34, 0.15, 0.07, 0.17, -32)
		bar(0.66, 0.15, 0.07, 0.17, 32)
	end,
	slick = function(bar, disc) -- bubbles over a puddle
		disc(0.34, 0.42, 0.44)
		disc(0.34, 0.42, 0.3, true)
		disc(0.7, 0.28, 0.28)
		disc(0.7, 0.28, 0.16, true)
		disc(0.68, 0.58, 0.16)
		bar(0.5, 0.82, 0.86, 0.14)
		bar(0.3, 0.91, 0.36, 0.12)
	end,
	tether = function(bar, disc) -- a horseshoe magnet, poles up
		disc(0.5, 0.58, 0.76)
		bar(0.5, 0.32, 0.76, 0.5)
		disc(0.5, 0.58, 0.32, true)
		bar(0.5, 0.3, 0.32, 0.58, 0, true)
		bar(0.5, 0.26, 0.8, 0.07, 0, true)
	end,
	coldsnap = function(bar) -- a snowflake
		for _, turn in { 0, 60, 120 } do
			bar(0.5, 0.5, 0.09, 0.92, turn)
		end
		for i = 0, 5 do
			local a = math.rad(i * 60)
			for _, side in { -1, 1 } do
				local out = a + side * 0.2
				bar(0.5 + math.sin(out) * 0.33, 0.5 - math.cos(out) * 0.33, 0.07, 0.17, i * 60 + side * 45)
			end
		end
	end,
	popper = function(bar) -- three corks in the air
		for i, at in { { 0.22, 0.62 }, { 0.5, 0.36 }, { 0.78, 0.62 } } do
			local turn = (i - 2) * 16
			bar(at[1], at[2], 0.2, 0.34, turn)
			bar(at[1], at[2], 0.24, 0.06, turn, true)
			bar(at[1] - (i - 2) * 0.09, at[2] + 0.3, 0.06, 0.14, turn)
		end
	end,
	overdrive = function(bar) -- three chevrons, climbing
		for i = 0, 2 do
			local y = 0.26 + i * 0.25
			bar(0.34, y, 0.42, 0.13, -35)
			bar(0.66, y, 0.42, 0.13, 35)
		end
	end,
	arc = function(bar, disc) -- a bolt between two terminals
		bar(0.57, 0.27, 0.13, 0.48, 28)
		bar(0.5, 0.5, 0.42, 0.12, 12)
		bar(0.43, 0.73, 0.13, 0.48, 28)
		disc(0.72, 0.08, 0.16)
		disc(0.28, 0.92, 0.16)
	end,
	stopwatch = function(bar, disc)
		bar(0.5, 0.08, 0.26, 0.1)
		bar(0.82, 0.2, 0.16, 0.1, 45)
		disc(0.5, 0.57, 0.8)
		disc(0.5, 0.57, 0.6, true)
		bar(0.5, 0.45, 0.08, 0.26)
		bar(0.59, 0.61, 0.24, 0.08, 28)
	end,
}

local GadgetIcons = {}

-- an icon centred on `pos`; `back` must be the colour behind it. Paints itself again with
-- GadgetIcons.tint, so a button can grey out without being rebuilt.
function GadgetIcons.draw(parent: Instance, id: string, size: UDim2, pos: UDim2, color: Color3, back: Color3): Frame
	local box = K.frame(parent, size, pos)
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	local z = 0
	local function shape(x: number, y: number, w: number, h: number, turn: number, cut: boolean, round: number)
		z += 1
		local f = K.frame(box, UDim2.fromScale(w, h), UDim2.fromScale(x, y), cut and back or color)
		f.Name = cut and "Back" or "Front"
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = turn
		f.ZIndex = z
		if round > 0 then
			K.new("UICorner", { CornerRadius = UDim.new(round, 0) }, f)
		end
	end
	local paint = ICONS[id] or ICONS.kickvalve
	paint(function(x, y, w, h, turn, cut)
		shape(x, y, w, h, turn or 0, cut == true, cut and 0 or 0.3)
	end, function(x, y, d, cut)
		shape(x, y, d, d, 0, cut == true, 0.5)
	end)
	return box
end

function GadgetIcons.tint(icon: Instance, color: Color3, back: Color3)
	for _, f in icon:GetChildren() do
		if f:IsA("Frame") then
			f.BackgroundColor3 = f.Name == "Back" and back or color
		end
	end
end

return GadgetIcons
