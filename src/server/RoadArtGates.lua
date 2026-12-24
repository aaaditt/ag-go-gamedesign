--!strict
-- The big pieces along the road: arches, supports, loop buttresses, the launch station
-- and the finish. Unless noted, `at` is the middle of the road's surface, level, looking
-- down the course. Anything over the road leaves CLEAR studs free: rigs jump and glide.

local CollectionService = game:GetService("CollectionService")

local Tracks = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Tracks"))
local Kit = require(script.Parent:WaitForChild("RoadArtKit"))

type Pen = Kit.Pen
type Style = Kit.Style
type Paint = Kit.Paint

local HALF = 28
local CLEAR = 25
local M = Enum.Material
local WEDGE = Enum.PartType.Wedge
local UP = Vector3.yAxis
local BRASS, INK, CREAM = Kit.BRASS, Kit.INK, Kit.CREAM
local COPPER: Paint = { color = Color3.fromRGB(196, 108, 62), material = M.Metal }
local CLOTH: Paint = { color = CREAM, material = M.Fabric }

local Gates = {}

Gates.PIER_LENGTH = 120 -- reaches the ground wherever nothing passes underneath

local function deg(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- A row of places for spectators: `at` is the middle of the row at foot level, facing what
-- they watch, and they stand side by side along X. Only a mark: Crowd.client fills it, on
-- each player's own machine and only when they are near.
local function seats(pen: Pen, world: string, at: CFrame, count: number, wide: number, where: string)
	local anchor = pen.folder:FindFirstChild("CrowdMarks")
	if not anchor then
		local made = pen:block("CrowdMarks", Vector3.one, at, CLOTH)
		made.Transparency = 1
		anchor = made
	end
	local row = Instance.new("Attachment")
	row.Name = "CrowdRow"
	row:SetAttribute("Seats", count)
	row:SetAttribute("Wide", wide)
	row:SetAttribute("World", world)
	row:SetAttribute("Where", where)
	row.Parent = anchor
	row.WorldCFrame = at
	CollectionService:AddTag(row, "CrowdRow")
end

-- a toothed wheel facing along the road
local function cog(pen: Pen, at: CFrame, width: number, look: Paint, hub: Paint)
	pen:drum("Cog", 1.2, width, at, Vector3.zAxis, look)
	pen:drum("Cog", 2, width * 0.4, at, Vector3.zAxis, hub)
	for i = 0, 3 do -- each bar makes a tooth at both ends
		pen:block("Cog", Vector3.new(width * 1.2, width * 0.17, 1), at * deg(0, 0, i * 45), look)
	end
end

function Gates.banner(pen: Pen, style: Style, at: CFrame, text: string)
	local cloth = pen:block("Banner", Vector3.new(34, 5.4, 0.8), at * CFrame.new(0, CLEAR + 3, 2.4), style.board)
	Kit.label(cloth, Enum.NormalId.Back, text, style.ink)
	pen:block("Banner", Vector3.new(36, 0.8, 1.1), at * CFrame.new(0, CLEAR + 6, 2.4), BRASS)
end

-- ============ arches across the road ============
local ARCHES: { [string]: (Pen, Style, CFrame) -> () } = {
	-- a timber gantry with a mill cog
	vale = function(pen, style, at)
		for _, side in { -1, 1 } do
			pen:block("Arch", Vector3.new(3, 40, 3), at * CFrame.new(side * 33, 14, 0), style.frame)
			pen:bar("Arch", (at * CFrame.new(side * 33, 21, 0)).Position, (at * CFrame.new(side * 23, 32, 0)).Position, 1.6, 1.6, at.LookVector, style.cap)
			pen:block("Arch", Vector3.new(5, 1.4, 5), at * CFrame.new(side * 33, 34.6, 0), BRASS)
		end
		pen:block("Arch", Vector3.new(72, 2.6, 2.6), at * CFrame.new(0, 32, 0), style.frame)
		cog(pen, at * CFrame.new(0, 36, 0), 11, BRASS, style.frame)
		for _, side in { -1, 1 } do
			pen:bunting((at * CFrame.new(side * 32, 31, 1.6)).Position, (at * CFrame.new(side * 3, 31, 1.6)).Position, 2, 4, style.flags)
		end
	end,
	-- brick piers under a stepped crown, with a fire pot on top
	kiln = function(pen, style, at)
		for _, side in { -1, 1 } do
			pen:block("Arch", Vector3.new(7, 38, 7), at * CFrame.new(side * 34.5, 13, 0), style.pier)
			pen:block("Arch", Vector3.new(9, 2, 9), at * CFrame.new(side * 34.5, 26, 0), style.rail)
			pen:block("Arch", Vector3.new(6, 6, 9), at * CFrame.new(side * 26.5, CLEAR + 4, 0) * deg(180, side * 90, 0), style.pier, WEDGE)
			pen:drum("Arch", 5, 5, at * CFrame.new(side * 34.5, 38, 0), UP, style.cap)
		end
		pen:block("Arch", Vector3.new(76, 4, 6.4), at * CFrame.new(0, CLEAR + 9, 0), style.pier)
		pen:block("Arch", Vector3.new(78, 1.2, 7.6), at * CFrame.new(0, CLEAR + 11.4, 0), style.cap)
		pen:block("Arch", Vector3.new(34, 3.4, 5.6), at * CFrame.new(0, CLEAR + 13.4, 0), style.rail)
		pen:drum("Arch", 5, 7, at * CFrame.new(0, CLEAR + 17.6, 0), UP, COPPER)
		pen:ball("ArchGlow", 5, at * CFrame.new(0, CLEAR + 20.4, 0), style.glow)
	end,
	-- iron lamp standards with a row of paper lanterns
	lantern = function(pen, style, at)
		for _, side in { -1, 1 } do
			pen:block("Arch", Vector3.new(2.4, 44, 2.4), at * CFrame.new(side * 33, 16, 0), style.frame)
			pen:block("Arch", Vector3.new(6, 1.6, 6), at * CFrame.new(side * 33, 38.6, 0), style.cap)
			pen:bar("Arch", (at * CFrame.new(side * 33, 29, 0)).Position, (at * CFrame.new(side * 25, 36, 0)).Position, 1, 1, at.LookVector, BRASS)
		end
		pen:block("Arch", Vector3.new(68, 1.8, 1.8), at * CFrame.new(0, 36, 0), style.frame)
		pen:block("Arch", Vector3.new(66, 0.8, 2.6), at * CFrame.new(0, 37.2, 0), style.cap)
		for k = -2, 2 do
			local drop = k % 2 == 0 and 2 or 3.6
			local hang = at * CFrame.new(k * 11, 35 - drop, 0)
			pen:block("ArchGlow", Vector3.new(3.4, 4, 3.4), hang * CFrame.new(0, -1.6, 0) * deg(0, 45, 0), { color = k % 2 == 0 and style.glow or style.flags[1], material = M.Neon })
			pen:block("Arch", Vector3.new(0.3, drop, 0.3), hang * CFrame.new(0, drop / 2, 0), INK)
		end
	end,
	-- a coral bow hung with glowing polyps
	reef = function(pen, style, at)
		local bow = { Vector3.new(33, -6, 0), Vector3.new(36, 14, 0), Vector3.new(31, 28, 0), Vector3.new(18, 35, 0), Vector3.new(0, 37, 0) }
		for _, side in { -1, 1 } do
			local flip = Vector3.new(side, 1, 1)
			for k = 1, #bow - 1 do
				local look: Paint = { color = Kit.shade(style.flags[1], 0.7 + k * 0.08), material = M.Limestone }
				pen:bar("Arch", at * (bow[k] * flip), at * (bow[k + 1] * flip), 5.4 - k * 0.6, 5.4 - k * 0.6, at.LookVector, look, 2)
			end
			pen:bar("Arch", at * Vector3.new(side * 31, 28, 0), at * Vector3.new(side * 37, 39, 0), 2.4, 2.4, at.LookVector, style.cap)
			pen:ball("ArchGlow", 3.4, at * CFrame.new(side * 37, 39.6, 0), style.glow)
			pen:ball("ArchGlow", 2.6, at * CFrame.new(side * 17, 32, 0), style.flags[3])
		end
		pen:ball("ArchGlow", 4.4, at * CFrame.new(0, 38, 0), style.glow)
	end,
}

function Gates.arch(pen: Pen, style: Style, world: string, at: CFrame)
	local draw = ARCHES[world] or ARCHES.vale
	draw(pen, style, at)
	-- A ledge for spectators just past each leg. The road falls away there, so they see over
	-- the rail; it stays inside 39 studs, where the big roadside things begin.
	for _, side in { -1, 1 } do
		local ledge = at * CFrame.new(side * 35, 3, -13.5)
		pen:block("Ledge", Vector3.new(7.4, 1, 18), ledge * CFrame.new(0, -0.5, 0), style.deck)
		pen:block("Ledge", Vector3.new(0.4, 2.2, 18), ledge * CFrame.new(side * -3.6, -1.3, 0), { color = style.flags[1], material = M.Fabric })
		pen:bar("Ledge", ledge * Vector3.new(0, -1, -7), at * Vector3.new(side * 33.5, -9, -0.5), 1.2, 1.2, UP, style.frame)
		seats(pen, world, ledge * deg(0, side * 90, 0), 4, 15, "arch")
	end
end

-- one hoop of a tunnel
function Gates.rib(pen: Pen, style: Style, at: CFrame)
	for _, side in { -1, 1 } do
		pen:bar("Rib", at * Vector3.new(side * 32, -5, 0), at * Vector3.new(side * 34, 22, 0), 2.2, 2.6, at.LookVector, style.frame, 1)
		pen:bar("Rib", at * Vector3.new(side * 34, 22, 0), at * Vector3.new(side * 15, 34, 0), 2.2, 2.6, at.LookVector, style.frame, 1.6)
		pen:block("RibLamp", Vector3.new(1.2, 5, 1.2), at * CFrame.new(side * 32.2, 16, 0), { color = style.glow, material = M.Neon })
	end
	pen:block("Rib", Vector3.new(31, 2.6, 2.2), at * CFrame.new(0, 34, 0), style.cap)
end

-- ============ the wild shapes ============
-- The frame before a plunge: striped, lit, with arrows pointing down.
function Gates.warning(pen: Pen, style: Style, at: CFrame, half: number, warm: Color3)
	local beam = half * 2 + 12
	for _, side in { -1, 1 } do
		pen:block("Warning", Vector3.new(3.4, 42, 3.4), at * CFrame.new(side * (half + 5), 13, 0), style.frame)
		pen:block("Warning", Vector3.new(5, 2, 5), at * CFrame.new(side * (half + 5), 35, 0), style.trim)
		pen:ball("WarningLamp", 5, at * CFrame.new(side * (half + 5), 38.4, 0), warm)
		for k = 0, 2 do
			pen:block("Warning", Vector3.new(3.8, 4, 3.8), at * CFrame.new(side * (half + 5), 6 + k * 8, 0), { color = CREAM, material = M.SmoothPlastic })
		end
	end
	for k = 1, 9 do
		pen:block("Warning", Vector3.new(beam / 9, 3, 3), at * CFrame.new((k - 5) * beam / 9, CLEAR + 7.5, 0), { color = k % 2 == 1 and warm or INK.color, material = M.SmoothPlastic })
	end
	local board = pen:block("Warning", Vector3.new(26, 7, 1.6), at * CFrame.new(0, CLEAR + 2.6, 0), { color = INK.color, material = M.SmoothPlastic })
	Kit.chevrons(board, 3, "down", warm)
	for k = -3, 3 do
		pen:ball("WarningLamp", 2, at * CFrame.new(k * beam / 9, CLEAR + 10, 0), k % 2 == 0 and warm or style.glow)
	end
end

-- The barrel round a cannon's ramp. `from` is on the road at its back, looking up the
-- barrel; `long` is how far it is from there to the ramp's end. Open below, where the road is.
function Gates.cannon(pen: Pen, style: Style, from: CFrame, long: number, warm: Color3)
	local R, SPAN = 35, math.rad(138)
	local axis = from * CFrame.new(0, 12, 0) * deg(0, 0, 180) -- rings are measured from the top here
	local body: Paint = { color = style.board.color, material = M.SmoothPlastic }
	local dark: Paint = { color = Kit.shade(style.board.color, 0.78), material = M.SmoothPlastic }
	local out = long + 6 -- it reaches a little past the lip
	pen:ring("CannonBarrel", axis * CFrame.new(0, 0, -out / 2), R, -SPAN, SPAN, 14, 3, out, { body, dark })
	for k = 0, 2 do -- riveted hoops
		local hoop = axis * CFrame.new(0, 0, -3 - k * (out - 12) / 2)
		pen:ring("CannonBarrel", hoop, R + 2.6, -SPAN, SPAN, 14, 2, 3.4, { BRASS })
		for r = -3, 3 do
			pen:ball("CannonRivet", 2, hoop * CFrame.Angles(0, 0, (r + 0.5) * SPAN / 4) * CFrame.new(0, -R - 4.8, 0), CREAM).Material = M.SmoothPlastic
		end
	end
	-- the muzzle: two brass steps outwards and a ring of lamps
	pen:ring("CannonBarrel", axis * CFrame.new(0, 0, -out), R - 0.4, -SPAN, SPAN, 14, 6, 5, { BRASS })
	pen:ring("CannonBarrel", axis * CFrame.new(0, 0, -out - 3), R + 1.5, -SPAN, SPAN, 14, 7, 3, { style.trim })
	for _, z in { 2.2, -out - 5 } do -- lamps where you come in, and where you leave
		for k = 0, 9 do
			pen:ball("CannonLamp", 3, axis * CFrame.Angles(0, 0, (k - 4.5) / 5 * SPAN) * CFrame.new(0, -R - 2, z), k % 2 == 0 and warm or style.glow)
		end
	end
	for _, side in { -1, 1 } do -- the wheels of its carriage
		local hub = from * CFrame.new(side * (R + 8), 2, -out * 0.45)
		pen:drum("CannonWheel", 4, 34, hub, Vector3.xAxis, style.frame)
		pen:drum("CannonWheel", 5, 25, hub, Vector3.xAxis, body)
		pen:drum("CannonWheel", 6.4, 9, hub, Vector3.xAxis, BRASS)
	end
end

-- ============ pictures painted on the road ============
-- `at` is on the skin in the middle of the panel; the lowest layer's top lies `over` above it
local MOTIFS: { [string]: (Pen, Style, CFrame, number) -> () } = {
	-- a mill cog
	vale = function(pen, style, at, over)
		local pale: Paint = { color = CREAM, material = M.SmoothPlastic }
		for k = 0, 3 do
			pen:block("Motif", Vector3.new(26, 0.3, 4), at * CFrame.new(0, over - 0.15, 0) * deg(0, k * 45, 0), pale)
		end
		pen:drum("Motif", 0.3, 20, at * CFrame.new(0, over - 0.05, 0), UP, pale)
		pen:drum("Motif", 0.3, 13, at * CFrame.new(0, over + 0.05, 0), UP, { color = style.flags[1], material = M.SmoothPlastic })
		pen:drum("Motif", 0.3, 5, at * CFrame.new(0, over + 0.15, 0), UP, pale)
	end,
	-- glazed tiles, one inside the other
	kiln = function(pen, style, at, over)
		for k, wide in { 18, 13, 8 } do
			pen:block("Motif", Vector3.new(wide, 0.3, wide), at * CFrame.new(0, over - 0.25 + k * 0.1, 0) * deg(0, 45, 0), { color = k % 2 == 1 and style.edge.color or style.kerb, material = M.SmoothPlastic })
		end
		for _, side in { -1, 1 } do
			pen:block("Motif", Vector3.new(6, 0.3, 6), at * CFrame.new(side * 17.5, over - 0.15, 0) * deg(0, 45, 0), style.edge)
		end
	end,
	-- a snowflake
	lantern = function(pen, _, at, over)
		local snow: Paint = { color = Color3.fromRGB(240, 246, 255), material = M.SmoothPlastic }
		for k = 0, 2 do
			pen:block("Motif", Vector3.new(27, 0.3, 2), at * CFrame.new(0, over - 0.15, 0) * deg(0, k * 60 + 30, 0), snow)
		end
		for k = 0, 5 do -- a barb across each arm
			pen:block("Motif", Vector3.new(2, 0.3, 8), at * CFrame.new(0, over - 0.05, 0) * deg(0, k * 60 + 30, 0) * CFrame.new(8.5, 0, 0), snow)
		end
	end,
	-- rings on water
	reef = function(pen, style, at, over)
		for k, wide in { 25, 19, 12, 6 } do
			pen:drum("Motif", 0.3, wide, at * CFrame.new(0, over - 0.25 + k * 0.1, 0), UP, { color = k % 2 == 1 and style.edge.color or style.lane, material = M.SmoothPlastic })
		end
		for _, side in { -1, 1 } do
			pen:drum("Motif", 0.3, 5, at * CFrame.new(side * 18, over - 0.15, side * 5), UP, { color = style.flags[1], material = M.SmoothPlastic })
		end
	end,
}

function Gates.motif(pen: Pen, world: string, style: Style, at: CFrame, half: number, over: number, count: number)
	if count % 2 == 1 then
		(MOTIFS[world] or MOTIFS.vale)(pen, style, at, over)
	else -- every other one is a fan of slanted bars pointing down the road
		for k = -1, 1 do
			for _, side in { -1, 1 } do
				pen:bar("Motif", at * Vector3.new(side * half, over - 0.15, k * 8 + 6), at * Vector3.new(side * 2.4, over - 0.15, k * 8 - 5), 3, 0.3, at.UpVector, { color = k == 0 and style.edge.color or style.flags[1], material = M.SmoothPlastic })
			end
		end
	end
	for _, z in { -14, 14 } do
		pen:block("Motif", Vector3.new(half * 2, 0.3, 1.6), at * CFrame.new(0, over - 0.15, z), style.edge)
	end
end

-- ============ what holds the road up ============
-- `top` is the middle of the road's underside, level; `seat` is the same place tilted
-- with the road, for the wide piece that touches it
local PIERS: { [string]: (Pen, Style, Tracks.Theme, CFrame, CFrame) -> () } = {
	-- a timber trestle
	vale = function(pen, style, _, top, seat)
		pen:block("PillarCap", Vector3.new(50, 3, 4), seat * CFrame.new(0, -1.5, 0), style.cap)
		for _, side in { -1, 1 } do
			pen:bar("Pillar", top * Vector3.new(side * 15, -3, 0), top * Vector3.new(side * 25, -Gates.PIER_LENGTH, 0), 3.4, 3.4, top.LookVector, style.frame)
		end
		pen:block("Pillar", Vector3.new(44, 2.2, 2.2), top * CFrame.new(0, -47, 0), style.frame)
		pen:bar("Pillar", top * Vector3.new(-15.5, -5, 0), top * Vector3.new(19, -46, 0), 1.8, 1.8, top.LookVector, style.cap)
	end,
	-- a brick arch
	kiln = function(pen, style, _, top, seat)
		pen:block("PillarCap", Vector3.new(50, 4, 9), seat * CFrame.new(0, -2, 0), style.pier)
		for _, side in { -1, 1 } do
			pen:block("Pillar", Vector3.new(8, Gates.PIER_LENGTH - 4, 8), top * CFrame.new(side * 19, -Gates.PIER_LENGTH / 2 - 2, 0), style.pier)
			pen:block("Pillar", Vector3.new(8, 13, 15), top * CFrame.new(side * 7.5, -10.5, 0) * deg(180, side * 90, 0), style.pier, WEDGE)
		end
	end,
	-- a frozen column that flares out under the road
	lantern = function(pen, _, theme, top, seat)
		local ice: Paint = { color = Kit.shade(theme.roadColor, 0.82), material = M.Glacier }
		local pale: Paint = { color = Kit.shade(theme.roadColor, 1.2), material = M.Ice }
		pen:drum("PillarCap", 5, 34, seat * CFrame.new(0, -2.5, 0), UP, pale)
		pen:drum("PillarCap", 9, 19, top * CFrame.new(0, -9, 0), UP, ice)
		pen:drum("Pillar", Gates.PIER_LENGTH - 12, 9.5, top * CFrame.new(0, -Gates.PIER_LENGTH / 2 - 6, 0), UP, ice)
		for _, side in { -1, 1 } do -- icicles
			pen:block("Pillar", Vector3.new(2.4, 11, 2.4), top * CFrame.new(side * 23, -5.5, 0) * deg(0, side * 90, 0) * deg(180, 0, 0), pale, WEDGE)
		end
	end,
	-- coral shelves on a basalt stem
	reef = function(pen, style, theme, top, seat)
		pen:drum("Pillar", Gates.PIER_LENGTH, 8, top * CFrame.new(0, -Gates.PIER_LENGTH / 2, 0), UP, style.pier)
		local shelves = { { 34, 1.6, 0 }, { 22, 7, 3 }, { 26, 22, -4 } }
		for k, s in shelves do
			local color = k % 2 == 1 and theme.railColor or style.cap.color
			pen:drum("PillarCap", 3.2, s[1], (k == 1 and seat or top) * CFrame.new(s[3], -s[2], 0) * deg(0, 0, k > 1 and s[3] * 2 or 0), UP, { color = Kit.shade(color, 0.86), material = M.Limestone })
		end
	end,
}

function Gates.pier(pen: Pen, style: Style, theme: Tracks.Theme, top: CFrame, pitch: number)
	local draw = PIERS[theme.propStyle] or PIERS.vale
	draw(pen, style, theme, top, top * deg(pitch, 0, 0))
end

-- a tower at the side of a loop. `at` is level with the hub
function Gates.buttress(pen: Pen, style: Style, at: CFrame)
	local TALL = 250
	pen:block("Buttress", Vector3.new(7, TALL, 12), at * CFrame.new(0, -TALL / 2 + 8, 0), style.pier)
	pen:block("Buttress", Vector3.new(9, 2.4, 14), at * CFrame.new(0, 9, 0), style.cap)
	for k = 1, 3 do
		pen:block("Buttress", Vector3.new(8, 2, 13), at * CFrame.new(0, -k * 30, 0), BRASS)
	end
	-- the bearing that grips the rim
	pen:drum("Buttress", 15, 10, at, Vector3.xAxis, BRASS)
	pen:drum("Buttress", 16, 5, at, Vector3.xAxis, INK)
end

-- ============ the two gates ============
local function tower(pen: Pen, style: Style, at: CFrame, flag: Color3)
	pen:block("GateTower", Vector3.new(8, 6, 8), at * CFrame.new(0, 1, 0), style.pier)
	pen:block("GateTower", Vector3.new(5, 34, 5), at * CFrame.new(0, 17, 0), style.pier)
	pen:block("GateTower", Vector3.new(6, 1.2, 6), at * CFrame.new(0, 10, 0), BRASS)
	pen:block("GateTower", Vector3.new(6, 1.2, 6), at * CFrame.new(0, 21, 0), BRASS)
	pen:block("GateTower", Vector3.new(8, 2, 8), at * CFrame.new(0, 35, 0), style.cap)
	pen:ball("GateLamp", 4, at * CFrame.new(0, 38, 0), style.glow)
	pen:block("GateTower", Vector3.new(0.7, 14, 0.7), at * CFrame.new(0, 46, 0), style.frame)
	pen:pennant("GateFlag", 11, 5, at * CFrame.new(0, 50, 0) * deg(0, at.Position.X < 0 and 90 or -90, 0), flag)
end

local function gate(pen: Pen, style: Style, at: CFrame, text: string, name: string)
	for i, side in { -1, 1 } do
		tower(pen, style, at * CFrame.new(side * 33, 0, 0), style.flags[i])
	end
	local board = pen:block(name, Vector3.new(61, 7, 1.6), at * CFrame.new(0, CLEAR + 5.6, 0), style.board)
	Kit.label(board, Enum.NormalId.Back, text, style.ink)
	Kit.label(board, Enum.NormalId.Front, text, style.ink)
	pen:block("GateTrim", Vector3.new(62, 1, 2.4), at * CFrame.new(0, CLEAR + 9.4, 0), BRASS)
	local chequers = pen:block("Checker", Vector3.new(61, 2.2, 2), at * CFrame.new(0, CLEAR + 1, 0), CLOTH)
	Kit.chequers(chequers, Enum.NormalId.Back, 28, 1, INK.color)
	Kit.chequers(chequers, Enum.NormalId.Front, 28, 1, INK.color)
	for k = -4, 4 do
		pen:ball("GateLamp", 1.5, at * CFrame.new(k * 7, CLEAR + 10.6, 0), k % 2 == 0 and style.glow or CREAM)
	end
end

-- `pad` is the middle of the start pad: 56 wide, 40 long, rigs wait at z = -5 and the
-- camera sits near z = 21, so the boiler stays behind that and nothing roofs the road
function Gates.start(pen: Pen, style: Style, theme: Tracks.Theme, pad: CFrame, name: string)
	local at = pad * CFrame.new(0, 1.5, 0)

	-- the steam launcher: a riveted boiler driving two brass rams
	local boiler = at * CFrame.new(0, 6.5, 33)
	pen:drum("Launcher", 34, 13, boiler, Vector3.xAxis, COPPER)
	for _, x in { -16.5, -8, 0, 8, 16.5 } do
		pen:drum("Launcher", 1.2, 14, boiler * CFrame.new(x, 0, 0), Vector3.xAxis, INK)
	end
	pen:block("Launcher", Vector3.new(38, 3, 16), boiler * CFrame.new(0, -7, 0), style.pier)
	for _, side in { -1, 1 } do
		pen:drum("Launcher", 17, 3.4, boiler * CFrame.new(side * 12, 13, 0), UP, INK)
		pen:drum("Launcher", 1.6, 5, boiler * CFrame.new(side * 12, 21, 0), UP, BRASS)
		pen:drum("Launcher", 22, 2.4, at * CFrame.new(side * 2.2, 1.9, 16), Vector3.zAxis, BRASS)
		pen:drum("Launcher", 9, 1.2, at * CFrame.new(side * 2.2, 1.9, 1.5), Vector3.zAxis, { color = CREAM, material = M.Metal })
		pen:block("LaunchRail", Vector3.new(0.6, 0.5, 30), at * CFrame.new(side * 5, 0.25, -3), BRASS)
	end

	-- a platform on either side, under a striped awning
	for i, side in { -1, 1 } do
		local deck = at * CFrame.new(side * 38, 0, -1)
		pen:block("Station", Vector3.new(19, 3, 34), deck * CFrame.new(0, 0, 0), style.deck)
		pen:block("Station", Vector3.new(1, 1.2, 34.4), deck * CFrame.new(side * -9.4, 1.4, 0), BRASS)
		for _, z in { -15, 0, 15 } do
			pen:block("Station", Vector3.new(1.4, 17, 1.4), deck * CFrame.new(side * 6, 10, z), style.frame)
			pen:bar("Station", deck * Vector3.new(side * 6, 14, z), deck * Vector3.new(side * -5, 17.4, z), 0.9, 0.9, pad.LookVector, BRASS)
		end
		for k = 0, 4 do
			local cloth: Paint = { color = k % 2 == 0 and theme.railColor or CREAM, material = M.Fabric }
			pen:block("Awning", Vector3.new(17, 0.6, 7.05), deck * CFrame.new(side * 0.6, 18, -14 + k * 7) * deg(0, 0, side * -9), cloth)
			pen:block("Awning", Vector3.new(0.4, 2.4, 7.05), deck * CFrame.new(side * -7.8, 18.2, -14 + k * 7), cloth)
		end
		-- the crew's clutter
		pen:drum("Station", 5, 4, deck * CFrame.new(side * 3, 4, 9), UP, COPPER)
		pen:drum("Station", 5, 4, deck * CFrame.new(side * 3.6, 4, 4.4), UP, style.cap)
		pen:block("Station", Vector3.new(5, 5, 5), deck * CFrame.new(side * 3, 4, -8) * deg(0, 18, 0), { color = style.deck.color, material = M.WoodPlanks })
		pen:ball("GateLamp", 2, deck * CFrame.new(side * -4, 15.4, -7), style.glow)
		pen:ball("GateLamp", 2, deck * CFrame.new(side * -4, 15.4, 7), style.glow)
		-- room for the crowd between all that: along the front, behind it, and on the crate
		seats(pen, theme.propStyle, deck * CFrame.new(side * -5.6, 1.5, 6) * deg(0, side * 90, 0), 5, 17, "start")
		seats(pen, theme.propStyle, deck * CFrame.new(side * -5.6, 1.5, -13) * deg(0, side * 90, 0), 2, 6, "start")
		seats(pen, theme.propStyle, deck * CFrame.new(side * -0.6, 1.5, 0) * deg(0, side * 90, 0), 6, 30, "start")
		seats(pen, theme.propStyle, deck * CFrame.new(side * 3, 6.5, -8) * deg(0, side * 90, 0), 1, 0, "start")
		-- a pressure gauge turned towards the waiting rigs
		local dial = deck * CFrame.new(side * -5, 7.5, -6.5) * deg(0, side * -40, 0)
		pen:block("Gauge", Vector3.new(1.2, 6, 1.2), dial * CFrame.new(0, -4, -0.6), INK)
		pen:drum("Gauge", 1, 6.6, dial, Vector3.zAxis, BRASS)
		pen:drum("Gauge", 1.2, 5.6, dial, Vector3.zAxis, { color = CREAM, material = M.SmoothPlastic })
		pen:block("Gauge", Vector3.new(0.5, 2.6, 0.3), dial * deg(0, 0, i == 1 and -48 or 30) * CFrame.new(0, 1, 0.7), { color = Color3.fromRGB(214, 74, 54), material = M.SmoothPlastic })
	end

	gate(pen, style, at * CFrame.new(0, 0, -16), name:upper(), "StartBeam")
	Gates.pier(pen, style, theme, pad * CFrame.new(0, -1.6, -12), 0)
	Gates.pier(pen, style, theme, pad * CFrame.new(0, -1.6, 14), 0)

	for _, side in { -1, 1 } do
		local vent = Instance.new("ParticleEmitter")
		vent.Name = "Steam"
		vent.Rate = 5
		vent.Lifetime = NumberRange.new(2, 3.5)
		vent.Speed = NumberRange.new(5, 9)
		vent.Size = NumberSequence.new(3, 9)
		vent.Transparency = NumberSequence.new(0.55, 1)
		vent.SpreadAngle = Vector2.new(12, 12)
		vent.Parent = pen:drum("Launcher", 0.4, 2.6, boiler * CFrame.new(side * 12, 21.9, 0), UP, INK)
		-- a cylinder's "top" is its +X end
		vent.EmissionDirection = Enum.NormalId.Right
	end
end

-- `pad` is the middle of the finish pad: 76 wide, 50 long, the line near its start
function Gates.finish(pen: Pen, style: Style, theme: Tracks.Theme, pad: CFrame)
	local at = pad * CFrame.new(0, 1.5, 0)
	local line = pen:block("FinishLine", Vector3.new(76, 0.3, 8), at * CFrame.new(0, 0.05, 21), { color = CREAM, material = M.SmoothPlastic })
	Kit.chequers(line, Enum.NormalId.Top, 2, 19, INK.color)
	gate(pen, style, at * CFrame.new(0, 0, 20), "FINISH", "FinishBanner")
	-- and people on both sides of the last few yards, right behind the winner's shoulder
	for _, side in { -1, 1 } do
		local bank = at * CFrame.new(side * 41, 1, 48)
		for row = 0, 2 do
			pen:block("Stand", Vector3.new(5, 3 + row * 2.8, 40), bank * CFrame.new(side * (row * 5 - 5), 0.4 + row * 1.4, 0), row % 2 == 0 and style.deck or style.rail)
			seats(pen, theme.propStyle, bank * CFrame.new(side * (row * 5 - 5), 1.9 + row * 2.8, 0) * deg(0, side * 90, 0), 11, 38, "finish")
		end
		Gates.pier(pen, style, theme, bank * CFrame.new(0, -3, 0), 0)
	end

	for i, side in { -1, 1 } do
		-- tall flags, bunting between them and across to the gate
		for k = 0, 2 do
			local pole = at * CFrame.new(side * 40, 0, 6 - k * 14)
			pen:block("FlagPole", Vector3.new(0.9, 34, 0.9), pole * CFrame.new(0, 14, 0), style.frame)
			pen:pennant("Flag", 13, 6, pole * CFrame.new(0, 27.5, 0.4) * deg(0, 180, 0), style.flags[(k + i) % #style.flags + 1])
		end
		pen:bunting(at * Vector3.new(side * 33, 30, 19), at * Vector3.new(side * 40, 30, -22), 5, 8, style.flags)
		-- a small stand, with an awning
		local stand = at * CFrame.new(side * 50, 0, -8)
		for row = 0, 2 do
			pen:block("Stand", Vector3.new(5, 3 + row * 2.6, 28), stand * CFrame.new(side * (row * 5 - 5), 0.4 + row * 1.3, 0), row % 2 == 0 and style.deck or style.rail)
			local seat = stand * CFrame.new(side * (row * 5 - 5), 1.9 + row * 2.6, 0)
			seats(pen, theme.propStyle, seat * deg(0, side * 90, 0), 8, 26, "finish")
		end
		for k = 0, 3 do
			pen:block("Awning", Vector3.new(17, 0.6, 7), stand * CFrame.new(0, 17, -10.5 + k * 7) * deg(0, 0, side * 8), { color = k % 2 == 0 and theme.railColor or CREAM, material = M.Fabric })
		end
		-- a confetti cannon, aimed over the road; Crowd.client fires it
		local cannon = at * CFrame.new(side * 34, 2.4, 5) * deg(0, 0, side * 28)
		pen:drum("Cannon", 6, 2.8, cannon, UP, COPPER)
		pen:drum("Cannon", 1, 3.6, cannon * CFrame.new(0, 2.7, 0), UP, BRASS)
		local mouth = Instance.new("Attachment")
		mouth.Name = "ConfettiCannon"
		mouth.Parent = pen.folder:FindFirstChild("CrowdMarks") -- made with the seats above
		mouth.WorldCFrame = cannon * CFrame.new(0, 3.4, 0)
		CollectionService:AddTag(mouth, "ConfettiCannon")
		for _, z in { -13, 13 } do
			pen:block("Stand", Vector3.new(1.2, 18, 1.2), stand * CFrame.new(side * 7, 9, z), style.frame)
		end
	end
	pen:bunting(at * Vector3.new(-40, 30, -22), at * Vector3.new(40, 30, -22), 4, 14, style.flags)

	-- the road stops here: straw bales, and the prize wheel behind them
	for k = -4, 4 do
		pen:block("Bale", Vector3.new(7.4, 4.4, 4.4), at * CFrame.new(k * 8, 2.2, -22.5) * deg(0, k * 7 % 5 - 2, 0), { color = Color3.fromRGB(214, 176, 96), material = M.Fabric })
	end
	pen:block("Prize", Vector3.new(16, 14, 5), at * CFrame.new(0, 5, -29), style.pier)
	cog(pen, at * CFrame.new(0, 21, -29), 18, BRASS, { color = theme.railColor, material = M.Metal })
	Gates.pier(pen, style, theme, pad * CFrame.new(0, -1.6, 0), 0)
end

return Gates
