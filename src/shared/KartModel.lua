--!strict
-- docs/15 P15: the kart's LOOK, built from its garage loadout. One builder shared
-- by the player's kart (parts welded to the physics chassis) and the AI bots
-- (anchored, carried along by Model:PivotTo). Every part here is decor — no
-- collisions, no ray hits, no touch events — so the chassis alone does physics.
--
-- Orientation: the kart faces -Z; the origin is the centre of the 6×2×9 chassis,
-- whose belly rides ~2.5 studs above the road. 100% original design (docs/07 §4).

local KartParts = require(script.Parent:WaitForChild("KartParts"))

export type Look = {
	chassis: string, -- crate | tub | log | aero
	wheels: string, -- wood | rubber | monster
	front: string, -- none_f | ram | beak
	rear: string, -- none_r | spoiler | rockets
	bodyColor: Color3?, -- overrides the chassis part colour (bots)
	driver: boolean?, -- add a helmeted driver (bots; players sit in the seat)
}

local KartModel = {}

local BLACK = Color3.fromRGB(28, 28, 32)
local DARK = Color3.fromRGB(52, 52, 58)
local METAL = Color3.fromRGB(158, 160, 166)
local WHITE = Color3.fromRGB(245, 245, 240)
local LIGHT = Color3.fromRGB(255, 246, 205)
local TAIL = Color3.fromRGB(225, 40, 40)
local FLAME = Color3.fromRGB(255, 150, 40)
local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0) -- cylinders run along X; this lays one along Z
local SMOOTH = Enum.Material.SmoothPlastic
local METAL_MAT = Enum.Material.Metal

type Ctx = { model: Model, root: BasePart, welded: boolean }

local function add(
	ctx: Ctx,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	className: string?
): BasePart
	local p = Instance.new(className or "Part") :: BasePart
	if shape then
		(p :: any).Shape = shape
	end
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CFrame = ctx.root.CFrame * offset
	p.Anchored = not ctx.welded
	p.Parent = ctx.model
	if ctx.welded then
		p.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = ctx.root
		weld.Part1 = p
		weld.Parent = ctx.root
	end
	return p
end

local function colorOf(partId: string, fallback: Color3): Color3
	local def = KartParts.byId[partId]
	return if def then def.color else fallback
end

-- Builds the look into `model` around `root` (the chassis). Returns the painted
-- body parts so callers can tint them (e.g. a frozen bot turns icy blue).
function KartModel.Build(model: Model, root: BasePart, look: Look, welded: boolean): { BasePart }
	local ctx: Ctx = { model = model, root = root, welded = welded }
	local paint: { BasePart } = {}
	local body = look.bodyColor or colorOf(look.chassis, Color3.fromRGB(220, 60, 60))
	local wheelColor = colorOf(look.wheels, METAL)
	local frontColor = if look.front == "none_f" then Color3.fromRGB(255, 196, 50) else colorOf(look.front, Color3.fromRGB(255, 196, 50))
	local rearColor = colorOf(look.rear, DARK)
	local bodyMat = if look.chassis == "crate"
		then Enum.Material.WoodPlanks
		elseif look.chassis == "log" then Enum.Material.Wood
		else SMOOTH

	local function painted(p: BasePart)
		table.insert(paint, p)
	end

	root.Color = DARK -- the physics chassis reads as the floor pan

	-- ===== body: tub, side pods with trim, racing stripe, nose =====
	painted(add(ctx, Vector3.new(5.2, 1.6, 6.6), CFrame.new(0, 1.3, 0.3), body, bodyMat))
	for _, s in { -1, 1 } do
		painted(add(ctx, Vector3.new(1.3, 1.5, 5.2), CFrame.new(s * 3.15, 0.55, 0.4), body, bodyMat))
		add(ctx, Vector3.new(1.36, 0.3, 5.26), CFrame.new(s * 3.15, 1.15, 0.4), WHITE, SMOOTH)
		add(ctx, Vector3.new(1.0, 0.6, 0.25), CFrame.new(s * 3.15, 0.7, 3.05), TAIL, Enum.Material.Neon) -- tail light
	end
	add(ctx, Vector3.new(1.1, 0.06, 6.7), CFrame.new(0, 2.13, 0.3), WHITE, SMOOTH)
	painted(add(ctx, Vector3.new(4.6, 1.6, 3.2), CFrame.new(0, 1.3, -4.6), body, bodyMat, nil, "WedgePart"))

	-- ===== front: bumper, wing, headlights, loadout attachment =====
	add(ctx, Vector3.new(6.6, 0.9, 0.9), CFrame.new(0, -0.1, -6.25), BLACK, SMOOTH, CYL)
	add(ctx, Vector3.new(7.0, 0.3, 1.6), CFrame.new(0, -0.55, -5.9), frontColor, SMOOTH)
	for _, s in { -1, 1 } do
		add(ctx, Vector3.new(1.0, 1.0, 1.0), CFrame.new(s * 2.7, 0.55, -5.75), LIGHT, Enum.Material.Neon, BALL)
	end
	if look.front == "beak" then
		add(ctx, Vector3.new(3.0, 1.2, 3.0), CFrame.new(0, 0.95, -7.65), frontColor, SMOOTH, nil, "WedgePart")
	elseif look.front == "ram" then
		add(ctx, Vector3.new(7.4, 1.7, 1.1), CFrame.new(0, 0.3, -6.95), frontColor, Enum.Material.WoodPlanks)
		for _, s in { -1, 1 } do
			add(ctx, Vector3.new(0.5, 0.5, 0.3), CFrame.new(s * 2.8, 0.3, -7.55), METAL, METAL_MAT)
		end
	end

	-- ===== cockpit: seat back, headrest, steering column + wheel =====
	add(ctx, Vector3.new(3.2, 2.6, 0.7), CFrame.new(0, 2.6, 2.4), DARK, Enum.Material.Fabric)
	add(ctx, Vector3.new(2.2, 0.8, 0.6), CFrame.new(0, 4.1, 2.45), DARK, Enum.Material.Fabric)
	local tilt = CFrame.Angles(math.rad(-35), 0, 0)
	add(ctx, Vector3.new(0.35, 0.35, 1.6), CFrame.new(0, 2.3, -1.1) * tilt, METAL, METAL_MAT)
	add(ctx, Vector3.new(0.3, 1.8, 1.8), CFrame.new(0, 2.75, -0.5) * tilt * ALONG_Z, BLACK, SMOOTH, CYL)

	-- ===== engine bay + exhausts =====
	add(ctx, Vector3.new(3.4, 1.7, 2.2), CFrame.new(0, 1.5, 3.9), METAL, METAL_MAT)
	add(ctx, Vector3.new(2.6, 0.4, 1.8), CFrame.new(0, 2.5, 3.9), DARK, METAL_MAT)
	for _, s in { -1, 1 } do
		add(ctx, Vector3.new(2.4, 0.7, 0.7), CFrame.new(s * 1.1, 1.1, 5.4) * ALONG_Z, METAL, METAL_MAT, CYL)
		add(ctx, Vector3.new(0.5, 0.5, 0.5), CFrame.new(s * 1.1, 1.1, 6.6), BLACK, SMOOTH, BALL)
	end

	-- ===== rear: spoiler / bottle rockets / roll hoop =====
	if look.rear == "spoiler" then
		for _, s in { -1, 1 } do
			add(ctx, Vector3.new(0.3, 2.2, 0.5), CFrame.new(s * 2.0, 2.9, 4.9), rearColor, METAL_MAT)
			add(ctx, Vector3.new(0.25, 1.2, 1.9), CFrame.new(s * 3.3, 3.8, 5.0), rearColor, SMOOTH)
		end
		add(ctx, Vector3.new(6.6, 0.35, 1.8), CFrame.new(0, 4.0, 5.0) * CFrame.Angles(math.rad(8), 0, 0), rearColor, SMOOTH)
	elseif look.rear == "rockets" then
		for _, s in { -1, 1 } do
			add(ctx, Vector3.new(3.2, 1.1, 1.1), CFrame.new(s * 1.9, 3.0, 5.0) * ALONG_Z, rearColor, SMOOTH, CYL)
			add(ctx, Vector3.new(1.1, 1.1, 1.1), CFrame.new(s * 1.9, 3.0, 3.4), WHITE, SMOOTH, BALL)
			add(ctx, Vector3.new(0.9, 0.9, 0.9), CFrame.new(s * 1.9, 3.0, 6.7), FLAME, Enum.Material.Neon, BALL)
		end
	else
		add(ctx, Vector3.new(3.4, 0.4, 0.4), CFrame.new(0, 3.9, 3.0), METAL, METAL_MAT)
		for _, s in { -1, 1 } do
			add(ctx, Vector3.new(0.4, 1.8, 0.4), CFrame.new(s * 1.5, 3.0, 3.0), METAL, METAL_MAT)
		end
	end

	-- ===== wheels: tyre, coloured hub, cap; fenders over the fronts =====
	local tyreR = if look.wheels == "monster" then 2.3 elseif look.wheels == "wood" then 1.7 else 1.8
	local tyreW = if look.wheels == "monster" then 2.2 else 1.6
	local tyreColor = if look.wheels == "wood" then wheelColor else BLACK
	local tyreMat = if look.wheels == "wood" then Enum.Material.Wood else SMOOTH
	local wheelX = if look.wheels == "monster" then 4.4 else 4.1
	for _, s in { -1, 1 } do
		for _, z in { -3.3, 3.2 } do
			local r = if z < 0 then tyreR * 0.9 else tyreR
			local at = CFrame.new(s * wheelX, -3.0 + r, z)
			add(ctx, Vector3.new(tyreW, r * 2, r * 2), at, tyreColor, tyreMat, CYL)
			add(ctx, Vector3.new(tyreW + 0.15, r * 1.1, r * 1.1), at, wheelColor, METAL_MAT, CYL)
			add(ctx, Vector3.new(tyreW + 0.3, r * 0.35, r * 0.35), at, METAL, METAL_MAT, CYL)
			if z < 0 then
				painted(add(ctx, Vector3.new(tyreW + 0.4, 0.35, r * 1.9), CFrame.new(s * wheelX, -3.0 + 2 * r + 0.35, z), body, bodyMat))
			end
		end
	end

	-- ===== driver (bots): helmeted racer with a visor, sitting in the cockpit =====
	if look.driver then
		add(ctx, Vector3.new(2.6, 2.4, 2.2), CFrame.new(0, 3.0, 1.2), DARK, Enum.Material.Fabric) -- torso
		local helmet = add(ctx, Vector3.new(2.5, 2.5, 2.5), CFrame.new(0, 5.0, 1.1), body, SMOOTH, BALL)
		painted(helmet)
		add(ctx, Vector3.new(2.0, 0.7, 0.4), CFrame.new(0, 5.1, -0.05), BLACK, Enum.Material.Glass) -- visor
		add(ctx, Vector3.new(0.5, 2.4, 0.5), CFrame.new(0, 5.2, 1.1) * CFrame.Angles(0, 0, math.rad(90)), WHITE, SMOOTH) -- helmet stripe
	end

	return paint
end

return KartModel
