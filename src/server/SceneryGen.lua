--!strict
-- docs/15 P13: builds the WORLD around the active track — smooth terrain valleys
-- and mountains, chasms under jumps, water, props, landmarks and clouds, with a
-- different set for each world. Runs async (yields between batches); Remove takes one
-- course's surroundings away again without touching the others.
--
-- Clearance BY CONSTRUCTION (terrain can never poke through the road):
--   * the ground under any point sits GROUND_DEPTH below the LOWEST road within
--     FLOOR_RADIUS of it, and a ground ball's top is only 0.45·BALL_R above that;
--   * mountains only start rising RISE_START studs from the nearest road;
--   * props are only planted PROP_MIN_DIST+ studs from the nearest road.

local CollectionService = game:GetService("CollectionService")
local TracksConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Tracks"))

local SceneryGen = {}

local CELL = 80 -- terrain heightfield spacing (studs)
local BALL_R = 64 -- each cell is one smooth terrain ball; neighbours overlap
local BALL_SINK = 0.55 -- ball centre sits this fraction of BALL_R under the height
local GROUND_DEPTH = 90
local FLOOR_RADIUS = 260
local RISE_START, RISE_END = 200, 750
local MOUNTAIN_MAX = 520
local MARGIN = 650 -- world extends this far past the track's footprint
local GAP_RADIUS, GAP_EXTRA = 120, 140 -- chasm under each jump
local LOBBY_POS = Vector3.new(600, 402, 600) -- keep in sync with LobbyGen.LOBBY_CF
local LOBBY_RADIUS, LOBBY_CLEAR = 380, 140
local SAMPLE_EVERY = 3 -- use every Nth road piece as a height sample
local FILLS_PER_FRAME = 25
local PROP_MIN_DIST, PROP_MAX_DIST = 150, 1000
local MAX_PROPS = 420
local CLOUDS = 28

type Palette = {
	valley: Enum.Material,
	slope: Enum.Material,
	peak: Enum.Material,
	cap: Enum.Material,
	lake: Enum.Material?,
	propChance: number,
	cloud: Color3,
	landmarkEvery: number, -- one landmark per this many props
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local PALETTES: { [string]: Palette } = {
	vale = {
		valley = Enum.Material.Grass, slope = Enum.Material.LeafyGrass, peak = Enum.Material.Ground, cap = Enum.Material.LeafyGrass,
		lake = Enum.Material.Water,
		propChance = 0.42, cloud = rgb(255, 240, 220), landmarkEvery = 16,
	},
	kiln = {
		valley = Enum.Material.Ground, slope = Enum.Material.Sandstone, peak = Enum.Material.Rock, cap = Enum.Material.Sandstone,
		lake = nil,
		propChance = 0.34, cloud = rgb(246, 206, 176), landmarkEvery = 7,
	},
	lantern = {
		valley = Enum.Material.Snow, slope = Enum.Material.Glacier, peak = Enum.Material.Slate, cap = Enum.Material.Snow,
		lake = Enum.Material.Glacier,
		propChance = 0.36, cloud = rgb(96, 110, 156), landmarkEvery = 4,
	},
	reef = {
		valley = Enum.Material.Sand, slope = Enum.Material.Basalt, peak = Enum.Material.Basalt, cap = Enum.Material.Slate,
		lake = Enum.Material.Water,
		propChance = 0.4, cloud = rgb(238, 178, 206), landmarkEvery = 6,
	},
}

type Fill = { at: Vector3, radius: number }
type Scenery = { folder: Folder, fills: { Fill }, lake: { cf: CFrame, size: Vector3 }?, removed: boolean }
local built: { [string]: Scenery } = {}
local clearing: { [string]: boolean } = {}

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- road height samples + gap (chasm) centres from the built track
local function collectPath(track: Instance): ({ Vector3 }, { Vector3 })
	local samples: { Vector3 } = {}
	local gaps: { Vector3 } = {}
	local roadCount = 0
	for _, child in track:GetChildren() do
		if child:IsA("BasePart") then
			local name = child.Name
			if name:sub(1, 5) == "Road_" then
				roadCount += 1
				if roadCount % SAMPLE_EVERY == 0 then
					table.insert(samples, child.Position)
				end
			elseif name == "StartPad" or name == "FinishPad" then
				table.insert(samples, child.Position)
			elseif name == "GapMarker" then
				table.insert(gaps, child.Position)
			end
		end
	end
	return samples, gaps
end

-- horizontal distance to the nearest road, and the lowest road height nearby
local function sampleCell(x: number, z: number, samples: { Vector3 }): (number, number)
	local bestD2, nearestY, floorY = math.huge, 0, math.huge
	local r2 = FLOOR_RADIUS * FLOOR_RADIUS
	for _, p in samples do
		local dx, dz = p.X - x, p.Z - z
		local d2 = dx * dx + dz * dz
		if d2 < bestD2 then
			bestD2, nearestY = d2, p.Y
		end
		if d2 < r2 and p.Y < floorY then
			floorY = p.Y
		end
	end
	if floorY == math.huge then
		floorY = nearestY
	end
	return math.sqrt(bestD2), floorY
end

-- ============ props (anchored decor: never collides, never counts as ground) ============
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

type PropFn = (Folder, Vector3, Random) -> ()

local function pillar(folder: Folder, at: Vector3, height: number, width: number, color: Color3, material: Enum.Material): Part
	return decor(folder, Vector3.new(height, width, width), CFrame.new(at + Vector3.new(0, height / 2, 0)) * UP, color, material, CYL)
end

-- ===== Windmill Vale =====
local function valeProp(folder: Folder, at: Vector3, rng: Random)
	local roll = rng:NextNumber()
	if roll < 0.6 then -- harvest tree: amber, rust or olive crown
		local h = rng:NextNumber(16, 30)
		local crowns = { rgb(226, 146, 52), rgb(196, 84, 50), rgb(150, 152, 66) }
		local leaf = tint(rng, crowns[rng:NextInteger(1, 3)], 0.1)
		pillar(folder, at - Vector3.new(0, 2, 0), h, 3, rgb(96, 66, 48), Enum.Material.Wood)
		decor(folder, Vector3.one * h * 0.85, CFrame.new(at + Vector3.new(0, h, 0)), leaf, Enum.Material.Grass, BALL)
		decor(folder, Vector3.one * h * 0.55, CFrame.new(at + Vector3.new(h * 0.34, h * 0.78, 0)), tint(rng, leaf, 0.1), Enum.Material.Grass, BALL)
	elseif roll < 0.88 then -- a field of round hay bales
		for _ = 1, 3 do
			local p = at + Vector3.new(rng:NextNumber(-16, 16), 3, rng:NextNumber(-16, 16))
			decor(folder, Vector3.new(6, 8, 8), CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), tint(rng, rgb(230, 190, 98), 0.06), Enum.Material.Fabric, CYL)
		end
	else -- split-rail fence
		local yaw = CFrame.Angles(0, rng:NextNumber(0, 3), 0)
		for i = 0, 3 do
			decor(folder, Vector3.new(1, 7, 1), CFrame.new(at) * yaw * CFrame.new(i * 9, 2, 0), rgb(132, 98, 70), Enum.Material.Wood)
		end
		for _, y in { 2.5, 4.6 } do
			decor(folder, Vector3.new(28, 0.8, 0.5), CFrame.new(at) * yaw * CFrame.new(13.5, y, 0), rgb(150, 112, 78), Enum.Material.Wood)
		end
	end
end

local function windmill(folder: Folder, at: Vector3, rng: Random)
	local yaw = CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	for i = 0, 4 do -- tapering tower
		local w = 26 - i * 3.2
		decor(folder, Vector3.new(14.5, w, w), yaw * CFrame.new(0, 4 + i * 14, 0) * UP, i % 2 == 0 and rgb(250, 238, 212) or rgb(38, 142, 136), Enum.Material.WoodPlanks, CYL)
	end
	decor(folder, Vector3.one * 18, yaw * CFrame.new(0, 70, 0), rgb(204, 88, 58), Enum.Material.WoodPlanks, BALL)
	local rotor = Instance.new("Model")
	rotor.Name = "Rotor"
	local hub = decor(folder, Vector3.new(6, 5, 5), yaw * CFrame.new(0, 68, -12) * CFrame.Angles(0, math.rad(90), 0), rgb(222, 170, 72), Enum.Material.Metal, CYL)
	hub.Parent = rotor
	rotor.PrimaryPart = hub
	for k = 0, 3 do
		local arm = yaw * CFrame.new(0, 68, -13) * CFrame.Angles(0, 0, math.rad(k * 90))
		decor(folder, Vector3.new(1.4, 44, 1), arm * CFrame.new(0, 22, 0), rgb(110, 78, 54), Enum.Material.Wood).Parent = rotor
		decor(folder, Vector3.new(9, 32, 0.4), arm * CFrame.new(5, 26, 0), rgb(255, 246, 224), Enum.Material.Fabric).Parent = rotor
	end
	rotor:SetAttribute("SpinAxis", Vector3.xAxis)
	rotor:SetAttribute("SpinSpeed", rng:NextNumber(0.35, 0.7))
	rotor.Parent = folder
	CollectionService:AddTag(rotor, "Spinner")
end

-- ===== Kiln Canyon =====
local function kilnProp(folder: Folder, at: Vector3, rng: Random)
	local roll = rng:NextNumber()
	if roll < 0.45 then -- giant glazed pot
		local s = rng:NextNumber(8, 17)
		local glazes = { rgb(52, 178, 176), rgb(204, 98, 62), rgb(242, 222, 180), rgb(52, 62, 92) }
		local glaze = glazes[rng:NextInteger(1, 4)]
		decor(folder, Vector3.one * s, CFrame.new(at + Vector3.new(0, s * 0.42, 0)), glaze, Enum.Material.SmoothPlastic, BALL)
		pillar(folder, at + Vector3.new(0, s * 0.82, 0), s * 0.3, s * 0.55, glaze, Enum.Material.SmoothPlastic)
		pillar(folder, at + Vector3.new(0, s * 1.08, 0), s * 0.1, s * 0.75, rgb(242, 222, 180), Enum.Material.SmoothPlastic)
	elseif roll < 0.75 then -- stacks of bricks waiting to be fired
		local yaw = CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, 3), 0)
		for i = 0, rng:NextInteger(1, 3) do
			decor(folder, Vector3.new(14 - i * 3, 5, 9 - i), yaw * CFrame.new(i, 2 + i * 5, 0), tint(rng, rgb(190, 88, 62), 0.12), Enum.Material.Brick)
		end
	else -- wind-worn arch
		local h, w = rng:NextNumber(22, 40), rng:NextNumber(18, 30)
		local yaw = CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, 3), 0)
		local tone = tint(rng, rgb(196, 112, 80), 0.08)
		for _, side in { -1, 1 } do
			decor(folder, Vector3.new(9, h, 10), yaw * CFrame.new(side * w / 2, h / 2 - 3, 0) * CFrame.Angles(0, 0, side * 0.12), tone, Enum.Material.Sandstone)
		end
		decor(folder, Vector3.new(w + 14, 9, 11), yaw * CFrame.new(0, h, 0), tone, Enum.Material.Sandstone)
	end
end

local function bottleKiln(folder: Folder, at: Vector3, rng: Random)
	local k = rng:NextNumber(0.8, 1.5)
	local widths = { 40, 43, 41, 34, 25, 18, 15, 15 }
	for i, w in widths do
		pillar(folder, at + Vector3.new(0, (i - 1) * 9 * k - 5, 0), 9.4 * k, w * k, i % 3 == 0 and rgb(140, 62, 52) or rgb(184, 84, 60), Enum.Material.Brick)
	end
	decor(folder, Vector3.new(12 * k, 14 * k, 46 * k), CFrame.new(at + Vector3.new(0, 4 * k, 0)), rgb(255, 150, 60), Enum.Material.Neon) -- fire doors
	local top = pillar(folder, at + Vector3.new(0, 66 * k, 0), 3, 17 * k, rgb(52, 62, 92), Enum.Material.Metal)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Rate = 2
	smoke.Lifetime = NumberRange.new(6, 9)
	smoke.Speed = NumberRange.new(8, 13)
	smoke.Size = NumberSequence.new(10, 34)
	smoke.Transparency = NumberSequence.new(0.5, 1)
	smoke.Color = ColorSequence.new(rgb(214, 190, 180))
	smoke.EmissionDirection = Enum.NormalId.Right -- a standing cylinder's +X is up
	smoke.Parent = top
end

-- ===== Lantern Glacier =====
local function lanternProp(folder: Folder, at: Vector3, rng: Random)
	local roll = rng:NextNumber()
	if roll < 0.6 then -- dark fir under snow
		local h = rng:NextNumber(22, 42)
		for i = 0, 3 do
			local w = h * (0.6 - i * 0.14)
			pillar(folder, at + Vector3.new(0, h * (0.12 + i * 0.2), 0), h * 0.16, w, rgb(36, 72, 86), Enum.Material.Grass)
			pillar(folder, at + Vector3.new(0, h * (0.28 + i * 0.2), 0), h * 0.03, w * 0.92, rgb(212, 226, 250), Enum.Material.Snow)
		end
		pillar(folder, at - Vector3.new(0, 2, 0), h * 0.2, 2.5, rgb(76, 56, 52), Enum.Material.Wood)
	else -- shards of old ice
		for _ = 1, 3 do
			local h = rng:NextNumber(12, 34)
			local shard = decor(folder, Vector3.new(5, h, 5), CFrame.new(at + Vector3.new(rng:NextNumber(-7, 7), h * 0.35, rng:NextNumber(-7, 7))) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 3), rng:NextNumber(-0.4, 0.4)), rgb(120, 176, 238), Enum.Material.Glass)
			shard.Transparency = 0.25
		end
	end
end

local function lanternTree(folder: Folder, at: Vector3, rng: Random)
	local h = rng:NextNumber(34, 56)
	pillar(folder, at - Vector3.new(0, 3, 0), h, 2.4, rgb(52, 54, 78), Enum.Material.Metal)
	local yaw = CFrame.new(at + Vector3.new(0, h - 5, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0)
	decor(folder, Vector3.new(30, 1.4, 1.4), yaw, rgb(52, 54, 78), Enum.Material.Metal)
	for _, x in { -14, 0, 14 } do
		local drop = rng:NextNumber(5, 12)
		decor(folder, Vector3.new(0.3, drop, 0.3), yaw * CFrame.new(x, -drop / 2, 0), rgb(52, 54, 78), Enum.Material.Metal)
		decor(folder, Vector3.one * 7.5, yaw * CFrame.new(x, -drop - 3, 0), x == 0 and rgb(255, 206, 120) or rgb(255, 142, 74), Enum.Material.Neon, BALL)
	end
end

-- ===== Stormglass Reef =====
local REEF_GLOW = { rgb(120, 240, 214), rgb(236, 118, 158), rgb(160, 130, 255) }
local function reefProp(folder: Folder, at: Vector3, rng: Random)
	local roll = rng:NextNumber()
	if roll < 0.5 then -- branching coral
		local color = tint(rng, REEF_GLOW[rng:NextInteger(2, 3)], 0.12)
		for k = 0, 4 do
			local h = rng:NextNumber(12, 26)
			local cf = CFrame.new(at) * CFrame.Angles(0, k * 1.26, 0) * CFrame.Angles(0, 0, rng:NextNumber(0.25, 0.65))
			decor(folder, Vector3.new(h, 2.6, 2.6), cf * CFrame.new(0, h / 2 - 1, 0) * UP, color, Enum.Material.Sand, CYL)
			decor(folder, Vector3.one * 4.2, cf * CFrame.new(0, h - 1, 0), tint(rng, color, 0.15), Enum.Material.Sand, BALL)
		end
	elseif roll < 0.8 then -- basalt columns
		for _ = 1, 5 do
			local h = rng:NextNumber(10, 38)
			pillar(folder, at + Vector3.new(rng:NextNumber(-9, 9), -4, rng:NextNumber(-9, 9)), h, 7, tint(rng, rgb(84, 74, 116), 0.1), Enum.Material.Basalt)
		end
	else -- giant shell
		local s = rng:NextNumber(9, 16)
		for i = 0, 3 do
			local d = s * (1 - i * 0.22)
			decor(folder, Vector3.one * d, CFrame.new(at + Vector3.new(i * s * 0.38, s * 0.3 + i * 1.5, 0)), i % 2 == 0 and rgb(255, 226, 214) or rgb(236, 158, 170), Enum.Material.SmoothPlastic, BALL)
		end
	end
end

local function stormglass(folder: Folder, at: Vector3, rng: Random)
	local color = REEF_GLOW[rng:NextInteger(1, 3)]
	for k = 1, 5 do
		local h = k == 1 and rng:NextNumber(60, 100) or rng:NextNumber(22, 50)
		local lean = k == 1 and 0.12 or 0.5
		local w = h * 0.16
		local cf = CFrame.new(at) * CFrame.Angles(rng:NextNumber(-lean, lean), rng:NextNumber(0, 3), rng:NextNumber(-lean, lean))
		local glass = decor(folder, Vector3.new(w, h, w), cf * CFrame.new(0, h * 0.4, 0), color, Enum.Material.Glass)
		glass.Transparency = 0.35
		decor(folder, Vector3.new(w * 0.4, h * 0.9, w * 0.4), cf * CFrame.new(0, h * 0.4, 0), color, Enum.Material.Neon)
	end
end

local PROP_BUILDERS: { [string]: PropFn } = { vale = valeProp, kiln = kilnProp, lantern = lanternProp, reef = reefProp }
local LANDMARKS: { [string]: PropFn } = { vale = windmill, kiln = bottleKiln, lantern = lanternTree, reef = stormglass }

local function cloud(folder: Folder, at: Vector3, rng: Random, color: Color3)
	for _ = 1, rng:NextInteger(3, 6) do
		local s = rng:NextNumber(40, 95)
		local puff = decor(folder, Vector3.new(s, s * 0.6, s), CFrame.new(at + Vector3.new(rng:NextNumber(-60, 60), rng:NextNumber(-8, 12), rng:NextNumber(-40, 40))), color, Enum.Material.SmoothPlastic, BALL)
		puff.Transparency = rng:NextNumber(0.08, 0.25)
		puff.CastShadow = false
	end
end

-- ============ build ============
function SceneryGen.Build(def: TracksConfig.TrackDef, track: Instance)
	local palette = PALETTES[def.theme.propStyle] or PALETTES.vale
	local buildProp = PROP_BUILDERS[def.theme.propStyle] or valeProp
	local buildLandmark = LANDMARKS[def.theme.propStyle] or windmill
	local terrain = workspace.Terrain

	local folder = Instance.new("Folder")
	folder.Name = "Scenery_" .. def.id
	folder.Parent = workspace
	local scenery: Scenery = { folder = folder, fills = {}, lake = nil, removed = false }
	built[def.id] = scenery

	local function ball(center: Vector3, radius: number, material: Enum.Material)
		terrain:FillBall(center, radius, material)
		table.insert(scenery.fills, { at = center, radius = radius })
	end

	task.spawn(function()
		while clearing[def.id] do -- the last visit's ground is still being taken away
			task.wait(0.1)
		end
		local function alive(): boolean
			return not scenery.removed
		end

		local samples, gaps = collectPath(track)
		if #samples < 2 then
			return
		end
		local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
		local minY, maxY = math.huge, -math.huge
		for _, p in samples do
			minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
			minZ, maxZ = math.min(minZ, p.Z), math.max(maxZ, p.Z)
			minY, maxY = math.min(minY, p.Y), math.max(maxY, p.Y)
		end
		minX, maxX, minZ, maxZ = minX - MARGIN, maxX + MARGIN, minZ - MARGIN, maxZ + MARGIN

		local seed = 0
		for i = 1, #def.id do
			seed += string.byte(def.id, i) * i
		end
		seed = seed % 97 + 0.5
		local rng = Random.new(seed * 1000)

		-- lake sheet first; solid ground overwrites it wherever the ground is higher,
		-- so water only shows in chasms and low basins
		local middle = Vector3.new((minX + maxX) / 2, 0, (minZ + maxZ) / 2)
		if palette.lake then
			local lake = {
				cf = CFrame.new(middle + Vector3.new(0, minY - GROUND_DEPTH - 25, 0)),
				size = Vector3.new(maxX - minX, 12, maxZ - minZ),
			}
			terrain:FillBlock(lake.cf, lake.size, palette.lake)
			scenery.lake = lake
		end
		-- the floor of the world, far below; falling rigs are rescued before they land
		local ocean = decor(folder, Vector3.new(2048, 4, 2048), CFrame.new(middle - Vector3.new(0, 200, 0)), def.theme.groundColor, Enum.Material.SmoothPlastic)
		ocean.Name = "Ocean"
		ocean.CanCollide, ocean.CanQuery = true, true

		type Cell = { x: number, z: number, d: number, rise: number }
		local cells: { Cell } = {}
		local fills = 0
		local z = minZ
		while z <= maxZ do
			local x = minX
			while x <= maxX do
				local d, floorY = sampleCell(x, z, samples)
				local mountainScale = math.clamp(0.55 + math.noise(x / 600, z / 600, seed) * 1.4, 0.2, 1)
				local rise = MOUNTAIN_MAX * mountainScale * smoothstep((d - RISE_START) / (RISE_END - RISE_START))
				local h = floorY - GROUND_DEPTH + rise + 18 * math.noise(x / 160, z / 160, seed + 7.3)
				for _, g in gaps do
					local gd = math.sqrt((g.X - x) ^ 2 + (g.Z - z) ^ 2)
					if gd < GAP_RADIUS then
						h -= GAP_EXTRA * (1 - gd / GAP_RADIUS)
					end
				end
				local dl = math.sqrt((LOBBY_POS.X - x) ^ 2 + (LOBBY_POS.Z - z) ^ 2)
				if dl < LOBBY_RADIUS then
					local cap = LOBBY_POS.Y - LOBBY_CLEAR
					h = math.min(h, cap + (h - cap) * smoothstep((dl - 250) / (LOBBY_RADIUS - 250)))
				end

				local material = if rise > 380
					then palette.cap
					elseif rise > 210 then palette.peak
					elseif rise > 60 then palette.slope
					else palette.valley
				local center = Vector3.new(x, h - BALL_SINK * BALL_R, z)
				ball(center, BALL_R, material)
				if rise > 60 then
					-- a wider ball underneath closes gaps between steep neighbours
					ball(center - Vector3.new(0, 80, 0), BALL_R * 1.3, material)
					fills += 1
				end
				table.insert(cells, { x = x, z = z, d = d, rise = rise })
				fills += 1
				if fills >= FILLS_PER_FRAME then
					fills = 0
					task.wait()
					if not alive() then
						return
					end
				end
				x += CELL
			end
			z += CELL
		end

		-- plant props exactly on the finished terrain
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Include
		rayParams.FilterDescendantsInstances = { terrain }
		local placed = 0
		for i, c in cells do
			if placed >= MAX_PROPS then
				break
			end
			local nearFactor = 1 - smoothstep((c.d - 500) / 500) * 0.6 -- denser near the course
			if c.d > PROP_MIN_DIST and c.d < PROP_MAX_DIST and c.rise < 300 and rng:NextNumber() < palette.propChance * nearFactor then
				local px, pz = c.x + rng:NextNumber(-34, 34), c.z + rng:NextNumber(-34, 34)
				local hit = workspace:Raycast(Vector3.new(px, maxY + 900, pz), Vector3.new(0, -3200, 0), rayParams)
				if hit and hit.Material ~= Enum.Material.Water and hit.Material ~= Enum.Material.Glacier then
					placed += 1
					-- landmarks are wide: keep them well back from the road
					if placed % palette.landmarkEvery == 0 and c.d > PROP_MIN_DIST + 50 then
						buildLandmark(folder, hit.Position, rng)
					else
						buildProp(folder, hit.Position, rng)
					end
				end
			end
			if i % 150 == 0 then
				task.wait()
				if not alive() then
					return
				end
			end
		end

		for _ = 1, CLOUDS do
			cloud(folder, Vector3.new(rng:NextNumber(minX, maxX), maxY + rng:NextNumber(120, 420), rng:NextNumber(minZ, maxZ)), rng, palette.cloud)
		end
	end)
end

-- take a course's surroundings away again, a little at a time
function SceneryGen.Remove(id: string)
	local scenery = built[id]
	if not scenery then
		return
	end
	built[id] = nil
	scenery.removed = true -- stops a build still under way
	scenery.folder:Destroy()
	clearing[id] = true
	task.spawn(function()
		local terrain = workspace.Terrain
		if scenery.lake then
			terrain:FillBlock(scenery.lake.cf, scenery.lake.size + Vector3.one * 16, Enum.Material.Air)
		end
		for i, fill in scenery.fills do
			terrain:FillBall(fill.at, fill.radius + 8, Enum.Material.Air)
			if i % FILLS_PER_FRAME == 0 then
				task.wait()
			end
		end
		clearing[id] = nil
	end)
end

return SceneryGen
