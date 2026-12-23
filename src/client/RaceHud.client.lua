--!strict
-- What you see while racing: clock and course bar (top), place and standings (left), short
-- callouts under the clock, and the 3-2-1-GO. Redrawn ten times a second, not every frame.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local METRES = 0.28 -- per stud
local FINAL_STRETCH = 0.85 -- share of the course
local STEP = 0.1 -- seconds between redraws

local racing = false
local launchedAt = 0
local challenge: { [string]: any }? = nil

local gui = K.screen("RaceHUD", 1)

-- ============ top: clock and course bar ============
local top = K.frame(gui, UDim2.fromOffset(560, 64), UDim2.new(0.5, 0, 0, 8), K.INK, 14)
top.AnchorPoint = Vector2.new(0.5, 0)
top.BackgroundTransparency = 0.12
top.Visible = false
HudKit.fit(top, 344) -- LEAVE and the settings gear sit in the corner
K.new("UIStroke", { Color = K.BRASS, Thickness = 2, Transparency = 0.35 }, top)
local eventLabel = K.text(top, "", 18, { Position = UDim2.fromOffset(20, 6), Size = UDim2.fromOffset(180, 34), TextColor3 = K.SAND, FontFace = K.BODY_BOLD, TextTruncate = Enum.TextTruncate.AtEnd })
local leftLabel = K.text(top, "", 18, { Position = UDim2.new(1, -200, 0, 6), Size = UDim2.fromOffset(180, 34), TextColor3 = K.SAND, FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Right })
local clockLabel = K.text(top, "", 34, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 23), Size = UDim2.fromOffset(150, 40), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local clockScale = HudKit.scaler(clockLabel)

local bar = K.frame(top, UDim2.new(1, -52, 0, 8), UDim2.new(0, 22, 0, 47), K.INK3, 4)
local stretch = K.frame(bar, UDim2.fromScale(1 - FINAL_STRETCH, 1), UDim2.fromScale(FINAL_STRETCH, 0), K.BRASS, 4)
stretch.BackgroundTransparency = 0.55
local barFill = K.frame(bar, UDim2.fromScale(0, 1), UDim2.new(), K.TEAL, 4)
HudKit.icon(top, "flag", UDim2.fromOffset(20, 20), UDim2.new(1, -16, 0, 49), K.CREAM, K.INK)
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
left.Visible = false
HudKit.fit(left, 585) -- on a phone it must also stay left of the course bar
Prompts.watch(function() -- on a phone, clear of the thumb buttons below
	local touch = Prompts.onTouch()
	left.AnchorPoint = Vector2.new(0, touch and 1 or 0.5)
	left.Position = touch and UDim2.new(0, 14, 0.57, 0) or UDim2.new(0, 18, 0.5, 0)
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

-- ============ callouts ============
-- One at a time on a ribbon tucked under the clock, above where the road is drawn.
local ribbonHolder = K.frame(gui, UDim2.fromOffset(620, 40), UDim2.new(0.5, 0, 0, 0))
ribbonHolder.AnchorPoint = Vector2.new(0.5, 0)
HudKit.fit(ribbonHolder, 40)
local function placeRibbon()
	ribbonHolder.Position = UDim2.new(0.5, 0, 0, 14 + top.AbsoluteSize.Y)
end
top:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeRibbon)
placeRibbon()
local ribbon = K.frame(ribbonHolder, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), K.INK)
ribbon.AnchorPoint = Vector2.new(0.5, 0.5)
ribbon.Visible = false
local ribbonScale = HudKit.scaler(ribbon)
K.new("UIGradient", { Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.28, 0.2),
	NumberSequenceKeypoint.new(0.72, 0.2),
	NumberSequenceKeypoint.new(1, 1),
}) }, ribbon)
local ribbonText = K.text(ribbon, "", 28, { Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.6 })
local ribbonFlags = {
	HudKit.icon(ribbon, "flag", UDim2.fromOffset(28, 28), UDim2.new(0.5, -128, 0.5, 0), K.CREAM, K.INK),
	HudKit.icon(ribbon, "flag", UDim2.fromOffset(28, 28), UDim2.new(0.5, 128, 0.5, 0), K.CREAM, K.INK),
}

type Callout = { text: string, color: Color3, final: boolean }
local queue: { Callout } = {}
local calling = false
local function callout(text: string, color: Color3, final: boolean?)
	if not racing then
		return
	end
	if final then
		table.clear(queue)
	elseif #queue >= 2 then
		table.remove(queue, queue[1].final and 2 or 1) -- old news, but never the final stretch
	end
	table.insert(queue, { text = text, color = color, final = final == true })
	if calling then
		return
	end
	calling = true
	while #queue > 0 do
		local item = table.remove(queue, 1) :: Callout
		ribbonText.Text = item.text
		ribbonText.TextColor3 = item.color
		for _, flag in ribbonFlags do
			flag.Visible = item.final
		end
		ribbon.Visible = true
		HudKit.punch(ribbonScale, item.final and 1.5 or 1.2)
		task.wait(item.final and 1.7 or 1)
	end
	ribbon.Visible = false
	calling = false
end
local function hush()
	table.clear(queue)
	ribbon.Visible = false
end

-- ============ who is in this race ============
type Racer = { name: string, color: Color3, dist: number, hint: number? }
local bots: { Racer } = {} -- in the server's order
local heatId = 0
local mates: { [Player]: Racer } = {}
local me: Racer = { name = "You", color = K.CORAL, dist = 0 }
local order: { Racer } = {} -- everyone, first to last; refilled each redraw
local line: SplineUtil.Spline? = nil

local gridRemote = remotes:WaitForChild("BotGrid") :: RemoteEvent
gridRemote.OnClientEvent:Connect(function(id: number, _courseId: string, looks: { { name: string, color: Color3 } })
	heatId = id
	table.clear(bots)
	for i, look in looks do
		bots[i] = { name = look.name, color = look.color, dist = 0 }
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
			if gained and place == 1 then
				task.spawn(callout, "You're in the lead!", K.BRASS)
			end
		end
	end
	if now >= hotUntil then
		bigLabel.Text = HudKit.place(place)
		bigLabel.TextColor3 = place == 1 and K.BRASS or K.CREAM
	end
	plateEdge.BackgroundColor3 = place == 1 and K.BRASS or place <= 3 and K.TEAL or K.INK3
	smallLabel.Text = ("of %d"):format(total)
end

local function drawStandings(place: number)
	local first = math.clamp(place - 2, 1, math.max(#order - ROWS + 1, 1))
	for i, row in rows do
		local rank = first + i - 1
		local racer = order[rank]
		row.frame.Visible = racer ~= nil and #order > 1
		if not racer then
			continue
		end
		local mine = racer == me
		row.frame.BackgroundColor3 = mine and K.TEAL or K.INK
		row.frame.BackgroundTransparency = mine and 0.1 or 0.35
		row.rank.Text = tostring(rank)
		row.chip.BackgroundColor3 = racer.color
		row.name.Text = racer.name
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
	leftLabel.Text = ("%d m to go"):format(math.floor((total - me.dist) * METRES))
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
		task.spawn(callout, "FINAL STRETCH", K.BRASS, true)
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
				task.spawn(callout, "Enough cogs! Extra ones earn stars", K.GOOD)
			end
		end
	end
	drawBar(l.total)
end

local function hideHud()
	racing = false
	top.Visible, left.Visible = false, false
	hush()
end

-- the plate says what matters in this event
local function setUpPlate()
	local mode = challenge and challenge.mode or "GrandRace"
	bigLabel.Text, smallLabel.Text = "", ""
	bigLabel.TextColor3 = K.CREAM
	bigLabel.TextSize = isRace() and 56 or 42
	plateEdge.BackgroundColor3 = K.BRASS
	for _, row in rows do
		row.frame.Visible = false
	end
	left.Visible = true
	if mode == "CogRush" then
		smallLabel.Text = "cogs"
	elseif mode == "GateRun" then
		bigLabel.Text = ("0/%d"):format(challenge and challenge.gates or 0)
		smallLabel.Text = "gates"
	elseif mode == "BeatClock" then
		local best = K.json(player:GetAttribute("BestTimesJson"))[challenge and challenge.id or ""]
		left.Visible = type(best) == "number"
		if left.Visible then
			bigLabel.Text = ("%.1f"):format(best :: any)
			smallLabel.Text = "your best"
		end
	end
end

-- ============ 3-2-1-GO ============
local countHolder = K.frame(gui, UDim2.fromOffset(420, 260), UDim2.fromScale(0.5, 0.36))
countHolder.AnchorPoint = Vector2.new(0.5, 0.5)
K.fit(countHolder)
local ring = K.frame(countHolder, UDim2.fromOffset(120, 120), UDim2.fromScale(0.5, 0.5))
ring.AnchorPoint = Vector2.new(0.5, 0.5)
K.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, ring)
local ringStroke = K.new("UIStroke", { Thickness = 10, Transparency = 1, Color = K.BRASS }, ring) :: UIStroke
local countLabel = K.text(countHolder, "", 190, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1 })
local countStroke = K.new("UIStroke", { Color = K.INK, Thickness = 6, Transparency = 1 }, countLabel) :: UIStroke
local countScale = HudKit.scaler(countLabel)
local countToken = 0
local function slam(text: string, color: Color3, hold: number)
	countToken += 1
	local mine = countToken
	countLabel.Text = text
	countLabel.TextColor3 = color
	countLabel.TextTransparency, countStroke.Transparency = 0, 0
	HudKit.punch(countScale, 2.1, 0.24)
	ringStroke.Color, ringStroke.Transparency = color, 0.1
	ring.Size = UDim2.fromOffset(120, 120)
	TweenService:Create(ring, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(420, 420) }):Play()
	K.tween(ringStroke, 0.5, { Transparency = 1 })
	task.wait(hold)
	if countToken == mine then
		K.tween(countLabel, 0.18, { TextTransparency = 1 })
		K.tween(countStroke, 0.18, { Transparency = 1 })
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
	stretch.BackgroundTransparency = 0.55
	barFill.BackgroundColor3 = K.TEAL
	eventLabel.Text = challenge and challenge.name or "Grand Race"
	setUpPlate()
	top.Visible = true
	redraw()
	if os.clock() - lastGo > 10 then -- racing alone, nobody counted down
		slam("GO!", K.GOOD, 0.35)
	end
end)
Bus.on("reset", hideHud)
Bus.on("finished", hideHud)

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

Bus.on("overtook", function(name: string?)
	callout(name and ("Past %s!"):format(name) or "Overtake!", K.GOOD)
end)
Bus.on("overtaken", function(name: string?)
	callout(("%s got past you"):format(name or "A rival"), K.SAND)
end)
Bus.on("chargeGained", function()
	callout("Gadget refilled", K.TEAL:Lerp(K.CREAM, 0.4))
end)
local leftRoadAt = 0
Bus.on("airborne", function()
	leftRoadAt = os.clock()
end)
Bus.on("landed", function()
	-- the upper limit: a soft landing is silent, so a later one may answer for this jump
	local air = os.clock() - leftRoadAt
	leftRoadAt = 0
	if air > 1.3 and air < 4 then
		callout("Big air!", K.BRASS)
	end
end)
local function showGates()
	bigLabel.Text = ("%d/%d"):format(gatesPassed, challenge and challenge.gates or 0)
	HudKit.punch(bigScale, 1.2)
end
Bus.on("gatePassed", function()
	gatesPassed += 1
	gateRun += 1
	showGates()
	callout(gateRun >= 3 and ("%d gates in a row!"):format(gateRun) or "Clean gate", gateRun >= 3 and K.BRASS or K.GOOD)
end)
Bus.on("gateMissed", function()
	gateRun = 0
	callout(("Missed gate: %d seconds lost"):format(challenge and challenge.gatePenalty or 4), K.BAD)
end)

local since = 0
RunService.Heartbeat:Connect(function(dt)
	since += dt
	if racing and since >= STEP then
		since = 0
		redraw()
	end
end)
