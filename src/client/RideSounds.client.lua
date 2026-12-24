--!strict
-- The big moments, as big as they look: cannons, long drops, pipes and air tricks. Loops
-- follow the rig, one-shots answer ClientBus. Every sound is made once, up front, and lives
-- in a group under "Effects". Ids and levels are in GameConfig.ride.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Config = require(Shared:WaitForChild("GameConfig"))
local Course = require(Shared:WaitForChild("Course"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))
local State = require(Shared:WaitForChild("DriveState"))

local player = Players.LocalPlayer
local effects = SoundService:WaitForChild("Effects") :: SoundGroup
local rigGroup = effects:WaitForChild("Rig") :: SoundGroup -- engine, wind and tyres

local RUN_UP = 110 -- studs before a cannon's mouth where the pressure starts
local FALL_FROM, FALL_FULL = 36, 95 -- studs/s downward: first wind, all of it
local LONGEST_FLIGHT = 8 -- seconds

local group = Instance.new("SoundGroup")
group.Name = "Ride"
group.Volume = 0
group.Parent = effects

local sounds: { [string]: Sound } = {}
local all: { Instance } = {}
for name, def in Config.ride do
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = "rbxassetid://" .. tostring(def[1])
	s.PlaybackSpeed = def[3] or 1
	s.Volume = 0
	s.SoundGroup = group
	s.Parent = group
	sounds[name] = s
	table.insert(all, s)
end
local LOOPS = { "pressure", "flight", "dive" }
for _, name in LOOPS do
	sounds[name].Looped = true
end
local dull = Instance.new("EqualizerSoundEffect")
dull.LowGain, dull.MidGain, dull.HighGain = 3, -10, -30
dull.Parent = sounds.thud

-- no louder than SoundController's ceiling, by how loud each recording has turned out to be
local peaks: { [string]: number } = {}
local asked: { [string]: number } = {} -- one-shots playing now
local function held(name: string, volume: number): number
	local ceiling = (effects:GetAttribute("Ceiling") :: number?) or 0.2
	return math.min(volume, ceiling / math.max(peaks[name] or 0.6, 0.05))
end

local function racing(): boolean
	return State.phase == "rolling" or State.phase == "over"
end
local function shot(name: string, loudness: number?, pitch: number?)
	if not racing() then
		return
	end
	local def, s = Config.ride[name], sounds[name]
	if s.IsPlaying and s.TimePosition < 0.12 then
		return
	end
	asked[name] = def[2] * (loudness or 1)
	s.Volume = held(name, asked[name])
	s.PlaybackSpeed = (def[3] or 1) * (pitch or 1) * (0.98 + math.random() * 0.04)
	s.TimePosition = 0
	s:Play()
end

-- ============ the pipe ============
local reverb = Instance.new("ReverbSoundEffect")
reverb.DecayTime, reverb.Density, reverb.Diffusion = 1.8, 1, 0.7
reverb.DryLevel, reverb.WetLevel, reverb.Enabled = 0, -40, false
reverb.Parent = rigGroup
local echo = Instance.new("EchoSoundEffect") -- the far wall
echo.Delay, echo.Feedback, echo.DryLevel, echo.WetLevel, echo.Enabled = 0.11, 0.3, 0, -40, false
echo.Parent = rigGroup
local hollow = Instance.new("EqualizerSoundEffect")
hollow.LowGain, hollow.MidGain, hollow.HighGain, hollow.Enabled = 0, 0, 0, false
hollow.Parent = rigGroup

-- ============ the course ============
local playing = false
local line: SplineUtil.Spline? = nil
local forks: { RaceLine.Fork } = {}
local cannons: { [Instance]: CFrame } = {} -- the last piece of each ramp
local watching: RBXScriptConnection? = nil
local loadRun = 0

local function noteCannon(part: Instance)
	if part:IsA("BasePart") and part:GetAttribute("CannonFlat") then
		cannons[part] = part.CFrame
	end
end
local function load()
	loadRun += 1
	local mine = loadRun
	if watching then
		watching:Disconnect()
		watching = nil
	end
	line, forks = nil, {}
	table.clear(cannons)
	if not playing then
		return
	end
	local track = Course.waitFor(Course.idOf(player), 40)
	if not track or loadRun ~= mine then
		return
	end
	line = RaceLine.fromTrack(track)
	forks = RaceLine.forksOf(track, line)
	watching = track.DescendantAdded:Connect(noteCannon) -- far pieces may stream in later
	for _, part in track:GetDescendants() do
		noteCannon(part)
	end
end
Bus.on("playMode", function(on: boolean)
	playing = on
	load()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(load)

-- 0 in the open, 1 with road all the way round
local function closedIn(at: Vector3): number
	local main = line
	if not main then
		return 0
	end
	local most = 0
	local function look(l: SplineUtil.Spline)
		local d = l:NearestDist(at)
		local curl = l:CurlAt(d)
		if curl > 0.004 and (l:PosAt(d) - at).Magnitude < 2 / curl + 12 then
			most = math.max(most, math.clamp((l:HalfAt(d) * curl - 1.3) / 1.5, 0, 1))
		end
	end
	if State.onFork then
		for _, fork in forks do
			look(fork.line)
		end
	else
		look(main)
	end
	return most
end

-- how far up a cannon's barrel we are, 0 to 1
local function runUp(at: Vector3, velocity: Vector3): number
	local most = 0
	for _, cf in cannons do
		local p = cf:PointToObjectSpace(at)
		if p.Z > -8 and p.Z < RUN_UP and math.abs(p.X) < 40 and math.abs(p.Y) < 45 and velocity:Dot(cf.LookVector) > 15 then
			most = math.max(most, 1 - math.max(p.Z, 0) / RUN_UP)
		end
	end
	return most
end

-- ============ moments ============
local firedAt = 0 -- 0: not in a cannon's flight
Bus.on("cannon", function()
	firedAt = os.clock()
	sounds.pressure.Volume = 0
	shot("boom")
	shot("crack")
	shot("steam")
	Bus.fire("duckMusic", 0.65, 1)
end)
Bus.on("landed", function(impact: number?)
	if firedAt == 0 then
		return
	end
	firedAt = 0
	local hard = math.clamp((impact or 50) / 70, 0.6, 1)
	shot("slam", hard)
	shot("slamBody", hard)
	Bus.fire("duckMusic", 0.75, 0.5)
end)

Bus.on("trick", function(_name: string, count: number?)
	-- each one in the same flight a step higher, and no higher than the fourth
	local step = math.clamp((count or 1) - 1, 0, 3)
	shot("spin", 1, 0.9 + step * 0.11)
	shot("spinAir", 1, 0.9 + step * 0.08)
end)
local chordRun = 0
Bus.on("trickLanded", function(count: number?)
	local n = math.clamp(count or 1, 1, 3)
	chordRun += 1
	local mine = chordRun
	-- one trick: two notes; two: the whole chord; three: louder, over a zoom
	local notes = n == 1 and { "chordLow", "chordHigh" } or { "chordLow", "chordMid", "chordHigh" }
	shot("landAir", 0.5 + n * 0.17)
	if n == 3 then
		Bus.fire("duckMusic", 0.8, 0.6)
	end
	for _, name in notes do
		if chordRun ~= mine then
			return
		end
		shot(name, 0.7 + n * 0.1)
		task.wait(0.12)
	end
end)
Bus.on("trickBailed", function()
	shot("thud")
end)
Bus.on("geyser", function()
	shot("jet")
	Bus.fire("duckMusic", 0.75, 0.6)
end)
Bus.on("bumperHit", function()
	shot("pop")
end)
Bus.on("reset", function()
	firedAt = 0
	chordRun += 1
end)

-- ============ every frame ============
local inPipe, pipeNow, nextLook = 0, 0, 0
local function follow(name: string, share: number, rise: number, fall: number, dt: number)
	local s = sounds[name]
	local target = share * Config.ride[name][2]
	if target > 0.01 and not s.IsPlaying then
		s.TimePosition = math.random() * s.TimeLength * 0.5
		s:Play()
	end
	if s.IsPlaying then
		s.Volume += (target - s.Volume) * (1 - math.exp(-(target > s.Volume and rise or fall) * dt))
		if target <= 0.01 and s.Volume < 0.004 then
			s.Volume = 0
			s:Stop()
		end
	end
end

RunService.Heartbeat:Connect(function(dt)
	for name, volume in asked do
		local s = sounds[name]
		if s.IsPlaying then
			peaks[name] = math.max(peaks[name] or 0.6, s.PlaybackLoudness / 1000)
			s.Volume = held(name, volume)
		else
			asked[name] = nil
		end
	end
	local chassis = State.chassis
	local live = playing and racing() and chassis ~= nil
	if live then
		group.Volume = 1
	elseif group.Volume > 0 then -- the race is left: everything sinks together
		group.Volume = math.max(group.Volume - dt / 0.3, 0)
		if group.Volume == 0 then
			for _, s in sounds do
				s:Stop()
			end
		end
	end

	local pressure, flight, dive = 0, 0, 0
	pipeNow = live and pipeNow or 0
	if live and chassis then
		local at, velocity = chassis.Position, chassis.AssemblyLinearVelocity
		local now = os.clock()
		if now >= nextLook then
			nextLook = now + 0.1
			pipeNow = closedIn(at)
		end
		local flown = now - firedAt
		if firedAt > 0 and (flown > LONGEST_FLIGHT or State.grounded and flown > 0.3) then
			firedAt = 0 -- a soft touchdown, or put back on the road
		end
		if firedAt > 0 then
			flight = math.clamp(flown / 0.5, 0.2, 1)
		elseif State.phase == "rolling" and State.grounded then
			pressure = runUp(at, velocity) ^ 1.5
		end
		dive = math.clamp((-velocity.Y - FALL_FROM) / (FALL_FULL - FALL_FROM), 0, 1)
	end
	sounds.pressure.PlaybackSpeed = 0.85 + pressure * 0.35
	sounds.flight.PlaybackSpeed = 0.95 + flight * 0.1
	sounds.dive.PlaybackSpeed = 0.88 + dive * 0.2
	follow("pressure", pressure, 12, 14, dt)
	follow("flight", flight, 6, 4, dt)
	follow("dive", dive * (flight > 0 and 0.5 or 1), 4, 2.2, dt)

	inPipe += (pipeNow - inPipe) * (1 - math.exp(-6 * dt))
	local on = inPipe > 0.02
	if reverb.Enabled ~= on then
		reverb.Enabled, echo.Enabled, hollow.Enabled = on, on, on
	end
	if on then
		local open = math.sqrt(inPipe) -- decibels: most of the way there is silent
		reverb.WetLevel = -40 + 36 * open
		echo.WetLevel = -40 + 28 * open
		hollow.MidGain, hollow.HighGain = 2 * inPipe, -7 * inPipe
	end
end)

task.spawn(function()
	ContentProvider:PreloadAsync(all)
end)
