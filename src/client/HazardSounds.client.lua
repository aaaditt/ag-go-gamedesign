--!strict
-- What the moving things on the road sound like, from where they stand. The same clock and
-- numbers that move them (Hazards.pose) time the sounds. The nearest four within earshot
-- have a voice each, and the voices are reused. Ids and levels are in GameConfig.hazards.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Config = require(Shared:WaitForChild("GameConfig"))
local Course = require(Shared:WaitForChild("Course"))
local Hazards = require(Shared:WaitForChild("Hazards"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))

local player = Players.LocalPlayer
local VOICES = 4
local REACH = 200 -- studs from the camera
local FADE = 0.12 -- seconds to let go of a voice

local group = Instance.new("SoundGroup")
group.Name = "Hazards"
local effects = SoundService:WaitForChild("Effects")
group.Parent = effects
do
	local eq = Instance.new("EqualizerSoundEffect") -- takes the crack off wood and metal
	eq.LowGain, eq.MidGain, eq.HighGain = 0, -1, -6
	eq.Parent = group
end
-- no louder than SoundController's ceiling, by how loud each recording has turned out to be
local peaks: { [string]: number } = {}
local function held(s: Sound, volume: number): number
	local ceiling = (effects:GetAttribute("Ceiling") :: number?) or 0.2
	local peak = math.max(peaks[s.SoundId] or 0.5, s.PlaybackLoudness / 1000)
	peaks[s.SoundId] = peak
	return math.min(volume, ceiling / peak)
end

-- Those that strike: at which points of their round (0 to 1) the sound should peak, how many
-- seconds into the sound that is, and how long to hold it before it dies away.
type Beat = { at: { number }, lead: number, hold: number, fade: number }
local BEATS: { [string]: Beat } = {
	pendulum = { at = { 0, 0.5 }, lead = 0.4, hold = 0.8, fade = 0.5 }, -- through the bottom of its swing
	stomper = { at = { 0.64 }, lead = 0.02, hold = 0.9, fade = 0.9 }, -- as it lands
	sweeper = { at = { 0, 0.5 }, lead = 0.2, hold = 1, fade = 0.6 },
	doors = { at = { 0.83 }, lead = 0.02, hold = 0.25, fade = 0.3 }, -- as they meet
}
local BOING = { hold = 0.7, fade = 0.5 }

type Voice = {
	at: Attachment,
	sound: Sound,
	h: Hazards.Placed?,
	leaving: boolean, -- fading, then free
	round: number?, -- where in its round it was last frame
	struck: number, -- os.clock() of the last strike
}
local voices: { Voice } = {}
for i = 1, VOICES do
	local at = Instance.new("Attachment")
	at.Name = "HazardSound"
	at.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.Volume = 0
	s.SoundGroup = group
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance, s.RollOffMaxDistance = 28, REACH
	s.Parent = at
	voices[i] = { at = at, sound = s, h = nil, leaving = false, round = nil, struck = -math.huge }
end

local list: { Hazards.Placed } = {}
local playing = false
local loadRun = 0
local function load()
	loadRun += 1
	local mine = loadRun
	list = {}
	local challenge = (player:GetAttribute("ChallengeId") :: string?) or ""
	if not playing or challenge:find("_gates") or challenge:find("_cogs") then
		return -- HazardView leaves them out there too
	end
	local id = Course.idOf(player)
	local track = Course.waitFor(id, 40)
	local line = track and RaceLine.fromTrack(track)
	if track and line and loadRun == mine then
		list = Hazards.of(track, line, id)
	end
end
Bus.on("playMode", function(on: boolean)
	playing = on
	load()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(load)
player:GetAttributeChangedSignal("ChallengeId"):Connect(load)

local function strike(v: Voice, pitch: number)
	local s = v.sound
	v.struck = os.clock()
	s.PlaybackSpeed = pitch * (0.97 + math.random() * 0.06)
	s.TimePosition = 0
	s:Play()
end
Bus.on("bumperHit", function(h: Hazards.Placed)
	for _, v in voices do
		if v.h == h and not v.leaving then
			strike(v, Config.hazards.bumpers[3])
		end
	end
end)

-- hands the voices to the nearest hazards; one that keeps its place keeps its voice
local function share(eye: Vector3)
	local near: { { h: Hazards.Placed, gap: number } } = {}
	for _, h in list do
		local gap = (h.cf.Position - eye).Magnitude
		if gap < REACH then
			table.insert(near, { h = h, gap = gap })
		end
	end
	table.sort(near, function(a, b)
		return a.gap < b.gap
	end)
	local wanted: { [Hazards.Placed]: boolean } = {}
	for i = 1, math.min(#near, VOICES) do
		wanted[near[i].h] = true
	end
	for _, v in voices do
		local h = v.h
		if h then
			v.leaving = not wanted[h]
			wanted[h] = nil
		end
	end
	for i = 1, math.min(#near, VOICES) do
		local h = near[i].h
		if not wanted[h] then
			continue
		end
		for _, v in voices do
			if not v.h then
				local def = Config.hazards[h.kind]
				v.h, v.leaving, v.round, v.struck = h, false, nil, -math.huge
				v.sound.SoundId = "rbxassetid://" .. tostring(def[1])
				v.sound.PlaybackSpeed = def[3]
				v.sound.Looped = h.kind == "roller" or h.kind == "geyser"
				break
			end
		end
	end
end

local function fading(since: number, hold: number, fade: number): number
	return 1 - math.clamp((since - hold) / fade, 0, 1)
end

local function run(v: Voice, h: Hazards.Placed, t: number, now: number, dt: number)
	local def, s = Config.hazards[h.kind], v.sound
	local a, b, c = Hazards.pose(h, t)
	local u = (t / h.period + h.phase) % 1
	local where = Hazards.on(h, h.lane).Position
	local loud, ease = 0, 1
	local beat = BEATS[h.kind]
	if beat then
		if h.kind == "pendulum" then
			where = (h.cf * CFrame.new(a, b, 0)).Position
		elseif h.kind == "sweeper" then
			where = (h.cf * CFrame.new(a, 4, 0) * CFrame.Angles(0, c, 0) * CFrame.new(h.reach * 0.6, 0, 0)).Position
		end
		local was = v.round
		for _, at in beat.at do
			local mark = at - beat.lead * def[3] / h.period
			-- passed it since last frame? (the shared clock may slip back a little)
			if was and (u - mark) % 1 < 0.2 and (was - mark) % 1 > 0.8 and now - v.struck > 0.4 then
				strike(v, def[3])
			end
		end
		loud = fading(now - v.struck, beat.hold, beat.fade)
	elseif h.kind == "bumpers" then
		local since = now - v.struck
		loud = fading(since, BOING.hold, BOING.fade)
		if loud > 0 then
			s.PlaybackSpeed = def[3] * (1 + 0.16 * math.exp(-3.5 * since) * math.sin(since * 2 * math.pi * 9))
		end
	else
		ease = 1 - math.exp(-10 * dt)
		if h.kind == "roller" then
			where = (Hazards.on(h, a) * CFrame.new(0, b, 0)).Position
			local rolling = math.abs(math.cos(u * 2 * math.pi)) -- it stands still at each side
			loud = rolling
			s.PlaybackSpeed = def[3] * (0.92 + rolling * 0.16)
		else -- a mutter before the jet, then all of it
			loud = math.max(b, c * 0.2)
		end
		if not s.IsPlaying then
			s:Play()
		end
	end
	v.round = u
	v.at.WorldPosition = where
	s.Volume += (loud * held(s, def[2]) - s.Volume) * ease
	if loud == 0 and beat and s.IsPlaying then
		s:Stop()
	end
end

local nextShare = 0
RunService.Heartbeat:Connect(function(dt)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	if now >= nextShare then
		nextShare = now + 0.2
		share(camera.CFrame.Position)
	end
	local t = workspace:GetServerTimeNow()
	for _, v in voices do
		local h = v.h
		if not h then
			continue
		elseif v.leaving then
			local s = v.sound
			s.Volume = math.max(s.Volume - dt / FADE, 0)
			if s.Volume == 0 then
				s:Stop()
				v.h, v.leaving = nil, false
			end
		else
			run(v, h, t, now, dt)
		end
	end
end)

task.spawn(function()
	local ids: { any } = {}
	for _, def in Config.hazards do
		table.insert(ids, "rbxassetid://" .. tostring(def[1]))
	end
	ContentProvider:PreloadAsync(ids)
end)
