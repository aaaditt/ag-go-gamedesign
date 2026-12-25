--!strict
-- The people in the rigs. Each is a hat, a face, hair, a coat and something round the neck,
-- put together from a Style. League rivals bring their own (Rivals); everyone else gets one
-- drawn from a seed, so the same bot always looks the same.
--
-- The face is a handful of loose pieces (eyes, brows, two halves of a mouth) that RigMotion
-- finds by name and moves, stretches and tilts: that is every expression there is. A mask
-- (MaskModel) takes the place of goggles and glasses; the same loose pieces go in front of it.

local MaskModel = require(script.Parent:WaitForChild("MaskModel"))
local RigKit = require(script.Parent:WaitForChild("RigKit"))

export type Style = {
	skin: Color3,
	coat: Color3,
	accent: Color3, -- scarf, hat band, buttons
	hat: string, -- see `hats`
	hatColor: Color3,
	face: string, -- "goggles", "glasses", "monocle" or "bare"
	hair: string, -- "short", "long", "bun", "puffs", "braid" or "none"
	hairColor: Color3,
	beard: string?, -- "full", "long" or "tash"
	neck: string, -- "scarf", "ruff" or "collar"
	bulk: number?, -- 1 = ordinary shoulders
}

local M = Enum.Material
local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local ALONG_Z, UPRIGHT = RigKit.ALONG_Z, RigKit.UPRIGHT
local INK, CREAM, BRASS, GLOW = RigKit.INK, RigKit.CREAM, RigKit.BRASS, RigKit.GLOW
local v, at, rot = RigKit.v, RigKit.at, RigKit.rot

local DriverModel = {}

-- all measured from the middle of the head, which is 2.1 wide and looks along -Z
type HatFn = (k: RigKit.Kit, color: Color3, accent: Color3) -> ()
local hats: { [string]: HatFn } = {
	none = function() end,
	cap = function(k, c, accent) -- leather flying cap
		k.add(v(2.4, 1.8, 2.4), at(0, 0.55, 0.12), c, M.Leather, "Egg")
		k.fine(v(2.55, 1.3, 0.9), at(0, -0.1, 0.35), c, M.Leather, "Egg") -- ear flaps
		k.fine(v(0.3, 0.3, 2.2), at(0, 1.4, 0.15), accent, M.Leather, "Egg")
	end,
	top = function(k, c, accent)
		k.add(v(1.9, 1.75, 1.75), at(0, 1.8, 0.1) * rot(-5, 0, 6) * UPRIGHT, c, M.Fabric, CYL)
		k.fine(v(0.2, 3, 3), at(0, 0.9, 0.1) * rot(-5, 0, 6) * UPRIGHT, c, M.Fabric, CYL)
		k.fine(v(0.45, 1.85, 1.85), at(0, 1.2, 0.1) * rot(-5, 0, 6) * UPRIGHT, accent, M.Fabric, CYL)
	end,
	lantern = function(k, c, accent) -- a top hat with a lit lamp on the front
		k.add(v(1.7, 1.75, 1.75), at(0, 1.7, 0.1) * UPRIGHT, c, M.Fabric, CYL)
		k.fine(v(0.2, 2.9, 2.9), at(0, 0.9, 0.1) * UPRIGHT, c, M.Fabric, CYL)
		k.fine(v(0.7, 0.9, 0.7), at(0, 1.6, -0.95), accent, M.Neon, "Egg")
	end,
	straw = function(k, c, accent)
		k.add(v(3.9, 0.45, 3.9), at(0, 0.85, 0) * rot(-7, 0, 0), c, M.Fabric, "Egg")
		k.fine(v(2, 1.5, 2), at(0, 1.15, 0.05), c, M.Fabric, "Egg")
		k.fine(v(0.35, 2.05, 2.05), at(0, 1.05, 0.02) * rot(-7, 0, 0) * UPRIGHT, accent, M.Fabric, CYL)
	end,
	bees = function(k, c) -- a veil you can see through, under a wide hat
		k.add(v(3.5, 0.45, 3.5), at(0, 1, 0), c, M.Fabric, "Egg")
		k.fine(v(2, 1.3, 2), at(0, 1.3, 0), c, M.Fabric, "Egg")
		if not k.lite then
			k.add(v(2.3, 2.9, 2.9), at(0, -0.1, 0) * UPRIGHT, INK, M.SmoothPlastic, CYL).Transparency = 0.72
		end
	end,
	woolly = function(k, c, accent)
		k.add(v(2.35, 1.9, 2.35), at(0, 0.75, 0.05), c, M.Fabric, "Egg")
		k.fine(v(0.6, 2.35, 2.35), at(0, 0.5, 0.05) * UPRIGHT, accent, M.Fabric, CYL)
		k.fine(v(0.9, 0.9, 0.9), at(0, 1.8, 0.1), accent, M.Fabric, BALL)
	end,
	hard = function(k, c) -- quarry helmet with a lamp
		k.add(v(2.6, 1.9, 2.6), at(0, 0.65, 0.05), c, M.SmoothPlastic, "Egg")
		k.fine(v(2.7, 0.25, 3.2), at(0, 0.6, -0.15), c, M.SmoothPlastic, "Egg")
		k.fine(v(0.5, 0.85, 0.85), at(0, 1.05, -1.2) * ALONG_Z, GLOW, M.Neon, CYL)
	end,
	bowler = function(k, c, accent)
		k.add(v(2.2, 2, 2.2), at(0, 0.9, 0.05), c, M.Fabric, "Egg")
		k.fine(v(0.2, 3, 3), at(0, 0.8, 0.05) * UPRIGHT, c, M.Fabric, CYL)
		k.fine(v(0.25, 0.9, 0.9), at(0.95, 1.2, -0.35) * rot(0, 20, 20), accent, M.Metal, CYL) -- a cog in the band
	end,
	kerchief = function(k, c)
		k.add(v(2.3, 1.6, 2.35), at(0, 0.6, 0.08), c, M.Fabric, "Egg")
		k.fine(v(1.5, 0.5, 0.6), at(0, 0.35, 1.3) * rot(0, 0, 14), c, M.Fabric, "Egg")
	end,
	stargazer = function(k, c, accent) -- tall soft cone, leaning back
		k.add(v(1.1, 2.2, 2.2), at(0, 1.05, 0.05) * UPRIGHT, c, M.Fabric, CYL)
		k.fine(v(1.1, 1.5, 1.5), at(0, 2, 0.25) * rot(14, 0, 0) * UPRIGHT, c, M.Fabric, CYL)
		k.fine(v(1.2, 0.8, 0.8), at(0, 2.9, 0.6) * rot(28, 0, 0) * UPRIGHT, c, M.Fabric, CYL)
		k.fine(v(0.65, 0.65, 0.65), at(0, 3.5, 0.95), accent, M.Neon, BALL)
	end,
	storm = function(k, c) -- sou'wester: brim long at the back
		k.add(v(2.3, 1.9, 2.3), at(0, 0.75, 0), c, M.Rubber, "Egg")
		k.fine(v(3, 0.35, 4), at(0, 0.55, 0.55) * rot(16, 0, 0), c, M.Rubber, "Egg")
	end,
	crown = function(k, c, accent) -- the champion's: a brass cog, worn tilted
		k.add(v(0.5, 2, 2), at(0, 1.1, 0.05) * rot(-8, 0, 0) * UPRIGHT, c, M.Metal, CYL)
		for i = 0, 2 do
			k.fine(v(2.5, 0.45, 0.5), at(0, 1.1, 0.05) * rot(-8, i * 60, 0), c, M.Metal)
		end
		k.fine(v(0.5, 0.6, 0.4), at(0, 1.25, -1.15), accent, M.Neon, "Egg")
	end,
}

-- how far each of them comes from the middle of the head, sideways: a mask's ears and horns
-- stand outside that
local REACH: { [string]: number } = {
	none = 0, cap = 1.28, top = 1.52, lantern = 1.47, straw = 1.97, bees = 1.77, woolly = 1.2, hard = 1.38,
	bowler = 1.52, kerchief = 1.18, stargazer = 1.12, storm = 1.52, crown = 1.27,
}
local PUFFS = 1.75 -- hair in two puffs takes as much room as a brim

local function egg(p: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
end

local LIPS = Color3.fromRGB(92, 34, 42)
local LOW_BRIM = { straw = true, hard = true } -- brows go under these, or nobody sees them

-- `At` is where a piece rests, measured from the head: RigMotion works from that
local function feature(k: RigKit.Kit, name: string, size: Vector3, where: CFrame, color: Color3)
	local p = k.add(size, where, color, M.SmoothPlastic, "Egg")
	p.Name = name
	p.CastShadow = false
	p:SetAttribute("At", where)
end

local function face(k: RigKit.Kit, style: Style, masked: boolean)
	local eyeX, eyeY, front = 0.43, 0.14, -1.13
	if masked then
		eyeX, eyeY, front = 0.5, 0.16, -1.44
	elseif style.face == "goggles" then
		eyeX, eyeY, front = 0.48, 0.18, -1.2
	elseif style.face == "glasses" then
		eyeX, eyeY, front = 0.47, 0.15, -1.17
	end
	local lipY, lipZ = -0.5, -0.93
	if style.beard == "tash" then
		lipY, lipZ = -0.7, -0.84
	elseif style.beard then
		lipY, lipZ = -0.52, -1.24 -- in front of the beard
	end
	if k.lite then -- far away, or a phone: dark eyes and a mouth are enough
		local z = masked and -1.28 or -0.97
		feature(k, "PupilL", v(0.32, 0.5, 0.2), at(-eyeX, eyeY, z), INK)
		feature(k, "PupilR", v(0.32, 0.5, 0.2), at(eyeX, eyeY, z), INK)
		feature(k, "MouthL", v(0.62, 0.16, 0.22), at(0, lipY, lipZ), LIPS)
		return
	end

	local browY = LOW_BRIM[style.hat] and 0.42 or eyeY + 0.46
	local brow = style.hairColor:Lerp(INK, 0.35) -- pale hair would vanish on pale skin
	for _, s in { -1, 1 } do
		local side = s < 0 and "L" or "R"
		if masked then -- a little smaller, so the lens behind shows all round and can light up
			feature(k, "White" .. side, v(0.58, 0.62, 0.3), at(s * eyeX, eyeY, -1.27), CREAM)
		elseif style.face == "goggles" then
			k.add(v(0.4, 0.95, 0.95), at(s * eyeX, eyeY, -0.98) * ALONG_Z, Color3.fromRGB(150, 226, 234), M.SmoothPlastic, CYL)
		elseif style.face == "glasses" then
			k.add(v(0.25, 0.8, 0.8), at(s * eyeX, eyeY, -1.02) * ALONG_Z, CREAM, M.SmoothPlastic, CYL)
		else
			feature(k, "White" .. side, v(0.64, 0.74, 0.34), at(s * eyeX, eyeY, -0.95), CREAM)
		end
		feature(k, "Pupil" .. side, v(0.3, 0.4, 0.14), at(s * eyeX, eyeY, front), INK)
		feature(k, "Brow" .. side, v(0.66, 0.19, 0.24), at(s * eyeX, browY, front - 0.05), brow)
		feature(k, "Mouth" .. side, v(0.42, 0.16, 0.22), at(s * 0.16, lipY, lipZ), LIPS)
	end
	if style.face == "monocle" and not masked then
		k.add(v(0.14, 0.95, 0.95), at(eyeX, eyeY, -0.95) * ALONG_Z, BRASS, M.Metal, CYL)
	end
end

-- `mask` and `finish` are ids from Masks; none, or one nobody knows, leaves the usual face
function DriverModel.build(k: RigKit.Kit, style: Style, mask: string?, finish: string?)
	local bulk = style.bulk or 1
	local skin, coat, accent, hair = style.skin, style.coat, style.accent, style.hairColor
	-- the hub is the chest, so the whole driver leans from the seat
	k.mover("driver", at(0, 1.7, 0.2), function(chest)
		chest.Size = v(2.4 * bulk, 2.5, 1.8 * bulk)
		chest.Color = coat
		chest.Material = M.Fabric
		egg(chest)
		if not k.lite then
			for _, s in { -1, 1 } do -- on the wheel, until there is something to wave about
				k.mover(s < 0 and "armL" or "armR", at(s * 1.05 * bulk, 0.05, -1.05) * rot(8, s * 14, 0), function(sleeve)
					sleeve.Size = v(0.75 * bulk, 0.75, 2.5)
					sleeve.Color, sleeve.Material = coat, M.Fabric
					egg(sleeve)
					k.add(v(0.72, 0.72, 0.72), at(0, 0, -1.25), skin, M.SmoothPlastic, BALL)
				end)
			end
		end

		k.mover("head", at(0, 2, -0.1), function(head)
			head.Size = v(2.1, 2.2, 2.1)
			head.Color = skin
			egg(head)
			hats[style.hat](k, style.hatColor, accent)

			local masked = MaskModel.exists(mask)
			face(k, style, masked)
			if masked then
				MaskModel.build(k, mask :: string, finish, math.max(DriverModel.reach(style), style.hair == "puffs" and PUFFS or 0))
			end

			local top: any = style.hat == "none" and k.add or k.fine -- a light rig needs no hair under a hat
			if style.hair == "short" then
				k.fine(v(2.25, 1.7, 1.7), at(0, 0.25, 0.4), hair, M.Fabric, "Egg")
			elseif style.hair == "long" then
				k.fine(v(2.4, 3, 1.5), at(0, -0.4, 0.6), hair, M.Fabric, "Egg")
			elseif style.hair == "bun" then
				k.fine(v(2.25, 1.9, 1.9), at(0, 0.3, 0.3), hair, M.Fabric, "Egg")
				k.fine(v(1.15, 1.15, 1.15), at(0, 0.8, 1.35), hair, M.Fabric, BALL)
			elseif style.hair == "topknot" then
				top(v(2.25, 1.9, 2.1), at(0, 0.42, 0.22), hair, M.Fabric, "Egg")
				top(v(0.9, 1.5, 0.9), at(0, 1.9, 0.35) * rot(12, 0, 0), hair, M.Fabric, "Egg")
				k.fine(v(0.3, 0.7, 0.7), at(0, 1.35, 0.25) * rot(12, 0, 0) * UPRIGHT, accent, M.Fabric, CYL)
			elseif style.hair == "puffs" then
				top(v(2.25, 1.8, 2.1), at(0, 0.42, 0.22), hair, M.Fabric, "Egg")
				for _, s in { -1, 1 } do
					k.fine(v(1.3, 1.3, 1.3), at(s * 1.05, 1, 0.3), hair, M.Fabric, BALL)
				end
			elseif style.hair == "braid" then
				k.fine(v(2.25, 1.8, 1.8), at(0, 0.2, 0.35), hair, M.Fabric, "Egg")
				k.fine(v(0.6, 2.2, 0.6), at(1.05, -1.1, 0.3) * rot(0, 0, 8), hair, M.Fabric, "Egg")
			end

			if style.beard == "tash" then
				k.fine(v(1.4, 0.4, 0.45), at(0, -0.38, -1), hair, M.Fabric, "Egg")
			elseif style.beard == "full" then
				k.add(v(1.9, 1.5, 1.4), at(0, -0.75, -0.5), hair, M.Fabric, "Egg")
			elseif style.beard == "long" then
				k.add(v(1.7, 2.4, 1.1), at(0, -1.15, -0.75) * rot(-12, 0, 0), hair, M.Fabric, "Egg")
			end
		end)

		if style.neck == "ruff" then
			k.fine(v(2.6, 0.55, 2.4), at(0, 1.05, -0.05), CREAM, M.Fabric, "Egg")
		elseif style.neck == "collar" then
			k.fine(v(2.5 * bulk, 0.8, 2 * bulk), at(0, 0.9, 0), accent, M.Fabric, "Egg")
		elseif not k.lite then
			k.add(v(2, 0.6, 1.8), at(0, 1, 0), accent, M.Fabric, "Egg")
			k.mover("flap", at(0.55, 1.05, 0.75), function(knot)
				knot.Size = v(0.75, 0.6, 0.6)
				knot.Color = accent
				knot.Material = M.Fabric
				k.add(v(0.8, 0.16, 3), at(0, 0, 1.6), accent, M.Fabric)
			end)
		end
	end)
end

-- ============ people who aren't in the League ============
local SKINS = { Color3.fromRGB(244, 204, 170), Color3.fromRGB(222, 170, 130), Color3.fromRGB(176, 122, 84), Color3.fromRGB(122, 80, 54), Color3.fromRGB(86, 56, 42) }
local HAIRS = { Color3.fromRGB(48, 36, 34), Color3.fromRGB(112, 66, 38), Color3.fromRGB(206, 154, 78), Color3.fromRGB(178, 74, 44), Color3.fromRGB(206, 206, 210) }
local COATS = { Color3.fromRGB(64, 84, 106), Color3.fromRGB(118, 78, 54), Color3.fromRGB(78, 104, 76), Color3.fromRGB(126, 58, 62), Color3.fromRGB(70, 66, 96) }
-- one rival's hat on its own, for a player's avatar; pieces sit round the middle of a head
function DriverModel.hat(k: RigKit.Kit, style: Style)
	hats[style.hat](k, style.hatColor, style.accent)
end

function DriverModel.reach(style: Style): number
	return REACH[style.hat] or 0
end

local HATS = { "cap", "top", "straw", "woolly", "bowler", "kerchief", "none" }
local HAIRSTYLES = { "short", "long", "bun", "puffs", "braid", "short" }

function DriverModel.random(seed: number, paint: Color3): Style
	local rng = Random.new(seed)
	local function pick(from: { any }): any
		return from[rng:NextInteger(1, #from)]
	end
	local beard: string? = nil
	local roll = rng:NextNumber()
	if roll < 0.18 then
		beard = "full"
	elseif roll < 0.34 then
		beard = "tash"
	end
	local hat, hair = pick(HATS), pick(HAIRSTYLES)
	if hat ~= "none" and (hair == "bun" or hair == "puffs") then
		hair = "short" -- it would only stick out through the hat
	end
	return {
		skin = pick(SKINS),
		coat = pick(COATS),
		accent = paint:Lerp(CREAM, 0.25), -- tied to the rig, so the pair read as a team
		hat = hat,
		hatColor = pick(COATS),
		face = pick({ "goggles", "goggles", "glasses", "bare" }),
		hair = hair,
		hairColor = pick(HAIRS),
		beard = beard,
		neck = pick({ "scarf", "scarf", "collar" }),
		bulk = rng:NextNumber(0.92, 1.15),
	}
end

return DriverModel
