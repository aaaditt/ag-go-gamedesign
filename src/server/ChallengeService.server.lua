--!strict
-- Events: choosing one, laying out its cogs, crates and gates for the player's heat,
-- and checking pickups and gates. Props are only positions here; HeatView draws them
-- for the heat's own racers.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Challenges = require(Shared:WaitForChild("Challenges"))
local Course = require(Shared:WaitForChild("Course"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Bots = require(script.Parent:WaitForChild("Bots"))
local Courses = require(script.Parent:WaitForChild("Courses"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local setChallengeRemote = Instance.new("RemoteEvent")
setChallengeRemote.Name = "SetChallenge"
setChallengeRemote.Parent = remotes
local collectRemote = Instance.new("RemoteEvent")
collectRemote.Name = "CollectProp"
collectRemote.Parent = remotes
local layoutRemote = Instance.new("RemoteEvent") -- everything standing on the course
layoutRemote.Name = "HeatLayout"
layoutRemote.Parent = remotes
local propRemote = Instance.new("RemoteEvent") -- one cog or crate taken, or back
propRemote.Name = "HeatProp"
propRemote.Parent = remotes

type Gate = { pos: Vector3, right: Vector3, ahead: Vector3 }
type Layout = { props: { [string]: Vector3 }, taken: { [string]: boolean }, gates: { Gate } }
local layouts: { [RaceState.Heat]: Layout } = {}

-- ============ laying out ============
workspace:SetAttribute("RoadDay", math.floor(os.time() / 86400)) -- RoadRun lays the stacks by it
local SURFACE = -2.5 -- the line runs 4 studs over the road centre; its top is 1.5 up

-- a spot `side` studs right of the line and `up` studs off the road surface
local function onRoad(line: SplineUtil.Spline, d: number, side: number, up: number): Vector3
	return (RaceLine.across(RaceLine.frameAt(line, d), side, line:CurlAt(d)) * CFrame.new(0, SURFACE + up, 0)).Position
end

-- the first spot at or after `d` where the road is the right way up
local function upright(line: SplineUtil.Spline, d: number): number
	while line:UpAt(d).Y < 0.85 and d < line.total - 100 do
		d += 20
	end
	return d
end

-- brass cogs in short curving lines, so collecting them is a line to drive
local function addCogs(layout: Layout, line: SplineUtil.Spline, count: number)
	local span = line.total - 200
	for i = 1, count do
		local d = 100 + span * (i - 1) / math.max(count - 1, 1)
		layout.props["Cog_" .. i] = onRoad(line, d, math.sin(i * 0.9) * math.min(17, line:HalfAt(d) - 8), 4)
	end
end

-- gadget crates: rows of three across the road; each refills one charge
local function addCrates(layout: Layout, line: SplineUtil.Spline)
	local n = 0
	local d = 420
	while d < line.total - 250 do
		d = upright(line, d)
		local out = math.min(15, line:HalfAt(d) - 8)
		for _, lane in { -out, 0, out } do
			n += 1
			layout.props["Crate_" .. n] = onRoad(line, d, lane, 4)
		end
		d += 560
	end
end

-- where a cannon has the rig: nobody can steer there
local function flightsOf(track: Instance, line: SplineUtil.Spline): { NumberRange }
	local out: { NumberRange } = {}
	for _, part in track:GetDescendants() do
		local flat = part:GetAttribute("CannonFlat")
		if flat and part:IsA("BasePart") then
			local from = line:NearestDist(part.Position)
			table.insert(out, NumberRange.new(from - 20, from + (flat :: number) * (part:GetAttribute("CannonTime") :: number) + 60))
		end
	end
	return out
end

local GATE_APART = 120 -- studs: they alternate sides, and crossing the road takes that long
local function addGates(layout: Layout, line: SplineUtil.Spline, count: number, flights: { NumberRange })
	local span = line.total - 220
	local d = -GATE_APART
	for i = 1, count do
		d = math.max(100 + span * (i - 1) / math.max(count - 1, 1), d + GATE_APART)
		for _ = 1, 3 do -- past one may be the start of the other
			d = upright(line, d)
			for _, flight in flights do
				if d > flight.Min and d < flight.Max then
					d = flight.Max
				end
			end
		end
		d = math.min(d, line.total - 60)
		local frame = RaceLine.frameAt(line, d)
		local lateral = (i % 2 == 0 and 1 or -1) * math.min(15, line:HalfAt(d) - 9) -- alternate sides, clear of the centre line
		local pos = line:PosAt(d) + frame.RightVector * lateral + Vector3.new(0, 1, 0)
		layout.gates[i] = { pos = pos, right = frame.RightVector, ahead = frame.LookVector }
	end
end

-- a fresh layout for a heat: props back, bots on the grid
local function layOut(heat: RaceState.Heat, def: Challenges.ChallengeDef, botCount: number): boolean
	local course = Courses.ensure(heat.courseId)
	local line = course.line
	if not line then
		return false
	end
	local layout: Layout = { props = {}, taken = {}, gates = {} }
	if def.mode == "CogRush" then
		addCogs(layout, line, def.cogCount or 28)
	elseif def.mode == "GateRun" then
		addGates(layout, line, def.gates or 0, flightsOf(course.track, line))
	end
	if def.mode == "GrandRace" or def.mode == "Duel" or def.mode == "Showdown" then
		addCrates(layout, line)
	end
	layouts[heat] = layout
	for member in heat.members do
		layoutRemote:FireClient(member, layout.props, layout.gates)
	end
	Bots.setUp(heat, { count = botCount, cruiseOverride = def.rivalCruise, rivalId = def.rivalId, peaceful = def.mode == "BeatClock" or def.mode == "CogRush" })
	return true
end

-- a group race is the course's Grand Race; bots fill the empty places
local GRID = 8
local guests: { [Player]: string } = {} -- the course a group race brought them to
RaceState.onGroup(function(heat)
	local def = Challenges.byId[heat.courseId .. "_race"]
	local racers = 0
	for player in heat.members do
		racers += 1
		player:SetAttribute("ChallengeId", def.id)
		guests[player] = heat.courseId
	end
	layOut(heat, def, math.max(GRID - racers, 0))
end)

RaceState.onLeave(function(player)
	if player.Parent then
		layoutRemote:FireClient(player, {}, {})
	end
end)
RaceState.onHeatClosed(function(heat)
	layouts[heat] = nil
end)

-- ============ choosing an event ============
-- may this player enter this event, on this course, with this rig?
local function eligible(player: Player, def: Challenges.ChallengeDef?): (boolean, string?)
	if not def or def.trackId ~= Course.idOf(player) then
		return false, "Pick an event first."
	end
	if player:GetAttribute("AdminUnlockAll") then -- admin bypass (docs/15 P16)
		return true, nil
	end
	-- a group race can bring you to a course you haven't opened yet. Its own race stays
	-- open to you while you are there: going again must not be refused at the line
	if guests[player] == def.trackId and def.id == def.trackId .. "_race" then
		return true, nil
	end
	if not Tracks.openTo(def.trackId, (player:GetAttribute("TotalStars") :: number?) or 0) then
		return false, "You haven't opened this course yet. Pick another from the map."
	end
	if not Challenges.rated(def, (player:GetAttribute("Rating") :: number?) or 0) then
		return false, ("This event needs a rig rated %d."):format(def.ratingRequired)
	end
	return true, nil
end

local laying: { [Player]: boolean } = {}
setChallengeRemote.OnServerEvent:Connect(function(player, challengeId)
	local def = typeof(challengeId) == "string" and Challenges.byId[challengeId] or nil
	-- the event is fixed once you launch, and a group race has its own
	if not def or RaceState.isRacing(player) or RaceState.inActiveGroup(player) or not eligible(player, def) then
		return
	end
	player:SetAttribute("ChallengeId", def.id)
	player:SetAttribute("CogCount", 0)
	if laying[player] then
		return
	end
	-- show it once the picking settles; launching lays it out afresh in any case
	laying[player] = true
	task.delay(0.15, function()
		laying[player] = nil
		local latest = Challenges.byId[(player:GetAttribute("ChallengeId") :: string?) or ""]
		if
			RaceState.currentHeat(player)
			and not RaceState.isRacing(player)
			and not RaceState.inActiveGroup(player)
			and eligible(player, latest)
		then
			layOut(RaceState.heatOf(player), latest, latest.bots)
		end
	end)
end)

RaceState.setPreparer(function(player)
	if RaceState.inActiveGroup(player) then
		return true, nil -- the group's grid was laid out for everybody
	end
	local def = Challenges.byId[(player:GetAttribute("ChallengeId") :: string?) or ""]
	local ok, why = eligible(player, def)
	if not ok then
		return false, why
	end
	return layOut(RaceState.heatOf(player), def, def.bots), "The course is still being set up."
end)

-- ============ gates ============
-- A gate counts when the rig's path crosses its plane between the posts. This is the
-- verdict that scores; the client's own is only for instant feedback.
local GATE_GRACE = 3 -- studs wider than drawn: the server sees a slightly late rig
local passed: { [Player]: { [number]: boolean } } = {}
local lastSeen: { [Player]: Vector3 } = {}

RaceState.onLaunch(function(player)
	passed[player] = {}
	lastSeen[player] = nil
	player:SetAttribute("CogCount", 0)
end)

RunService.Heartbeat:Connect(function()
	for player, done in passed do
		local heat = RaceState.currentHeat(player)
		local layout = heat and layouts[heat]
		local run = RaceState.get(player)
		if not (layout and #layout.gates > 0 and run and run.racing) then
			lastSeen[player] = nil
			continue
		end
		local kart = workspace:FindFirstChild(player.Name .. "_Kart")
		local chassis = kart and kart:FindFirstChild("Chassis")
		if not (chassis and chassis:IsA("BasePart")) then
			continue
		end
		local now, before = chassis.Position, lastSeen[player]
		lastSeen[player] = now
		if not before or (now - before).Magnitude > 60 then -- a respawn, not driving
			continue
		end
		for i, gate in layout.gates do
			local a, b = (before - gate.pos):Dot(gate.ahead), (now - gate.pos):Dot(gate.ahead)
			if not done[i] and a < 0 and b >= 0 then
				local off = before:Lerp(now, a / (a - b)) - gate.pos
				if math.abs(off:Dot(gate.right)) <= 7 + GATE_GRACE and math.abs(off.Y) < 20 then
					done[i] = true
					run.gatesPassed += 1
				end
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	passed[p], lastSeen[p], laying[p], guests[p] = nil, nil, nil, nil
end)

-- ============ pickups (client reports, server validates distance) ============
local CRATE_RESPAWN = 4
collectRemote.OnServerEvent:Connect(function(player, propName)
	local heat = RaceState.currentHeat(player)
	local layout = heat and layouts[heat]
	if not (heat and layout and typeof(propName) == "string" and RaceState.isRacing(player)) then
		return
	end
	local pos = layout.props[propName]
	if not pos or layout.taken[propName] then
		return
	end
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if not (chassis and chassis:IsA("BasePart")) or (chassis.Position - pos).Magnitude > 26 then
		return
	end
	local function tell(there: boolean)
		for member in heat.members do
			propRemote:FireClient(member, propName, there)
		end
	end
	layout.taken[propName] = true
	tell(false)
	if propName:sub(1, 4) == "Cog_" then
		player:SetAttribute("CogCount", ((player:GetAttribute("CogCount") :: number?) or 0) + 1)
	else
		local chargeBus = ServerStorage:FindFirstChild("GadgetChargeBus") :: BindableEvent?
		if chargeBus then
			chargeBus:Fire(player)
		end
		task.delay(CRATE_RESPAWN, function()
			if layouts[heat] == layout then
				layout.taken[propName] = nil
				tell(true)
			end
		end)
	end
end)
