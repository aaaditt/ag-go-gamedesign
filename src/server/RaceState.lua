--!strict
-- The server's own record of who is racing. Clients drive their rigs, so what they
-- say about a race (launched, finished, how long it took) is only a request; every
-- service checks it against this.
--
-- Everyone in play belongs to a HEAT: their own, or one shared by a group race. Bots,
-- cogs, crates and gates belong to a heat and only its racers see them, so players on
-- the same course can't get in each other's way.
--
-- What this can't do: rig physics run on the player's machine, so a modified client
-- can still fake a fast drive. It has to pass the checkpoints in order and can't beat
-- a physically possible time, which keeps the damage to "a very good run".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Challenges = require(Shared:WaitForChild("Challenges"))
local Course = require(Shared:WaitForChild("Course"))
local RaceLine = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RaceLine"))
local Courses = require(script.Parent:WaitForChild("Courses"))

local RaceState = {}

local GROUP_COUNTDOWN = 3.2 -- a group sees 3-2-1 first; a changed client must not skip it
local MAX_AVERAGE_SPEED = 135 -- studs/s; above any boost, so no honest run averages it
local NODE_REACH = 80 -- studs from a checkpoint that count as reaching it
local NODE_WINDOW = 14 -- checkpoints a laggy rig may jump between two samples
local GROUP_START_GRACE = 20 -- countdown plus time to launch
local GROUP_MAX = 300

export type Run = {
	racing: boolean,
	startedAt: number,
	challengeId: string,
	maxNode: number,
	nodeAt: number, -- when they were last seen at it
	nodes: { CFrame },
	alts: { [number]: Vector3 },
	nodeDists: { number },
	minTime: number,
	gatesPassed: number,
	gateCount: number,
}
export type Heat = {
	id: number,
	courseId: string,
	isGroup: boolean,
	ended: boolean, -- a group race that is over; its racers move to heats of their own
	startedAt: number,
	resetAt: number?, -- when somebody last went back to the line in the middle of it
	members: { [Player]: number }, -- place on the grid
	done: { [Player]: boolean }, -- home in a group race: free to start something of their own
}

local runs: { [Player]: Run } = {}
local heats: { [Player]: Heat } = {}
local groups: { [Heat]: boolean } = {}
local nextHeatId = 1

local launchListeners: { (Player) -> () } = {}
local finishListeners: { (Player) -> () } = {}
local clearListeners: { (Player) -> () } = {}
local closeListeners: { (Heat) -> () } = {}
local leaveListeners: { (Player) -> () } = {}
local groupListeners: { (Heat) -> () } = {}
local preparer: ((Player) -> (boolean, string?))? = nil

local function chassisOf(player: Player): BasePart?
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	return chassis and chassis:IsA("BasePart") and chassis or nil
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

-- ============ heats ============
local function newHeat(courseId: string, isGroup: boolean): Heat
	local heat: Heat = { id = nextHeatId, courseId = courseId, isGroup = isGroup, ended = false, startedAt = os.clock(), members = {}, done = {} }
	nextHeatId += 1
	return heat
end

local function join(player: Player, heat: Heat, place: number)
	heats[player] = heat
	heat.members[player] = place
	player:SetAttribute("HeatId", heat.id)
end

-- a heat closes when its last racer leaves
function RaceState.onHeatClosed(fn: (Heat) -> ())
	table.insert(closeListeners, fn)
end

function RaceState.onLeave(fn: (Player) -> ())
	table.insert(leaveListeners, fn)
end

function RaceState.leave(player: Player)
	runs[player] = nil
	local heat = heats[player]
	if not heat then
		return
	end
	heats[player] = nil
	heat.members[player] = nil
	player:SetAttribute("HeatId", nil)
	player:SetAttribute("InGroupRace", nil)
	for _, fn in leaveListeners do
		fn(player)
	end
	if next(heat.members) == nil then
		groups[heat] = nil
		for _, fn in closeListeners do
			fn(heat)
		end
	end
end

function RaceState.currentHeat(player: Player): Heat?
	return heats[player]
end

-- the player's heat; makes one of their own if they have none that is still going
function RaceState.heatOf(player: Player): Heat
	local heat = heats[player]
	if heat and not heat.ended and not heat.done[player] and heat.courseId == Course.idOf(player) then
		return heat
	end
	RaceState.leave(player)
	local own = newHeat(Course.idOf(player), false)
	join(player, own, 1)
	return own
end

function RaceState.anyoneRacing(heat: Heat, except: Player?): boolean
	for p in heat.members do
		if p ~= except and RaceState.isRacing(p) then
			return true
		end
	end
	return false
end

-- ============ group races ============
function RaceState.onGroup(fn: (Heat) -> ())
	table.insert(groupListeners, fn)
end

function RaceState.startGroup(players: { Player }, courseId: string): Heat
	local heat = newHeat(courseId, true)
	groups[heat] = true
	for i, p in players do
		RaceState.leave(p)
		p:SetAttribute("CourseId", courseId)
		p:SetAttribute("InGroupRace", true)
		join(p, heat, i)
	end
	for _, fn in groupListeners do
		fn(heat)
	end
	return heat
end

-- It ends by itself, so a racer who never launches or wanders off can't hold it open.
local function groupGoing(heat: Heat): boolean
	local age = os.clock() - heat.startedAt
	local lining = heat.resetAt and os.clock() - heat.resetAt < GROUP_START_GRACE -- about to go again
	return age < GROUP_START_GRACE or (age < GROUP_MAX and (lining or RaceState.anyoneRacing(heat)))
end

function RaceState.inActiveGroup(player: Player): boolean
	local heat = heats[player]
	return heat ~= nil and heat.isGroup and not heat.ended and not heat.done[player]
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
-- Refuses unless the player's event belongs to the course they are on, so an event
-- can't be picked on one course and won on another.
function RaceState.begin(player: Player): (boolean, string?)
	if not preparer then
		return false, "The course is still being set up."
	end
	local ready, why = preparer(player)
	if not ready then
		return false, why
	end
	local heat = RaceState.heatOf(player)
	if heat.isGroup and os.clock() - heat.startedAt < GROUP_COUNTDOWN then
		return false, "Wait for the start."
	end
	local courseId = heat.courseId
	local def = Challenges.byId[(player:GetAttribute("ChallengeId") :: string?) or ""]
	if not def or def.trackId ~= courseId then
		return false, "Pick an event first."
	end
	local course = Courses.ensure(courseId)
	runs[player] = {
		racing = true,
		startedAt = os.clock(),
		challengeId = def.id,
		maxNode = 1,
		nodeAt = os.clock(),
		nodes = course.nodes,
		alts = course.alts,
		nodeDists = course.nodeDists,
		minTime = course.line and course.line.total / MAX_AVERAGE_SPEED or 15,
		gatesPassed = 0,
		gateCount = def.mode == "GateRun" and (def.gates or 0) or 0,
	}
	for _, fn in launchListeners do
		fn(player)
	end
	return true, nil
end

-- finished: the run is over, but its checkpoints still count for a rescue respawn
function RaceState.onFinish(fn: (Player) -> ())
	table.insert(finishListeners, fn)
end

function RaceState.finish(player: Player)
	local run = runs[player]
	if run and run.racing then
		for _, fn in finishListeners do
			fn(player)
		end
		local heat = heats[player]
		if heat and heat.isGroup then
			heat.done[player] = true
		end
		run.racing = false -- last: fixing the place still needs the run
	end
end

-- back at the start line
function RaceState.clear(player: Player)
	local run, heat = runs[player], heats[player]
	if run and run.racing and heat then
		heat.resetAt = os.clock()
	end
	runs[player] = nil
	if heat and heat.done[player] then -- home, and going again: from here on they race for themselves
		player:SetAttribute("InGroupRace", nil)
	end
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
	local now = os.clock()
	local furthest = (run.nodeDists[run.maxNode] or 0) + RaceLine.couldDrive(now - run.nodeAt)
	local best, bestDist = run.maxNode, NODE_REACH
	for i = run.maxNode, math.min(run.maxNode + NODE_WINDOW, #run.nodes) do
		if i > run.maxNode and run.nodeDists[i] > furthest then
			break
		end
		local d = (run.nodes[i].Position - chassis.Position).Magnitude
		local alt = run.alts[i]
		if alt then -- they may have taken the shortcut
			d = math.min(d, (alt - chassis.Position).Magnitude)
		end
		if d < bestDist then
			best, bestDist = i, d
		end
	end
	if bestDist < NODE_REACH then
		run.maxNode, run.nodeAt = best, now
	end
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

-- How far down the course this player can possibly be: just past the last checkpoint the
-- server saw them reach. Their position comes from their own machine, so anything beyond
-- this is a jump, not driving.
function RaceState.reach(player: Player): number
	local run = runs[player]
	if not (run and run.racing) then
		return 0
	end
	return run.nodeDists[run.maxNode + 2] or math.huge
end

-- has the server seen this player drive (nearly) the whole course, in a possible time?
function RaceState.nearFinish(player: Player): boolean
	local run = runs[player]
	if not (run and run.racing) then
		return false
	end
	sample(player, run)
	return run.maxNode >= #run.nodes - 4 and os.clock() - run.startedAt >= run.minTime
end

function RaceState.atFinish(player: Player): boolean
	local run = runs[player]
	local heat = heats[player]
	local chassis = chassisOf(player)
	if not (run and heat and chassis and RaceState.nearFinish(player)) then
		return false
	end
	local pad = Courses.ensure(heat.courseId).track:FindFirstChild("FinishPad")
	if not (pad and pad:IsA("BasePart")) then
		return false
	end
	-- generous: the server sees the rig a moment late
	local p = pad.CFrame:PointToObjectSpace(chassis.Position)
	return math.abs(p.X) < pad.Size.X / 2 + 20 and math.abs(p.Y) < 60 and math.abs(p.Z) < pad.Size.Z / 2 + 60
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
	for heat in groups do
		if not groupGoing(heat) then
			groups[heat] = nil
			heat.ended = true
			for p in heat.members do
				p:SetAttribute("InGroupRace", nil)
			end
		end
	end
end)

Players.PlayerRemoving:Connect(RaceState.leave)

return RaceState
