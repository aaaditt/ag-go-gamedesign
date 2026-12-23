--!strict
-- Building blocks shared by every world's props (Props*.lua).

export type PropFn = (Folder, Vector3, Random) -> ()
-- `at` stands level at the edge of the road, facing along the course; +X points away from it
export type TracksideFn = (Folder, CFrame, Random) -> ()
export type World = { prop: PropFn, landmark: PropFn, trackside: TracksideFn? }

local function decor(folder: Folder, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.Parent = folder
	return p
end

local function tint(rng: Random, base: Color3, amount: number): Color3
	local k = 1 + rng:NextNumber(-amount, amount)
	return Color3.new(math.clamp(base.R * k, 0, 1), math.clamp(base.G * k, 0, 1), math.clamp(base.B * k, 0, 1))
end

local BALL = Enum.PartType.Ball
local CYL = Enum.PartType.Cylinder
local UP = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder upright

local function pillar(folder: Folder, at: Vector3, height: number, width: number, color: Color3, material: Enum.Material): Part
	return decor(folder, Vector3.new(height, width, width), CFrame.new(at + Vector3.new(0, height / 2, 0)) * UP, color, material, CYL)
end

local CollectionService = game:GetService("CollectionService")
local WEDGE = Enum.PartType.Wedge

-- Ball parts are always true spheres; a sphere mesh stretches to any size instead
local function ellipsoid(folder: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = decor(folder :: any, size, cf, color, material)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- a pitched roof: `cf` is the middle of its underside, the ridge runs along X
local function gable(folder: Folder, cf: CFrame, length: number, span: number, height: number, color: Color3, material: Enum.Material)
	local half = Vector3.new(length, height, span / 2)
	decor(folder, half, cf * CFrame.new(0, height / 2, -span / 4), color, material, WEDGE)
	decor(folder, half, cf * CFrame.Angles(0, math.pi, 0) * CFrame.new(0, height / 2, -span / 4), color, material, WEDGE)
end

-- Gathers parts into a model every client turns by itself (Spinners.client.lua) around
-- the hub's own `axis`
local function spinner(folder: Folder, hub: BasePart, parts: { BasePart }, axis: Vector3, speed: number): Model
	local rotor = Instance.new("Model")
	rotor.Name = "Rotor"
	hub.Parent = rotor
	for _, p in parts do
		p.Parent = rotor
	end
	rotor.PrimaryPart = hub
	rotor:SetAttribute("SpinAxis", axis)
	rotor:SetAttribute("SpinSpeed", speed)
	rotor.Parent = folder
	CollectionService:AddTag(rotor, "Spinner")
	return rotor
end

-- slow chimney smoke from the top of a standing cylinder (its +X is up)
local function smoke(from: BasePart, color: Color3, size: number)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 2
	e.Lifetime = NumberRange.new(5, 8)
	e.Speed = NumberRange.new(7, 12)
	e.Size = NumberSequence.new(size, size * 3.4)
	e.Transparency = NumberSequence.new(0.5, 1)
	e.Color = ColorSequence.new(color)
	e.EmissionDirection = Enum.NormalId.Right
	e.Parent = from
end

-- one trackside hook out of several kinds, never the same kind twice in a row
local function deck(kinds: { TracksideFn }): TracksideFn
	local last = 0
	return function(folder, at, rng)
		local pick = rng:NextInteger(1, #kinds - 1)
		if pick >= last then
			pick += 1
		end
		last = pick
		kinds[pick](folder, at, rng)
	end
end

return {
	decor = decor,
	tint = tint,
	pillar = pillar,
	BALL = BALL,
	CYL = CYL,
	UP = UP,
	WEDGE = WEDGE,
	ellipsoid = ellipsoid,
	gable = gable,
	spinner = spinner,
	smoke = smoke,
	deck = deck,
}
