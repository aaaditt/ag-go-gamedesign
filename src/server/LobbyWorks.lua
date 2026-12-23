--!strict
-- The Works: two brick wings joined by a bridge, with an archway between them that leads
-- to a balcony over the first course's start line. Chimneys, big gears, a moored airship.

local CollectionService = game:GetService("CollectionService")
local Kit = require(script.Parent:WaitForChild("LobbyKit"))

local part, solid, drum = Kit.part, Kit.solid, Kit.drum
local M = Enum.Material
local v = Vector3.new
local at = CFrame.new
local BRICK = Color3.fromRGB(166, 84, 64)
local COPPER = Color3.fromRGB(188, 112, 74)
local WINDOW = Color3.fromRGB(236, 168, 84)
local OUT = CFrame.Angles(0, math.rad(90), 0) -- a gear or disc that faces the yard
local FRONT = -76 -- the wall that faces the yard

local Works = {}

local function window(lobby: Folder, x: number, y: number, w: number, h: number)
	part(lobby, "WindowFrame", v(w + 1.4, h + 0.8, 0.8), at(x, y, FRONT), Kit.CREAM, M.Limestone)
	part(lobby, "WindowFrame", v(0.8, w + 1.4, w + 1.4), at(x, y + h / 2, FRONT) * OUT, Kit.CREAM, M.Limestone, Kit.CYL)
	part(lobby, "Window", v(w, h, 1), at(x, y, FRONT + 0.05), WINDOW, M.Neon)
	part(lobby, "Window", v(1, w, w), at(x, y + h / 2, FRONT + 0.05) * OUT, WINDOW, M.Neon, Kit.CYL)
	part(lobby, "Mullion", v(0.5, h + w / 2, 1.4), at(x, y + w / 4, FRONT), Kit.INK, M.Metal)
	part(lobby, "Mullion", v(w, 0.5, 1.4), at(x, y + 0.6, FRONT), Kit.INK, M.Metal)
end

local function wing(lobby: Folder, s: number)
	local mid = s * 30
	solid(lobby, "Wing", v(34, 38, 22), at(mid, 15, -87), BRICK, M.Brick)
	part(lobby, "Plinth", v(35.4, 6, 23.4), at(mid, -1, -87), Kit.STONE, M.Slate)
	part(lobby, "Band", v(34.8, 1, 22.8), at(mid, 17.2, -87), Kit.CREAM, M.Limestone)
	part(lobby, "Cornice", v(36, 1.6, 24), at(mid, 34, -87), Kit.CREAM, M.Limestone)
	for _, x in { 13.6, 46.4 } do
		part(lobby, "Pilaster", v(2.6, 32, 2), at(s * x, 18, FRONT), Kit.STONE, M.Limestone)
	end
	for _, x in { 20.5, 30, 39.5 } do
		window(lobby, s * x, 9, 5, 7)
		window(lobby, s * x, 24.4, 5, 6)
	end
	for i = 0, 2 do -- saw-tooth roof with glazed faces
		local x = s * (18.7 + i * 11.3)
		Kit.wedge(lobby, "Roof", v(20, 8, 11), at(x, 38.8, -87) * CFrame.Angles(0, math.rad(90), 0), Kit.INK, M.Metal)
		part(lobby, "RoofGlass", v(0.4, 6, 18), at(x + 5.5, 38.4, -87), WINDOW, M.Glass)
	end
	-- a pipe that climbs the wall and dives into the roof
	drum(lobby, "Pipe", v(s * 48, 0, -78), 30, 1.8, COPPER, M.Metal)
	part(lobby, "Elbow", Vector3.one * 2.5, at(s * 48, 30, -78), Kit.BRASS, M.Metal, Kit.BALL)
	part(lobby, "Pipe", v(8, 1.8, 1.8), at(s * 48, 30, -82) * OUT, COPPER, M.Metal, Kit.CYL)
	for _, y in { 6, 20 } do
		drum(lobby, "Collar", v(s * 48, y, -78), 0.8, 2.5, Kit.BRASS, M.Metal)
	end
	-- the inner corner towers hold the bridge up
	solid(lobby, "Tower", v(5, 43, 5), at(s * 15.5, 17.5, FRONT + 0.5), BRICK, M.Brick)
	part(lobby, "TowerCap", v(6, 1.4, 6), at(s * 15.5, 39.6, FRONT + 0.5), Kit.CREAM, M.Limestone)
end

local function chimney(lobby: Folder, x: number, height: number)
	drum(lobby, "Chimney", v(x, 32, -92), height, 6.4, BRICK, M.Brick)
	for _, k in { 0.35, 0.7 } do
		drum(lobby, "ChimneyBand", v(x, 32 + height * k, -92), 1, 7, Kit.BRASS, M.Metal)
	end
	local lip = drum(lobby, "ChimneyLip", v(x, 32 + height, -92), 2, 8, Kit.INK, M.Metal)
	Kit.steam(lip, 5, 12, 9, true)
end

local function bridge(lobby: Folder)
	solid(lobby, "Bridge", v(27, 12, 18), at(0, 34, -86), BRICK, M.Brick)
	part(lobby, "BridgeSill", v(28, 1.2, 20), at(0, 27.8, -86), Kit.CREAM, M.Limestone)
	for _, s in { -1, 1 } do -- corbels round the archway off
		local turn = CFrame.Angles(0, math.rad(s * 90), math.rad(180))
		Kit.wedge(lobby, "Corbel", v(18, 6, 6), at(s * 10, 24.4, -86) * turn, BRICK, M.Brick)
		part(lobby, "ArchLamp", v(1.4, 2, 1.4), at(s * 12.4, 14, FRONT + 3), Kit.GLOW, M.Neon)
		part(lobby, "ArchLampCap", v(2, 0.5, 2), at(s * 12.4, 15.2, FRONT + 3), Kit.INK, M.Metal)
	end
	-- this week's course, filled in by LobbyBoards
	local marquee = part(lobby, "Marquee", v(25, 6.4, 1), at(0, 34, FRONT + 1), Kit.INK, M.Metal)
	part(lobby, "MarqueeTrim", v(26, 7.4, 0.8), at(0, 34, FRONT + 0.8), Kit.CORAL, M.Metal)
	Kit.label(marquee, Enum.NormalId.Back, "12 COURSES, 4 WORLDS", Kit.CREAM, "Build a rig. Race it downhill.")

	local title = part(lobby, "Title", v(54, 8, 1.4), at(0, 44, FRONT + 1.6), Kit.INK, M.Metal)
	part(lobby, "TitleTrim", v(55.4, 9.4, 1), at(0, 44, FRONT + 1.4), Kit.BRASS, M.Metal)
	Kit.label(title, Enum.NormalId.Back, "TUMBLEDOWN WORKS", Kit.BRASS)
	for i = 0, 17 do
		for _, y in { 39, 49 } do
			part(lobby, "TitleBulb", Vector3.one * 0.9, at(-27 + i * 54 / 17, y, FRONT + 2), Kit.GLOW, M.Neon, Kit.BALL)
		end
	end
	for _, x in { -22, 22 } do
		part(lobby, "TitleStay", v(1, 12, 1), at(x, 40, FRONT), Kit.IRON, M.Metal)
	end
	-- the great wheel rises behind the name
	Kit.gear(lobby, at(0, 47, FRONT - 1.5) * OUT, 12, Kit.BRASS, 0.18)
	Kit.gear(lobby, at(-19.5, 48.5, FRONT - 1.2) * OUT, 6.4, Kit.TEAL, -0.36)
	Kit.gear(lobby, at(19.5, 48.5, FRONT - 1.2) * OUT, 6.4, Kit.CORAL, -0.36)
	Kit.light(marquee, 34, 1)
end

local function telescope(lobby: Folder, x: number)
	local base = at(x, 0, -101)
	drum(lobby, "ScopeStand", v(x, 0, -101), 4, 0.8, Kit.IRON, M.Metal, true)
	part(lobby, "Scope", v(4.4, 1.2, 1.2), base * at(0, 4.6, 0) * CFrame.Angles(0, math.rad(90), math.rad(-12)), Kit.BRASS, M.Metal, Kit.CYL)
	part(lobby, "ScopeLens", v(0.8, 1.7, 1.7), base * at(0, 4.2, -2) * CFrame.Angles(0, math.rad(90), math.rad(-12)), Kit.INK, M.Metal, Kit.CYL)
end

local function balcony(lobby: Folder, courseName: string)
	solid(lobby, "WorksYard", v(102, 7, 30), at(0, -3.6, -85), Kit.STONE, M.Slate)
	solid(lobby, "Balcony", v(27, 1, 40), at(0, -0.35, -85), Kit.WOOD, M.WoodPlanks)
	part(lobby, "BalconyEdge", v(28, 1.4, 1), at(0, -0.5, -105), Kit.BRASS, M.Metal)
	for i = -2, 2 do
		solid(lobby, "BalconyPost", v(0.7, 4, 0.7), at(i * 6.5, 2, -104.4), Kit.INK, M.Metal)
	end
	solid(lobby, "BalconyRail", v(27, 0.7, 0.9), at(0, 4.2, -104.4), Kit.BRASS, M.Metal)
	for _, s in { -1, 1 } do
		solid(lobby, "BalconyRail", v(0.9, 0.7, 6.8), at(s * 13, 4.2, -101.2), Kit.BRASS, M.Metal)
		part(lobby, "BalconyStrut", v(1.4, 1.4, 20), at(s * 11, -7, -96) * CFrame.Angles(math.rad(40), 0, 0), Kit.IRON, M.Metal)
		telescope(lobby, s * 7)
	end
	local plate = part(lobby, "BalconyPlate", v(10, 2.2, 0.3), at(0, 5.7, -104.4), Kit.INK, M.Metal)
	Kit.label(plate, Enum.NormalId.Back, courseName:upper(), Kit.CREAM, "Start line below")
end

-- The mast stands on the left wing's roof; LobbyLife rocks the ship.
local function airship(lobby: Folder)
	local rest = at(-72, 64, -112) * CFrame.Angles(0, math.rad(-115), 0)
	local ship = Kit.model(lobby, "Airship")
	ship.PrimaryPart = Kit.egg(ship, "Envelope", v(24, 24, 68), rest, Kit.CORAL, M.Fabric)
	-- hoops sit where the envelope is exactly that wide
	for _, z in { -24, -14, 14, 24 } do
		local w = 24 * math.sqrt(1 - (z / 34) ^ 2) + 0.5
		part(ship, "Hoop", v(0.9, w, w), rest * at(0, 0, z) * OUT, Kit.BRASS, M.Metal, Kit.CYL)
	end
	part(ship, "Belt", v(9, 24.3, 24.3), rest * OUT, Kit.CREAM, M.Fabric, Kit.CYL)
	part(ship, "NoseCap", Vector3.one * 5, rest * at(0, 0, -32), Kit.BRASS, M.Metal, Kit.BALL)
	for k = 0, 3 do
		local fin = rest * CFrame.Angles(0, 0, math.rad(k * 90)) * at(0, 9, 28)
		Kit.wedge(ship, "Fin", v(0.8, 10, 13), fin, Kit.TEAL, M.Fabric)
	end
	part(ship, "Gondola", v(6, 5, 20), rest * at(0, -15.5, 0), Kit.WOOD, M.WoodPlanks)
	part(ship, "GondolaGlass", v(6.3, 1.8, 17), rest * at(0, -14.8, 0), WINDOW, M.Neon)
	part(ship, "GondolaKeel", v(4, 1.2, 22), rest * at(0, -18.4, 0), Kit.BRASS, M.Metal)
	for _, z in { -8, 8 } do
		part(ship, "GondolaStay", v(0.6, 5, 0.6), rest * at(0, -11.5, z), Kit.INK, M.Metal)
	end
	for _, s in { -1, 1 } do
		-- a cloth sign down each flank
		local cloth = part(ship, "Cloth", v(0.3, 7, 26), rest * at(s * 12.3, 0, 0), Kit.INK, M.Fabric)
		Kit.label(cloth, s > 0 and Enum.NormalId.Right or Enum.NormalId.Left, "INVENTORS' FAIR", Kit.CREAM)
		part(ship, "Pod", v(5, 2.4, 2.4), rest * at(s * 5, -16, 5) * OUT, Kit.IRON, M.Metal, Kit.CYL)
		local fan = Kit.model(ship, "Fan")
		local hub = rest * at(s * 5, -16, 8)
		fan.PrimaryPart = part(fan, "Hub", Vector3.one, hub, Kit.BRASS, M.Metal)
		part(fan, "Blade", v(0.9, 7, 0.3), hub, Kit.CREAM, M.Wood)
		part(fan, "Blade", v(7, 0.9, 0.3), hub, Kit.CREAM, M.Wood)
		fan:SetAttribute("SpinAxis", Vector3.zAxis)
		fan:SetAttribute("SpinSpeed", 4)
		CollectionService:AddTag(fan, "Spinner")
	end
	CollectionService:AddTag(ship, "LobbyDrift")

	drum(lobby, "Mast", v(-34, 36, -94), 26, 1.2, Kit.IRON, M.Metal)
	local ring = drum(lobby, "MastRing", v(-34, 60, -94), 1, 3, Kit.BRASS, M.Metal)
	local rope = Instance.new("Beam")
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent = ring
	a1.Position = v(0, 0, -34)
	a1.Parent = ship.PrimaryPart
	rope.Attachment0, rope.Attachment1 = a0, a1
	rope.Width0, rope.Width1 = 0.3, 0.3
	rope.FaceCamera = true
	rope.Color = ColorSequence.new(Kit.INK)
	rope.Transparency = NumberSequence.new(0)
	rope.Parent = ring
end

function Works.build(lobby: Folder, courseName: string)
	balcony(lobby, courseName)
	wing(lobby, -1)
	wing(lobby, 1)
	chimney(lobby, -42, 22)
	chimney(lobby, 42, 26)
	chimney(lobby, 29, 17)
	bridge(lobby)
	airship(lobby)
	-- gears that drive the side walls
	Kit.gear(lobby, at(-53, 20, -80) * OUT, 7, Kit.BRASS, 0.5)
	Kit.gear(lobby, at(-54, 33, -80.5) * OUT, 5, Kit.TEAL, -0.7)
	Kit.gear(lobby, at(53, 22, -80) * OUT, 8, Kit.CORAL, -0.45)
	Kit.gear(lobby, at(55, 8, -80.5) * OUT, 5, Kit.BRASS, 0.72)
	-- water tank on the right roof
	drum(lobby, "Tank", v(20, 44, -91), 9, 9, Kit.TEAL, M.Metal)
	drum(lobby, "TankLid", v(20, 53, -91), 1.2, 9.8, Kit.INK, M.Metal)
end

return Works
