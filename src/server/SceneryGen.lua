--!strict
-- docs/15 P13: builds the WORLD around the active track — smooth terrain valleys
-- and mountains, chasms under jumps, a lake, forests/rocks/cacti/pines and clouds,
-- all themed per episode. Runs async (yields between batches) and aborts cleanly
-- if another track loads mid-build.
--
-- Clearance BY CONSTRUCTION (terrain can never poke through the road):
--   * the ground under any point sits GROUND_DEPTH below the LOWEST road within
--     FLOOR_RADIUS of it, and a ground ball's top is only 0.45·BALL_R above that;
--   * mountains only start rising RISE_START studs from the nearest road;
--   * props are only planted PROP_MIN_DIST+ studs from the nearest road.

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
local MAX_PROPS = 450
local CLOUDS = 28

type Palette = {
	valley: Enum.Material,
	slope: Enum.Material,
	peak: Enum.Material,
	cap: Enum.Material,
	lake: Enum.Material?,
	water: Color3?,
	colors: { [Enum.Material]: Color3 },
	propChance: number,
}

local PALETTES: { [string]: Palette } = {
	grass = {
		valley = Enum.Material.LeafyGrass,
		slope = Enum.Material.Grass,
		peak = Enum.Material.Rock,
		cap = Enum.Material.Snow,
		lake = Enum.Material.Water,
		water = Color3.fromRGB(58, 142, 170),
		colors = {
			[Enum.Material.LeafyGrass] = Color3.fromRGB(106, 170, 78),
			[Enum.Material.Grass] = Color3.fromRGB(88, 148, 66),
			[Enum.Material.Rock] = Color3.fromRGB(128, 122, 112),
			[Enum.Material.Snow] = Color3.fromRGB(240, 244, 250),
		},
		propChance = 0.42,
	},
	canyon = {
		valley = Enum.Material.Sand,
		slope = Enum.Material.Sandstone,
		peak = Enum.Material.Rock,
		cap = Enum.Material.Sandstone,
		lake = nil,
		water = nil,
		colors = {
			[Enum.Material.Sand] = Color3.fromRGB(222, 178, 122),
			[Enum.Material.Sandstone] = Color3.fromRGB(196, 118, 72),
			[Enum.Material.Rock] = Color3.fromRGB(150, 92, 62),
		},
		propChance = 0.24,
	},
	ice = {
		valley = Enum.Material.Snow,
		slope = Enum.Material.Glacier,
		peak = Enum.Material.Rock,
		cap = Enum.Material.Snow,
		lake = Enum.Material.Glacier, -- frozen lake
		water = nil,
		colors = {
			[Enum.Material.Snow] = Color3.fromRGB(238, 244, 252),
			[Enum.Material.Glacier] = Color3.fromRGB(168, 208, 236),
			[Enum.Material.Rock] = Color3.fromRGB(104, 110, 126),
		},
		propChance = 0.32,
	},
}

local generation = 0 -- bumps on every build; stale builds notice and stop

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

local function grassProp(folder: Folder, at: Vector3, rng: Random)
	local roll = rng:NextNumber()
	if roll < 0.55 then -- round leafy tree: trunk + a cluster of three canopy balls
		local h = rng:NextNumber(18, 34)
		decor(folder, Vector3.new(3, h, 3), CFrame.new(at + Vector3.new(0, h / 2 - 2, 0)), tint(rng, Color3.fromRGB(104, 70, 42), 0.1), Enum.Material.Wood)
		local leaf = tint(rng, Color3.fromRGB(74, 140, 62), 0.15)
		decor(folder, Vector3.one * h * 0.9, CFrame.new(at + Vector3.new(0, h, 0)), leaf, Enum.Material.Grass, BALL)
		decor(folder, Vector3.one * h * 0.6, CFrame.new(at + Vector3.new(h * 0.32, h * 0.8, h * 0.1)), tint(rng, leaf, 0.08), Enum.Material.Grass, BALL)
		decor(folder, Vector3.one * h * 0.55, CFrame.new(at + Vector3.new(-h * 0.28, h * 0.78, -h * 0.15)), tint(rng, leaf, 0.08), Enum.Material.Grass, BALL)
	elseif roll < 0.75 then -- pine: trunk + three shrinking tiers
		local h = rng:NextNumber(22, 40)
		decor(folder, Vector3.new(2.4, h * 0.5, 2.4), CFrame.new(at + Vector3.new(0, h * 0.25 - 1, 0)), Color3.fromRGB(92, 62, 38), Enum.Material.Wood)
		local green = tint(rng, Color3.fromRGB(52, 108, 64), 0.12)
		for i = 0, 2 do
			local s = h * (0.62 - i * 0.16)
			decor(folder, Vector3.new(s, s * 0.8, s), CFrame.new(at + Vector3.new(0, h * (0.42 + i * 0.22), 0)), green, Enum.Material.Grass, BALL)
		end
	elseif roll < 0.9 then -- mossy boulder
		local s = rng:NextNumber(9, 22)
		decor(folder, Vector3.new(s, s * 0.75, s * 0.9), CFrame.new(at + Vector3.new(0, s * 0.2, 0)), tint(rng, Color3.fromRGB(122, 120, 112), 0.1), Enum.Material.Rock, BALL)
	else -- bush cluster
		for _ = 1, 3 do
			local s = rng:NextNumber(5, 9)
			decor(folder, Vector3.one * s, CFrame.new(at + Vector3.new(rng:NextNumber(-5, 5), s * 0.35, rng:NextNumber(-5, 5))), tint(rng, Color3.fromRGB(86, 150, 70), 0.15), Enum.Material.Grass, BALL)
		end
	end
end

local function canyonProp(folder: Folder, at: Vector3, rng: Random)
	local roll = rng:NextNumber()
	if roll < 0.4 then -- hoodoo: stacked, shrinking, alternating-tone slabs
		local y = -3
		local w = rng:NextNumber(14, 24)
		for i = 1, 3 do
			local h = rng:NextNumber(10, 22)
			local tone = i % 2 == 0 and Color3.fromRGB(214, 150, 96) or Color3.fromRGB(184, 104, 64)
			decor(folder, Vector3.new(w, h, w * rng:NextNumber(0.8, 1)), CFrame.new(at + Vector3.new(0, y + h / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0), tint(rng, tone, 0.06), Enum.Material.Sandstone)
			y += h
			w *= rng:NextNumber(0.6, 0.8)
		end
	elseif roll < 0.75 then -- saguaro cactus: column + two elbow arms
		local h = rng:NextNumber(14, 24)
		local green = tint(rng, Color3.fromRGB(78, 128, 70), 0.1)
		decor(folder, Vector3.new(3.6, h, 3.6), CFrame.new(at + Vector3.new(0, h / 2 - 1, 0)), green, Enum.Material.Grass)
		for _, side in { -1, 1 } do
			local armY = h * rng:NextNumber(0.4, 0.6)
			decor(folder, Vector3.new(4, 2.6, 2.6), CFrame.new(at + Vector3.new(side * 3.2, armY, 0)), green, Enum.Material.Grass)
			decor(folder, Vector3.new(2.6, h * 0.35, 2.6), CFrame.new(at + Vector3.new(side * 5, armY + h * 0.16, 0)), green, Enum.Material.Grass)
		end
	else -- sun-baked boulders
		for _ = 1, 2 do
			local s = rng:NextNumber(8, 18)
			decor(folder, Vector3.new(s, s * 0.7, s), CFrame.new(at + Vector3.new(rng:NextNumber(-6, 6), s * 0.2, rng:NextNumber(-6, 6))), tint(rng, Color3.fromRGB(170, 104, 70), 0.1), Enum.Material.Rock, BALL)
		end
	end
end

local function iceProp(folder: Folder, at: Vector3, rng: Random)
	local roll = rng:NextNumber()
	if roll < 0.6 then -- snowy pine: trunk, dark tiers, snow cap
		local h = rng:NextNumber(22, 42)
		decor(folder, Vector3.new(2.4, h * 0.5, 2.4), CFrame.new(at + Vector3.new(0, h * 0.25 - 1, 0)), Color3.fromRGB(90, 62, 42), Enum.Material.Wood)
		for i = 0, 2 do
			local s = h * (0.62 - i * 0.16)
			decor(folder, Vector3.new(s, s * 0.8, s), CFrame.new(at + Vector3.new(0, h * (0.42 + i * 0.22), 0)), tint(rng, Color3.fromRGB(58, 102, 88), 0.1), Enum.Material.Grass, BALL)
		end
		decor(folder, Vector3.one * h * 0.22, CFrame.new(at + Vector3.new(0, h * 0.98, 0)), Color3.fromRGB(245, 248, 252), Enum.Material.Snow, BALL)
	elseif roll < 0.8 then -- ice crystal cluster
		for _ = 1, 3 do
			local h = rng:NextNumber(10, 26)
			local crystal = decor(folder, Vector3.new(3.5, h, 3.5), CFrame.new(at + Vector3.new(rng:NextNumber(-4, 4), h * 0.4, rng:NextNumber(-4, 4))) * CFrame.Angles(rng:NextNumber(-0.35, 0.35), rng:NextNumber(0, math.pi), rng:NextNumber(-0.35, 0.35)), tint(rng, Color3.fromRGB(150, 210, 245), 0.08), Enum.Material.Ice)
			crystal.Transparency = 0.2
		end
	else -- snow-capped rock
		local s = rng:NextNumber(10, 22)
		decor(folder, Vector3.new(s, s * 0.7, s), CFrame.new(at + Vector3.new(0, s * 0.15, 0)), Color3.fromRGB(106, 112, 126), Enum.Material.Rock, BALL)
		decor(folder, Vector3.new(s * 0.8, s * 0.35, s * 0.8), CFrame.new(at + Vector3.new(0, s * 0.42, 0)), Color3.fromRGB(242, 246, 252), Enum.Material.Snow, BALL)
	end
end

local PROP_BUILDERS: { [string]: (Folder, Vector3, Random) -> () } = {
	grass = grassProp,
	canyon = canyonProp,
	ice = iceProp,
}

local function cloud(folder: Folder, at: Vector3, rng: Random)
	for _ = 1, rng:NextInteger(3, 6) do
		local s = rng:NextNumber(40, 95)
		local puff = decor(folder, Vector3.new(s, s * 0.6, s), CFrame.new(at + Vector3.new(rng:NextNumber(-60, 60), rng:NextNumber(-8, 12), rng:NextNumber(-40, 40))), Color3.fromRGB(250, 252, 255), Enum.Material.SmoothPlastic, BALL)
		puff.Transparency = rng:NextNumber(0.08, 0.25)
		puff.CastShadow = false
	end
end

-- ============ build ============
function SceneryGen.Build(def: TracksConfig.TrackDef, track: Instance)
	generation += 1
	local myGen = generation
	local palette = PALETTES[def.theme.propStyle] or PALETTES.grass
	local buildProp = PROP_BUILDERS[def.theme.propStyle] or grassProp
	local terrain = workspace.Terrain

	local old = workspace:FindFirstChild("Scenery")
	if old then
		old:Destroy()
	end
	terrain:Clear()
	local folder = Instance.new("Folder")
	folder.Name = "Scenery"
	folder.Parent = workspace

	task.spawn(function()
		local function alive(): boolean
			return generation == myGen and track.Parent ~= nil and folder.Parent ~= nil
		end

		for material, color in palette.colors do
			terrain:SetMaterialColor(material, color)
		end
		if palette.water then
			terrain.WaterColor = palette.water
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
		if palette.lake then
			terrain:FillBlock(
				CFrame.new((minX + maxX) / 2, minY - GROUND_DEPTH - 25, (minZ + maxZ) / 2),
				Vector3.new(maxX - minX, 12, maxZ - minZ),
				palette.lake
			)
		end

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
				terrain:FillBall(center, BALL_R, material)
				if rise > 60 then
					-- a wider ball underneath closes gaps between steep neighbours
					terrain:FillBall(center - Vector3.new(0, 80, 0), BALL_R * 1.3, material)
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
					buildProp(folder, hit.Position, rng)
					placed += 1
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
			cloud(folder, Vector3.new(rng:NextNumber(minX, maxX), maxY + rng:NextNumber(120, 420), rng:NextNumber(minZ, maxZ)), rng)
		end
	end)
end

return SceneryGen
