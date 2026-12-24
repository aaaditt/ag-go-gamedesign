--!strict
-- Loads courses side by side, each at its own spot on a wide grid, so everybody on the
-- server can race whatever they like at the same time. Built on demand, removed again
-- once nobody has been there for a while.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tracks = require(Shared:WaitForChild("Tracks"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))
local TrackGen = require(script.Parent:WaitForChild("TrackGen"))
local SceneryGen = require(script.Parent:WaitForChild("SceneryGen"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))

-- Courses reach about 3000 studs from their start and scenery another 650; haze and each
-- player's `Lod` keep a neighbour out of sight.
local SPACING = 6500
local UNLOAD_AFTER = 60

type Loaded = { track: Instance, line: SplineUtil.Spline?, nodes: { CFrame }, alts: { [number]: Vector3 }, nodeDists: { number }, lastUsed: number }

local Courses = {}

local loaded: { [string]: Loaded } = {}
local building: { [string]: boolean } = {}

local folder = Instance.new("Folder")
folder.Name = "Courses"
folder.Parent = workspace

local customTracks = Instance.new("Folder")
customTracks.Name = "CustomTracks"
customTracks.Parent = ServerStorage

-- a hand-edited track saved in the place replaces the generated one for its course
local existing = workspace:FindFirstChild("Track")
if existing then
	local id = (existing:GetAttribute("TrackId") :: string?) or Tracks.DEFAULT
	existing.Name = id
	existing.Parent = customTracks
	print(("[Courses] Using the hand-edited track for %s"):format(id))
end

local function originOf(def: Tracks.TrackDef): Vector3
	return Vector3.new((def.world - 1) * SPACING, 0, (def.order - 1) * -SPACING)
end

local function build(def: Tracks.TrackDef): Instance
	local custom = customTracks:FindFirstChild(def.id)
	if not custom then
		return TrackGen.Build(def, originOf(def), folder)
	end
	local track = custom:Clone()
	for _, part in track:GetDescendants() do
		if part:IsA("BasePart") then
			part.CFrame += originOf(def)
		end
	end
	return track
end

local function nodesOf(track: Instance): { CFrame }
	local respawn = track:FindFirstChild("RespawnNodes")
	local anchor = respawn and respawn:FindFirstChild("NodeAnchor")
	local marks: { Attachment } = {}
	for _, a in anchor and anchor:GetChildren() or {} do
		if a:IsA("Attachment") and a.Name:sub(1, 4) == "Node" then
			table.insert(marks, a)
		end
	end
	table.sort(marks, function(a, b)
		return a.Name < b.Name
	end)
	local out = {}
	for i, a in marks do
		out[i] = a.WorldCFrame
	end
	return out
end

-- the same checkpoints for somebody on a shortcut, by their number
local function altsOf(track: Instance): { [number]: Vector3 }
	local respawn = track:FindFirstChild("RespawnNodes")
	local anchor = respawn and respawn:FindFirstChild("NodeAnchor")
	local out: { [number]: Vector3 } = {}
	for _, a in anchor and anchor:GetChildren() or {} do
		local i = a.Name:match("^Alt(%d+)$")
		if i and a:IsA("Attachment") then
			out[tonumber(i) :: number] = a.WorldPosition
		end
	end
	return out
end

local function placesOf(nodes: { CFrame }): { Vector3 }
	local out: { Vector3 } = {}
	for i, node in nodes do
		out[i] = node.Position
	end
	return out
end

-- Waits a few frames the first time, while the road is laid. The course has its id for a
-- name only once that is done, so nobody finds half of one.
function Courses.ensure(id: string): Loaded
	while building[id] do
		task.wait()
	end
	local entry = loaded[id]
	if not entry then
		building[id] = true
		local def = Tracks.byId[id]
		local ok, result = pcall(build, def)
		building[id] = nil -- nothing below waits, so nobody can start a second one
		if not ok then
			error(("[Courses] %s: %s"):format(id, tostring(result)))
		end
		local track = result :: Instance
		track.Name = id
		track.Parent = folder
		local line, nodes = RaceLine.fromTrack(track), nodesOf(track)
		entry = { track = track, line = line, nodes = nodes, alts = altsOf(track), nodeDists = RaceLine.distsOf(placesOf(nodes), line), lastUsed = 0 }
		loaded[id] = entry
		SceneryGen.Build(def, track) -- terrain and props around it (async)
	end
	entry.lastUsed = os.clock()
	return entry
end

function Courses.spawnCFrame(id: string): CFrame
	local entry = Courses.ensure(id)
	local pad = entry.track:FindFirstChild("StartPad")
	local att = pad and pad:FindFirstChild("KartSpawn")
	return att and att:IsA("Attachment") and att.WorldCFrame or entry.nodes[1]
end

-- called now and then with the courses that have somebody on them
function Courses.sweep(inUse: { [string]: boolean })
	local now = os.clock()
	for id, entry in loaded do
		if inUse[id] or id == Tracks.DEFAULT then -- the default is also the view from the lobby
			entry.lastUsed = now
		elseif now - entry.lastUsed > UNLOAD_AFTER then
			loaded[id] = nil
			-- it goes piece by piece, so it must not be found under its name any more: somebody
			-- may pick the same course again meanwhile and get a new one
			entry.track.Name = id .. "_leaving"
			task.spawn(LodChunks.remove, entry.track)
			SceneryGen.Remove(id)
		end
	end
end

return Courses
