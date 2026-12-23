--!strict
-- Keeps the yard's boards true: this week's course on the marquee, the top builders on
-- this server, today's jobs. Also the lever that rings the tower bell.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Jobs = require(Shared:WaitForChild("Jobs"))
local Tracks = require(Shared:WaitForChild("Tracks"))

local lobby = workspace:WaitForChild("Lobby")

-- a hand-designed lobby may lack any of these
local function write(board: string, label: string, words: string)
	local panel = lobby:FindFirstChild(board)
	local face = panel and panel:FindFirstChild("Face")
	local text = face and face:FindFirstChild(label)
	if text and text:IsA("TextLabel") and text.Text ~= words then
		text.Text = words
	end
end

-- ============ this week's course ============
local function drawWeek()
	local id, ends = workspace:GetAttribute("WeeklyCourse"), workspace:GetAttribute("WeeklyEnds")
	local def = type(id) == "string" and Tracks.byId[id]
	if not def then
		return -- the marquee keeps its opening words
	end
	local left = type(ends) == "number" and math.max(ends - os.time(), 0) or 0
	local days, hours = math.floor(left / 86400), math.ceil(left % 86400 / 3600)
	local when = days > 0 and ("%d d %d h left"):format(days, hours) or ("%d h left"):format(hours)
	write("Marquee", "Words", "THIS WEEK: " .. def.name:upper())
	write("Marquee", "Under", "Double coins  ·  " .. when)
end

-- ============ today's jobs ============
local shownDay = -1
local function drawJobs()
	local today = Jobs.today()
	if today ~= shownDay then
		shownDay = today
		for i, job in Jobs.forDay(today) do
			write("JobsBoard", "Row" .. i, ("%s  +%d"):format(job.text, job.coins))
		end
	end
end

-- ============ top builders ============
local ROWS = 5
local function starsOf(player: Player): number
	return (player:GetAttribute("TotalStars") :: number?) or 0
end
local function drawTop()
	local all = Players:GetPlayers()
	table.sort(all, function(a, b)
		if starsOf(a) ~= starsOf(b) then
			return starsOf(a) > starsOf(b)
		end
		return a.UserId < b.UserId
	end)
	for i = 1, ROWS do
		local player = all[i]
		write("TopBoard", "Row" .. i, player and ("%d.  %s   ★ %d"):format(i, player.DisplayName, starsOf(player)) or "")
	end
end

local waiting = false
local function drawTopSoon() -- many changes at once draw once
	if not waiting then
		waiting = true
		task.delay(0.5, function()
			waiting = false
			drawTop()
		end)
	end
end
local function watch(player: Player)
	player:GetAttributeChangedSignal("TotalStars"):Connect(drawTopSoon)
	drawTopSoon()
end
Players.PlayerAdded:Connect(watch)
Players.PlayerRemoving:Connect(drawTopSoon)
for _, player in Players:GetPlayers() do
	watch(player)
end

-- ============ the bell ============
-- Each ring adds one to the bell's Rung attribute; LobbyLife swings it and plays the note.
local RING_GAP = 2
local lever, bell = lobby:FindFirstChild("BellLever"), lobby:FindFirstChild("Bell")
if lever and bell then
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ring the bell"
	prompt.ObjectText = "Clock tower"
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = lever
	local last = -math.huge
	prompt.Triggered:Connect(function()
		local now = os.clock()
		if now - last >= RING_GAP then -- one gap for everybody, or it never stops
			last = now
			bell:SetAttribute("Rung", ((bell:GetAttribute("Rung") :: number?) or 0) + 1)
		end
	end)
end

workspace:GetAttributeChangedSignal("WeeklyCourse"):Connect(drawWeek)
while true do
	drawWeek()
	drawJobs()
	task.wait(30)
end
