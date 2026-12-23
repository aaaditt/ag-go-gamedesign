--!strict
-- The course of the week: the same one for everybody, worked out from the week's number,
-- so servers never have to agree on anything. DataService pays double coins on it. The
-- fastest finish there in any event goes on the week's board.
--
-- Board: ordered store "WeeklyTimes_v1", key "User_<UserId>" (deletion-request template
-- "User_{UserId}"). One entry per player for all weeks: the week is part of the number, so
-- a new week starts an empty board without leaving old stores behind.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Challenges = require(Shared:WaitForChild("Challenges"))
local Tracks = require(Shared:WaitForChild("Tracks"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local boardFn = Instance.new("RemoteFunction")
boardFn.Name = "GetWeeklyBoard"
boardFn.Parent = remotes

local DAY = 86400
local MONDAY = 4 -- day 0 was a Thursday; weeks turn over on Monday, 00:00 UTC

local function weekNow(): number
	return math.floor((os.time() / DAY - MONDAY) / 7)
end

-- every course once per round of twelve weeks, in a new order each round
local function orderOf(round: number): { string }
	local ids = {}
	for _, t in Tracks.list do
		table.insert(ids, t.id)
	end
	local rng = Random.new(round)
	for i = #ids, 2, -1 do
		local j = rng:NextInteger(1, i)
		ids[i], ids[j] = ids[j], ids[i]
	end
	return ids
end

local function courseOf(week: number): string
	local count = #Tracks.list
	return orderOf(week // count)[week % count + 1]
end

-- ============ the board ============
-- Later weeks and faster times both make the number smaller, so the smallest is always the
-- one to keep, whichever server writes last.
local SPAN = 10_000_000 -- ms; far longer than any race
local function floorOf(week: number): number
	return (100_000 - week) * SPAN
end

local store: OrderedDataStore? = nil
pcall(function()
	store = DataStoreService:GetOrderedDataStore("WeeklyTimes_v1")
end)

type Row = { rank: number, name: string, ms: number }
local mine: { [Player]: { week: number, ms: number } } = {} -- best this visit
local rows: { Row } = {}
local rowsWeek, rowsAt = -1, -math.huge
local reading = false
local names: { [number]: string } = {}

local function nameOf(userId: number): string
	local here = Players:GetPlayerByUserId(userId)
	if here then
		return here.Name
	end
	if not names[userId] then
		local ok, name = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		if not ok then
			return "???"
		end
		names[userId] = name
	end
	return names[userId]
end

local function refresh(week: number)
	if not store or reading or (rowsWeek == week and os.clock() - rowsAt < 60) then
		return
	end
	reading = true
	local out: { Row } = {}
	local ok, err = pcall(function()
		local from = floorOf(week)
		for rank, entry in (store :: any):GetSortedAsync(true, 10, from, from + SPAN - 1):GetCurrentPage() do
			local userId = tonumber(entry.key:match("^User_(%-?%d+)$"))
			table.insert(out, { rank = rank, name = userId and nameOf(userId) or "???", ms = entry.value - from })
		end
	end)
	if ok then
		rows = out
	elseif rowsWeek ~= week then
		rows = {} -- better empty than last week's
	end
	if not ok then
		warn("[WeeklyService] Could not read the board: " .. tostring(err))
	end
	rowsWeek, rowsAt = week, os.clock()
	reading = false
end

local lastAsk: { [Player]: number } = {}
boardFn.OnServerInvoke = function(player)
	local week = weekNow()
	local now = os.clock()
	if now - (lastAsk[player] or -9) >= 1 then
		lastAsk[player] = now
		refresh(week)
	end
	local best = mine[player]
	return {
		course = courseOf(week),
		ends = ((week + 1) * 7 + MONDAY) * DAY,
		rows = rowsWeek == week and rows or {},
		mine = best and best.week == week and best.ms or nil,
	}
end

local finishBus = ServerStorage:WaitForChild("AcceptedFinishBus") :: BindableEvent
finishBus.Event:Connect(function(player: Player, challengeId: string, seconds: number)
	local week = weekNow()
	local def = Challenges.byId[challengeId]
	if not def or def.trackId ~= courseOf(week) then
		return
	end
	local ms = math.clamp(math.floor(seconds * 1000), 1, SPAN - 1)
	local best = mine[player]
	if best and best.week == week and best.ms <= ms then
		return
	end
	mine[player] = { week = week, ms = ms }
	if not store then
		return
	end
	local value = floorOf(week) + ms
	for try = 1, 3 do
		local kept: number? = nil
		local ok, err = pcall(function()
			(store :: any):UpdateAsync("User_" .. player.UserId, function(old: number?)
				kept = old
				return (not old or value < old) and value or nil
			end)
		end)
		if ok then
			-- an earlier visit may have been faster
			if kept and kept < value and kept >= floorOf(week) and mine[player] and mine[player].week == week then
				mine[player].ms = math.min(mine[player].ms, kept - floorOf(week))
			end
			return
		end
		warn("[WeeklyService] Could not save a time: " .. tostring(err))
		task.wait(3 * try)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	mine[player], lastAsk[player] = nil, nil
end)

while true do
	local week = weekNow()
	workspace:SetAttribute("WeeklyEnds", ((week + 1) * 7 + MONDAY) * DAY)
	workspace:SetAttribute("WeeklyCourse", courseOf(week))
	task.wait(20)
end
