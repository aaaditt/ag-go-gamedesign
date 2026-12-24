--!strict
-- The people watching. The server only marks where they stand (attachments tagged CrowdRow,
-- see RoadArtGates); everyone near the camera is made here, borrowed from a pool, and moved
-- with one BulkMoveTo. They turn to follow you, jump as rigs go by, gasp when you are hit
-- and go wild for the good bits.
--
-- Others may listen to: `crowdLevel`(how near 0..1, how excited 0..1), ten times a second,
-- and `crowdCheer`(0..1, where) when a stand gets loud. SoundController does.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local CrowdModel = require(Shared:WaitForChild("CrowdModel"))
local DriveState = require(Shared:WaitForChild("DriveState"))
local Quality = require(Shared:WaitForChild("Quality"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))
local Tracks = require(Shared:WaitForChild("Tracks"))

local player = Players.LocalPlayer

local MOST_FANCY, MOST_LIGHT = 120, 35 -- figures at once
local RANGE_FANCY, RANGE_LIGHT = 330, 210 -- studs from the camera to a row
local STAY = 1.12 -- a row that is out stays until this much further, so none flicker
local NEW_AT_ONCE = 8 -- figures built from scratch per pass, so a full stand costs no hitch
local WAKE = 120 -- studs: a rig this close gets the row on its feet
local PARKED = CFrame.new(0, 40000, 0) -- pooled figures wait out of everybody's sight

local folder = Instance.new("Folder")
folder.Name = "Crowd"
folder.Parent = workspace

type Seat = { place: CFrame, kind: string, flag: boolean, seed: number, index: number, figure: CrowdModel.Figure? }
type Watcher = { row: any, seat: Seat, figure: CrowdModel.Figure, bornAt: number, nextAt: number, yaw: number, hatAt: number, eager: number }
type Row = {
	mark: Attachment,
	at: Vector3,
	seats: { Seat },
	base: number, -- excitement when nothing is going on
	where: string,
	out: boolean,
	away: number,
	heat: number, -- 0 calm, 1 beside themselves
	want: number,
	cheerTo: number,
	cheerUntil: number,
	waveAt: number,
	gaspUntil: number,
	loudAt: number,
	focus: Vector3?,
}
local rows: { [Instance]: Row } = {}
local watchers: { Watcher } = {}
local pool: { [string]: { CrowdModel.Figure } } = {}
local fancy = false

-- ============ rows come and go with their course ============
local function addRow(inst: Instance)
	if not inst:IsA("Attachment") or rows[inst] then
		return
	end
	local count = (inst:GetAttribute("Seats") :: number?) or 0
	local wide = (inst:GetAttribute("Wide") :: number?) or 0
	local world = (inst:GetAttribute("World") :: string?) or "vale"
	local at = inst.WorldCFrame
	-- drawn from the place, so the same people stand there every lap
	local rng = Random.new(math.floor(math.abs(at.X * 7 + at.Y * 3 + at.Z * 13)))
	local seats: { Seat } = {}
	for i = 1, count do
		local x = count > 1 and (i - 1) / (count - 1) * wide - wide / 2 or 0
		local place = at * CFrame.new(x + rng:NextNumber(-0.4, 0.4), 0, rng:NextNumber(-0.3, 0.3))
		seats[i] = { place = place, kind = CrowdModel.pick(world, rng), flag = rng:NextNumber() < 0.22, seed = rng:NextInteger(1, 1000000), index = i, figure = nil }
	end
	rows[inst] = {
		mark = inst,
		at = at.Position,
		seats = seats,
		base = (inst:GetAttribute("Cheer") :: number?) or 0.05,
		where = (inst:GetAttribute("Where") :: string?) or "",
		out = false,
		away = math.huge,
		heat = 0,
		want = 0,
		cheerTo = 0,
		cheerUntil = 0,
		waveAt = 0,
		gaspUntil = 0,
		loudAt = 0,
		focus = nil,
	}
end

local function giveBack(w: Watcher)
	w.seat.figure = nil
	local figure = w.figure
	for _, part in figure.parts do
		part.CFrame = PARKED
	end
	local key = figure.kind
	pool[key] = pool[key] or {}
	table.insert(pool[key], figure)
end

local function dropRow(inst: Instance)
	local row = rows[inst]
	if not row then
		return
	end
	rows[inst] = nil
	for i = #watchers, 1, -1 do
		if watchers[i].row == row then
			giveBack(watchers[i])
			table.remove(watchers, i)
		end
	end
end
CollectionService:GetInstanceAddedSignal("CrowdRow"):Connect(addRow)
CollectionService:GetInstanceRemovedSignal("CrowdRow"):Connect(dropRow)
for _, inst in CollectionService:GetTagged("CrowdRow") do
	addRow(inst)
end

local built = 0
local function seatSomeone(row: Row, seat: Seat): boolean
	local free = pool[seat.kind]
	local figure = free and table.remove(free)
	if not figure then
		if built >= NEW_AT_ONCE then
			return false
		end
		built += 1
		figure = CrowdModel.build(seat.kind, Random.new(seat.seed), seat.flag)
		for _, part in (figure :: CrowdModel.Figure).parts do
			part.CFrame = PARKED
			part.Parent = folder
		end
	end
	local made = figure :: CrowdModel.Figure
	seat.figure = made
	table.insert(watchers, { row = row, seat = seat, figure = made, bornAt = os.clock(), nextAt = 0, yaw = 0, hatAt = 0, eager = 0.75 + (seat.seed % 100) / 200 })
	return true
end

-- a world's figures are let go once another world needs the room
local function trimPool()
	local waiting = 0
	for _, list in pool do
		waiting += #list
	end
	if waiting <= MOST_FANCY then
		return
	end
	for key, list in pool do
		while #list > 12 do
			local figure = table.remove(list) :: CrowdModel.Figure
			for _, part in figure.parts do
				part:Destroy()
			end
		end
		pool[key] = list
	end
end

-- who should be out: the nearest rows first, until there are enough
local near: { Row } = {}
local function chooseRows()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local eye = cam.CFrame.Position
	local range = fancy and RANGE_FANCY or RANGE_LIGHT
	table.clear(near)
	for _, row in rows do
		row.away = (row.at - eye).Magnitude
		if row.away < (row.out and range * STAY or range) then
			table.insert(near, row)
		else
			row.out = false
		end
	end
	table.sort(near, function(a, b)
		return a.away < b.away
	end)
	local room = fancy and MOST_FANCY or MOST_LIGHT
	local every = fancy and 1 or 2 -- a thinner crowd on a phone
	for _, row in near do
		local needs = math.ceil(#row.seats / every)
		row.out = needs <= room
		if row.out then
			room -= needs
		end
	end
	for i = #watchers, 1, -1 do
		local w = watchers[i]
		if not w.row.out or (w.seat.index - 1) % every ~= 0 then
			giveBack(w)
			table.remove(watchers, i)
		end
	end
	built = 0
	for _, row in near do
		if row.out then
			for i = 1, #row.seats, every do
				local seat = row.seats[i]
				if not seat.figure and not seatSomeone(row, seat) then
					return -- the rest next time
				end
			end
		end
	end
end

-- ============ what they are looking at ============
local playing = false
local finale = false -- the last stretch: nobody sits down again
local rigs: { Vector3 } = {}
local mine: Vector3? = nil

local function findRigs()
	table.clear(rigs)
	mine = nil
	local chassis = DriveState.chassis
	if playing and chassis and chassis.Parent then
		mine = chassis.Position
	end
	local bots = workspace:FindFirstChild("Bots")
	for _, bot in bots and bots:GetChildren() or {} do
		local body = bot:FindFirstChild("Chassis")
		if body and body:IsA("BasePart") then
			table.insert(rigs, body.Position)
		end
	end
	local heat = player:GetAttribute("HeatId")
	for _, other in heat and Players:GetPlayers() or {} do
		if other ~= player and other:GetAttribute("HeatId") == heat then
			local kart = workspace:FindFirstChild(other.Name .. "_Kart")
			local body = kart and kart:FindFirstChild("Chassis")
			if body and body:IsA("BasePart") then
				table.insert(rigs, body.Position)
			end
		end
	end
end

local CHEER_GAP = 5 -- seconds before the same row may be heard again just for being passed
local function warmUp(now: number)
	local level, thrill, weight = 0, 0, 0
	local moving = DriveState.phase == "rolling" and DriveState.speed > 18
	for _, row in near do
		if not row.out then
			continue
		end
		local want = row.base
		row.focus = nil
		local nearest = WAKE * 2.2
		for _, at in rigs do
			local d = (at - row.at).Magnitude
			if d < nearest then
				nearest, row.focus = d, at
			end
			if d < WAKE and DriveState.phase == "rolling" then
				want = math.max(want, 0.6 * (1 - d / WAKE) + 0.15)
			end
		end
		if row.where == "podium" then
			row.focus = nil -- they face the winners, whoever else is about
		elseif mine then
			local d = (mine - row.at).Magnitude
			if d < WAKE * 2.6 then
				row.focus = mine -- you are who they came for
			end
			if moving and d < WAKE then
				want = math.max(want, 0.35 + 0.6 * (1 - d / WAKE))
				if d < WAKE * 0.65 and now - row.loudAt > CHEER_GAP and (row.where == "arch" or row.where == "jump" or row.where == "road") then
					row.loudAt = now
					Bus.fire("crowdCheer", 0.45, row.at)
				end
			elseif DriveState.phase == "ready" and d < WAKE then
				want = math.max(want, 0.12 + 0.6 * math.clamp(DriveState.charge, 0, 1)) -- steam building
			end
		end
		if finale then
			want = math.max(want, 0.55)
		end
		if now < row.cheerUntil then
			want = math.max(want, row.cheerTo)
		end
		if now < row.gaspUntil then
			want = 0
		end
		row.want = want
		-- now and then a calm stand amuses itself with a wave
		if #row.seats > 3 and want < 0.3 and now - row.waveAt > 9 and math.random() < 0.02 then
			row.waveAt = now
		end
		local close = math.clamp(1 - row.away / RANGE_FANCY, 0, 1) * #row.seats
		level += close
		thrill += close * row.heat
		weight += close
	end
	Bus.fire("crowdLevel", math.clamp(level / 22, 0, 1), weight > 0 and thrill / weight or 0)
end

-- ============ what they react to ============
local REACH = 300
local function cheer(strength: number, seconds: number, wave: boolean?)
	local now = os.clock()
	local loudest: Row? = nil
	for _, row in near do
		if row.out and row.away < REACH then
			if now >= row.cheerUntil or strength >= row.cheerTo then
				row.cheerTo = strength
			end
			row.cheerUntil = math.max(row.cheerUntil, now + seconds)
			row.gaspUntil = 0
			row.loudAt = now
			if wave and now - row.waveAt > 2 then
				row.waveAt = now + (row.away % 40) / 100
			end
			loudest = loudest or row -- sorted: the first is the nearest
		end
	end
	if loudest then
		Bus.fire("crowdCheer", strength, loudest.at)
	end
end
local function gasp(seconds: number)
	local now = os.clock()
	for _, row in near do
		if row.out and row.away < REACH then
			row.gaspUntil = now + seconds
			row.cheerUntil = 0
		end
	end
end
local function throwHats(share: number)
	local now = os.clock()
	for _, w in watchers do
		if w.figure.hasHat and now - w.hatAt > 3 and math.random() < share then
			w.hatAt = now + math.random() * 0.8
		end
	end
end

Bus.on("launch", function()
	finale = false
	cheer(0.7, 2)
end)
Bus.on("perfectLaunch", function()
	cheer(1, 3, true)
	throwHats(0.5)
end)
Bus.on("overtook", function()
	cheer(0.85, 1.8)
end)
Bus.on("gadgetUsed", function()
	cheer(0.5, 1.2)
end)
local leftGroundAt = 0
Bus.on("airborne", function()
	leftGroundAt = os.clock()
end)
Bus.on("landed", function()
	local air = os.clock() - leftGroundAt
	if leftGroundAt > 0 and air > 0.8 and air < 8 then
		cheer(math.clamp(0.6 + air * 0.15, 0, 1), 2)
		throwHats(0.3)
	end
	leftGroundAt = 0
end)
Bus.on("trickLanded", function(count: number)
	cheer(math.min(0.6 + count * 0.15, 1), 2)
end)
Bus.on("playerFrozen", function(seconds: number?)
	gasp(math.clamp(seconds or 1, 0.8, 1.6))
end)
Bus.on("finalStretch", function()
	finale = true
end)
Bus.on("reset", function()
	finale = false
	leftGroundAt = 0
end)
Bus.on("podiumWinner", function()
	cheer(1, 7, true)
	throwHats(0.8)
end)

-- A crash has no event of its own: it is losing a lot of speed all at once. Being caught by
-- a gadget looks the same, and deserves the same.
local lastSpeed = 0
local function watchCrash()
	local speed = DriveState.phase == "rolling" and DriveState.speed or 0
	if DriveState.phase == "rolling" and lastSpeed - speed > 26 then
		gasp(1.1)
	end
	lastSpeed = speed
end

-- ============ confetti cannons and balloons ============
local PAPER = "rbxasset://textures/ui/LuaApp/graphic/gr-white-tile.png"
local COLORS = { Color3.fromRGB(240, 98, 72), Color3.fromRGB(236, 178, 58), Color3.fromRGB(38, 142, 136), Color3.fromRGB(250, 238, 212) }
local function loadCannon(mouth: Attachment)
	for i, color in COLORS do
		local streamer = i % 2 == 0 -- half of them are long ribbons
		local e = Instance.new("ParticleEmitter")
		e.Name = "Paper"
		e.Texture = PAPER
		e.Color = ColorSequence.new(color)
		e.Size = NumberSequence.new(streamer and 0.9 or 0.55)
		e.Squash = NumberSequence.new(streamer and 1.6 or 0)
		e.Lifetime = NumberRange.new(2.6, 4.4)
		e.Speed = NumberRange.new(38, 74)
		e.SpreadAngle = Vector2.new(20, 20)
		e.Acceleration = Vector3.new(0, -17, 0)
		e.Drag = 1.7
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-280, 280)
		e.LightInfluence = 0.3
		e.EmissionDirection = Enum.NormalId.Top
		e.Rate = 0 -- only ever fired by hand
		e.Parent = mouth
	end
end
local function fireCannons()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	for _, mouth in CollectionService:GetTagged("ConfettiCannon") do
		if mouth:IsA("Attachment") and (mouth.WorldPosition - cam.CFrame.Position).Magnitude < 260 then
			if not mouth:FindFirstChild("Paper") then
				loadCannon(mouth)
			end
			for _, e in mouth:GetChildren() do
				if e:IsA("ParticleEmitter") then
					e:Emit(fancy and 26 or 9)
				end
			end
		end
	end
end
Bus.on("confetti", fireCannons)

type Balloon = { part: BasePart, from: Vector3, startAt: number, speed: number, sway: number }
local BALLOONS, FLIGHT = 14, 8
local balloons: { Balloon } = {}
local function releaseBalloons()
	if not fancy then
		return
	end
	if #balloons == 0 then
		for i = 1, BALLOONS do
			local p = Instance.new("Part")
			p.Name = "Balloon"
			p.Anchored = true
			p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
			p.Size = Vector3.new(2.6, 3.2, 2.6)
			p.Color = COLORS[i % #COLORS + 1]
			p.Material = Enum.Material.SmoothPlastic
			p.Reflectance = 0.08
			p.CFrame = PARKED
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
			p.Parent = folder
			balloons[i] = { part = p, from = Vector3.zero, startAt = 0, speed = 1, sway = 0 }
		end
	end
	local stands: { Row } = {}
	for _, row in near do
		if row.where == "finish" and row.out then
			table.insert(stands, row)
		end
	end
	if #stands == 0 then
		return
	end
	local now = os.clock()
	for i, b in balloons do
		local row = stands[i % #stands + 1]
		local seat = row.seats[math.random(#row.seats)]
		b.from = seat.place.Position + Vector3.new(0, 1, 0) -- out from between them
		b.startAt = now + math.random() * 1.2
		b.speed = 9 + math.random() * 7
		b.sway = math.random() * 6
	end
end

Bus.on("finished", function(_t: number, _place: number?, good: boolean, success: boolean)
	finale = false
	if not success then
		cheer(0.3, 1.5) -- a kind clap for trying
		return
	end
	cheer(good and 1 or 0.6, good and 8 or 3, good)
	fireCannons()
	if good then
		throwHats(0.7)
		releaseBalloons()
		task.delay(0.9, fireCannons)
	end
end)

-- ============ places of their own along the course ============
-- Built here, not on the server: ledges on the bare straights, and a balloon beside each
-- jump with the best view of the landing.
local perches: Folder? = nil
local perchesOf = ""
local perchRun = 0 -- A, B and back to A leaves two builds of A under way

local function part(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, parent: Instance, shape: any?): BasePart
	local p = Instance.new("Part")
	p.Name = "Perch"
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end
local function markRow(on: BasePart, at: CFrame, seats: number, wide: number, world: string, where: string)
	local row = Instance.new("Attachment")
	row.Name = "CrowdRow"
	row:SetAttribute("Seats", seats)
	row:SetAttribute("Wide", wide)
	row:SetAttribute("World", world)
	row:SetAttribute("Where", where)
	row.Parent = on
	row.WorldCFrame = at
	CollectionService:AddTag(row, "CrowdRow")
end

-- the road's surface at distance d, level, facing along the course
local function levelAt(line: SplineUtil.Spline, d: number): CFrame
	local ahead = line:TangentAt(d) * Vector3.new(1, 0, 1)
	local flat = ahead.Magnitude > 0.05 and ahead.Unit or Vector3.zAxis
	return CFrame.lookAlong(line:PosAt(d) - Vector3.new(0, RaceLine.HEIGHT - 1.5, 0), flat)
end

-- does any other stretch of the course come close to this?
local function clearOfRoad(line: SplineUtil.Spline, at: Vector3, d: number, radius: number): boolean
	for i, sample in line.samples do
		if math.abs(line.cumDist[i] - d) > 110 then
			local to = sample - at
			if math.abs(to.Y) < 70 and to.X * to.X + to.Z * to.Z < radius * radius then
				return false
			end
		end
	end
	return true
end

local function buildLedge(line: SplineUtil.Spline, d: number, side: number, def: Tracks.TrackDef, into: Folder)
	local at = levelAt(line, d) * CFrame.new(side * 35.8, 3, 0)
	local theme = def.theme
	local deck = part(Vector3.new(5.6, 0.8, 15), at * CFrame.new(0, -0.4, 0), Color3.fromRGB(150, 108, 68), Enum.Material.WoodPlanks, into)
	part(Vector3.new(0.3, 2.4, 15), at * CFrame.new(side * -2.9, -1.4, 0), theme.railColor, Enum.Material.Fabric, into)
	for _, z in { -5.5, 5.5 } do
		local from, to = at * Vector3.new(side * 1.5, -0.8, z), at * Vector3.new(side * -6, -7, z)
		part(Vector3.new(0.9, 0.9, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to), Color3.fromRGB(104, 70, 44), Enum.Material.Wood, into)
	end
	markRow(deck, at * CFrame.Angles(0, side * math.pi / 2, 0), 5, 12.5, theme.propStyle, "road")
end

local function buildBalloon(line: SplineUtil.Spline, d: number, side: number, def: Tracks.TrackDef, into: Folder)
	local at = levelAt(line, d) * CFrame.new(side * 50, 8, 0)
	local theme = def.theme
	local deck = part(Vector3.new(7, 2.6, 7), at * CFrame.new(0, -1.1, 0), Color3.fromRGB(162, 116, 70), Enum.Material.WoodPlanks, into)
	part(Vector3.new(7.6, 0.6, 7.6), at * CFrame.new(0, 0.3, 0), Color3.fromRGB(222, 170, 72), Enum.Material.Metal, into)
	part(Vector3.one * 21, at * CFrame.new(0, 24, 0), theme.railColor, Enum.Material.Fabric, into, Enum.PartType.Ball)
	part(Vector3.new(3.4, 21.7, 21.7), at * CFrame.new(0, 24, 0), Color3.fromRGB(250, 238, 212), Enum.Material.Fabric, into, Enum.PartType.Cylinder)
	for _, x in { -3, 3 } do
		part(Vector3.new(0.25, 15, 0.25), at * CFrame.new(x, 7.5, 0), Color3.fromRGB(250, 238, 212), Enum.Material.Fabric, into)
	end
	markRow(deck, at * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, side * math.pi / 2, 0), 3, 4.6, theme.propStyle, "jump")
end

local function clearPerches()
	perchRun += 1
	perchesOf = ""
	if perches then
		perches:Destroy()
		perches = nil
	end
end

local LEDGE_GAP = 105 -- studs between one lot of people and the next
type Site = { d: number, side: number, at: Vector3 }
local function buildPerches()
	if not playing then
		return
	end
	local id = Course.idOf(player)
	if perchesOf == id then
		return
	end
	clearPerches()
	perchesOf = id
	local mine = perchRun
	local track = Course.waitFor(id, 40)
	if not track or perchRun ~= mine then
		return
	end
	local def = Tracks.byId[id]
	local line = RaceLine.fromTrack(track)
	if not (def and line) then
		return
	end
	local into = Instance.new("Folder")
	into.Name = "Perches"

	local gaps: { number } = {}
	for _, gap in track:GetChildren() do
		if gap.Name == "GapMarker" and gap:IsA("BasePart") then
			local d = line:NearestDist(gap.Position)
			table.insert(gaps, d)
			local over = d + 45 -- just past where most rigs come down
			for _, side in { 1, -1 } do
				local at = (levelAt(line, over) * CFrame.new(side * 50, 8, 0)).Position
				if over < line.total - 60 and clearOfRoad(line, at, over, 52) then
					buildBalloon(line, over, side, def, into)
					break
				end
			end
		end
	end
	task.wait()

	-- straight, upright, away from jumps: no turn signs to stand behind, no loops
	local function bare(d: number): boolean
		for _, gap in gaps do
			if math.abs(gap - d) < LEDGE_GAP then
				return false
			end
		end
		local here = line:TangentAt(d)
		for _, step in { -40, -20, 20, 40 } do
			if line:TangentAt(d + step):Dot(here) < 0.975 or line:UpAt(d + step).Y < 0.93 then
				return false
			end
		end
		return here.Y < 0.03 and here.Y > -0.32
	end
	local side = 1
	local found: { Site } = {}
	for d = 220, line.total - 200, 24 do
		if bare(d) then
			for _ = 1, 2 do
				side = -side
				local at = (levelAt(line, d) * CFrame.new(side * 35.8, 3, 0)).Position
				if clearOfRoad(line, at, d, 42) then
					table.insert(found, { d = d, side = side, at = at })
					break
				end
			end
		end
	end
	if perchRun ~= mine then
		into:Destroy() -- they moved on while we were building
		return
	end
	into.Parent = folder
	perches = into

	-- Ledges follow as you go. The arches they must keep away from are only here while you
	-- are near them (Lod.client), and a course just loaded is still being decorated.
	task.wait(4)
	while perchesOf == id and perches == into do
		local cam = workspace.CurrentCamera
		local eye = cam and cam.CFrame.Position or Vector3.zero
		local reach = fancy and 800 or 400
		for i = #found, 1, -1 do
			local site = found[i]
			if (site.at - eye).Magnitude > reach then
				continue
			end
			table.remove(found, i)
			local alone = true
			for _, row in rows do
				if (row.at - site.at).Magnitude < LEDGE_GAP then
					alone = false
					break
				end
			end
			if alone then
				buildLedge(line, site.d, site.side, def, into)
			end
		end
		task.wait(0.5)
	end
end

Bus.on("playMode", function(on: boolean)
	playing = on
	if on then
		buildPerches()
	else
		clearPerches()
	end
end)
player:GetAttributeChangedSignal("CourseId"):Connect(buildPerches)

-- ============ every frame ============
local movedParts: { BasePart } = {}
local movedTo: { CFrame } = {}
local pose: CrowdModel.Pose = { yaw = 0, lean = 0, roll = 0, headYaw = 0, headPitch = 0, hop = 0, left = 0, right = 0, hat = 0, hatSpin = 0 }
local HAT_TIME = 1.5
local TURN, HEAD = math.rad(65), math.rad(40)

local function animate(w: Watcher, now: number, dt: number)
	local row: Row = w.row
	local seat = w.seat
	local phase = seat.seed % 628 / 100
	local e = math.clamp(row.heat * w.eager * 1.15, 0, 1)

	-- look at the race; the body turns some of the way and the head the rest
	local want, up = 0, 0
	if row.focus then
		local to = seat.place:PointToObjectSpace(row.focus)
		want = math.atan2(-to.X, -to.Z)
		up = math.atan2(to.Y - 4, math.max(Vector2.new(to.X, to.Z).Magnitude, 1))
	end
	want = math.clamp(want, -TURN - HEAD, TURN + HEAD)
	w.yaw += (want - w.yaw) * (1 - math.exp(-7 * dt))
	pose.yaw = math.clamp(w.yaw, -TURN, TURN)
	pose.headYaw = math.clamp(w.yaw - pose.yaw, -HEAD, HEAD)
	pose.headPitch = math.clamp(up, -0.4, 0.5)

	-- calm: a slow sway, and a wave to a friend now and then
	pose.roll = math.sin(now * 1.4 + phase) * 0.05
	pose.lean = 0
	pose.hop = 0
	local calm = 0.25 + math.sin(now * 1.1 + phase) * 0.08
	pose.left, pose.right = calm, calm
	if math.sin(now * 0.45 + phase * 3) > 0.93 then
		pose.right = 2.5 + math.sin(now * 9) * 0.3
	end
	if e > 0.12 then -- jumping about
		local beat = now * (7 + w.eager * 2) + phase
		pose.hop = math.abs(math.sin(beat * 0.5)) * 1.5 * e
		local lift = math.clamp(e * 1.7, 0, 1)
		pose.left += (2.55 + math.sin(beat) * 0.35 - pose.left) * lift
		pose.right += (2.55 + math.sin(beat + 1.7) * 0.35 - pose.right) * lift
		pose.roll += math.sin(beat * 0.5 + 1) * 0.12 * e
	end
	local since = now - row.waveAt - seat.index * 0.13
	if since > 0 and since < 0.75 then -- a wave runs along the row
		local bump = math.sin(since / 0.75 * math.pi)
		pose.hop = math.max(pose.hop, 1.3 * bump)
		pose.left += (2.9 - pose.left) * bump
		pose.right += (2.9 - pose.right) * bump
	end
	if now < row.gaspUntil then -- hands to the face, leaning back, dead still
		pose.hop, pose.roll = 0, 0
		pose.lean = 0.16
		pose.left, pose.right = 2.05, 2.05
	end

	pose.hat, pose.hatSpin = 0, 0
	local thrown = (now - w.hatAt) / HAT_TIME
	if thrown > 0 and thrown < 1 then
		pose.hat = 4 * 8 * thrown * (1 - thrown)
		pose.hatSpin = thrown * 4 * math.pi
	end
	-- a newcomer climbs up from behind the boards rather than appearing
	local climb = math.clamp((now - w.bornAt) / 0.4, 0, 1)
	pose.hop -= 6 * (1 - climb) * (1 - climb)
	CrowdModel.pose(w.figure, seat.place, pose, movedParts, movedTo)
end

task.spawn(Quality.watch, function(on: boolean)
	fancy = on
end)

local sinceChoose, sinceWarm, frame = 1, 0, 0
RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local now = os.clock()
	sinceChoose += dt
	sinceWarm += dt
	if sinceChoose >= 0.25 then
		sinceChoose = 0
		chooseRows()
		trimPool()
	end
	if sinceWarm >= 0.1 then
		sinceWarm = 0
		if #watchers > 0 or playing then
			findRigs()
			warmUp(now)
			watchCrash()
		end
	end
	for _, row in near do
		local rate = row.want > row.heat and 7 or 1.6
		row.heat += (row.want - row.heat) * (1 - math.exp(-rate * dt))
	end

	table.clear(movedParts)
	table.clear(movedTo)
	frame += 1
	local eye, look = cam.CFrame.Position, cam.CFrame.LookVector
	for i, w in watchers do
		if now < w.nextAt then
			continue
		end
		local row: Row = w.row
		local to = w.seat.place.Position - eye
		local away = to.Magnitude
		if away > 25 and to:Dot(look) < away * 0.1 and now - w.bornAt > 0.5 then
			w.nextAt = now + 0.1 -- behind the camera
			continue
		end
		-- lively and close moves at 30 a second, the rest less; spread over the frames
		local gap = 1 / 12
		if away < 130 and (row.heat > 0.12 or now - w.bornAt < 0.5) then
			gap = 1 / 32
		elseif away > 200 then
			gap = 1 / 8
		end
		w.nextAt = now + gap * (0.85 + (i + frame) % 4 * 0.1)
		animate(w, now, gap)
	end
	for _, b in balloons do
		local t = now - b.startAt
		if b.startAt > 0 and t > 0 then
			table.insert(movedParts, b.part)
			if t > FLIGHT then
				b.startAt = 0
				table.insert(movedTo, PARKED)
			else
				local drift = Vector3.new(math.sin(t * 1.1 + b.sway) * 2.5, t * b.speed, math.cos(t * 0.9 + b.sway) * 2.5)
				table.insert(movedTo, CFrame.new(b.from + drift) * CFrame.Angles(math.sin(t * 1.3 + b.sway) * 0.12, 0, 0))
			end
		end
	end
	if #movedParts > 0 then
		workspace:BulkMoveTo(movedParts, movedTo, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
