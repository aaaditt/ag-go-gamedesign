--!strict
-- Everything you hear. Effects answer ClientBus events; engine, wind and tyres follow
-- the rig; music follows where you are. Ids and levels live in GameConfig, the player's
-- own volumes in the SettingsJson attribute.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Config = require(Shared:WaitForChild("GameConfig"))
local Course = require(Shared:WaitForChild("Course"))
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
type Effect = { voices: { Sound }, next: number, last: number, pitch: number }
local effects: { [string]: Effect } = {}
for key, def in Config.sounds do
	if def[1] ~= 0 then
		local voices = {}
		for _ = 1, VOICES do
			table.insert(voices, make(def[1], def[2] or 0.6, false, sfxGroup))
		end
		effects[key] = { voices = voices, next = 1, last = 0, pitch = def[3] or 1 }
	end
end
local function play(key: string, pitch: number?)
	local fx = effects[key]
	local now = os.clock()
	if not fx or now - fx.last < MIN_GAP then
		return
	end
	fx.last = now
	local s = fx.voices[fx.next]
	fx.next = fx.next % VOICES + 1
	s.PlaybackSpeed = fx.pitch * (pitch or 1) * (0.97 + math.random() * 0.06)
	s.TimePosition = 0
	s:Play()
end

for event, key in {
	launch = "launch", skidBoost = "skidBoost", boostPad = "boostPad", shield = "shield",
	shieldBlocked = "shieldBlocked", playerFrozen = "frozen", gatePassed = "gatePassed",
	gateMissed = "gateMissed", star = "star", crate = "crate", gadgetUsed = "gadget",
	incoming = "incoming", landed = "land", bought = "buy", fitted = "fitted",
	countTick = "countTick", countGo = "countGo", uiClick = "uiClick", openGarage = "uiOpen",
	openMap = "uiOpen", openGadgets = "uiOpen", challenge = "uiClick",
} do
	Bus.on(event, function()
		play(key)
	end)
end
local cogRun, lastCog = 0, 0
Bus.on("cog", function() -- a run of cogs climbs gently
	local now = os.clock()
	cogRun = now - lastCog < 3 and math.min(cogRun + 1, 10) or 0
	lastCog = now
	play("coin", 1 + cogRun * 0.02)
end)

-- ============ music ============
local tracks: { [any]: Sound } = {}
local current: Sound? = nil
local MUSIC_LEVEL = 0.4
local function fade(s: Sound, to: number, seconds: number)
	TweenService:Create(s, TweenInfo.new(seconds), { Volume = to }):Play()
end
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
	local old = current
	current = s
	if old then
		fade(old, 0, 1.2)
		task.delay(1.3, function()
			if current ~= old then
				old:Pause()
			end
		end)
	end
	s:Resume()
	if not s.IsPlaying then
		s:Play()
	end
	fade(s, MUSIC_LEVEL, 1.5)
end
local playing = false
local function chooseMusic()
	local def = Tracks.byId[Course.idOf(player)]
	setMusic(playing and def and def.world or "lobby")
end
Bus.on("playMode", function(on: boolean)
	playing = on
	chooseMusic()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(chooseMusic)
chooseMusic()

Bus.on("finished", function(_t: number, _place: number, success: boolean)
	play(success and "finishWin" or "finishLose")
	local s = current -- let the result have its moment
	if s then
		fade(s, MUSIC_LEVEL * 0.35, 0.3)
		task.delay(3.5, function()
			if current == s then
				fade(s, MUSIC_LEVEL, 1.5)
			end
		end)
	end
end)

-- ============ engine, wind, tyres ============
local function loop(name: string): (Sound, number)
	local def = Config.loops[name]
	local s = make(def[1], 0, true, sfxGroup)
	return s, def[2]
end
local engine, engineLevel = loop("engine")
local wind, windLevel = loop("wind")
local tyres, tyresLevel = loop("skid")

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

local function follow(s: Sound, target: number, dt: number)
	s.Volume += (target - s.Volume) * (1 - math.exp(-8 * dt))
	if s.Volume > 0.004 then
		if not s.IsPlaying then
			s:Play()
		end
	elseif target == 0 and s.IsPlaying then
		s:Stop()
	end
end
RunService.Heartbeat:Connect(function(dt)
	local kart = playing and workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	local fast, idle, skidding = 0, 0, false
	if chassis and chassis:IsA("BasePart") then
		fast = math.clamp(chassis.AssemblyLinearVelocity.Magnitude / 90, 0, 1)
		idle = 0.35
		skidding = InputState.skidding
	end
	-- a narrow pitch range: the engine should strain, not squeal
	engine.PlaybackSpeed = voice[1] * (0.8 + fast * 0.45)
	follow(engine, idle > 0 and engineLevel * voice[2] * (idle + fast * 0.65) or 0, dt)
	wind.PlaybackSpeed = 0.9 + fast * 0.2
	follow(wind, windLevel * fast * fast, dt)
	follow(tyres, skidding and tyresLevel * (0.4 + fast * 0.6) or 0, dt)
end)
