--!strict
-- The rig's LOOK, built from its loadout. One builder shared by player karts
-- (welded to the physics chassis), bots (anchored, moved by PivotTo) and the
-- workshop preview (inside a ViewportFrame). Every part here is decor: no
-- collisions, no ray hits, no touch events. The chassis alone does physics.
--
-- The rig faces -Z. Origin = centre of the 6x2x9 chassis; road is at y = -3.5.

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

type Ctx = { model: Model, root: BasePart, welded: boolean, paint: Color3, painted: { BasePart } }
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

local function adder(ctx: Ctx): (AddFn, AddFn)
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
		p.CFrame = ctx.root.CFrame * offset
		p.Anchored = not ctx.welded
		p.Massless = ctx.welded
		p.Parent = ctx.model
		if ctx.welded then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = ctx.root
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
	return add, paint
end

type Builder = (add: AddFn, paint: AddFn, color: Color3) -> ()

-- ============ FRAME ============
local frames: { [string]: Builder } = {
	crate = function(add, paint)
		paint(v(5.4, 0.5, 8), at(0, 0.9, 0), INK, M.WoodPlanks)
		for _, s in { -1, 1 } do
			for row = 0, 1 do
				paint(v(0.45, 0.85, 8), at(s * 2.7, 1.6 + row * 1, 0), INK, M.WoodPlanks)
			end
			for _, z in { -3.8, 0, 3.8 } do
				add(v(0.6, 2.4, 0.6), at(s * 2.8, 2, z), WOOD, M.Wood)
			end
		end
		paint(v(5.4, 1.9, 0.45), at(0, 2, -3.9), INK, M.WoodPlanks)
		add(v(2.6, 1.1, 0.12), at(0, 2.05, -4.18), CREAM)
	end,
	bathtub = function(add, paint)
		paint(v(6.2, 3.4, 9.6), at(0, 1.4, 0), INK, M.SmoothPlastic, "Egg")
		add(v(5.8, 0.5, 8.2), at(0, 2.35, 0), CREAM, M.Marble)
		for _, s in { -1, 1 } do
			add(v(8.4, 0.6, 0.6), at(s * 2.9, 2.6, 0) * ALONG_Z, CREAM, M.Marble, CYL)
		end
		add(v(2, 0.35, 0.35), at(0, 3.4, -3.9) * UPRIGHT, BRASS, M.Metal, CYL) -- tap
		add(v(1.2, 0.35, 0.35), at(0, 4.2, -3.4) * ALONG_Z, BRASS, M.Metal, CYL)
	end,
	canoe = function(add, paint)
		paint(v(4.6, 2.6, 12.6), at(0, 1.2, -0.2), INK, M.Wood, "Egg")
		add(v(3.6, 0.5, 8), at(0, 2.3, 0), WOOD, M.WoodPlanks)
		for _, z in { -5.9, 5.5 } do
			paint(v(0.6, 2.4, 1.2), at(0, 2.3, z) * rot(z < 0 and -20 or 20, 0, 0), INK, M.Wood)
		end
		for _, s in { -1, 1 } do
			add(v(8.6, 0.35, 0.35), at(s * 2.15, 2.2, 0) * ALONG_Z, CREAM, M.Wood, CYL)
		end
	end,
	needle = function(add, paint)
		paint(v(4.2, 2.6, 13.6), at(0, 1.5, -0.8), INK, M.SmoothPlastic, "Egg")
		add(v(0.9, 0.12, 8), at(0, 2.76, -0.4), CREAM)
		for _, s in { -1, 1 } do
			paint(v(1.5, 0.35, 5), at(s * 2.5, 0.9, 0.6), INK)
			add(v(0.2, 0.8, 5), at(s * 3.2, 1, 0.6), CREAM)
		end
	end,
	beetle = function(add, paint)
		paint(v(6.6, 3.2, 8.8), at(0, 1.4, 0.4), INK, M.SmoothPlastic, "Egg")
		paint(v(5, 2.2, 4), at(0, 1.2, -3.8), INK, M.SmoothPlastic, "Egg")
		add(v(0.16, 0.2, 5), at(0, 2.95, 2.2) * rot(10, 0, 0), INK)
		for _, s in { -1, 1 } do
			for _, z in { 0.4, 2.6 } do
				add(v(1, 0.3, 1), at(s * 2.1, 2.45, z), CREAM, M.SmoothPlastic, "Egg")
			end
		end
	end,
}

-- ============ ENGINE (sits behind the seat) ============
local engines: { [string]: Builder } = {
	windup = function(add, _, c)
		add(v(2.6, 2.2, 2.2), at(0, 2.5, 3.9), c, M.Metal, CYL)
		for i = -1, 1 do
			add(v(0.25, 2.5, 2.5), at(i * 0.8, 2.5, 3.9), INK, M.Metal, CYL)
		end
		add(v(1.8, 0.35, 0.35), at(0, 2.5, 5.7) * ALONG_Z, STEEL, M.Metal, CYL)
		for _, s in { -1, 1 } do
			add(v(1.3, 1.5, 0.35), at(s * 0.75, 2.5, 6.6), BRASS, M.Metal, "Egg") -- key
		end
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
	turbine = function(add, _, c)
		add(v(4.2, 2.9, 2.9), at(0, 2.9, 4.4) * ALONG_Z, c, M.Glass, CYL).Transparency = 0.45
		add(v(4, 0.7, 0.7), at(0, 2.9, 4.4) * ALONG_Z, BRASS, M.Metal, CYL)
		for i = 0, 3 do
			add(v(0.4, 2.5, 0.3), at(0, 2.9, 3 + i * 0.9) * rot(0, 0, i * 38), STEEL, M.Metal)
		end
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
local function buildWheels(add: AddFn, id: string, c: Color3)
	local spec = WHEEL[id] or WHEEL.spools
	for _, s in { -1, 1 } do
		for _, z in { -3.3, 3.2 } do
			local r = z < 0 and spec.r * 0.92 or spec.r
			local hub = at(s * (3.4 + spec.w / 2), -3.5 + r, z)
			add(v(0.9, 0.5, 0.5), at(s * 3.1, -3.5 + r, z), INK, M.Metal, CYL)
			if id == "spools" then
				add(v(spec.w * 0.7, r * 1.3, r * 1.3), hub, INK, M.Fabric, CYL)
				for _, e in { -1, 1 } do
					add(v(0.3, r * 2, r * 2), hub * at(e * spec.w * 0.45, 0, 0), c, M.Wood, CYL)
				end
			elseif id == "tractor" then
				add(v(spec.w, r * 1.8, r * 1.8), hub, INK, M.SmoothPlastic, CYL)
				for k = 0, 4 do
					add(v(spec.w + 0.1, r * 2, 0.55), hub * rot(k * 36, 0, 0), INK)
				end
				add(v(spec.w + 0.2, r * 0.95, r * 0.95), hub, c, M.Metal, CYL)
			elseif id == "wire" then
				add(v(spec.w, r * 2, r * 2), hub, INK, M.SmoothPlastic, CYL)
				add(v(spec.w + 0.1, r * 1.65, r * 1.65), hub, CREAM, M.SmoothPlastic, CYL)
				for k = 0, 3 do
					add(v(spec.w + 0.25, r * 1.65, 0.16), hub * rot(k * 45, 0, 0), c, M.Metal)
				end
			elseif id == "casters" then
				add(v(spec.w, r * 2, r * 2), hub, INK, M.SmoothPlastic, CYL)
				add(v(spec.w + 0.7, 0.4, r * 1.3), hub * at(0, r + 0.2, 0), c, M.Metal)
				add(v(0.25, r + 0.4, r * 0.8), hub * at(s * (spec.w / 2 + 0.25), r * 0.4, 0), c, M.Metal)
			else
				add(v(spec.w, r * 2, r * 2), hub, INK, M.SmoothPlastic, CYL)
				add(v(spec.w + 0.06, r * 1.35, r * 1.35), hub, c, M.SmoothPlastic, CYL)
			end
			add(v(spec.w + 0.5, r * 0.4, r * 0.4), hub, BRASS, M.Metal, CYL)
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

function KartModel.Build(model: Model, root: BasePart, look: Look, welded: boolean): { BasePart }
	local ctx: Ctx = { model = model, root = root, welded = welded, paint = look.paint, painted = {} }
	local add, paint = adder(ctx)
	local lo = KartParts.sanitize(look.loadout)
	local function colorOf(slot: string): Color3
		return KartParts.byId[lo[slot]].color
	end

	-- the physics box reads as a dark floor pan; running boards + axles
	root.Color = INK
	root.Material = M.Metal
	for _, s in { -1, 1 } do
		add(v(1.7, 0.3, 4), at(s * 3.8, -0.3, 0), WOOD, M.WoodPlanks)
	end
	add(v(1.5, 1.2, 2), at(3.9, 0.5, 0), STEEL, M.Metal) -- toolbox
	add(v(0.3, 0.3, 1.1), at(3.9, 1.3, 0), INK, M.Metal)

	frames[lo.frame](add, paint, colorOf("frame"))
	engines[lo.engine](add, paint, colorOf("engine"))
	buildWheels(add, lo.wheels, colorOf("wheels"))
	noses[lo.nose](add, paint, colorOf("nose"))
	wings[lo.wing](add, paint, colorOf("wing"))
	blocks[lo.block](add, paint, colorOf("block"))

	-- cockpit: seat back, wheel, lamps
	add(v(3, 2.4, 0.6), at(0, 3.4, 2.1) * rot(8, 0, 0), INK, M.Fabric)
	local tilt = rot(-35, 0, 0)
	add(v(0.3, 0.3, 1.8), at(0, 2.9, -1.7) * tilt, BRASS, M.Metal)
	add(v(0.3, 1.9, 1.9), at(0, 3.4, -1) * tilt * ALONG_Z, WOOD, M.Wood, CYL)
	for _, s in { -1, 1 } do
		add(v(1, 1, 1), at(s * 2.6, 1.9, -4.5), GLOW, M.Neon, BALL)
		add(v(0.7, 0.6, 0.3), at(s * 2.4, 1.3, 4.9), TAIL, M.Neon)
	end

	if look.driver then
		add(v(2.4, 2.3, 1.7), at(0, 3.9, 1), INK, M.Fabric, "Egg")
		add(v(2.1, 2.2, 2.1), at(0, 5.8, 0.9), Color3.fromRGB(226, 176, 138), M.SmoothPlastic, "Egg")
		paint(v(2.4, 1.7, 2.4), at(0, 6.4, 1), INK, M.Fabric, "Egg") -- leather cap
		for _, s in { -1, 1 } do
			add(v(0.35, 0.95, 0.95), at(s * 0.52, 5.95, -0.1) * ALONG_Z, BRASS, M.Metal, CYL)
			add(v(0.4, 0.65, 0.65), at(s * 0.52, 5.95, -0.15) * ALONG_Z, Color3.fromRGB(150, 220, 230), M.Glass, CYL)
			add(v(0.6, 0.6, 2.4), at(s * 1.1, 3.9, -0.2) * rot(10, s * 14, 0), INK, M.Fabric)
		end
		local scarf = add(v(0.7, 0.25, 2.6), at(0.7, 4.9, 2.6) * rot(-14, 10, 0), CREAM, M.Fabric)
		scarf.Name = "Scarf"
	end

	return ctx.painted
end

return KartModel
