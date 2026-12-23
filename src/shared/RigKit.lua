--!strict
-- The tools rigs and drivers are made with: one `add` for every piece, plus MOVERS,
-- the small groups RigMotion turns, leans and flaps on each player's own machine.
-- A mover started inside another rides on it (body > driver > scarf).
--
-- Everything is decor: no collisions, no ray hits, no touch events.

local CollectionService = game:GetService("CollectionService")

local M = Enum.Material

export type Shape = Enum.PartType | string | nil -- or "Wedge", "Egg" (a ball that stretches)
export type AddFn = (size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, shape: Shape) -> BasePart
export type FineFn = (size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, shape: Shape) -> ()
export type BarFn = (a: Vector3, b: Vector3, thick: number, color: Color3, material: Enum.Material?) -> ()
export type Kit = {
	add: AddFn,
	fine: FineFn, -- the same, but left out of the light version
	bar: BarFn, -- a round bar between two points
	fineBar: BarFn,
	-- pieces added inside `build` sit relative to `pivot`; `hub` is a real piece to dress up
	mover: (kind: string, pivot: CFrame, build: (hub: Part) -> (), radius: number?, front: boolean?) -> (),
	mount: (where: Vector3, level: number, build: () -> ()) -> (),
	puff: (at: Vector3, style: string) -> (), -- where the exhaust comes out
	number: (size: number, at: CFrame, side: number) -> (), -- a race roundel facing left or right
	hot: (color: Color3, material: Enum.Material) -> (Color3, Enum.Material), -- glows at level 5
	lite: boolean,
	level: number,
	trim: Color3, -- iron, steel, brass, then gold as the part levels up
	P: Color3, -- paint, and its darker and lighter tones
	D: Color3,
	L: Color3,
	painted: { BasePart },
}

local RigKit = {}

local ALONG_Z = CFrame.Angles(0, math.rad(90), 0) -- cylinders run along X
RigKit.ALONG_Z = ALONG_Z
RigKit.UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
RigKit.INK = Color3.fromRGB(38, 44, 60)
RigKit.STEEL = Color3.fromRGB(164, 168, 178)
RigKit.BRASS = Color3.fromRGB(222, 170, 72)
RigKit.CREAM = Color3.fromRGB(250, 238, 212)
RigKit.WOOD = Color3.fromRGB(162, 116, 70)
RigKit.LEATHER = Color3.fromRGB(122, 74, 46)
RigKit.GLOW = Color3.fromRGB(255, 238, 190)
RigKit.EMBER = Color3.fromRGB(255, 160, 66)
RigKit.TAIL = Color3.fromRGB(255, 82, 62)

local TRIM = {
	Color3.fromRGB(112, 106, 104),
	Color3.fromRGB(180, 186, 196),
	RigKit.BRASS,
	Color3.fromRGB(246, 194, 74),
	Color3.fromRGB(255, 204, 84),
}

function RigKit.v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end
function RigKit.at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end
function RigKit.rot(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

function RigKit.new(model: Model, root: BasePart, welded: boolean, paint: Color3, lite: boolean, number: number): Kit
	-- where the next piece goes: inside which mover, and how far that part of the rig is shifted
	local group: Instance = model
	local hub: BasePart = root
	local on: string? = nil
	local base, shift = CFrame.new(), CFrame.new()

	local h, s, val = paint:ToHSV()
	local kit = {} :: Kit
	kit.lite = lite
	kit.level = 1
	kit.trim = TRIM[1]
	kit.painted = {}
	kit.P = paint
	kit.D = Color3.fromHSV(h, math.min(s * 1.12, 1), val * 0.6)
	kit.L = paint:Lerp(RigKit.CREAM, 0.5)

	local function finish(p: BasePart, size: Vector3)
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = size
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.CastShadow = not lite and math.max(size.X, size.Y, size.Z) > 2.4
		p.Anchored = not welded
		p.Massless = welded
	end

	function kit.add(size, offset, color, material, shape)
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
		finish(p, size)
		p.Color = color
		p.Material = material or M.SmoothPlastic
		p.CFrame = root.CFrame * base * shift * offset
		p.Parent = group
		if welded then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hub
			weld.Part1 = p
			weld.Parent = p
		end
		if color == paint then
			table.insert(kit.painted, p)
		end
		return p
	end
	function kit.fine(size, offset, color, material, shape)
		if not lite then
			kit.add(size, offset, color, material, shape)
		end
	end
	function kit.bar(a, b, thick, color, material)
		kit.add(Vector3.new((b - a).Magnitude + thick * 0.4, thick, thick), CFrame.lookAt(a:Lerp(b, 0.5), b) * ALONG_Z, color, material or M.Metal, Enum.PartType.Cylinder)
	end
	function kit.fineBar(a, b, thick, color, material)
		if not lite then
			kit.bar(a, b, thick, color, material)
		end
	end

	function kit.mover(kind, pivot, build, radius, front)
		local rest = shift * pivot
		local g = Instance.new("Model")
		g.Name = "Mover"
		local part = Instance.new("Part")
		part.Name = "Hub"
		finish(part, Vector3.one * 0.2)
		part.CFrame = root.CFrame * base * rest
		part.Parent = g
		g.PrimaryPart = part
		if welded then
			local weld = Instance.new("Weld") -- a plain Weld: its C0 can be turned
			weld.Name = "MoverWeld"
			weld.Part0, weld.Part1, weld.C0 = hub, part, rest
			weld.Parent = part
		end
		g:SetAttribute("Kind", kind)
		g:SetAttribute("Rest", rest)
		g:SetAttribute("Radius", radius or 1)
		g:SetAttribute("Front", front == true)
		g:SetAttribute("On", on)

		local group0, hub0, on0, base0, shift0 = group, hub, on, base, shift
		group, hub, on, base, shift = g, part, kind, base * rest, CFrame.new()
		build(part)
		group, hub, on, base, shift = group0, hub0, on0, base0, shift0
		g.Parent = model -- side by side, so moving one never drags another
		CollectionService:AddTag(g, "RigMover")
	end

	function kit.mount(where, level, build)
		local before = shift
		shift = before * CFrame.new(where)
		kit.level = math.clamp(math.floor(level), 1, #TRIM)
		kit.trim = TRIM[kit.level]
		build()
		shift = before
	end

	function kit.puff(where, style)
		local a = Instance.new("Attachment")
		a.Name = "Puff"
		a:SetAttribute("Style", style)
		a.Parent = hub
		a.WorldCFrame = root.CFrame * base * shift * CFrame.new(where)
	end

	function kit.number(size, where, side)
		if lite then
			return
		end
		local disc = kit.add(Vector3.new(0.15, size, size), where, RigKit.CREAM, M.SmoothPlastic, Enum.PartType.Cylinder)
		local gui = Instance.new("SurfaceGui")
		gui.Face = side > 0 and Enum.NormalId.Right or Enum.NormalId.Left
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 1
		gui.MaxDistance = 120
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
		text.TextScaled = true
		text.TextColor3 = RigKit.INK
		text.Text = tostring(number)
		text.Parent = gui
		gui.Parent = disc
	end

	function kit.hot(color, material)
		if kit.level >= 5 then
			return RigKit.EMBER, M.Neon
		end
		return color, material
	end

	return kit
end

return RigKit
