--!strict
-- Group races through the Multiplayer portal. Players queue; after a short window
-- everyone queued lines up on the first racer's course with a shared countdown. Bots
-- fill the rest of the grid. Several group races can run at once.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Course = require(Shared:WaitForChild("Course"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Bots = require(script.Parent:WaitForChild("Bots"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local lobbyUiRemote = remotes:WaitForChild("LobbyUi") :: RemoteEvent

local groupRaceRemote = Instance.new("RemoteEvent")
groupRaceRemote.Name = "GroupRace"
groupRaceRemote.Parent = remotes

local joinQueueRemote = Instance.new("RemoteEvent")
joinQueueRemote.Name = "JoinMpQueue"
joinQueueRemote.Parent = remotes

local spawnKartBus = ServerStorage:WaitForChild("SpawnKartBus", 60) :: BindableEvent

local QUEUE_WINDOW = 12 -- seconds after first joiner before the race starts
local GRID = 8
local queue: { Player } = {}
local queueTimer: thread? = nil
local startsAt = 0

local function startGroupRace()
	queueTimer = nil
	local racers = {}
	for _, p in queue do
		if p.Parent and p.Character then
			table.insert(racers, p)
		end
	end
	table.clear(queue)
	if #racers == 0 then
		return
	end

	local courseId = Course.idOf(racers[1])
	local heat = RaceState.startGroup(racers, courseId)
	for _, p in racers do
		spawnKartBus:Fire(p)
		lobbyUiRemote:FireClient(p, { action = "enteredPlay" })
	end
	-- synchronized countdown: clients hold the launcher until GO
	task.wait(0.5)
	for _, p in racers do
		groupRaceRemote:FireClient(p, { action = "countdown", seconds = 3 })
	end
	task.wait(3)
	Bots.go(heat)
end

joinQueueRemote.OnServerEvent:Connect(function(player)
	if table.find(queue, player) or RaceState.inActiveGroup(player) then
		return
	end
	table.insert(queue, player)
	if #queue >= GRID then
		if queueTimer then
			task.cancel(queueTimer)
		end
		startGroupRace()
	elseif not queueTimer then
		startsAt = os.clock() + QUEUE_WINDOW
		queueTimer = task.delay(QUEUE_WINDOW, startGroupRace)
		task.spawn(function() -- everyone waiting sees the same clock
			while queueTimer and #queue > 0 do
				local course = Tracks.byId[Course.idOf(queue[1])].name
				for _, p in queue do
					lobbyUiRemote:FireClient(p, {
						action = "toast",
						text = ("%s starts in %d. Racers: %d"):format(course, math.max(math.ceil(startsAt - os.clock()), 0), #queue),
					})
				end
				task.wait(1)
			end
		end)
	end
end)

Players.PlayerRemoving:Connect(function(p)
	local i = table.find(queue, p)
	if i then
		table.remove(queue, i)
	end
end)
