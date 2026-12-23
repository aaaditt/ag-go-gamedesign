--!strict
-- Event selection, course props (cogs, gates, gadget crates), bot grid setup
-- per event, and pickup validation.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Challenges = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Challenges"))
local SplineUtil = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SplineUtil"))
local RaceLine = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RaceLine"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local setChallengeRemote = Instance.new("RemoteEvent")
setChallengeRemote.Name = "SetChallenge"
setChallengeRemote.Parent = remotes

local collectRemote = Instance.new("RemoteEvent")
collectRemote.Name = "CollectProp"
collectRemote.Parent = remotes

-- AIService consumes this to (re)configure the bot grid per challenge
local botConfigBus = Instance.new("BindableEvent")
botConfigBus.Name = "BotConfigBus"
botConfigBus.Parent = ServerStorage

-- ============ racing line (for prop placement) ============
local function buildSpline(): SplineUtil.Spline?
	return RaceLine.fromTrack(workspace:WaitForChild("Track", 120))
end

local spline = buildSpline()

-- ============ mode props ============
local propsFolder = Instance.new("Folder")
propsFolder.Name = "ModeProps"
propsFolder.Parent = workspace

local propAlive: { [string]: BasePart } = {}

-- gates, for the server's own judging (the client's verdict is only for show)
local gates: { { pos: Vector3, right: Vector3, ahead: Vector3 } } = {}
local passed: { [Player]: { [number]: boolean } } = {}
local lastSeen: { [Player]: Vector3 } = {}
local GATE_GRACE = 3 -- studs wider than drawn: the server sees a slightly late rig

local function clearProps()
	table.clear(gates)
	propsFolder:ClearAllChildren()
	table.clear(propAlive)
end

-- track swaps rebuild the placement spline and clear stale props
task.spawn(function()
	local bus = ServerStorage:WaitForChild("TrackChangedBus", 60) :: BindableEvent?
	if bus then
		bus.Event:Connect(function()
			spline = buildSpline()
			clearProps()
		end)
	end
end)

local SURFACE = -2.5 -- respawn nodes float 4 studs over the road centre; its top is 1.5 up

-- a spot `side` studs right of the line and `up` studs off the road surface
local function onRoad(line: SplineUtil.Spline, d: number, side: number, up: number): Vector3
	return (RaceLine.frameAt(line, d) * CFrame.new(side, SURFACE + up, 0)).Position
end

-- the first spot at or after `d` where the road is the right way up
local function upright(line: SplineUtil.Spline, d: number): number
	while line:UpAt(d).Y < 0.85 and d < line.total - 100 do
		d += 20
	end
	return d
end

local function register(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = propsFolder
	propAlive[p.Name] = p
end

-- brass cogs in short curving lines, so collecting them is a line to drive
local function spawnCogs(count: number)
	if not spline then
		return
	end
	local line = spline :: SplineUtil.Spline
	local span = line.total - 200
	for i = 1, count do
		local d = 100 + span * (i - 1) / math.max(count - 1, 1)
		local cog = Instance.new("Part")
		cog.Shape = Enum.PartType.Cylinder
		cog.Size = Vector3.new(1, 5, 5)
		cog.Color = Color3.fromRGB(246, 188, 72)
		cog.Material = Enum.Material.Neon
		cog.Name = "Cog_" .. i
		cog.Position = onRoad(line, d, math.sin(i * 0.9) * 17, 4)
		register(cog)
	end
end

-- gadget crates: rows of three across the road; each refills one charge
local function spawnCrates()
	if not spline then
		return
	end
	local line = spline :: SplineUtil.Spline
	local n = 0
	local d = 420
	while d < line.total - 250 do
		d = upright(line, d)
		do
			for _, lane in { -15, 0, 15 } do
				n += 1
				local crate = Instance.new("Part")
				crate.Size = Vector3.one * 4.5
				crate.Color = Color3.fromRGB(120, 240, 214)
				crate.Material = Enum.Material.Neon
				crate.Transparency = 0.25
				crate.Name = "Crate_" .. n
				crate.Position = onRoad(line, d, lane, 4)
				register(crate)
			end
		end
		d += 560
	end
end

local function spawnGates(count: number)
	if not spline then
		return
	end
	local line = spline :: SplineUtil.Spline
	local from = 100
	local span = line.total - 220
	for i = 1, count do
		local d = upright(line, from + span * (i - 1) / math.max(count - 1, 1))
		local pos = line:PosAt(d)
		local frame = RaceLine.frameAt(line, d)
		local right = frame.RightVector
		local lateral = (i % 2 == 0) and 15 or -15 -- alternate sides, clear of the centre line
		local gateCenter = pos + right * lateral + Vector3.new(0, 1, 0)
		gates[i] = { pos = gateCenter, right = right, ahead = frame.LookVector }
		for _, side in { -1, 1 } do
			local post = Instance.new("Part")
			post.Size = Vector3.new(1.5, 9, 1.5)
			post.Color = Color3.fromRGB(90, 200, 255)
			post.Material = Enum.Material.Neon
			post.Anchored = true
			post.CanCollide = false
			post.Name = ("GatePost_%d_%s"):format(i, side == -1 and "L" or "R")
			post.Position = gateCenter + right * (side * 7) + Vector3.new(0, 3.5, 0)
			post.Parent = propsFolder
		end
		-- gate metadata for the client judge
		local marker = Instance.new("Part")
		marker.Size = Vector3.one
		marker.Transparency = 1
		marker.Anchored = true
		marker.CanCollide = false
		marker.Name = "Gate_" .. i
		marker.Position = gateCenter
		marker:SetAttribute("GateIndex", i)
		marker:SetAttribute("HalfWidth", 7)
		marker.Parent = propsFolder
	end
end

-- ============ challenge selection ============
local activeChallenge: { [Player]: string } = {}

local pending: { [Player]: string } = {} -- picked during someone else's group race

local function choose(player: Player, challengeId: any)
	local def = typeof(challengeId) == "string" and Challenges.byId[challengeId]
	if not def or RaceState.isRacing(player) then -- the event is fixed once you launch
		return
	end
	if RaceState.groupActive() then -- bots and props belong to the racers for now
		if not player:GetAttribute("InGroupRace") then
			pending[player] = def.id
			local ui = remotes:FindFirstChild("LobbyUi") :: RemoteEvent?
			if ui then
				ui:FireClient(player, { action = "toast", text = "A group race is on. You can launch when it ends." })
			end
		end
		return
	end
	-- rating gate: the rig must be built up enough
	local rating = (player:GetAttribute("Rating") :: number?) or 0
	if rating < def.ratingRequired and not player:GetAttribute("AdminUnlockAll") then -- admin bypass (docs/15 P16)
		return
	end
	-- challenge must belong to the loaded track
	if (workspace:GetAttribute("ActiveTrackId") :: string?) ~= def.trackId then
		return
	end
	activeChallenge[player] = def.id
	player:SetAttribute("ChallengeId", def.id)
	player:SetAttribute("CogCount", 0)

	clearProps()
	if def.mode == "CogRush" then
		spawnCogs(def.cogCount or 28)
	elseif def.mode == "GateRun" then
		spawnGates(def.gates or 10)
	end
	if def.bots > 0 then
		spawnCrates()
	end

	botConfigBus:Fire({
		count = def.bots,
		cruiseOverride = def.rivalCruise,
		rivalId = def.rivalId,
	})
end
setChallengeRemote.OnServerEvent:Connect(choose)

RaceState.onGroupEnd(function()
	local waiting = table.clone(pending)
	table.clear(pending)
	for player, id in waiting do
		if player.Parent then
			choose(player, id)
		end
	end
end)

-- a gate counts when the rig's path crosses its plane between the posts
RunService.Heartbeat:Connect(function()
	if #gates == 0 then
		return
	end
	for player, done in passed do
		local run = RaceState.get(player)
		local kart = workspace:FindFirstChild(player.Name .. "_Kart")
		local chassis = kart and kart:FindFirstChild("Chassis")
		if not (run and run.racing and chassis and chassis:IsA("BasePart")) then
			lastSeen[player] = nil
			continue
		end
		local now, before = chassis.Position, lastSeen[player]
		lastSeen[player] = now
		if not before or (now - before).Magnitude > 60 then -- a respawn, not driving
			continue
		end
		for i, gate in gates do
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
	activeChallenge[p] = nil
	pending[p], passed[p], lastSeen[p] = nil, nil, nil
end)

-- ============ pickups (client reports, server validates distance) ============
local CRATE_RESPAWN = 4
collectRemote.OnServerEvent:Connect(function(player, propName)
	local prop = typeof(propName) == "string" and propAlive[propName]
	if not prop or not RaceState.isRacing(player) then
		return
	end
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if not (chassis and chassis:IsA("BasePart")) or (chassis.Position - prop.Position).Magnitude > 26 then
		return
	end
	propAlive[prop.Name] = nil
	if prop.Name:sub(1, 4) == "Cog_" then
		prop:Destroy()
		player:SetAttribute("CogCount", ((player:GetAttribute("CogCount") :: number?) or 0) + 1)
	else
		local chargeBus = ServerStorage:FindFirstChild("GadgetChargeBus") :: BindableEvent?
		if chargeBus then
			chargeBus:Fire(player)
		end
		prop.Transparency = 1
		task.delay(CRATE_RESPAWN, function()
			if prop.Parent then
				prop.Transparency = 0.25
				propAlive[prop.Name] = prop
			end
		end)
	end
end)

-- a retry restores the cogs that were already collected
RaceState.onLaunch(function(player)
	local run = RaceState.get(player)
	if run then
		run.gateCount = #gates
	end
	passed[player] = {}
	lastSeen[player] = nil
	local def = Challenges.byId[activeChallenge[player] or ""]
	if def and def.mode == "CogRush" and ((player:GetAttribute("CogCount") :: number?) or 0) > 0 then
		clearProps()
		spawnCogs(def.cogCount or 28)
	end
	player:SetAttribute("CogCount", 0)
end)
