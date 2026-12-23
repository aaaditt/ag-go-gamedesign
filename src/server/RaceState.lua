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

local RaceState = {}

local MAX_AVERAGE_SPEED = 120 -- studs/s; above any boost, so no honest run averages it
local NODE_REACH = 80 -- studs from a checkpoint that count as reaching it
local NODE_WINDOW = 14 -- checkpoints a laggy rig may jump between two samples
local NODE_SLACK = 3 -- the client is a little ahead of what the server has seen
local GROUP_START_GRACE = 20 -- countdown plus time to launch
local GROUP_MAX = 300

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
local groupEndListeners: { () -> () } = {}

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

-- KartService calls this once it has checked the rig is waiting at the start line
function RaceState.begin(player: Player)
	local line = RaceLine.fromTrack(workspace:FindFirstChild("Track"))
	runs[player] = {
		racing = true,
		startedAt = os.clock(),
		challengeId = (player:GetAttribute("ChallengeId") :: string?) or "",
		maxNode = 1,
		nodes = trackNodes(),
		minTime = line and line.total / MAX_AVERAGE_SPEED or 15,
		gatesPassed = 0,
		gateCount = 0,
	}
	for _, fn in launchListeners do
		fn(player)
	end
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
end

-- the furthest checkpoint this player may respawn at
function RaceState.allowedNode(player: Player): number
	local run = runs[player]
	return run and math.min(run.maxNode + NODE_SLACK, math.max(#run.nodes, 1)) or 1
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

-- ============ group races ============
-- The course, bots and props are shared by the whole server, so while a group race
-- runs only its racers may touch them. It ends by itself: a racer who never launches
-- or wanders off can't hold the course.
function RaceState.startGroup(players: { Player })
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

function RaceState.onGroupEnd(fn: () -> ())
	table.insert(groupEndListeners, fn)
end

-- may this player launch, or change the shared bots and props, right now?
function RaceState.mayUseCourse(player: Player): boolean
	return not RaceState.groupActive() or (group[player] == true and player:GetAttribute("InGroupRace") == true)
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
		local chassis = run.racing and chassisOf(player)
		if chassis then
			local best, bestDist = run.maxNode, NODE_REACH
			for i = run.maxNode, math.min(run.maxNode + NODE_WINDOW, #run.nodes) do
				local d = (run.nodes[i] - chassis.Position).Magnitude
				if d < bestDist then
					best, bestDist = i, d
				end
			end
			run.maxNode = best
		end
	end
	if groupWasActive and not RaceState.groupActive() then
		groupWasActive = false
		workspace:SetAttribute("GroupRaceActive", nil)
		for _, fn in groupEndListeners do
			fn()
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	runs[p] = nil
	group[p] = nil
end)

return RaceState
