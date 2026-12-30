--!strict
-- REWARDS: what there is to collect, and what comes next (docs/19, 9.2). Three pages.
-- TODAY holds the gifts for time played, the day's jobs and the calendar; WEEK the week's
-- goals; RANK ROAD every rank with its prize in plain view. The only thing to press is
-- COLLECT, and only while a gift is ready. The server counts and pays: this screen reads
-- the player's attributes, and celebrates what has changed in them.
-- Built on first opening; the road on its own first showing.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Extras = require(Shared:WaitForChild("Extras"))
local Jobs = require(Shared:WaitForChild("Jobs"))
local K = require(Shared:WaitForChild("UIKit"))
local ExtraPictures = require(script.Parent:WaitForChild("ExtraPictures"))
local MaskIcons = require(Shared:WaitForChild("MaskIcons"))
local Masks = require(Shared:WaitForChild("Masks"))
local Newcomer = require(Shared:WaitForChild("Newcomer"))
local Ranks = require(Shared:WaitForChild("Ranks"))
local Rewards = require(Shared:WaitForChild("Rewards"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Tracks = require(Shared:WaitForChild("Tracks"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local CENTER = Enum.TextXAlignment.Center
local RIGHT = Enum.TextXAlignment.Right
local PAPER_TRACK = Color3.fromRGB(214, 194, 156)
local STITCH = Color3.fromRGB(196, 176, 140)
local DARK_TRACK = K.GROOVE
local PAPER_DONE = Color3.fromRGB(214, 234, 200) -- a ticket that has been paid

local function number(attr: string, default: number): number
	local v = player:GetAttribute(attr)
	return type(v) == "number" and v or default
end
local function calm(): boolean
	return GuiService.ReducedMotionEnabled
end

-- ============ shell: 1160 x 600 ============
-- Wider than the plan's 1040: a phone is short, not narrow, so the width costs nothing there.
-- Whatever is pressed is 84 high, which a small phone shows at about 44.
local W, H = 1160, 600
local PRESS = 84
local PAGE_Y = 98
local PAGE_H = H - PAGE_Y
local gui = K.screen("Rewards", 20)
-- larger than the screen, so it also covers the strip beside Roblox's top bar
local shade = K.new("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 500, 1, 500), BackgroundColor3 = Color3.fromRGB(20, 26, 44), Text = "", AutoButtonColor = false, Selectable = false, Visible = false }, gui) :: TextButton
local panel = K.frame(shade, UDim2.fromOffset(W, H), UDim2.fromScale(0.5, 0.5))
panel.AnchorPoint = Vector2.new(0.5, 0.5)
K.fitIn(panel, W + 28, H + 16)
K.works(panel, W, H)

local function close()
	K.close(shade)
end

type TabId = "today" | "week" | "road"
type Tab = { button: TextButton, icons: { Frame }, label: TextLabel, page: Frame }
local TABS: { { id: TabId, text: string, icon: string } } = {
	{ id = "today", text = "TODAY", icon = "gift" },
	{ id = "week", text = "WEEK", icon = "calendar" },
	{ id = "road", text = "RANK ROAD", icon = "flag" },
}
local tabs: { [string]: Tab } = {}
local tab: TabId = "today"
local show: (TabId) -> ()

local purseIcon: Frame
local coinText: TextLabel

-- ============ pictures ============
-- a paint: a pot of its colour over its two ribbons of light. Centred on x, y.
local function drawPaint(parent: Instance, id: string, x: number, y: number, px: number)
	local paint = Rivals.prizeById[id]
	if not paint then
		return
	end
	for i, color in paint.ribbon do
		K.shape(parent, x, y + px * (0.28 + i * 0.15), px * 1.2, px * 0.13, color, 4, -10)
	end
	local pot = K.shape(parent, x, y - px * 0.06, px * 0.78, px * 0.78, paint.color, px)
	K.new("UIStroke", { Color = K.CREAM, Thickness = 3 }, pot)
	K.shape(pot, px * 0.26, px * 0.22, px * 0.2, px * 0.12, paint.color:Lerp(Color3.new(1, 1, 1), 0.6), px, -30)
end
-- a mask finish: only its metal, so nobody takes it for a new mask
local function drawFinish(parent: Instance, id: string, x: number, y: number, px: number)
	local finish = Masks.finishById[id]
	if not finish then
		return
	end
	local disc = K.shape(parent, x, y, px, px, K.INK3, px)
	K.new("UIStroke", { Color = finish.color, Thickness = 4 }, disc)
	K.icon(disc, "mask", px * 0.66, UDim2.fromOffset(px * 0.17, px * 0.17), finish.color, K.INK3)
end
local function drawMask(parent: Instance, id: string, x: number, y: number, px: number)
	MaskIcons.draw(parent, id, UDim2.fromOffset(px, px), UDim2.fromOffset(x - px / 2, y - px / 2))
end

-- a gift box. The lid is its own piece, so that it can fly off.
type Box = { frame: Frame, lid: Frame, hole: Frame, glow: Frame, parts: { { any } }, tick: Frame }
local function makeBox(parent: Instance, x: number, y: number, color: Color3): Box
	local frame = K.shape(parent, x, y, 100, 92, K.INK)
	frame.BackgroundTransparency = 1
	local glow = K.light(frame, Color3.fromRGB(255, 222, 130), 0.85, UDim2.fromOffset(148, 130), UDim2.fromOffset(-24, -14))
	K.shape(frame, 50, 89, 92, 9, DARK_TRACK, 5).BackgroundTransparency = 0.45 -- its shadow on the shelf
	local parts: { { any } } = {}
	local function piece(on: Instance, px: number, py: number, w: number, h: number, c: Color3, round: number?, turn: number?): Frame
		local f = K.shape(on, px, py, w, h, c, round, turn)
		table.insert(parts, { f, c })
		return f
	end
	local body = piece(frame, 50, 63, 78, 54, color, 6)
	K.shade(body, Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 204))
	K.shade(piece(body, 39, 27, 14, 54, K.CREAM), Color3.new(1, 1, 1), Color3.fromRGB(196, 186, 178))
	piece(body, 39, 3, 78, 5, color:Lerp(K.INK, 0.4)) -- under the lid
	local hole = K.shape(frame, 50, 39, 70, 10, DARK_TRACK, 5)
	local lid = K.shape(frame, 50, 26, 92, 44, K.INK)
	lid.BackgroundTransparency = 1
	K.shade(piece(lid, 46, 33, 92, 20, color:Lerp(Color3.new(1, 1, 1), 0.3), 5), Color3.new(1, 1, 1), Color3.fromRGB(186, 186, 200))
	piece(lid, 46, 33, 14, 20, K.CREAM)
	piece(lid, 33, 15, 28, 14, K.CREAM, 7, 30)
	piece(lid, 59, 15, 28, 14, K.CREAM, 7, -30)
	piece(lid, 46, 20, 13, 13, Color3.fromRGB(226, 208, 176), 6) -- the knot
	local tick = K.icon(frame, "tick", 40, UDim2.fromOffset(30, 44), K.GOOD)
	tick.ZIndex = 3
	return { frame = frame, lid = lid, hole = hole, glow = glow, parts = parts, tick = tick }
end
local LID_ON, LID_OFF = UDim2.fromOffset(50, 26), UDim2.fromOffset(70, 28) -- off: pushed aside, clear of the words above
local function setBox(box: Box, state: "waiting" | "ready" | "open")
	for _, p in box.parts do
		p[1].BackgroundColor3 = state == "waiting" and (p[2] :: Color3):Lerp(K.INK3, 0.62) or p[2]
	end
	box.glow.Visible = state == "ready"
	box.hole.Visible, box.tick.Visible = state == "open", state == "open"
	box.lid.Position = state == "open" and LID_OFF or LID_ON
	box.lid.Rotation = state == "open" and 15 or 0
end
-- the lid jumps, turns over and comes to rest beside the box
local function popBox(box: Box)
	setBox(box, "open")
	box.lid.Position, box.lid.Rotation = LID_ON, 0
	box.tick.Visible = false
	K.tween(box.lid, 0.2, { Position = UDim2.fromOffset(64, -48), Rotation = -30 })
	K.burst(box.frame, UDim2.fromOffset(50, 36), 16)
	local scale = box.frame:FindFirstChildOfClass("UIScale") or K.new("UIScale", {}, box.frame)
	scale.Scale = 1.24
	K.spring(scale, 0.4, { Scale = 1 })
	task.delay(0.2, function()
		K.spring(box.lid, 0.34, { Position = LID_OFF, Rotation = 15 })
		task.wait(0.15)
		box.tick.Visible = true
		K.wiggle(box.tick)
	end)
end

-- ============ rows of jobs and goals ============
-- How far each had got when you last looked: what is new since then moves, and what was
-- finished since then gets its stamp in front of you. (It has been paid already.)
local seen: { [string]: number } = {}
local function goalRow(parent: Instance, w: number, h: number, y: number, row: any, news: number): number
	local text, goal: number = tostring(row.text or ""), math.max(tonumber(row.goal) or 1, 1)
	local have = math.min(tonumber(row.have) or 0, goal)
	local done = have >= goal
	local before = math.min(seen[text] or have, have) -- a new day starts lower
	seen[text] = have
	local f = K.ticket(parent, UDim2.fromOffset(w, h), UDim2.fromOffset(0, y), shade.BackgroundColor3)
	local stub = w - 150
	K.text(f, text, 23, { Position = UDim2.fromOffset(22, 5), Size = UDim2.fromOffset(stub - 34, 32), FontFace = K.BODY_BOLD, TextColor3 = K.INK, TextTruncate = Enum.TextTruncate.AtEnd })
	local _, bar = K.track(f, UDim2.fromOffset(stub - 110, 16), UDim2.fromOffset(22, h - 28), done and K.GOOD_INK or K.TEAL, PAPER_TRACK)
	bar.Size = UDim2.fromScale(before / goal, 1)
	if before < have then
		task.delay(0.35, K.tween, bar, 0.6, { Size = UDim2.fromScale(have / goal, 1) })
	end
	K.text(f, ("%d/%d"):format(have, goal), 22, { Position = UDim2.fromOffset(stub - 84, h - 34), Size = UDim2.fromOffset(76, 28), FontFace = K.DISPLAY, TextColor3 = K.PAPER_INK, TextXAlignment = CENTER })
	-- the stub: what it pays, or the stamp
	K.dashes(f, stub, 2, h - 4, true, STITCH)
	local pay, paid = K.frame(f, UDim2.fromOffset(134, h), UDim2.fromOffset(stub + 8, 0)), K.shape(f, stub + 73, h / 2, 118, 42, PAPER_DONE, 6, -5)
	K.icon(pay, "coin", 32, UDim2.new(0, 16, 0.5, -16))
	K.text(pay, "+" .. K.comma(tonumber(row.coins) or 0), 26, { Position = UDim2.fromOffset(56, 0), Size = UDim2.new(1, -56, 1, 0), FontFace = K.DISPLAY, TextColor3 = K.INK })
	K.new("UIStroke", { Color = K.GOOD_INK, Thickness = 3 }, paid)
	K.icon(paid, "tick", 26, UDim2.fromOffset(8, 7), K.GOOD_INK)
	K.text(paid, "PAID", 24, { Position = UDim2.fromOffset(42, 0), Size = UDim2.new(1, -46, 1, -1), FontFace = K.DISPLAY, TextColor3 = K.GOOD_INK, TextXAlignment = CENTER })
	pay.Visible, paid.Visible = not done, done
	f.BackgroundColor3 = done and PAPER_DONE or K.PAPER
	if done and before < goal then
		news += 1
		pay.Visible, paid.Visible = true, false
		f.BackgroundColor3 = K.PAPER
		task.delay(0.6 + news * 0.3, function()
			if not f.Parent then
				return -- drawn again meanwhile, already stamped
			end
			pay.Visible, paid.Visible = false, true
			f.BackgroundColor3 = PAPER_DONE
			local scale = K.new("UIScale", { Scale = 2.4 }, paid) :: UIScale
			K.spring(scale, 0.3, { Scale = 1 })
			f.Rotation = 1.2
			K.spring(f, 0.4, { Rotation = 0 })
			K.burst(f, UDim2.fromOffset(stub + 73, h / 2), 12)
			Bus.fire("star", news)
		end)
	end
	return news
end

-- the attribute each list was last drawn from, so that other news doesn't cut its motion short
local drawn: { [string]: string } = {}
local function fresh(list: string, key: string): boolean
	if drawn[list] == key then
		return false
	end
	drawn[list] = key
	return true
end

-- ============ TODAY: gifts ============
local GIFTS_W, TOP_H = 560, 276
local GIFT_COLORS = { K.TEAL, K.CORAL, Color3.fromRGB(128, 84, 176), Color3.fromRGB(214, 146, 40) }
type Gift = { box: Box, minutes: TextLabel, coins: TextLabel }
local gifts: { Gift } = {}
local playedText: TextLabel
local giftFill: Frame
local collect: TextButton
local collectText: TextLabel
local giftNote: TextLabel
local takenShown: number? = nil
local asking = 0 -- os.clock() until which COLLECT waits for the server
local purseWaits = 0 -- and until which the purse waits for flying coins

local function giftX(i: number): number
	return 75 + (i - 1) * 137
end

local function drawPurse()
	if os.clock() >= purseWaits then
		K.count(coinText, number("Coins", 0))
	end
end

local function flyCoins(from: GuiObject, count: number)
	local landed = 0
	K.coins(gui, from.AbsolutePosition + from.AbsoluteSize / 2, purseIcon.AbsolutePosition + purseIcon.AbsoluteSize / 2, count, function()
		landed += 1
		K.wiggle(purseIcon)
		Bus.fire("coinLand", landed)
	end)
end

local function claim()
	if os.clock() < asking or not K.isOpen(shade) then
		return
	end
	asking = os.clock() + 4 -- the server's answer opens the boxes, not the press
	K.pop(collect)
	task.spawn(function()
		local remote = remotes:WaitForChild("ClaimGift", 4)
		if remote and remote:IsA("RemoteEvent") then
			remote:FireServer()
		end
	end)
end

local function buildGifts(page: Frame)
	local plate = K.panel(page, UDim2.fromOffset(GIFTS_W, TOP_H), UDim2.new(), K.INK2)
	K.heading(plate, "gift", "GIFTS FOR PLAYING", 30, 7, K.CORAL)
	playedText = K.text(plate, "", 22, { Position = UDim2.fromOffset(296, 7), Size = UDim2.fromOffset(232, 34), FontFace = K.BODY_BOLD, TextXAlignment = RIGHT })
	-- the bar runs under the boxes and reaches each one as it becomes ready
	local _, fill = K.track(plate, UDim2.fromOffset(giftX(4) - 14, 12), UDim2.fromOffset(24, 141), K.BRASS)
	giftFill = fill
	for i, gift in Rewards.GIFTS do
		local x = giftX(i)
		local box = makeBox(plate, x, 90, GIFT_COLORS[(i - 1) % #GIFT_COLORS + 1])
		K.new("UIScale", {}, box.frame)
		gifts[i] = {
			box = box,
			minutes = K.text(plate, ("%d min"):format(gift.minutes), 21, { Position = UDim2.fromOffset(x - 66, 153), Size = UDim2.fromOffset(64, 28), FontFace = K.BODY_BOLD, TextXAlignment = RIGHT }),
			coins = K.text(plate, ("+%d"):format(gift.coins), 23, { Position = UDim2.fromOffset(x + 6, 153), Size = UDim2.fromOffset(62, 28), FontFace = K.DISPLAY, TextColor3 = K.BRASS }),
		}
	end
	collect = K.button(plate, "", UDim2.fromOffset(264, 80), UDim2.fromOffset(32, 182), K.CORAL, claim)
	K.edge(collect, 4)
	K.new("UIScale", {}, collect) -- to pop with
	K.wiggleOn(collect, K.icon(collect, "coin", 38, UDim2.fromOffset(22, 21)))
	collectText = K.text(collect, "", 32, { Position = UDim2.fromOffset(72, 0), Size = UDim2.new(1, -82, 1, -4), FontFace = K.DISPLAY })
	giftNote = K.text(plate, "", 22, { FontFace = K.BODY_BOLD, TextWrapped = true })
end

-- how far along the bar so many minutes are: the boxes stand evenly, their minutes don't
local function giftShare(minutes: number): number
	local far, fromMin, fromX = giftX(4) - 14, 0, 0
	for i, gift in Rewards.GIFTS do
		local x = giftX(i) - 24
		if minutes < gift.minutes then
			return (fromX + (x - fromX) * (minutes - fromMin) / (gift.minutes - fromMin)) / far
		end
		fromMin, fromX = gift.minutes, x
	end
	return 1
end

local function drawGifts()
	local minutes = math.max(math.floor(number("PlayMinutes", 0)), 0)
	local taken = math.clamp(number("GiftsTaken", 0), 0, #Rewards.GIFTS)
	local ready = math.clamp(number("GiftsReady", 0), 0, #Rewards.GIFTS - taken)
	playedText.Text = ("%d min played today"):format(minutes)
	K.tween(giftFill, 0.5, { Size = UDim2.fromScale(giftShare(minutes), 1) })

	local before = takenShown
	takenShown = taken
	local sum, opened = 0, 0
	for i, gift in gifts do
		if before and i > before and i <= taken then -- collected just now
			local turn = opened
			opened += 1
			task.delay(turn * 0.22, function()
				if takenShown and i <= takenShown and K.isOpen(shade) then
					popBox(gift.box)
					flyCoins(gift.box.frame, 6)
				end
			end)
		else
			setBox(gift.box, i <= taken and "open" or i <= taken + ready and "ready" or "waiting")
		end
		gift.coins.TextColor3 = i <= taken and K.SAND or K.BRASS
		if i > taken and i <= taken + ready then
			sum += Rewards.GIFTS[i].coins
		end
	end
	if opened > 0 then
		asking = 0
		Bus.fire("giftClaim")
		purseWaits = os.clock() + 0.7 -- when the first coin lands
		task.delay(0.72, drawPurse)
	end

	local had = collect.Visible
	collect.Visible = ready > 0
	collectText.Text = ("COLLECT %d"):format(sum)
	local next = Rewards.GIFTS[taken + ready + 1]
	local left = next and math.max(next.minutes - minutes, 1) or 0
	local words = next and ("%s %d more %s of play."):format(ready > 0 and "Next one:" or "Next gift:", left, left == 1 and "minute" or "minutes")
		or ready > 0 and "That's all four!" or "All four are open. Four new ones tomorrow!"
	giftNote.Text = words
	giftNote.Position = ready > 0 and UDim2.fromOffset(314, 184) or UDim2.fromOffset(28, 190)
	giftNote.Size = ready > 0 and UDim2.fromOffset(218, 78) or UDim2.fromOffset(GIFTS_W - 56, 70)
	giftNote.TextXAlignment = ready > 0 and Enum.TextXAlignment.Left or CENTER
	if had and ready == 0 and GuiService.SelectedObject == collect then
		K.select(tabs.today.button) -- the button a gamepad just used is gone
	end
end

-- ============ TODAY: jobs ============
local jobsBox: Frame
local JOBS_X = GIFTS_W + 16
local JOBS_W = W - JOBS_X
local function drawJobs()
	local json = player:GetAttribute("JobsJson")
	local new = Newcomer.is(player)
	if not fresh("jobs", tostring(json) .. tostring(new)) then
		return
	end
	K.clear(jobsBox)
	local list = K.json(json) :: { any }
	K.heading(jobsBox, "list", "TODAY'S JOBS", 4, 1, K.TEAL)
	if new or #list == 0 then -- first the race, then the jobs
		local note = K.panel(jobsBox, UDim2.fromOffset(JOBS_W, TOP_H - 42), UDim2.fromOffset(0, 42), K.INK2)
		K.medal(note, "list", 84, UDim2.new(0.5, 0, 0, 72), K.TEAL)
		K.text(note, "Finish your first race, and three jobs a day wait here.", 24, { Position = UDim2.fromOffset(40, 120), Size = UDim2.new(1, -80, 0, 80), FontFace = K.BODY_BOLD, TextWrapped = true, TextXAlignment = CENTER })
		return
	end
	local news, finished = 0, 0
	for i, job in list do
		news = goalRow(jobsBox, JOBS_W, 72, 42 + (i - 1) * 78, job, news)
		finished += (tonumber(job.have) or 0) >= (tonumber(job.goal) or 1) and 1 or 0
	end
	local all = finished >= #list
	K.text(jobsBox, all and ("All three done: +%d"):format(Jobs.ALL_DONE) or ("Do all three: +%d more"):format(Jobs.ALL_DONE), 22, { Position = UDim2.fromOffset(240, 1), Size = UDim2.fromOffset(JOBS_W - 246, 34), FontFace = K.BODY_BOLD, TextColor3 = all and K.GOOD or K.CREAM, TextXAlignment = RIGHT })
end

-- ============ TODAY: calendar ============
local CARD_W, CARD_H = 138, 176
local STAMP_X, STAMP_Y = CARD_W - 20, 98
local calendarText: TextLabel
local cardsBox: Frame
local arrows: { TextButton } = {}
local card = 0 -- which seven days: 0 is days 1 to 7
local lastCard = 6 -- far enough to see the prize of day 45
local stamped = 0 -- the last day whose stamp you have watched come down

local function visits(): number
	return math.max(math.floor(number("DaysVisited", 1)), 1)
end
local function cardOf(day: number): number
	return (day - 1) // 7
end

local function stamp(parent: Instance): Frame
	local ring = K.shape(parent, STAMP_X, STAMP_Y, 42, 42, K.PAPER, 21, -12) -- the picture stays in view
	ring.ZIndex = 4
	K.new("UIStroke", { Color = K.GOOD_INK, Thickness = 3 }, ring)
	K.icon(ring, "tick", 28, UDim2.fromOffset(7, 7), K.GOOD_INK)
	return ring
end

-- what a visit brings besides coins, biggest first
local function prizeOf(day: Rewards.Day): string?
	local mask = day.mask and Masks.byId[day.mask]
	local finish = day.finish and Masks.finishById[day.finish]
	local paint = day.paint and Rivals.prizeById[day.paint]
	local words = {}
	if mask then
		table.insert(words, "the " .. mask.name:gsub("^The ", "") .. " mask")
	end
	if finish then
		table.insert(words, finish.name .. " mask finish")
	end
	if paint then
		table.insert(words, paint.name .. " paint")
	end
	return #words > 0 and table.concat(words, " and ") or nil
end
local function comingUp(day: number): string
	local next = Rewards.visit(day + 1)
	local prize = prizeOf(next)
	if prize then
		return ("Next day you play: %s, and +%d."):format(prize, next.coins)
	end
	for later = day + 2, day + 60 do
		local prizeThen = prizeOf(Rewards.visit(later))
		if prizeThen then
			return ("Next day you play: +%d. Day %d: %s."):format(next.coins, later, prizeThen)
		end
	end
	return ("Next day you play: +%d."):format(next.coins)
end

local function drawCalendar()
	local today = visits()
	lastCard = math.max(6, cardOf(today) + 1)
	card = math.clamp(card, 0, lastCard)
	calendarText.Text = comingUp(today)
	for i, b in arrows do
		local can = i == 1 and card > 0 or i == 2 and card < lastCard
		b.BackgroundColor3 = can and K.INK3 or K.INK2
		b.TextTransparency = can and 0 or 0.7
	end
	if not fresh("calendar", card .. "/" .. today) then
		return
	end
	K.clear(cardsBox)
	for i = 1, 7 do
		local n = card * 7 + i
		local day = Rewards.visit(n)
		local done, next = n <= today, n == today + 1
		local bright = done or next
		local f = K.frame(cardsBox, UDim2.fromOffset(CARD_W, CARD_H), UDim2.fromOffset((i - 1) * (CARD_W + 8), 0), bright and K.PAPER or K.INK2, 8)
		if n == today or i == 7 then
			K.edge(f, n == today and 5 or 3)
		else
			K.rim(f, bright and Color3.fromRGB(226, 200, 150) or K.INK3, 2)
		end
		K.shade(f, Color3.new(1, 1, 1), Color3.fromRGB(226, 216, 208))
		if n == today then
			K.glow(f, K.BRASS, 14)
		end
		local ink = bright and K.INK or K.CREAM
		if next then
			K.ribbon(f, ("NEXT: DAY %d"):format(n), UDim2.fromOffset(CARD_W, 30), UDim2.new(), 22)
		else
			K.text(f, ("DAY %d"):format(n), 23, { Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, 0, 0, 28), FontFace = K.DISPLAY, TextColor3 = done and K.PAPER_INK or K.SAND, TextXAlignment = CENTER })
		end
		local mask, finish, paint = day.mask and Masks.byId[day.mask], day.finish and Masks.finishById[day.finish], day.paint and Rivals.prizeById[day.paint]
		local wellW, wellH = CARD_W - 14, 80
		local well = K.well(f, UDim2.fromOffset(wellW, wellH), UDim2.fromOffset(7, 33), K.TIERS[mask and 4 or finish and 3 or paint and 2 or 1])
		local name = "Coins"
		if mask then
			drawMask(well, mask.id, wellW / 2 + (paint and 12 or 0), wellH / 2, 72)
			name = mask.name
			if paint then -- both on one day: the paint stands beside the mask
				drawPaint(well, paint.id, 24, 46, 32)
			end
		elseif finish then
			drawFinish(well, finish.id, wellW / 2, wellH / 2, 62)
			name = finish.name
		elseif paint then
			drawPaint(well, paint.id, wellW / 2, wellH / 2 - 6, 60)
			name = paint.name
		else
			for c = 0, 2 do -- a little pile
				K.icon(well, "coin", 34, UDim2.fromOffset(wellW / 2 - 34 + c * 17, c == 1 and 14 or 32))
			end
		end
		K.text(f, name, 22, { Position = UDim2.fromOffset(4, 114), Size = UDim2.new(1, -8, 0, 26), FontFace = K.DISPLAY, TextColor3 = ink, TextXAlignment = CENTER, TextTruncate = Enum.TextTruncate.AtEnd })
		K.tag(f, UDim2.fromOffset(CARD_W - 20, 28), UDim2.fromOffset(10, 142), 22).set(next and "price" or done and "plain" or "short", ("+%d"):format(day.coins), "coin")
		if done then
			local mark = stamp(f)
			if n == today and stamped < today then -- today's stamp comes down as you watch
				stamped = today
				mark.Visible = false
				task.delay(0.55, function()
					if not f.Parent then
						return
					end
					mark.Visible = true
					local scale = K.new("UIScale", { Scale = 3 }, mark) :: UIScale
					K.spring(scale, 0.32, { Scale = 1 })
					f.Rotation = 2
					K.spring(f, 0.45, { Rotation = 0 })
					K.burst(f, UDim2.fromOffset(STAMP_X, STAMP_Y), 12)
					Bus.fire("star", 3)
				end)
			end
		end
	end
end

local function buildCalendar(page: Frame)
	local y = TOP_H + 10
	K.heading(page, "calendar", "CALENDAR", 4, y, K.TEAL)
	calendarText = K.text(page, "", 22, { Position = UDim2.fromOffset(166, y + 1), Size = UDim2.fromOffset(W - 440, 34), FontFace = K.BODY_BOLD, TextTruncate = Enum.TextTruncate.AtEnd })
	K.text(page, "Miss a day and it waits.", 21, { Position = UDim2.fromOffset(W - 266, y + 1), Size = UDim2.fromOffset(260, 34), TextColor3 = K.SAND, TextXAlignment = RIGHT })
	local cardsY = PAGE_H - CARD_H - 2
	local span = 7 * CARD_W + 6 * 8
	cardsBox = K.frame(page, UDim2.fromOffset(span, CARD_H), UDim2.fromOffset((W - span) / 2, cardsY))
	for i, text in { "<", ">" } do
		local b = K.button(page, text, UDim2.fromOffset(PRESS - 20, CARD_H), UDim2.fromOffset(i == 1 and 0 or W - PRESS + 20, cardsY), K.INK3, function()
			local to = math.clamp(card + (i == 1 and -1 or 1), 0, lastCard)
			if to == card then
				K.shake(arrows[i])
				return
			end
			card = to
			drawCalendar()
			local home = UDim2.fromOffset((W - span) / 2, cardsY)
			cardsBox.Position = home + UDim2.fromOffset(i == 1 and -40 or 40, 0)
			K.spring(cardsBox, 0.26, { Position = home })
		end)
		b.TextSize = 40
		arrows[i] = b
	end
end

-- ============ WEEK ============
local weekRows: Frame
local weekBox: Box
local weekCount: TextLabel
local weekLamps: Frame
local weekNote: TextLabel
local weekGift: Frame? = nil -- the topper that comes with the first bonus, until it is owned
local weekGiftId = ""
local weekBonusShown: boolean? = nil
local ROWS_W = 716

local function buildWeek(page: Frame)
	K.heading(page, "calendar", "THIS WEEK'S GOALS", 4, 1, K.TEAL)
	K.text(page, "Paid as soon as they are done.", 21, { Position = UDim2.fromOffset(326, 1), Size = UDim2.fromOffset(ROWS_W - 332, 34), TextColor3 = K.SAND, TextXAlignment = RIGHT })
	weekRows = K.frame(page, UDim2.fromOffset(ROWS_W, PAGE_H - 42), UDim2.fromOffset(0, 42))
	local plate = K.panel(page, UDim2.fromOffset(W - ROWS_W - 16, PAGE_H - 6), UDim2.fromOffset(ROWS_W + 16, 0), K.INK2)
	K.light(plate, Color3.fromRGB(255, 222, 130), 0.5, UDim2.fromOffset(360, 230), UDim2.fromOffset(34, 14))
	K.sign(plate, "WEEK BONUS", UDim2.fromOffset(230, 44), UDim2.fromOffset(99, 14), K.CORAL, 28)
	local big = K.frame(plate, UDim2.fromOffset(100, 92), UDim2.fromOffset(149, 64))
	K.new("UIScale", { Scale = 1.3 }, big)
	weekBox = makeBox(big, 50, 46, Color3.fromRGB(214, 146, 40))
	for _, e in Extras.TOPPERS do
		if e.week then
			weekGiftId = e.id
			local gift = K.frame(plate, UDim2.new(1, -56, 0, 78), UDim2.new(0, 28, 1, -104), K.INK, 8)
			K.edge(gift, 3)
			ExtraPictures.topper(K.well(gift, UDim2.fromOffset(68, 68), UDim2.fromOffset(5, 5), K.TIERS[4]), e.id, 68, false)
			K.text(gift, "With your first bonus", 21, { Position = UDim2.fromOffset(86, 7), Size = UDim2.new(1, -94, 0, 28), FontFace = K.BODY_BOLD, TextColor3 = K.SAND })
			K.text(gift, e.name, 28, { Position = UDim2.fromOffset(86, 34), Size = UDim2.new(1, -94, 0, 36), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
			weekGift = gift
		end
	end
	K.icon(plate, "coin", 44, UDim2.fromOffset(112, 200))
	K.text(plate, "+" .. K.comma(Rewards.WEEK_BONUS), 46, { Position = UDim2.fromOffset(168, 194), Size = UDim2.fromOffset(180, 56), FontFace = K.DISPLAY })
	weekLamps = K.frame(plate, UDim2.fromOffset(200, 36), UDim2.new(0.5, -(Rewards.WEEK_NEED * 44 - 4) / 2, 0, 254))
	weekCount = K.text(plate, "", 24, { Position = UDim2.fromOffset(24, 292), Size = UDim2.new(1, -48, 0, 50), FontFace = K.BODY_BOLD, TextWrapped = true, TextXAlignment = CENTER })
	weekNote = K.text(plate, "", 21, { Position = UDim2.fromOffset(24, 340), Size = UDim2.new(1, -48, 0, 88), TextColor3 = K.SAND, TextWrapped = true, TextXAlignment = CENTER })
end

local function drawWeek()
	local json = player:GetAttribute("WeekJson")
	local week = K.json(json)
	local rows = type(week.rows) == "table" and week.rows or Rewards.WEEK -- until the server says
	if fresh("week", tostring(json)) then
		K.clear(weekRows)
		local news, done = 0, 0
		for i, row in rows do
			news = goalRow(weekRows, ROWS_W, 82, (i - 1) * 91, row, news)
			done += (tonumber(row.have) or 0) >= (tonumber(row.goal) or 1) and 1 or 0
		end
		local bonus = week.bonus == true
		local lit = bonus and Rewards.WEEK_NEED or math.min(done, Rewards.WEEK_NEED)
		K.clear(weekLamps)
		K.pips(weekLamps, lit, Rewards.WEEK_NEED, 40, UDim2.new(), DARK_TRACK)
		weekCount.Text = bonus and "Collected. Well driven!" or ("Do any %d of the %d goals. You have %d."):format(Rewards.WEEK_NEED, #rows, lit)
		if bonus and weekBonusShown == false then
			task.delay(0.8, popBox, weekBox)
		else
			setBox(weekBox, bonus and "open" or "waiting")
		end
		weekBonusShown = bonus
	end
	if weekGift then
		weekGift.Visible = K.json(player:GetAttribute("ExtrasJson"))[weekGiftId] ~= true
		weekNote.Size = UDim2.new(1, -48, 0, weekGift.Visible and 50 or 88)
	end
	local featured = Tracks.byId[tostring(workspace:GetAttribute("WeeklyCourse"))]
	weekNote.Text = (featured and ("Double coins this week: %s\n"):format(featured.name) or "") .. "New goals on Monday."
end

-- ============ RANK ROAD ============
local VIEW_H = 340
local ROAD_Y = 226 -- the middle of the road, inside the view
local STEP_W, BIG_W = 112, 178
type Post = { step: Rewards.Step, x: number, disc: Frame, number: TextLabel, tick: Frame?, coins: TextLabel, card: Frame? }
local posts: { Post } = {}
local roadW = 0
local roadView: ScrollingFrame
local roadDone: Frame
local here: Frame
local rankBadge: TextLabel
local rankTitle: TextLabel
local xpFill: Frame
local xpText: TextLabel
local aheadText: TextLabel
local scrolledBy = 0 -- the last time the player moved the road: it stops moving by itself

local function buildRoad(page: Frame)
	local top = K.panel(page, UDim2.fromOffset(W, 104), UDim2.new(), K.INK2)
	local badge = K.shape(top, 66, 52, 76, 76, K.TEAL, 38)
	K.shade(badge, Color3.new(1, 1, 1), Color3.fromRGB(176, 176, 194))
	K.edge(badge, 4)
	rankBadge = K.text(badge, "", 38, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextXAlignment = CENTER })
	rankTitle = K.text(top, "", 32, { Position = UDim2.fromOffset(124, 8), Size = UDim2.fromOffset(400, 42), FontFace = K.DISPLAY })
	local _, fill = K.track(top, UDim2.fromOffset(330, 18), UDim2.fromOffset(124, 63), K.BRASS)
	xpFill = fill
	xpText = K.text(top, "", 21, { Position = UDim2.fromOffset(468, 56), Size = UDim2.fromOffset(250, 32), FontFace = K.BODY_BOLD })
	aheadText = K.text(top, "", 23, { Position = UDim2.fromOffset(720, 10), Size = UDim2.fromOffset(W - 748, 84), FontFace = K.BODY_BOLD, TextColor3 = K.BRASS, TextWrapped = true, TextXAlignment = RIGHT })

	local steps = Rewards.road()
	roadW = 130
	for _, step in steps do
		roadW += (step.mask or step.finish or step.topper or step.title) and BIG_W or STEP_W
	end
	roadW += 60
	-- squared paper that stays where it is while the road runs over it
	local paper = K.frame(page, UDim2.fromOffset(W, VIEW_H), UDim2.fromOffset(0, 116), K.BLUEPRINT)
	K.shade(paper, Color3.fromRGB(170, 180, 200), Color3.fromRGB(96, 104, 134))
	K.blueprint(paper, W, VIEW_H)
	roadView = K.new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 116),
		Size = UDim2.fromOffset(W, VIEW_H),
		CanvasSize = UDim2.fromOffset(roadW, 0),
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 12,
		ScrollBarImageColor3 = K.BRASS,
		BackgroundTransparency = 1,
		Selectable = false,
	}, page) :: ScrollingFrame
	K.edge(K.frame(page, UDim2.fromOffset(W, VIEW_H), UDim2.fromOffset(0, 116)), 4) -- its rim stays put
	roadView.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			scrolledBy = os.clock()
		end
	end)
	roadView.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			scrolledBy = os.clock()
		end
	end)

	local road = K.frame(roadView, UDim2.fromOffset(roadW, 38), UDim2.fromOffset(0, ROAD_Y - 19), K.INK)
	for y = 0, 1 do -- its kerbs
		K.frame(road, UDim2.new(1, 0, 0, 3), UDim2.new(0, 0, y, -3 * y), K.INK3)
	end
	roadDone = K.frame(road, UDim2.new(0, 0, 1, -8), UDim2.fromOffset(0, 4), K.BRASS:Lerp(K.INK, 0.35))
	K.sign(roadView, "START", UDim2.fromOffset(112, 40), UDim2.fromOffset(10, ROAD_Y - 72), K.TEAL, 24)

	local x = 130
	for i, step in steps do
		local big = step.mask or step.finish or step.topper or step.title
		local w = big and BIG_W or STEP_W
		local mid = x + w / 2
		K.shape(roadView, x, ROAD_Y, 26, 4, K.SAND, 2) -- the line down the middle
		local plate: Frame? = nil
		if big then
			K.shape(roadView, mid, ROAD_Y - 32, 12, 40, Color3.fromRGB(134, 86, 34)) -- its post
			local f = K.ticket(roadView, UDim2.fromOffset(BIG_W - 12, 178), UDim2.fromOffset(mid - (BIG_W - 12) / 2, 10))
			K.edge(f, 3)
			plate = f
			local wellW, wellH = BIG_W - 32, 88
			local middle, half = wellW / 2, wellH / 2
			local well = K.well(f, UDim2.fromOffset(wellW, wellH), UDim2.fromOffset(10, 32), K.TIERS[step.mask and 4 or step.finish and 3 or step.topper and 2 or 1])
			local kind, name = "NEW TITLE", step.title or ""
			if step.mask then
				kind, name = "MASK", Masks.byId[step.mask].name
				drawMask(well, step.mask, middle, half, 80)
			elseif step.finish then
				kind, name = "MASK FINISH", Masks.finishById[step.finish].name
				drawFinish(well, step.finish, middle, half, 68)
			elseif step.topper then
				kind, name = "RIG TOPPER", Extras.byId[step.topper].name
				ExtraPictures.topper(K.frame(well, UDim2.fromOffset(86, 86), UDim2.fromOffset(middle - 43, 1)), step.topper, 86, false)
			else
				K.medal(well, "wrench", 68, UDim2.fromOffset(middle, half), K.TEAL)
			end
			local both = step.title ~= nil and name ~= step.title
			K.text(f, kind, 21, { Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 27), FontFace = K.DISPLAY, TextColor3 = K.PAPER_INK, TextXAlignment = CENTER })
			K.text(f, name, 23, { Position = UDim2.fromOffset(4, both and 122 or 132), Size = UDim2.new(1, -8, 0, 28), FontFace = K.DISPLAY, TextColor3 = K.INK, TextXAlignment = CENTER, TextTruncate = Enum.TextTruncate.AtEnd })
			if both then
				K.text(f, step.title :: string, 21, { Position = UDim2.fromOffset(4, 147), Size = UDim2.new(1, -8, 0, 26), FontFace = K.DISPLAY, TextColor3 = K.PAPER_INK, TextXAlignment = CENTER, TextTruncate = Enum.TextTruncate.AtEnd })
			end
		end
		local disc = K.shape(roadView, mid, ROAD_Y, 52, 52, K.INK3, 26)
		K.new("UIStroke", { Color = K.CREAM, Thickness = 3 }, disc)
		K.shade(disc, Color3.new(1, 1, 1), Color3.fromRGB(184, 180, 196))
		local num = K.text(disc, tostring(step.rank), 26, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextXAlignment = CENTER })
		K.icon(roadView, "coin", 22, UDim2.fromOffset(mid - 40, ROAD_Y + 33))
		local coins = K.text(roadView, "+" .. K.comma(step.coins), 22, { Position = UDim2.fromOffset(mid - 14, ROAD_Y + 29), Size = UDim2.fromOffset(74, 30), FontFace = K.DISPLAY })
		posts[i] = { step = step, x = mid, disc = disc, number = num, tick = nil, coins = coins, card = plate }
		x += w
	end
	here = K.ribbon(roadView, "YOU ARE HERE", UDim2.fromOffset(132, 30), UDim2.new(), 21)
	here.AnchorPoint = Vector2.new(0.5, 0)
	here.ZIndex = 3

	K.text(page, "More masks come from new worlds, rivals and days played. They are in KIT.", 21, { Position = UDim2.fromOffset(6, PAGE_H - 38), Size = UDim2.fromOffset(780, 32), TextColor3 = K.SAND })
	local how = K.text(page, "", 21, { Position = UDim2.fromOffset(W - 346, PAGE_H - 38), Size = UDim2.fromOffset(340, 32), TextColor3 = K.SAND, TextXAlignment = RIGHT })
	local function hint()
		how.Text = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and "Right stick moves along the road" or ""
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(hint)
	hint()
end

local function rankNow(): number
	return math.clamp(number("Rank", 1), 1, Ranks.MAX)
end
local function drawRoad()
	local rank = rankNow()
	local have, need = number("RankXp", 0), number("RankNeed", 0)
	if need <= 0 then
		need = Ranks.need(rank)
	end
	local share = math.clamp(have / need, 0, 1)
	rankBadge.Text = tostring(rank)
	rankTitle.Text = Ranks.title(rank)
	xpText.Text = rank >= Ranks.MAX and "Top rank!" or ("%s XP to rank %d"):format(K.comma(math.max(need - have, 0)), rank + 1)
	xpFill.Size = UDim2.fromScale(rank >= Ranks.MAX and 1 or share, 1)

	local owned = K.json(player:GetAttribute("MasksJson"))
	local ahead: string? = nil
	local at, from, to = 60, 60, posts[1].x
	for _, post in posts do
		local step = post.step
		local passed = step.rank <= rank
		if passed then
			from, at = post.x, post.x
		elseif step.rank == rank + 1 then
			to = post.x
		end
		-- a mask may have come another way already
		local mine = passed or (step.mask ~= nil and owned[step.mask] == true)
		post.disc.BackgroundColor3 = passed and K.BRASS or K.INK3
		post.number.TextColor3 = passed and K.INK or K.CREAM
		if passed and not post.tick then -- only where it shows: the road is long
			local tick = K.shape(post.disc, 48, 6, 26, 26, K.GOOD_INK, 13)
			K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, tick)
			K.icon(tick, "tick", 18, UDim2.fromOffset(4, 4))
			post.tick = tick
		elseif post.tick then
			post.tick.Visible = passed
		end
		post.coins.TextColor3 = passed and K.SAND or K.BRASS
		if post.card then
			post.card.BackgroundColor3 = mine and PAPER_DONE or K.PAPER
		end
		if not mine and not ahead and (step.mask or step.finish or step.topper) then
			local name = step.mask and Masks.byId[step.mask].name .. " mask" or step.finish and Masks.finishById[step.finish].name .. " mask finish" or Extras.byId[step.topper :: string].name
			local ranks = step.rank - rank
			ahead = ("%s\nin %d %s"):format(name, ranks, ranks == 1 and "rank" or "ranks")
		end
	end
	aheadText.Text = ahead or "Every prize on the road is yours."
	roadDone.Size = UDim2.new(0, rank >= Ranks.MAX and roadW or at + (to - from) * share, 1, -8)
	here.Position = UDim2.fromOffset(at, ROAD_Y + 62)
end

-- the road runs up to your rank once the panel has settled, unless you moved it first
local function rollToRank()
	local function goal(): Vector2
		local x = 60
		for _, post in posts do
			if post.step.rank <= rankNow() then
				x = post.x
			end
		end
		-- a canvas is measured in real pixels, the posts in the panel's
		local size = roadView.AbsoluteCanvasSize.X / roadW
		local most = math.max(roadView.AbsoluteCanvasSize.X - roadView.AbsoluteWindowSize.X, 0)
		return Vector2.new(math.clamp(x * size - roadView.AbsoluteWindowSize.X * 0.4, 0, most), 0)
	end
	local started = os.clock()
	local first = goal()
	roadView.CanvasPosition = Vector2.new(math.max(first.X - 260, 0), 0)
	task.delay(0.45, function()
		if tab == "road" and K.isOpen(shade) and scrolledBy < started then
			if calm() then
				roadView.CanvasPosition = goal()
			else
				K.tween(roadView, 0.7, { CanvasPosition = goal() })
			end
		end
	end)
end

-- ============ header and pages ============
local built = false
local function build()
	built = true
	for i, def in TABS do
		local w = 206
		local b = K.button(panel, "", UDim2.fromOffset(w, PRESS), UDim2.fromOffset((i - 1) * (w + 10), 0), K.INK2, function()
			show(def.id)
		end)
		-- one drawing per state: recolouring every piece of an icon isn't worth it
		local icons = { K.icon(b, def.icon, 38, UDim2.fromOffset(16, 22), K.SAND), K.icon(b, def.icon, 38, UDim2.fromOffset(16, 22), K.INK, K.BRASS) }
		for _, icon in icons do
			K.wiggleOn(b, icon)
		end
		local label = K.text(b, def.text, 27, { Position = UDim2.fromOffset(66, 0), Size = UDim2.new(1, -72, 1, -4), FontFace = K.DISPLAY })
		local page = K.frame(panel, UDim2.fromOffset(W, PAGE_H), UDim2.fromOffset(0, PAGE_Y))
		page.Visible = false
		tabs[def.id] = { button = b, icons = icons, label = label, page = page }
	end
	local bumpers = K.text(panel, "L1  R1", 22, { Position = UDim2.fromOffset(656, 0), Size = UDim2.fromOffset(90, PRESS), FontFace = K.DISPLAY, TextColor3 = K.SAND })
	local function pad()
		bumpers.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(pad)
	pad()
	local _, coin, words = K.purse(panel, UDim2.fromOffset(200, 50), UDim2.fromOffset(W - 338, 17))
	purseIcon, coinText = coin, words
	K.button(panel, "CLOSE", UDim2.fromOffset(124, PRESS), UDim2.fromOffset(W - 124, 0), K.INK3, close).TextSize = 26

	local today = tabs.today.page
	buildGifts(today)
	jobsBox = K.frame(today, UDim2.fromOffset(JOBS_W, TOP_H), UDim2.fromOffset(JOBS_X, 0))
	buildCalendar(today)
	buildWeek(tabs.week.page)
end

local function refresh()
	drawPurse()
	if tab == "today" then
		drawGifts()
		drawJobs()
		drawCalendar()
	elseif tab == "week" then
		drawWeek()
	else
		drawRoad()
	end
end

function show(to: TabId)
	local moved = to ~= tab
	tab = to
	if to == "road" and #posts == 0 then
		buildRoad(tabs.road.page)
	end
	for id, t in tabs do
		local on = id == to
		t.button.BackgroundColor3 = on and K.BRASS or K.INK2
		t.icons[1].Visible, t.icons[2].Visible = not on, on
		t.label.TextColor3 = on and K.INK or K.CREAM
		if on and moved then -- pulled out like a drawer
			t.page.Position = UDim2.fromOffset(46, PAGE_Y)
			K.spring(t.page, 0.28, { Position = UDim2.fromOffset(0, PAGE_Y) })
		end
		t.page.Visible = on
	end
	-- a gamepad may not stay on something that is no longer shown
	local at = GuiService.SelectedObject
	if at and at:IsDescendantOf(panel) and moved then
		K.select(tabs[to].button)
	end
	refresh()
	if to == "road" then
		rollToRank()
	end
end

-- several attributes change together; draw once per frame, not once each
local queued = false
local function queueDraw()
	if queued or not K.isOpen(shade) then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		if K.isOpen(shade) then
			refresh()
		end
	end)
end
for _, attr in { "Coins", "PlayMinutes", "GiftsTaken", "GiftsReady", "JobsJson", "WeekJson", "Rank", "RankXp", "RankNeed", "MasksJson", "ExtrasJson", "BestTimesJson" } do
	player:GetAttributeChangedSignal(attr):Connect(queueDraw)
end
player:GetAttributeChangedSignal("DaysVisited"):Connect(function() -- a new day: turn to it
	card = cardOf(visits())
	queueDraw()
end)
workspace:GetAttributeChangedSignal("WeeklyCourse"):Connect(queueDraw)

-- ============ open and closed ============
local stick = 0
UserInputService.InputChanged:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stick = math.abs(input.Position.X) > 0.2 and input.Position.X or 0
	end
end)
UserInputService.InputBegan:Connect(function(input)
	local by = input.KeyCode == Enum.KeyCode.ButtonL1 and -1 or input.KeyCode == Enum.KeyCode.ButtonR1 and 1 or 0
	if by == 0 or not K.isOpen(shade) then
		return
	end
	for i, def in TABS do
		if def.id == tab then
			Bus.fire("uiClick")
			show(TABS[(i + by - 1) % #TABS + 1].id)
			return
		end
	end
end)

local running: RBXScriptConnection? = nil
local nudgeAt = 0
local function step(dt: number)
	if tab == "road" and stick ~= 0 then
		scrolledBy = os.clock()
		local most = roadView.AbsoluteCanvasSize.X - roadView.AbsoluteWindowSize.X
		roadView.CanvasPosition = Vector2.new(math.clamp(roadView.CanvasPosition.X + stick * roadView.AbsoluteWindowSize.X * 1.4 * dt, 0, math.max(most, 0)), 0)
	elseif tab == "today" and os.clock() > nudgeAt then -- something in there wants out
		nudgeAt = os.clock() + 2.4
		if not calm() then
			for _, gift in gifts do
				if gift.box.glow.Visible then
					K.wiggle(gift.box.lid)
				end
			end
		end
	end
end
local function closed()
	if running then
		running:Disconnect()
		running = nil
	end
	stick, asking = 0, 0
end

Bus.on("openRewards", function(which: string?)
	if not built then
		build()
	end
	local to: TabId = which == "week" and "week" or which == "road" and "road" or "today"
	if K.isOpen(shade) then
		show(to)
		return
	end
	card = cardOf(visits())
	-- Gifts paid while this was shut (the day changed, say) are simply open: only what is
	-- collected in front of you pops.
	takenShown, purseWaits = nil, 0
	tab = to
	K.open(shade, panel, tabs[to].button, closed)
	show(to)
	if to == "today" and collect.Visible then
		K.select(collect) -- a gamepad starts on what can be collected
	end
	nudgeAt = os.clock() + 0.9
	running = RunService.RenderStepped:Connect(step)
end)
for _, event in { "launch", "travel", "playMode" } do
	Bus.on(event, close)
end
