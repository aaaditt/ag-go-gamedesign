--!strict
-- What you see while racing: clock and course bar (top), place and standings (left) and
-- the 3-2-1-GO. Callouts are handed to the Director. Redrawn ten times a second, not every frame.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Director = require(Shared:WaitForChild("Director"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local METRES = 0.28 -- per stud
local FINAL_STRETCH = 0.8 -- share of the course
local STEP = 0.1 -- seconds between redraws

local racing = false
local launchedAt = 0
local challenge: { [string]: any }? = nil

local gui = K.screen("RaceHUD", 1)

-- ============ top: clock and course bar ============
local top = K.frame(gui, UDim2.fromOffset(500, 40), UDim2.new(0.5, 0, 0, -49), K.INK, 12) -- up beside Roblox's own buttons, clear of the loops ahead
top.AnchorPoint = Vector2.new(0.5, 0)
top.BackgroundTransparency = 0.3
HudKit.fit(top, 344) -- LEAVE and the settings gear sit in the corner
local topGlide = HudKit.glide(top, UDim2.fromOffset(0, -190)) -- past Roblox's top bar too
K.new("UIStroke", { Color = K.BRASS, Thickness = 2, Transparency = 0.6 }, top)
local leftLabel = K.text(top, "", 18, { Position = UDim2.new(1, -98, 0, 0), Size = UDim2.new(0, 86, 1, 0), TextColor3 = K.SAND, FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Right })
local clockLabel = K.text(top, "", 30, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 50, 0.5, 0), Size = UDim2.fromOffset(88, 38), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local clockScale = HudKit.scaler(clockLabel)

local bar = K.frame(top, UDim2.new(1, -228, 0, 8), UDim2.new(0, 104, 0, 16), K.INK3, 4)
local stretch = K.frame(bar, UDim2.fromScale(1 - FINAL_STRETCH, 1), UDim2.fromScale(FINAL_STRETCH, 0), K.BRASS, 4)
stretch.BackgroundTransparency = 0.55
local barFill = K.frame(bar, UDim2.fromScale(0, 1), UDim2.new(), K.TEAL, 4)
HudKit.icon(top, "flag", UDim2.fromOffset(20, 20), UDim2.new(1, -110, 0, 18), K.CREAM, K.INK)
local function makeDot(size: number, color: Color3, z: number): Frame
	local dot = K.frame(bar, UDim2.fromOffset(size, size), UDim2.fromScale(0, 0.5), color, size)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.ZIndex = z
	return dot
end
local myDot = makeDot(20, K.CORAL, 5)
K.new("UIStroke", { Color = K.CREAM, Thickness = 3 }, myDot)
local rivalDots: { Frame } = {} -- made as needed, then reused

-- ============ left: place and standings ============
local ROWS, ROW_H = 5, 28
local left = K.frame(gui, UDim2.fromOffset(232, 88 + ROWS * ROW_H), UDim2.new())
HudKit.fit(left, 585) -- on a phone it must also stay left of the course bar
local leftGlide = HudKit.glide(left, UDim2.fromOffset(-300, 0))
Prompts.watch(function() -- on a phone, clear of the thumb buttons below
	local touch = Prompts.onTouch()
	left.AnchorPoint = Vector2.new(0, touch and 1 or 0.5)
	leftGlide.moveTo(touch and UDim2.new(0, 14, 0.57, 0) or UDim2.new(0, 18, 0.5, 0))
end)
local plate = K.frame(left, UDim2.fromOffset(232, 80), UDim2.new(), K.INK, 14)
plate.BackgroundTransparency = 0.12
local plateEdge = K.frame(plate, UDim2.new(0, 6, 1, -24), UDim2.fromOffset(9, 12), K.BRASS, 3)
local bigLabel = K.text(plate, "", 56, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 26, 0.5, -1), Size = UDim2.fromOffset(136, 70), FontFace = K.DISPLAY })
local bigScale = HudKit.scaler(bigLabel)
local smallLabel = K.text(plate, "", 20, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(74, 50), TextColor3 = K.SAND, FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = true })

type Row = { frame: Frame, rank: TextLabel, chip: Frame, name: TextLabel, gap: TextLabel }
local rows: { Row } = {}
for i = 1, ROWS do
	local f = K.frame(left, UDim2.fromOffset(232, ROW_H - 3), UDim2.fromOffset(0, 86 + (i - 1) * ROW_H), K.INK, 7)
	f.Visible = false
	local chip = K.frame(f, UDim2.fromOffset(6, 15), UDim2.new(0, 28, 0.5, 0), K.CREAM, 3)
	chip.AnchorPoint = Vector2.new(0, 0.5)
	rows[i] = {
		frame = f,
		chip = chip,
		rank = K.text(f, "", 17, { Size = UDim2.new(0, 28, 1, 0), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center }),
		name = K.text(f, "", 16, { Position = UDim2.fromOffset(41, 0), Size = UDim2.new(1, -108, 1, 0), FontFace = K.BODY_BOLD, TextTruncate = Enum.TextTruncate.AtEnd }),
		gap = K.text(f, "", 16, { Position = UDim2.new(1, -68, 0, 0), Size = UDim2.new(0, 60, 1, 0), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Right }),
	}
end
-- under the first row, when places are left out between it and the next one
local skipLine = K.frame(rows[1].frame, UDim2.new(1, -16, 0, 2), UDim2.new(0, 8, 1, 1), K.BRASS, 1)
skipLine.Visible = false
-- Five rows are too small to read on a phone: there, only three, larger
local shown = ROWS
local PHONE_ROWS, PHONE_ROW_H = 3, 46
Prompts.watch(function()
	local touch = Prompts.onTouch()
	shown = touch and PHONE_ROWS or ROWS
	local h, text = touch and PHONE_ROW_H or ROW_H, touch and 25 or 16
	for i, row in rows do
		row.frame.Size = UDim2.fromOffset(232, h - 3)
		row.frame.Position = UDim2.fromOffset(0, 86 + (i - 1) * h)
		row.name.TextSize, row.gap.TextSize, row.rank.TextSize = text, text, text + 1
		row.gap.Position, row.gap.Size = UDim2.new(1, touch and -82 or -68, 0, 0), UDim2.new(0, touch and 74 or 60, 1, 0)
		row.name.Size = UDim2.new(1, touch and -120 or -108, 1, 0)
		if i > shown then
			row.frame.Visible = false
		end
	end
end)

-- ============ callouts ============
-- the Director decides when each is seen, on its ribbon under the clock
local topFit = top:FindFirstChildOfClass("UIScale") :: UIScale
local function placeUnder()
	Director.under(math.max(math.ceil(-45 + top.Size.Y.Offset * topFit.Scale), 6))
end
topFit:GetPropertyChangedSignal("Scale"):Connect(placeUnder)
placeUnder()
local function callout(text: string, color: Color3, kind: string?, key: string?)
	if racing then
		Director.say({ kind = kind or "callout", key = key, text = text, color = color })
	end
end

-- ============ who is in this race ============
type Racer = { name: string, color: Color3, dist: number, hint: number?, nemesis: boolean? }
local bots: { Racer } = {} -- in the server's order
local heatId = 0
local mates: { [Player]: Racer } = {}
local me: Racer = { name = "You", color = K.CORAL, dist = 0 }
local order: { Racer } = {} -- everyone, first to last; refilled each redraw
local line: SplineUtil.Spline? = nil

local gridRemote = remotes:WaitForChild("BotGrid") :: RemoteEvent
gridRemote.OnClientEvent:Connect(function(id: number, _courseId: string, looks: { { name: string, color: Color3, nemesis: boolean? } })
	heatId = id
	table.clear(bots)
	for i, look in looks do
		bots[i] = { name = look.name, color = look.color, dist = 0, nemesis = look.nemesis }
	end
end)
local stateRemote = remotes:WaitForChild("BotState") :: UnreliableRemoteEvent
stateRemote.OnClientEvent:Connect(function(id: number, _stamp: number, dists: { number })
	if id == heatId then
		for i, bot in bots do
			bot.dist = dists[i] or bot.dist
		end
	end
end)

-- how far along the line a player's rig is; false when it can't be seen
local function track(racer: Racer, who: Player): boolean
	local kart = workspace:FindFirstChild(who.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	local l = line
	if not (l and chassis and chassis:IsA("BasePart")) then
		return false
	end
	local d, hint = l:NearestDist(chassis.Position, racer.hint)
	if (l.samples[hint] - chassis.Position).Magnitude > 150 then
		d, hint = l:NearestDist(chassis.Position) -- respawned far away: search all of it
	end
	racer.dist, racer.hint = d, hint
	return true
end

local function furtherFirst(a: Racer, b: Racer): boolean
	return a.dist > b.dist
end

-- ============ drawing ============
local shownPlace: number? = nil
local leadAt: number? = nil -- since when we have been first
local ledSaid = false
local hotUntil = 0 -- a place just won or lost stays lit until then
local stretched = false
local gatesPassed, gateRun = 0, 0

local function isRace(): boolean
	local mode = challenge and challenge.mode or "GrandRace"
	return mode == "GrandRace" or mode == "Duel" or mode == "Showdown"
end

local function drawPlace(place: number, total: number, now: number)
	if place ~= shownPlace then
		local before = shownPlace
		shownPlace = place
		if before and now - launchedAt > 1.5 then -- the grid shuffles at first
			local gained = place < before
			hotUntil = now + 0.9
			bigLabel.Text = HudKit.place(place) .. (gained and "!" or "")
			bigLabel.TextColor3 = gained and K.GOOD or K.BAD
			HudKit.punch(bigScale, gained and 1.45 or 0.75, 0.35)
			if before == 1 and ledSaid then
				Director.cancel("lead")
			end
			ledSaid = false
		end
	end
	if place ~= 1 or not leadAt then
		leadAt = place == 1 and now or nil
	elseif not ledSaid and now - leadAt > 1.2 and now - launchedAt > 3 then -- held, not just touched
		ledSaid = true
		callout("You're in the lead!", K.BRASS, "lead", "lead")
	end
	if now >= hotUntil then
		bigLabel.Text = HudKit.place(place)
		bigLabel.TextColor3 = place == 1 and K.BRASS or K.CREAM
	end
	plateEdge.BackgroundColor3 = place == 1 and K.BRASS or place <= 3 and K.TEAL or K.INK3
	smallLabel.Text = ("of %d"):format(total)
end

local function drawStandings(place: number)
	-- the leader always has the top row; the rest of the rows stay around you
	local others = shown - 1
	local from = math.clamp(place - others // 2, 2, math.max(#order - others + 1, 2))
	skipLine.Visible = from > 2
	for i, row in rows do
		local rank = i == 1 and 1 or from + i - 2
		local racer = i <= shown and order[rank] or nil
		row.frame.Visible = racer ~= nil and #order > 1
		if not racer then
			continue
		end
		local mine = racer == me
		row.frame.BackgroundColor3 = mine and K.TEAL or K.INK
		row.frame.BackgroundTransparency = mine and 0.05 or 0.15
		row.rank.Text = tostring(rank)
		row.rank.TextColor3 = rank == 1 and K.BRASS or K.CREAM
		row.chip.BackgroundColor3 = racer.color
		row.name.Text = racer.name
		row.name.TextColor3 = racer.nemesis and K.CORAL or K.CREAM
		if mine then
			row.gap.Text = ""
		else -- how far ahead (+) or behind (-) of you
			local gap = math.floor(math.abs(racer.dist - me.dist) * METRES + 0.5)
			row.gap.Text = ("%s%d m"):format(rank < place and "+" or "-", gap)
			row.gap.TextColor3 = rank < place and K.BRASS or K.SAND
		end
	end
end

local function drawBar(total: number)
	local f = math.clamp(me.dist / total, 0, 1)
	barFill.Size = UDim2.fromScale(f, 1)
	myDot.Position = UDim2.fromScale(f, 0.5)
	leftLabel.Text = ("%d m"):format(math.floor((total - me.dist) * METRES))
	local n = 0
	for _, racer in order do
		if racer ~= me then
			n += 1
			local dot = rivalDots[n]
			if not dot then
				dot = makeDot(12, K.CREAM, 3)
				K.new("UIStroke", { Color = K.INK, Thickness = 2 }, dot)
				rivalDots[n] = dot
			end
			dot.Visible = true
			dot.BackgroundColor3 = racer.color
			dot.Size = UDim2.fromOffset(racer.nemesis and 16 or 12, racer.nemesis and 16 or 12)
			dot.ZIndex = racer.nemesis and 4 or 3
			dot.Position = UDim2.fromScale(math.clamp(racer.dist / total, 0, 1), 0.5)
		end
	end
	for i = n + 1, #rivalDots do
		rivalDots[i].Visible = false
	end
	if f >= FINAL_STRETCH and not stretched then
		stretched = true
		stretch.BackgroundTransparency = 0
		barFill.BackgroundColor3 = K.CORAL
		Bus.fire("finalStretch")
		Director.say({ kind = "final", text = "FINAL STRETCH", color = K.BRASS, flags = true })
	end
end

local function redraw()
	local l = line
	if not l then
		line = RaceLine.fromTrack(Course.of(player)) -- was still arriving
		return
	end
	track(me, player)
	table.clear(order)
	for _, bot in bots do
		table.insert(order, bot)
	end
	if player:GetAttribute("InGroupRace") then
		for _, other in Players:GetPlayers() do
			if other ~= player and other:GetAttribute("HeatId") == player:GetAttribute("HeatId") then
				local mate = mates[other]
				if not mate then
					mate = { name = other.DisplayName, color = K.CREAM, dist = 0 }
					mates[other] = mate
				end
				if track(mate, other) then
					table.insert(order, mate)
				end
			end
		end
	end
	table.sort(order, furtherFirst)

	if isRace() then
		-- the server's word on your place wins over what this screen can see
		local place = (player:GetAttribute("RacePosition") :: number?) or 1
		local total = (player:GetAttribute("RacersTotal") :: number?) or #order + 1
		table.insert(order, math.clamp(place, 1, #order + 1), me)
		drawPlace(place, math.max(total, place), os.clock())
		drawStandings(math.clamp(place, 1, #order))
	elseif challenge and challenge.mode == "CogRush" then
		local have, want = (player:GetAttribute("CogCount") :: number?) or 0, challenge.cogTarget or 20
		local text = ("%d/%d"):format(have, want)
		if bigLabel.Text ~= text then
			bigLabel.Text = text
			bigLabel.TextColor3 = have >= want and K.GOOD or K.BRASS
			HudKit.punch(bigScale, 1.15)
			if have == want then
				callout("Enough cogs! Extra ones earn stars", K.GOOD)
			end
		end
	end
	drawBar(l.total)
end

local function hideHud()
	racing = false
	topGlide.show(false)
	leftGlide.show(false)
end

-- the plate says what matters in this event; false when there is nothing to say
local function setUpPlate(): boolean
	local mode = challenge and challenge.mode or "GrandRace"
	bigLabel.Text, smallLabel.Text = "", ""
	bigLabel.TextColor3 = K.CREAM
	bigLabel.TextSize = isRace() and 56 or 42
	plateEdge.BackgroundColor3 = K.BRASS
	for _, row in rows do
		row.frame.Visible = false
	end
	if mode == "CogRush" then
		smallLabel.Text = "cogs"
	elseif mode == "GateRun" then
		bigLabel.Text = ("0/%d"):format(challenge and challenge.gates or 0)
		smallLabel.Text = "gates"
	elseif mode == "BeatClock" then
		local best = K.json(player:GetAttribute("BestTimesJson"))[challenge and challenge.id or ""]
		if type(best) ~= "number" then
			return false
		end
		bigLabel.Text = ("%.1f"):format(best)
		smallLabel.Text = "your best"
	end
	return true
end

-- ============ 3-2-1-GO ============
-- in the sky, above where the road is drawn; the clock only comes down once it has gone
local countHolder = K.frame(gui, UDim2.fromOffset(420, 150), UDim2.new())
countHolder.AnchorPoint = Vector2.new(0.5, 0.5)
K.fit(countHolder)
local function placeCount()
	local cam = workspace.CurrentCamera
	local sky = cam.ViewportSize.Y * HudKit.ROAD_TOP - GuiService:GetGuiInset().Y
	countHolder.Position = UDim2.new(0.5, 0, 0, math.max(sky / 2, 40))
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeCount)
placeCount()
local ring = K.frame(countHolder, UDim2.fromOffset(120, 120), UDim2.fromScale(0.5, 0.5))
ring.AnchorPoint = Vector2.new(0.5, 0.5)
K.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, ring)
local ringStroke = K.new("UIStroke", { Thickness = 10, Transparency = 1, Color = K.BRASS }, ring) :: UIStroke
local countLabel = K.text(countHolder, "", 100, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1 })
local countStroke = K.new("UIStroke", { Color = K.INK, Thickness = 6, Transparency = 1 }, countLabel) :: UIStroke
local countScale = HudKit.scaler(countLabel)
local countToken = 0
local function slam(text: string, color: Color3, hold: number, finish: boolean?)
	if finish then -- in the open sky left of the gate, and half as big again
		countHolder.Position = UDim2.fromScale(0.25, 0.3)
	else
		placeCount()
	end
	Director.hold(hold + HudKit.T.leave)
	countToken += 1
	local mine = countToken
	countLabel.Text = text
	countLabel.TextColor3 = color
	countLabel.TextTransparency, countStroke.Transparency = 0, 0
	HudKit.punch(countScale, 2.1, 0.24, finish and 1.9 or 1.3)
	ringStroke.Color, ringStroke.Transparency = color, 0.1
	ring.Size = UDim2.fromOffset(120, 120)
	TweenService:Create(ring, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(300, 300) }):Play()
	K.tween(ringStroke, 0.5, { Transparency = 1 })
	task.wait(hold)
	if countToken == mine then
		K.tween(countLabel, HudKit.T.leave, { TextTransparency = 1 })
		K.tween(countStroke, HudKit.T.leave, { Transparency = 1 })
	end
end
local countLeft, lastTick, lastGo = 3, 0, 0
Bus.on("countTick", function()
	local now = os.clock()
	if now - lastTick > 1.6 then
		countLeft = 3
	end
	lastTick = now
	local n = countLeft
	countLeft = math.max(countLeft - 1, 1)
	slam(tostring(n), n == 1 and K.CORAL or K.BRASS, 0.7)
end)
Bus.on("countGo", function()
	lastGo = os.clock()
	slam("GO!", K.GOOD, 0.45)
end)

-- ============ events ============
Bus.on("challenge", function(def)
	challenge = def
end)
Bus.on("launch", function()
	racing = true
	launchedAt = os.clock()
	line = RaceLine.fromTrack(Course.of(player))
	me.dist, me.hint = 0, nil
	table.clear(mates)
	shownPlace, hotUntil, stretched, gatesPassed, gateRun = nil, 0, false, 0, 0
	leadAt, ledSaid = nil, false
	stretch.BackgroundTransparency = 0.55
	barFill.BackgroundColor3 = K.TEAL
	local plateWanted = setUpPlate()
	redraw()
	-- GO! has the screen first, then the instruments arrive one after the other
	local mine = launchedAt
	task.delay(0.5, function()
		if racing and launchedAt == mine then
			topGlide.show(true)
			task.wait(0.12)
			leftGlide.show(racing and launchedAt == mine and plateWanted)
		end
	end)
	if os.clock() - lastGo > 10 then -- racing alone, nobody counted down
		slam("GO!", K.GOOD, 0.3)
	end
end)
Bus.on("reset", hideHud)
local SETTLE_WAIT = 0.4
local settled: number? = nil -- the place we were paid for
;(remotes:WaitForChild("RewardFx") :: RemoteEvent).OnClientEvent:Connect(function(data: any)
	if type(data) == "table" and data.finish then
		settled = tonumber(data.place)
	end
end)
Bus.on("launch", function()
	settled = nil
end)
Bus.on("finished", function(seconds: number, place: number?, good: boolean?, success: boolean?)
	hideHud()
	-- the place, as big as it gets, while the rig is still rolling
	if success then
		if isRace() then -- the server settles a close one: a moment's wait beats the wrong place
			local since = os.clock()
			while not settled and os.clock() - since < SETTLE_WAIT do
				task.wait()
			end
			if settled then
				place = settled
				good = settled == 1 or settled <= 3 and (challenge and challenge.mode or "GrandRace") == "GrandRace"
			end
		end
		local won = place == 1
		local text = isRace() and place and HudKit.place(place):upper() .. (place <= 3 and "!" or "") or ("%.2f s"):format(seconds or 0)
		slam(text, (won or not isRace()) and K.BRASS or good and K.GOOD or K.CREAM, 1.35, true)
	end
end)

local lastWhole = 0
Bus.on("raceClock", function(seconds: number, countingDown: boolean)
	clockLabel.Text = ("%.1f"):format(seconds)
	local low = countingDown and seconds < 5
	clockLabel.TextColor3 = low and K.BAD or K.CREAM
	local whole = math.floor(seconds)
	if low and whole ~= lastWhole then
		HudKit.punch(clockScale, 1.35)
	end
	lastWhole = whole
end)

Bus.on("foundGadget", function(g: { name: string, color: Color3 })
	callout(g.name .. "!", g.color:Lerp(K.CREAM, 0.25), "callout", "found")
end)
Bus.on("overtook", function(name: string?)
	callout(name and ("Past %s!"):format(name) or "Overtake!", K.GOOD, "place", "place")
end)
Bus.on("overtaken", function(name: string?)
	callout(("%s got past you"):format(name or "A rival"), K.SAND, "place", "place")
end)
local function showGates()
	bigLabel.Text = ("%d/%d"):format(gatesPassed, challenge and challenge.gates or 0)
	HudKit.punch(bigScale, 1.2)
end
Bus.on("gatePassed", function()
	gatesPassed += 1
	gateRun += 1
	showGates()
	if gateRun >= 3 then -- the plate already counts single gates
		callout(("%d gates in a row!"):format(gateRun), K.BRASS, nil, "gate")
	end
end)
Bus.on("gateMissed", function()
	gateRun = 0
	callout(("Missed gate: %d seconds lost"):format(challenge and challenge.gatePenalty or 4), K.BAD, nil, "gate")
end)

local since = 0
RunService.Heartbeat:Connect(function(dt)
	since += dt
	if racing and since >= STEP then
		since = 0
		redraw()
	end
end)
