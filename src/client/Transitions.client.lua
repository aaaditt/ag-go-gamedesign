--!strict
-- One wipe for every change of place: yard to course, course to yard, course to course.
-- The shutters close over the cut and open once the place you are going to is really there.
--
-- A trip starts in one of two ways. A button that sends you somewhere fires
-- `travel`(to, name?, patience?) and tells the server a moment later, so the shutters are
-- already moving. Everything else (portals, group races, the results screen, dying) shows
-- up as `playMode` or a new CourseId, and starts or confirms a trip then.
-- An unconfirmed trip opens again by itself, and none lasts longer than LONGEST.
--
-- While closed the player's `Covered` attribute is "closing" and then "shut"; course
-- intros, the yard's screens and the sky wait for it. CameraHeld keeps the old view still.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local K = require(Shared:WaitForChild("UIKit"))

local first = ReplicatedFirst:WaitForChild("First", 10)
local wipeModule = first and first:WaitForChild("Wipe", 10)
if not wipeModule then
	return -- no shutters, then: everything still works, with plain cuts
end
local Wipe = require(wipeModule) :: any

local player = Players.LocalPlayer
local SOONEST = 0.6 -- closed long enough to read the sign
local PATIENCE = 1.2 -- for the server to say we are going at all
local LONGEST = 6

-- over the menus and the results, under the toasts
local shutters = Wipe.shutters("Transition", 35, player:WaitForChild("PlayerGui"))

type Place = "course" | "yard"
type Trip = { to: Place, sure: boolean, since: number, patience: number, hurry: boolean }
local trip: Trip? = nil
local playing = false

local function rootPart(): BasePart?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root and root:IsA("BasePart") and root or nil
end
local function platform(): BasePart?
	local lobby = workspace:FindFirstChild("Lobby")
	local p = lobby and lobby:FindFirstChild("SpawnPlatform")
	return p and p:IsA("BasePart") and p or nil
end

local function arrived(to: Place): boolean
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	if to == "yard" then
		local root, spot = rootPart(), platform()
		return kart == nil and root ~= nil and spot ~= nil and (root.Position - spot.Position).Magnitude < 120
	end
	local chassis = kart and kart:FindFirstChild("Chassis")
	local courses = workspace:FindFirstChild("Courses")
	local track = courses and courses:FindFirstChild(Course.idOf(player))
	local pad, line = track and track:FindFirstChild("StartPad"), track and track:FindFirstChild("DrivingLine")
	if not (track and chassis and chassis:IsA("BasePart") and pad and pad:IsA("BasePart") and track:FindFirstChild("FinishPad")) then
		return false
	end
	local marks = (track:GetAttribute("Marks") :: number?) or 0
	return (chassis.Position - pad.Position).Magnitude < 150 and (marks == 0 or (line ~= nil and #line:GetChildren() >= marks))
end

local function lift(t: Trip)
	trip = nil
	local spot = platform()
	if not playing and spot and arrived("yard") then
		-- the standard camera keeps the way it last looked: turn it to the race gate
		local cam = workspace.CurrentCamera
		if cam then
			local ahead = (spot.CFrame.LookVector + Vector3.new(0, -0.22, 0)).Unit
			cam.CFrame = CFrame.lookAlong(spot.Position + Vector3.new(0, 6, 0) - ahead * 12, ahead)
		end
	end
	player:SetAttribute("CameraHeld", nil)
	player:SetAttribute("Covered", nil)
	shutters.open()
	Bus.fire("wipeOpen")
end

local function run(t: Trip)
	task.wait(Wipe.SHUT)
	player:SetAttribute("Covered", "shut")
	while not t.hurry do
		local age = os.clock() - t.since
		if age > LONGEST or (not t.sure and age > t.patience) then
			break
		end
		if t.sure and age > SOONEST then
			local ok, there = pcall(arrived, t.to)
			if not ok or there then
				break
			end
		end
		task.wait()
	end
	lift(t)
end

local function go(to: Place, sure: boolean, name: string?, patience: number?)
	local def = Tracks.byId[name or Course.idOf(player)]
	local words, color = "The yard", K.CORAL
	if to == "course" and def then
		words, color = def.name, Tracks.WORLDS[def.world].color:Lerp(K.INK, 0.25)
	end
	local t = trip
	if t then -- already closed: a change of plan, or the server's answer
		if sure or not t.sure then
			t.to, t.sure = to, sure
			shutters.shut(words, color)
		end
		return
	end
	local fresh: Trip = { to = to, sure = sure, since = os.clock(), patience = patience or PATIENCE, hurry = false }
	trip = fresh
	player:SetAttribute("Covered", "closing")
	player:SetAttribute("CameraHeld", true)
	shutters.shut(words, color)
	Bus.fire("wipeShut")
	task.spawn(run, fresh)
end

Bus.on("travel", function(to: Place, name: string?, patience: number?)
	go(to, false, name, patience)
end)
Bus.on("playMode", function(on: boolean)
	playing = on
	go(on and "course" or "yard", true)
end)
player:GetAttributeChangedSignal("CourseId"):Connect(function()
	if playing then -- on foot it only changes where RACE will take you
		go("course", true)
	end
end)

-- nothing may hide a race that has started
local function hurry()
	local t = trip
	if t then
		t.hurry = true
	end
end
Bus.on("launch", hurry)
Bus.on("countGo", hurry)
