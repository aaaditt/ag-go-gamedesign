--!strict
-- Keeps each player's fastest drive down each course, to race against (Ghost.client).
-- For looks only: nothing here reaches results, times or rewards, and a player is only
-- ever sent their own.
--
-- After a finish DataService believes, the server asks for that drive if it beats the kept
-- one. Anything not asked for is ignored, so uploads can't be more frequent than finishes.
--
-- Store "Ghosts_v1", key "User_<UserId>" (deletion-request template "User_{UserId}"):
-- { [courseId] = { t = seconds, marks = course layout, d = base64 of the drive } }
-- A drive is 12 bytes per sample, 8 a second: position x y z (1/8 stud, from the start
-- line) and rotation x y z (1/10000 rad), each a signed 16-bit number.

local DataStoreService = game:GetService("DataStoreService")
local EncodingService = game:GetService("EncodingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Challenges = require(Shared:WaitForChild("Challenges"))
local Course = require(Shared:WaitForChild("Course"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Courses = require(script.Parent:WaitForChild("Courses"))

local SAMPLE = 12 -- bytes
local RATE = 8 -- samples a second
local MAX_SECONDS = 300
local SLACK = 2.5 -- seconds the client's clock may differ: the launch takes time to arrive
local ANSWER_WITHIN = 20

type Drive = { t: number, marks: number, d: string }

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local runRemote = Instance.new("RemoteEvent") -- server: "send it" (courseId); client: (courseId, buffer)
runRemote.Name = "GhostRun"
runRemote.Parent = remotes
local getFn = Instance.new("RemoteFunction")
getFn.Name = "GetGhost"
getFn.Parent = remotes

local store: DataStore? = nil
pcall(function()
	store = DataStoreService:GetDataStore("Ghosts_v1")
end)

local drives: { [Player]: { [string]: Drive } } = {} -- read once per visit, when first needed
local reading: { [Player]: boolean } = {}
local retryAt: { [Player]: number } = {}
local wanted: { [Player]: { courseId: string, t: number, untilTime: number } } = {}
local lastAsk: { [Player]: number } = {}
local writing: { [number]: boolean } = {}
local writes = 0

local function keyOf(player: Player): string
	return "User_" .. player.UserId
end

-- the player's drives, or nil when they can't be read just now
local function drivesOf(player: Player): { [string]: Drive }?
	while reading[player] do
		task.wait(0.1)
	end
	if drives[player] or not player.Parent then
		return drives[player]
	end
	if not store then
		drives[player] = {}
		return drives[player]
	end
	if os.clock() < (retryAt[player] or 0) then
		return nil
	end
	reading[player] = true
	local ok, saved = pcall(function()
		return (store :: any):GetAsync(keyOf(player))
	end)
	reading[player] = nil
	if not ok then
		retryAt[player] = os.clock() + 30
		warn("[GhostService] Could not read a ghost: " .. tostring(saved))
		return nil
	end
	if not player.Parent then
		return nil
	end
	drives[player] = type(saved) == "table" and saved or {}
	return drives[player]
end

-- changes whenever the course does, so a ghost never floats beside a rebuilt road
local function marksOf(courseId: string): number
	return (Courses.ensure(courseId).track:GetAttribute("Marks") :: number?) or 0
end

local function current(have: { [string]: Drive }, courseId: string): Drive?
	local drive = have[courseId]
	if drive and drive.marks == marksOf(courseId) then
		return drive
	end
	return nil
end

getFn.OnServerInvoke = function(player, courseId)
	if typeof(courseId) ~= "string" or not Tracks.byId[courseId] or courseId ~= Course.idOf(player) then
		return nil
	end
	local now = os.clock()
	if now - (lastAsk[player] or -9) < 1 then
		return nil
	end
	lastAsk[player] = now
	local have = drivesOf(player)
	local drive = have and current(have, courseId)
	if not drive then
		return nil
	end
	local ok, data = pcall(function()
		return EncodingService:Base64Decode(buffer.fromstring(drive.d))
	end)
	return ok and { t = drive.t, data = data } or nil
end

local finishBus = ServerStorage:WaitForChild("AcceptedFinishBus") :: BindableEvent
finishBus.Event:Connect(function(player: Player, challengeId: string, _: number, driven: number)
	local def = Challenges.byId[challengeId]
	if not def or driven > MAX_SECONDS then
		return
	end
	local have = drivesOf(player)
	local best = have and current(have, def.trackId)
	if not have or (best and best.t <= driven) then
		return
	end
	wanted[player] = { courseId = def.trackId, t = driven, untilTime = os.clock() + ANSWER_WITHIN }
	runRemote:FireClient(player, def.trackId)
end)

-- does this look like a drive from the start line to the finish that took that long?
local function believable(courseId: string, t: number, data: buffer): boolean
	local size = buffer.len(data)
	local count = size // SAMPLE
	if size % SAMPLE ~= 0 or count < 2 or math.abs((count - 1) / RATE - t) > SLACK then
		return false
	end
	local function at(i: number): Vector3
		local o = i * SAMPLE
		return Vector3.new(buffer.readi16(data, o), buffer.readi16(data, o + 2), buffer.readi16(data, o + 4)) / 8
	end
	local pad = Courses.ensure(courseId).track:FindFirstChild("FinishPad")
	if not (pad and pad:IsA("BasePart")) then
		return false
	end
	local finish = pad.Position - Courses.spawnCFrame(courseId).Position
	return at(0).Magnitude < 150 and (at(count - 1) - finish).Magnitude < 150
end

local function writeDrive(player: Player, courseId: string, drive: Drive)
	local userId, key = player.UserId, keyOf(player)
	while writing[userId] do
		task.wait(0.2)
	end
	writing[userId] = true
	writes += 1
	for try = 1, 3 do
		local ok, err = pcall(function()
			(store :: any):UpdateAsync(key, function(old: any)
				local all = type(old) == "table" and old or {}
				local kept = all[courseId]
				if kept and kept.marks == drive.marks and kept.t <= drive.t then
					return nil -- a faster one arrived from another visit
				end
				all[courseId] = drive
				return all, { userId }
			end)
		end)
		if ok then
			break
		end
		warn("[GhostService] Could not save a ghost: " .. tostring(err))
		if try < 3 then
			task.wait(2 * try)
		end
	end
	writes -= 1
	writing[userId] = nil
end

runRemote.OnServerEvent:Connect(function(player, courseId, data)
	local want = wanted[player]
	wanted[player] = nil -- one answer per request, good or bad
	if not want or os.clock() > want.untilTime or courseId ~= want.courseId or typeof(data) ~= "buffer" then
		return
	end
	if buffer.len(data) > (MAX_SECONDS + 5) * RATE * SAMPLE or not believable(want.courseId, want.t, data) then
		return
	end
	local have = drives[player]
	if not have then
		return
	end
	local drive: Drive = {
		t = want.t,
		marks = marksOf(want.courseId),
		d = buffer.tostring(EncodingService:Base64Encode(data)), -- saves hold text only
	}
	have[want.courseId] = drive
	if store then
		writeDrive(player, want.courseId, drive)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	drives[player], retryAt[player], wanted[player], lastAsk[player] = nil, nil, nil, nil
end)
game:BindToClose(function()
	local untilTime = os.clock() + 20
	while writes > 0 and os.clock() < untilTime do
		task.wait(0.1)
	end
end)
