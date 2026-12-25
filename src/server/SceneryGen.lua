--!strict
-- docs/15 P13: builds the WORLD around the active track — smooth terrain valleys
-- and mountains, chasms under jumps, water, props, landmarks and a horizon, with a
-- different set for each world. Runs async (yields between batches); Remove takes one
-- course's surroundings away again without touching the others.
--
-- Clearance BY CONSTRUCTION (terrain can never poke through the road):
--   * the ground under any point sits GROUND_DEPTH below the LOWEST road within
--     FLOOR_RADIUS of it, and a ground ball's top is only 0.45·BALL_R above that;
--   * mountains only start rising RISE_START studs from the nearest road;
--   * a world's own shaping (terraces, jagged ridges) only changes that rise, and never
--     makes it start any nearer;
--   * props are only planted PROP_MIN_DIST+ studs from the nearest road;
--   * the big things right beside the road stand where SceneryTrackside found room.

local TracksConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Tracks"))

local Horizon = require(script.Parent:WaitForChild("SceneryHorizon"))
local Kit = require(script.Parent:WaitForChild("SceneryKit"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))
local Trackside = require(script.Parent:WaitForChild("SceneryTrackside"))
local Vistas = require(script.Parent:WaitForChild("Vistas"))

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
local LOBBY_POS = Vector3.new(0, 1300, 700) -- keep in sync with LobbyGen.LOBBY_CF
local LOBBY_RADIUS, LOBBY_CLEAR = 380, 140
local SAMPLE_EVERY = 3 -- use every Nth road piece as a height sample
local FILLS_PER_FRAME = 18 -- when taking ground away for somebody who is waiting
local TILE = 480 -- ground is laid in squares this wide: each square of terrain a player sees is redrawn whenever it changes, so it should change in one go
local STEEP = 40 -- a neighbour this much lower would show a gap under a cell's ball
local FILL_SLICE = 0.006 -- seconds of a frame for laying ground: one ball takes about 0.002
local NEAR_START = 1000 -- this much is finished first, with all that stands on it
local LAKE_STRIP = 160 -- studs of water filled or drained at once
local SLICE = 0.004 -- seconds of a frame that building may take
local PROP_CELL = 480 -- props this near each other are shown and hidden together (LodChunks)
local SPOTS_PER_CHUNK = 5 -- the same for the things beside the road
local FINE, BROAD = 4, 14 -- studs: what counts as detail and as big (LodChunks.split)
local SHADOW_NEAR = 320 -- only props this near the road, and this broad, cast shadows
local PROP_SHADOW_GIRTH, SPOT_SHADOW_GIRTH = 12, 8
local PROP_MIN_DIST, PROP_MAX_DIST = 150, 900
local MAX_PROPS = 340
local FAR_PROP = 400 -- studs from every road: nobody passes any nearer...
local FAR_LONG, FAR_GIRTH = 9, 2.4 -- ...so parts shorter or thinner than this are left out
-- The view from the start line: a valley, SIGHT_NEAR wide each way at the start and widening,
-- where hills stay under a line that falls away from the start. It fades out sideways and
-- beyond SIGHT_END, so no hill is cut off sharply.
local SIGHT_END, SIGHT_FADE = 1450, 450
local SIGHT_NEAR, SIGHT_WIDEN, SIGHT_SIDE = 90, 0.55, 220
local SIGHT_DROP, SIGHT_FALL = 110, 0.12
local TERRACE = 90 -- height of one canyon step
local PATCH = 240 -- size of one field in a patchwork valley
local LEG_LENGTH = 116 -- trackside things reach about this far down by themselves
local LEG_MAX = 300

type Palette = {
	valley: Enum.Material,
	slope: Enum.Material,
	peak: Enum.Material,
	cap: Enum.Material,
	lake: Enum.Material?,
	propChance: number,
	patches: { Enum.Material }?, -- fields on the valley floor instead of one material
	strata: { Enum.Material }?, -- terraced slopes, one material per step
	jagged: boolean?, -- breaks smooth mountains up into ridges
	footing: Enum.Material, -- rock under trackside things on deep ground
	haze: Color3, -- what the far ridges fade towards
	far: Color3, -- those ridges
	crafts: { string },
	landmarkEvery: number, -- one landmark per this many props
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local PALETTES: { [string]: Palette } = {
	vale = {
		valley = Enum.Material.Grass, slope = Enum.Material.LeafyGrass, peak = Enum.Material.Ground, cap = Enum.Material.LeafyGrass,
		lake = Enum.Material.Water,
		patches = { Enum.Material.LeafyGrass, Enum.Material.Grass, Enum.Material.Grass, Enum.Material.Ground },
		footing = Enum.Material.Slate,
		far = rgb(176, 160, 108), crafts = { "balloon", "balloon", "airship" },
		propChance = 0.42, haze = rgb(255, 240, 220), landmarkEvery = 12,
	},
	kiln = {
		valley = Enum.Material.Ground, slope = Enum.Material.Sandstone, peak = Enum.Material.Rock, cap = Enum.Material.Sandstone,
		lake = nil,
		strata = { Enum.Material.Sandstone, Enum.Material.Ground, Enum.Material.Sandstone, Enum.Material.Rock },
		footing = Enum.Material.Sandstone,
		far = rgb(186, 110, 86), crafts = { "airship", "balloon" },
		propChance = 0.34, haze = rgb(246, 206, 176), landmarkEvery = 7,
	},
	lantern = {
		valley = Enum.Material.Snow, slope = Enum.Material.Glacier, peak = Enum.Material.Slate, cap = Enum.Material.Snow,
		lake = Enum.Material.Glacier,
		jagged = true,
		footing = Enum.Material.Glacier,
		far = rgb(112, 120, 168), crafts = { "airship", "balloon" },
		propChance = 0.36, haze = rgb(168, 156, 196), landmarkEvery = 7,
	},
	reef = {
		valley = Enum.Material.Sand, slope = Enum.Material.Basalt, peak = Enum.Material.Basalt, cap = Enum.Material.Slate,
		lake = Enum.Material.Water,
		jagged = true,
		footing = Enum.Material.Basalt,
		far = rgb(118, 88, 142), crafts = { "island", "airship", "island" },
		propChance = 0.4, haze = rgb(238, 178, 206), landmarkEvery = 6,
	},
}

type Fill = { at: Vector3, radius: number }
type Scenery = { folder: Folder, fills: { Fill }, lake: { cf: CFrame, size: Vector3 }?, removed: boolean }
local built: { [string]: Scenery } = {}
local clearing: { [string]: boolean } = {}
local wanted: { [string]: boolean } = {} -- its next visitors are waiting for that
local CLEAR_AT_ONCE, CLEAR_EVERY = 2, 0.05 -- somebody else is racing meanwhile: no hurry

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

local WORLDS: { [string]: Kit.World } = {
	vale = require(script.Parent:WaitForChild("PropsVale")),
	kiln = require(script.Parent:WaitForChild("PropsKiln")),
	lantern = require(script.Parent:WaitForChild("PropsLantern")),
	reef = require(script.Parent:WaitForChild("PropsReef")),
}
local decor = Kit.decor

-- The world's own mountain shape. Never more than a sliver above the plain `rise`.
local function shaped(palette: Palette, rise: number, x: number, z: number, seed: number): number
	if palette.strata then
		local steps = rise / TERRACE
		return (math.floor(steps) + smoothstep((steps % 1 - 0.6) / 0.4)) * TERRACE
	elseif palette.jagged then
		return rise * math.min(1, 0.55 + 1.2 * math.abs(math.noise(x / 210, z / 210, seed + 3.1)))
	end
	return rise
end

local function groundMaterial(palette: Palette, rise: number, x: number, z: number, seed: number): Enum.Material
	local strata, patches = palette.strata, palette.patches
	if rise <= 60 then
		if patches then
			local n = math.noise(x // PATCH * 1.7, z // PATCH * 1.7, seed + 11.4) + 0.5
			return patches[math.clamp(math.floor(n * #patches) + 1, 1, #patches)]
		end
		return palette.valley
	elseif strata then
		return strata[math.floor(rise / TERRACE + 0.3) % #strata + 1]
	elseif rise > 380 then
		return palette.cap
	elseif rise > 210 then
		return palette.peak
	end
	return palette.slope
end

-- the highest ground that leaves the view from the start line clear at x, z
local function sightCap(start: Vector3, x: number, z: number, h: number): number
	local ahead = start.Z - z -- every course sets off towards -Z
	if ahead <= 0 or ahead >= SIGHT_END + SIGHT_FADE then
		return h
	end
	local out = (math.abs(x - start.X) - SIGHT_NEAR - ahead * SIGHT_WIDEN) / SIGHT_SIDE
	local clear = (1 - smoothstep(out)) * (1 - smoothstep((ahead - SIGHT_END) / SIGHT_FADE))
	local line = start.Y - SIGHT_DROP - ahead * SIGHT_FALL
	return h > line and h + (line - h) * clear or h
end

-- Far from the road only what shows from there is kept: no small parts, no see-through ones
local function thinOut(prop: Folder)
	for _, p in prop:GetDescendants() do
		if p:IsA("BasePart") then
			local s = p.Size
			if p.Material ~= Enum.Material.Neon and (math.max(s.X, s.Y, s.Z) < FAR_LONG or LodChunks.girth(p) < FAR_GIRTH) then
				if not p.Parent or not p.Parent:IsA("Model") then -- leave what turns whole
					p:Destroy()
				end
			elseif p.Material == Enum.Material.Glass and p.Transparency == 0 then
				p.Material = Enum.Material.SmoothPlastic -- glass is drawn the dear way even when solid
			end
		end
	end
end

local function trimShadows(folder: Folder, girth: number)
	for _, p in folder:GetDescendants() do
		if p:IsA("BasePart") then
			LodChunks.trimShadow(p, girth)
		end
	end
end

-- ============ build ============
function SceneryGen.Build(def: TracksConfig.TrackDef, track: Instance)
	local palette = PALETTES[def.theme.propStyle] or PALETTES.vale
	local world = WORLDS[def.theme.propStyle] or WORLDS.vale
	local terrain = workspace.Terrain

	local folder = Instance.new("Folder")
	folder.Name = "Scenery_" .. def.id
	folder.Parent = workspace
	local root = LodChunks.root(folder, "Chunks")
	local scenery: Scenery = { folder = folder, fills = {}, lake = nil, removed = false }
	built[def.id] = scenery

	local function ball(center: Vector3, radius: number, material: Enum.Material)
		terrain:FillBall(center, radius, material)
		table.insert(scenery.fills, { at = center, radius = radius })
	end

	task.spawn(function()
		while clearing[def.id] do -- the last visit's ground is still being taken away
			wanted[def.id] = true
			task.wait(0.1)
		end
		wanted[def.id] = nil
		if scenery.removed then
			return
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
			scenery.lake = lake
			local strips = math.max(math.ceil(lake.size.X / LAKE_STRIP), 1) -- a tenth of a second in one go
			for i = 1, strips do
				local x = lake.size.X * ((i - 0.5) / strips - 0.5)
				terrain:FillBlock(lake.cf * CFrame.new(x, 0, 0), Vector3.new(lake.size.X / strips + 8, lake.size.Y, lake.size.Z), palette.lake) -- overlapping: no seams
				task.wait()
				if not alive() then
					return
				end
			end
		end
		-- the floor of the world, far below; falling rigs are rescued before they land
		local ocean = decor(folder, Vector3.new(2048, 4, 2048), CFrame.new(middle - Vector3.new(0, 200, 0)), def.theme.groundColor, Enum.Material.SmoothPlastic)
		ocean.Name = "Ocean"
		ocean.CanCollide, ocean.CanQuery = true, true

		type Cell = { x: number, z: number, d: number, rise: number, h: number, away: number, steep: boolean }
		local cells: { Cell } = {}
		local pause = LodChunks.pacer(SLICE)
		local pad = track:FindFirstChild("StartPad")
		local start = pad and pad:IsA("BasePart") and pad.Position or middle

		-- the landmark straight ahead comes before the ground: it is the view while that is laid
		local vista = Vistas.at(def.id, start)
		if vista then
			local _, floorY = sampleCell(vista.X, vista.Z, samples)
			local ok, why = pcall(Vistas.build, def.id, root, start, floorY - GROUND_DEPTH)
			if not ok then
				warn(("[Vistas] %s: %s"):format(def.id, tostring(why)))
			end
		end

		local z = minZ
		local across = 0 -- cells in a row
		while z <= maxZ do
			local x = minX
			while x <= maxX do
				local d, floorY = sampleCell(x, z, samples)
				local mountainScale = math.clamp(0.55 + math.noise(x / 600, z / 600, seed) * 1.4, 0.2, 1)
				local rise = MOUNTAIN_MAX * mountainScale * smoothstep((d - RISE_START) / (RISE_END - RISE_START))
				rise = shaped(palette, rise, x, z, seed)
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

				local open = sightCap(start, x, z, h)
				rise = math.max(rise - (h - open), 0) -- lowered hills take the valley's colours
				h = open

				local away = math.sqrt((x - start.X) ^ 2 + (z - start.Z) ^ 2)
				table.insert(cells, { x = x, z = z, d = d, rise = rise, h = h, away = away, steep = false })
				x += CELL
			end
			across = if across == 0 then #cells else across
			z += CELL
			pause()
		end
		for i, c in cells do -- row by row still, so neighbours are easy to find
			local column = (i - 1) % across
			for dz = -1, 1 do
				for dx = math.max(-1, -column), math.min(1, across - 1 - column) do
					local beside = cells[i + dz * across + dx]
					if beside and c.rise > 60 and c.h - beside.h > STEEP then
						c.steep = true
					end
				end
			end
		end

		-- from the start line outwards: whoever is waiting there sees finished ground first
		table.sort(cells, function(a, b)
			return a.away < b.away
		end)
		type Tile = { away: number, cells: { Cell } }
		local tiles: { Tile } = {}
		local tileAt: { [number]: Tile } = {}
		for _, c in cells do
			local key = (c.x // TILE) * 4096 + c.z // TILE
			local tile = tileAt[key]
			if not tile then
				tile = { away = c.away, cells = {} } -- its nearest cell, as those come first
				tileAt[key] = tile
				table.insert(tiles, tile)
			end
			table.insert(tile.cells, c)
		end
		pause()
		local groundPause = LodChunks.pacer(FILL_SLICE)
		local function layGround(from: number, reach: number): number -- returns the next tile to do
			for i = from, #tiles do
				if tiles[i].away > reach then
					return i
				end
				for _, c in tiles[i].cells do
					local material = groundMaterial(palette, c.rise, c.x, c.z, seed)
					local center = Vector3.new(c.x, c.h - BALL_SINK * BALL_R, c.z)
					ball(center, BALL_R, material)
					if c.steep then
						-- a wider ball underneath closes the gap down to the neighbour
						ball(center - Vector3.new(0, 80, 0), BALL_R * 1.3, material)
					end
					groundPause()
					if not alive() then
						return #tiles + 1
					end
				end
			end
			return #tiles + 1
		end
		local nextTile = layGround(1, NEAR_START + 300) -- a little beyond, as hills are wide
		if not alive() then
			return
		end

		local solid = RaycastParams.new()
		solid.FilterType = Enum.RaycastFilterType.Include
		solid.FilterDescendantsInstances = { terrain }
		solid.IgnoreWater = true
		local function groundY(under: Vector3, reach: number): number?
			local hit = workspace:Raycast(under, Vector3.new(0, -reach, 0), solid)
			return hit and hit.Position.Y
		end

		-- the big things that rush past, first because they are the nearest
		local trackside = world.trackside
		if trackside then
			local near: { CFrame }, rest: { CFrame } = {}, {}
			for _, at in Trackside.spots(track, rng) do
				local flat = (at.Position - start) * Vector3.new(1, 0, 1)
				table.insert(flat.Magnitude < NEAR_START and near or rest, at)
			end
			for round, spots in { near, rest } do
				if round == 2 then
					nextTile = layGround(nextTile, math.huge)
					if not alive() then
						return
					end
				end
				local loose = Instance.new("Folder")
				for i, at in spots do
					local middle = (at * CFrame.new(Trackside.MIDDLE, 0, 0)).Position
					local ground = groundY(middle - Vector3.new(0, 20, 0), LEG_MAX)
					if ground then
						local short = middle.Y - LEG_LENGTH - ground
						if short > 0 then -- deep ground: an outcrop comes up to meet the legs
							Kit.pillar(loose, Vector3.new(middle.X, ground - 8, middle.Z), short + 8, 36, def.theme.groundColor, palette.footing)
						end
						task.spawn(trackside, loose, at, rng) -- one broken thing must not stop the rest

						-- marks the place for the sound of it rushing past (SoundController), which
						-- must not depend on what happens to be hidden
						local mark = decor(folder, Vector3.one * 6, CFrame.new(middle), Color3.new(), Enum.Material.SmoothPlastic)
						mark.Name = "PassBy"
						mark.Transparency = 1
						mark.CastShadow = false
					end
					if i % SPOTS_PER_CHUNK == 0 or i == #spots then
						trimShadows(loose, SPOT_SHADOW_GIRTH)
						LodChunks.split(root, loose, FINE, BROAD)
						loose = Instance.new("Folder")
						task.wait()
						if not alive() then
							return
						end
					end
				end
			end
		end
		layGround(nextTile, math.huge)
		if not alive() then
			return
		end

		-- plant props exactly on the finished terrain
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Include
		rayParams.FilterDescendantsInstances = { terrain }
		local placed = 0
		local plots: { [number]: Folder } = {}
		local order: { Folder } = {} -- the same, nearest the start first
		for _, c in cells do
			if placed >= MAX_PROPS then
				break
			end
			local nearFactor = 1 - smoothstep((c.d - 500) / 500) * 0.6 -- denser near the course
			if c.d > PROP_MIN_DIST and c.d < PROP_MAX_DIST and c.rise < 300 and rng:NextNumber() < palette.propChance * nearFactor then
				local px, pz = c.x + rng:NextNumber(-34, 34), c.z + rng:NextNumber(-34, 34)
				local hit = workspace:Raycast(Vector3.new(px, maxY + 900, pz), Vector3.new(0, -3200, 0), rayParams)
				if hit and hit.Material ~= Enum.Material.Water and hit.Material ~= Enum.Material.Glacier then
					placed += 1
					local key = (px // PROP_CELL) * 4096 + pz // PROP_CELL
					local plot = plots[key]
					if not plot then
						plot = Instance.new("Folder")
						plots[key] = plot
						table.insert(order, plot)
					end
					local one = Instance.new("Folder")
					-- landmarks are wide: keep them well back from the road
					if placed % palette.landmarkEvery == 0 and c.d > PROP_MIN_DIST + 50 then
						world.landmark(one, hit.Position, rng)
					else
						world.prop(one, hit.Position, rng)
					end
					if c.d > FAR_PROP then
						thinOut(one)
					end
					trimShadows(one, c.d < SHADOW_NEAR and PROP_SHADOW_GIRTH or math.huge)
					for _, piece in one:GetChildren() do
						piece.Parent = plot
					end
				end
			end
			pause()
			if not alive() then
				return
			end
		end
		for i, plot in order do
			LodChunks.split(root, plot, FINE, BROAD)
			if i % 2 == 0 then
				task.wait()
			end
			if not alive() then
				return
			end
		end

		local perches: { { x: number, z: number, d: number } } = {}
		for _, c in cells do
			local shy = not vista or (Vector3.new(c.x, 0, c.z) - vista * Vector3.new(1, 0, 1)).Magnitude > Vistas.ROOM
			if shy and c.d > 240 and c.d < 520 then
				table.insert(perches, { x = c.x, z = c.z, d = c.d })
			end
		end
		Horizon.Build(root, {
			min = Vector3.new(minX, minY, minZ),
			max = Vector3.new(maxX, maxY, maxZ),
			roadY = function(x, z)
				local _, y = sampleCell(x, z, samples)
				return y
			end,
			groundY = function(at)
				return groundY(Vector3.new(at.X, maxY + 900, at.Z), 3200)
			end,
			perches = perches,
			lobby = LOBBY_POS,
		}, {
			style = def.theme.propStyle,
			ground = def.theme.groundColor,
			haze = palette.haze,
			far = palette.far,
			crafts = palette.crafts,
		}, rng)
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
	scenery.folder.Name ..= "_leaving" -- a new one may need the name before this is all gone
	task.spawn(LodChunks.remove, scenery.folder)
	clearing[id] = true
	task.spawn(function()
		local terrain = workspace.Terrain
		if scenery.lake then
			local size = scenery.lake.size + Vector3.one * 16
			local strips = math.max(math.ceil(size.X / LAKE_STRIP), 1) -- in one go it stalls everybody's game
			for i = 1, strips do
				local x = size.X * ((i - 0.5) / strips - 0.5)
				terrain:FillBlock(scenery.lake.cf * CFrame.new(x, 0, 0), Vector3.new(size.X / strips + 8, size.Y, size.Z), Enum.Material.Air)
				task.wait(wanted[id] and 0 or 0.3)
			end
		end
		for i, fill in scenery.fills do
			terrain:FillBall(fill.at, fill.radius + 8, Enum.Material.Air)
			if wanted[id] then
				if i % FILLS_PER_FRAME == 0 then
					task.wait()
				end
			elseif i % CLEAR_AT_ONCE == 0 then
				task.wait(CLEAR_EVERY)
			end
		end
		clearing[id] = nil
	end)
end

return SceneryGen
