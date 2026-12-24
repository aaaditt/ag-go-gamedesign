--!strict
-- Shared by RoadArt and RoadArtGates: each world's palette, and a "pen" that draws
-- decoration into a course. Nothing the pen draws collides or answers rays.

local LodChunks = require(script.Parent:WaitForChild("LodChunks"))

export type Paint = { color: Color3, material: Enum.Material }
export type Style = {
	deck: Paint, -- boardwalk patches on the crests of rollers
	rail: Paint, -- the pale half of the rail stripes (the other half is the theme's rail colour)
	cap: Paint,
	post: Paint,
	lamps: boolean, -- posts carry a small light
	kerb: Color3,
	kerb2: Color3,
	edge: Paint, -- the painted band beside the rails
	surface: Enum.Material, -- the road either side of the lane; the lane itself is painted smooth
	lane: Color3, -- the broad lane up the middle of the road
	trim: Paint, -- bright painted ironwork: loop rims, pipe mouths, cannon hoops
	dash: Paint,
	dashShape: string, -- "bar" | "diamond" | "disc"
	frame: Paint, -- ironwork and timber: sign posts, gates, loop ribs
	board: Paint, -- what signs are painted on
	ink: Color3, -- and what they are painted with
	pier: Paint, -- masonry: gate towers and loop buttresses
	glow: Color3,
	flags: { Color3 },
}

-- one piece of road, as TrackGen laid it
export type Step = {
	mid: CFrame,
	length: number, -- without the overlap
	yaw: number, -- degrees turned over the step, > 0 is left
	pitch: number,
	kind: string, -- "road" | "ramp" | "loop"
	run: number, -- goes up after every gap; pieces of one run join up
	stripe: boolean,
	kerb: boolean,
	crest: boolean,
	spiral: boolean, -- stacked levels: nothing tall, nothing underneath
	roll: number, -- degrees the road leans over sideways
	half: number, -- half its width
	open: { boolean }, -- no rail on the left, on the right: another road joins
	fork: number?, -- the shortcut it belongs to
	curl: number, -- 1 / radius of its walls where it is a pipe, else 0
	arc: number, -- half its width along that curve
	cannon: {}?, -- fires rigs off its end
	road: Part,
	rails: { Part },
}

local M = Enum.Material
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local function paint(r: number, g: number, b: number, material: Enum.Material): Paint
	return { color = rgb(r, g, b), material = material }
end

local BRASS = paint(222, 170, 72, M.Metal)
local INK = paint(38, 44, 60, M.Metal)
local CREAM = rgb(244, 234, 208)

local STYLES: { [string]: Style } = {
	vale = {
		deck = paint(150, 108, 68, M.WoodPlanks),
		rail = paint(238, 226, 198, M.SmoothPlastic),
		cap = paint(136, 88, 52, M.SmoothPlastic),
		post = paint(104, 70, 44, M.Wood),
		lamps = false,
		kerb = rgb(206, 92, 66),
		kerb2 = CREAM,
		edge = paint(236, 222, 188, M.SmoothPlastic),
		surface = M.WoodPlanks,
		lane = rgb(112, 122, 168),
		trim = paint(232, 178, 76, M.SmoothPlastic),
		dash = paint(240, 226, 186, M.SmoothPlastic),
		dashShape = "bar",
		frame = paint(112, 76, 46, M.Wood),
		board = paint(32, 104, 100, M.WoodPlanks),
		ink = CREAM,
		pier = paint(178, 162, 138, M.Cobblestone),
		glow = rgb(255, 214, 130),
		flags = { rgb(38, 142, 136), rgb(206, 92, 66), rgb(236, 190, 92) },
	},
	kiln = {
		deck = paint(196, 122, 84, M.WoodPlanks),
		rail = paint(240, 206, 160, M.SmoothPlastic),
		cap = paint(198, 92, 58, M.SmoothPlastic),
		post = paint(148, 74, 52, M.Brick),
		lamps = false,
		kerb = rgb(46, 56, 84),
		kerb2 = CREAM,
		edge = paint(240, 206, 160, M.SmoothPlastic),
		surface = M.CeramicTiles,
		lane = rgb(58, 140, 148),
		trim = paint(214, 98, 58, M.SmoothPlastic),
		dash = paint(240, 214, 172, M.SmoothPlastic),
		dashShape = "diamond",
		frame = paint(52, 58, 80, M.Metal),
		board = paint(48, 56, 82, M.Metal),
		ink = rgb(250, 214, 160),
		pier = paint(166, 84, 60, M.Brick),
		glow = rgb(255, 150, 66),
		flags = { rgb(52, 62, 92), rgb(214, 98, 58), rgb(240, 196, 120) },
	},
	lantern = {
		deck = paint(172, 180, 206, M.WoodPlanks),
		rail = paint(58, 72, 122, M.SmoothPlastic),
		cap = paint(224, 234, 246, M.SmoothPlastic),
		post = paint(40, 48, 78, M.Metal),
		lamps = true,
		kerb = rgb(226, 234, 246),
		kerb2 = rgb(255, 142, 74),
		edge = paint(232, 240, 250, M.SmoothPlastic),
		surface = M.Ice,
		lane = rgb(136, 178, 226),
		trim = paint(244, 196, 108, M.SmoothPlastic),
		dash = paint(240, 246, 255, M.SmoothPlastic),
		dashShape = "bar",
		frame = paint(40, 48, 78, M.Metal),
		board = paint(38, 46, 80, M.WoodPlanks),
		ink = rgb(255, 206, 120),
		pier = paint(98, 116, 160, M.Slate),
		glow = rgb(255, 190, 104),
		flags = { rgb(255, 142, 74), rgb(255, 206, 120), rgb(96, 136, 214) },
	},
	reef = {
		deck = paint(58, 104, 122, M.SmoothPlastic),
		rail = paint(226, 220, 236, M.SmoothPlastic),
		cap = paint(64, 176, 168, M.SmoothPlastic),
		post = paint(62, 52, 92, M.Basalt),
		lamps = true,
		kerb = rgb(48, 150, 146),
		kerb2 = rgb(236, 230, 242),
		edge = paint(130, 214, 204, M.SmoothPlastic),
		surface = M.WoodPlanks,
		lane = rgb(136, 112, 190),
		trim = paint(70, 190, 180, M.SmoothPlastic),
		dash = paint(236, 214, 232, M.SmoothPlastic),
		dashShape = "disc",
		frame = paint(56, 48, 84, M.Metal),
		board = paint(54, 46, 88, M.Slate),
		ink = rgb(140, 240, 220),
		pier = paint(70, 60, 98, M.Basalt),
		glow = rgb(120, 240, 214),
		flags = { rgb(236, 118, 158), rgb(120, 220, 206), rgb(244, 226, 200) },
	},
}

local Kit = {}

function Kit.styleOf(name: string): Style
	return STYLES[name] or STYLES.vale
end

function Kit.shade(c: Color3, k: number): Color3
	return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
end

-- Shadows cost as much as drawing the thing again, and on a road in the air most of them
-- fall where nobody sees them. These keep theirs when they are broad enough.
local SHADOW_GIRTH = 2.4
local NO_SHADOW: { [string]: boolean } = {}
for name in ("RoadSkin RoadLane LaneLine Scuff Joint Nail Drift Shell EdgeLine Motif RailCap Curb Lip Dash PadPlate PadFrame FinishLine LoopSpine LoopRim LoopRib PipeRib PipeRibbon PipeLip PipeMouth Hoop OuterLip CannonBarrel Pillar PillarCap Buttress Paddle Voussoir Vent Lattice Paper PaperCap Icicle Vertebra Bone Crystal Arcade"):gmatch("%a+") do
	NO_SHADOW[name] = true
end

local Pen = {}
Pen.__index = Pen
export type Pen = typeof(setmetatable({} :: { folder: Instance }, Pen))

function Kit.pen(folder: Instance): Pen
	return setmetatable({ folder = folder }, Pen)
end

function Pen.block(self: Pen, name: string, size: Vector3, cf: CFrame, look: Paint, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = look.color
	p.Material = look.material
	if shape then
		p.Shape = shape
	end
	if NO_SHADOW[name] then
		p.CastShadow = false
	else
		LodChunks.trimShadow(p, SHADOW_GIRTH)
	end
	p.Parent = self.folder
	return p
end

-- a bar from one point to another
function Pen.bar(self: Pen, name: string, from: Vector3, to: Vector3, width: number, height: number, up: Vector3, look: Paint, extra: number?): Part
	return self:block(name, Vector3.new(width, height, (to - from).Magnitude + (extra or 0)), CFrame.lookAt((from + to) / 2, to, up), look)
end

-- a disc or drum: `size` is thickness and width, `axis` points through it
function Pen.drum(self: Pen, name: string, thick: number, width: number, at: CFrame, axis: Vector3, look: Paint): Part
	local turn = CFrame.identity -- cylinders lie along X
	if axis.Y ~= 0 then
		turn = CFrame.Angles(0, 0, math.rad(90))
	elseif axis.Z ~= 0 then
		turn = CFrame.Angles(0, math.rad(90), 0)
	end
	return self:block(name, Vector3.new(thick, width, width), at * turn, look, Enum.PartType.Cylinder)
end

-- A ring of flat pieces round at's Z axis, `radius` from the axis to their inner faces.
-- Angles are in radians from straight down, going up the right-hand side. With `every` only
-- each so-manieth piece is drawn.
function Pen.ring(self: Pen, name: string, at: CFrame, radius: number, from: number, to: number, count: number, thick: number, deep: number, looks: { Paint }, every: number?)
	local each = (to - from) / count
	local wide = 2 * (radius + thick) * math.tan(each / 2) + 0.05
	for i = 1, count, every or 1 do
		local turn = at * CFrame.Angles(0, 0, from + (i - 0.5) * each)
		self:block(name, Vector3.new(wide, thick, deep), turn * CFrame.new(0, -radius - thick / 2, 0), looks[(i - 1) % #looks + 1])
	end
end

function Pen.ball(self: Pen, name: string, width: number, at: CFrame, color: Color3): Part
	return self:block(name, Vector3.one * width, at, { color = color, material = M.Neon }, Enum.PartType.Ball)
end

-- a pointed cloth: hangs from `at` and tapers along at's -Z
function Pen.pennant(self: Pen, name: string, long: number, tall: number, at: CFrame, color: Color3): Part
	local flag = self:block(name, Vector3.new(0.2, tall, long), at * CFrame.new(0, 0, -long / 2), { color = color, material = M.Fabric }, Enum.PartType.Wedge)
	flag.CastShadow = false
	return flag
end

-- a rope with little flags, sagging in the middle
function Pen.bunting(self: Pen, from: Vector3, to: Vector3, sag: number, flags: number, colors: { Color3 })
	local low = (from + to) / 2 - Vector3.new(0, sag, 0)
	local rope = { color = CREAM, material = M.Fabric }
	self:bar("Bunting", from, low, 0.25, 0.25, Vector3.yAxis, rope)
	self:bar("Bunting", low, to, 0.25, 0.25, Vector3.yAxis, rope)
	local along = CFrame.lookAt(from, Vector3.new(to.X, from.Y, to.Z)).Rotation
	for i = 1, flags do
		local t = (i - 0.5) / flags
		local at = t < 0.5 and from:Lerp(low, t * 2) or low:Lerp(to, t * 2 - 1)
		-- a wedge stood on its nose: flat edge on the rope, point downwards
		self:pennant("Bunting", 3, 2.6, CFrame.new(at) * along * CFrame.Angles(math.rad(-90), 0, 0), colors[i % #colors + 1])
	end
end

local function gui(target: BasePart, face: Enum.NormalId, pixels: number): SurfaceGui
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = pixels
	g.LightInfluence = 0.5 -- painted, but still readable at night
	g.Parent = target
	return g
end

function Kit.label(target: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local t = Instance.new("TextLabel")
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Position = UDim2.fromScale(0.5, 0.5)
	t.Size = UDim2.fromScale(0.94, 0.84)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.Font = Enum.Font.Oswald
	t.Text = text
	t.TextColor3 = color
	t.Parent = gui(target, face, 24)
end

-- painted chevrons on the back face (the one approaching rigs see). `way`: "left" | "right" | "up" | "down"
function Kit.chevrons(target: BasePart, count: number, way: string, color: Color3)
	local PIXELS = 20
	local g = gui(target, Enum.NormalId.Back, PIXELS)
	g.MaxDistance = 260
	local border = Instance.new("Frame") -- a painted line inside the edge
	border.AnchorPoint = Vector2.new(0.5, 0.5)
	border.Position = UDim2.fromScale(0.5, 0.5)
	border.Size = UDim2.new(1, -16, 1, -16)
	border.BackgroundTransparency = 1
	border.Parent = g
	local line = Instance.new("UIStroke")
	line.Thickness = 4
	line.Color = color
	line.Parent = border
	local wide, tall = target.Size.X * PIXELS, target.Size.Y * PIXELS
	local across = way == "up" or way == "down"
	local reach = across and wide * 0.3 or tall * 0.36 -- half the span of one chevron
	local thick = reach * 0.5
	for i = 1, count do
		local shift = (i - (count + 1) / 2) * reach * 1.15
		for _, half in { -1, 1 } do
			local arm = Instance.new("Frame")
			arm.AnchorPoint = Vector2.new(0.5, 0.5)
			arm.BorderSizePixel = 0
			arm.BackgroundColor3 = color
			arm.Size = UDim2.fromOffset(reach * 1.414 + thick * 0.7, thick)
			if across then
				arm.Position = UDim2.fromOffset(wide / 2 + half * reach / 2, tall / 2 + shift)
				arm.Rotation = way == "up" and half * 45 or half * -45
			else
				arm.Position = UDim2.fromOffset(wide / 2 + shift, tall / 2 + half * reach / 2)
				arm.Rotation = way == "right" and half * -45 or half * 45
			end
			arm.Parent = g
		end
	end
end

-- one board of chequers instead of a part per square
function Kit.chequers(target: BasePart, face: Enum.NormalId, columns: number, rows: number, dark: Color3)
	local g = gui(target, face, 10)
	for row = 0, rows - 1 do
		for col = 0, columns - 1 do
			if (row + col) % 2 == 0 then
				local square = Instance.new("Frame")
				square.BorderSizePixel = 0
				square.BackgroundColor3 = dark
				square.Position = UDim2.fromScale(col / columns, row / rows)
				square.Size = UDim2.fromScale(1 / columns, 1 / rows)
				square.Parent = g
			end
		end
	end
end

Kit.BRASS = BRASS
Kit.INK = INK
Kit.CREAM = CREAM

return Kit
