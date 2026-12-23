--!strict
-- The server's own record of who is racing. Clients drive their rigs, so what they
-- say about a race (launched, finished, how long it took) is only a request; every
-- service checks it against this.
--
-- What this can't do: rig physics run on the player's machine, so a modified client
-- can still fake a fast drive. It has to pass the checkpoints in order and can't beat
-- a physically possible time, which keeps the damage to "a very good run".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RaceLine = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RaceLine"))
local Challenges = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Challenges"))

local RaceState = {}

local MAX_AVERAGE_SPEED = 120 -- studs/s; above any boost, so no honest run averages it
local NODE_REACH = 80 -- studs from a checkpoint that count as reaching it
local NODE_WINDOW = 14 -- checkpoints a laggy rig may jump between two samples
local GROUP_START_GRACE = 20 -- countdown plus time to launch
local GROUP_MAX = 300
local HOLD_MAX = 180 -- a parked rig can't keep the course to itself for longer than this

export type Run = {
	racing: boolean,
	startedAt: number,
	challengeId: string,
	maxNode: number,
	nodes: { Vector3 },
	minTime: number,
	gatesPassed: number,
	gateCount: number,
}

local runs: { [Player]: Run } = {}
local launchListeners: { (Player) -> () } = {}
local clearListeners: { (Player) -> () } = {}

export type BotConfig = { count: number, cruiseOverride: number?, rivalId: string? }
local botListeners: { (BotConfig) -> () } = {}
local preparer: ((Player) -> (boolean, string?))? = nil

-- the event whose bots and props are standing on the course right now
local GROUP_SETUP = "group"
local setupId: string? = nil
local reserved = false -- a group race is waiting for the course to empty

local group: { [Player]: boolean } = {}
local groupStartedAt = -math.huge
local groupWasActive = false

local function chassisOf(player: Player): BasePart?
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	return chassis and chassis:IsA("BasePart") and chassis or nil
end

local function trackNodes(): { Vector3 }
	local track = workspace:FindFirstChild("Track")
	local folder = track and track:FindFirstChild("RespawnNodes")
	local anchor = folder and folder:FindFirstChild("NodeAnchor")
	local marks: { Attachment } = {}
	for _, a in anchor and anchor:GetChildren() or {} do
		if a:IsA("Attachment") then
			table.insert(marks, a)
		end
	end
	table.sort(marks, function(a, b)
		return a.Name < b.Name
	end)
	local out = {}
	for i, a in marks do
		out[i] = a.WorldPosition
	end
	return out
end

function RaceState.get(player: Player): Run?
	return runs[player]
end

function RaceState.isRacing(player: Player): boolean
	local run = runs[player]
	return run ~= nil and run.racing
end

function RaceState.elapsed(player: Player): number
	local run = runs[player]
	return run and os.clock() - run.startedAt or 0
end

-- ============ a run ============
function RaceState.onLaunch(fn: (Player) -> ())
	table.insert(launchListeners, fn)
end

function RaceState.onClear(fn: (Player) -> ())
	table.insert(clearListeners, fn)
end

-- ChallengeService: lay out the player's event, or say why it can't be done now
function RaceState.setPreparer(fn: (Player) -> (boolean, string?))
	preparer = fn
end

-- KartService calls this once it has checked the rig is waiting at the start line.
-- Refuses unless the player's event belongs to this course and is what's laid out,
-- so an event can't be picked on one course and won on another.
function RaceState.begin(player: Player): (boolean, string?)
	if not preparer then
		return false, "The course is still being set up."
	end
	local ready, why = preparer(player)
	if not ready then
		return false, why
	end
	local def = Challenges.byId[(player:GetAttribute("ChallengeId") :: string?) or ""]
	if not def or def.trackId ~= workspace:GetAttribute("ActiveTrackId") then
		return false, "Pick an event first."
	end
	local line = RaceLine.fromTrack(workspace:FindFirstChild("Track"))
	runs[player] = {
		racing = true,
		startedAt = os.clock(),
		challengeId = def.id,
		maxNode = 1,
		nodes = trackNodes(),
		minTime = line and line.total / MAX_AVERAGE_SPEED or 15,
		gatesPassed = 0,
		gateCount = def.mode == "GateRun" and (def.gates or 0) or 0,
	}
	for _, fn in launchListeners do
		fn(player)
	end
	return true, nil
end

-- finished: the run is over, but its checkpoints still count for a rescue respawn
function RaceState.finish(player: Player)
	local run = runs[player]
	if run then
		run.racing = false
	end
end

-- back at the start line, or no rig at all
function RaceState.clear(player: Player)
	runs[player] = nil
	for _, fn in clearListeners do
		fn(player)
	end
end

-- move the record on to the nearest checkpoint the rig has reached
local function sample(player: Player, run: Run)
	local chassis = run.racing and chassisOf(player)
	if not chassis then
		return
	end
	local best, bestDist = run.maxNode, NODE_REACH
	for i = run.maxNode, math.min(run.maxNode + NODE_WINDOW, #run.nodes) do
		local d = (run.nodes[i] - chassis.Position).Magnitude
		if d < bestDist then
			best, bestDist = i, d
		end
	end
	run.maxNode = best
end

-- The furthest checkpoint this player may respawn at: only ones the server has seen.
-- Looks again first, so an honest player isn't sent back by a stale sample. Being put
-- back at that checkpoint never advances the record, so respawns can't be chained.
function RaceState.allowedNode(player: Player): number
	local run = runs[player]
	if not run then
		return 1
	end
	sample(player, run)
	return run.maxNode
end

-- an admin skipping ahead: moves the record along, so the course can still be finished
function RaceState.skipTo(player: Player, node: number)
	local run = runs[player]
	if run then
		run.maxNode = math.max(run.maxNode, node)
		run.minTime = 0
	end
end

function RaceState.atFinish(player: Player): boolean
	local run = runs[player]
	local chassis = chassisOf(player)
	local track = workspace:FindFirstChild("Track")
	local pad = track and track:FindFirstChild("FinishPad")
	if not (run and chassis and pad and pad:IsA("BasePart")) then
		return false
	end
	if run.maxNode < #run.nodes - 4 or os.clock() - run.startedAt < run.minTime then
		return false
	end
	-- generous: the server sees the rig a moment late
	local p = pad.CFrame:PointToObjectSpace(chassis.Position)
	return math.abs(p.X) < pad.Size.X / 2 + 20 and math.abs(p.Y) < 60 and math.abs(p.Z) < pad.Size.Z / 2 + 60
end

-- ============ sharing the course ============
-- There is one course per server, so its layout, bots and props are shared.

-- is anyone else mid-run? Past HOLD_MAX they no longer count
function RaceState.othersRacing(player: Player?): boolean
	for other, run in runs do
		if other ~= player and run.racing and os.clock() - run.startedAt < HOLD_MAX then
			return true
		end
	end
	return false
end

function RaceState.onBots(fn: (BotConfig) -> ())
	table.insert(botListeners, fn)
end

function RaceState.setup(): string?
	return setupId
end

-- The course is about to change under anyone still on it (only possible past
-- HOLD_MAX, or for the player's own run): their run no longer counts.
function RaceState.dropSetup()
	setupId = nil
	for _, run in runs do
		run.racing = false
	end
end

function RaceState.setUp(id: string, bots: BotConfig)
	RaceState.dropSetup()
	for _, fn in botListeners do
		fn(bots)
	end
	setupId = id
end

-- ============ group races ============
-- While a group race runs only its racers may use the course. It ends by itself: a
-- racer who never launches or wanders off can't hold it.
function RaceState.reserve(on: boolean)
	reserved = on
end

function RaceState.startGroup(players: { Player }, bots: BotConfig)
	RaceState.setUp(GROUP_SETUP, bots)
	table.clear(group)
	for _, p in players do
		group[p] = true
	end
	groupStartedAt = os.clock()
	groupWasActive = true
	workspace:SetAttribute("GroupRaceActive", true)
end

function RaceState.groupActive(): boolean
	local age = os.clock() - groupStartedAt
	if age > GROUP_MAX then
		return false
	end
	for p in group do
		if p.Parent and p:GetAttribute("InGroupRace") and (age < GROUP_START_GRACE or RaceState.isRacing(p)) then
			return true
		end
	end
	return false
end

function RaceState.inActiveGroup(player: Player): boolean
	return group[player] == true and player:GetAttribute("InGroupRace") == true and RaceState.groupActive()
end

-- why this player can't use the course right now, or nil if they can
function RaceState.blockedBy(player: Player): string?
	if RaceState.inActiveGroup(player) then
		return nil
	elseif RaceState.groupActive() then
		return "A group race is on. You can launch when it ends."
	elseif reserved then
		return "A group race is about to start."
	end
	return nil
end

-- ============ watching ============
local sinceSample = 0
RunService.Heartbeat:Connect(function(dt)
	sinceSample += dt
	if sinceSample < 0.1 then
		return
	end
	sinceSample = 0
	for player, run in runs do
		sample(player, run)
	end
	if groupWasActive and not RaceState.groupActive() then
		groupWasActive = false
		workspace:SetAttribute("GroupRaceActive", nil)
		-- back to solo rules: the next launch lays out its own event and full grid
		for p in group do
			p:SetAttribute("InGroupRace", nil)
		end
		table.clear(group)
		RaceState.dropSetup()
	end
end)

Players.PlayerRemoving:Connect(function(p)
	runs[p] = nil
	group[p] = nil
end)

return RaceState
