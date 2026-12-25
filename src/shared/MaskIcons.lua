--!strict
-- One picture per mask, drawn from plain UI shapes like GadgetIcons: crisp at any size, no
-- image assets. Each is the front of the real mask (MaskModel) with the pieces that make its
-- outline drawn large, so that it still reads at 40 pixels.

local K = require(script.Parent:WaitForChild("UIKit"))
local Masks = require(script.Parent:WaitForChild("Masks"))

type Tone = "metal" | "base" | "glow" | "ink" | "deep" -- deep: the base in shadow
type Pen = {
	-- centred on x, y in a unit square; `round` is a share of the shorter side, 0.5 = a full curve
	bar: (tone: Tone, x: number, y: number, w: number, h: number, turn: number?, round: number?) -> (),
	disc: (tone: Tone, x: number, y: number, d: number) -> (),
}

-- the half mask they all share: a plate, two riveted rims and what looks out of them
local function plate(p: Pen, y: number)
	p.bar("base", 0.5, y, 0.68, 0.32, 0, 0.5)
end
local function eyes(p: Pen, y: number)
	for _, x in { 0.345, 0.655 } do
		p.disc("metal", x, y, 0.27)
		p.disc("ink", x, y, 0.19)
		p.disc("glow", x, y, 0.1)
	end
	p.bar("metal", 0.5, y, 0.1, 0.07)
end

local ICONS: { [string]: (Pen) -> () } = {
	bullfrog = function(p) -- two great eyes up top and a wide lip
		for _, x in { 0.2, 0.8 } do
			p.disc("base", x, 0.28, 0.38)
			p.disc("metal", x, 0.28, 0.29)
			p.disc("glow", x, 0.28, 0.22)
			p.bar("ink", x, 0.28, 0.17, 0.07, 0, 0.5)
		end
		p.bar("glow", 0.5, 0.755, 0.94, 0.13, 0, 0.5)
		plate(p, 0.6)
		eyes(p, 0.6)
	end,
	hare = function(p) -- tall ears, one with a folded tip
		p.bar("base", 0.27, 0.27, 0.2, 0.54, -12, 0.5)
		p.bar("glow", 0.27, 0.3, 0.08, 0.36, -12, 0.5)
		p.bar("base", 0.72, 0.33, 0.2, 0.42, 12, 0.5)
		p.bar("glow", 0.72, 0.35, 0.08, 0.26, 12, 0.5)
		p.bar("deep", 0.86, 0.17, 0.29, 0.16, 28, 0.5)
		plate(p, 0.7)
		eyes(p, 0.7)
		p.disc("metal", 0.5, 0.83, 0.1)
	end,
	thistle = function(p) -- a seed clock on a stalk, and a bud on the other side
		p.bar("metal", 0.17, 0.5, 0.06, 0.4, 0, 0.5)
		for i = 0, 3 do
			p.bar("glow", 0.23, 0.24, 0.06, 0.47, i * 45, 0.5)
		end
		p.disc("glow", 0.23, 0.24, 0.25)
		p.disc("deep", 0.23, 0.24, 0.12)
		for i = -1, 1 do
			p.bar("glow", 0.82 + i * 0.08, 0.31, 0.07, 0.24, i * 26, 0.5)
		end
		p.disc("metal", 0.82, 0.46, 0.21)
		plate(p, 0.72)
		eyes(p, 0.72)
	end,
	ram = function(p) -- a coiled horn on each side
		for s = -1, 1, 2 do
			local x = 0.5 + s * 0.31
			p.disc("metal", x, 0.43, 0.38)
			p.disc("deep", x, 0.43, 0.24)
			p.disc("metal", x, 0.43, 0.13)
			p.bar("metal", 0.5 + s * 0.41, 0.68, 0.13, 0.3, s * 22, 0.5)
		end
		plate(p, 0.6)
		p.bar("glow", 0.5, 0.42, 0.24, 0.09, 0, 0.4)
		eyes(p, 0.61)
	end,
	gecko = function(p) -- a frill of toes, round pads at their ends
		for s = -1, 1, 2 do
			for i, turn in { -48, -8, 32 } do
				local a = math.rad(turn)
				local x, y = 0.5 + s * math.cos(a) * 0.36, 0.52 + math.sin(a) * 0.38
				p.bar("base", x, y, 0.3, 0.1, s * turn, 0.5)
				p.disc(if i == 2 then "glow" else "metal", 0.5 + s * math.cos(a) * 0.43, 0.52 + math.sin(a) * 0.47, 0.14)
			end
		end
		plate(p, 0.52)
		eyes(p, 0.52)
	end,
	kettle = function(p) -- a spout, a handle and a lid
		p.bar("metal", 0.8, 0.5, 0.13, 0.36, 40, 0.3)
		p.bar("metal", 0.9, 0.35, 0.21, 0.09, 40, 0.3)
		p.disc("glow", 0.91, 0.17, 0.12)
		p.disc("glow", 0.79, 0.09, 0.09)
		p.disc("metal", 0.17, 0.52, 0.32)
		p.disc("ink", 0.17, 0.52, 0.18)
		p.bar("metal", 0.5, 0.4, 0.46, 0.12, 0, 0.5)
		p.disc("glow", 0.5, 0.3, 0.13)
		p.bar("base", 0.5, 0.6, 0.66, 0.38, 0, 0.45)
		eyes(p, 0.59)
	end,
	lodestone = function(p) -- a horseshoe magnet, poles up
		for s = -1, 1, 2 do
			p.bar("base", 0.5 + s * 0.37, 0.45, 0.19, 0.5, 0, 0.1)
			p.bar("metal", 0.5 + s * 0.37, 0.15, 0.19, 0.19, 0, 0.1)
			p.bar("glow", 0.5 + s * 0.17, 0.13, 0.09, 0.055, s * 28, 0.4)
		end
		p.bar("base", 0.5, 0.68, 0.93, 0.36, 0, 0.45)
		eyes(p, 0.66)
		p.bar("glow", 0.5, 0.45, 0.13, 0.13, 45, 0)
	end,
	twin = function(p) -- two coils leaning out, a spark on each
		for s = -1, 1, 2 do
			p.bar("base", 0.5 + s * 0.3, 0.39, 0.09, 0.5, s * 32, 0.3)
			p.bar("metal", 0.5 + s * 0.25, 0.46, 0.27, 0.08, s * 32, 0.4)
			p.bar("metal", 0.5 + s * 0.32, 0.34, 0.22, 0.08, s * 32, 0.4)
			p.disc("glow", 0.5 + s * 0.39, 0.17, 0.2)
		end
		p.bar("glow", 0.45, 0.17, 0.17, 0.05, 32, 0.3) -- the spark that jumps between them
		p.bar("glow", 0.55, 0.17, 0.17, 0.05, 32, 0.3)
		plate(p, 0.68)
		eyes(p, 0.68)
	end,
}

local MaskIcons = {}

-- `pos` is the top left corner, as K.icon has it. `dark`: not unlocked yet, so only its shape.
-- An id nobody knows draws an empty frame.
function MaskIcons.draw(parent: Instance, maskId: string, size: UDim2, pos: UDim2, finishId: string?, dark: boolean?): Frame
	local holder = K.new("Frame", { Name = "MaskIcon", Size = size, Position = pos, BackgroundTransparency = 1 }, parent) :: Frame
	local def, paint = Masks.byId[maskId], ICONS[maskId]
	if not (def and paint) then
		return holder
	end
	local box = K.new("Frame", { Name = "Box", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, holder) :: Frame
	K.new("UIAspectRatioConstraint", { AspectRatio = 1 }, box) -- a mask is never squashed
	local metal = (Masks.finishById[finishId or ""] or Masks.finishById.plain).color
	local tones: { [Tone]: Color3 } = {
		metal = metal,
		base = def.base:Lerp(def.color, 0.22), -- the leather itself is too dark for our dark panels
		glow = def.color,
		ink = K.INK,
		deep = def.base:Lerp(K.INK, 0.35),
	}
	if dark then
		tones = { metal = K.INK3:Lerp(K.CREAM, 0.16), base = K.INK3, glow = K.INK3:Lerp(K.CREAM, 0.08), ink = K.INK, deep = K.INK2 }
	end
	local z = 0
	local function shape(tone: Tone, x: number, y: number, w: number, h: number, turn: number, round: number)
		z += 1
		local f = K.frame(box, UDim2.fromScale(w, h), UDim2.fromScale(x, y), tones[tone])
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = turn
		f.ZIndex = z
		if round > 0 then
			K.new("UICorner", { CornerRadius = UDim.new(round, 0) }, f)
		end
	end
	paint({
		bar = function(tone, x, y, w, h, turn, round)
			shape(tone, x, y, w, h, turn or 0, round or 0.2)
		end,
		disc = function(tone, x, y, d)
			shape(tone, x, y, d, d, 0, 0.5)
		end,
	})
	return holder
end

return MaskIcons
