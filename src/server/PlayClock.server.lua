--!strict
-- Which minutes were really played? One counts if in it the server saw the player launch or
-- finish, or saw them or their rig get 20 studs away from where they were. DataService adds
-- the counted ones up for the day's gifts, so nobody is paid for leaving the game open.

local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local RaceState = require(script.Parent:WaitForChild("RaceState"))
local playMinuteBus = ServerStorage:WaitForChild("PlayMinuteBus") :: BindableEvent

local MINUTE = 60
local LOOK = 2 -- seconds between looks
local FAR = 20 -- studs

type Clock = { since: number, active: boolean, from: Vector3?, part: BasePart? }
local clocks: { [Player]: Clock } = {}

local function start(player: Player)
	if not clocks[player] then
		clocks[player] = { since = os.clock(), active = false, from = nil, part = nil }
	end
end

local function bodyOf(player: Player): BasePart?
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local body = kart and kart:FindFirstChild("Chassis") or player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return body and body:IsA("BasePart") and body or nil
end

local function look(player: Player, clock: Clock, now: number)
	if not clock.active then
		local body = bodyOf(player)
		if body ~= clock.part or not clock.from then -- got in, got out, or came back to life: that isn't moving
			clock.part, clock.from = body, body and body.Position or nil
		elseif body and (body.Position - clock.from).Magnitude >= FAR then
			clock.active = true
		end
	end
	if now - clock.since >= MINUTE then
		if clock.active then
			playMinuteBus:Fire(player)
		end
		clock.since, clock.active, clock.from = now, false, nil
	end
end

local function sawRacing(player: Player)
	local clock = clocks[player]
	if clock then
		clock.active = true
	end
end
RaceState.onLaunch(sawRacing)
RaceState.onFinish(sawRacing)

Players.PlayerAdded:Connect(start)
Players.PlayerRemoving:Connect(function(player)
	clocks[player] = nil
end)
for _, player in Players:GetPlayers() do
	start(player)
end

while true do
	task.wait(LOOK)
	local now = os.clock()
	for player, clock in clocks do
		look(player, clock, now)
	end
end
