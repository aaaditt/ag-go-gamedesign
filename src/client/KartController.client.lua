--!strict
-- Driving model v3 (docs/12): throttle, momentum slope rules, 3-stage skid
-- boosts, glide, boost pads — on hover suspension (docs/11). Owning client.
-- What it looks like is elsewhere: DriveState carries the numbers to DriveHud (gauges),
-- DriveFx (smoke, sparks, tyre marks) and CameraRig.
--
-- Controls: W/S throttle/brake · A/D steer · Shift hold = skid (release = boost)
--           Shift tapped in the air = a trick (with A/D a roll, with S a back flip)
--           Space = launch charge at start, GLIDE while airborne
--           R = back on the road · hold R = restart

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Tuning = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning"))
local Bus = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClientBus"))
local InputState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("InputState"))
local State = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DriveState"))
local RaceLine = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RaceLine"))
local SplineUtil = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SplineUtil"))
local Course = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Course"))
local Masks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Masks"))
local LaunchGate = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LaunchGate"))
local MaskFlight = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MaskFlight"))
local Knacks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Knacks"))
local Hud = require(script.Parent:WaitForChild("DriveHud"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local respawnRemote = remotes:WaitForChild("RequestRespawn") :: RemoteEvent
local launchRemote = remotes:WaitForChild("RequestLaunch") :: RemoteEvent

-- what the levels of the fitted parts do (Knacks)
local work = Knacks.ofPlayer(player)
for _, name in { "OwnedJson", "CardsJson", "ActiveCard", "LiftTop" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		work = Knacks.ofPlayer(player)
	end)
end

-- ============ state ============
local chassis: Part? = nil
local mover: LinearVelocity? = nil
local aligner: AlignOrientation? = nil

local launched = false
local gate = LaunchGate.new() -- when the launch button counts
local charging = false
local charge = 0
local speed = 0
local heading = 0
local velDir: Vector3 = -Vector3.zAxis
local surfFwd: Vector3 = -Vector3.zAxis -- persistent steered forward ON the surface
local steerInput = 0

local drifting = false
local driftTime = 0
local driftStage = 0

local boostTimer = 0 -- time left at raised cap
local boostCap = 0 -- cap while boosting (pad or drift release)
local frozenUntil = 0 -- stalled by a rival gadget
local windDue = false -- and a second wind is coming when that is over
local regain = 0 -- the speed to climb back to after a stall
local prevOnBoostPad = false -- rising-edge detector for the boost-pad SFX
local prevGrounded = false -- rising-edge detector for landing dust/shake
-- flight + recovery state (docs/15 P12)
local airVy = 0 -- the kart's own vertical velocity while airborne
local lastOnKicker = false -- was the last road we touched a jump ramp?
local lastNodeY: number? = nil -- height of the checkpoint we'd respawn at
local airTime = 0 -- seconds off the ground
local trickAsk: string? = nil -- the button was tapped; begun as soon as there is room for it
local tricksDone = 0 -- in this flight
local offTrackTime = 0 -- seconds resting on scenery instead of the track

local lastNodeIdx = 1
local raceOver = false -- crossed the line: roll to a stop

-- where the road goes, to notice walls and wrong turns
local road: SplineUtil.Spline? = nil
local roadHint = 1
local forks: { RaceLine.Fork } = {} -- the shortcuts on it
local guide = Vector3.zero -- studs/s that a closing pipe pushes the rig back to the floor with
local cannon: BasePart? = nil -- the ramp we are on, if it fires us
local flyingUntil = 0 -- fired from a cannon: nobody steers until then
local lastPos: Vector3? = nil
local covered = 0 -- studs per second really travelled, smoothed
local blockedFor, wrongWayFor = 0, 0
local railOut: Vector3? = nil -- the way we may not move: into a rail we are touching
local railSide = 0 -- 1 when that rail is on the right, -1 on the left

-- looks only: the body leans into corners and rocks back under power
local leanRoll, leanPitch, lurch, slide = 0, 0, 0, 0
local restCF: CFrame? = nil -- where the rig stood before it squatted on the launcher
local posedCF: CFrame? = nil -- where we last put it
local scrapeHold = 0
local shove = Vector3.zero -- sideways speed from being bumped, dying away
local inLoop = false -- went over the top of one
local loop = { top = nil :: number?, cued = false, tapped = false, hit = false, chain = 0 } -- see loopTiming
local loopTops: { number } = {} -- how far down the road each loop is upside down
local roadDist = 0
local ramps: { BasePart } = {} -- the cannons on this course
local skidSide = 0 -- a skid holds the side it began on
local roadRetry = 0
local flownFrom, flownAt = Vector3.zero, 0 -- where and when the cannon fired
local draftLift, draftPull = 0, 0 -- in the calm air behind a rival: see Slipstream
local crashAt = 0
local launchedAt = 0

-- A mask's ability (docs/19). `running` is nil unless one is: nothing below does anything
-- to the driving without it. MaskController decides when; it begins in startMask only and
-- ends in endMask only. `flight` outlives it: a hop or float follows the road until it lands.
type Running = { move: Masks.Move, untilAt: number, added: number, bursts: number, baseCap: number }
local running: Running? = nil
local flight: MaskFlight.Flight? = nil
local hopUp: number? = nil -- leave the road with this much upward speed, on the next step
local hopUntil = 0 -- the wheels don't look for the road before then
local surveys: { MaskFlight.Survey } = {} -- the main road, then each shortcut
local surveyedTrack: Instance? = nil

-- `grounding`: it is somewhere else now, so the flight is over as well
local function endMask(grounding: boolean?)
	State.maskOk = false
	if grounding then
		flight, hopUp, hopUntil = nil, nil, 0
		State.maskFlight = false
	end
	if running then
		running = nil
		State.mask = ""
		Bus.fire("maskEnd")
	end
end
local function using(kind: string): Masks.Move? -- the ability, if it is this one
	return running and running.move.kind == kind and running.move or nil
end

-- each of these is announced once when it starts and once when it stops
local function setSkid(on: boolean)
	if on ~= InputState.skidding then
		InputState.skidding = on
		Bus.fire(on and "skidStart" or "skidEnd")
	end
end
local function setScrape(on: boolean)
	if on ~= State.scraping then
		State.scraping = on
		Bus.fire("scrape", on)
	end
end
local function quiet()
	scrapeHold = 0
	setSkid(false)
	setScrape(false)
end

local function noTricks()
	trickAsk, tricksDone, airTime = nil, 0, 0
	State.trick = ""
end

-- The rig sinks back on its springs as steam builds. Only while the server holds it
-- anchored, and it is put back exactly before launch: the drive must start from the
-- server's spot. If something else moved the rig, that place is the new rest.
local function squat(amount: number)
	local c = chassis
	if not (c and c.Anchored) then
		restCF, posedCF = nil, nil
		return
	end
	if not (restCF and posedCF) or (c.Position - posedCF.Position).Magnitude > 0.05 then
		restCF = c.CFrame
	end
	local tremble = amount > Tuning.LaunchSweetZone[2] and (math.random() - 0.5) * 0.02 or 0
	posedCF = (restCF :: CFrame) * CFrame.new(0, -0.3 * amount, 0.5 * amount) * CFrame.Angles(math.rad(2.5) * amount, 0, tremble)
	c.CFrame = posedCF :: CFrame
end
local function unsquat()
	local c = chassis
	if c and c.Anchored and restCF and posedCF and (c.Position - posedCF.Position).Magnitude < 0.05 then
		c.CFrame = restCF
	end
	restCF, posedCF = nil, nil
end

-- ============ find my kart ============
local function syncHeadingFromChassis()
	if not chassis then
		return
	end
	local look = chassis.CFrame.LookVector
	heading = math.atan2(-look.X, -look.Z)
	local flat = Vector3.new(look.X, 0, look.Z)
	velDir = flat.Magnitude > 0.01 and flat.Unit or -Vector3.zAxis
	surfFwd = velDir
end

local function findKart()
	local kart = workspace:WaitForChild(player.Name .. "_Kart", 30)
	if not kart then
		return
	end
	local body = kart:WaitForChild("Chassis", 30)
	local pushes, turns = body and body:WaitForChild("Mover", 30), body and body:WaitForChild("Aligner", 30)
	if not (body and pushes and turns) or kart.Parent ~= workspace or chassis == body then
		return -- replaced while we waited, or set up already: a second time would wipe a tap
	end
	chassis, mover, aligner = body :: Part, pushes :: LinearVelocity, turns :: AlignOrientation
	launched, charging, charge, speed = false, false, 0, 0
	LaunchGate.reset(gate)
	boostTimer, driftTime, driftStage, lastNodeIdx = 0, 0, 0, 1
	boostCap, drifting, raceOver, lastNodeY, offTrackTime = 0, false, false, nil, 0
	shove, inLoop = Vector3.zero, false
	regain, slide = 0, 0
	restCF, posedCF = nil, nil
	endMask(true)
	syncHeadingFromChassis()
	quiet()
	noTricks()
	State.chassis, State.phase = chassis, "ready"
	State.charging, State.charge, State.boost, State.wrongWay = false, 0, 0, false

	-- a fresh kart always means a fresh start line (also when it was rebuilt mid-race)
	Bus.fire("reset")
end
task.spawn(findKart)
workspace.ChildAdded:Connect(function(child)
	if child.Name == player.Name .. "_Kart" then
		task.wait(0.1)
		findKart()
	end
end)
workspace.ChildRemoved:Connect(function(child)
	if child.Name == player.Name .. "_Kart" then
		chassis, mover, aligner = nil, nil, nil
		launched, charging = false, false
		State.chassis, State.phase = nil, "none"
		State.drifting, State.wrongWay, State.boost, State.speed = false, false, 0, 0
		State.slide = 0
		endMask(true)
		quiet()
		noTricks()
	end
end)

-- ============ respawn/reset ============
local respawning = false

-- Point the driving model down the course at a checkpoint. This must come from the
-- NODE, not the chassis: until the server's teleport arrives the aligner keeps
-- twisting the chassis to the old heading, so reading it back would preserve
-- whatever bad angle the rig fell at (and miss the same jump forever).
local function faceNode(idx: number)
	endMask(true) -- every rescue, restart and skip comes through here
	local track = Course.of(player)
	local nodes = track and track:FindFirstChild("RespawnNodes")
	local anchor = nodes and nodes:FindFirstChild("NodeAnchor")
	local node = anchor and anchor:FindFirstChild(("Node%03d"):format(idx))
	if not (node and node:IsA("Attachment")) then
		return
	end
	local look = node.WorldCFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	heading = math.atan2(-look.X, -look.Z)
	surfFwd = flat.Unit
	velDir = surfFwd
	airVy = 0
	flyingUntil, cannon, guide = 0, nil, Vector3.zero
	lastOnKicker = false
	prevGrounded = false
	boostTimer, boostCap, regain = 0, 0, 0
	shove, inLoop = Vector3.zero, false
	drifting, driftTime, driftStage = false, 0, 0
	windDue = false
	quiet()
	noTricks()
	if aligner then
		aligner.CFrame = CFrame.fromOrientation(0, heading, 0)
	end
end

local function resetToStart()
	unsquat()
	respawnRemote:FireServer(1)
	launched, charging, charge, speed = false, false, 0, 0
	LaunchGate.reset(gate)
	drifting, driftTime, driftStage = false, 0, 0
	boostTimer, boostCap, regain = 0, 0, 0
	lastNodeIdx = 1
	raceOver = false
	railOut, railSide = nil, 0
	State.phase = chassis and "ready" or "none"
	State.charging, State.charge, State.boost, State.speed = false, 0, 0, 0
	State.drifting, State.wrongWay = false, false
	if mover then
		mover.MaxForce = 0
		mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		mover.VectorVelocity = Vector3.zero
	end
	if aligner then
		aligner.MaxTorque = 0
	end
	faceNode(1)
	Bus.fire("reset")
end

-- the most a hill alone gives this rig
local slopeLift = 1 -- see Tuning.SlopeCeiling; eased, so a crest isn't a jerk
-- in a group race slower rigs get a lift (MultiplayerService says how much)
local function topStat(): number
	return math.max((player:GetAttribute("StatTopSpeed") :: number?) or 1, (player:GetAttribute("LiftTop") :: number?) or 0)
end
local function ceiling(): number
	return Knacks.ceiling(topStat())
end
-- see Tuning.PaceMost
local function paced(cap: number): number
	local over = roadDist > Tuning.PaceMost * math.max(os.clock() - launchedAt, 10)
	return over and math.min(cap, Tuning.PaceMost) or cap
end
-- fixed boosts are written for a starter rig; a faster one gets more in proportion
local function scaled(boost: number): number
	return boost * math.max(ceiling() / Tuning.DownhillMaxSpeed, 1)
end

local function fallRespawn()
	if respawning then
		return
	end
	respawning = true
	if lastNodeIdx <= 1 then
		resetToStart()
	else
		respawnRemote:FireServer(lastNodeIdx)
		Bus.fire("recovered")
		local was = math.max(speed, Tuning.DownhillMaxSpeed * 0.9)
		speed *= work.secondWind and Tuning.Work.WindRescue or Tuning.RespawnSpeedFraction
		faceNode(lastNodeIdx)
		regain = was -- and soon back up to it
	end
	task.delay(1.5, function()
		respawning = false
	end)
end

Bus.on("forceReset", resetToStart)

-- tapped: back on the road where you left it; held: restart the race
local HOLD_TO_RESTART = 0.8
local recoverPress: {}? = nil
local function recoverDown()
	local mine = {}
	recoverPress = mine
	task.delay(HOLD_TO_RESTART, function()
		if recoverPress == mine and chassis then
			recoverPress = nil
			resetToStart()
		end
	end)
end
local function recoverUp()
	if recoverPress and chassis and launched and not raceOver then
		fallRespawn()
	end
	recoverPress = nil
end
Bus.on("finished", function()
	raceOver = true
	recoverPress = nil -- held across the line, it would throw the results away
	State.phase, State.wrongWay = "over", false
	boostTimer, boostCap, regain = 0, 0, 0
	endMask()
end)

-- admin panel (docs/15 P16): jump ahead a few checkpoints to preview a track
Bus.on("adminSkip", function(count: number)
	if not launched or respawning then
		return
	end
	local track = Course.of(player)
	local nodes = track and track:FindFirstChild("RespawnNodes")
	local anchor = nodes and nodes:FindFirstChild("NodeAnchor")
	if not anchor then
		return
	end
	local total = 0
	for _, node in anchor:GetChildren() do
		if node:IsA("Attachment") and node.Name:sub(1, 4) == "Node" then
			total += 1
		end
	end
	local target = math.clamp(lastNodeIdx + count, 1, total)
	if target <= lastNodeIdx then
		return
	end
	lastNodeIdx = target
	respawnRemote:FireServer(target)
	faceNode(target)
end)

-- self powers (boosts) arrive from PowerController via the bus
Bus.on("powerBoost", function(cap: number, duration: number)
	boostCap = math.max(paced(scaled(cap)), boostTimer > 0 and boostCap or 0) -- never less than what is already burning
	boostTimer = math.max(boostTimer, duration)
	State.boostStage = 0
	speed = math.max(speed, boostCap * 0.92)
end)

Bus.on("draft", function(lift: number, pull: number)
	draftLift, draftPull = lift * work.tow, pull * work.tow
end)

-- side to side with a rival: `away` points from them to us
Bus.on("bump", function(away: Vector3)
	if State.phase ~= "rolling" or raceOver then
		return
	end
	if os.clock() < flyingUntil then
		return -- fired from a cannon: nobody can knock you short of the far side
	end
	if using("charge") then
		return -- nothing slows a charging ram
	end
	shove = away * Tuning.BumpPush * work.bump
	if work.bump == 1 and (boostTimer <= 0 or os.clock() - launchedAt > 2) then -- bursting out of the grid costs nothing
		speed *= Tuning.BumpCost
	end
end)

-- through a stack on the road: a boosting rig doesn't feel it
local stageBoost: (stage: number, lasts: number?) -> ()
local smashedAt = 0 -- one wall of stacks costs once, however many of them were hit
Bus.on("smash", function(free: boolean)
	local r, ram = running, using("charge")
	if r and ram then -- every stack keeps it going a little longer, and says so loudly
		local more = math.min(ram.longer or 0, (ram.longest or 0) - r.added)
		if more > 0 then
			r.added += more
			r.untilAt += more
			boostTimer += more
		end
		r.bursts += 1
		speed = math.max(speed, boostCap)
		Bus.fire("maskBurst", r.bursts)
		Bus.fire("surge", 0.35)
		return
	end
	if State.phase ~= "rolling" or raceOver or free or os.clock() - smashedAt < 0.6 then
		return
	end
	smashedAt = os.clock()
	if work.ram and os.clock() >= frozenUntil then
		stageBoost(1)
		Hud.flash("BATTERING RAM!", 1, Tuning.DriftColors[1])
		return
	end
	speed *= Knacks.smashKeeps((player:GetAttribute("StatTough") :: number?) or 1, work)
end)
local laneBoost = false -- crossed a boost strip since the last step
Bus.on("laneBoost", function()
	laneBoost = true
end)

local function crash(impact: number)
	local now = os.clock()
	if impact > Tuning.CrashFrom and now - crashAt > 0.7 then
		crashAt = now
		Bus.fire("crash", impact, railSide)
	end
end

-- hit by a rival; tougher rigs shake it off sooner
Bus.on("playerFrozen", function(duration: number)
	regain = math.max(regain, speed * 0.8)
	frozenUntil = os.clock() + duration / ((player:GetAttribute("StatTough") :: number?) or 1) * work.shrug
	windDue = work.secondWind
	boostTimer = 0
	boostCap = 0
	endMask()
end)

-- ============ drift helpers ============
local function currentDriftStage(): number
	local stage = 0
	for i, t in Tuning.DriftStageTimes do
		if driftTime >= t then
			stage = i
		end
	end
	return stage
end

-- always a kick on top of the speed you carry, up to the stage's ceiling
stageBoost = function(stage: number, lasts: number?)
	local kicked = paced(math.min(speed + Tuning.DriftBoostKick[stage], scaled(Tuning.DriftBoostCeiling)))
	boostCap = math.max(paced(scaled(Tuning.DriftBoostSpeeds[stage])), kicked, boostTimer > 0 and boostCap or 0)
	boostTimer = math.max(boostTimer, Tuning.DriftBoostDurations[stage] * (lasts or 1))
	speed = math.max(speed, boostCap * 0.92, kicked) -- surge
	State.boostStage = stage
end

local function releaseDrift()
	if driftStage > 0 then
		local up = work.doubleSpark and driftStage == 1
		local pays = up and 2 or driftStage
		stageBoost(pays, work.skidLasts * (up and Tuning.Work.SparkUp or 1))
		Hud.flash(("SKID BOOST ×%d"):format(pays), 1, Tuning.DriftColors[pays])
		Bus.fire("skidBoost", driftStage)
	end
	drifting, driftTime, driftStage = false, 0, 0
end

-- ============ input (keyboard + touch merged; edge-detected per frame) ============
local prevDriftHeld = false
local launchLocked = false
local surgeTo, surgeUntil = 0, 0 -- the shove off the launcher
local nodeDists: { number } = {} -- how far down the course each checkpoint is
local nodeAt = 0 -- when we last were at one
local function nodeAnchor(): Instance?
	local track = Course.of(player)
	local holder = track and track:FindFirstChild("RespawnNodes")
	return holder and holder:FindFirstChild("NodeAnchor")
end
Bus.on("launchLock", function(locked: boolean)
	launchLocked = locked
end)

local function findRoad()
	local track = Course.of(player)
	road, roadHint = RaceLine.fromTrack(track), 1
	forks = RaceLine.forksOf(track, road)
	table.clear(ramps)
	for _, inst in track and track:GetDescendants() or {} do
		if inst:IsA("BasePart") and inst:GetAttribute("CannonTime") then
			table.insert(ramps, inst)
		end
	end
	table.clear(loopTops)
	local l = road
	if l then
		local deepest, at = -0.6, nil :: number?
		for d = 0, l.total, 4 do
			local up = l:CurlAt(d) > 0 and 1 or l:UpAt(d).Y -- in a pipe, upside down is up to you
			if up < deepest then
				deepest, at = up, d
			elseif at and up > 0 then
				table.insert(loopTops, at)
				deepest, at = -0.6, nil
			end
		end
	end
	nodeDists = {}
	local anchor = road and nodeAnchor()
	if anchor then
		local at: { Vector3 } = {}
		for _, node in anchor:GetChildren() do
			local i = tonumber(node.Name:match("%d+"))
			if i and node:IsA("Attachment") then
				at[i] = node.WorldPosition
			end
		end
		nodeDists = RaceLine.distsOf(at, road)
	end
end

-- What a hop may meet on this course: worked out once, while the race's first seconds pass,
-- and only for somebody who wears a mask.
local function surveyRoad()
	local track, l = Course.of(player), road
	if not (track and l) or track == surveyedTrack then
		return
	end
	surveyedTrack = track
	table.clear(surveys)
	local gaps: { MaskFlight.Gap } = {}
	for _, p in track:GetChildren() do
		if p.Name == "GapMarker" and p:IsA("BasePart") then
			table.insert(gaps, { cf = p.CFrame, length = (p:GetAttribute("Length") :: number?) or 50 })
		end
	end
	local lines = { l }
	for _, fork in forks do
		table.insert(lines, fork.line)
	end
	local done: { MaskFlight.Survey } = {}
	for i, line in lines do
		done[i] = MaskFlight.survey(line, lines, i == 1 and gaps or {}, i == 1, task.wait)
		if surveyedTrack ~= track then
			return -- another course by now
		end
	end
	surveys = done
end

-- the road under us (or under a flight that begins in the air), for a hop to follow
local function roadToFollow(): MaskFlight.Flight?
	local main = surveys[1]
	if not main or surveyedTrack ~= Course.of(player) then
		return nil
	end
	if State.onFork then
		for _, near in { roadDist, roadDist + 30, roadDist - 30 } do
			local fork, _, which = RaceLine.forkAt(forks, near)
			if fork and surveys[which + 1] then
				return { survey = surveys[which + 1], hint = nil, yaw = nil, next = main, nextAt = fork.to }
			end
		end
	end
	return { survey = main, hint = roadHint, yaw = nil, next = nil, nextAt = 0 }
end

-- anything solid in the way of a hop: a gate's beam, a bridge that isn't road
local skyParams = RaycastParams.new()
skyParams.FilterType = Enum.RaycastFilterType.Exclude
skyParams.CollisionGroup = "Racers"
skyParams.RespectCanCollide = true
local function skyClear(path: { Vector3 }): boolean
	local ignore: { Instance } = {}
	for _, own in { chassis and chassis.Parent, player.Character, workspace:FindFirstChild("Bots"), workspace:FindFirstChild("ModeProps") } :: { any } do
		if own then
			table.insert(ignore, own)
		end
	end
	skyParams.FilterDescendantsInstances = ignore
	for i = 2, #path - 1 do
		if workspace:Spherecast(path[i], 2.5, path[i + 1] - path[i], skyParams) then
			return false
		end
	end
	return true
end

-- The highest hop or float that would come down on open road, if any: its road, its rise
local function wayToFly(move: Masks.Move): (MaskFlight.Flight?, number)
	local way = roadToFollow()
	if not (way and chassis) then
		return nil, 0
	end
	local rise = prevGrounded and move.up or move.kind == "hop" and Masks.AIR_HOP or 0
	local going = math.max(prevGrounded and surfFwd.Y * speed or airVy, 0)
	local fast = math.max(speed, scaled(move.cap or 0) * 0.92)
	for _, share in Masks.RISES do
		local up = rise * share
		way.low = share < 1
		if MaskFlight.mayFly(way, chassis.Position, move, going + up, fast, Tuning.AirGravity)
			and skyClear(MaskFlight.path(way, chassis.Position, going + up, move.fall, move.seconds, fast, Tuning.AirGravity)) then
			return way, up
		end
	end
	return nil, 0
end

-- for the dial: what a press would give right here
local lookedAt = 0
local function lookAhead(now: number)
	local mask = Masks.byId[State.maskId]
	local flies = mask and (mask.move.kind == "hop" or mask.move.kind == "float")
	if not flies then
		State.maskFlies = nil
	elseif State.maskReady and State.maskOk and now - lookedAt > 0.25 then
		lookedAt = now
		State.maskFlies = wayToFly(mask.move) ~= nil
	end
end

-- The one way in for every ability.
local function startMask(asked: Masks.Move)
	if not (State.maskOk and chassis) then
		return
	end
	local move = asked
	if move.kind == "hop" or move.kind == "float" then
		local way, up = wayToFly(move)
		if way then
			flight, hopUp, hopUntil = way, up, os.clock() + 0.25
			State.maskFlight = true
			if drifting then
				releaseDrift() -- paid now, on the ground
			end
		else
			move = Masks.INSTEAD -- a loop, pipe, ramp or gap is too close: never thrown off one
		end
	end
	running = { move = move, untilAt = os.clock() + move.seconds, added = 0, bursts = 0, baseCap = 0 }
	State.mask, State.maskOk = move.kind, false
	local cap = move.idleCap or move.cap
	if cap then
		Bus.fire("powerBoost", cap, move.seconds) -- the same push, camera and wind as a gadget's
		if move.kind == "dash" or move.kind == "twin" or move.kind == "charge" then
			speed = math.max(speed, boostCap)
		end
		local r = running
		if r then
			r.baseCap = boostCap
		end
	end
	Bus.fire("surge", Tuning.MaskKick[move.kind] or 0.3)
end
Bus.on("maskMove", startMask)

local function doLaunch()
	charging = false
	launched = true
	unsquat()
	local power = math.min(charge, 1)
	local surge = Tuning.DownhillMaxSpeed + (Tuning.LaunchSurge - Tuning.DownhillMaxSpeed) * power * power
	local perfect = false
	if charge >= Tuning.LaunchSweetZone[1] and charge <= Tuning.LaunchSweetZone[2] then
		surge = Tuning.LaunchSurge
		perfect = true
		Hud.flash("PERFECT LAUNCH!", 1.5)
	elseif charge > Tuning.LaunchSweetZone[2] then
		surge = Tuning.LaunchOverSurge -- boiled over
		Hud.flash("Too much steam!", 1.5)
	end
	speed = Tuning.LaunchMaxSpeed * power
	if power > 0.3 then -- a tap of steam just rolls off
		boostCap, boostTimer = surge, Tuning.LaunchSurgeTime * (0.5 + 0.5 * power)
		surgeTo, surgeUntil = surge, os.clock() + boostTimer
	end
	lurch = power * (perfect and 1.3 or 1)
	State.phase, State.charging, State.boostStage = "rolling", false, 0
	launchRemote:FireServer(chassis and chassis.Parent) -- the server may have built another meanwhile
	if mover then
		mover.MaxForce = math.huge
	end
	if aligner then
		aligner.MaxTorque = math.huge
	end
	findRoad()
	lastPos, covered, blockedFor, wrongWayFor = nil, speed, 0, 0
	launchedAt = os.clock()
	if State.maskId ~= "" then
		task.delay(1, surveyRoad)
	end
	nodeAt = launchedAt
	loop.top, loop.cued, loop.tapped, loop.hit, loop.chain = nil, false, false, false, 0
	Bus.fire("launch")
	if surgeUntil > launchedAt then
		Bus.fire("surge", math.clamp((surge - Tuning.DownhillMaxSpeed) / (Tuning.LaunchSurge - Tuning.DownhillMaxSpeed), 0, 1))
	end
	if perfect then
		Bus.fire("perfectLaunch")
	end
end

-- gamepad: stick steers, R2/L2 gas and brake, A launch/glide, R1 skid, Y restart
local padState = { steer = 0, down = {} :: { [Enum.KeyCode]: boolean } }
-- away: the window lost focus. A key that was down then counts again once it is pressed anew,
-- since its release may never be reported.
local window = { away = false, dropped = {} :: { [Enum.KeyCode]: boolean } }
local function onPad(input: InputObject)
	if input.UserInputType.Name:sub(1, 7) ~= "Gamepad" then
		return
	end
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		local x = input.Position.X
		padState.steer = math.abs(x) > 0.15 and x or 0
	else
		-- an A that presses a menu button doesn't build steam as well
		local forMenu = input.KeyCode == Enum.KeyCode.ButtonA and GuiService.SelectedObject ~= nil
		padState.down[input.KeyCode] = input.UserInputState ~= Enum.UserInputState.End and not forMenu
	end
end
UserInputService.InputBegan:Connect(onPad)
UserInputService.InputChanged:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		onPad(input)
	end
end)
UserInputService.InputEnded:Connect(onPad)
local function dropPad()
	padState.steer = 0
	table.clear(padState.down)
end
UserInputService.GamepadDisconnected:Connect(dropPad)
UserInputService.WindowFocusReleased:Connect(function()
	window.away = true
	for _, held in UserInputService:GetKeysPressed() do
		window.dropped[held.KeyCode] = true
	end
	dropPad()
	recoverPress = nil
	InputState.throttle = InputState.throttle or InputState.brake -- as TouchHUD does when the brake is let go
	InputState.steer, InputState.brake, InputState.drift = 0, false, false
	InputState.launchHeld, InputState.glideHeld = false, false
end)
UserInputService.WindowFocused:Connect(function()
	window.away = false
end)
UserInputService.InputBegan:Connect(function(input)
	window.away = false -- whatever we were told, somebody is here
	window.dropped[input.KeyCode] = nil
end)

-- typing in the chat must not drive the rig
local chatBar = game:GetService("TextChatService"):FindFirstChildOfClass("ChatInputBarConfiguration")
local typing = false
local function key(code: Enum.KeyCode): boolean
	return not typing and not window.dropped[code] and UserInputService:IsKeyDown(code)
end

-- merges keyboard + touch + gamepad each frame; returns held states
local function readInputs(): (boolean, boolean, boolean, boolean)
	typing = UserInputService:GetFocusedTextBox() ~= nil or (chatBar ~= nil and chatBar.IsFocused)
	local kbSteer = 0
	if key(Enum.KeyCode.A) or key(Enum.KeyCode.Left) then
		kbSteer -= 1
	end
	if key(Enum.KeyCode.D) or key(Enum.KeyCode.Right) then
		kbSteer += 1
	end
	local pad = padState
	steerInput = math.clamp(kbSteer + InputState.steer + pad.steer, -1, 1)
	InputState.shownSteer = steerInput
	local throttle: boolean = key(Enum.KeyCode.W)
		or key(Enum.KeyCode.Up)
		or InputState.throttle
		or pad.down[Enum.KeyCode.ButtonR2]
	local braking = key(Enum.KeyCode.S)
		or key(Enum.KeyCode.Down)
		or InputState.brake
		or pad.down[Enum.KeyCode.ButtonL2]
	local spaceDown = key(Enum.KeyCode.Space) or pad.down[Enum.KeyCode.ButtonA]
	local launchHeld = spaceDown or InputState.launchHeld
	local glideHeld = spaceDown or InputState.glideHeld
	InputState.shownGlide = glideHeld
	local driftHeld = key(Enum.KeyCode.LeftShift) or InputState.drift or pad.down[Enum.KeyCode.ButtonR1]
	-- drift edges
	if driftHeld and not prevDriftHeld and launched then
		if loop.cued and airTime == 0 then
			loop.tapped = true -- judged where the rig is, in loopTiming
		elseif airTime > Tuning.TrickAfter then
			trickAsk = steerInput < -0.3 and "rollLeft" or steerInput > 0.3 and "rollRight" or braking and "back" or "front"
		else
			drifting = true
			driftTime, skidSide = 0, 0
		end
	elseif prevDriftHeld and not driftHeld and drifting then
		releaseDrift()
	end
	prevDriftHeld = driftHeld
	-- Locked during multiplayer countdowns; held through one, steam builds from GO. Chat or
	-- another window opening lets go of the key for us: that calls the launch off.
	-- Without a rig it only watches the button, and a hold goes on counting once there is one.
	local rigHere = chassis ~= nil and mover ~= nil and aligner ~= nil
	local said = LaunchGate.step(gate, launchHeld, launchLocked or typing or window.away, launched or not rigHere, charge)
	if said == "start" then
		charging = true
		charge = 0
		Bus.fire("chargeStart")
	elseif said == "go" then
		doLaunch()
	elseif said == "cancel" then
		charging, charge = false, 0
		State.charging, State.charge = false, 0
		unsquat()
	end
	return throttle, braking, glideHeld, driftHeld
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonY then
		recoverDown()
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonY then
		recoverUp()
	end
end)
Bus.on("recoverDown", recoverDown)
Bus.on("recoverUp", recoverUp)

-- ============ ground sampling (hover, docs/11) ============
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.CollisionGroup = "Racers" -- other rigs aren't ground

local CORNER_OFFSETS = {
	Vector3.new(0.8, 0, 0.8),
	Vector3.new(-0.8, 0, 0.8),
	Vector3.new(0.8, 0, -0.8),
	Vector3.new(-0.8, 0, -0.8),
}

-- Surface-relative sampling (Wild Geometry update): rays follow the KART'S
-- down, not world down — so loops, walls, and inverted road all register.
-- Returns grounded, average hit DISTANCE along the ray, normal, pad, ice,
-- kicker (a jump ramp), sceneryOnly (resting on terrain/ocean, not the track).
local function groundSample(): (boolean, number, Vector3, boolean, boolean, boolean, boolean)
	if not chassis then
		return false, 0, Vector3.yAxis, false, false, false, false
	end
	-- ignore ourselves, and the ghost bots / mode props we drive through
	local ignore: { Instance } = { chassis.Parent :: Instance }
	for _, extra in { player.Character, workspace:FindFirstChild("Bots"), workspace:FindFirstChild("ModeProps") } do
		if extra then
			table.insert(ignore, extra)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
	local halfY = Tuning.KartSize.Y / 2
	local rayLen = halfY + Tuning.RideHeight + Tuning.GroundRayMargin
	local down = -chassis.CFrame.UpVector
	local track = Course.of(player)
	local hits, sumDist, sumNormal = 0, 0, Vector3.zero
	local onBoostPad, onIce, onKicker, onTrack, onScenery = false, false, false, false, false
	State.ground = nil
	for _, off in CORNER_OFFSETS do
		local origin = (chassis.CFrame * CFrame.new(off.X * Tuning.KartSize.X / 2, 0, off.Z * Tuning.KartSize.Z / 2)).Position
		local result = workspace:Raycast(origin, down * rayLen, rayParams)
		if result then
			hits += 1
			sumDist += (result.Position - origin).Magnitude
			sumNormal += result.Normal
			local inst = result.Instance
			State.ground = inst
			if inst.Name == "BoostPad" then
				onBoostPad = true
			end
			if inst:GetAttribute("Ice") then
				onIce = true
			end
			if inst:GetAttribute("Kicker") then
				onKicker = true
				cannon = inst:GetAttribute("CannonFlat") and inst or nil
			end
			if track and inst:IsDescendantOf(track) then
				onTrack = true
			elseif inst == workspace.Terrain or inst.Name == "Ocean" then
				onScenery = true
			end
		end
	end
	if hits < 2 then
		return false, 0, Vector3.yAxis, false, false, false, false
	end
	return true, sumDist / hits, sumNormal.Unit, onBoostPad, onIce, onKicker, onScenery and not onTrack
end

-- ============ tricks ============
-- RigMotion turns the look; the chassis flies on level, so nothing here changes the flight.
-- About how long until the road is under the wheels again:
local function airLeft(): number
	local c = chassis
	if not c then
		return 0
	end
	-- from where the rig is going, since the road falls away ahead of it
	local hit = workspace:Raycast(c.Position + velDir * speed * 0.3, Vector3.new(0, -200, 0), rayParams)
	if not hit then
		return math.huge
	end
	local room = math.max(hit.Distance - Tuning.KartSize.Y / 2 - Tuning.RideHeight - Tuning.GroundRayMargin, 0)
	return (airVy + math.sqrt(airVy * airVy + 2 * Tuning.AirGravity * room)) / Tuning.AirGravity
end

local function flyTricks()
	local now = os.clock()
	if State.trick ~= "" and now - State.trickAt >= Tuning.TrickTime then
		State.trick = ""
		tricksDone += 1
	end
	local ask = trickAsk
	if not ask then
		return
	elseif State.trick ~= "" then
		if now - State.trickAt < Tuning.TrickTime * 0.4 then
			trickAsk = nil -- a double tap; one near the end waits its turn
		end
		return
	end
	trickAsk = nil
	if not raceOver and airLeft() > Tuning.TrickRoom then
		State.trick, State.trickAt = ask, now
		Bus.fire("trick", ask, tricksDone + 1)
	end
end

local function landTricks()
	local done, spinning = tricksDone, State.trick ~= ""
	if spinning and os.clock() - State.trickAt >= Tuning.TrickTime * Tuning.TrickNearly then
		done, spinning = done + 1, false
	end
	if spinning and work.catsFeet then -- lands on its feet
		done, spinning = math.max(done, 1), false
	end
	noTricks()
	if raceOver then
		return
	elseif spinning then
		speed *= Tuning.TrickBail
		Bus.fire("trickBailed")
	elseif done > 0 then
		if os.clock() >= frozenUntil then
			if State.maskFlight then -- a mask's own flight pays the least
				stageBoost(1)
			else
				stageBoost(math.min(done + (work.showOff and 1 or 0), 3), work.trickLasts)
			end
		end
		Bus.fire("trickLanded", done)
	end
end

local function updateLastNode()
	local anchor = nodeAnchor()
	if not anchor or not chassis then
		return
	end
	local bestDist, bestIdx, bestY = math.huge, lastNodeIdx, 0
	-- on a coil the nearest checkpoint can be one from the next turn down
	local furthest = (nodeDists[lastNodeIdx] or 0) + RaceLine.couldDrive(os.clock() - nodeAt)
	for _, node in anchor:GetChildren() do
		if node:IsA("Attachment") and (nodeDists[tonumber(node.Name:match("%d+")) or 1] or 0) <= furthest then
			local d = (node.WorldPosition - chassis.Position).Magnitude
			if d < bestDist then
				bestDist, bestIdx, bestY = d, tonumber(node.Name:match("%d+")) or 1, node.WorldPosition.Y
			end
		end
	end
	if bestDist < 60 and bestIdx >= lastNodeIdx then
		lastNodeIdx, nodeAt = bestIdx, os.clock()
		lastNodeY = bestY -- height of the checkpoint we'd respawn at (fall detection)
	end
end

-- ============ walls and wrong turns ============
local function turnToward(fwd: Vector3, goal: Vector3, normal: Vector3, most: number): Vector3
	local flat = goal - normal * goal:Dot(normal)
	if flat.Magnitude < 0.05 then
		return fwd
	end
	local angle = math.atan2(fwd:Cross(flat):Dot(normal), fwd:Dot(flat))
	return CFrame.fromAxisAngle(normal, math.clamp(angle, -most, most)):VectorToWorldSpace(fwd)
end

-- `speed` is what we ask for; a wall can refuse. Compare it with the ground really
-- covered: a blocked rig loses that speed and swings round to follow the road. One that
-- points back up the hill is told so, and turned round if it keeps going.
local RAIL_REACH = 3.5 -- studs from a road's edge to the middle of a rig whose side meets the rail
local function checkRoad(fwd: Vector3, normal: Vector3, dt: number): Vector3
	local prevRail = railSide
	railOut, railSide = nil, 0
	guide = Vector3.zero
	local l = road
	if not (l and chassis) or raceOver then
		State.wrongWay = false
		return fwd
	end
	local pos = chassis.Position
	if lastPos and dt > 0 then
		local step = (pos - lastPos).Magnitude / dt
		-- put back on the road, not driven; or a frame so long that the physics fell behind the
		-- clock, which looks just like a wall
		if step > 300 or dt > 0.08 then
			covered, blockedFor = speed, 0
		else
			covered += (step - covered) * (1 - math.exp(-10 * dt))
		end
	end
	lastPos = pos

	local d, h = l:NearestDist(pos, roadHint)
	roadHint = h
	roadDist = d
	local on, reach = l, l:HalfAt(d) - RAIL_REACH
	-- beside a shortcut: whichever road we are further inside is the one we are on
	local main = d
	local fork = RaceLine.forkAt(forks, main) or RaceLine.forkAt(forks, main + 30) or RaceLine.forkAt(forks, main - 30)
	State.onFork = false
	if fork then
		local fd = fork.line:NearestDist(pos)
		if fd > 4 and fd < fork.line.total - 4 then
			local f = RaceLine.frameAt(fork.line, fd):PointToObjectSpace(pos)
			local m = RaceLine.frameAt(l, main):PointToObjectSpace(pos)
			local within = fork.line:HalfAt(fd) - RAIL_REACH - math.abs(f.X) - math.max(math.abs(f.Y) - 8, 0)
			if within > reach - math.abs(m.X) - math.max(math.abs(m.Y) - 8, 0) then
				on, d, reach = fork.line, fd, fork.line:HalfAt(fd) - RAIL_REACH
				State.onFork = true
			end
		end
	end
	local ahead = on:TangentAt(math.min(d, on.total - 5))
	local curl = on:CurlAt(d)
	if curl > 0 then
		-- in a pipe: drive where you like, and as it opens out it brings you down again
		local across, way = RaceLine.sideOf(RaceLine.frameAt(on, d), curl, pos)
		if reach * curl < 2.9 and math.abs(across) > reach - 2 then
			local out = across > 0 and way or -way
			railOut, railSide = out, across > 0 and 1 or -1
			guide = -out * math.min((math.abs(across) - reach + 2) * 7, 110)
			fwd = turnToward(fwd, ahead, normal, math.rad(240) * dt)
		end
		blockedFor, covered = 0, speed
		wrongWayFor = fwd:Dot(ahead) < -0.25 and wrongWayFor + dt or 0
		State.wrongWay = wrongWayFor > 0.5
		return wrongWayFor > 1.1 and turnToward(fwd, ahead, normal, math.rad(170) * dt) or fwd
	end
	local right = ahead:Cross(on:UpAt(d))
	local centre = on:PosAt(d)
	if (pos - centre).Magnitude > 60 then
		State.wrongWay = false
		return fwd -- somewhere the line can't speak for
	end

	-- Slide along a rail, never up it: once a corner is over the rail, the hover takes its
	-- top for ground and lifts the rig right over the side.
	local off = (pos - centre):Dot(right)
	local outward = off > 0 and right or -right
	-- the nearer the rail, the less the nose may point at it
	local room = math.clamp((reach - 1 - math.abs(off)) / 9, 0, 1)
	local over = math.asin(math.clamp(fwd:Dot(outward), -1, 1)) - math.rad(3 + 72 * room)
	if room < 1 and over > 0 then
		fwd = turnToward(fwd, ahead, normal, math.min(over, math.rad(420) * dt))
	end
	if room == 0 then
		railOut, railSide = outward, off > 0 and 1 or -1 -- first: crash() tells which side it was
		if prevRail == 0 then -- just met it: how hard?
			crash(speed * velDir:Dot(outward) + shove:Dot(outward) * 0.5)
		end
	end

	-- the server takes a moment to let go of the rig at the start; that is not a wall
	blockedFor = os.clock() - launchedAt > 1 and speed > 16 and covered < speed * 0.6 and blockedFor + dt or 0
	if blockedFor > 0.12 then
		crash(speed - covered)
		speed = math.max(covered, 16, speed - 120 * dt)
		fwd = turnToward(fwd, ahead, normal, math.rad(200) * dt)
	elseif math.abs(off) > reach - 1.5 and speed > 36 then
		speed = math.max(36, speed - 26 * work.railCost * dt) -- scraping along a rail costs speed
	end

	wrongWayFor = fwd:Dot(ahead) < -0.25 and wrongWayFor + dt or 0
	State.wrongWay = wrongWayFor > 0.5
	if wrongWayFor > 1.1 then
		fwd = turnToward(fwd, ahead, normal, math.rad(170) * dt)
	end
	return fwd
end

-- fired: the numbers on the ramp end exactly on the far side
local function fire(ramp: BasePart, rig: BasePart)
	cannon = ramp
	local look = ramp.CFrame.LookVector
	heading = math.atan2(-look.X, -look.Z)
	speed = ramp:GetAttribute("CannonFlat") :: number
	airVy = ramp:GetAttribute("CannonUp") :: number
	flyingUntil = os.clock() + (ramp:GetAttribute("CannonTime") :: number)
	flownFrom, flownAt = rig.Position, os.clock()
	boostTimer, boostCap = 0, 0
	endMask(true) -- the cannon wins
	Bus.fire("airborne")
	Bus.fire("cannon")
end

-- On a slow machine a rig can cross the end of the ramp between two looks at the ground.
local function rampBelow(at: Vector3): BasePart?
	for _, ramp in ramps do
		local p = ramp.CFrame:PointToObjectSpace(at)
		if p.Z < 0 and p.Z > -ramp.Size.Z / 2 - 14 and math.abs(p.X) < ramp.Size.X / 2 and p.Y > -4 and p.Y < 16 then
			return ramp
		end
	end
	return nil
end

-- ============ loops: a tap at the top ============
-- The road itself says where each top is, so the ring on screen and the judging agree.
local function loopTiming()
	if State.onFork or raceOver then
		return
	end
	if loop.top and roadDist > loop.top + 90 then
		loop.top, loop.cued, loop.tapped, loop.hit = nil, false, false, false
	end
	local pace = math.max(speed, Tuning.LoopSpeed)
	if not loop.top then
		for _, top in loopTops do
			local eta = (top - roadDist) / pace
			if eta > 0.35 and eta < Tuning.LoopWarn then
				loop.top, loop.cued, loop.tapped, loop.hit = top, true, false, false
				if drifting then -- the button is wanted for something else now
					releaseDrift()
				end
				Bus.fire("loopCue", eta)
				break
			end
		end
	elseif loop.tapped then
		loop.tapped = false
		if not loop.hit and math.abs(roadDist - loop.top) < pace * Tuning.LoopWindow then
			loop.hit = true
			loop.chain += 1
			Bus.fire("loopPerfect", loop.chain)
		end
	end
end

-- ============ main loop ============
RunService.Heartbeat:Connect(function(dt)
	local throttle, braking, glideHeld = readInputs() -- also without a rig: see LaunchGate there
	if not chassis or not mover or not aligner then
		return
	end

	State.steer, State.braking = steerInput, braking
	if raceOver then
		throttle, braking, steerInput = false, false, 0
	end

	if charging then
		charge = math.min(Tuning.LaunchOverSteam, charge + dt / Tuning.LaunchChargeTime)
		State.charging, State.charge = true, charge
		squat(charge)
		return
	end
	if not launched then
		return
	end

	if not road and os.clock() > roadRetry then -- launched before the course had all arrived
		roadRetry = os.clock() + 0.5
		findRoad()
		if State.maskId ~= "" then
			task.spawn(surveyRoad)
		end
	end

	local grounded, groundDist, groundNormal, onBoostPad, onIce, onKicker, sceneryOnly = groundSample()

	if hopUntil > 0 and os.clock() < hopUntil then
		grounded = false -- a hop has just left it; the hover would pull it straight back
	end
	local gripping = using("grip")

	-- inverted-stick rule: too slow on a wall/ceiling = peel off and fall
	if grounded and groundNormal.Y < 0.15 and speed < Tuning.InvertMinSpeed and not gripping then
		grounded = false
	end

	-- touchdown after a real fall
	if grounded and not prevGrounded then
		local impact = -chassis.AssemblyLinearVelocity.Y
		if impact > 18 then
			Bus.fire("landed", impact)
		end
		landTricks()
		if flight then
			flight, hopUntil, State.maskFlight = nil, 0, false
			if using("hop") or using("float") then
				endMask()
			end
		end
	end
	airTime = grounded and 0 or airTime + dt
	-- take-off (docs/15 P12): seed our own vertical velocity from the road we just
	-- left. Leaving a jump ramp guarantees enough speed to clear its gap.
	if prevGrounded and not grounded then
		if lastOnKicker and cannon and not raceOver then
			fire(cannon, chassis)
		elseif lastOnKicker then
			speed = math.max(speed, Tuning.JumpLaunchSpeed)
			airVy = surfFwd.Y * speed + Tuning.JumpLift
			Bus.fire("airborne")
		else
			airVy = surfFwd.Y * speed
		end
	end
	if hopUp and not grounded then
		airVy = math.max(airVy, 0) + hopUp
		hopUp = nil
		Bus.fire("airborne")
	end
	if not grounded and not raceOver and os.clock() > flyingUntil then
		local ramp = rampBelow(chassis.Position)
		if ramp then
			fire(ramp, chassis)
		end
	end
	if grounded then
		trickAsk = nil
		flyingUntil = 0
		lastOnKicker = onKicker
		offTrackTime = sceneryOnly and offTrackTime + dt or 0
	end
	prevGrounded = grounded

	-- boost pad pickup
	onBoostPad = onBoostPad or laneBoost
	laneBoost = false
	if onBoostPad then
		-- a multiple of this rig's own ceiling: a fixed speed did nothing for a fast one
		boostCap = math.max(boostTimer > 0 and boostCap or 0, paced(ceiling() * Tuning.BoostPadLift))
		State.boostStage = 0
		boostTimer = math.max(boostTimer, Tuning.BoostPadDuration * work.padLasts)
		speed = math.max(speed, boostCap)
		if not prevOnBoostPad then
			Bus.fire("boostPad")
		end
	end
	prevOnBoostPad = onBoostPad
	if boostTimer > 0 then
		boostTimer -= dt
		if boostTimer <= 0 then
			boostCap = 0
		end
	end

	-- a mask's ability: it runs out, or pulls
	local r = running
	if r and os.clock() >= r.untilAt then
		endMask()
	elseif r and r.move.kind == "pull" then
		local pulled = scaled(r.move.cap or 0)
		if InputState.racerAhead then
			boostCap = math.max(boostCap, pulled)
			if speed < boostCap and grounded and not braking then
				speed = math.min(speed + Tuning.MaskPullRate * dt, boostCap)
			end
		elseif boostCap == pulled then
			boostCap = r.baseCap -- nobody there any more
		end
	end

	-- steering
	local statHandlingPre = (player:GetAttribute("StatHandling") :: number?) or 1
	local statAir = (player:GetAttribute("StatAir") :: number?) or 1
	local speedFrac = math.clamp(speed / Tuning.DownhillMaxSpeed, 0, 1)
	local steerRate = math.rad(Tuning.SteerRateDeg) * statHandlingPre * (1 - work.turnFade * speedFrac)
	-- past racing speed the road comes faster, so the wheel must answer faster too
	steerRate *= math.clamp(speed / Tuning.DownhillMaxSpeed, 1, 1.4)
	local turn = steerInput * steerRate -- rad/s, right is positive
	if grounded and drifting then
		if skidSide == 0 and math.abs(steerInput) > 0.25 then
			skidSide = math.sign(steerInput)
		end
		-- One side for the whole skid. The stick tightens or widens it, and only turning in
		-- charges fast; wiggling down a straight earns nothing.
		local into = steerInput * skidSide
		if skidSide ~= 0 then
			local hold, tight, wide = Tuning.DriftTurn[1], Tuning.DriftTurn[2], Tuning.DriftTurn[3]
			local rate = into >= 0 and hold + (tight * work.claw - hold) * into or hold + (hold - wide) * into
			turn = skidSide * math.rad(rate) * statHandlingPre * math.clamp(speed / Tuning.DownhillMaxSpeed, 0.6, 1.4)
		end
		local chargeRate = skidSide == 0 and 0 or into > -0.25 and 0.85 + (Tuning.DriftChargeSteerBonus - 0.85) * math.max(into, 0) or 0
		if chargeRate > 0 then
			chargeRate = math.max(chargeRate, work.charge)
		end
		local boil = using("boil")
		driftTime += dt * chargeRate * ((player:GetAttribute("StatDrift") :: number?) or 1) * (boil and boil.skid or 1)
		local stage = currentDriftStage()
		if stage > driftStage then
			driftStage = stage
			Bus.fire("skidStage", stage)
		end
	elseif not grounded then
		steerRate = math.rad(Tuning.AirControlDeg) * statAir * work.airTurn
		if glideHeld then
			steerRate = math.min(steerRate * Tuning.GlideAirSteerMult, math.rad(Tuning.AirControlMost))
		end
		if flight then
			steerRate = math.rad(using("float") and Tuning.SteerRateDeg or Tuning.MaskHopSteerDeg)
		end
		turn = steerInput * steerRate
	end
	if gripping then
		turn *= gripping.steer or 1
	end
	if not grounded and os.clock() > flyingUntil then
		heading -= turn * dt
	end
	local flown: Vector3? = nil -- a mask's flight goes where the road goes
	if flight and not grounded then
		heading, flown = MaskFlight.follow(flight, chassis.Position, heading, speed, math.abs(steerInput) > 0.1, dt)
		if road then -- keeps its place on the course meanwhile: it may land a long way on
			roadDist, roadHint = road:NearestDist(chassis.Position, roadHint)
		end
	end
	local headingDir = Vector3.new(-math.sin(heading), 0, -math.cos(heading))

	-- kart stats from the equipped loadout (server-published attributes)
	local statTop = topStat()
	local statAccel = (player:GetAttribute("StatAccel") :: number?) or 1
	local statHandling = (player:GetAttribute("StatHandling") :: number?) or 1

	if grounded then
		local normal = groundNormal
		-- Wild Geometry: the PERSISTENT steered forward (surfFwd) lives on the
		-- surface. Project it onto the current plane (continuity across slope
		-- changes), rotate it around the surface NORMAL by the steering input
		-- at full authority — velDir then chases it through grip. This is the
		-- steering-vs-grip separation the original heading model had.
		local fwdOnSlope = surfFwd - normal * surfFwd:Dot(normal)
		if fwdOnSlope.Magnitude < 0.05 then
			local look = chassis.CFrame.LookVector
			fwdOnSlope = look - normal * look:Dot(normal)
		end
		fwdOnSlope = fwdOnSlope.Unit
		if turn * railSide <= 0 and turn ~= 0 then -- steering into a rail does nothing
			fwdOnSlope = CFrame.fromAxisAngle(normal, -turn * dt):VectorToWorldSpace(fwdOnSlope)
		end
		fwdOnSlope = checkRoad(fwdOnSlope, normal, dt)
		surfFwd = fwdOnSlope
		-- keep world heading synced so leaving the ground feels continuous
		local flatFwd = Vector3.new(fwdOnSlope.X, 0, fwdOnSlope.Z)
		if flatFwd.Magnitude > 0.05 then
			heading = math.atan2(-flatFwd.X, -flatFwd.Z)
		end

		-- slope force: steeper = stronger (∝ sin); uphill costs at UphillDecelFactor
		local slopeAccel = -fwdOnSlope.Y * workspace.Gravity * Tuning.SlopeAccelFactor / 9.81
		if slopeAccel < 0 then
			slopeAccel *= Tuning.UphillDecelFactor
		else
			slopeAccel *= 1 + (statAccel - 1) * 0.5
		end

		-- engine/coast/brake (docs/12 speed model)
		local engineTop = Tuning.EngineTopSpeed * statTop
		local accel = slopeAccel
		if braking then -- always slows you: a steep hill used to pull harder than the brake
			accel = math.min(accel, 0) - Tuning.BrakeDecel
		elseif throttle then
			if speed < engineTop then
				accel += Tuning.EngineAccel * statAccel * work.pickup
			elseif slopeAccel > -3 and speed < ceiling() * slopeLift then
				accel = math.max(accel, Tuning.CatchUpAccel * statAccel * work.pickup)
			end
		else
			if slopeAccel <= 0.5 then -- flat or uphill: coast bleed
				accel -= Tuning.CoastDecel
			end
		end
		if not braking and speed < ceiling() * (slopeLift + draftLift) then
			accel += draftPull
		end
		local before = speed
		speed += accel * dt
		local launching = os.clock() < surgeUntil and boostTimer > 0 and not braking and os.clock() >= frozenUntil
		if launching and speed < surgeTo then
			speed = math.min(speed + Tuning.LaunchPull * dt, surgeTo)
			before = speed
		end
		if raceOver then -- the road ends soon after the line, so stop well before it
			speed = math.max(0, speed - Tuning.FinishDecel * dt)
		end

		-- stalled by a rival: crawl until it wears off
		if os.clock() < frozenUntil and grounded then -- hit in the air, you stall on landing
			speed = math.max(math.min(speed, 26), speed - 90 * dt)
		elseif windDue then
			windDue = false
			if not raceOver then
				stageBoost(1)
				Hud.flash("SECOND WIND!", 1, Tuning.DriftColors[1])
			end
		elseif regain > 0 then -- and then the lost speed comes back quickly
			if braking or speed >= regain then
				regain = 0
			else
				speed = math.min(speed + Tuning.RegainRate * work.pickup * dt, regain)
			end
		end

		-- caps: engine / downhill / boost overrides; above cap = gentle bleed
		-- top speed lifts the DOWNHILL ceiling too; this is a downhill game, so a cap
		-- shared by every rig would make speed parts pointless
		local lo, hi = Tuning.SlopeRange[1], Tuning.SlopeRange[2]
		local steep = math.clamp((-fwdOnSlope.Y - lo) / (hi - lo), 0, 1)
		-- straight down is another matter altogether
		local falling = math.clamp((-fwdOnSlope.Y - 0.5) / 0.4, 0, 1)
		local lift = work.gentle + (Tuning.SlopeCeiling[2] - work.gentle) * steep + Tuning.PlungeLift * falling
		slopeLift += (lift - slopeLift) * (1 - math.exp(-(lift > slopeLift and falling > 0 and 5 or 1.2) * dt))
		local downhillMax = ceiling() * (slopeLift + draftLift)
		boostCap = paced(boostCap)
		local cap = math.max(boostTimer > 0 and boostCap or 0, downhillMax)
		if speed > cap then -- a boost that has run out fades; nothing else gets past the cap
			speed = math.max(cap, math.min(speed, before) - (os.clock() - launchedAt < 3.5 and Tuning.LaunchSettle or Tuning.BoostFade * work.fade) * dt)
		end
		-- a boost may only ever raise the limit: a small one mid-descent must not brake
		local softCap = math.max(boostTimer > 0 and boostCap or 0, slopeAccel > 0.5 and downhillMax or engineTop)
		if speed > softCap then
			speed = math.max(softCap, speed - Tuning.ExcessDecay * dt)
		end
		speed = math.max(speed, 0)

		loopTiming()
		-- No road here climbs like this but a loop's. It holds its speed all the way over,
		-- and the drop out of the far side is worth something.
		if normal.Y < 0.85 and not raceOver and not braking and os.clock() >= frozenUntil then
			if normal.Y < -0.5 then
				inLoop = true
			end
			if (inLoop or fwdOnSlope.Y > 0.5) and before < Tuning.LoopSpeed then
				speed = math.max(speed, math.min(before + Tuning.LoopPull * dt, Tuning.LoopSpeed))
			end
		elseif inLoop and normal.Y > 0.9 then
			inLoop = false
			if not raceOver then
				boostCap = math.max(boostTimer > 0 and boostCap or 0, paced(ceiling() * (loop.hit and Tuning.LoopPerfectLift or Tuning.LoopExitLift)))
				boostTimer = math.max(boostTimer, (loop.hit and Tuning.LoopPerfectDuration or Tuning.LoopExitDuration) * work.padLasts)
				if loop.cued and not loop.hit then
					loop.chain = 0
					Bus.fire("loopMissed")
				end
				loop.top, loop.cued, loop.hit, loop.tapped = nil, false, false, false
				speed = math.max(speed, boostCap)
				State.boostStage = 0
				Bus.fire("loopDone")
			end
		end

		-- grip: velocity chases heading (loose in a skid; looser still on ice)
		local grip = drifting and Tuning.DriftGrip or Tuning.Grip * work.bite
		if gripping then -- ice is only road to it
			grip *= Tuning.MaskGrip
		elseif onIce and work.claw == 1 then
			grip *= 0.5
		end
		velDir -= normal * (velDir:Dot(normal) * Tuning.CrestFollow) -- or a fast rig leaves the road at a crest
		velDir = velDir:Lerp(fwdOnSlope, math.clamp(grip * dt, 0, 1))
		if railOut then
			velDir -= railOut * math.max(velDir:Dot(railOut), 0)
		end
		if velDir.Magnitude > 0.001 then
			velDir = velDir.Unit
		end

		-- hover servo along the SURFACE NORMAL (works upside down): hold the
		-- ride distance measured along the kart's own down-ray
		local targetDist = Tuning.RideHeight + Tuning.KartSize.Y / 2
		local hoverVel =
			math.clamp((targetDist - groundDist) * Tuning.HoverGain, -Tuning.HoverMaxVel, Tuning.HoverMaxVel)

		mover.MaxForce = math.huge
		mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		shove -= normal * shove:Dot(normal)
		if railOut then
			shove -= railOut * math.max(shove:Dot(railOut), 0)
		end
		mover.VectorVelocity = velDir * speed + normal * hoverVel + shove + guide
		shove *= math.exp(-Tuning.BumpFade * dt)

		-- Lean and rock for show. Steering and hover read the road, not the body, so this
		-- costs nothing; it stays off in loops and against rails, where the rig fits tightly.
		local free = normal.Y > 0.7 and railSide == 0
		local ease = 1 - math.exp(-7 * dt)
		local fast = math.min(speed / Tuning.DownhillMaxSpeed, 1)
		local roll = free and -steerInput * fast * math.rad(drifting and 4 or 2.5) or 0
		local pitch = 0
		if free then
			pitch = (boostTimer > 0 and 2 or 0) - (braking and speed > 10 and 2 or 0) + 5 * lurch
		end
		lurch *= math.exp(-3.5 * dt)
		local swing = free and drifting and speed > 12 and -(skidSide ~= 0 and skidSide * math.clamp(0.75 + 0.25 * steerInput * skidSide, 0.5, 1) or steerInput) * math.rad(Tuning.DriftBodyYawDeg) or 0
		slide += (swing - slide) * ease
		leanRoll += (roll - leanRoll) * ease
		leanPitch += (math.rad(pitch) - leanPitch) * ease
		aligner.CFrame = CFrame.lookAt(Vector3.zero, fwdOnSlope, normal) * CFrame.Angles(leanPitch, slide, leanRoll)
	else
		-- airborne
		slide *= math.exp(-7 * dt)
		if drifting then
			releaseDrift() -- can't skid in the air; bank whatever you charged
		end
		flyTricks()
		local gliding = glideHeld and os.clock() > flyingUntil
		if flight then
			-- something is coming that nobody should fly into: down in time for it
			if running and MaskFlight.mustLand(flight, chassis.Position, airVy, speed, Tuning.AirGravity) then
				endMask()
			end
			gliding = gliding and running ~= nil -- or holding glide would fly the whole course
		end
		if cannon and os.clock() < flyingUntil then
			speed = cannon:GetAttribute("CannonFlat") :: number
			shove = Vector3.zero
		end
		local flat = flown or Vector3.new(headingDir.X, 0, headingDir.Z).Unit * speed
		velDir = Vector3.new(headingDir.X, 0, headingDir.Z).Unit -- landings re-project from this
		surfFwd = velDir
		mover.MaxForce = math.huge
		-- flight on the kart's OWN gravity (docs/15 P12) — workspace gravity (196)
		-- dropped karts like stones. Feeding back the real velocity lets collisions
		-- (a rail, the landing lip) stop the fall instead of driving through them.
		if cannon and os.clock() < flyingUntil then
			-- Worked out from the ground covered: on a slow machine the physics falls behind the
			-- clock, and a flight timed by the clock comes down short of the far side.
			local whole = cannon:GetAttribute("CannonTime") :: number
			local up = cannon:GetAttribute("CannonUp") :: number
			local gone = chassis.Position - flownFrom
			local t = math.max(gone:Dot(velDir) / speed, 0)
			if os.clock() - flownAt < whole * 3 + 1 then
				flyingUntil = os.clock() + math.max(whole - t, 0)
			end
			local arc = up * t - Tuning.AirGravity * t * t / 2
			airVy = up - Tuning.AirGravity * (t + dt / 2) + math.clamp((arc - gone.Y) * 4, -25, 25)
		else
			local most = math.max(5, 2 * Tuning.AirGravity * dt)
			airVy = math.max(airVy - Tuning.AirGravity * dt, chassis.AssemblyLinearVelocity.Y - most, -Tuning.AirMaxFallSpeed)
		end
		if gliding then
			local worn = Masks.byId[State.maskId]
			airVy = math.max(airVy, -Tuning.GlideFallSpeed * (worn and worn.glide or 1) / statAir)
		end
		local floating = using("float")
		if floating then
			airVy = math.max(airVy, -(floating.fall or Tuning.GlideFallSpeed))
		end
		mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		if cannon and os.clock() < flyingUntil then -- aim: drift a little to either side, never off the landing
			local right = velDir:Cross(Vector3.yAxis)
			local off = (chassis.Position - cannon.Position):Dot(right)
			if off * steerInput < 0 or math.abs(off) < Tuning.CannonReach then
				flat += right * (steerInput * Tuning.CannonAside)
			end
		end
		mover.VectorVelocity = Vector3.new(flat.X, airVy, flat.Z)
		local levelCF = CFrame.fromOrientation(0, heading, 0)
		aligner.CFrame = aligner.CFrame:Lerp(levelCF, math.clamp(Tuning.LevelOutRate * dt, 0, 1))
	end

	updateLastNode()

	setSkid(grounded and drifting and speed > 12)
	-- the rig bobs on and off a rail many times a second; that is one long scrape
	if grounded and railSide ~= 0 and speed > 24 then
		scrapeHold = 0.15
		State.railSide = railSide
	else
		scrapeHold = math.max(scrapeHold - dt, 0)
	end
	setScrape(grounded and scrapeHold > 0)
	State.speed, State.grounded = speed, grounded
	if grounded then
		State.normal, State.groundDist = groundNormal, groundDist
	end
	State.slide = slide
	State.drifting, State.driftTime, State.stage = drifting, driftTime, driftStage
	State.boost = math.max(boostTimer, 0)
	local now = os.clock()
	State.maskOk = running == nil
		and flight == nil
		and not raceOver
		and not respawning
		and now >= flyingUntil
		and now >= frozenUntil
		and now - launchedAt >= Masks.FIRST_USE
	lookAhead(now)

	-- recovery (docs/15 P12): fell well below the last checkpoint, or stuck resting
	-- on scenery (terrain/ocean) instead of the track. FallY stays as a backstop.
	local fellBelowCheckpoint = not grounded
		and os.clock() > flyingUntil + 0.6
		and lastNodeY ~= nil
		and chassis.Position.Y < (lastNodeY :: number) - Tuning.FallBelowNode
	if chassis.Position.Y < Tuning.FallY or fellBelowCheckpoint or offTrackTime > Tuning.OffTrackRespawnTime then
		offTrackTime = 0
		fallRespawn()
	end
end)
