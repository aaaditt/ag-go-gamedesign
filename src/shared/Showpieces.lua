--!strict
-- The showpiece parts: dear, no stronger than the rest, and built to be stared at. KartModel
-- fits them like any other part. Same rules as there: everything is measured from the default
-- mounting, `fine` pieces are left out of the light version, and movers do the moving.

local RigKit = require(script.Parent:WaitForChild("RigKit"))

local M = Enum.Material
local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local ALONG_Z, UPRIGHT = RigKit.ALONG_Z, RigKit.UPRIGHT
local INK, CREAM, WOOD, GLOW, EMBER = RigKit.INK, RigKit.CREAM, RigKit.WOOD, RigKit.GLOW, RigKit.EMBER
local v, at, rot = RigKit.v, RigKit.at, RigKit.rot

type Kit = RigKit.Kit

local Showpieces = {}

-- ============ FRAME: a brass whale ============
-- Its flukes hang when it is parked and lift, beating, as it gathers speed.
function Showpieces.whale(k: Kit, c: Color3)
	k.add(v(6.4, 4.6, 12), at(0, -0.5, 0.6), c, M.Metal, "Egg")
	k.add(v(6.2, 4.8, 8), at(0, 0.3, -4.6), c, M.Metal, "Egg") -- the great blunt head
	k.add(v(4.7, 1.5, 6.8), at(0, 2.1, -4.5), k.P, M.SmoothPlastic, "Egg")
	k.add(v(6.3, 3, 7.6), at(0, -0.95, -4.75), CREAM, M.SmoothPlastic, "Egg") -- jaw
	k.add(v(2.5, 2.3, 5.4), at(0, 0.3, 6.2) * rot(-10, 0, 0), c, M.Metal, "Egg")
	k.fine(v(6.55, 4.75, 0.6), at(0, -0.5, 2.6), k.trim, M.Metal, "Egg") -- a riveted hoop
	for _, s in { -1, 1 } do
		k.fine(v(0.5, 1.7, 1.7), at(s * 2.8, 0.8, -5.4), k.trim, M.Metal, "Egg")
		k.add(v(0.8, 1.15, 1.15), at(s * 2.85, 0.8, -5.4), GLOW, M.Neon, "Egg") -- eye
		k.add(v(4, 0.5, 2), at(s * 4.3, 0.1, -2.3) * rot(0, s * -22, s * 20), k.P, M.SmoothPlastic, "Egg") -- fin
		for i = 0, 1 do -- lit portholes
			k.fine(v(0.6, 0.95, 0.95), at(s * (2.75 - i * 0.35), 0.75, 1.3 + i * 2), EMBER, M.Neon, CYL)
		end
	end
	k.mover("flap", at(0, 0.8, 8.3), function(joint)
		joint.Size = v(1.3, 0.8, 0.9)
		joint.Color, joint.Material = k.trim, M.Metal
		-- built standing up, as it is at full speed
		local up = rot(-66, 0, 0)
		k.add(v(1.5, 1.2, 3.6), up * at(0, 0, 1), c, M.Metal, "Egg")
		for _, s in { -1, 1 } do
			k.add(v(4.8, 0.55, 2.4), up * at(s * 1.9, 0, 3.2) * rot(0, s * -30, 0), k.P, M.SmoothPlastic, "Egg")
		end
	end)
	k.fine(v(0.5, 1.5, 1.5), at(0, 2.85, -4.6) * UPRIGHT, k.trim, M.Metal, CYL) -- blowhole
	if not k.lite then
		local water = Color3.fromRGB(150, 220, 246)
		k.mover("spinY", at(0, 3.7, -4.6), function(jet)
			jet.Size = v(0.45, 1.8, 0.45)
			jet.Color, jet.Material = water, M.Neon
			for i = 0, 3 do
				k.add(v(1.3, 0.35, 0.35), rot(0, i * 90, 0) * at(0.7, 0.85, 0) * rot(0, 0, -28), water, M.Neon)
			end
		end)
	end
	k.puff(v(0, 4.8, -4.6), "steam")
end

-- ============ ENGINE: a cuckoo clock ============
-- The bird rides a wheel inside the house: up through the roof, over, and back down.
function Showpieces.cuckoo(k: Kit, c: Color3)
	k.add(v(3.8, 3, 2.6), at(0, 2.9, 4), c, M.WoodPlanks)
	k.add(v(2.7, 2.7, 2.55), at(0, 4.4, 4) * rot(0, 0, 45), c, M.WoodPlanks) -- gable
	for _, s in { -1, 1 } do
		k.add(v(3.4, 0.35, 3.5), at(s * 1.15, 5.42, 4) * rot(0, 0, s * -45), k.P, M.WoodPlanks)
		local lit, litM = k.hot(GLOW, M.Neon)
		k.fine(v(0.12, 1.2, 1), at(s * 1.91, 3.1, 4), lit, litM)
		k.fineBar(v(s * 0.8, 1.6, 5.7), v(s * 0.8, 0.7 - s * 0.3, 5.7), 0.12, k.trim)
		k.fine(v(0.55, 1, 0.55), at(s * 0.8, 0.3 - s * 0.3, 5.7), k.trim, M.Metal, "Egg") -- pine-cone weights
	end
	k.fine(v(1.3, 0.4, 2.3), at(0, 6.35, 4), INK, M.Wood) -- the hatch
	k.fine(v(0.2, 2.9, 2.9), at(0, 3.2, 5.35) * ALONG_Z, k.trim, M.Metal, CYL)
	k.add(v(0.3, 2.4, 2.4), at(0, 3.2, 5.36) * ALONG_Z, CREAM, M.SmoothPlastic, CYL)
	if k.lite then
		return
	end
	for i = 0, 3 do
		k.add(v(0.16, 0.36, 0.1), at(0, 3.2, 5.52) * rot(0, 0, i * 90) * at(0, 0.95, 0), INK)
	end
	k.mover("spinZ", at(0, 3.2, 5.62), function(pin) -- the hands
		pin.Size = v(0.35, 0.35, 0.2)
		pin.Color, pin.Material = k.trim, M.Metal
		k.add(v(0.17, 1.05, 0.1), at(0, 0.45, 0), INK)
		k.add(v(0.7, 0.24, 0.1), at(0.3, 0, 0), INK)
	end)
	k.mover("spinX", at(0, 5.5, 4), function(arm)
		arm.Size = v(0.25, 0.25, 0.25)
		arm.Color, arm.Material = k.trim, M.Metal
		local yellow = Color3.fromRGB(246, 196, 62)
		k.add(v(0.95, 0.95, 1.5), at(0, 1.75, 0), yellow, M.SmoothPlastic, "Egg")
		k.add(v(0.85, 0.85, 0.85), at(0, 2.25, -0.55), yellow, M.SmoothPlastic, BALL)
		k.add(v(0.35, 0.3, 0.7), at(0, 2.2, -1.15), RigKit.TAIL)
		k.add(v(0.9, 0.18, 0.9), at(0, 1.95, 0.85) * rot(-25, 0, 0), RigKit.TAIL)
	end)
	k.puff(v(0, 6.6, 4), "steam")
end

-- ============ WHEELS: a paper lantern in a cage, one per mover ============
function Showpieces.lantern(k: Kit, c: Color3, r: number, w: number)
	k.add(v(w, r * 1.5, r * 1.5), CFrame.new(), c, M.Neon, CYL)
	if k.lite then
		k.add(v(w * 0.6, r * 2, r * 2), CFrame.new(), INK, M.Metal, CYL)
		return
	end
	for _, e in { -1, 1 } do
		k.add(v(0.22, r * 2, r * 2), at(e * w * 0.36, 0, 0), INK, M.Metal, CYL)
	end
	local bars, barsM = k.hot(k.trim, M.Metal)
	for i = 0, 2 do -- each is two spokes and two bars of the cage
		k.add(v(w + 0.14, r * 1.86, 0.24), rot(i * 60, 0, 0), bars, barsM)
	end
end

-- ============ NOSE: a gramophone, playing to the road ahead ============
function Showpieces.gramophone(k: Kit, c: Color3)
	k.add(v(2.9, 1.3, 2.6), at(0, 0.6, -5.4), WOOD, M.Wood)
	k.fine(v(3, 0.25, 2.7), at(0, 1.2, -5.4), k.trim, M.Metal)
	local horn = at(0, 3, -4.6) * rot(12, 0, 0)
	k.bar(v(0, 1.2, -4.3), v(0, 3, -4.4), 0.5, k.trim)
	k.add(v(1, 3, 3), horn * at(0, 0, -2.4) * ALONG_Z, c, M.Metal, CYL)
	if k.lite then
		k.add(v(0.3, 4.8, 4.8), horn * at(0, 0, -3) * ALONG_Z, c, M.Metal, CYL)
		k.add(v(0.2, 2, 2), horn * at(0, 0, -3.2) * ALONG_Z, EMBER, M.Neon, CYL)
		return
	end
	for i = 0, 2 do
		k.add(v(0.8, 0.7 + i * 0.65, 0.7 + i * 0.65), horn * at(0, 0, -0.2 - i * 0.7) * ALONG_Z, c, M.Metal, CYL)
	end
	for i = 0, 7 do
		local petal = horn * rot(0, 0, i * 45) * at(0, 1.75, -3.1) * rot(-24, 0, 0)
		k.add(v(1.6, 2.1, 0.35), petal, i % 2 == 0 and k.P or c, i % 2 == 0 and M.SmoothPlastic or M.Metal, "Egg")
	end
	k.add(v(0.2, 2.2, 2.2), horn * at(0, 0, -2.95) * ALONG_Z, EMBER, M.Neon, CYL) -- light down the throat
	k.mover("spinY", at(0, 1.42, -5.6), function(spindle)
		spindle.Size = v(0.18, 0.4, 0.18)
		spindle.Color, spindle.Material = k.trim, M.Metal
		k.add(v(0.12, 2.5, 2.5), UPRIGHT, INK, M.SmoothPlastic, CYL)
		k.add(v(0.16, 0.95, 0.95), UPRIGHT, k.P, M.SmoothPlastic, CYL)
		k.add(v(2.3, 0.14, 0.12), CFrame.new(), CREAM) -- a scratch, to see it turn by
	end)
end

-- ============ WING: stained glass ============
-- Folded back at rest; the wind stands them up. They open to the sides and leave the middle
-- clear, because the chase camera looks through here.
local PANES = { -- degrees up from level, length, width, colour
	{ 37, 5.2, 2, Color3.fromRGB(226, 62, 48) },
	{ 9, 5.6, 2, Color3.fromRGB(28, 104, 214) },
	{ -17, 3.7, 1.5, Color3.fromRGB(24, 158, 96) },
	{ 66, 3.2, 1.3, Color3.fromRGB(240, 156, 26) },
} :: { { any } }
function Showpieces.stainedglass(k: Kit, _c: Color3)
	k.fineBar(v(-0.6, 1.9, 5), v(-0.3, 3.1, 5.6), 0.35, INK)
	k.fineBar(v(0.6, 1.9, 5), v(0.3, 3.1, 5.6), 0.35, INK)
	local lead, leadM = k.hot(k.trim, M.Metal)
	k.mover("flap", at(0, 3.1, 5.6), function(joint)
		joint.Size = v(1.4, 0.9, 0.7)
		joint.Color, joint.Material = k.trim, M.Metal
		for _, s in { -1, 1 } do
			for i, p in PANES do
				local up, long, wide = p[1] :: number, p[2] :: number, p[3] :: number
				local pane = rot(0, 0, s > 0 and up or 180 - up) * at(long / 2 + 0.4, 0, 0)
				k.add(v(long, wide, 0.34), pane, p[4] :: Color3, M.Neon, "Egg").Transparency = 0.2
				k.fine(v(long + 0.45, wide + 0.45, 0.16), pane, lead, leadM, "Egg")
				if i <= 2 then
					k.fine(v(long * 0.94, 0.12, 0.4), pane, lead, leadM) -- a vein
				end
			end
		end
	end)
end

-- ============ BLOCKS (at x, on the left running board) ============
function Showpieces.organ(k: Kit, c: Color3, x: number)
	k.add(v(1.9, 1.7, 2.8), at(x, 0.85, 0), c, M.Wood)
	k.fine(v(0.7, 0.22, 2.3), at(x - 1.2, 1.2, 0), CREAM) -- keys
	local mouth, mouthM = k.hot(GLOW, M.Neon)
	for i = -2, 2 do
		local tall = 4.4 - math.abs(i) * 0.75
		local pipe = i % 2 == 0 and k.add or k.fine :: any
		pipe(v(tall, 0.52, 0.52), at(x - 0.45, 1.6 + tall / 2, i * 0.56) * UPRIGHT, k.trim, M.Metal, CYL)
		k.fine(v(0.2, 0.42, 0.3), at(x - 0.68, 2.6, i * 0.56), mouth, mouthM)
	end
	for i = -1.5, 1.5 do
		local tall = 5.4 - math.abs(i) * 0.8
		k.fine(v(tall, 0.6, 0.6), at(x + 0.35, 1.6 + tall / 2, i * 0.62) * UPRIGHT, k.trim, M.Metal, CYL)
	end
	k.fine(v(1.75, 0.35, 2.95), at(x, 3.2, 0), k.P, M.Wood) -- the rail that holds them
	if not k.lite then
		k.mover("spinZ", at(x, 0.9, 1.5), function(fan) -- the blower
			fan.Size = v(1.4, 0.32, 0.18)
			fan.Color, fan.Material = k.trim, M.Metal
			k.add(v(0.32, 1.4, 0.18), CFrame.new(), k.trim, M.Metal)
		end)
	end
	k.puff(v(x + 0.35, 6.8, 0), "steam")
end

function Showpieces.snowglobe(k: Kit, c: Color3, x: number)
	k.add(v(0.8, 2.5, 2.5), at(x, 0.4, 0) * UPRIGHT, WOOD, M.Wood, CYL)
	k.fine(v(0.25, 2.65, 2.65), at(x, 0.8, 0) * UPRIGHT, k.trim, M.Metal, CYL)
	k.add(v(2.9, 2.9, 2.9), at(x, 2.1, 0), c, M.Glass, BALL).Transparency = 0.65
	k.add(v(2.3, 1, 2.3), at(x, 1.15, 0), CREAM, M.SmoothPlastic, "Egg") -- a snowy hill
	k.add(v(0.8, 0.8, 0.8), at(x, 1.9, 0.2), RigKit.TAIL, M.WoodPlanks)
	k.fine(v(0.72, 0.72, 0.9), at(x, 2.3, 0.2) * rot(0, 0, 45), CREAM)
	local lit, litM = k.hot(GLOW, M.Neon)
	k.fine(v(0.86, 0.3, 0.3), at(x, 1.95, 0.2), lit, litM) -- a lamp in the window
	k.fine(v(0.55, 1.2, 0.55), at(x, 2, -0.65), Color3.fromRGB(44, 132, 84), M.SmoothPlastic, "Egg")
	if k.lite then
		return
	end
	k.mover("spinY", at(x, 2.3, 0), function(middle) -- it never stops snowing
		middle.Transparency = 1
		for i = 0, 5 do
			k.add(v(0.2, 0.2, 0.2), rot(0, i * 60, 0) * at(1.05 - i % 2 * 0.25, i % 3 * 0.4 - 0.3, 0), Color3.new(1, 1, 1), M.Neon, BALL)
		end
	end)
end

return Showpieces
