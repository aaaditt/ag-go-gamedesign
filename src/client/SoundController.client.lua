--!strict
-- Everything you hear of the race. Effects answer ClientBus events; engine, wind and tyres
-- follow the rig; music follows where you are and how close the race is. The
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
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer

-- ============ volumes ============
local function group(name: string): SoundGroup
	local g = Instance.new("SoundGroup")
	g.Name = name
	g.Parent = SoundService
	return g
end
local MUSIC_SLIDER, SFX_SLIDER = 0.6, 0.8 -- where the sliders in Settings start
local musicGroup, sfxGroup = group("Music"), group("Effects")
local hits = group("Hits") -- every one-shot of ours, held down together
hits.Parent = sfxGroup
local function refreshVolumes()
	local t = K.json(player:GetAttribute("SettingsJson"))
	musicGroup.Volume = type(t.music) == "number" and t.music or MUSIC_SLIDER
	sfxGroup.Volume = type(t.sfx) == "number" and t.sfx or SFX_SLIDER
end
local function limiter(into: SoundGroup, threshold: number, ratio: number)
	local c = Instance.new("CompressorSoundEffect")
	c.Threshold, c.Ratio, c.Attack, c.Release, c.GainMakeup = threshold, ratio, 0.005, 0.15, 0
	c.Priority = 10 -- after any equalizer
	c.Parent = into
end
limiter(hits, -12, 12)
limiter(sfxGroup, -6, 6)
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

-- ============ how loud things really are ============
-- Recordings differ a lot, so each one is measured while it plays (PlaybackLoudness, before
-- volume). Loops and music are set to a level that is heard; one-shots are held to a ceiling
-- that follows the bed of engine and music. Levels are what is heard with the sliders where
-- they start, so moving a slider still does exactly what it says.
local OVER_BED = 2 -- a one-shot is at most this much louder than the bed
local LEAST_CEILING, MOST_CEILING = 0.12, 0.28
type Heard = { mean: number, weight: number, peak: number, known: boolean }
local heard: { [string]: Heard } = {}
local ceiling = LEAST_CEILING / SFX_SLIDER

local function heardOf(s: Sound, guess: number): Heard
	local h = heard[s.SoundId]
	if not h then
		h = { mean = guess, weight = 1, peak = 0, known = false }
		heard[s.SoundId] = h
	end
	return h
end
local function listen(s: Sound, guess: number, dt: number): Heard
	local h = heardOf(s, guess)
	local loud = s.PlaybackLoudness / 1000
	h.peak = math.max(h.peak, loud)
	if loud > 0.01 then
		h.weight = math.min(h.weight + dt, 20)
		h.mean += (loud - h.mean) * math.min(dt / h.weight, 1)
	end
	return h
end
-- the volume that makes a sound heard at `level`
local function volumeFor(level: number, h: Heard, slider: number, most: number): number
	return math.min(level / slider / math.max(h.mean, 0.02), most)
end
local wanted: { [Sound]: number } = {} -- one-shots playing now, and the volume each asked for
local function held(s: Sound, volume: number): number
	local h = heardOf(s, 0.3)
	local peak = h.known and h.peak or math.max(h.peak, 0.5) -- not heard to the end yet: be careful
	return math.min(volume, ceiling / math.max(peak, 0.05))
end

-- ============ one-shots ============
-- Each effect keeps up to three voices and won't restart within 0.12 s, so a burst of
-- events stays a burst of sounds, not a buzz.
local VOICES, MIN_GAP = 3, 0.12
local AT_ONCE = 6 -- one-shots together; past that only these still sound
local ALWAYS = { countTick = true, countGo = true, finishWin = true, stingFirst = true, stingGood = true, leadTaken = true, leadLost = true, uiClick = true, maskUse = true }
local DULLED = { crate = -14, incoming = -9, bump = -5 } :: { [string]: number } -- highs taken off, dB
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

local function voiceOf(key: string, id: number, volume: number): Sound
	local s = make(id, volume, false, hits)
	if DULLED[key] then
		local eq = Instance.new("EqualizerSoundEffect")
		eq.LowGain, eq.MidGain, eq.HighGain = 0, DULLED[key] / 4, DULLED[key]
		eq.Parent = s
	end
	return s
end
for key, def in Config.sounds do
	if def[1] ~= 0 then
		local volume = def[2] or 0.6
		local voice = voiceOf(key, def[1], volume)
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
	if not ALWAYS[key] then
		local busy = 0
		for s in wanted do
			busy += s.IsPlaying and 1 or 0
		end
		if busy >= AT_ONCE then
			return
		end
	end
	fx.last = now
	local s = fx.voices[fx.next]
	if not s then
		s = voiceOf(key, fx.id, fx.volume)
		fx.voices[fx.next] = s
	end
	fx.next = fx.next % VOICES + 1
	keep(s)
	wanted[s] = fx.volume * (loudness or 1)
	s.Volume = held(s, wanted[s])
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

local function holdDown(dt: number)
	for s, volume in wanted do
		if s.IsPlaying then
			listen(s, 0.3, dt)
			if not fades[s] then
				s.Volume = held(s, volume)
			end
		elseif s.IsLoaded then
			local h = heardOf(s, 0.3)
			h.known = h.peak > 0
			wanted[s] = nil
		end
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
	s.SoundGroup = hits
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
	wanted[s] = volume
	s.Volume = held(s, volume)
	s.PlaybackSpeed = 0.95 + math.random() * 0.1
	local at = s.Parent :: Attachment
	at.WorldPosition = where
	s:Play()
end
local function anyTake(name: string): number
	local ids = Config.takes[name]
	return ids[math.random(#ids)]
end

-- ============ how close the race is ============
-- 0 is a lonely road, 1 is wheel to wheel at the end. Worked out here from who is near, your
-- place, how far there is to go and your speed; a "tension" event can push it higher.
local REACH = 90 -- studs within which a rival is felt
local FINAL_FROM = 0.85 -- share of the course
local playing = false
local tension = 0
local told, toldAt = 0, -math.huge
local rush = 0 -- dies away: somebody just got close, or the lead changed
local progress = 0
local final = false
local launchedAt = 0
local rivalBody: BasePart? = nil
local rivalNear = 0 -- 0 out of reach, 1 alongside
local road: SplineUtil.Spline? = nil
local roadHint: number? = nil
local roadRun = 0

local function loadRoad()
	roadRun += 1
	local mine = roadRun
	road, roadHint, progress = nil, nil, 0
	if not playing then
		return
	end
	local track = Course.waitFor(Course.idOf(player), 40)
	if track and roadRun == mine then
		road = RaceLine.fromTrack(track)
	end
end
Bus.on("tension", function(t: number?)
	if type(t) == "number" then
		told, toldAt = math.clamp(t, 0, 1), os.clock()
	end
end)
Bus.on("rivalClose", function()
	rush = math.max(rush, 0.3)
end)

local function findRival(here: Vector3)
	local nearest = REACH
	rivalBody = nil
	local function look(model: Instance?)
		local body = model and model:FindFirstChild("Chassis")
		if body and body:IsA("BasePart") then
			local d = (body.Position - here).Magnitude
			if d < nearest then
				nearest, rivalBody = d, body
			end
		end
	end
	local bots = workspace:FindFirstChild("Bots")
	for _, bot in bots and bots:GetChildren() or {} do
		look(bot)
	end
	local heat = player:GetAttribute("HeatId")
	for _, other in heat and Players:GetPlayers() or {} do
		if other ~= player and other:GetAttribute("HeatId") == heat then
			look(workspace:FindFirstChild(other.Name .. "_Kart"))
		end
	end
	rivalNear = 1 - nearest / REACH
end
local lookAt = 0
local function feelRace(dt: number)
	local chassis = DriveState.chassis
	rush = math.max(rush - dt * 0.12, 0)
	if not (playing and chassis and chassis.Parent and DriveState.phase == "rolling") then
		rivalBody, rivalNear = nil, 0
		tension += (0 - tension) * (1 - math.exp(-1.5 * dt))
		return
	end
	local now = os.clock()
	if now >= lookAt then
		lookAt = now + 0.15
		local here = chassis.Position
		findRival(here)
		local l = road
		if l then
			local d, hint = l:NearestDist(here, roadHint)
			if (l.samples[hint] - here).Magnitude > 150 then
				d, hint = l:NearestDist(here)
			end
			roadHint = hint
			progress = math.clamp(d / math.max(l.total, 1), 0, 1)
		end
	end
	local place = (player:GetAttribute("RacePosition") :: number?) or 1
	local racers = (player:GetAttribute("RacersTotal") :: number?) or 1
	local want = 0.1 + 0.5 * math.sqrt(math.max(rivalNear, 0)) + 0.15 * math.clamp(DriveState.speed / 110, 0, 1) + 0.2 * progress * progress + rush
	if racers > 1 and place <= 2 then
		want += 0.1 -- the win is in reach
	end
	if now - toldAt < 1.5 then
		want = math.max(want, told)
	end
	want = math.clamp(want, 0, 1)
	-- up quickly, down slowly: a chase doesn't end the moment they drop back
	tension += (want - tension) * (1 - math.exp(-(want > tension and 2.2 or 0.45) * dt))
end

-- ============ music ============
local RACE_LEVEL, YARD_LEVEL = 0.11, 0.085 -- as heard
local CROSSFADE = 3.5 -- seconds one piece lies over the next
local GET_READY = 14 -- seconds before the end to load the next one
local GIVE_UP = 8 -- seconds to wait for one that won't load
local LEAST_DUCK = 0.6 -- the music never steps back further than this
type Deck = { key: any, pick: number, base: Sound, top: Sound?, gain: number, born: number, synced: number }
local onAir: Deck? = nil
local waiting: Deck? = nil
local leaving: { Deck } = {}
local bad: { [number]: boolean } = {} -- pieces that didn't load
local retryAt = 0
local place: any = "lobby"
local fuller, fullerUntil, blend = false, 0, 0 -- the fuller mix of the same piece
local duckTo, duckUntil = 1, 0
local swell = 0 -- extra loudness that dies away: the start, a win
local ending = "" -- "won" or "lost" once over the line
local muffled = 0 -- until when (caught by a gadget: the world goes dull)
local musicLevel, musicNow = 0, 0
-- how bright and heavy the music is, so a mood can change without changing the tune
local tone = Instance.new("EqualizerSoundEffect")
tone.LowGain, tone.MidGain, tone.HighGain = 0, 0, 0
tone.Parent = musicGroup

-- the shape of a race in the music: held back on the launcher, open from the green light,
-- fuller as it gets close, louder, brighter and quicker on the last stretch
local function mood(): (number, number, number, number) -- loudness, treble, bass (dB), speed
	if not playing then
		return 1, 0, 0, 1
	elseif ending == "won" then
		return 1.1, 1, 1, 1
	elseif ending == "lost" then
		return 0.8, -8, 0, 0.98
	elseif os.clock() < muffled then
		return 0.85, -12, 2, 0.98
	elseif DriveState.phase == "ready" then
		local charge = math.clamp(DriveState.charge, 0, 1)
		return 0.75 + charge * 0.2, -8 + charge * 6, charge * 2, 1
	elseif final then
		return 1.3 + tension * 0.1, 2, 2, 1.05 + tension * 0.01
	elseif DriveState.phase == "rolling" then
		return 0.95 + tension * 0.3, -1.5 + tension * 3, tension * 1.5, 1 + tension * 0.02
	end
	return 0.9, -2, 0, 1
end

-- the music steps back for a moment; a deeper or longer one already running wins
local function duck(to: number, seconds: number)
	local now = os.clock()
	to = math.max(to, LEAST_DUCK)
	if now >= duckUntil then
		duckTo = to
	else
		duckTo = math.min(duckTo, to)
	end
	duckUntil = math.max(duckUntil, now + seconds)
end
Bus.on("duckMusic", duck)

local function scrap(deck: Deck)
	deck.base:Destroy()
	if deck.top then
		deck.top:Destroy()
	end
end
-- loads the next piece for this place; it goes on air once it is ready
local function cue(key: any, after: number)
	local list = Config.music[key]
	local piece: { number }? = nil
	local pick = 0
	for i = 1, #list do
		local n = (after + i - 1) % #list + 1
		if not bad[list[n][1]] then
			piece, pick = list[n], n
			break
		end
	end
	if not piece then
		piece = Config.music.spare[1]
		if bad[(piece :: { number })[1]] then
			table.clear(bad) -- nothing loads: start over in a while
			retryAt = os.clock() + 5
			return
		end
	end
	local ids = piece :: { number }
	local base = make(ids[1], 0, false, musicGroup)
	local top = ids[2] and make(ids[2], 0, false, musicGroup) or nil
	waiting = { key = key, pick = pick, base = base, top = top, gain = 0, born = os.clock(), synced = 0 }
	task.spawn(function()
		ContentProvider:PreloadAsync({ base, top } :: { Instance })
	end)
end

local function playDeck(deck: Deck, gain: number, speed: number, level: number, dt: number)
	deck.gain = math.clamp(deck.gain + gain * dt, 0, 1)
	local base, top = deck.base, deck.top
	local h = listen(base, 0.25, dt)
	local rise = math.sin(deck.gain * math.pi / 2)
	local over = 0
	base.PlaybackSpeed = speed
	if top and top.IsLoaded and base.IsLoaded and math.abs(top.TimeLength - base.TimeLength) < 0.3 then
		if base.IsPlaying and not top.IsPlaying and base.TimeLength - base.TimePosition > 1 then
			top:Play()
			top.TimePosition = base.TimePosition
		end
		top.PlaybackSpeed = speed
		-- put back in step only while it can't be heard
		if blend == 0 and os.clock() - deck.synced > 2 and math.abs(top.TimePosition - base.TimePosition) > 0.02 then
			deck.synced = os.clock()
			top.TimePosition = base.TimePosition
		end
		over = top.IsPlaying and blend or 0
		top.Volume = volumeFor(level, listen(top, 0.25, dt), MUSIC_SLIDER, 1.6) * rise * math.sin(over * math.pi / 2)
	end
	base.Volume = volumeFor(level, h, MUSIC_SLIDER, 1.6) * rise * math.cos(over * math.pi / 2)
end

local function mixMusic(dt: number)
	local now = os.clock()
	-- which piece
	local deck = onAir
	local left = math.huge
	if deck then
		left = deck.base.IsPlaying and (deck.base.TimeLength - deck.base.TimePosition) / math.max(deck.base.PlaybackSpeed, 0.1) or 0
	end
	local stale = not deck or deck.key ~= place
	local need = stale or left < GET_READY
	local coming = waiting
	if coming and (coming.key ~= place or not need) then
		scrap(coming)
		waiting, coming = nil, nil
	end
	if coming and not coming.base.IsLoaded and now - coming.born > GIVE_UP then
		bad[Config.music[coming.pick > 0 and coming.key or "spare"][math.max(coming.pick, 1)][1]] = true
		scrap(coming)
		waiting, coming = nil, nil
	end
	if need and not coming and now >= retryAt then
		cue(place, deck and not stale and deck.pick or 0)
		coming = waiting
	end
	if coming and coming.base.IsLoaded and coming.base.TimeLength > 0 and (stale or left <= CROSSFADE) then
		coming.base:Play()
		if deck then
			table.insert(leaving, deck)
		end
		onAir, waiting = coming, nil
		deck = coming
	elseif deck and left == 0 then -- the next one is late: round again rather than silence
		deck.base.TimePosition = 0
		deck.base:Play()
	end

	-- how it sounds
	local loud, treble, bass, speed = mood()
	swell *= math.exp(-0.7 * dt)
	local level = (playing and RACE_LEVEL or YARD_LEVEL) * (loud + swell)
	if now < duckUntil then
		level *= duckTo
	end
	musicLevel += (level - musicLevel) * (1 - math.exp(-(level < musicLevel and 5 or 3) * dt))
	-- on its head: the highs drop out until we are the right way up again
	local over = playing and DriveState.phase == "rolling" and DriveState.grounded and DriveState.normal.Y < -0.3
	if over then
		treble = math.min(treble, -9)
	end
	local ease = 1 - math.exp((over and -9 or -3) * dt)
	tone.HighGain += (treble - tone.HighGain) * ease
	tone.LowGain += (bass - tone.LowGain) * ease
	musicNow += (speed - musicNow) * (1 - math.exp(-0.9 * dt))

	local close = playing and (ending == "won" or final or DriveState.phase == "rolling" and tension > (fuller and 0.35 or 0.55))
	if close then
		fuller, fullerUntil = true, now + 5
	elseif now > fullerUntil or DriveState.phase == "ready" then
		fuller = false
	end
	blend = math.clamp(blend + (fuller and 1 or -0.6) * dt, 0, 1)

	if deck then
		playDeck(deck, 1 / 1.2, musicNow, musicLevel, dt)
	end
	for i = #leaving, 1, -1 do
		local old = leaving[i]
		playDeck(old, -1 / 2.2, musicNow, musicLevel, dt)
		if old.gain == 0 or not old.base.IsPlaying then
			scrap(old)
			table.remove(leaving, i)
		end
	end
end
musicNow = 1

local function chooseMusic()
	local def = Tracks.byId[Course.idOf(player)]
	local key: any = playing and def and def.world or "lobby"
	place = Config.music[key] and key or "lobby"
	task.spawn(loadRoad)
end
Bus.on("playMode", function(on: boolean)
	playing = on
	ending = ""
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
	openMasks = "uiOpen", openRewards = "uiOpen", openShop = "uiOpen", giftClaim = "giftClaim", maskFull = "maskFull",
	challenge = "uiClick", perfectLaunch = "perfectLaunch", overtook = "overtook",
	overtaken = "overtaken", voteOpened = "gateBell", votePicked = "rankBell",
	wipeShut = "wipeShut", wipeOpen = "wipeOpen",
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
-- A mask: one whoosh for all, and under it something of its own, so that each is known by
-- ear. { pitch of the whoosh, second sound, its pitch, its loudness }
local MASK_SOUND: { [string]: { any } } = {
	dash = { 1.1, "kickvalve", 1.15, 0.7 },
	twin = { 1.35, "arc", 1.2, 0.7 },
	hop = { 0.8, "kickvalve", 0.75, 1 },
	float = { 0.6, "shield", 0.8, 0.8 },
	charge = { 0.7, "overdrive", 0.85, 1.1 },
	pull = { 0.9, "tether", 1, 1 },
	grip = { 1, "skidStage", 0.8, 1 },
	boil = { 0.75, "overdrive", 1.3, 0.9 },
}
Bus.on("maskUsed", function()
	local s = MASK_SOUND[DriveState.mask]
	if s then
		play("maskUse", s[1])
		play(s[2], s[3], s[4])
	end
end)
Bus.on("maskBurst", function(count: number) -- every stack in a row a little higher
	play("kickvalve", 0.8 + 0.12 * math.min(count, 6), 1.1)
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
-- RaceHud says when; if it doesn't, the road does
local function lastStretch()
	if final or not playing or DriveState.phase ~= "rolling" then
		return
	end
	final = true
	play("finalStretch")
	swell = math.max(swell, 0.2)
end
Bus.on("finalStretch", lastStretch)
for _, event in { "launch", "reset", "finished" } do
	Bus.on(event, function()
		final, ending, muffled, rush = false, "", 0, 0
		progress, roadHint = 0, nil
	end)
end
local kick = 0 -- dies away: the engine lets go at the launch
Bus.on("launch", function()
	launchedAt = os.clock()
	swell = 0.35 -- the brakes are off, and so is the lid on the music
	kick = 1
end)
-- into the lead, or out of it
local placeWas, leadAt = 0, 0
player:GetAttributeChangedSignal("RacePosition"):Connect(function()
	local now, at = os.clock(), (player:GetAttribute("RacePosition") :: number?) or 0
	local was = placeWas
	placeWas = at
	if not playing or DriveState.phase ~= "rolling" or now - launchedAt < 4 or now - leadAt < 2.5 or was == at then
		return
	end
	if at == 1 and was > 1 then
		leadAt = now
		play("leadTaken")
		swell = math.max(swell, 0.3)
		rush = math.max(rush, 0.35)
	elseif was == 1 and at > 1 then
		leadAt = now
		play("leadLost")
		duck(0.7, 0.4)
		rush = math.max(rush, 0.45)
	end
end)
Bus.on("reset", function() -- racing again already: no fanfare over the start line
	for _, key in { "stingFirst", "stingGood", "finalStretch", "finishWin" } do
		silence(key)
	end
end)
Bus.on("finished", function(_t: number, at: number?, good: boolean)
	silence("finalStretch")
	if not good then
		ending = "lost"
		play("finishLose")
		return
	end
	ending = "won"
	duck(0.7, 1.8)
	swell = 0.25
	play("finishWin")
	play(at == 1 and "stingFirst" or "stingGood")
end)
Bus.on("rankUp", function()
	silence("stingFirst")
	silence("stingGood")
	duck(0.7, 2)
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
	children.target = playing and 0 or children.loudest * math.clamp(near * 1.4 - 0.4, 0, 1) * (1 - thrill)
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
local function runCheers(dt: number)
	for _, c in cheers do
		local s = c.sound
		if s.IsPlaying then
			local left = s.TimeLength > 0 and s.TimeLength - s.TimePosition or 1
			listen(s, 0.3, dt)
			s.Volume = held(s, c.peak) * math.clamp((os.clock() - c.startAt) / 0.22, 0, 1) * math.clamp(left / 1.1, 0, 1)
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
		partyHorns(playing and 0 or 2, cam.CFrame.Position + cam.CFrame.LookVector * 40)
	end
end)
Bus.on("finished", function(_t: number, _place: number?, good: boolean)
	local cam = workspace.CurrentCamera
	if good and cam then
		play("popper", 0.97, 0.45)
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
-- the closest rival's engine, from where they are: heard before they are seen
local rivalAt = Instance.new("Attachment")
rivalAt.Name = "RivalEngine"
rivalAt.Parent = workspace.Terrain
do
	local s = loops.rival.sound
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance, s.RollOffMaxDistance = 35, 170
	s.Parent = rivalAt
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
local fast, flat, load, airborneFor = 0, 0, 0, 0 -- flat: beyond what the hill gives, up to 150
local lastSpeed = 0

local function want(name: string, share: number)
	loops[name].target = math.max(share, 0) * loops[name].level
end

local function driveSounds(dt: number)
	for _, l in loops do
		l.target = 0
	end
	kick = math.max(kick - dt * 0.8, 0)
	local chassis = DriveState.chassis
	if not (playing and chassis and chassis.Parent) or DriveState.phase == "none" then
		fast, flat, load, airborneFor, lastSpeed = 0, 0, 0, 0, 0
		return
	end
	local speed = chassis.AssemblyLinearVelocity.Magnitude
	fast += (math.clamp(speed / 90, 0, 1) - fast) * (1 - math.exp(-6 * dt))
	flat += (math.clamp((speed - 80) / 70, 0, 1) - flat) * (1 - math.exp(-6 * dt))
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
	-- Pitch and loudness both climb all the way up to a full launch.
	local pitch, loud = voice[1], voice[2]
	loops.purr.sound.PlaybackSpeed = pitch * (0.9 + fast * 0.25)
	loops.engine.sound.PlaybackSpeed = pitch * (0.75 + fast * 0.35 + flat * 0.2 + load * 0.06 + kick * 0.06)
	loops.whir.sound.PlaybackSpeed = 0.85 + fast * 0.2 + flat * 0.2
	want("purr", loud * (1 - fast * 0.7))
	want("engine", loud * (0.3 + fast * 0.4 + load * 0.2 + flat * 0.4 + kick * 0.25))
	want("whir", loud * (math.clamp((fast - 0.55) / 0.45, 0, 1) * (0.5 + load * 0.4) + flat * 0.5))

	local rival = rivalBody
	if rival and rival.Parent then
		rivalAt.WorldPosition = rival.Position
		loops.rival.sound.PlaybackSpeed = 1.12 + fast * 0.2
		want("rival", math.clamp(rivalNear * 1.6, 0, 1))
	end

	if DriveState.phase == "ready" then
		if DriveState.charging then
			want("boiler", 0.3 + math.clamp(DriveState.charge, 0, 1.2))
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
	want("wind", fast * fast * 0.75 + flat * 0.6)
	loops.wind.sound.PlaybackSpeed = 0.85 + fast * 0.2 + flat * 0.2
	if DriveState.grounded then
		airborneFor = 0
		local roll = math.min(fast * 1.3, 1) + flat * 0.4
		want("rollRough", surface.rough * roll)
		want("rollGrit", surface.grit * roll)
		want("rollIce", surface.ice * roll)
		loops.rollRough.sound.PlaybackSpeed = 0.82 + fast * 0.25 + flat * 0.15
		loops.rollGrit.sound.PlaybackSpeed = 0.85 + fast * 0.2 + flat * 0.15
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
	feelRace(dt)
	if progress >= FINAL_FROM + 0.02 and ending == "" and os.clock() - launchedAt > 15 then
		lastStretch()
	end
	mixMusic(dt)
	driveSounds(dt)
	runCrowd(dt)
	runCheers(dt)
	holdDown(dt)
	local ease = 1 - math.exp(-8 * dt)
	local power = onAir and (musicLevel * onAir.gain) ^ 2 or 0
	for _, l in loops do
		local s = l.sound
		if l.target > 0 and not s.IsPlaying then
			if s.TimeLength > 0 then -- never the same first second twice running
				s.TimePosition = math.random() * s.TimeLength * 0.8
			end
			s:Play()
		end
		if s.IsPlaying then
			local h = listen(s, 0.1, dt)
			s.Volume += (volumeFor(l.target, h, SFX_SLIDER, 4) - s.Volume) * ease
			power += (s.Volume * h.mean * SFX_SLIDER) ^ 2
			if l.target == 0 and s.Volume < 0.004 then
				s.Volume = 0
				s:Stop()
			end
		end
	end
	-- the ceiling for one-shots follows the bed; RideSounds and HazardSounds read it too
	local top = math.clamp(math.sqrt(power) * OVER_BED, LEAST_CEILING, MOST_CEILING) / SFX_SLIDER
	ceiling += (top - ceiling) * (1 - math.exp(-6 * dt))
	if math.abs(((sfxGroup:GetAttribute("Ceiling") :: number?) or 0) - ceiling) > 0.01 then
		sfxGroup:SetAttribute("Ceiling", ceiling)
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
	local pieces: { any } = {}
	for _, list in Config.music do
		for _, id in list[1] do
			table.insert(pieces, "rbxassetid://" .. tostring(id))
		end
	end
	ContentProvider:PreloadAsync(pieces)
end)
