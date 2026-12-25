--!strict
-- docs/15 P16: admin / test-panel backend.
--
-- Who is an admin: EVERYONE inside Roblox Studio playtests; in the live game, the
-- place's creator plus any user ids listed in GameConfig.adminUserIds.
--
-- Admins get two server-set player attributes (clients can't forge attributes):
--   IsAdmin         shows the 🛠 ADMIN panel (AdminPanel.client.lua)
--   AdminUnlockAll  every lock (worlds, event rating gates, gadgets) is bypassed.
-- Unlock-all is a *bypass*, not a change to the saved profile, so turning it off
-- restores normal progression exactly.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local adminRemote = Instance.new("RemoteEvent")
adminRemote.Name = "AdminCommand"
adminRemote.Parent = remotes

local MAX_COIN_GRANT = 100000
-- what one press of a progress button does; the client can't ask for another amount
local TEST_MINUTES, TEST_RANKS = 10, 5

local function test(player: Player, what: string, amount: number)
	local bus = ServerStorage:FindFirstChild("AdminTestBus") :: BindableEvent?
	if bus then
		bus:Fire(player, what, amount)
	end
end

local function isAdmin(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	for _, id in Config.adminUserIds do
		if id == player.UserId then
			return true
		end
	end
	return false
end

local function onJoin(player: Player)
	if isAdmin(player) then
		player:SetAttribute("IsAdmin", true)
		-- Studio opens everything; live, the creator starts like any player (toggle in the panel)
		player:SetAttribute("AdminUnlockAll", RunService:IsStudio())
	end
end
Players.PlayerAdded:Connect(onJoin)
for _, player in Players:GetPlayers() do
	onJoin(player)
end

adminRemote.OnServerEvent:Connect(function(player: Player, action: any, value: any)
	-- re-check on every command: never trust the client's say-so
	if not isAdmin(player) or typeof(action) ~= "string" then
		return
	end
	if action == "setUnlockAll" and typeof(value) == "boolean" then
		player:SetAttribute("AdminUnlockAll", value)
	elseif action == "giveCoins" and typeof(value) == "number" then
		local bus = ServerStorage:FindFirstChild("AdminCoinsBus") :: BindableEvent?
		if bus then
			bus:Fire(player, math.clamp(math.floor(value), 1, MAX_COIN_GRANT))
		end
	elseif action == "playMinutes" then
		test(player, "minutes", TEST_MINUTES)
	elseif action == "addRanks" then
		test(player, "ranks", TEST_RANKS)
	elseif action == "nextDay" and RunService:IsStudio() then -- Jobs.today reads it, in Studio only
		workspace:SetAttribute("TestDayOffset", ((workspace:GetAttribute("TestDayOffset") :: number?) or 0) + 1)
		test(player, "newDay", 1)
	elseif action == "markSkipped" then
		-- skipped ahead this run: DataService won't post a leaderboard time for it
		player:SetAttribute("RunTainted", true)
	end
end)
