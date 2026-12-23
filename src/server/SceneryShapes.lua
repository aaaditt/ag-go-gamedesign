--!strict
-- Shapes shared by the glacier and the reef: crystals, bent lines, hanging lamps.
-- Everything is placed relative to a base CFrame, so one builder serves the roadside and the hills.

local Kit = require(script.Parent:WaitForChild("SceneryKit"))

local decor = Kit.decor
local WEDGE = Kit.WEDGE

local function glow(folder: Folder, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local p = decor(folder, size, cf, color, Enum.Material.Neon, shape)
	p.CastShadow = false
	return p
end

-- an upright cylinder; `foot` is relative to `base`
local function post(folder: Folder, base: CFrame, foot: Vector3, height: number, width: number, color: Color3, material: Enum.Material): Part
	return decor(folder, Vector3.new(height, width, width), base * CFrame.new(foot + Vector3.new(0, height / 2, 0)) * Kit.UP, color, material, Kit.CYL)
end

-- a round bar between two points relative to `base`
local function bar(folder: Folder, base: CFrame, from: Vector3, to: Vector3, width: number, color: Color3, material: Enum.Material): Part
	local a, b = base * from, base * to
	local dir = b - a
	-- lookAt needs an up that isn't the direction itself
	local up = math.abs(dir.Unit.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis
	local cf = CFrame.lookAt((a + b) / 2, b, up) * CFrame.Angles(0, math.rad(90), 0)
	return decor(folder, Vector3.new(dir.Magnitude + width * 0.5, width, width), cf, color, material, Kit.CYL)
end

-- a bent line through points relative to `base`, thinning from `thick` to `thin`
local function bend(folder: Folder, base: CFrame, points: { Vector3 }, thick: number, thin: number, color: Color3, material: Enum.Material)
	local n = #points - 1
	for i = 1, n do
		local width = thick + (thin - thick) * (i - 1) / math.max(n - 1, 1)
		bar(folder, base, points[i], points[i + 1], width, color, material).CastShadow = width > 1
	end
end

-- a glass column cut to an off-centre ridge, with a light sealed inside (4 parts, 3 without the light)
local function crystal(folder: Folder, base: CFrame, height: number, width: number, color: Color3, core: Color3?)
	local tip = math.min(height * 0.3, width * 2.4)
	local body = height - tip
	local function glass(size: Vector3, cf: CFrame, shape: Enum.PartType?)
		local p = decor(folder, size, base * cf, color, Enum.Material.Glass, shape)
		p.Transparency = 0.35
		p.CastShadow = false
	end
	glass(Vector3.new(width, body, width), CFrame.new(0, body / 2, 0))
	glass(Vector3.new(width, tip, width * 0.65), CFrame.new(0, body + tip / 2, -width * 0.175), WEDGE)
	glass(Vector3.new(width, tip, width * 0.35), CFrame.new(0, body + tip / 2, width * 0.325) * CFrame.Angles(0, math.pi, 0), WEDGE)
	if core then
		local top = body + tip * 0.45 -- as high as the core fits under the cut faces
		glow(folder, Vector3.new(width * 0.38, top - height * 0.03, width * 0.38), base * CFrame.new(0, top / 2 + height * 0.015, width * 0.1), core)
	end
end

-- a lamp hanging from `top` (2 parts); returns its glowing body
local function lamp(folder: Folder, top: CFrame, size: number, color: Color3, metal: Color3): Part
	decor(folder, Vector3.new(size * 0.35, size * 0.75, size * 0.75), top * CFrame.new(0, -size * 0.17, 0) * Kit.UP, metal, Enum.Material.Metal, Kit.CYL).CastShadow = false
	local body = Kit.ellipsoid(folder, Vector3.new(size, size * 1.25, size), top * CFrame.new(0, -size * 0.85, 0), color, Enum.Material.Neon)
	body.CastShadow = false
	return body
end

-- real light is dear: callers ask for it on about one lamp in ten
local function shine(part: Part, color: Color3, range: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = part
end

return {
	glow = glow,
	post = post,
	bar = bar,
	bend = bend,
	crystal = crystal,
	lamp = lamp,
	shine = shine,
}
