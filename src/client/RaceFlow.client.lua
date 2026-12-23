--!strict
-- Race loop: timer from launch, finish detection
-- derived from the FinishPad at runtime, results overlay with retry.
-- State machine: PreLaunch → Racing → Finished (signalled over ClientBus).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))
local Goals = require(Shared:WaitForChild("Goals"))
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local Course = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Course"))

local player = Players.LocalPlayer

-- ============ state ============
type RaceState = "PreLaunch" | "Racing" | "Finished"
local state: RaceState = "PreLaunch"
local raceStart = 0

-- event context
local challenge: { [string]: any }? = nil
local gatePenalty = 0
local PLACE_NAMES = { "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th" }

-- ============ race HUD ============
local gui = K.screen("RaceHUD", 1)
local top = K.frame(gui, UDim2.fromOffset(460, 74), UDim2.new(0.5, 0, 0, 10), K.INK, 14)
top.AnchorPoint = Vector2.new(0.5, 0)
top.BackgroundTransparency = 0.08
top.Visible = false
K.fit(top)
local timerLabel = K.text(top, "", 34, { Size = UDim2.new(1, 0, 0, 42), Position = UDim2.fromOffset(0, 4), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
-- course strip: how far down the hill you are
local strip = K.frame(top, UDim2.new(1, -40, 0, 8), UDim2.new(0, 20, 1, -20), K.INK2, 4)
local stripFill = K.frame(strip, UDim2.fromScale(0, 1), UDim2.new(), K.TEAL, 4)
local stripDot = K.frame(strip, UDim2.fromOffset(18, 18), UDim2.fromScale(0, 0.5), K.CORAL, 9)
stripDot.AnchorPoint = Vector2.new(0.5, 0.5)

local posLabel = K.text(gui, "", 64, { Position = UDim2.fromOffset(24, 56), Size = UDim2.fromOffset(240, 84), RichText = true, FontFace = K.DISPLAY, TextStrokeTransparency = 0.4, Visible = false })
K.fit(posLabel)
local cogLabel = K.text(gui, "", 40, { Position = UDim2.fromOffset(24, 60), Size = UDim2.fromOffset(320, 60), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextStrokeTransparency = 0.4, Visible = false })
K.fit(cogLabel)
local flashLabel = K.text(gui, "", 34, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.15), Size = UDim2.fromOffset(600, 46), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.35 })
K.fit(flashLabel)

local function flash(text: string, color: Color3)
	flashLabel.Text = text
	flashLabel.TextColor3 = color
	K.pop(flashLabel)
	task.delay(1.2, function()
		if flashLabel.Text == text then
			flashLabel.Text = ""
		end
	end)
end

-- ============ results card ============
local resultsGui = K.screen("Results", 15)
local results = K.frame(resultsGui, UDim2.fromOffset(540, 470), UDim2.new(1, -30, 0.5, 10), K.INK, 20)
results.AnchorPoint = Vector2.new(1, 0.5)
results.Visible = false
K.fit(results)
local band = K.frame(results, UDim2.new(1, 0, 0, 98), UDim2.new(), K.TEAL, 20)
local title = K.text(band, "", 46, { Size = UDim2.new(1, -40, 0, 58), Position = UDim2.fromOffset(20, 6), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local subtitle = K.text(band, "", 18, { Size = UDim2.new(1, -40, 0, 26), Position = UDim2.fromOffset(20, 63), TextXAlignment = Enum.TextXAlignment.Center })
local starRow = K.text(results, "", 52, { Size = UDim2.new(1, 0, 0, 58), Position = UDim2.fromOffset(0, 102), TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = K.BRASS })
local timeLabel = K.text(results, "", 24, { Size = UDim2.fromOffset(240, 32), Position = UDim2.fromOffset(24, 162), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local coinLabel = K.text(results, "", 24, { Size = UDim2.fromOffset(240, 32), Position = UDim2.fromOffset(276, 162), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = K.BRASS })
local newsLabel = K.text(results, "", 17, { Size = UDim2.new(1, -48, 0, 50), Position = UDim2.fromOffset(24, 198), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = K.GOOD, FontFace = K.BODY_BOLD })
-- how close the next part is
local partLabel = K.text(results, "", 17, { Size = UDim2.new(1, -48, 0, 24), Position = UDim2.fromOffset(24, 252), TextXAlignment = Enum.TextXAlignment.Center })
local partTrack = K.frame(results, UDim2.new(1, -96, 0, 10), UDim2.fromOffset(48, 280), K.INK2, 5)
local partFill = K.frame(partTrack, UDim2.fromScale(0, 1), UDim2.new(), K.BRASS, 5)

-- left: who came where, and the best times
local board = K.frame(resultsGui, UDim2.fromOffset(270, 470), UDim2.new(0, 24, 0.5, 10), K.INK, 16)
board.AnchorPoint = Vector2.new(0, 0.5)
board.BackgroundTransparency = 0.05
board.Visible = false
K.fit(board)
local boardRows = K.frame(board, UDim2.new(1, -28, 1, -20), UDim2.fromOffset(14, 10))
K.list(boardRows, 2)
local function boardRow(n: number, left: string, right: string, color: Color3, head: boolean?)
	local row = K.frame(boardRows, UDim2.new(1, 0, 0, head and 32 or 23), UDim2.new())
	row.LayoutOrder = n
	K.text(row, left, head and 20 or 16, { Size = UDim2.new(1, right ~= "" and -66 or 0, 1, 0), TextColor3 = color, FontFace = head and K.DISPLAY or K.BODY_BOLD, TextTruncate = Enum.TextTruncate.AtEnd })
	K.text(row, right, 16, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = color })
end
local boardToken = 0
local function hideResults()
	boardToken += 1
	results.Visible, board.Visible = false, false
end
local function showBoard(order: { string }?, id: string, best: number?)
	boardToken += 1
	local mine = boardToken
	K.clear(boardRows)
	if order and #order > 1 then
		boardRow(0, "FINISH ORDER", "", K.BRASS, true)
		for i, name in order do
			boardRow(i, ("%d  %s"):format(i, name), "", name == player.DisplayName and K.GOOD or K.CREAM)
		end
	end
	boardRow(20, "BEST TIMES", "", K.BRASS, true)
	boardRow(21, "You", best and ("%.2f s"):format(best) or "none yet", K.GOOD)
	board.Visible = results.Visible
	local ask = ReplicatedStorage.Remotes:FindFirstChild("GetLeaderboard")
	if ask and ask:IsA("RemoteFunction") then
		local ok, top = pcall(ask.InvokeServer, ask, id)
		if ok and type(top) == "table" and boardToken == mine then
			for i = 1, math.min(#top, 5) do
				boardRow(21 + i, ("%d  %s"):format(top[i].rank, top[i].name), ("%.2f s"):format(top[i].ms / 1000), K.CREAM)
			end
		end
	end
end

local nextDef: any = nil
local nextButton = K.button(results, "", UDim2.new(1, -48, 0, 58), UDim2.fromOffset(24, 310), K.CORAL, function()
	local def = nextDef
	hideResults()
	Bus.fire("forceReset")
	if def then
		Bus.fire("pickEvent", def)
		if def.trackId ~= Course.idOf(player) then
			local select = ReplicatedStorage.Remotes:FindFirstChild("SelectTrack")
			if select and select:IsA("RemoteEvent") then
				select:FireServer(def.trackId)
			end
		end
	end
end)
nextButton.TextSize = 25
local function drawNext()
	nextDef = challenge and Goals.nextEvent(player, challenge.id)
	nextButton.Visible = nextDef ~= nil
	if nextDef then
		local elsewhere = challenge and nextDef.trackId ~= challenge.trackId
		nextButton.Text = "NEXT: " .. (nextDef.name .. (elsewhere and ", " .. Tracks.byId[nextDef.trackId].name or "")):upper()
	end
	local part = Goals.nextPart(player)
	local coins = (player:GetAttribute("Coins") :: number?) or 0
	partTrack.Visible = part ~= nil
	partLabel.Text = ""
	if part then
		partFill.Size = UDim2.fromScale(math.clamp(coins / part.cost, 0, 1), 1)
		partLabel.Text = coins >= part.cost and ("You can afford the %s!"):format(part.name) or ("%s coins to the %s"):format(K.comma(part.cost - coins), part.name)
	end
end

local function resultButton(text: string, x: number, onClick: () -> ())
	K.button(results, text, UDim2.fromOffset(156, 50), UDim2.fromOffset(x, 390), K.INK3, onClick).TextSize = 20
end
resultButton("RACE AGAIN", 24, function()
	hideResults()
	Bus.fire("forceReset")
end)
resultButton("WORKSHOP", 192, function()
	hideResults()
	Bus.fire("forceReset")
	Bus.fire("openGarage")
end)
resultButton("COURSES", 360, function()
	hideResults()
	Bus.fire("forceReset")
	Bus.fire("openMap")
end)

-- paper confetti over the rig for a good result
local function confetti()
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if not chassis then
		return
	end
	local at = K.new("Attachment", { Position = Vector3.new(0, 11, 0) }, chassis)
	for _, color in { K.CORAL, K.BRASS, K.TEAL, K.CREAM } do
		local e = K.new("ParticleEmitter", {
			Texture = "rbxasset://textures/ui/LuaApp/graphic/gr-white-tile.png",
			Color = ColorSequence.new(color),
			Size = NumberSequence.new(0.45),
			Lifetime = NumberRange.new(2.2, 3.6),
			Speed = NumberRange.new(12, 26),
			SpreadAngle = Vector2.new(75, 75),
			Acceleration = Vector3.new(0, -14, 0),
			Drag = 1.5,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-260, 260),
			LightInfluence = 0,
			Enabled = false,
		}, at) :: ParticleEmitter
		e:Emit(35)
	end
	task.delay(4.5, function()
		at:Destroy()
	end)
end

-- ============ finish volume (derived from FinishPad at runtime) ============
local finishCFrame: CFrame? = nil
local finishHalfSize: Vector3? = nil

local function computeFinishVolume()
	finishCFrame = nil
	finishHalfSize = nil
	task.spawn(function()
		local id = Course.idOf(player)
		local track = Course.waitFor(id, 60)
		if not track or Course.idOf(player) ~= id then
			return
		end
		local pad = track:WaitForChild("FinishPad", 60) :: BasePart?
		if not pad then
			warn("[RaceFlow] No FinishPad found — finish detection disabled")
			return
		end
		-- detection box: pad footprint, raised to catch airborne crossings
		finishCFrame = pad.CFrame * CFrame.new(0, 12, 0)
		finishHalfSize = Vector3.new(pad.Size.X / 2, 14, pad.Size.Z / 2)
	end)
end
computeFinishVolume()
player:GetAttributeChangedSignal("CourseId"):Connect(computeFinishVolume)

local function inFinishVolume(pos: Vector3): boolean
	if not finishCFrame or not finishHalfSize then
		return false
	end
	local localPos = finishCFrame:PointToObjectSpace(pos)
	local h = finishHalfSize :: Vector3
	return math.abs(localPos.X) <= h.X and math.abs(localPos.Y) <= h.Y and math.abs(localPos.Z) <= h.Z
end

-- ============ course progress ============
local line: SplineUtil.Spline? = nil
local lineHint = 1
local function buildLine()
	line = RaceLine.fromTrack(Course.of(player))
	lineHint = 1
end

-- ============ state transitions ============
Bus.on("challenge", function(def)
	challenge = def
end)

Bus.on("gateMissed", function()
	local penalty = challenge and challenge.gatePenalty or 4
	gatePenalty += penalty
	flash(("Missed gate: %d seconds lost"):format(penalty), K.BAD)
end)
Bus.on("gatePassed", function()
	flash("Clean gate", K.GOOD)
end)
Bus.on("chargeGained", function()
	flash("Gadget refilled", K.TEAL:Lerp(K.CREAM, 0.4))
end)

local function hideHud()
	top.Visible = false
	posLabel.Visible = false
	cogLabel.Visible = false
end

Bus.on("launch", function()
	state = "Racing"
	raceStart = os.clock()
	gatePenalty = 0
	buildLine()
	top.Visible = true
	hideResults()
	timerLabel.TextColor3 = K.CREAM
	local mode = challenge and challenge.mode or "GrandRace"
	posLabel.Visible = mode == "GrandRace" or mode == "Duel" or mode == "Showdown"
	cogLabel.Visible = mode == "CogRush"
end)

Bus.on("reset", function()
	state = "PreLaunch"
	hideResults()
	gatePenalty = 0
	hideHud()
end)

local function finishRace(success: boolean, failReason: string?)
	state = "Finished"
	local t = os.clock() - raceStart
	local mode = challenge and challenge.mode or "GrandRace"
	local place = player:GetAttribute("RacePosition") :: number?
	local head, sub, good = "Down in one piece", challenge and challenge.name or "", success
	if not success then
		head, sub = failReason or "Not this time", "Tune the rig and take another run."
	elseif place and (mode == "GrandRace" or mode == "Duel" or mode == "Showdown") then
		if place == 1 then
			head = mode == "GrandRace" and "First place!" or "You beat them!"
		else
			head = mode == "GrandRace" and (PLACE_NAMES[place] or tostring(place)) .. " place" or "Beaten to the line"
			good = mode == "GrandRace" and place <= 3
		end
	end
	title.Text = head
	subtitle.Text = sub
	drawNext()
	if good then
		confetti()
	end
	band.BackgroundColor3 = good and K.TEAL or K.INK3
	starRow.Text = K.stars(0, 3)
	timeLabel.Text = ("Time  %.2f s"):format(t)
	coinLabel.Text = ""
	newsLabel.Text = ""
	results.Visible = true
	K.pop(results)
	hideHud()
	local report = ReplicatedStorage.Remotes:FindFirstChild("ReportFinish")
	if report and report:IsA("RemoteEvent") then
		report:FireServer(success) -- the server times the run itself
	end
	Bus.fire("finished", t, place, good)
end

-- the server decides stars, coins and unlocks; fill them in when it answers
task.spawn(function()
	local rewardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RewardFx", 30) :: RemoteEvent?
	if not rewardRemote then
		return
	end
	rewardRemote.OnClientEvent:Connect(function(data)
		if not data.finish then
			Bus.fire("toast", data.daily and ("Day %d in a row: +%d coins"):format(data.daily, data.coins) or ("+%d coins"):format(data.coins or 0))
			return
		end
		coinLabel.Text = ("+%s coins%s"):format(K.comma(data.coins or 0), data.friend and " (friend bonus)" or "")
		drawNext()
		task.spawn(showBoard, data.order, data.id, data.best)
		timeLabel.Text = ("Time  %.2f s"):format(data.time)
		for i = 1, data.stars or 0 do
			task.wait(0.25)
			starRow.Text = K.stars(i, 3)
			Bus.fire("star")
		end
		local news = {}
		if (data.missed or 0) > 0 then
			table.insert(news, ("Missed gates: %d."):format(data.missed))
			if not data.success then
				title.Text = "Too many missed gates"
			end
		end
		if data.paint then
			table.insert(news, ("%s hands over their paint: %s."):format(Rivals.byId[data.paint].name, Rivals.byId[data.paint].paintName))
		end
		if data.gadget then
			table.insert(news, ("New gadget: %s."):format(Gadgets.byId[data.gadget].name))
		end
		if data.world then
			table.insert(news, ("%s is open!"):format(Tracks.WORLDS[data.world].name))
		end
		for _, line in data.jobs or {} do
			table.insert(news, line)
		end
		newsLabel.Text = table.concat(news, " ")
	end)
end)

-- ============ loop ============
RunService.Heartbeat:Connect(function()
	if state ~= "Racing" then
		return
	end
	local elapsed = os.clock() - raceStart
	local mode = challenge and challenge.mode or "GrandRace"

	-- timer: count down in timed modes, up otherwise
	if mode == "BeatClock" or mode == "GateRun" then
		local remaining = (challenge and challenge.timeLimit or 60) - elapsed - gatePenalty
		timerLabel.Text = ("%.1f"):format(math.max(remaining, 0))
		timerLabel.TextColor3 = remaining < 5 and K.BAD or K.CREAM
		if remaining <= 0 then
			finishRace(false, "Out of time")
			return
		end
	else
		timerLabel.Text = ("%.1f"):format(elapsed)
	end

	if mode == "CogRush" then
		cogLabel.Text = ("Cogs %d / %d"):format((player:GetAttribute("CogCount") :: number?) or 0, challenge and challenge.cogTarget or 20)
	end
	local place = player:GetAttribute("RacePosition") :: number?
	local total = player:GetAttribute("RacersTotal") :: number?
	if place and total and posLabel.Visible then
		posLabel.Text = ('%s<font size="30"> / %d</font>'):format(PLACE_NAMES[place] or tostring(place), total)
		posLabel.TextColor3 = place == 1 and K.BRASS or K.CREAM
	end

	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if line and chassis and chassis:IsA("BasePart") then
		local d, h = line:NearestDist(chassis.Position, lineHint)
		lineHint = h
		local f = math.clamp(d / line.total, 0, 1)
		stripFill.Size = UDim2.fromScale(f, 1)
		stripDot.Position = UDim2.fromScale(f, 0.5)
	end
	if chassis and chassis:IsA("BasePart") and inFinishVolume(chassis.Position) then
		if mode == "CogRush" then
			local count = (player:GetAttribute("CogCount") :: number?) or 0
			local target = challenge and challenge.cogTarget or 20
			finishRace(count >= target, count < target and "Not enough cogs" or nil)
		else
			finishRace(true)
		end
	end
end)
