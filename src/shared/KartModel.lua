--!strict
-- The rig's LOOK, built from its loadout. One builder shared by player karts
-- (welded to the physics chassis), bots (anchored, moved by PivotTo) and the
-- workshop preview (inside a ViewportFrame). The chassis alone does physics, and is
-- invisible: each frame decides where its own wheels, seat and other parts go.
--
-- Wheels sit on the chassis; everything else rides on one "body" mover, so RigMotion can
-- bounce and lean it. A full rig is at most 110 pieces, the light one (detail = false) 45;
-- one made only of showpieces (Showpieces.lua) comes to about 180 and 60. A mask on the driver
-- adds up to 14, or 11; a topper (TopperModel) up to 12.
-- Metal trim follows each part's level: iron, steel, brass, gold, then gold with a glow.
-- A player's own rig also gets the FITTINGS its levels have earned: at most 50 pieces more, and
-- none on the light one.
--
-- The rig faces -Z. Origin = centre of the 6x2x9 chassis; road is at y = -3.5.

local KartParts = require(script.Parent:WaitForChild("KartParts"))
local RigKit = require(script.Parent:WaitForChild("RigKit"))
local DriverModel = require(script.Parent:WaitForChild("DriverModel"))
local Extras = require(script.Parent:WaitForChild("Extras"))
local Masks = require(script.Parent:WaitForChild("Masks"))
local Rivals = require(script.Parent:WaitForChild("Rivals"))
local Showpieces = require(script.Parent:WaitForChild("Showpieces"))
local TopperModel = require(script.Parent:WaitForChild("TopperModel"))

export type Look = {
	loadout: { [string]: string },
	paint: Color3,
	driver: boolean?, -- add a driver (bots; players sit in the seat themselves)
	who: string?, -- a rival's id or name; anyone else gets a made-up driver of their own
	levels: { [string]: number }?, -- part id -> level. Left out: everything in tidy brass (3)
	detail: boolean?, -- false = the light version, for crowds and far away
	mask: string?, -- on the driver, and its finish: ids from Masks. A rival always wears their own
	finish: string?,
	topper: string?, -- an id from Extras. Some rivals have one of their own
}

local KartModel = {}

local M = Enum.Material
local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local ALONG_Z, UPRIGHT = RigKit.ALONG_Z, RigKit.UPRIGHT
local INK, STEEL, CREAM = RigKit.INK, RigKit.STEEL, RigKit.CREAM
local WOOD, LEATHER, GLOW, EMBER, TAIL = RigKit.WOOD, RigKit.LEATHER, RigKit.GLOW, RigKit.EMBER, RigKit.TAIL
local GLASS = Color3.fromRGB(180, 225, 235)
local v, at, rot = RigKit.v, RigKit.at, RigKit.rot

type Kit = RigKit.Kit
type Builder = (k: Kit, color: Color3) -> ()

-- ============ LAYOUT: what makes the outline ============
-- Mount offsets are relative to where the part builders below put things by default.
type Layout = {
	front: number, -- axle positions along the rig
	rear: number,
	halfFront: number, -- inner edge of the wheels, from the middle
	halfRear: number,
	frontScale: number,
	rearScale: number,
	seat: Vector3,
	nose: Vector3,
	engine: Vector3,
	wing: Vector3,
	block: Vector3,
	lamps: Vector3?, -- mirrored; nil = the frame has its own
	tail: Vector3,
	topper: Vector3, -- the tray; tools/test_toppers.py checks that nothing else gets there
}
local LAYOUT: { [string]: Layout } = {
	crate = { front = -5, rear = 3.4, halfFront = 2.3, halfRear = 3, frontScale = 0.78, rearScale = 1.3, seat = v(0, 0.4, 0.9), nose = v(0, -1.5, -2), engine = v(0, 0, 0.8), wing = v(0, 0.2, 1.1), block = v(0.4, -1.1, -0.6), lamps = v(1.5, 0.9, -5), tail = v(2.2, 1, 6.2), topper = v(4.1, 2.3, 0) },
	bathtub = { front = -3.2, rear = 3.2, halfFront = 3, halfRear = 3, frontScale = 0.85, rearScale = 0.85, seat = v(0, 0.9, 0.6), nose = v(0, 0.2, 0), engine = v(0, 0.2, 2.2), wing = v(0, 1.4, 1.9), block = v(-0.6, -1.4, 0), lamps = v(1.5, 2.6, -4.8), tail = v(1.8, 0.8, 7.4), topper = v(4.9, 1.9, 0) },
	canoe = { front = -5, rear = 5, halfFront = 1.9, halfRear = 1.9, frontScale = 0.95, rearScale = 0.95, seat = v(0, 0.1, -0.6), nose = v(0, -0.6, -3.2), engine = v(0, -0.6, 0), wing = v(0, 0.2, 2.3), block = v(0.9, -0.7, 0), lamps = v(1.2, 1.9, -6.6), tail = v(0.9, 1.7, 7.4), topper = v(4.4, 2, 0) },
	needle = { front = -6.4, rear = 4.8, halfFront = 3.1, halfRear = 3.1, frontScale = 0.95, rearScale = 1.2, seat = v(0, 0.1, 1.2), nose = v(0, -1.7, -5), engine = v(0, -0.9, 1.3), wing = v(0, -0.4, 3), block = v(1.2, -1.4, 0), lamps = v(1.1, 0.2, -8), tail = v(1.1, 0.3, 7.4), topper = v(4.3, 1.8, 0) },
	beetle = { front = -3.5, rear = 3.3, halfFront = 2.9, halfRear = 2.9, frontScale = 0.95, rearScale = 0.95, seat = v(0, 1.1, -0.6), nose = v(0, -0.9, -0.9), engine = v(0, 0.2, 0.2), wing = v(0, 0.9, 0.9), block = v(-0.5, -0.9, 0), tail = v(1.6, 0.6, 5.6), topper = v(4, 1.9, -2) },
	bed = { front = -4.2, rear = 4.2, halfFront = 2.9, halfRear = 2.9, frontScale = 0.8, rearScale = 0.8, seat = v(0, 1.2, 0.4), nose = v(0, -0.6, -1.3), engine = v(0, -0.6, 3.3), wing = v(0, 0.4, 3), block = v(-0.2, -1, -1), lamps = v(2.9, 3.6, -5.6), tail = v(2.4, 0.2, 6), topper = v(4, 2, 0) },
	piano = { front = -5.2, rear = 3.6, halfFront = 2.6, halfRear = 3, frontScale = 0.9, rearScale = 0.9, seat = v(0, 0.8, 1.4), nose = v(0, -0.3, -3.4), engine = v(0, -0.4, 1), wing = v(0, 0.2, 1.4), block = v(-0.2, -1.2, 1), lamps = v(2.2, 0.8, -7.6), tail = v(2.2, 0.4, 5.8), topper = v(4.5, 1.9, 0) },
	whale = { front = -4.9, rear = 4.2, halfFront = 3.2, halfRear = 3.2, frontScale = 0.9, rearScale = 0.9, seat = v(0, 1.4, 1.1), nose = v(0, -1, -3.4), engine = v(0, -0.3, 0.3), wing = v(0, -0.5, 0.7), block = v(-0.5, -0.9, 0.7), tail = v(1.9, 0.1, 5.3), topper = v(4, 2, 0) },
	teacup = { front = -2.9, rear = 2.9, halfFront = 3.5, halfRear = 3.5, frontScale = 0.75, rearScale = 0.75, seat = v(0, 0.7, 0), nose = v(0, -0.6, 0.1), engine = v(0, -0.2, 1.2), wing = v(0, 1.4, 0.8), block = v(-1.5, -1.6, 0), lamps = v(1.4, 1.2, -4), tail = v(2, -0.6, 5), topper = v(5, 3.1, 0) },
}

-- Joins cross-sections into two side walls. station = { z, half width, bottom, top }
type Station = { number }
local function hull(k: Kit, stations: { Station }, color: Color3, material: Enum.Material, flare: number, rim: Color3, rimMaterial: Enum.Material, thick: number)
	for i = 1, #stations - 1 do
		local a, b = stations[i], stations[i + 1]
		for _, s in { -1, 1 } do
			local from = v(s * a[2], (a[3] + a[4]) / 2, a[1])
			local to = v(s * b[2], (b[3] + b[4]) / 2, b[1])
			local height = math.max(a[4] - a[3], b[4] - b[3])
			k.add(v(0.4, height, (to - from).Magnitude + 0.25), CFrame.lookAt(from:Lerp(to, 0.5), to) * rot(0, 0, s * flare), color, material)
			local out = v(s * math.sin(math.rad(flare)) * height / 2, 0, 0)
			k.fineBar(v(s * a[2], a[4], a[1]) + out, v(s * b[2], b[4], b[1]) + out, thick, rim, rimMaterial)
		end
	end
end

-- ============ FRAME ============
-- c is the frame's own material colour (wood, enamel); k.P is the player's paint, k.D and
-- k.L its darker and lighter tones.
local frames: { [string]: Builder } = {
	-- a proper soapbox racer: pointed, low at the front, big wheels at the back
	crate = function(k, c)
		hull(k, { { -7, 0.7, -1.7, 0.3 }, { -4, 1.8, -1.8, 1 }, { 0, 2.6, -1.8, 1.7 }, { 5, 2.6, -1.6, 2.4 } }, k.P, M.WoodPlanks, 0, c, M.Wood, 0.42)
		k.add(v(4.8, 0.3, 11), at(0, -1.6, -0.6), c, M.WoodPlanks)
		k.add(v(3, 0.35, 4.6), at(0, 0.78, -4.6) * rot(9, 0, 0), k.L, M.WoodPlanks) -- bonnet
		k.fine(v(3.3, 0.16, 0.5), at(0, 0.98, -4.4) * rot(9, 0, 0), LEATHER, M.Leather) -- and its strap
		k.add(v(5.2, 4, 0.4), at(0, 0.6, 5), k.D, M.WoodPlanks)
		for _, s in { -1, 1 } do
			k.number(2.2, at(s * 2.44, -0.1, -2) * rot(0, s * 11, 0), s)
			k.fine(v(0.5, 4.2, 0.6), at(s * 2.6, 0.5, 4.9), k.trim, M.Metal) -- corner irons
		end
		k.fineBar(v(-2.3, 1, 5.2), v(-2.3, 8.4, 5.8), 0.25, WOOD, M.Wood)
		if not k.lite then
			k.mover("flap", at(-2.3, 7.6, 5.8), function(sleeve) -- pennant
				sleeve.Size = v(0.4, 1.9, 0.4)
				sleeve.Color, sleeve.Material = k.trim, M.Metal
				k.add(v(0.14, 3.2, 1.6), at(0, 0, 1.7) * rot(90, 0, 0), k.L, M.Fabric, "Wedge")
			end)
		end
	end,
	-- a slipper bath: short, wide, high-backed, open on top
	bathtub = function(k, c)
		hull(k, { { -4.7, 1.5, -0.8, 2.2 }, { -2.9, 2.8, -1, 2.2 }, { 2.4, 2.8, -1, 2.9 }, { 4.5, 1.5, -0.6, 4.4 } }, k.P, M.SmoothPlastic, 8, c, M.Marble, 0.75)
		k.add(v(6, 2.6, 9.6), at(0, -0.9, 0), k.D, M.SmoothPlastic, "Egg")
		k.add(v(3.2, 3, 0.4), at(0, 0.7, -4.8), k.P)
		k.add(v(3.2, 5, 0.4), at(0, 1.9, 4.6), k.P)
		k.fineBar(v(-1.7, 2.3, -4.8), v(1.7, 2.3, -4.8), 0.75, c, M.Marble)
		for _, s in { -1, 1 } do
			k.fine(v(1, 1.8, 1.2), at(s * 2, -1.9, -1.6) * rot(0, 0, s * 14), k.trim, M.Metal, "Egg") -- claw feet
			k.number(1.9, at(s * 3.02, 0.9, -0.2) * rot(0, 0, s * -8), s)
		end
		k.fineBar(v(0, 2.4, -4.6), v(0, 3.8, -4.3), 0.42, k.trim) -- tap
		k.fineBar(v(0, 3.8, -4.3), v(0, 3.5, -3), 0.42, k.trim)
		k.fineBar(v(2.4, 2, 4.4), v(2.4, 9, 4.2), 0.35, k.trim) -- shower
		k.fineBar(v(2.4, 9, 4.2), v(0.4, 9.2, 1.6), 0.35, k.trim)
		k.fine(v(0.4, 1.9, 1.9), at(0.4, 8.8, 1.6) * UPRIGHT, k.trim, M.Metal, CYL)
		k.fine(v(1, 0.85, 1.3), at(1.5, 3, -3.9) * rot(0, 24, 0), Color3.fromRGB(246, 196, 62), M.SmoothPlastic, "Egg") -- the duck
		k.fine(v(0.7, 0.7, 0.7), at(1.65, 3.6, -4.25), Color3.fromRGB(246, 196, 62), M.SmoothPlastic, BALL)
	end,
	-- long and narrow, both ends curling up, with an outrigger float
	canoe = function(k, c)
		hull(k, { { -9.3, 0.15, 1.4, 4.2 }, { -5.8, 1.45, -1, 1.7 }, { 0, 2.05, -1.5, 1 }, { 5.8, 1.45, -1, 1.7 }, { 9.2, 0.15, 1.4, 4 } }, k.P, M.Wood, 3, k.L, M.Wood, 0.4)
		k.add(v(3.8, 1.9, 14.4), at(0, -1.2, 0), k.D, M.Wood, "Egg")
		for _, z in { -2.6, 2.8 } do
			local beam = z < 0 and k.bar or k.fineBar
			beam(v(-2.6, 1.2, z), v(5.8, -1.1, z), 0.38, c, M.Wood)
		end
		k.add(v(1.5, 1.5, 9.5), at(5.8, -1.7, 0), k.P, M.Wood, "Egg")
		k.fine(v(1.56, 1.56, 1.6), at(5.8, -1.7, -2.6), k.L, M.Wood, "Egg")
		for _, s in { -1, 1 } do
			k.fineBar(v(s * -1, 1.5, -5.2), v(s * 2.6, 4.6, -5.8), 0.25, c, M.Wood) -- crossed paddles on the prow
			k.fine(v(0.25, 2.2, 1.3), at(s * 3.1, 5, -5.9) * rot(0, 90, s * -40), k.L, M.Wood, "Egg")
			k.fine(v(0.3, 1, 1.5), at(s * 1.05, 1.6, -7.6) * rot(18, s * 21, 0), CREAM, M.SmoothPlastic, "Egg") -- a painted eye
		end
	end,
	-- a streamliner: huge pointed nose, open wheels out on struts, tail fin
	needle = function(k, c)
		k.add(v(3.7, 3, 12), at(0, -0.5, 0.4), k.P, M.SmoothPlastic, "Egg")
		k.add(v(2.9, 2.3, 13), at(0, -0.7, -5), k.P, M.SmoothPlastic, "Egg")
		k.add(v(2.2, 2, 8), at(0, -0.1, 5.4), k.D, M.SmoothPlastic, "Egg")
		k.fine(v(2.5, 2, 0.5), at(0, -0.7, -8), k.L, M.SmoothPlastic, "Egg") -- nose band
		k.fine(v(0.8, 0.14, 9), at(0, 0.56, -5) * rot(4, 0, 0), k.L)
		k.add(v(0.45, 4, 5), at(0, 2.4, 5.6), k.P, M.SmoothPlastic, "Wedge")
		k.fine(v(0.52, 1, 1.25), at(0, 3.9, 7.45), k.L, M.SmoothPlastic, "Wedge")
		if not k.lite then
			k.add(v(2.6, 1.3, 0.2), at(0, 1.6, -1.6) * rot(-38, 0, 0), GLASS, M.Glass).Transparency = 0.45
		end
		for _, s in { -1, 1 } do
			for _, z in { -6.4, 4.8 } do
				k.fineBar(v(s * 0.7, -0.6, z + 0.9), v(s * 3.2, -1.9, z), 0.3, k.trim)
				k.fineBar(v(s * 0.7, -0.6, z - 0.9), v(s * 3.2, -1.9, z), 0.3, k.trim)
			end
			for i = 0, 2 do
				k.fineBar(v(s * 1.4, 0, -1 + i * 0.9), v(s * 2.2, -0.2, i * 0.9), 0.42, k.trim)
			end
			k.fineBar(v(s * 2.2, -0.3, -0.1), v(s * 2.1, -0.3, 6.8), 0.55, k.trim)
			k.number(1.7, at(s * 1.78, -0.4, -1.7) * rot(0, s * 6, 0), s)
		end
		k.fine(v(0.5, 0.5, 1.4), at(0, -0.7, -11.3), c, M.SmoothPlastic, "Egg")
	end,
	-- round as a button, wing cases half open, bulging lamp eyes
	beetle = function(k, c)
		k.add(v(6.6, 3.6, 9), at(0, -0.4, 0.4), k.D, M.SmoothPlastic, "Egg")
		k.add(v(4.8, 2.6, 4), at(0, -0.5, -4), k.P, M.SmoothPlastic, "Egg")
		k.fine(v(4.5, 0.4, 1), at(0, -0.9, -5.6), k.trim, M.Metal, "Egg") -- bumper
		for _, s in { -1, 1 } do
			k.add(v(3.2, 1, 7), at(s * 2.7, 2.6, 2.7) * rot(14, s * 14, s * 30), k.P, M.SmoothPlastic, "Egg")
			if not k.lite then -- a gauzy wing under the case
				k.add(v(2.6, 0.2, 6.4), at(s * 2.1, 1.7, 4.4) * rot(8, s * 22, s * 16), k.L, M.Glass, "Egg").Transparency = 0.4
			end
			for i = 0, 1 do
				k.fine(v(1.15 - i * 0.25, 0.35, 1.15 - i * 0.25), at(s * (2.65 + i * 0.35), 3.12 + i * 0.1, 1.3 + i * 2.3) * rot(14, 0, s * 30), k.D, M.SmoothPlastic, "Egg")
			end
			for _, z in { -3.5, 3.3 } do
				k.add(v(2, 1.6, 4.4), at(s * 3.7, 0.1, z), k.P, M.SmoothPlastic, "Egg") -- mudguards
			end
			k.add(v(1.9, 1.9, 1.4), at(s * 1.5, 0.7, -5.2), GLOW, M.Neon, "Egg")
			k.fine(v(2.3, 2.3, 1), at(s * 1.5, 0.7, -4.85), k.trim, M.Metal, "Egg")
			k.fineBar(v(s * 0.7, 1, -4.6), v(s * 1.4, 3.8, -6), 0.2, INK)
			k.fineBar(v(s * 1.4, 3.8, -6), v(s * 2.5, 4.6, -7.4), 0.2, INK)
			k.fine(v(0.8, 0.8, 0.8), at(s * 2.5, 4.6, -7.4), c, M.Neon, BALL)
		end
	end,
	-- half a four-poster: headboard, canopy, quilt
	bed = function(k, c)
		k.add(v(5.8, 0.7, 11), at(0, -0.9, 0), c, M.Wood)
		k.add(v(5.5, 1, 10.4), at(0, 0, 0), CREAM, M.Fabric)
		k.add(v(5.9, 1.2, 5.6), at(0, 0.1, -2.4), k.P, M.Fabric)
		for i = 0, 3 do -- patchwork, over the edge of the quilt
			local s = i % 2 * 2 - 1
			k.fine(v(1.5, 1.3, 1.5), at(s * (i < 2 and 2.27 or 0.76), 0.1, i < 2 and -1.6 or -3.2), i < 2 and k.L or k.D, M.Fabric)
		end
		k.fine(v(6, 1.25, 0.9), at(0, 0.12, 0.2), CREAM, M.Fabric)
		k.add(v(4.4, 1.3, 2), at(0, 1.1, 4), CREAM, M.Fabric, "Egg")
		k.add(v(6, 4.4, 0.6), at(0, 1.6, 5.6), c, M.Wood)
		k.fine(v(0.62, 5.6, 5.6), at(0, 3.4, 5.6) * ALONG_Z, c, M.Wood, CYL)
		k.fine(v(0.7, 2.6, 2.6), at(0, 4, 5.6) * ALONG_Z, k.trim, M.Metal, CYL) -- a plaque in the headboard
		k.add(v(6, 2.2, 0.6), at(0, 0.4, -5.6), c, M.Wood)
		for _, s in { -1, 1 } do
			k.bar(v(s * 2.9, -1, 5.6), v(s * 2.9, 9.2, 5.6), 0.55, c, M.Wood)
			k.fineBar(v(s * 2.9, -1, -5.6), v(s * 2.9, 2.8, -5.6), 0.55, c, M.Wood)
			k.fine(v(1, 1, 1), at(s * 2.9, 9.7, 5.6), k.trim, M.Metal, BALL)
			k.fine(v(0.25, 1.4, 4.4), at(s * 3, 8.4, 3.4), k.L, M.Fabric)
			k.fine(v(0.5, 5, 1.2), at(s * 2.8, 5.8, 5), k.P, M.Fabric, "Egg") -- tied-back curtain
			k.fine(v(0.65, 0.4, 1), at(s * 2.8, 5, 5), k.trim, M.Metal, "Egg")
		end
		k.add(v(6.2, 0.35, 4.6), at(0, 9.1, 3.4), k.P, M.Fabric)
		k.fine(v(6.2, 1.4, 0.25), at(0, 8.4, 1.2), k.L, M.Fabric)
	end,
	-- a runaway grand: keys at the driver, lid propped open to one side
	piano = function(k, c)
		k.add(v(6, 2, 6), at(0, -0.5, -2.2), k.P, M.SmoothPlastic)
		k.add(v(2, 5.2, 5.2), at(-0.4, -0.5, -5.4) * UPRIGHT, k.P, M.SmoothPlastic, CYL)
		k.add(v(5.4, 0.2, 5.6), at(0, 0.6, -2.6), k.trim, M.Metal)
		for i = -2, 2 do
			k.fine(v(0.08, 0.12, 5.4), at(i * 1, 0.75, -2.8) * rot(0, i * -2, 0), CREAM, M.Metal)
		end
		k.add(v(6.2, 0.3, 8), at(-1.1, 3, -3.2) * rot(0, 0, -42), k.P, M.SmoothPlastic) -- lid
		k.fine(v(5.4, 0.12, 7.2), at(-1.1, 3, -3.2) * rot(0, 0, -42) * at(0, -0.17, 0), k.L, M.Wood)
		k.fineBar(v(2.6, 0.4, -3), v(0.6, 4.3, -3.4), 0.2, k.trim)
		k.add(v(6.2, 0.6, 1.8), at(0, 0.4, -0.2), k.D, M.SmoothPlastic)
		k.add(v(5.4, 0.25, 1.2), at(0, 0.85, 0), CREAM, M.SmoothPlastic)
		for i = -3, 3 do
			if i ~= 0 then
				k.fine(v(0.34, 0.24, 0.72), at(i * 0.72, 1.05, -0.2), INK, M.SmoothPlastic)
			end
		end
		for _, s in { -1, 1 } do
			k.fine(v(0.14, 0.3, 6), at(s * 3.02, -0.9, -2.2), k.trim, M.Metal) -- a line down each side
			k.fine(v(0.8, 0.5, 0.5), at(s * 2.7, 1.2, -0.3) * UPRIGHT, k.trim, M.Metal, CYL) -- candles
			k.fine(v(0.35, 0.8, 0.35), at(s * 2.7, 2, -0.3), EMBER, M.Neon, "Egg")
		end
		k.add(v(4.6, 0.5, 5.6), at(0, -1.2, 3), c, M.Wood)
		k.add(v(4.8, 1.8, 2), at(0, -0.1, 5), c, M.Wood)
	end,
	-- fairground teacup: round, flared, on a saucer
	teacup = function(k, c)
		k.add(v(0.4, 10.4, 10.4), at(0, -1.7, 0) * UPRIGHT, c, M.Marble, CYL)
		k.fine(v(0.42, 9, 9), at(0, -1.6, 0) * UPRIGHT, k.trim, M.Metal, CYL)
		k.add(v(0.8, 5, 5), at(0, -1.1, 0) * UPRIGHT, k.L, M.Marble, CYL)
		k.add(v(6.4, 3, 6.4), at(0, -0.1, 0), k.D, M.SmoothPlastic, "Egg")
		local n = k.lite and 6 or 10
		local wide = 2 * 3.6 * math.tan(math.pi / n)
		for i = 0, n - 1 do
			local turn = rot(0, (i + 0.5) * 360 / n, 0)
			k.add(v(wide, 3, 0.35), turn * at(0, 1.1, -3.5) * rot(14, 0, 0), i % 2 == 0 and k.P or k.L, M.SmoothPlastic)
			k.fine(v(wide * 1.1, 0.42, 0.55), turn * at(0, 2.6, -3.88), k.trim, M.Metal)
		end
		k.bar(v(3.7, 2, 0), v(5.8, 1.6, 0), 0.7, c, M.Marble) -- handle
		k.fineBar(v(-1.6, 0, 1.6), v(-4, 6.6, 3), 0.35, STEEL) -- spoon
		k.fine(v(1.7, 2.4, 0.6), at(-4.3, 7.4, 3.2) * rot(0, 25, 20), STEEL, M.Metal, "Egg")
	end,
	whale = Showpieces.whale,
}

-- ============ ENGINE (sits behind the seat) ============
local engines: { [string]: Builder } = {
	windup = function(k, c)
		k.add(v(2.6, 2.2, 2.2), at(0, 2.5, 3.9), c, M.Metal, CYL)
		local hot, hotM = k.hot(INK, M.Metal)
		for i = -1, 1 do
			k.fine(v(0.25, 2.5, 2.5), at(i * 0.85, 2.5, 3.9), i == 0 and hot or k.trim, i == 0 and hotM or M.Metal, CYL)
		end
		k.fine(v(1.8, 0.4, 0.4), at(0, 2.5, 5.7) * ALONG_Z, STEEL, M.Metal, CYL)
		k.mover("spinZ", at(0, 2.5, 6.8), function(boss) -- the key
			boss.Size = v(0.9, 0.7, 0.7)
			boss.Color, boss.Material = STEEL, M.Metal
			if k.lite then
				k.add(v(4.4, 2, 0.45), at(0, 0, 0), k.trim, M.Metal, "Egg")
				return
			end
			for _, s in { -1, 1 } do
				k.add(v(2.2, 2.4, 0.45), at(s * 1.2, 0, 0), k.trim, M.Metal, "Egg")
				k.add(v(0.5, 0.95, 0.95), at(s * 1.25, 0, 0) * ALONG_Z, INK, M.Metal, CYL)
			end
		end)
		k.puff(v(0, 3.8, 4), "steam")
	end,
	kettle = function(k, c)
		k.add(v(3.5, 3.1, 3.1), at(0, 2.9, 4), c, M.Metal, "Egg")
		k.fine(v(0.35, 3.2, 3.2), at(0, 2.6, 4) * UPRIGHT, k.trim, M.Metal, CYL) -- riveted band
		k.add(v(0.6, 1.8, 1.8), at(0, 4.4, 4) * UPRIGHT, k.trim, M.Metal, CYL)
		k.fine(v(0.6, 0.6, 0.6), at(0, 5, 4), INK, M.SmoothPlastic, BALL)
		k.add(v(2.4, 0.65, 0.65), at(0, 3.7, 6) * rot(35, 0, 0) * ALONG_Z, c, M.Metal, CYL)
		k.fine(v(0.4, 1.1, 1.1), at(0, 2.7, 5.4) * ALONG_Z, CREAM, M.SmoothPlastic, CYL) -- gauge
		k.fine(v(2, 0.6, 2), at(0, 1.45, 4), EMBER, M.Neon) -- coals underneath
		if not k.lite then
			k.mover("spinX", at(-2.05, 2.5, 4.2), function(axle) -- flywheel
				axle.Shape = CYL
				axle.Size = v(0.3, 2.3, 2.3)
				axle.Color, axle.Material = k.trim, M.Metal
				k.add(v(0.36, 1.7, 0.6), at(0, 0, 0), INK, M.Metal)
			end)
		end
		k.puff(v(0, 4.6, 7), "steam")
	end,
	twin = function(k, c)
		k.add(v(3.6, 1.4, 2.4), at(0, 1.9, 4), c, M.Metal)
		local hot, hotM = k.hot(INK, M.Metal)
		for _, s in { -1, 1 } do
			local cant = at(s * 0.95, 3.4, 4) * rot(0, 0, s * -18)
			k.add(v(2.4, 1.4, 1.4), cant * UPRIGHT, STEEL, M.Metal, CYL)
			for i = 0, 1 do
				k.fine(v(0.2, 1.85, 1.85), cant * at(0, i * 0.6 - 0.25, 0) * UPRIGHT, hot, hotM, CYL)
			end
			k.fine(v(3, 0.65, 0.65), at(s * 1.2, 1.5, 6) * rot(10, 0, 0) * ALONG_Z, k.trim, M.Metal, CYL)
			k.puff(v(s * 1.2, 1.7, 7.5), "smoke")
		end
		if not k.lite then
			k.mover("spinZ", at(0, 2.1, 5.35), function(crank)
				crank.Size = v(1.9, 0.5, 0.3)
				crank.Color, crank.Material = k.trim, M.Metal
			end)
		end
	end,
	turbine = function(k, c)
		k.add(v(4.2, 2.9, 2.9), at(0, 2.9, 4.4) * ALONG_Z, c, M.Glass, CYL).Transparency = 0.45
		if not k.lite then
			k.mover("spinZ", at(0, 2.9, 4.4), function(shaft)
				shaft.Size = v(0.6, 0.6, 4)
				shaft.Color, shaft.Material = k.trim, M.Metal
				for i = 0, 2 do
					k.add(v(0.45, 2.5, 0.35), at(0, 0, -1.3 + i * 1.2) * rot(0, 0, i * 60), STEEL, M.Metal)
				end
			end)
			k.add(v(1.2, 1.7, 1.7), at(0, 2.9, 1.9) * ALONG_Z, INK, M.Metal, CYL) -- intake
		end
		k.fine(v(0.4, 3.2, 3.2), at(0, 2.9, 2.4) * ALONG_Z, k.trim, M.Metal, CYL)
		k.add(v(0.4, 3.2, 3.2), at(0, 2.9, 6.5) * ALONG_Z, k.trim, M.Metal, CYL)
		local hot, hotM = k.hot(GLOW, M.Neon)
		k.add(v(0.3, 2, 2), at(0, 2.9, 6.7) * ALONG_Z, hot, hotM, CYL)
		k.fine(v(2.4, 1.4, 3), at(0, 1.4, 4.4), INK, M.Metal) -- cradle
		k.puff(v(0, 2.9, 7), "steam")
	end,
	coil = function(k, c)
		k.add(v(3.4, 0.9, 2.6), at(0, 1.8, 4.2), INK, M.Metal)
		k.fine(v(3.5, 0.3, 2.7), at(0, 2.15, 4.2), k.trim, M.Metal)
		k.fine(v(3, 0.9, 0.9), at(0, 3.5, 4.2) * UPRIGHT, k.trim, M.Metal, CYL)
		if k.lite then
			k.add(v(2.4, 1.6, 1.6), at(0, 3.4, 4.2) * UPRIGHT, c, M.Neon, CYL)
		end
		for i = 0, 3 do
			local d = 2.3 - i * 0.35
			k.fine(v(0.28, d, d), at(0, 2.6 + i * 0.6, 4.2) * UPRIGHT, c, M.Neon, CYL)
		end
		local hot, hotM = k.hot(c, M.Neon)
		k.mover("spinY", at(0, 5.3, 4.2), function(ball)
			ball.Shape = BALL
			ball.Size = v(1.5, 1.5, 1.5)
			ball.Color, ball.Material = hot, hotM
			k.fine(v(2.8, 0.22, 0.4), at(0, 0, 0), k.trim, M.Metal) -- whirling prongs
			k.fine(v(0.4, 0.22, 2.8), at(0, 0, 0), k.trim, M.Metal)
		end)
		k.puff(v(0, 5.3, 4.2), "sparks")
	end,
	cuckoo = Showpieces.cuckoo,
}

-- ============ WHEELS ============
type WheelSpec = { r: number, w: number }
local WHEEL: { [string]: WheelSpec } = {
	spools = { r = 1.7, w = 1.5 },
	slicks = { r = 1.75, w = 2 },
	casters = { r = 1.35, w = 1.1 },
	tractor = { r = 2.35, w = 2 },
	wire = { r = 2, w = 0.8 },
	lantern = { r = 1.95, w = 1.5 },
}
-- the ring that level 2 puts round each hub: how far it stands out of the wheel, how wide
local RING: { [string]: { number } } = {
	spools = { 0.25, 1.05 },
	slicks = { 0.07, 1.5 },
	casters = { 0.05, 1.7 },
	tractor = { 0.14, 1.4 },
	wire = { 0.06, 1.8 },
	lantern = { 0.2, 0.85 },
}
local function buildWheels(k: Kit, id: string, c: Color3, layout: Layout, earned: number)
	local spec = WHEEL[id] or WHEEL.spools
	local w = spec.w
	local rim, rimM = k.hot(c, M.SmoothPlastic)
	for _, front in { true, false } do
		local r = spec.r * (front and layout.frontScale or layout.rearScale)
		local half = front and layout.halfFront or layout.halfRear
		local z = front and layout.front or layout.rear
		if front or half > 3 or not k.lite then -- from afar only the wide ones are missed
			k.add(v(half * 2 + 0.8, 0.5, 0.5), at(0, -3.5 + r, z), INK, M.Metal, CYL)
		end
		for _, s in { -1, 1 } do
			local pivot = at(s * (half + w / 2), -3.5 + r, z)
			if id == "casters" then -- the fork stays still while the wheel turns
				k.fine(v(w + 0.7, 0.4, r * 1.3), pivot * at(0, r + 0.2, 0), c, M.Metal)
				k.fine(v(0.25, r + 0.4, r * 0.8), pivot * at(s * (w / 2 + 0.25), r * 0.4, 0), k.trim, M.Metal)
			end
			if earned >= 3 and front then -- Rail Rollers, lying on their sides
				k.fine(v(0.5, 1.5, 1.5), pivot * at(s * (w / 2 + 0.35), 0, 0) * UPRIGHT, INK, M.Rubber, CYL)
				k.fine(v(0.62, 0.7, 0.7), pivot * at(s * (w / 2 + 0.45), 0, 0) * UPRIGHT, k.trim, M.Metal, CYL)
			end
			k.mover("wheel", pivot, function(hub)
				hub.Shape = CYL -- the hub cap is the piece everything turns on
				hub.Size = v(w + 0.5, r * 0.45, r * 0.45)
				hub.Color, hub.Material = k.trim, M.Metal
				if id == "casters" then -- a cross bar for a cap, to see it turn by
					hub.Shape = Enum.PartType.Block
					hub.Size = v(w + 0.5, r * 1.1, r * 0.34)
				end
				if id == "spools" then
					k.add(v(w * 0.7, r * 1.4, r * 1.4), CFrame.new(), Color3.fromRGB(196, 160, 104), M.Fabric, CYL) -- rope
					if k.lite then
						k.add(v(w, r * 2, r * 2), CFrame.new(), c, M.Wood, CYL)
						return
					end
					for _, e in { -1, 1 } do
						k.add(v(0.32, r * 2, r * 2), at(e * w * 0.45, 0, 0), c, M.Wood, CYL)
					end
					k.add(v(w * 0.9 + 0.45, r * 1.7, 0.5), CFrame.new(), k.level >= 5 and rim or CREAM, k.level >= 5 and rimM or M.Wood)
				elseif id == "lantern" then
					Showpieces.lantern(k, c, r, w)
				elseif id == "tractor" then
					k.add(v(w, r * 1.84, r * 1.84), CFrame.new(), INK, M.Rubber, CYL)
					for i = 0, 1 do
						k.fine(v(w + 0.1, r * 1.98, 0.8), rot(i * 90, 0, 0), INK, M.Rubber)
					end
					k.add(v(w + 0.2, r * 1.1, r * 1.1), CFrame.new(), rim, rimM, CYL)
				elseif id == "wire" then
					k.add(v(w, r * 2, r * 2), CFrame.new(), INK, M.Rubber, CYL)
					k.add(v(w + 0.1, r * 1.62, r * 1.62), CFrame.new(), CREAM, M.SmoothPlastic, CYL)
					for i = 0, 1 do
						k.fine(v(w + 0.25, r * 1.62, 0.22), rot(i * 90, 0, 0), rim, rimM)
					end
				elseif id == "casters" then
					k.add(v(w, r * 2, r * 2), CFrame.new(), INK, M.Rubber, CYL)
					k.add(v(w + 0.08, r * 1.4, r * 1.4), CFrame.new(), rim, rimM, CYL)
				else
					k.add(v(w, r * 2, r * 2), CFrame.new(), INK, M.Rubber, CYL)
					k.fine(v(w + 0.05, r * 1.62, r * 1.62), CFrame.new(), CREAM, M.SmoothPlastic, CYL) -- whitewall
					k.add(v(w + 0.1, r * 1.35, r * 1.35), CFrame.new(), rim, rimM, CYL)
					k.fine(v(w + 0.18, r * 1.2, 0.42), CFrame.new(), INK, M.Metal)
				end
				if earned >= 2 then
					local ring = RING[id] or RING.slicks
					k.fine(v(w + ring[1], r * ring[2], r * ring[2]), CFrame.new(), k.trim, M.Metal, CYL)
				end
				if earned >= 4 then -- a knock-off star, to see it turn by
					k.fine(v(w + 0.56, r * 1.15, r * 0.24), CFrame.new(), k.L, M.Metal)
				end
			end, r, front)
		end
	end
end

-- ============ NOSE ============
local noses: { [string]: Builder } = {
	bare = function(k, c)
		k.add(v(5, 1.4, 0.5), at(0, 1, -5.1), c, M.WoodPlanks)
		k.fine(v(5.1, 0.4, 0.55), at(0, 1.1, -5.1), k.P, M.WoodPlanks)
		for _, s in { -1, 1 } do
			k.fine(v(0.65, 0.5, 0.5), at(s * 2.1, 1, -5.1) * ALONG_Z, k.trim, M.Metal, CYL)
		end
		k.fine(v(0.8, 1.2, 1.2), at(1.1, 2.1, -5.4) * ALONG_Z, k.trim, M.Metal, CYL) -- bulb horn
		k.fine(v(0.8, 0.8, 0.8), at(1.1, 2.1, -4.7), TAIL, M.Rubber, BALL)
	end,
	cone = function(k, c)
		k.fine(v(0.5, 3.3, 3.3), at(0, 1.4, -4.7) * ALONG_Z, k.trim, M.Metal, CYL)
		if k.lite then
			k.add(v(2, 2.7, 2.7), at(0, 1.4, -5.6) * ALONG_Z, c, M.Cardboard, CYL)
			k.add(v(1.8, 1.5, 1.5), at(0, 1.4, -7.2) * ALONG_Z, TAIL, M.Cardboard, CYL)
			return
		end
		for i = 0, 3 do
			local d = 2.9 - i * 0.75
			k.add(v(1.1, d, d), at(0, 1.4, -5.2 - i * 1) * ALONG_Z, i % 2 == 0 and c or k.P, M.Cardboard, CYL)
		end
		local hot, hotM = k.hot(TAIL, M.Fabric)
		k.add(v(0.95, 0.95, 0.95), at(0, 1.4, -8.4), hot, hotM, BALL)
	end,
	plough = function(k, c)
		local hot, hotM = k.hot(k.trim, M.Metal)
		for _, s in { -1, 1 } do
			local blade = at(s * 1.9, 0, -6) * rot(-12, s * 28, 0)
			k.add(v(4.6, 2.4, 0.5), blade, c, M.Metal)
			k.fine(v(4.7, 0.4, 0.65), blade * at(0, -1.1, -0.05), k.trim, M.Metal)
		end
		k.fine(v(0.6, 3.1, 0.9), at(0, 0.1, -7.1) * rot(-12, 0, 0), hot, hotM) -- the cutting edge
	end,
	splitter = function(k, c)
		k.add(v(8, 0.3, 2.6), at(0, -1.1, -5.8), c)
		k.add(v(4.4, 1.6, 2.6), at(0, 0.8, -5.6), k.P, M.SmoothPlastic, "Wedge")
		local hot, hotM = k.hot(k.trim, M.Metal)
		k.fine(v(8.1, 0.2, 0.35), at(0, -1.1, -7.1), hot, hotM)
		for _, s in { -1, 1 } do
			k.fine(v(0.25, 1.4, 2.6), at(s * 4, -0.5, -5.8), TAIL)
		end
		k.fine(v(2.8, 0.7, 0.3), at(0, 0.45, -6.7) * rot(-31, 0, 0), INK, M.Metal) -- air slot
	end,
	lamp = function(k, c)
		k.add(v(1.4, 3, 3), at(0, 1.7, -5.2) * ALONG_Z, k.trim, M.Metal, CYL)
		k.fine(v(0.5, 3.4, 3.4), at(0, 1.7, -4.6) * ALONG_Z, k.D, M.Metal, CYL)
		k.add(v(2.7, 2.7, 1.8), at(0, 1.7, -6), c, M.Neon, "Egg")
		k.fine(v(3.2, 0.25, 0.25), at(0, 1.7, -6.85), k.trim, M.Metal, CYL)
		k.fine(v(3.2, 0.25, 0.25), at(0, 1.7, -6.85) * UPRIGHT, k.trim, M.Metal, CYL)
		k.fine(v(3.3, 0.5, 2), at(0, 3, -5.7) * rot(-8, 0, 0), k.P, M.Metal, "Egg") -- hood
	end,
	gramophone = Showpieces.gramophone,
}

-- ============ WING ============
local wings: { [string]: Builder } = {
	hoop = function(k, c)
		for _, s in { -1, 1 } do
			k.bar(v(s * 1.9, 2.1, 2.4), v(s * 1.9, 5.5, 2.4), 0.48, c, M.Metal)
			k.fineBar(v(s * 1.8, 4.9, 2.5), v(s * 1.8, 2, 4.4), 0.32, k.trim)
		end
		k.bar(v(-1.9, 5.5, 2.4), v(1.9, 5.5, 2.4), 0.48, c, M.Metal)
		local hot, hotM = k.hot(k.P, M.Leather)
		k.fine(v(2.2, 0.85, 0.85), at(0, 5.5, 2.4), hot, hotM, CYL) -- padding
	end,
	plank = function(k, c)
		for _, s in { -1, 1 } do
			k.add(v(0.4, 3, 0.6), at(s * 2.3, 3.6, 5.6), INK, M.Metal)
			k.fine(v(0.3, 1.3, 2.3), at(s * 3.7, 5.3, 5.7) * rot(12, 0, 0), k.trim, M.Metal)
		end
		k.add(v(7.4, 0.45, 1.9), at(0, 5.2, 5.7) * rot(12, 0, 0), c, M.WoodPlanks)
		local hot, hotM = k.hot(k.P, M.WoodPlanks)
		k.fine(v(7.3, 0.5, 0.5), at(0, 5.2, 5.7) * rot(12, 0, 0) * at(0, 0.02, 0.75), hot, hotM)
	end,
	kite = function(k, c)
		k.add(v(6.4, 0.25, 2.4), at(0, 5, 5.4), k.lite and c or k.P, M.Fabric)
		k.add(v(6.4, 0.25, 2.4), at(0, 7.4, 5.4), c, M.Fabric)
		if k.lite then
			k.add(v(5.2, 4, 0.3), at(0, 5.4, 5.4), CREAM, M.Fabric)
			return
		end
		for _, s in { -1, 1 } do
			k.add(v(0.25, 2.4, 2.4), at(s * 3.1, 6.2, 5.4), CREAM, M.Fabric)
		end
		k.bar(v(0, 1.9, 5.4), v(0, 7.4, 5.4), 0.45, WOOD, M.Wood)
		k.mover("flap", at(0, 7.3, 6.4), function(knot)
			knot.Size = v(0.7, 0.4, 0.5)
			knot.Color, knot.Material = k.hot(k.trim, M.Metal)
			k.add(v(0.7, 0.12, 1.7), at(0, 0, 0.85), k.L, M.Fabric)
		end)
	end,
	fins = function(k, c)
		local hot, hotM = k.hot(TAIL, M.Neon)
		for _, s in { -1, 1 } do
			local fin = at(s * 2.6, 3.8, 5.2) * rot(0, 0, s * -10)
			k.add(v(0.4, 3.6, 3.4), fin, c, M.SmoothPlastic, "Wedge")
			k.fine(v(0.48, 1.1, 1.04), fin * at(0, 1.25, 1.18), k.L, M.SmoothPlastic, "Wedge")
			k.fine(v(0.5, 0.8, 0.8), at(s * 2.95, 5.2, 6.95), hot, hotM, BALL)
		end
		k.fine(v(5.4, 0.5, 0.5), at(0, 2.3, 5.8), k.trim, M.Metal, CYL) -- ties the pair together
	end,
	biplane = function(k, c)
		k.add(v(9.4, 0.35, 2), at(0, 4.5, 5.4) * rot(6, 0, 0), c, M.SmoothPlastic)
		k.add(v(9.4, 0.35, 2), at(0, 6.7, 5.4) * rot(6, 0, 0), k.P)
		if k.lite then
			k.add(v(3, 4.6, 0.3), at(0, 4.4, 5.4), INK, M.Metal)
			return
		end
		for _, s in { -1, 1 } do
			k.bar(v(s * 4.2, 4.5, 5), v(s * 3.4, 6.7, 5.4), 0.25, WOOD, M.Wood)
			k.bar(v(s * 1.6, 2.1, 5.4), v(s * 1.6, 6.7, 5.4), 0.4, INK)
		end
		k.mover("spinZ", at(0, 5.6, 6.5), function(boss) -- a little propeller between the wings
			boss.Size = v(0.5, 2, 0.25)
			boss.Color, boss.Material = k.hot(k.trim, M.Metal)
		end)
	end,
	stainedglass = Showpieces.stainedglass,
}

-- ============ BLOCK (strapped to the left running board) ============
local FOOT = v(1.6, 0, 0) -- where a topper's bracket meets the body, on every frame
local BX = -3.9
local blocks: { [string]: Builder } = {
	sandbag = function(k, c)
		k.add(v(1.8, 1.3, 2.5), at(BX, 0.5, 0), c, M.Fabric, "Egg")
		k.fine(v(1.5, 1, 2), at(BX, 1.35, 0.1), c, M.Fabric, "Egg")
		k.fine(v(1.86, 1.9, 0.3), at(BX, 0.85, 0.1), LEATHER, M.Leather, "Egg")
		local hot, hotM = k.hot(k.trim, M.Metal)
		k.fine(v(0.3, 0.55, 0.5), at(BX - 0.85, 0.9, 0.1), hot, hotM)
	end,
	anvil = function(k, c)
		k.fine(v(1.1, 1.2, 1.5), at(BX, 0.55, 0), c, M.Metal)
		k.add(v(1.7, 0.8, 2.6), at(BX, 1.5, 0.2), c, M.Metal)
		k.fine(v(1.2, 0.7, 1.8), at(BX, 1.5, -1.5), c, M.Metal, "Egg")
		local hot, hotM = k.hot(k.trim, M.Metal)
		k.fine(v(1.76, 0.2, 2.1), at(BX, 1.87, 0.3), hot, hotM) -- worn bright on top
	end,
	cork = function(k, c)
		k.add(v(1.8, 1.8, 2.2), at(BX, 0.9, 0), c, M.WoodPlanks)
		for i = -1, 1, 2 do
			k.fine(v(0.8, 0.7, 0.7), at(BX, 2, i * 0.5) * UPRIGHT, CREAM, M.Sand, CYL)
		end
		local hot, hotM = k.hot(k.trim, M.Metal)
		k.fine(v(1.9, 0.3, 2.3), at(BX, 1.5, 0), hot, hotM)
	end,
	gyro = function(k, c)
		k.mover("spinX", at(BX, 1.4, 0), function(drum)
			drum.Shape = CYL
			drum.Size = v(0.6, 2.4, 2.4)
			drum.Color, drum.Material = c, M.Metal
			local hot, hotM = k.hot(INK, M.Metal)
			k.fine(v(0.7, 1.9, 0.45), at(0, 0, 0), hot, hotM)
		end)
		if not k.lite then
			k.add(v(0.25, 2.9, 2.9), at(BX, 1.4, 0) * UPRIGHT, k.trim, M.Metal, CYL).Transparency = 0.15
			k.add(v(1.6, 0.5, 0.5), at(BX, 1.4, 0), INK, M.Metal, CYL)
		end
	end,
	battery = function(k, c)
		k.add(v(2.2, 1.7, 1.7), at(BX, 1.1, 0) * UPRIGHT, c, M.Glass, CYL).Transparency = 0.3
		k.fine(v(0.75, 1.5, 0.75), at(BX, 1, 0) * rot(0, 0, 12), Color3.fromRGB(96, 156, 62), M.SmoothPlastic, "Egg")
		k.fine(v(0.4, 1.8, 1.8), at(BX, 2.3, 0) * UPRIGHT, k.trim, M.Metal, CYL)
		local hot, hotM = k.hot(TAIL, M.Neon)
		k.fine(v(0.5, 0.5, 0.5), at(BX, 2.75, 0), hot, hotM, BALL)
	end,
	organ = function(k, c)
		Showpieces.organ(k, c, BX)
	end,
	snowglobe = function(k, c)
		Showpieces.snowglobe(k, c, BX)
	end,
}

-- ============ FITTINGS: what a part's level bolts on ============
-- New pieces for every level, each about what that level does on the road (Knacks), and never a
-- bigger part. They hang on the same mount as the part itself. The wheels' are in buildWheels.
-- tools/test_upgrades.py counts them and keeps them out of a topper's way.
local TIP: { [string]: Vector3 } = { -- the outer end of each wing
	hoop = v(2.1, 5.3, 2.5),
	plank = v(3.7, 5.7, 6.2),
	kite = v(3.2, 7.3, 6.2),
	fins = v(3, 5.2, 6.5),
	biplane = v(4.4, 4.6, 6.1),
	stainedglass = v(0.9, 2.7, 5.9),
}
local fittings: { [string]: (k: Kit, id: string, layout: Layout) -> () } = {
	frame = function(k, _id, layout)
		-- runners to slide on, low down between the wheels
		local x = math.min(layout.halfFront, layout.halfRear) + 0.35
		local from, to = layout.front + 2, layout.rear - 1.8
		local hot, hotM = k.hot(k.L, M.Metal)
		for _, s in { -1, 1 } do
			k.fineBar(v(s * x, -2.2, from), v(s * x, -2.2, to), 0.4, k.trim)
			if k.level >= 3 then -- skid plates: they glow when a short skid pays double
				k.fine(v(0.3, 0.9, 1.7), at(s * x, -2.3, to - 0.6), hot, hotM, "Wedge")
			end
		end
		if k.level >= 4 then -- a whip aerial with a pennant
			local foot = v(layout.tail.X * 0.8, layout.tail.Y + 0.2, layout.tail.Z - 0.7)
			k.fineBar(foot, foot + v(0, 4.2, 0.5), 0.14, k.trim)
			k.mover("flap", CFrame.new(foot + v(0, 4, 0.5)), function(ring)
				ring.Size = v(0.28, 0.5, 0.28)
				ring.Color, ring.Material = k.trim, M.Metal
				k.add(v(0.1, 1.5, 0.8), at(0, 0, 0.9) * rot(90, 0, 0), k.L, M.Fabric, "Wedge")
			end)
		end
	end,
	engine = function(k)
		for _, s in { -1, 1 } do -- side pipes, sweeping back
			k.fineBar(v(s * 1.4, 1.5, 4.4), v(s * 2.3, 1.7, 6.9), 0.5, k.trim)
			if k.level >= 5 then
				k.fine(v(0.3, 0.42, 0.42), at(s * 2.38, 1.72, 7.12) * ALONG_Z, EMBER, M.Neon, CYL)
				k.puff(v(s * 2.4, 1.8, 7.3), "smoke")
			end
		end
		if k.level >= 3 then -- a long-legged flywheel
			k.mover("spinX", at(2.25, 2.7, 4.3), function(wheel)
				wheel.Shape = CYL
				wheel.Size = v(0.28, 2, 2)
				wheel.Color, wheel.Material = k.trim, M.Metal
				k.add(v(0.36, 1.6, 0.4), CFrame.new(), INK, M.Metal)
			end)
		end
		if k.level >= 4 then -- a stack with a cap
			k.fineBar(v(-1.7, 1.7, 3.3), v(-1.9, 4.9, 3.4), 0.5, INK)
			k.fine(v(0.3, 0.85, 0.85), at(-1.9, 5, 3.4) * UPRIGHT, k.trim, M.Metal, CYL)
		end
	end,
	nose = function(k)
		local hot, hotM = k.hot(k.L, M.Metal)
		for _, s in { -1, 1 } do -- little planes that part the wind
			k.fine(v(1.7, 0.16, 1.2), at(s * 2.9, 0.5, -5.2) * rot(-10, s * 16, s * 8), hot, hotM)
			if k.level >= 4 then
				k.fine(v(0.16, 0.9, 1.3), at(s * 3.7, 0.7, -5.05) * rot(0, s * 16, 0), k.trim, M.Metal)
			end
		end
		if k.level >= 3 then -- a wind wheel, to find the calm air by
			k.fineBar(v(2.1, 0.6, -5), v(2.3, 2.5, -4.9), 0.18, k.trim)
			k.mover("spinZ", at(2.3, 2.5, -5.1), function(blade)
				blade.Size = v(1.5, 0.3, 0.12)
				blade.Color, blade.Material = k.L, M.Metal
				k.add(v(0.3, 1.5, 0.12), CFrame.new(), k.trim, M.Metal)
			end)
		end
	end,
	wing = function(k, id)
		local tip = TIP[id] or TIP.hoop
		local hot, hotM = k.hot(k.trim, M.Metal)
		for _, s in { -1, 1 } do
			local there = v(s * tip.X, tip.Y, tip.Z)
			k.mover("flap", CFrame.new(there), function(knot) -- streamers: they lift with the wind
				knot.Size = v(0.35, 0.35, 0.35)
				knot.Color, knot.Material = k.trim, M.Metal
				k.add(v(0.32, 0.08, 1.9), at(0, 0, 1), k.L, M.Fabric)
			end)
			if k.level >= 3 then
				k.fine(v(0.75, 0.75, 0.75), CFrame.new(there + v(0, 0.35, 0)), hot, hotM, BALL)
			end
			if k.level >= 4 then
				k.mover("spinZ", CFrame.new(there + v(0, 0.35, 0.5)), function(blade)
					blade.Size = v(1.5, 0.26, 0.1)
					blade.Color, blade.Material = k.L, M.Metal
				end)
			end
		end
	end,
	block = function(k)
		for _, s in { -1, 1 } do -- irons round the board that carries it
			k.fine(v(2.3, 0.42, 0.2), at(BX, -0.2, s * 1.35), k.trim, M.Metal)
			if k.level >= 3 then -- ballast, slung under it
				k.fine(v(1.5, 0.75, 0.75), at(BX, -0.7, s * 0.6), INK, M.Metal, CYL)
			end
		end
		if k.level >= 4 then
			k.fineBar(v(BX - 1.3, 0.1, -1.3), v(BX - 1.3, 0.1, 1.3), 0.34, k.trim)
		end
		if k.level >= 5 then -- the battering ram
			k.fineBar(v(BX, 0.1, -1.4), v(BX, 0.1, -2.6), 0.55, k.trim)
			k.fine(v(1.1, 0.95, 0.8), at(BX, 0.1, -2.8), EMBER, M.Neon, "Egg")
		end
	end,
}

-- where the rider sits on this frame, from the chassis centre
function KartModel.seat(loadout: { [string]: string }): Vector3
	return LAYOUT[KartParts.sanitize(loadout).frame].seat
end

-- `taken`: somebody made of parts sits here and hides most of it, so those pieces are saved
local function cockpit(k: Kit, taken: boolean)
	if taken and k.lite then
		return
	end
	k.add(v(2.8, 2.6, 0.6), at(0, 1.4, 1.4) * rot(8, 0, 0), LEATHER, M.Leather)
	if not taken then
		k.fine(v(2.7, 0.5, 2.5), at(0, 0.1, 0.1), LEATHER, M.Leather)
	end
	local tilt = rot(-35, 0, 0)
	-- an avatar sits taller than our own drivers; AvatarActs puts its hands on this rim
	local hub = taken and at(0, 1.3, -1.8) or at(0, 2.3, -1.75)
	if not taken then
		k.fine(v(0.35, 0.35, 2.4), hub * tilt * at(0, 0, -1.2), k.trim, M.Metal)
	end
	k.mover("helm", hub * tilt * ALONG_Z, function(wheel)
		wheel.Shape = CYL
		wheel.Size = v(0.3, 1.9, 1.9)
		wheel.Color, wheel.Material = WOOD, M.Wood
		if not taken then
			k.fine(v(0.4, 1.5, 0.35), at(0, 0, 0), k.trim, M.Metal)
		end
	end)
end

-- the same words always give the same number: race numbers and made-up drivers
local function seedOf(words: string): number
	local n = 7
	for i = 1, #words do
		n = (n * 31 + words:byte(i)) % 1000003
	end
	return n
end

function KartModel.Build(model: Model, root: BasePart, look: Look, welded: boolean): { BasePart }
	local lo = KartParts.sanitize(look.loadout)
	local layout = LAYOUT[lo.frame]
	local rival = look.who and (Rivals.byId[look.who] or Rivals.byName[look.who])
	local words = (look.who or "") .. look.paint:ToHex()
	for _, slot in KartParts.SLOTS do
		words ..= lo[slot]
	end
	local seed = seedOf(words)
	local k = RigKit.new(model, root, welded, look.paint, look.detail == false, seed % 99 + 1)

	local function fit(slot: string, where: Vector3, build: (Color3) -> ())
		local level = look.levels and (look.levels[lo[slot]] or 1) or 3
		k.mount(where, level, function()
			build(KartParts.byId[lo[slot]].color)
		end)
	end
	local ownLevels = look.levels ~= nil and not k.lite -- somebody's upgrades, not just a rig to look at
	local function mount(slot: string, where: Vector3, builders: { [string]: Builder })
		fit(slot, where, function(color)
			builders[lo[slot]](k, color)
			if ownLevels and k.level >= 2 then
				fittings[slot](k, lo[slot], layout)
			end
		end)
	end

	root.Transparency = 1 -- the physics box; the frame is what you see
	fit("wheels", Vector3.zero, function(color)
		buildWheels(k, lo.wheels, color, layout, ownLevels and k.level or 0)
	end)
	k.mover("body", CFrame.new(), function(hub)
		hub.Transparency = 1
		mount("frame", Vector3.zero, frames)
		mount("engine", layout.engine, engines)
		mount("nose", layout.nose, noses)
		mount("wing", layout.wing, wings)
		mount("block", layout.block, blocks)

		fit("frame", Vector3.zero, function()
			local tray = layout.block + v(BX, -0.2, 0)
			k.add(v(math.abs(tray.X) + 0.8, 0.3, 2.6), at(tray.X / 2 - 0.4, tray.Y, tray.Z), WOOD, M.WoodPlanks) -- carries the block
			local lamp, tail = layout.lamps, layout.tail
			for _, s in { -1, 1 } do
				if lamp then
					k.add(v(1.1, 1.1, 1.1), at(s * lamp.X, lamp.Y, lamp.Z), GLOW, M.Neon, BALL)
					k.fine(v(1.45, 1.45, 1), at(s * lamp.X, lamp.Y, lamp.Z + 0.35), k.trim, M.Metal, "Egg")
				end
				k.fine(v(0.8, 0.65, 0.35), at(s * tail.X, tail.Y, tail.Z), TAIL, M.Neon, "Egg")
			end
			if k.level >= 5 then -- light spilling out from under the floor
				k.fine(v(3, 0.2, 7), at(0, -1.95, 0), EMBER, M.Neon)
			end
			if k.lite then
				k.add(v(tail.X * 2 + 0.7, 0.5, 0.3), at(0, tail.Y, tail.Z), TAIL, M.Neon)
			end
		end)

		local topper = look.topper
		if rival then
			topper = Extras.OF_RIVAL[rival.id]
		end
		if topper then
			k.mount(layout.topper, 3, function()
				TopperModel.build(k, topper :: string, FOOT - v(layout.topper.X, layout.topper.Y, 0))
			end)
		end

		fit("frame", layout.seat, function()
			cockpit(k, look.driver == true)
			if look.driver then
				if rival then
					DriverModel.build(k, rival.look, Masks.OF_RIVAL[rival.id], rival.finish)
				else
					DriverModel.build(k, DriverModel.random(seed, look.paint), look.mask, look.finish)
				end
			end
		end)
	end)

	return k.painted
end

return KartModel
