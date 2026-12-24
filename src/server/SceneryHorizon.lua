--!strict
-- What fills the distance around a course: the plain, far ridges and slow balloons,
-- airships and floating islands. All of it keeps well away from the road.

local Kit = require(script.Parent:WaitForChild("SceneryKit"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))

local decor, ellipsoid = Kit.decor, Kit.ellipsoid
local rgb = Color3.fromRGB
local PLASTIC = Enum.Material.SmoothPlastic

local FLOOR_Y = -200 -- the "Ocean" part's height
local TILE = 2048 -- the largest a part can be
local RIDGES = 21
local CRAFTS = 5
local CRAFT_APART = 420 -- so two circles never meet
local CRAFT_ROAD_CLEAR = 170 -- a drifting craft never comes nearer to the road

export type Look = {
	style: string,
	ground: Color3,
	haze: Color3, -- what distance fades towards
	far: Color3, -- the ridges
	crafts: { string },
}
export type Area = {
	min: Vector3, -- the ground that has terrain
	max: Vector3,
	roadY: (number, number) -> number, -- height of the road nearest to x, z
	groundY: (Vector3) -> number?, -- height of the terrain under a point
	perches: { { x: number, z: number, d: number } }, -- places over open ground, `d` from the road
	lobby: Vector3,
}

-- one flat triangle, out of two wedges
local function facet(folder: Folder, a: Vector3, b: Vector3, c: Vector3, color: Color3)
	local ab, ac, bc = b - a, c - a, c - b
	-- `a` goes opposite the longest side
	if ab.Magnitude > ac.Magnitude and ab.Magnitude > bc.Magnitude then
		a, c = c, a
	elseif ac.Magnitude > bc.Magnitude then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local tall = math.abs(ab:Dot(up))
	for i, side in { ab, ac } do
		local flip = i == 1 and 1 or -1
		local w = Instance.new("WedgePart")
		w.Name = "Facet"
		w.Anchored = true
		w.CanCollide, w.CanQuery, w.CanTouch = false, false, false
		w.Material = PLASTIC
		w.Color = color
		w.Size = Vector3.new(6, tall, math.abs(side:Dot(back)))
		w.CFrame = CFrame.fromMatrix(a + side / 2, right * flip, up, back * flip)
		w.Parent = folder
	end
end

-- A mountain with a broken crest and shoulders, seen only from the course (-Z of `cf`).
-- Faces turned to the left are lighter, which is what makes it read as rock at this range.
local CREST = { 0.3, 0.86, 1, 0.55, 0.24 }
local function massif(folder: Folder, cf: CFrame, rng: Random, wide: number, rise: number, foot: number, color: Color3, snow: Color3?)
	local rows: { { Vector3 } } = { {}, {}, {} }
	local mirrored = rng:NextNumber() < 0.5
	for i = 1, 5 do
		local x = (i - 3) / 4 * wide
		local high = CREST[mirrored and 6 - i or i] * rng:NextNumber(0.85, 1.1) * rise
		local off = rng:NextNumber(-0.07, 0.07) * wide
		rows[1][i] = cf * Vector3.new(x + off, high, 90)
		-- shoulders: every other one a spur that comes forward
		local spur = i % 2 == 0
		rows[2][i] = cf * Vector3.new(x * 1.12 - off * 0.5, high * (spur and 0.62 or 0.42), spur and -110 or -10)
		rows[3][i] = cf * Vector3.new(x * 1.3, foot, spur and -320 or -230)
	end
	for r = 1, 2 do
		for i = 1, 4 do
			local a, b, c, d = rows[r][i], rows[r][i + 1], rows[r + 1][i], rows[r + 1][i + 1]
			local pairsOf = (i + r) % 2 == 0 and { { a, b, c }, { b, d, c } } or { { a, b, d }, { a, d, c } }
			for _, t in pairsOf do
				local normal = (t[2] - t[1]):Cross(t[3] - t[1]).Unit
				local lit = math.abs(normal.Y) * 0.25 + (normal:Dot(cf.RightVector) * (normal.Y < 0 and -1 or 1)) * 0.45
				local base = r == 1 and snow or color
				facet(folder, t[1], t[2], t[3], lit > 0 and base:Lerp(rgb(255, 250, 240), math.min(lit, 0.4) * 0.6) or base:Lerp(rgb(40, 44, 84), math.min(-lit, 0.4) * 0.7))
			end
		end
	end
end

-- `cf` looks at the course from outside, at the height of the road nearby
local function ridge(folder: Folder, cf: CFrame, rng: Random, look: Look)
	local color = Kit.tint(rng, look.far:Lerp(look.haze, rng:NextNumber(0, 0.3)), 0.04)
	local wide = rng:NextNumber(780, 1220)
	local rise = rng:NextNumber(280, 560) -- how far it stands above the road
	local foot = FLOOR_Y - cf.Y
	if look.style == "kiln" then -- buttes: a stout one, a tall one and a needle, never one long wall
		local first = rng:NextInteger(0, 1) * 2 - 1
		local warm = color:Lerp(rgb(214, 126, 82), 0.35)
		for k, b in { { 0, 0.62, 0.42 }, { 0.36, 1, 0.24 }, { -0.4, 0.8, 0.11 } } do
			local top, w = rise * b[2] * rng:NextNumber(0.85, 1.1), wide * b[3]
			local butte = cf * CFrame.new(first * b[1] * wide, 0, k * 40 - 60)
			decor(folder, Vector3.new(top - foot, w, w), butte * CFrame.new(0, (top + foot) / 2, 0) * Kit.UP, k == 2 and warm or color, PLASTIC, Kit.CYL)
			if k < 3 then -- a paler layer of rock round it
				decor(folder, Vector3.new(top * 0.16, w + 10, w + 10), butte * CFrame.new(0, top * 0.7, 0) * Kit.UP, color:Lerp(rgb(255, 214, 168), 0.4), PLASTIC, Kit.CYL)
			end
		end
		-- fallen stone round the foot of all three
		ellipsoid(folder, Vector3.new(wide * 1.3, rise * 0.7, 560), cf * CFrame.new(0, -rise * 0.05, 0), color:Lerp(rgb(150, 78, 60), 0.25), PLASTIC)
	elseif look.style == "lantern" then -- sharp peaks with snow on top
		massif(folder, cf, rng, wide * 1.15, rise * 1.2, math.max(foot, -900), color, color:Lerp(rgb(214, 226, 250), 0.62))
	elseif look.style == "reef" then -- sea stacks
		for k = -1, 1 do
			local top = rise * rng:NextNumber(0.45, 1)
			local w = rng:NextNumber(130, 250)
			local stack = cf * CFrame.new(k * wide * 0.32, (top + foot) / 2, rng:NextNumber(-60, 60)) * CFrame.Angles(0, 0, rng:NextNumber(-0.05, 0.05))
			decor(folder, Vector3.new(top - foot, w, w), stack * Kit.UP, color, PLASTIC, Kit.CYL)
		end
	else -- round downs, one behind the other, and here and there a real mountain behind
		if rng:NextNumber() < 0.4 then
			massif(folder, cf * CFrame.new(0, 0, 330), rng, wide * 1.1, rise * 1.5, math.max(foot, -900), color:Lerp(rgb(120, 140, 176), 0.35):Lerp(look.haze, 0.2))
		end
		for k = 0, 1 do
			local tall = math.min(2000, 1300 + rise)
			local down = cf * CFrame.new((k - 0.5) * wide * 0.8, rise * (1 - k * 0.35) - tall / 2, -k * 110)
			ellipsoid(folder, Vector3.new(wide * 1.25, tall, 380), down, color:Lerp(look.haze, k * 0.14), PLASTIC)
		end
	end
end

-- Each craft is built nose towards -Z and returns its main body
local function balloon(folder: Folder, cf: CFrame, rng: Random): BasePart
	local coats = { rgb(222, 92, 66), rgb(38, 142, 136), rgb(222, 170, 72) }
	local coat = coats[rng:NextInteger(1, 3)]
	local cream = rgb(255, 244, 220)
	local wood = rgb(132, 92, 60)
	local body = ellipsoid(folder, Vector3.new(46, 52, 46), cf, coat, Enum.Material.Fabric)
	ellipsoid(folder, Vector3.new(47, 53, 15), cf, cream, Enum.Material.Fabric)
	ellipsoid(folder, Vector3.new(15, 53, 47), cf, cream, Enum.Material.Fabric)
	decor(folder, Vector3.new(7, 15, 15), cf * CFrame.new(0, -26, 0) * Kit.UP, coat, Enum.Material.Fabric, Kit.CYL)
	decor(folder, Vector3.new(3, 4, 3), cf * CFrame.new(0, -31, 0), rgb(255, 178, 84), Enum.Material.Neon)
	for _, x in { -4, 4 } do
		decor(folder, Vector3.new(0.4, 14, 0.4), cf * CFrame.new(x, -35, 0), wood, Enum.Material.Wood)
	end
	decor(folder, Vector3.new(10, 7, 10), cf * CFrame.new(0, -44, 0), wood, Enum.Material.WoodPlanks)
	return body
end

local function airship(folder: Folder, cf: CFrame, rng: Random): BasePart
	local coats = { rgb(236, 206, 158), rgb(204, 98, 62), rgb(84, 110, 150) }
	local coat = coats[rng:NextInteger(1, 3)]
	local brass = rgb(222, 170, 72)
	local alongZ = CFrame.Angles(0, math.rad(90), 0)
	local body = ellipsoid(folder, Vector3.new(34, 34, 110), cf, coat, Enum.Material.Fabric)
	for _, z in { -24, 24 } do
		decor(folder, Vector3.new(3, 31.5, 31.5), cf * CFrame.new(0, 0, z) * alongZ, brass, Enum.Material.Metal, Kit.CYL)
	end
	decor(folder, Vector3.new(2, 40, 18), cf * CFrame.new(0, 0, 46), rgb(52, 62, 92), Enum.Material.Fabric)
	decor(folder, Vector3.new(40, 2, 18), cf * CFrame.new(0, 0, 46), rgb(52, 62, 92), Enum.Material.Fabric)
	decor(folder, Vector3.new(10, 8, 34), cf * CFrame.new(0, -20, -4), rgb(132, 92, 60), Enum.Material.WoodPlanks)
	decor(folder, Vector3.new(10.4, 2.4, 26), cf * CFrame.new(0, -19, -5), rgb(255, 206, 130), Enum.Material.Neon)
	decor(folder, Vector3.new(1, 13, 13), cf * CFrame.new(0, -20, 14) * alongZ, brass, Enum.Material.Metal, Kit.CYL)
	return body
end

local function island(folder: Folder, cf: CFrame, look: Look)
	local rock = look.far:Lerp(rgb(70, 56, 80), 0.45)
	ellipsoid(folder, Vector3.new(84, 46, 68), cf, rock, Enum.Material.Slate)
	ellipsoid(folder, Vector3.new(44, 78, 38), cf * CFrame.new(4, -22, 0), rock, Enum.Material.Slate)
	ellipsoid(folder, Vector3.new(90, 20, 74), cf * CFrame.new(0, 14, 0), look.ground:Lerp(look.haze, 0.35), Enum.Material.Grass)
	decor(folder, Vector3.new(16, 18, 14), cf * CFrame.new(-10, 30, 0), rgb(250, 238, 212), Enum.Material.WoodPlanks)
	Kit.gable(folder, cf * CFrame.new(-10, 39, 0), 19, 20, 11, rgb(204, 88, 58), Enum.Material.WoodPlanks)
	decor(folder, Vector3.one * 22, cf * CFrame.new(16, 33, 6), look.haze:Lerp(look.far, 0.4), Enum.Material.Grass, Kit.BALL)
end

local SceneryHorizon = {}

-- `parent` is where the finished horizon goes, as one chunk (see LodChunks)
function SceneryHorizon.Build(parent: Folder, area: Area, look: Look, rng: Random)
	-- one model that is always sent whole: scenery this far off would otherwise be
	-- the first thing streaming leaves out
	local model = Instance.new("Model")
	model.Name = "Horizon"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local folder = Instance.new("Folder")
	folder.Parent = model

	local mid = (area.min + area.max) / 2 * Vector3.new(1, 0, 1)
	local half = (area.max - area.min) / 2
	-- a point `out` studs beyond the terrain, in direction `a`
	local function beyond(a: number, out: number): Vector3
		local x, z = math.cos(a), math.sin(a)
		local reach = 1 / math.max(math.abs(x) / half.X, math.abs(z) / half.Z)
		return mid + Vector3.new(x, 0, z) * (reach + out)
	end
	local function nearLobby(at: Vector3, room: number): boolean
		return Vector2.new(at.X - area.lobby.X, at.Z - area.lobby.Z).Magnitude < room
	end

	for x = -1, 1 do
		for z = -1, 1 do
			if x ~= 0 or z ~= 0 then -- the middle one is the Ocean part
				decor(folder, Vector3.new(TILE, 4, TILE), CFrame.new(mid + Vector3.new(x * TILE, FLOOR_Y, z * TILE)), look.ground:Lerp(look.far, 0.35), PLASTIC)
			end
		end
	end

	for i = 1, RIDGES do
		local at = beyond((i + rng:NextNumber(-0.3, 0.3)) / RIDGES * math.pi * 2, rng:NextNumber(300, 680))
		if not nearLobby(at, 950) then
			at += Vector3.new(0, area.roadY(at.X, at.Z), 0)
			ridge(folder, CFrame.lookAt(at, Vector3.new(mid.X, at.Y, mid.Z)), rng, look)
		end
	end
	local centres: { Vector3 } = {}
	for _ = 1, 60 do
		if #centres >= CRAFTS or #area.perches == 0 then
			break
		end
		local perch = area.perches[rng:NextInteger(1, #area.perches)]
		local circle = math.min(perch.d - CRAFT_ROAD_CLEAR, 150)
		local centre = Vector3.new(perch.x, 0, perch.z)
		local alone = true
		for _, other in centres do
			alone = alone and (other - centre).Magnitude > CRAFT_APART
		end
		if circle >= 60 and alone and not nearLobby(centre, 700) then
			-- above everything it will pass over
			local y = area.roadY(perch.x, perch.z)
			for k = 0, 7 do
				local under = CFrame.new(centre) * CFrame.Angles(0, k * math.pi / 4, 0) * CFrame.new(circle, 0, 0)
				y = math.max(y, (area.groundY(under.Position) or y) + 95)
			end
			table.insert(centres, centre)
			local kind = look.crafts[(#centres - 1) % #look.crafts + 1]
			local cf = CFrame.new(centre + Vector3.new(0, y + rng:NextNumber(0, 60), 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
			if kind == "island" then
				island(folder, cf, look)
			else
				local build = balloon
				if kind == "airship" then
					build = airship
				end
				local hangar = Instance.new("Folder")
				local body = build(hangar, cf * CFrame.new(circle, 0, 0), rng)
				local others: { BasePart } = {}
				for _, p in hangar:GetChildren() do
					if p ~= body then
						table.insert(others, p :: BasePart)
					end
				end
				-- turning about a point off to its left carries it round in a wide circle
				body.PivotOffset = CFrame.new(-circle, 0, 0)
				Kit.spinner(folder, body, others, Vector3.yAxis, 8 / circle)
				hangar:Destroy()
			end
		end
	end

	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CastShadow = false -- far beyond the reach of shadows
		end
	end
	LodChunks.send(parent, model, "Far")
end

return SceneryHorizon
