--!strict
-- The rig's LOOK, built from its loadout. One builder shared by player karts
-- (welded to the physics chassis), bots (anchored, moved by PivotTo) and the
-- workshop preview (inside a ViewportFrame). Every part here is decor: no
-- collisions, no ray hits, no touch events. The chassis alone does physics, and is
-- invisible: each frame decides where its own wheels, seat and other parts go.
--
-- Wheels, keys and fans are MOVERS: small groups that the RigMotion client script turns.
--
-- The rig faces -Z. Origin = centre of the 6x2x9 chassis; road is at y = -3.5.

local CollectionService = game:GetService("CollectionService")
local KartParts = require(script.Parent:WaitForChild("KartParts"))

export type Look = {
	loadout: { [string]: string },
	paint: Color3,
	driver: boolean?, -- add a goggled driver (bots; players sit in the seat)
}

local KartModel = {}

local M = Enum.Material
local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local INK = Color3.fromRGB(38, 44, 60)
local STEEL = Color3.fromRGB(164, 168, 178)
local BRASS = Color3.fromRGB(222, 170, 72)
local CREAM = Color3.fromRGB(250, 238, 212)
local WOOD = Color3.fromRGB(162, 116, 70)
local GLOW = Color3.fromRGB(255, 238, 190)
local TAIL = Color3.fromRGB(255, 82, 62)
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0) -- cylinders run along X
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

type Ctx = {
	model: Model,
	root: BasePart,
	welded: boolean,
	paint: Color3,
	painted: { BasePart },
	shift: CFrame, -- where the current slot is mounted on this frame
	group: Model?, -- the mover being built, if any
	hub: BasePart?,
}
type MoverFn = (kind: string, pivot: CFrame, radius: number, front: boolean, build: () -> ()) -> ()
type AddFn = (Vector3, CFrame, Color3, Enum.Material?, (Enum.PartType | string)?) -> BasePart

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end
local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end
local function rot(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function adder(ctx: Ctx): (AddFn, AddFn, MoverFn)
	local function add(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, shape: any): BasePart
		local p: BasePart
		if shape == "Wedge" then
			p = Instance.new("WedgePart")
		else
			p = Instance.new("Part")
			if shape == "Egg" then -- a ball mesh can stretch; PartType.Ball cannot
				local mesh = Instance.new("SpecialMesh")
				mesh.MeshType = Enum.MeshType.Sphere
				mesh.Parent = p
			elseif shape then
				(p :: any).Shape = shape
			end
		end
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = size
		p.Color = color
		p.Material = material or M.SmoothPlastic
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CFrame = ctx.hub and ctx.hub.CFrame * offset or ctx.root.CFrame * ctx.shift * offset
		p.Anchored = not ctx.welded
		p.Massless = ctx.welded
		p.Parent = ctx.group or ctx.model
		if ctx.welded then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = ctx.hub or ctx.root
			weld.Part1 = p
			weld.Parent = p
		end
		return p
	end
	local function paint(size: Vector3, offset: CFrame, _: Color3, material: Enum.Material?, shape: any): BasePart
		local p = add(size, offset, ctx.paint, material, shape)
		table.insert(ctx.painted, p)
		return p
	end
	-- parts added inside `build` are placed relative to `pivot` and turn with it
	local function mover(kind: string, pivot: CFrame, radius: number, front: boolean, build: () -> ())
		local rest = ctx.shift * pivot
		local group = Instance.new("Model")
		group.Name = "Mover"
		local hub = Instance.new("Part")
		hub.Name = "Hub"
		hub.Size = Vector3.one * 0.2
		hub.Transparency = 1
		hub.CanCollide, hub.CanQuery, hub.CanTouch = false, false, false
		hub.CFrame = ctx.root.CFrame * rest
		hub.Anchored = not ctx.welded
		hub.Massless = ctx.welded
		hub.Parent = group
		group.PrimaryPart = hub
		if ctx.welded then
			local weld = Instance.new("Weld") -- a plain Weld: its C0 can be turned
			weld.Name = "MoverWeld"
			weld.Part0, weld.Part1, weld.C0 = ctx.root, hub, rest
			weld.Parent = hub
		end
		group:SetAttribute("Kind", kind)
		group:SetAttribute("Rest", rest)
		group:SetAttribute("Radius", radius)
		group:SetAttribute("Front", front)
		ctx.group, ctx.hub = group, hub
		build()
		ctx.group, ctx.hub = nil, nil
		group.Parent = ctx.model
		CollectionService:AddTag(group, "RigMover")
	end
	return add, paint, mover
end

type Builder = (add: AddFn, paint: AddFn, color: Color3, mover: MoverFn) -> ()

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
}
local LAYOUT: { [string]: Layout } = {
	crate = { front = -5, rear = 3.4, halfFront = 2.3, halfRear = 3, frontScale = 0.78, rearScale = 1.3, seat = v(0, 0.4, 0.9), nose = v(0, -1.5, -2), engine = v(0, 0, 0.8), wing = v(0, 0.2, 1.1), block = v(0.4, -1.1, -0.6), lamps = v(1.5, 0.9, -5), tail = v(2.2, 1, 6.2) },
	bathtub = { front = -3.2, rear = 3.2, halfFront = 3, halfRear = 3, frontScale = 0.85, rearScale = 0.85, seat = v(0, 0.9, 0.6), nose = v(0, 0.2, 0), engine = v(0, 0.2, 2.2), wing = v(0, 1.4, 1.9), block = v(-0.6, -1.4, 0), lamps = v(1.5, 2.6, -4.8), tail = v(1.8, 0.8, 7.4) },
	canoe = { front = -5, rear = 5, halfFront = 1.9, halfRear = 1.9, frontScale = 0.95, rearScale = 0.95, seat = v(0, 0.1, -0.6), nose = v(0, -0.6, -4.4), engine = v(0, -0.6, 0), wing = v(0, 0.2, 2.3), block = v(0.9, -0.7, 0), lamps = v(1.2, 1.9, -6.6), tail = v(0.9, 1.7, 7.4) },
	needle = { front = -6.4, rear = 4.8, halfFront = 3.1, halfRear = 3.1, frontScale = 0.95, rearScale = 1.2, seat = v(0, 0.1, 1.2), nose = v(0, -1.7, -6), engine = v(0, -0.9, 1.3), wing = v(0, -0.4, 3), block = v(1.2, -1.4, 0), lamps = v(1.1, 0.2, -8), tail = v(1.1, 0.3, 7.4) },
	beetle = { front = -3.5, rear = 3.3, halfFront = 2.9, halfRear = 2.9, frontScale = 0.95, rearScale = 0.95, seat = v(0, 1.1, -0.6), nose = v(0, -0.9, -0.9), engine = v(0, 0.2, 0.2), wing = v(0, 0.9, 0.9), block = v(-0.5, -0.9, 0), tail = v(1.6, 0.6, 5.6) },
	bed = { front = -4.2, rear = 4.2, halfFront = 2.9, halfRear = 2.9, frontScale = 0.8, rearScale = 0.8, seat = v(0, 1.2, 0.4), nose = v(0, -0.6, -1.3), engine = v(0, -0.6, 3.3), wing = v(0, 0.4, 3), block = v(-0.2, -1, -1), lamps = v(2.9, 3.6, -5.6), tail = v(2.4, 0.2, 6) },
	piano = { front = -5.2, rear = 3.6, halfFront = 2.6, halfRear = 3, frontScale = 0.9, rearScale = 0.9, seat = v(0, 0.8, 1.4), nose = v(0, -0.3, -3.4), engine = v(0, -0.4, 1), wing = v(0, 0.2, 1.4), block = v(-0.2, -1.2, 1), lamps = v(2.2, 0.8, -7.6), tail = v(2.2, 0.4, 5.8) },
	teacup = { front = -2.9, rear = 2.9, halfFront = 3.5, halfRear = 3.5, frontScale = 0.75, rearScale = 0.75, seat = v(0, 0.7, 0), nose = v(0, -0.6, 0.1), engine = v(0, -0.2, 1.2), wing = v(0, 1.4, 0.8), block = v(-1.5, -1.6, 0), lamps = v(1.4, 1.2, -4), tail = v(2, -0.6, 5) },
}

-- Joins cross-sections into two side walls. station = { z, half width, bottom, top }
type Station = { number }
local function hull(put: AddFn, stations: { Station }, color: Color3, material: Enum.Material, flare: number, rim: ((Vector3, Vector3) -> ())?)
	for i = 1, #stations - 1 do
		local a, b = stations[i], stations[i + 1]
		for _, s in { -1, 1 } do
			local from = v(s * a[2], (a[3] + a[4]) / 2, a[1])
			local to = v(s * b[2], (b[3] + b[4]) / 2, b[1])
			local height = math.max(a[4] - a[3], b[4] - b[3])
			put(v(0.4, height, (to - from).Magnitude + 0.25), CFrame.lookAt(from:Lerp(to, 0.5), to) * rot(0, 0, s * -flare), color, material)
			if rim then
				local out = v(s * math.sin(math.rad(flare)) * height / 2, 0, 0)
				rim(v(s * a[2], a[4], a[1]) + out, v(s * b[2], b[4], b[1]) + out)
			end
		end
	end
end
-- a round bar between two points
local function bar(put: AddFn, a: Vector3, b: Vector3, thick: number, color: Color3, material: Enum.Material?)
	put(v((b - a).Magnitude + thick * 0.4, thick, thick), CFrame.lookAt(a:Lerp(b, 0.5), b) * ALONG_Z, color, material or M.Metal, CYL)
end

-- ============ FRAME ============
-- c is the frame's own material colour (wood, enamel); paint is the player's colour.
local frames: { [string]: Builder } = {
	-- a proper soapbox racer: pointed, low at the front, big wheels at the back
	crate = function(add, paint, c)
		local body = { { -7, 0.7, -1.7, 0.3 }, { -4, 1.8, -1.8, 1 }, { 0, 2.6, -1.8, 1.7 }, { 5, 2.6, -1.6, 2.4 } }
		hull(paint, body, INK, M.WoodPlanks, 0, function(a, b)
			bar(add, a, b, 0.4, c, M.Wood)
		end)
		add(v(4.8, 0.3, 11), at(0, -1.6, -0.6), c, M.WoodPlanks)
		paint(v(3, 0.35, 4.4), at(0, 0.75, -4.6) * rot(9, 0, 0), INK, M.WoodPlanks) -- bonnet
		paint(v(5.2, 4, 0.4), at(0, 0.6, 5), INK, M.WoodPlanks)
		add(v(5.4, 0.35, 3.4), at(0, 1.2, 5.6), c, M.WoodPlanks) -- engine shelf
		for _, s in { -1, 1 } do
			add(v(0.15, 2.2, 2.2), at(s * 2.45, 0.3, -0.6), CREAM, M.SmoothPlastic, CYL) -- race number
		end
		bar(add, v(-2.3, 1, 5.2), v(-2.3, 8.4, 5.8), 0.25, WOOD, M.Wood) -- pennant
		add(v(0.12, 1.6, 2.6), at(-2.3, 7.6, 7.1), TAIL, M.Fabric, "Wedge")
	end,
	-- a slipper bath: short, wide, high-backed, open on top
	bathtub = function(add, paint, c)
		local rim = function(a, b)
			bar(add, a, b, 0.7, c, M.Marble)
		end
		hull(paint, { { -4.7, 1.5, -0.8, 2.2 }, { -3.4, 2.7, -1, 2.2 }, { 0, 3, -1, 2.4 }, { 3, 2.7, -1, 3.4 }, { 4.5, 1.5, -0.6, 4.4 } }, INK, M.SmoothPlastic, 8, rim)
		paint(v(6, 2.4, 9.6), at(0, -0.9, 0), INK, M.SmoothPlastic, "Egg")
		paint(v(3.2, 3, 0.4), at(0, 0.7, -4.8), INK)
		paint(v(3.2, 5, 0.4), at(0, 1.9, 4.6), INK)
		bar(add, v(-1.7, 2.3, -4.8), v(1.7, 2.3, -4.8), 0.7, c, M.Marble)
		bar(add, v(-1.7, 4.5, 4.7), v(1.7, 4.5, 4.7), 0.7, c, M.Marble)
		for _, x in { -1, 1 } do
			for _, z in { -2, 2 } do
				add(v(1, 1.5, 1), at(x * 2.2, -1.8, z), BRASS, M.Metal, "Egg") -- claw feet
			end
			add(v(0.9, 0.5, 0.5), at(x * 0.8, 3, -4.4) * UPRIGHT, BRASS, M.Metal, CYL)
		end
		bar(add, v(0, 2.4, -4.6), v(0, 3.6, -4.3), 0.4, BRASS)
		bar(add, v(0, 3.6, -4.3), v(0, 3.4, -3.1), 0.4, BRASS)
		bar(add, v(2.4, 2, 4.4), v(2.4, 9, 4.2), 0.35, BRASS) -- shower
		bar(add, v(2.4, 9, 4.2), v(0.4, 9.2, 1.6), 0.35, BRASS)
		add(v(0.4, 1.9, 1.9), at(0.4, 8.8, 1.6) * UPRIGHT, BRASS, M.Metal, CYL)
		add(v(3.4, 0.4, 3.2), at(0, 1.2, 6.2), STEEL, M.DiamondPlate)
	end,
	-- long and narrow, both ends curling up, with an outrigger float
	canoe = function(add, paint, c)
		hull(paint, { { -9.4, 0.15, 1.4, 4.2 }, { -7.2, 1, -0.7, 2.2 }, { -3.5, 1.8, -1.4, 1.2 }, { 0, 2, -1.5, 1 }, { 3.5, 1.8, -1.4, 1.2 }, { 7.2, 1, -0.7, 2.2 }, { 9.2, 0.15, 1.4, 4 } }, INK, M.Wood, 10, function(a, b)
			bar(add, a, b, 0.35, CREAM, M.Wood)
		end)
		paint(v(3.8, 1.8, 14.4), at(0, -1.2, 0), INK, M.Wood, "Egg")
		for _, z in { -2.6, 2.8 } do
			bar(add, v(-3, 1.2, z), v(5.6, 1.2, z), 0.35, c, M.Wood)
			bar(add, v(5.6, 1.2, z), v(5.8, -1.2, z), 0.35, c, M.Wood)
		end
		paint(v(1.4, 1.4, 9.5), at(5.8, -1.7, 0), INK, M.Wood, "Egg")
		for _, s in { -1, 1 } do -- crossed paddles on the prow
			bar(add, v(s * -1, 1.5, -5.2), v(s * 2.6, 4.6, -5.8), 0.25, c, M.Wood)
			add(v(0.25, 2.2, 1.3), at(s * 3.1, 5, -5.9) * rot(0, 90, s * -40), CREAM, M.Wood, "Egg")
		end
	end,
	-- a streamliner: huge pointed nose, open wheels out on struts, tail fin
	needle = function(add, paint, c)
		paint(v(3.7, 3, 12), at(0, -0.5, 0.4), INK, M.SmoothPlastic, "Egg")
		paint(v(2.9, 2.3, 13), at(0, -0.7, -5), INK, M.SmoothPlastic, "Egg")
		paint(v(2.2, 2, 8), at(0, -0.1, 5.4), INK, M.SmoothPlastic, "Egg")
		add(v(0.8, 0.14, 9), at(0, 0.62, -5) * rot(4, 0, 0), CREAM)
		paint(v(0.45, 4, 5), at(0, 2.4, 5.6), INK, M.SmoothPlastic, "Wedge")
		add(v(2.6, 1.3, 0.2), at(0, 1.6, -1.6) * rot(-38, 0, 0), Color3.fromRGB(180, 225, 235), M.Glass).Transparency = 0.45
		for _, s in { -1, 1 } do
			for _, z in { -6.4, 4.8 } do
				bar(add, v(s * 0.7, -0.6, z + 0.9), v(s * 3.2, -1.9, z), 0.3, STEEL)
				bar(add, v(s * 0.7, -0.6, z - 0.9), v(s * 3.2, -1.9, z), 0.3, STEEL)
			end
			for k = 0, 2 do
				bar(add, v(s * 1.4, 0, -1 + k * 0.9), v(s * 2.2, -0.2, 0 + k * 0.9), 0.4, STEEL)
			end
			bar(add, v(s * 2.2, -0.3, 0), v(s * 2.1, -0.3, 6.6), 0.5, STEEL)
			add(v(0.12, 1.7, 1.7), at(s * 1.72, -0.2, -3), c, M.SmoothPlastic, CYL)
		end
	end,
	-- round as a button, wing cases half open, bulging lamp eyes
	beetle = function(add, paint, c)
		paint(v(6.6, 3.6, 9), at(0, -0.4, 0.4), INK, M.SmoothPlastic, "Egg")
		paint(v(4.8, 2.6, 4), at(0, -0.5, -4), INK, M.SmoothPlastic, "Egg")
		for _, s in { -1, 1 } do
			paint(v(3.2, 1, 7), at(s * 2.7, 2.6, 2.7) * rot(14, s * 14, s * 30), INK, M.SmoothPlastic, "Egg")
			for k = 0, 2 do
				add(v(0.9 - k * 0.15, 0.3, 0.9 - k * 0.15), at(s * (2.6 + k * 0.25), 3.15 + k * 0.08, 1 + k * 1.6) * rot(14, 0, s * 30), INK, M.SmoothPlastic, "Egg")
			end
			for _, z in { -3.5, 3.3 } do
				paint(v(2, 1.6, 4.4), at(s * 3.7, 0.1, z), INK, M.SmoothPlastic, "Egg") -- mudguards
			end
			add(v(1.9, 1.9, 1.4), at(s * 1.5, 0.7, -5.2), GLOW, M.Neon, "Egg")
			add(v(2.2, 2.2, 1), at(s * 1.5, 0.7, -4.9), BRASS, M.Metal, "Egg")
			bar(add, v(s * 0.7, 1, -4.6), v(s * 1.4, 3.8, -6), 0.2, INK)
			bar(add, v(s * 1.4, 3.8, -6), v(s * 2.5, 4.6, -7.4), 0.2, INK)
			add(v(0.8, 0.8, 0.8), at(s * 2.5, 4.6, -7.4), c, M.Neon, BALL)
		end
	end,
	-- half a four-poster: headboard, canopy, quilt
	bed = function(add, paint, c)
		add(v(5.8, 0.7, 11), at(0, -0.9, 0), c, M.Wood)
		add(v(5.5, 1, 10.4), at(0, 0, 0), CREAM, M.Fabric)
		paint(v(5.9, 1.2, 5.6), at(0, 0.1, -2.4), INK, M.Fabric)
		add(v(6, 1.25, 0.9), at(0, 0.12, 0.2), CREAM, M.Fabric)
		add(v(4.4, 1.3, 2), at(0, 1.1, 4), CREAM, M.Fabric, "Egg")
		add(v(6, 4.4, 0.6), at(0, 1.6, 5.6), c, M.Wood)
		add(v(0.6, 5.6, 5.6), at(0, 3.4, 5.6) * ALONG_Z, c, M.Wood, CYL)
		add(v(6, 2.2, 0.6), at(0, 0.4, -5.6), c, M.Wood)
		for _, s in { -1, 1 } do
			bar(add, v(s * 2.9, -1, 5.6), v(s * 2.9, 9.2, 5.6), 0.55, c, M.Wood)
			bar(add, v(s * 2.9, -1, -5.6), v(s * 2.9, 2.8, -5.6), 0.55, c, M.Wood)
			add(v(1, 1, 1), at(s * 2.9, 9.6, 5.6), BRASS, M.Metal, BALL)
			paint(v(0.25, 1.4, 4.4), at(s * 3, 8.4, 3.4), INK, M.Fabric)
			paint(v(0.3, 5, 1.1), at(s * 2.8, 5.8, 5), INK, M.Fabric) -- tied-back curtain
		end
		paint(v(6.2, 0.35, 4.6), at(0, 9.1, 3.4), INK, M.Fabric)
		paint(v(6.2, 1.4, 0.25), at(0, 8.4, 1.2), INK, M.Fabric)
	end,
	-- a runaway grand: keys at the driver, lid propped open to one side
	piano = function(add, paint, c)
		paint(v(6, 2, 6), at(0, -0.5, -2.2), INK, M.SmoothPlastic)
		paint(v(2, 5.2, 5.2), at(-0.4, -0.5, -5.4) * UPRIGHT, INK, M.SmoothPlastic, CYL)
		add(v(5.4, 0.2, 5.6), at(0, 0.6, -2.6), BRASS, M.Metal)
		for k = -3, 3 do
			add(v(0.07, 0.1, 5.4), at(k * 0.7, 0.75, -2.8) * rot(0, k * -1.5, 0), CREAM, M.Metal)
		end
		paint(v(6.2, 0.3, 8), at(-1.1, 3, -3.2) * rot(0, 0, -42), INK, M.SmoothPlastic) -- lid
		bar(add, v(2.6, 0.4, -3), v(0.6, 4.3, -3.4), 0.2, BRASS)
		paint(v(6.2, 0.6, 1.8), at(0, 0.4, -0.2), INK, M.SmoothPlastic)
		add(v(5.4, 0.25, 1.2), at(0, 0.85, 0), CREAM, M.SmoothPlastic)
		for k = -4, 4 do
			if k ~= -2 and k ~= 1 then
				add(v(0.3, 0.2, 0.7), at(k * 0.6, 1.05, -0.2), Color3.fromRGB(24, 24, 30), M.SmoothPlastic)
			end
		end
		add(v(4.6, 0.5, 5.6), at(0, -1.2, 3), c, M.Wood)
		add(v(4.2, 0.8, 2.6), at(0, 0.1, 1.6), Color3.fromRGB(150, 40, 48), M.Fabric) -- stool
		add(v(4.8, 1.8, 2), at(0, -0.1, 5), c, M.Wood)
	end,
	-- fairground teacup: round, flared, on a saucer
	teacup = function(add, paint, c)
		add(v(0.4, 10.4, 10.4), at(0, -1.7, 0) * UPRIGHT, c, M.Marble, CYL)
		add(v(0.42, 9, 9), at(0, -1.6, 0) * UPRIGHT, BRASS, M.Metal, CYL)
		add(v(0.8, 5, 5), at(0, -1.1, 0) * UPRIGHT, c, M.Marble, CYL)
		paint(v(6.4, 3, 6.4), at(0, -0.1, 0), INK, M.SmoothPlastic, "Egg")
		local n = 12
		for k = 0, n - 1 do
			local turn = CFrame.Angles(0, math.rad(k * 360 / n), 0)
			paint(v(2.05, 3, 0.35), turn * at(0, 1.1, -3.5) * rot(14, 0, 0), INK, M.SmoothPlastic)
			add(v(2.25, 0.4, 0.5), turn * at(0, 2.6, -3.88), c, M.Marble)
			if k % 2 == 0 then
				add(v(0.9, 0.9, 0.2), turn * at(0, 1.1, -3.7) * rot(14, 0, 0), CREAM, M.SmoothPlastic, "Egg")
			end
		end
		bar(add, v(3.7, 2, 0), v(5.8, 2.2, 0), 0.7, c, M.Marble) -- handle
		bar(add, v(5.8, 2.2, 0), v(5.9, 0.4, 0), 0.7, c, M.Marble)
		bar(add, v(5.9, 0.4, 0), v(3.3, -0.4, 0), 0.7, c, M.Marble)
		bar(add, v(-1.6, 0, 1.6), v(-4, 6.6, 3), 0.35, STEEL) -- spoon
		add(v(1.7, 2.4, 0.6), at(-4.3, 7.4, 3.2) * rot(0, 25, 20), STEEL, M.Metal, "Egg")
	end,
}

-- ============ ENGINE (sits behind the seat) ============
local engines: { [string]: Builder } = {
	windup = function(add, _, c, mover)
		add(v(2.6, 2.2, 2.2), at(0, 2.5, 3.9), c, M.Metal, CYL)
		for i = -1, 1 do
			add(v(0.25, 2.5, 2.5), at(i * 0.8, 2.5, 3.9), INK, M.Metal, CYL)
		end
		add(v(1.8, 0.35, 0.35), at(0, 2.5, 5.7) * ALONG_Z, STEEL, M.Metal, CYL)
		mover("spinZ", at(0, 2.5, 6.8), 1.4, false, function() -- the key
			for _, s in { -1, 1 } do
				add(v(2.2, 2.4, 0.45), at(s * 1.2, 0, 0), BRASS, M.Metal, "Egg")
				add(v(0.5, 0.9, 0.9), at(s * 1.25, 0, 0) * ALONG_Z, INK, M.Metal, CYL)
			end
		end)
	end,
	kettle = function(add, _, c)
		add(v(3.4, 3, 3), at(0, 2.9, 4), c, M.Metal, "Egg")
		add(v(0.6, 1.8, 1.8), at(0, 4.4, 4) * UPRIGHT, BRASS, M.Metal, CYL)
		add(v(0.6, 0.6, 0.6), at(0, 5, 4), INK, M.SmoothPlastic, BALL)
		add(v(2.2, 0.6, 0.6), at(0, 3.6, 6) * rot(35, 0, 0) * ALONG_Z, c, M.Metal, CYL)
		add(v(0.4, 1, 1), at(0, 2.5, 5.45) * ALONG_Z, CREAM, M.SmoothPlastic, CYL) -- gauge
	end,
	twin = function(add, _, c)
		add(v(3.6, 1.4, 2.4), at(0, 1.9, 4), c, M.Metal)
		for _, s in { -1, 1 } do
			local cant = at(s * 0.95, 3.4, 4) * rot(0, 0, s * -18)
			add(v(2.4, 1.4, 1.4), cant * UPRIGHT, STEEL, M.Metal, CYL)
			for k = -1, 1 do
				add(v(0.18, 1.8, 1.8), cant * at(0, k * 0.55, 0) * UPRIGHT, INK, M.Metal, CYL)
			end
			add(v(2.8, 0.6, 0.6), at(s * 1.2, 1.5, 6) * ALONG_Z, BRASS, M.Metal, CYL)
		end
	end,
	turbine = function(add, _, c, mover)
		add(v(4.2, 2.9, 2.9), at(0, 2.9, 4.4) * ALONG_Z, c, M.Glass, CYL).Transparency = 0.45
		add(v(4, 0.7, 0.7), at(0, 2.9, 4.4) * ALONG_Z, BRASS, M.Metal, CYL)
		mover("spinZ", at(0, 2.9, 4.4), 0.5, false, function()
			for i = 0, 3 do
				add(v(0.4, 2.5, 0.3), at(0, 0, -1.4 + i * 0.9) * rot(0, 0, i * 38), STEEL, M.Metal)
			end
		end)
		for _, z in { 2.4, 6.5 } do
			add(v(0.4, 3.2, 3.2), at(0, 2.9, z) * ALONG_Z, BRASS, M.Metal, CYL)
		end
		add(v(0.3, 2, 2), at(0, 2.9, 6.7) * ALONG_Z, GLOW, M.Neon, CYL)
	end,
	coil = function(add, _, c)
		add(v(3.4, 0.9, 2.6), at(0, 1.8, 4.2), INK, M.Metal)
		add(v(3, 0.8, 0.8), at(0, 3.5, 4.2) * UPRIGHT, BRASS, M.Metal, CYL)
		for i = 0, 3 do
			local d = 2.3 - i * 0.35
			add(v(0.28, d, d), at(0, 2.6 + i * 0.6, 4.2) * UPRIGHT, c, M.Neon, CYL)
		end
		add(v(1.5, 1.5, 1.5), at(0, 5.3, 4.2), c, M.Neon, BALL)
	end,
}

-- ============ WHEELS ============
type WheelSpec = { r: number, w: number }
local WHEEL: { [string]: WheelSpec } = {
	spools = { r = 1.7, w = 1.5 },
	slicks = { r = 1.75, w = 2 },
	casters = { r = 1.35, w = 1.1 },
	tractor = { r = 2.35, w = 2 },
	wire = { r = 2, w = 0.8 },
}
local function buildWheels(add: AddFn, mover: MoverFn, id: string, c: Color3, layout: Layout)
	local spec = WHEEL[id] or WHEEL.spools
	for _, s in { -1, 1 } do
		for _, front in { true, false } do
			local r = spec.r * (front and layout.frontScale or layout.rearScale)
			local half = front and layout.halfFront or layout.halfRear
			local pivot = at(s * (half + spec.w / 2), -3.5 + r, front and layout.front or layout.rear)
			add(v(half + 0.4, 0.5, 0.5), pivot * at(-s * (half + spec.w) / 2, 0, 0), INK, M.Metal, CYL)
			if id == "casters" then -- the fork stays still while the wheel turns
				add(v(spec.w + 0.7, 0.4, r * 1.3), pivot * at(0, r + 0.2, 0), c, M.Metal)
				add(v(0.25, r + 0.4, r * 0.8), pivot * at(s * (spec.w / 2 + 0.25), r * 0.4, 0), c, M.Metal)
			end
			mover("wheel", pivot, r, front, function()
				if id == "spools" then
					add(v(spec.w * 0.7, r * 1.3, r * 1.3), CFrame.new(), INK, M.Fabric, CYL)
					for _, e in { -1, 1 } do
						add(v(0.3, r * 2, r * 2), at(e * spec.w * 0.45, 0, 0), c, M.Wood, CYL)
					end
					for k = 0, 1 do
						add(v(spec.w * 0.9 + 0.4, r * 1.7, 0.4), rot(k * 90, 0, 0), CREAM, M.Wood)
					end
				elseif id == "tractor" then
					add(v(spec.w, r * 1.8, r * 1.8), CFrame.new(), INK, M.SmoothPlastic, CYL)
					for k = 0, 4 do
						add(v(spec.w + 0.1, r * 2, 0.55), rot(k * 36, 0, 0), INK)
					end
					add(v(spec.w + 0.2, r * 0.95, r * 0.95), CFrame.new(), c, M.Metal, CYL)
					add(v(spec.w + 0.3, r * 0.8, 0.3), CFrame.new(), INK, M.Metal)
				elseif id == "wire" then
					add(v(spec.w, r * 2, r * 2), CFrame.new(), INK, M.SmoothPlastic, CYL)
					add(v(spec.w + 0.1, r * 1.65, r * 1.65), CFrame.new(), CREAM, M.SmoothPlastic, CYL)
					for k = 0, 3 do
						add(v(spec.w + 0.25, r * 1.65, 0.16), rot(k * 45, 0, 0), c, M.Metal)
					end
				else
					add(v(spec.w, r * 2, r * 2), CFrame.new(), INK, M.SmoothPlastic, CYL)
					add(v(spec.w + 0.06, r * 1.35, r * 1.35), CFrame.new(), c, M.SmoothPlastic, CYL)
					for k = 0, 2 do
						add(v(spec.w + 0.14, r * 1.2, 0.35), rot(k * 60, 0, 0), INK, M.Metal)
					end
				end
				add(v(spec.w + 0.5, r * 0.4, r * 0.4), CFrame.new(), BRASS, M.Metal, CYL)
			end)
		end
	end
end

-- ============ NOSE ============
local noses: { [string]: Builder } = {
	bare = function(add, _, c)
		add(v(5, 1.4, 0.5), at(0, 1, -5.1), c, M.WoodPlanks)
	end,
	cone = function(add, _, c)
		for i = 0, 3 do
			local d = 2.9 - i * 0.75
			add(v(1.1, d, d), at(0, 1.4, -5.2 - i * 1) * ALONG_Z, i % 2 == 0 and c or TAIL, M.SmoothPlastic, CYL)
		end
	end,
	plough = function(add, _, c)
		for _, s in { -1, 1 } do
			add(v(4.6, 2.4, 0.5), at(s * 1.9, 0, -6) * rot(-12, s * 28, 0), c, M.Metal)
			add(v(4.6, 0.4, 0.6), at(s * 1.9, -1.1, -6.1) * rot(-12, s * 28, 0), INK, M.Metal)
		end
	end,
	splitter = function(add, paint, c)
		add(v(8, 0.3, 2.6), at(0, -1.1, -5.8), c)
		paint(v(4.4, 1.6, 2.6), at(0, 0.8, -5.6), INK, M.SmoothPlastic, "Wedge")
		for _, s in { -1, 1 } do
			add(v(0.25, 1.4, 2.6), at(s * 4, -0.5, -5.8), TAIL)
		end
	end,
	lamp = function(add, _, c)
		add(v(1.4, 3, 3), at(0, 1.7, -5.2) * ALONG_Z, BRASS, M.Metal, CYL)
		add(v(2.7, 2.7, 1.8), at(0, 1.7, -6), c, M.Neon, "Egg")
		add(v(3.4, 0.3, 0.3), at(0, 1.7, -6.8), BRASS, M.Metal, CYL)
	end,
}

-- ============ WING ============
local wings: { [string]: Builder } = {
	hoop = function(add, _, c)
		for _, s in { -1, 1 } do
			add(v(3.4, 0.45, 0.45), at(s * 1.9, 3.8, 2.4) * UPRIGHT, c, M.Metal, CYL)
		end
		add(v(4.2, 0.45, 0.45), at(0, 5.5, 2.4), c, M.Metal, CYL)
	end,
	plank = function(add, _, c)
		for _, s in { -1, 1 } do
			add(v(0.4, 3, 0.6), at(s * 2.3, 3.6, 5.6), INK, M.Metal)
		end
		add(v(7.4, 0.45, 1.9), at(0, 5.2, 5.7) * rot(12, 0, 0), c, M.WoodPlanks)
	end,
	kite = function(add, _, c)
		for _, y in { 5, 7.4 } do
			add(v(6.4, 0.25, 2.4), at(0, y, 5.4), c, M.Fabric)
		end
		for _, s in { -1, 1 } do
			add(v(0.25, 2.4, 2.4), at(s * 3.1, 6.2, 5.4), CREAM, M.Fabric)
			add(v(3.4, 0.3, 0.3), at(s * 1.6, 3.6, 5.4) * UPRIGHT, WOOD, M.Wood, CYL)
		end
	end,
	fins = function(add, paint, c)
		for _, s in { -1, 1 } do
			add(v(0.4, 3.6, 3.4), at(s * 2.6, 3.8, 5.2) * rot(0, 0, s * -10), c, M.SmoothPlastic, "Wedge")
			paint(v(0.5, 0.6, 3.4), at(s * 2.4, 2.4, 5.2), INK)
			add(v(0.5, 0.7, 0.7), at(s * 2.95, 5, 6.8), TAIL, M.Neon, BALL)
		end
	end,
	biplane = function(add, paint, c)
		add(v(9.4, 0.35, 2), at(0, 4.5, 5.4) * rot(6, 0, 0), c, M.SmoothPlastic)
		paint(v(9.4, 0.35, 2), at(0, 6.7, 5.4) * rot(6, 0, 0), INK)
		for _, s in { -1, 1 } do
			for _, x in { 1.6, 4.2 } do
				add(v(2.2, 0.25, 0.25), at(s * x, 5.6, 5.4) * UPRIGHT, WOOD, M.Wood, CYL)
			end
			add(v(2.6, 0.4, 0.4), at(s * 1.6, 3.4, 5.4) * UPRIGHT, INK, M.Metal, CYL)
		end
	end,
}

-- ============ BLOCK (strapped to the left running board, balanced by a toolbox) ============
local BX = -3.9
local blocks: { [string]: Builder } = {
	sandbag = function(add, _, c)
		add(v(1.7, 1.2, 2.4), at(BX, 0.5, 0), c, M.Fabric, "Egg")
		add(v(1.5, 1, 2), at(BX, 1.3, 0.1), c, M.Fabric, "Egg")
	end,
	anvil = function(add, _, c)
		add(v(1.6, 0.5, 2), at(BX, 0.2, 0), c, M.Metal)
		add(v(0.9, 0.8, 1.2), at(BX, 0.8, 0), c, M.Metal)
		add(v(1.7, 0.8, 2.6), at(BX, 1.5, 0.2), c, M.Metal)
		add(v(1.2, 0.7, 1.6), at(BX, 1.5, -1.6), c, M.Metal, "Egg")
	end,
	cork = function(add, _, c)
		add(v(1.8, 1.8, 2.2), at(BX, 0.9, 0), c, M.WoodPlanks)
		for i = -1, 1 do
			add(v(0.8, 0.6, 0.6), at(BX, 2, i * 0.65) * UPRIGHT, CREAM, M.Sand, CYL)
		end
	end,
	gyro = function(add, _, c)
		add(v(0.5, 2.6, 2.6), at(BX, 1.3, 0), c, M.Metal, CYL)
		add(v(1.4, 1.2, 1.2), at(BX, 1.3, 0), INK, M.Metal, CYL)
		add(v(0.4, 2.8, 2.8), at(BX, 1.3, 0) * ALONG_Z, BRASS, M.Metal, CYL).Transparency = 0.25
	end,
	battery = function(add, _, c)
		add(v(2.2, 1.7, 1.7), at(BX, 1.1, 0) * UPRIGHT, c, M.Glass, CYL).Transparency = 0.3
		add(v(1.4, 0.7, 0.7), at(BX, 1, 0) * UPRIGHT, Color3.fromRGB(96, 156, 62), M.SmoothPlastic, CYL)
		add(v(0.4, 1.8, 1.8), at(BX, 2.3, 0) * UPRIGHT, BRASS, M.Metal, CYL)
		add(v(0.5, 0.5, 0.5), at(BX, 2.8, 0), TAIL, M.Neon, BALL)
	end,
}

-- where the rider sits on this frame, from the chassis centre
function KartModel.seat(loadout: { [string]: string }): Vector3
	return LAYOUT[KartParts.sanitize(loadout).frame].seat
end

function KartModel.Build(model: Model, root: BasePart, look: Look, welded: boolean): { BasePart }
	local ctx: Ctx = { model = model, root = root, welded = welded, paint = look.paint, painted = {}, shift = CFrame.new() }
	local add, paint, mover = adder(ctx)
	local lo = KartParts.sanitize(look.loadout)
	local layout = LAYOUT[lo.frame]
	local function colorOf(slot: string): Color3
		return KartParts.byId[lo[slot]].color
	end
	local function mount(where: Vector3, builders: { [string]: Builder }, slot: string)
		ctx.shift = CFrame.new(where)
		builders[lo[slot]](add, paint, colorOf(slot), mover)
		ctx.shift = CFrame.new()
	end

	root.Transparency = 1 -- the physics box; the frame is what you see
	mount(Vector3.zero, frames, "frame")
	mount(layout.engine, engines, "engine")
	mount(layout.nose, noses, "nose")
	mount(layout.wing, wings, "wing")
	mount(layout.block, blocks, "block")
	buildWheels(add, mover, lo.wheels, colorOf("wheels"), layout)
	local tray = layout.block + v(BX, -0.2, 0)
	add(v(math.abs(tray.X) + 0.8, 0.3, 2.6), at(tray.X / 2 - 0.4, tray.Y, tray.Z), WOOD, M.WoodPlanks) -- carries the block

	-- cockpit, placed from the seat
	ctx.shift = CFrame.new(layout.seat)
	add(v(2.8, 2.6, 0.6), at(0, 1.4, 1.4) * rot(8, 0, 0), INK, M.Fabric)
	local tilt = rot(-35, 0, 0)
	add(v(0.3, 0.3, 1.8), at(0, 0.8, -2.5) * tilt, BRASS, M.Metal)
	add(v(0.3, 1.9, 1.9), at(0, 1.3, -1.8) * tilt * ALONG_Z, WOOD, M.Wood, CYL)
	if look.driver then
		add(v(2.4, 2.3, 1.7), at(0, 1.8, 0.2), INK, M.Fabric, "Egg")
		add(v(2.1, 2.2, 2.1), at(0, 3.7, 0.1), Color3.fromRGB(226, 176, 138), M.SmoothPlastic, "Egg")
		paint(v(2.4, 1.7, 2.4), at(0, 4.3, 0.2), INK, M.Fabric, "Egg") -- leather cap
		for _, s in { -1, 1 } do
			add(v(0.35, 0.95, 0.95), at(s * 0.52, 3.85, -0.9) * ALONG_Z, BRASS, M.Metal, CYL)
			add(v(0.4, 0.65, 0.65), at(s * 0.52, 3.85, -0.95) * ALONG_Z, Color3.fromRGB(150, 220, 230), M.Glass, CYL)
			add(v(0.6, 0.6, 2.4), at(s * 1.1, 1.8, -1) * rot(10, s * 14, 0), INK, M.Fabric)
		end
		local scarf = add(v(0.7, 0.25, 2.6), at(0.7, 2.8, 1.8) * rot(-14, 10, 0), CREAM, M.Fabric)
		scarf.Name = "Scarf"
	end
	ctx.shift = CFrame.new()

	for _, s in { -1, 1 } do
		local lamp = layout.lamps
		if lamp then
			add(v(1.1, 1.1, 1.1), at(s * lamp.X, lamp.Y, lamp.Z), GLOW, M.Neon, BALL)
			add(v(1.4, 1.4, 0.9), at(s * lamp.X, lamp.Y, lamp.Z + 0.35), BRASS, M.Metal, "Egg")
		end
		add(v(0.7, 0.6, 0.3), at(s * layout.tail.X, layout.tail.Y, layout.tail.Z), TAIL, M.Neon)
	end

	return ctx.painted
end

return KartModel
