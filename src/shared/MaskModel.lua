--!strict
-- The masks as they are worn (Masks has the rules, MaskIcons the pictures). Half masks from brow
-- to cheekbone, riveted together in a workshop, so the mouth below stays free to act.
--
-- What tells them apart far off is what stands clear of the head on both sides: from behind
-- a mask is nothing but its ears, horns or spout. Those pieces keep outside the brim of
-- whatever hat is worn, on brackets, and the hat stays where it was.
--
-- Measured from the middle of a head 2.1 wide that looks along -Z, as hats are. At most 14
-- pieces, about half of that in the light version. A finish colours the metal only.

local Masks = require(script.Parent:WaitForChild("Masks"))
local RigKit = require(script.Parent:WaitForChild("RigKit"))

local M = Enum.Material
local CYL, BALL = Enum.PartType.Cylinder, Enum.PartType.Ball
local ALONG_Z, UPRIGHT = RigKit.ALONG_Z, RigKit.UPRIGHT
local INK, CREAM = RigKit.INK, RigKit.CREAM
local v, at, rot = RigKit.v, RigKit.at, RigKit.rot

local EYE_X, EYE_Y = 0.5, 0.16
local SWEEP = { 48, 14, -34 }
local BARE = 1.1 -- the reach of a head with no hat on: hair, mostly

type Pen = {
	-- `far`: also on the light version. `lit`: glows while the ability runs
	put: (size: Vector3, where: CFrame, color: Color3, material: Enum.Material, shape: RigKit.Shape, far: boolean?, lit: boolean?) -> (),
	rod: (a: Vector3, b: Vector3, thick: number, color: Color3, material: Enum.Material, far: boolean?) -> (),
	wide: boolean, -- a hat with a brim: no strap to be seen, but longer brackets
	clear: (z: number) -> number, -- how far from the middle is outside the hat, at that depth
	metal: Color3,
	base: Color3,
	glow: Color3,
	soft: Color3, -- the base, lit up a little
}

local BUILD: { [string]: (Pen) -> () } = {
	bullfrog = function(p) -- two great eyes, looking over everybody
		for s = -1, 1, 2 do
			local x = p.clear(-0.4) + 0.42
			if p.wide then
				p.rod(v(s * 1, 0.25, -0.5), v(s * x, 0.75, -0.4), 0.42, p.metal, M.Metal)
			end
			p.put(v(1.35, 1.35, 1.35), at(s * x, 1.1, -0.4), p.soft, M.SmoothPlastic, BALL, true)
			p.put(v(0.5, 1, 1), at(s * x, 1.18, -0.92) * ALONG_Z, p.glow, M.SmoothPlastic, CYL, true, true)
			p.put(v(0.2, 0.26, 0.85), at(s * x, 1.18, -1.13) * ALONG_Z, INK, M.SmoothPlastic, nil)
		end
		p.put(v(2.9, 0.34, 1.1), at(0, -0.2, -0.78), p.glow, M.SmoothPlastic, "Egg", true) -- the lip
	end,
	hare = function(p) -- tall ears, one with a folded tip
		for s = -1, 1, 2 do
			local x = p.clear(-0.3) + 0.3
			local ear = at(s * x, 0.3, -0.3) * rot(10, 0, s * -9)
			p.rod(v(s * 1, 0.2, -0.5), v(s * x, 0.4, -0.3), 0.4, p.metal, M.Metal)
			local tall = s < 0 and 3.1 or 2.3
			p.put(v(0.85, tall, 0.45), ear * at(0, tall / 2, 0), p.soft, M.Leather, "Egg", true)
			p.put(v(0.42, tall * 0.7, 0.2), ear * at(0, tall / 2, -0.17), p.glow, M.SmoothPlastic, "Egg", false, true)
			if s > 0 then
				p.put(v(1.35, 0.75, 0.4), ear * at(0.42, tall - 0.12, 0) * rot(0, 0, -30), p.base, M.Leather, "Egg", true)
			end
		end
		p.put(v(0.4, 0.3, 0.35), at(0, -0.16, -1.3), p.metal, M.Metal, "Egg")
	end,
	thistle = function(p) -- a seed clock on a stalk, and a bud on the other side
		local x = p.clear(-0.2) + 0.2
		local clock = at(-x - 0.5, 2.5, -0.1)
		local foot = v(-1, 0.15, -0.4)
		if p.wide then
			local bend = v(-x, 0.5, -0.2)
			p.rod(foot, bend, 0.22, p.metal, M.Metal, true)
			foot = bend
		end
		p.rod(foot, clock.Position, 0.22, p.metal, M.Metal, true)
		p.put(v(0.85, 0.85, 0.85), clock, p.glow, M.SmoothPlastic, BALL, true, true)
		for i = 0, 2 do -- seeds on their spokes
			p.put(v(2.1, 0.34, 0.34), clock * rot(0, i % 2 * 50, i * 60), p.glow, M.SmoothPlastic, "Egg", true, true)
		end
		p.rod(v(1, 0.15, -0.5), v(x + 0.2, 0.75, -0.2), 0.24, p.metal, M.Metal)
		p.put(v(0.75, 0.75, 0.75), at(x + 0.2, 0.9, -0.2), p.metal, M.Metal, BALL, true)
		p.put(v(0.95, 0.95, 0.6), at(x + 0.28, 1.4, -0.2) * rot(0, 0, -8), p.glow, M.Fabric, "Egg", true)
	end,
	ram = function(p) -- a coiled horn on each side, low enough for any brim
		for s = -1, 1, 2 do
			local coil = at(s * 1.42, 0.02, 0.12) * rot(0, s * -12, 0)
			p.put(v(0.62, 1.75, 1.75), coil, p.metal, M.Metal, CYL, true)
			p.put(v(0.72, 1.12, 1.12), coil, p.base, M.Wood, CYL, true)
			p.put(v(1.1, 0.62, 0.62), coil, p.metal, M.Metal, CYL)
			-- the tip comes round under the coil and points ahead
			p.put(v(0.5, 0.5, 1.7), at(s * 1.72, -0.62, -0.75) * rot(14, s * -14, 0), p.metal, M.Metal, "Egg", true)
		end
	end,
	gecko = function(p) -- a frill of toes, the middle ones with bright pads
		for s = -1, 1, 2 do
			for i, turn in { 44, 4, -34 } do
				-- the top toes sweep back and the lower ones forward: a fan from the side, too
				local spoke = at(s * 0.95, 0.12, -0.3) * rot(0, -s * SWEEP[i], 0) * rot(0, 0, s * turn)
				local long = i == 2 and 1.45 or 1.3
				p.put(v(long, 0.42, 0.22), spoke * at(s * long * 0.55, 0, 0), i == 2 and p.metal or p.soft, i == 2 and M.Metal or M.SmoothPlastic, "Egg", true)
				if i == 2 then
					p.put(v(0.62, 0.62, 0.62), spoke * at(s * 1.5, 0, 0), p.glow, M.SmoothPlastic, BALL, true, true)
				end
			end
		end
	end,
	kettle = function(p) -- a spout on one side, a handle on the other
		local x = p.clear(-0.4)
		p.rod(v(0.95, -0.05, -0.55), v(x + 0.45, 0.35, -0.45), 0.62, p.metal, M.Metal, true)
		p.rod(v(x + 0.35, 0.25, -0.45), v(x + 0.95, 1.35, -0.45), 0.46, p.metal, M.Metal, true)
		p.put(v(0.22, 0.8, 0.8), at(x + 0.99, 1.42, -0.45) * rot(0, 0, -28) * UPRIGHT, p.glow, M.SmoothPlastic, CYL, true, true)
		p.rod(v(-0.95, 0.62, -0.4), v(-2, 0.55, -0.3), 0.26, p.metal, M.Metal, true)
		p.rod(v(-1.9, 0.62, -0.3), v(-2.02, -0.62, -0.3), 0.36, INK, M.Wood, true)
		p.rod(v(-0.9, -0.35, -0.4), v(-2, -0.55, -0.3), 0.26, p.metal, M.Metal, true)
		p.put(v(0.2, 0.42, 0.42), at(0, 0.52, -1.28) * ALONG_Z, CREAM, M.SmoothPlastic, CYL) -- its gauge
		p.put(v(0.22, 0.07, 0.26), at(0.03, 0.55, -1.3) * rot(0, 0, 40) * ALONG_Z, RigKit.TAIL, M.SmoothPlastic, nil)
	end,
	lodestone = function(p) -- a horseshoe magnet, poles up
		for s = -1, 1, 2 do
			local x = math.max(p.clear(-0.3) + 0.38, 1.45)
			p.put(v(x - 0.45, 0.75, 0.75), at(s * (x + 0.55 + 0.35) / 2, 0.02, -0.35), p.soft, M.SmoothPlastic, nil, true)
			p.put(v(0.75, 1.75, 0.75), at(s * x, 0.52, -0.35), p.soft, M.SmoothPlastic, nil, true)
			p.put(v(0.78, 0.6, 0.78), at(s * x, 1.65, -0.35), p.metal, M.Metal, nil, true)
			p.put(v(0.62, 0.14, 0.62), at(s * x, 2.0, -0.35), p.glow, M.SmoothPlastic, nil, true, true)
		end
	end,
	twin = function(p) -- two coils leaning out, a spark on each
		for s = -1, 1, 2 do
			local foot = v(s * 0.95, 0.1, -0.45)
			local lean = at(s * (p.clear(-0.4) + 0.12), 0.72, -0.4) * rot(0, 0, s * -38)
			local top = lean * v(0, 1.55, 0)
			if p.wide then
				p.rod(foot, lean.Position, 0.3, p.soft, M.SmoothPlastic, true)
			end
			p.rod(p.wide and lean.Position or foot, top, 0.28, p.soft, M.SmoothPlastic, true)
			for i, y in p.wide and { 0.55 } or { 0.3, 0.8 } do
				p.put(v(0.24, 1.15 - i * 0.2, 1.15 - i * 0.2), lean * at(0, y, 0) * UPRIGHT, p.metal, M.Metal, CYL, i == 1)
			end
			p.put(v(0.8, 0.8, 0.8), CFrame.new(top), p.glow, M.SmoothPlastic, BALL, true, true)
		end
	end,
}

local MaskModel = {}

function MaskModel.exists(maskId: string?): boolean
	return maskId ~= nil and Masks.byId[maskId] ~= nil and BUILD[maskId] ~= nil
end

-- Nothing for "" or an id nobody knows. `reach`: how far from the middle of the head the hat
-- comes (DriverModel.reach); left out, there is none.
function MaskModel.build(k: RigKit.Kit, maskId: string, finishId: string?, reach: number?)
	local def, build = Masks.byId[maskId], BUILD[maskId]
	if not (def and build) then
		return
	end
	local finish = Masks.finishById[finishId or ""] or Masks.finishById.plain
	local glow = def.color
	local brim = math.max(reach or 0, BARE)
	local wide = brim > 1.3
	local function put(size: Vector3, where: CFrame, color: Color3, material: Enum.Material, shape: RigKit.Shape, far: boolean?, lit: boolean?)
		if k.lite and not far then
			return
		end
		local piece = k.add(size, where, color, material, shape)
		piece.CastShadow = false
		if lit then
			piece.Name = "MaskGlow"
			piece:SetAttribute("Glow", glow)
		end
	end
	local pen: Pen = {
		put = put,
		rod = function(a, b, thick, color, material, far)
			put(v((b - a).Magnitude + thick * 0.3, thick, thick), CFrame.lookAt(a:Lerp(b, 0.5), b) * ALONG_Z, color, material, CYL, far)
		end,
		wide = wide,
		clear = function(z)
			return math.sqrt(math.max(brim * brim - z * z, 1))
		end,
		metal = finish.color,
		base = def.base,
		glow = glow,
		soft = def.base:Lerp(glow, 0.2),
	}

	put(v(2.45, 1.15, 1.05), at(0, 0.2, -0.7), pen.base, M.Leather, "Egg", true)
	for s = -1, 1, 2 do
		local eye = at(s * EYE_X, EYE_Y, -1.08) * ALONG_Z
		put(v(0.36, 0.98, 0.98), eye, pen.metal, M.Metal, CYL, false)
		-- an avatar looks out of dark glass; a driver's own eyes go in front, and need pale on a light rig
		put(v(0.42, 0.74, 0.74), eye, k.lite and CREAM or INK, M.SmoothPlastic, CYL, true, true)
	end
	if not wide then
		put(v(0.3, 2.24, 2.24), at(0, EYE_Y, 0) * UPRIGHT, pen.soft, M.Leather, CYL, false) -- the strap
	end
	build(pen)
end

-- Lights a worn mask up, or puts it out: any model with one somewhere inside.
local rest: { [BasePart]: { color: Color3, material: Enum.Material } } = setmetatable({}, { __mode = "k" }) :: any
function MaskModel.light(model: Instance?, on: boolean)
	if not model then
		return
	end
	for _, d in model:GetDescendants() do
		if d.Name ~= "MaskGlow" or not d:IsA("BasePart") then
			continue
		end
		local was = rest[d]
		if on and not was then
			rest[d] = { color = d.Color, material = d.Material }
			d.Color, d.Material = (d:GetAttribute("Glow") :: Color3?) or d.Color, M.Neon
		elseif was and not on then
			rest[d] = nil
			d.Color, d.Material = was.color, was.material
		end
	end
end

return MaskModel
