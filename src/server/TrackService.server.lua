--!strict
-- Which course each player is on: their choice, theirs alone. Loading and unloading is
-- in Courses.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Tracks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tracks"))
local Courses = require(script.Parent:WaitForChild("Courses"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local selectTrackRemote = Instance.new("RemoteEvent")
selectTrackRemote.Name = "SelectTrack"
selectTrackRemote.Parent = remotes

local rebuildKartBus = ServerStorage:WaitForChild("RebuildKartBus", 30) :: BindableEvent?

Courses.ensure(Tracks.DEFAULT)

selectTrackRemote.OnServerEvent:Connect(function(player, trackId)
	local def = typeof(trackId) == "string" and Tracks.byId[trackId]
	if not def or player:GetAttribute("CourseId") == def.id then
		return
	end
	local stars = (player:GetAttribute("TotalStars") :: number?) or 0
	if not Tracks.openTo(def.id, stars) and not player:GetAttribute("AdminUnlockAll") then
		return
	end
	if RaceState.inActiveGroup(player) then
		local ui = remotes:FindFirstChild("LobbyUi") :: RemoteEvent?
		if ui then
			ui:FireClient(player, { action = "toast", text = "Finish or leave the group race first." })
		end
		return
	end
	RaceState.leave(player)
	player:SetAttribute("ChallengeId", def.id .. "_race") -- until their pick arrives: a quick launch needs an event of this course
	player:SetAttribute("CourseId", def.id)
	Courses.ensure(def.id)
	if rebuildKartBus then
		rebuildKartBus:Fire(player) -- moves the rig over; does nothing on foot
	end
end)

while true do
	task.wait(10)
	local inUse = {}
	for _, player in Players:GetPlayers() do
		local heat = RaceState.currentHeat(player)
		if heat then
			inUse[heat.courseId] = true
		end
	end
	Courses.sweep(inUse)
end
