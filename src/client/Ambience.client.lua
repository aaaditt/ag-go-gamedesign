--!strict
-- The sound of the place: the yard's crowd and birds; out on the courses only wind, sea and
-- rain. It lies under everything else and thins out at speed, when engine and wheels take
-- over. What each place has is in GameConfig.ambience.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Config = require(Shared:WaitForChild("GameConfig"))
local Course = require(Shared:WaitForChild("Course"))
local DriveState = require(Shared:WaitForChild("DriveState"))
local Tracks = require(Shared:WaitForChild("Tracks"))

local player = Players.LocalPlayer
local OVERLAP = 1.8 -- seconds one take lies over the next
local CHANGE = 2.5 -- seconds from one place to another

-- a group inside "Effects", so the player's effects volume counts here too
local effects = SoundService:WaitForChild("Effects") :: SoundGroup
local group = Instance.new("SoundGroup")
group.Name = "Ambience"
group.Parent = effects

local function sound(id: number, parent: Instance): Sound
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. tostring(id)
	s.Volume = 0
	s.SoundGroup = group
	s.Parent = parent
	return s
end

type Bed = { volume: number, takes: { Sound }, current: number, startedAt: number }
type Place = { key: string, folder: Folder, beds: { Bed }, gain: number }
local places: { Place } = {} -- the last one is where we are; the others are fading out

local function enter(key: string)
	local folder = Instance.new("Folder")
	folder.Name = "Ambience_" .. key
	folder.Parent = group
	local beds: { Bed } = {}
	for i, def in Config.ambience[key].beds do
		local takes = {}
		for _, id in def.takes do
			table.insert(takes, sound(id, folder))
		end
		if #takes == 1 then -- a take can't overlap itself
			table.insert(takes, sound(def.takes[1], folder))
		end
		local first = math.random(#takes)
		takes[first]:Play()
		beds[i] = { volume = def.volume, takes = takes, current = first, startedAt = os.clock() }
	end
	table.insert(places, { key = key, folder = folder, beds = beds, gain = 0 })
end

-- rises over the first OVERLAP seconds and falls over the last ones
local function envelope(s: Sound): number
	if s.TimeLength <= 0 or not s.IsPlaying then
		return 0
	end
	local edge = math.min(s.TimePosition, s.TimeLength - s.TimePosition) / OVERLAP
	return math.sin(math.clamp(edge, 0, 1) * math.pi / 2)
end

local function runBed(bed: Bed, gain: number)
	local s = bed.takes[bed.current]
	local left = s.TimeLength - s.TimePosition
	local ending = s.TimeLength > 0 and (left <= OVERLAP or not s.IsPlaying)
	local stuck = s.TimeLength <= 0 and os.clock() - bed.startedAt > 12 -- it won't load: try another
	if ending or stuck then
		-- any take but the one that is just ending
		bed.current = (bed.current - 1 + math.random(#bed.takes - 1)) % #bed.takes + 1
		bed.startedAt = os.clock()
		local following = bed.takes[bed.current]
		following.Volume = 0
		following.TimePosition = 0
		following:Play()
	end
	for _, take in bed.takes do
		if take.IsPlaying then
			take.Volume = bed.volume * gain * envelope(take)
		end
	end
end

-- ============ now and then ============
-- Single sounds from a random side of the camera. Two can overlap, never more.
local calls: { Sound } = {}
for i = 1, 2 do
	local at = Instance.new("Attachment")
	at.Name = "AmbientCall"
	at.Parent = workspace.Terrain
	local s = sound(0, at)
	s.SoundId = ""
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance, s.RollOffMaxDistance = 60, 420
	calls[i] = s
end
local nextCall = 1
local lastSpot = 0
local function call(key: string)
	local list = Config.ambience[key].spots
	local cam = workspace.CurrentCamera
	if #list == 0 or not cam then
		return
	end
	local pick = math.random(#list)
	if pick == lastSpot then
		pick = pick % #list + 1
	end
	lastSpot = pick
	local s = calls[nextCall]
	nextCall = nextCall % #calls + 1
	local turn, far = math.random() * 2 * math.pi, 45 + math.random() * 60
	local at = s.Parent :: Attachment
	at.WorldPosition = cam.CFrame.Position + Vector3.new(math.cos(turn) * far, 10, math.sin(turn) * far)
	s:Stop()
	s.SoundId = "rbxassetid://" .. tostring(list[pick][1])
	s.Volume = list[pick][2]
	s.PlaybackSpeed = 0.96 + math.random() * 0.08
	s:Play()
end

-- ============ where we are ============
local playing = false
local here = ""
local callAt = 0
local function setNextCall(key: string)
	local every = Config.ambience[key].every
	callAt = os.clock() + every[1] + math.random() * (every[2] - every[1])
end
local function choose()
	local key = "yard"
	if playing then
		local def = Tracks.byId[Course.idOf(player)]
		key = def and def.theme.propStyle or "vale"
	end
	if key == here or not Config.ambience[key] then
		return
	end
	here = key
	lastSpot = 0
	enter(key)
	setNextCall(key)
end
Bus.on("playMode", function(on: boolean)
	playing = on
	choose()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(choose)
choose()

-- birds and wind give way to a stand full of people
local crowd, crowdAt = 0, 0
Bus.on("crowdLevel", function(near: number, thrill: number)
	crowd, crowdAt = near * (0.3 + 0.5 * thrill), os.clock()
end)

local level = 1
RunService.Heartbeat:Connect(function(dt)
	-- at full speed the place is still there, but behind the rig
	local speed = playing and DriveState.phase == "rolling" and math.clamp(DriveState.speed / 90, 0, 1) or 0
	if os.clock() - crowdAt > 0.6 then
		crowd = 0
	end
	level += ((playing and 0.7 or 1) * (1 - speed * 0.6) * (1 - crowd) - level) * (1 - math.exp(-2 * dt))
	group.Volume = level
	for i = #places, 1, -1 do
		local place = places[i]
		local step = dt / CHANGE
		if i < #places then
			place.gain -= step
			if place.gain <= 0 then
				place.folder:Destroy()
				table.remove(places, i)
				continue
			end
		else
			place.gain = math.min(place.gain + step, 1)
		end
		for _, bed in place.beds do
			runBed(bed, place.gain)
		end
	end
	if os.clock() >= callAt and here ~= "" then
		setNextCall(here)
		call(here)
	end
end)
