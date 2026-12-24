--!strict
-- Everything you hear of the race. Effects answer ClientBus events; engine, wind and tyres
-- follow the rig; music follows where you are and steps back when something matters. The
-- sound of the place itself is in Ambience, cannons, drops, pipes and tricks in RideSounds,
-- the moving things on the road in HazardSounds. Ids and levels live in GameConfig, the
-- player's own volumes in the SettingsJson attribute.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Config = require(Shared:WaitForChild("GameConfig"))
local Course = require(Shared:WaitForChild("Course"))
local DriveState = require(Shared:WaitForChild("DriveState"))
local InputState = require(Shared:WaitForChild("InputState"))
local KartParts = require(Shared:WaitForChild("KartParts"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer

-- ============ volumes ============
local function group(name: string): SoundGroup
	local g = Instance.new("SoundGroup")
	g.Name = name
	g.Parent = SoundService
	return g
end
local musicGroup, sfxGroup = group("Music"), group("Effects")
local function refreshVolumes()
	local t = K.json(player:GetAttribute("SettingsJson"))
	musicGroup.Volume = type(t.music) == "number" and t.music or 0.6
	sfxGroup.Volume = type(t.sfx) == "number" and t.sfx or 0.8
end
refreshVolumes()
player:GetAttributeChangedSignal("SettingsJson"):Connect(refreshVolumes)

local function make(id: number, volume: number, looped: boolean, into: SoundGroup): Sound
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. tostring(id)
	s.Volume = volume
	s.Looped = looped
	s.SoundGroup = into
	s.Parent = into
	return s
end

-- ============ one-shots ============
-- Each effect keeps up to three voices and won't restart within 60 ms, so a burst of
-- events stays a burst of sounds, not a buzz.
local VOICES, MIN_GAP = 3, 0.06
type Effect = { id: number, volume: number, pitch: number, voices: { Sound }, next: number, last: number }
local effects: { [string]: Effect } = {}
local firstVoices: { Instance } = {}
local fades: { [Sound]: Tween } = {} -- voices on their way out

-- nothing stops dead: it sinks for a moment, then stops
local function fadeOut(s: Sound, seconds: number)
	if not s.IsPlaying or fades[s] then
		return
	end
	local tween = TweenService:Create(s, TweenInfo.new(seconds), { Volume = 0 })
	fades[s] = tween
	tween.Completed:Connect(function(how)
		if fades[s] == tween then
			fades[s] = nil
		end
		if how == Enum.PlaybackState.Completed then
			s:Stop()
		end
	end)
	tween:Play()
end
local function keep(s: Sound) -- it is wanted again: call the fade off
	local tween = fades[s]
	if tween then
		fades[s] = nil
		tween:Cancel()
	end
end

for key, def in Config.sounds do
	if def[1] ~= 0 then
		local volume = def[2] or 0.6
		local voice = make(def[1], volume, false, sfxGroup)
		effects[key] = { id = def[1], volume = volume, pitch = def[3] or 1, voices = { voice }, next = 1, last = 0 }
		table.insert(firstVoices, voice)
	end
end
local function play(key: string, pitch: number?, loudness: number?)
	local fx = effects[key]
	local now = os.clock()
	if not fx or now - fx.last < MIN_GAP then
		return
	end
	fx.last = now
	local s = fx.voices[fx.next]
	if not s then
		s = make(fx.id, fx.volume, false, sfxGroup)
		fx.voices[fx.next] = s
	end
	fx.next = fx.next % VOICES + 1
	keep(s)
	s.Volume = fx.volume * (loudness or 1)
	s.PlaybackSpeed = fx.pitch * (pitch or 1) * (0.97 + math.random() * 0.06)
	s.TimePosition = 0
	s:Play()
end
local function silence(key: string)
	local fx = effects[key]
	for _, s in fx and fx.voices or {} do
		fadeOut(s, 0.3)
	end
end

-- ============ sounds out in the world ============
-- Four places to play from, reused in turn: a crowd of rivals can't pile up more.
local SPOTS = 4
local spots: { Sound } = {}
local nextSpot = 1
for i = 1, SPOTS do
	local at = Instance.new("Attachment")
	at.Name = "PassingSound"
	at.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundGroup = sfxGroup
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance, s.RollOffMaxDistance = 25, 260
	s.Parent = at
	spots[i] = s
end
local function playAt(id: number, volume: number, where: Vector3)
	local s = spots[nextSpot]
	nextSpot = nextSpot % SPOTS + 1
	s:Stop()
	s.SoundId = "rbxassetid://" .. tostring(id)
	s.Volume = volume
	s.PlaybackSpeed = 0.95 + math.random() * 0.1
	local at = s.Parent :: Attachment
	at.WorldPosition = where
	s:Play()
end
local function anyTake(name: string): number
	local ids = Config.takes[name]
	return ids[math.random(#ids)]
end

-- ============ music ============
local MUSIC_LEVEL = 0.4
local FINAL_LIFT = 1.3 -- the last stretch is a little louder
local tracks: { [any]: Sound } = {}
local current: Sound? = nil
local duckTo, duckUntil, lift = 1, 0, 1
local swell = 0 -- extra loudness that dies away: the start, a win
local ending = "" -- "won" or "lost" once over the line
local muffled = 0 -- until when (caught by a gadget: the world goes dull)
local playing = false
-- how bright the music is, so a mood can change without changing the tune
local tone = Instance.new("EqualizerSoundEffect")
tone.LowGain, tone.MidGain, tone.HighGain = 0, 0, 0
tone.Parent = musicGroup

-- the shape of a race in the music: held back on the launcher, open on the road, a touch
-- quicker and brighter on the last stretch, then up for a win or low and slow for a loss
local function mood(): (number, number, number) -- loudness, treble (dB), speed
	if not playing then
		return 1, 0, 1
	elseif ending == "won" then
		return 1.1, 1, 1
	elseif ending == "lost" then
		return 0.6, -14, 0.95
	elseif os.clock() < muffled then
		return 0.8, -20, 0.97
	elseif DriveState.phase == "ready" then
		return 0.7 + math.clamp(DriveState.charge, 0, 1) * 0.2, -9 + math.clamp(DriveState.charge, 0, 1) * 7, 1
	elseif lift > 1 then
		return lift, 1.5, 1.035
	end
	return 1, 0, 1
end

-- the music steps back for a moment; a deeper or longer one already running wins
local function duck(to: number, seconds: number)
	local now = os.clock()
	if now >= duckUntil then
		duckTo = to
	else
		duckTo = math.min(duckTo, to)
	end
	duckUntil = math.max(duckUntil, now + seconds)
end
Bus.on("duckMusic", duck)
local function setMusic(key: any)
	local id = Config.music[key]
	if not id or id == 0 then
		return
	end
	local s = tracks[key]
	if not s then
		s = make(id, 0, true, musicGroup)
		tracks[key] = s
	end
	if s == current then
		return
	end
	current = s
	if s.TimePosition > 0 then
		s:Resume()
	else
		s:Play()
	end
end
local function mixMusic(dt: number)
	local loud, treble, speed = mood()
	swell *= math.exp(-0.7 * dt)
	local level = MUSIC_LEVEL * (loud + swell)
	-- on its head: the highs drop out until we are the right way up again
	local over = playing and DriveState.phase == "rolling" and DriveState.grounded and DriveState.normal.Y < -0.3
	if over then
		treble = math.min(treble, -16)
	end
	tone.HighGain += (treble - tone.HighGain) * (1 - math.exp((over and -9 or -3) * dt))
	if current then
		current.PlaybackSpeed += (speed - current.PlaybackSpeed) * (1 - math.exp(-0.9 * dt))
	end
	if os.clock() < duckUntil then
		level *= duckTo
	end
	for _, s in tracks do
		local target = 0
		if s == current then
			target = level
		end
		if s.Volume ~= target then
			-- down quickly, back up gently
			local rate = target < s.Volume and 4 or 1.3
			local volume = s.Volume + (target - s.Volume) * (1 - math.exp(-rate * dt))
			if math.abs(volume - target) < 0.002 then
				volume = target
			end
			s.Volume = volume
		end
		if s ~= current and s.Volume == 0 and s.IsPlaying then
			s:Pause()
		end
	end
end
-- a call from the world you have come to, once per visit, while the music rises under it
local intro = make(Config.intro[1][1], 0, false, sfxGroup)
local welcomedTo = ""
local function welcome(id: string, world: number)
	local def = Config.intro[world]
	if welcomedTo == id or not def then
		return
	end
	welcomedTo = id
	task.wait(0.6)
	local patience = os.clock() + 8
	while player:GetAttribute("Covered") and os.clock() < patience do
		task.wait(0.1) -- let the picture change first
	end
	if welcomedTo ~= id or not playing or DriveState.phase == "rolling" or player:GetAttribute("InGroupRace") then
		return -- a group race has its own countdown
	end
	keep(intro)
	intro:Stop()
	intro.SoundId = "rbxassetid://" .. tostring(def[1])
	intro.Volume = def[2]
	intro:Play()
	duck(0.4, 2.2)
	task.wait(3.6)
	if welcomedTo == id then -- some of these calls run on for a long time
		fadeOut(intro, 1.4)
	end
end
local function chooseMusic()
	local def = Tracks.byId[Course.idOf(player)]
	setMusic(playing and def and def.world or "lobby")
	if playing and def then
		task.spawn(welcome, def.id, def.world)
	end
end
Bus.on("playMode", function(on: boolean)
	playing = on
	ending = ""
	if not on then
		welcomedTo = ""
		fadeOut(intro, 0.4)
	end
	chooseMusic()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(chooseMusic)
chooseMusic()

-- ============ what happens in a race ============
for event, key in {
	launch = "launch", surge = "boostPad", skidBoost = "skidBoost", boostPad = "boostPad", shield = "shield",
	shieldBlocked = "shieldBlocked", playerFrozen = "frozen", gatePassed = "gatePassed",
	gateMissed = "gateMissed", crate = "crate", chargeGained = "fitted",
	incoming = "incoming", bought = "buy", fitted = "fitted", countTick = "countTick",
	uiClick = "uiClick", openGarage = "uiOpen", openMap = "uiOpen", openGadgets = "uiOpen",
	challenge = "uiClick", perfectLaunch = "perfectLaunch", overtook = "overtook",
	overtaken = "overtaken", voteOpened = "gateBell", votePicked = "rankBell",
	wipeShut = "wipeShut", wipeOpen = "wipeOpen", jobDone = "gatePassed",
} do
	Bus.on(event, function()
		play(key)
	end)
end
Bus.on("star", function(i: number?) -- three in a row climb
	play("star", 0.95 + (i or 2) * 0.03)
end)
Bus.on("coinLand", function(i: number?)
	play("coin", 0.98 + (i or 1) * 0.012, 0.7)
end)
local cogRun, lastCog = 0, 0
Bus.on("cog", function() -- a run of cogs climbs gently
	local now = os.clock()
	cogRun = now - lastCog < 3 and math.min(cogRun + 1, 10) or 0
	lastCog = now
	play("coin", 1 + cogRun * 0.02)
end)
Bus.on("loopDone", function()
	play("boostPad")
end)
Bus.on("bump", function()
	play("bump", 0.95 + math.random() * 0.15)
end)
Bus.on("smash", function(free: boolean)
	play("bump", free and 1.25 or 1.05, 1.2)
end)
Bus.on("crash", function(impact: number?)
	play("bump", 0.75, math.clamp((impact or 20) / 25, 0.7, 1.5))
end)
Bus.on("landed", function(impact: number?)
	play("land", 1, math.clamp((impact or 40) / 60, 0.4, 1.3))
end)
Bus.on("skidStage", function(stage: number?)
	play("skidStage", 0.94 + (stage or 1) * 0.05)
end)
Bus.on("gadgetUsed", function(id: string)
	if id ~= "dome" then -- its own `shield` event sounds
		play(effects[id] and id or "gadget")
	end
end)
Bus.on("countTick", function()
	duck(0.45, 1.3)
end)
Bus.on("countGo", function()
	play("countGo")
end)
Bus.on("incoming", function()
	duck(0.55, 1.6)
end)
Bus.on("playerFrozen", function(seconds: number?)
	duck(0.5, seconds or 1)
	muffled = os.clock() + (seconds or 1)
end)
Bus.on("finalStretch", function()
	play("finalStretch")
	duck(0.6, 1.2) -- let the bell ring, then come back stronger
	lift = FINAL_LIFT
end)
for _, event in { "launch", "reset", "finished" } do
	Bus.on(event, function()
		lift, ending, muffled = 1, "", 0
	end)
end
Bus.on("launch", function()
	fadeOut(intro, 0.4)
	swell = 0.35 -- the brakes are off, and so is the lid on the music
end)
Bus.on("reset", function() -- racing again already: no fanfare over the start line
	for _, key in { "stingFirst", "stingGood", "finalStretch", "finishWin" } do
		silence(key)
	end
end)
Bus.on("finished", function(_t: number, place: number?, good: boolean)
	silence("finalStretch")
	if not good then
		ending = "lost"
		duck(0.4, 1.6)
		play("finishLose")
		return
	end
	ending = "won"
	duck(0.3, 3.2)
	swell = 0
	task.delay(3.2, function() -- back in on the end of the fanfare
		if ending == "won" then
			swell = 0.35
		end
	end)
	play("finishWin")
	play(place == 1 and "stingFirst" or "stingGood")
end)
Bus.on("rankUp", function()
	silence("stingFirst")
	silence("stingGood")
	duck(0.35, 3.5)
	play("rankBell")
	play("finishWin", 1, 0.6)
	task.delay(0.25, play, "rankUp")
end)
Bus.on("thunder", function(loudness: number?)
	local loud = math.clamp(loudness or 0.6, 0, 1)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	-- somewhere up in the clouds, near enough that only `loud` sets the volume
	local turn = math.random() * 2 * math.pi
	local where = cam.CFrame.Position + Vector3.new(math.cos(turn) * 18, 12, math.sin(turn) * 18)
	playAt(anyTake(loud > 0.75 and "thunderNear" or "thunderFar"), 0.25 + loud * 0.45, where)
	if loud > 0.75 then
		duck(0.7, 1.5)
	end
end)

-- ============ the crowd ============
-- Crowd.client says how near the stands are and how excited; this only makes it heard. A
-- murmur lies under everything and swells, cheers come from the stand that is cheering.
-- Takes start at a new place each time, so the same five seconds never sound the same.
local stands = Instance.new("SoundGroup")
stands.Name = "Crowd"
stands.Parent = sfxGroup
local soft = Instance.new("EqualizerSoundEffect") -- takes the edge off a shouting crowd
soft.LowGain, soft.MidGain, soft.HighGain = 0, -1, -7
soft.Parent = stands
type Bed = { sound: Sound, loudest: number, target: number }
local murmur: Bed = { sound = make(Config.crowd.murmur[1], 0, true, stands), loudest = Config.crowd.murmur[2], target = 0 }
local children: Bed = { sound = make(Config.crowd.children[1], 0, true, stands), loudest = Config.crowd.children[2], target = 0 }
local crowdAt = 0
Bus.on("crowdLevel", function(near: number, thrill: number)
	crowdAt = os.clock()
	murmur.target = murmur.loudest * near * (0.35 + 0.65 * thrill)
	-- heard over a calm stand, lost in a roar
	children.target = children.loudest * math.clamp(near * 1.4 - 0.4, 0, 1) * (1 - thrill)
end)
local function runCrowd(dt: number)
	if os.clock() - crowdAt > 0.6 then
		murmur.target, children.target = 0, 0
	end
	for _, bed in { murmur, children } do
		local s = bed.sound
		if bed.target > 0.003 and not s.IsPlaying then
			s.TimePosition = math.random() * math.max(s.TimeLength - 2, 0)
			s.PlaybackSpeed = 0.97 + math.random() * 0.06
			s:Play()
		end
		if s.IsPlaying then
			local rate = bed.target > s.Volume and 3 or 1.2
			s.Volume += (bed.target - s.Volume) * (1 - math.exp(-rate * dt))
			if bed.target <= 0.003 and s.Volume < 0.003 then
				s:Stop()
			end
		end
	end
end

type Voice = { sound: Sound, at: Attachment, peak: number, startAt: number }
local cheers: { Voice } = {}
for i = 1, 3 do
	local at = Instance.new("Attachment")
	at.Name = "CrowdCheer"
	at.Parent = workspace.Terrain
	local s = make(Config.crowd.cheer[1], 0, false, stands)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance, s.RollOffMaxDistance = 70, 420
	s.Parent = at
	cheers[i] = { sound = s, at = at, peak = 0, startAt = 0 }
end
local nextCheer, lastCheer, lastLevel = 1, 0, 0
local function cheer(level: number, where: Vector3)
	local now = os.clock()
	if now - lastCheer < 1.4 and level <= lastLevel + 0.1 then
		return -- they are already at it
	end
	lastCheer, lastLevel = now, level
	local c = cheers[nextCheer]
	nextCheer = nextCheer % #cheers + 1
	c.at.WorldPosition = where
	c.peak = Config.crowd.cheer[2] * (0.25 + 0.75 * level * level)
	c.startAt = now
	local s = c.sound
	s:Stop()
	s.Volume = 0
	s.PlaybackSpeed = 0.95 + math.random() * 0.1
	-- a small cheer joins the surge half way; a big one gets all of it
	s.TimePosition = (1 - level) * 1.8 + math.random() * 0.7
	s:Play()
end
Bus.on("crowdCheer", cheer)
local function runCheers()
	for _, c in cheers do
		local s = c.sound
		if s.IsPlaying then
			local left = s.TimeLength > 0 and s.TimeLength - s.TimePosition or 1
			s.Volume = c.peak * math.clamp((os.clock() - c.startAt) / 0.22, 0, 1) * math.clamp(left / 1.1, 0, 1)
		end
	end
end

-- two or three party horns from somewhere in the stands
local function partyHorns(count: number, where: Vector3)
	for _ = 1, count do
		local off = Vector3.new(math.random(-30, 30), 4, math.random(-30, 30))
		playAt(anyTake("partyHorn"), Config.crowd.horn, where + off)
		task.wait(0.25 + math.random() * 0.5)
	end
end
Bus.on("confetti", function()
	local cam = workspace.CurrentCamera
	if cam then
		play("popper", 0.97, 0.45) -- the cannons
		partyHorns(2, cam.CFrame.Position + cam.CFrame.LookVector * 40)
	end
end)
Bus.on("finished", function(_t: number, _place: number?, good: boolean)
	local cam = workspace.CurrentCamera
	if good and cam then
		play("popper", 0.97, 0.45)
		task.wait(0.5)
		partyHorns(3, cam.CFrame.Position)
	end
end)
Bus.on("podiumDrop", function()
	play("land", 1, 0.8)
end)
Bus.on("podiumWinner", function()
	swell = 0.3
	play("star")
end)

-- rivals' gadgets, heard from where they are
task.spawn(function()
	local fxRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GadgetFx") :: RemoteEvent
	fxRemote.OnClientEvent:Connect(function(fx: { [string]: any })
		local def = Config.sounds[fx.gadgetId or ""]
		if fx.action ~= "cast" or not def or type(fx.by) ~= "string" or fx.by == "p" .. player.UserId then
			return
		end
		local rig: Instance? = nil
		if fx.by:sub(1, 1) == "b" then
			local bots = workspace:FindFirstChild("Bots")
			rig = bots and bots:FindFirstChild("BotKart_" .. fx.by:sub(2))
		else
			local other = Players:GetPlayerByUserId(tonumber(fx.by:sub(2)) or 0)
			rig = other and workspace:FindFirstChild(other.Name .. "_Kart")
		end
		if rig and rig:IsA("Model") then
			playAt(def[1], (def[2] or 0.6) * 0.8, rig:GetPivot().Position)
		end
	end)
end)

-- ============ engine, wind, tyres ============
local rigGroup = group("Rig") -- its own group, so that RideSounds can put it in a pipe
rigGroup.Parent = sfxGroup
type Loop = { sound: Sound, level: number, target: number }
local loops: { [string]: Loop } = {}
for name, def in Config.loops do
	loops[name] = { sound = make(def[1], 0, true, rigGroup), level = def[2], target = 0 }
end

local voice = { 1, 1 }
local function readVoice()
	local cards = K.json(player:GetAttribute("CardsJson"))
	local card = cards[(player:GetAttribute("ActiveCard") :: number?) or 1] :: any
	local id = KartParts.sanitize(card and card.loadout).engine
	voice = Config.engineVoice[id] or voice
end
readVoice()
player:GetAttributeChangedSignal("CardsJson"):Connect(readVoice)
player:GetAttributeChangedSignal("ActiveCard"):Connect(readVoice)

local SURFACES = Config.surfaces
local surface = SURFACES.Slate
local fast, load, airborneFor = 0, 0, 0
local lastSpeed = 0

local function want(name: string, share: number)
	loops[name].target = math.max(share, 0) * loops[name].level
end

local function driveSounds(dt: number)
	for _, l in loops do
		l.target = 0
	end
	local chassis = DriveState.chassis
	if not (playing and chassis and chassis.Parent) or DriveState.phase == "none" then
		fast, load, airborneFor, lastSpeed = 0, 0, 0, 0
		return
	end
	local speed = chassis.AssemblyLinearVelocity.Magnitude
	fast += (math.clamp(speed / 90, 0, 1) - fast) * (1 - math.exp(-6 * dt))
	-- working hard: gaining speed or on a boost. Coasting and braking let it relax.
	local pull = math.clamp((speed - lastSpeed) / math.max(dt, 1 / 240) / 40, 0, 1)
	lastSpeed = speed
	if DriveState.boost > 0 then
		pull = 1
	elseif DriveState.braking then
		pull = 0
	end
	load += (pull - load) * (1 - math.exp(-3 * dt))

	-- the engine: a purr that hands over to the motor, and a whir on top at speed.
	-- A narrow pitch range: it should strain, not squeal.
	local pitch, loud = voice[1], voice[2]
	loops.purr.sound.PlaybackSpeed = pitch * (0.92 + fast * 0.16)
	loops.engine.sound.PlaybackSpeed = pitch * (0.84 + fast * 0.24 + load * 0.05)
	loops.whir.sound.PlaybackSpeed = 0.9 + fast * 0.15
	want("purr", loud * (1 - fast * 0.7))
	want("engine", loud * (0.2 + fast * 0.55 + load * 0.25))
	want("whir", loud * math.clamp((fast - 0.55) / 0.45, 0, 1) * (0.5 + load * 0.5))

	if DriveState.phase == "ready" then
		if DriveState.charging then
			want("boiler", math.clamp(DriveState.charge, 0, 1.2))
			want("purr", loud * (1 + math.clamp(DriveState.charge, 0, 1) * 0.4))
		end
		return
	end

	local ground = DriveState.ground
	if ground then
		surface = SURFACES[ground.Material.Name] or SURFACES.Slate
		if ground:GetAttribute("Ice") then
			surface = SURFACES.Ice
		end
	end
	want("wind", fast * fast)
	loops.wind.sound.PlaybackSpeed = 0.92 + fast * 0.12
	if DriveState.grounded then
		airborneFor = 0
		local roll = math.min(fast * 1.3, 1)
		want("rollRough", surface.rough * roll)
		want("rollGrit", surface.grit * roll)
		want("rollIce", surface.ice * roll)
		loops.rollRough.sound.PlaybackSpeed = 0.88 + fast * 0.18
		loops.rollGrit.sound.PlaybackSpeed = 0.9 + fast * 0.15
		if InputState.skidding then
			want(surface.skid, 0.4 + fast * 0.6)
		end
		if DriveState.scraping then
			want("scrape", 0.4 + fast * 0.6)
		end
	else
		airborneFor += dt
		want("glide", math.clamp((airborneFor - 0.3) / 0.5, 0, 1))
	end
end

RunService.Heartbeat:Connect(function(dt)
	mixMusic(dt)
	driveSounds(dt)
	runCrowd(dt)
	runCheers()
	local ease = 1 - math.exp(-8 * dt)
	for _, l in loops do
		local s = l.sound
		if l.target > 0 and not s.IsPlaying then
			if s.TimeLength > 0 then -- never the same first second twice running
				s.TimePosition = math.random() * s.TimeLength * 0.8
			end
			s:Play()
		end
		if s.IsPlaying then
			s.Volume += (l.target - s.Volume) * ease
			if l.target == 0 and s.Volume < 0.004 then
				s.Volume = 0
				s:Stop()
			end
		end
	end
end)

-- ============ things rushing past ============
local PASS_REACH = 45 -- studs from our side
local PASS_SPEED = 32 -- studs/s; slower than this nothing whooshes
local NEAR_ROAD, FAR_ROAD = 24, 62 -- from the road's middle, where roadside things stand
local CELL = FAR_ROAD
local lastWhoosh = 0
local roadside: { Vector3 } = {} -- one point per big thing beside this course
local roadsideOf = ""

local function whoosh(where: Vector3, relative: number)
	local now = os.clock()
	if now - lastWhoosh < 0.22 then
		return
	end
	lastWhoosh = now
	playAt(anyTake("pass"), math.clamp(relative / 90, 0.3, 1) * 0.55, where)
end

-- Finds the big things close to the road: big parts at
-- the right distance from the driving line, one for every 30 studs or so.
local function findRoadside(id: string)
	local track = Course.waitFor(id, 30)
	local scenery = workspace:FindFirstChild("Scenery_" .. id)
	local line = track and track:FindFirstChild("DrivingLine")
	if not (scenery and line) or roadsideOf ~= id then
		return
	end
	local cells: { [Vector3]: { Vector3 } } = {}
	local function cellOf(p: Vector3): Vector3
		return Vector3.new(p.X // CELL, p.Y // CELL, p.Z // CELL)
	end
	for _, mark in line:GetChildren() do
		if mark:IsA("Attachment") then
			local p = mark.WorldPosition
			local key = cellOf(p)
			cells[key] = cells[key] or {}
			table.insert(cells[key], p)
		end
	end
	local found: { Vector3 } = {}
	for i, part in scenery:GetDescendants() do
		if i % 400 == 0 then
			task.wait()
			if roadsideOf ~= id then
				return
			end
		end
		if not part:IsA("BasePart") or part.Size.Magnitude < 9 then
			continue
		end
		local p = part.Position
		local home, nearest, height = cellOf(p), math.huge, 0
		for x = -1, 1 do
			for y = -1, 1 do
				for z = -1, 1 do
					local marks = cells[home + Vector3.new(x, y, z)]
					if not marks then
						continue
					end
					for _, mark in marks do
						local d = (mark - p).Magnitude
						if d < nearest then
							nearest, height = d, p.Y - mark.Y
						end
					end
				end
			end
		end
		if nearest < NEAR_ROAD or nearest > FAR_ROAD or math.abs(height) > 30 then
			continue
		end
		local fresh = true
		for _, other in found do
			if (other - p).Magnitude < 30 then
				fresh = false
				break
			end
		end
		if fresh then
			table.insert(found, p)
		end
	end
	roadside = found
end
Bus.on("launch", function()
	local id = Course.idOf(player)
	if roadsideOf ~= id then
		roadsideOf = id
		roadside = {}
	end
	findRoadside(id)
end)
-- far scenery is put away until we come near it (Lod.client), so look again now and then
task.spawn(function()
	while true do
		task.wait(15)
		if DriveState.phase == "rolling" and roadsideOf ~= "" and roadsideOf == Course.idOf(player) then
			findRoadside(roadsideOf)
		end
	end
end)

local before: { [any]: number } = {} -- how far ahead of us each thing was last time
local function watchPassing()
	local chassis = DriveState.chassis
	if DriveState.phase ~= "rolling" or not (chassis and chassis.Parent) then
		table.clear(before)
		return
	end
	local here, velocity = chassis.Position, chassis.AssemblyLinearVelocity
	local speed = velocity.Magnitude
	if speed < 1 then
		return
	end
	local ahead = velocity / speed
	local function check(key: any, at: Vector3, closing: number, reach: number)
		local to = at - here
		if to.Magnitude > reach * 2 then
			before[key] = nil
			return
		end
		local now, was = to:Dot(ahead), before[key]
		before[key] = now
		if was and was * now < 0 and closing > PASS_SPEED and to.Magnitude < reach then
			whoosh(at, closing)
		end
	end
	if speed > PASS_SPEED then
		for _, at in roadside do
			check(at, at, speed, FAR_ROAD + 20)
		end
	end
	-- rivals: at one steady, modest level, because their speed is only a guess here
	local bots = workspace:FindFirstChild("Bots")
	for _, bot in bots and bots:GetChildren() or {} do
		local body = bot:FindFirstChild("Chassis")
		if body and body:IsA("BasePart") then
			check(bot, body.Position, PASS_SPEED + 14, PASS_REACH)
		end
	end
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("HeatId") == player:GetAttribute("HeatId") then
			local kart = workspace:FindFirstChild(other.Name .. "_Kart")
			local body = kart and kart:FindFirstChild("Chassis")
			if body and body:IsA("BasePart") then
				check(other, body.Position, PASS_SPEED + 14, PASS_REACH)
			end
		end
	end
end
task.spawn(function()
	while true do
		task.wait(0.08)
		watchPassing()
	end
end)

-- so the first honk, pop or bell isn't late
task.spawn(function()
	ContentProvider:PreloadAsync(firstVoices)
end)
