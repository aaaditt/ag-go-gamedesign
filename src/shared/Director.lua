--!strict
-- One message at a time. Everything the race wants to say (attacks, the last stretch,
-- overtakes, skid boosts, tips) goes through here; the most urgent is shown, the rest wait
-- a moment and are dropped once they are old news.
--
-- Two places: under the clock, and low on the screen above the gauges. Both stay out of the
-- middle of the picture, where the road is. On a phone the low place belongs to the thumbs,
-- so everything goes under the clock.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Bus = require(script.Parent:WaitForChild("ClientBus"))
local GadgetIcons = require(script.Parent:WaitForChild("GadgetIcons"))
local Gadgets = require(script.Parent:WaitForChild("Gadgets"))
local HudKit = require(script.Parent:WaitForChild("HudKit"))
local K = require(script.Parent:WaitForChild("UIKit"))
local Prompts = require(script.Parent:WaitForChild("Prompts"))

local player = Players.LocalPlayer
local Director = {}

-- rank: who goes first. stays: seconds on screen. wait: how long it is worth waiting for.
-- gap: least time between two of the kind. alert: the small bright plate, not the ribbon.
type Kind = { rank: number, stays: number, wait: number, size: number, gap: number?, alert: boolean? }
local KINDS: { [string]: Kind } = {
	attack = { rank = 7, stays = 1.2, wait = 0.3, size = 26, alert = true },
	wrongWay = { rank = 6, stays = math.huge, wait = math.huge, size = 26, alert = true },
	final = { rank = 4, stays = 1.7, wait = 4, size = 30 },
	lead = { rank = 3.5, stays = 1.3, wait = 2, size = 28 },
	gap = { rank = 2.8, stays = 1.4, wait = 0.8, size = 30, gap = 8 }, -- seconds to whoever is nearest
	place = { rank = 3, stays = 1.1, wait = 1.2, size = 26, gap = 2.5 },
	callout = { rank = 3, stays = 1.1, wait = 1.2, size = 28 },
	tip = { rank = 2, stays = 6, wait = 1.5, size = 20 },
	style = { rank = 1.5, stays = 0.9, wait = 1.8, size = 22 },
	info = { rank = 1, stays = 2.4, wait = 6, size = 20 },
}
local COUNT_RANK = 5 -- the 3-2-1-GO, which RaceHud draws itself
local URGENT = 6 -- from here up nothing waits for a gap
local MIN_SHOW = 0.8 -- a message of the same rank gets at least this long
local GAP = 0.1 -- an empty moment between two messages

export type Message = {
	kind: string,
	text: string,
	color: Color3?,
	key: string?, -- one subject: a newer message with the same key takes its place
	seconds: number?,
	low: boolean?, -- show it above the gauges
	icon: string?, -- alerts: a gadget id or a HudKit icon
	cap: string?, -- alerts: the key to press
	flags: boolean?,
	when: (() -> boolean)?, -- shown only while this holds
	done: ((shownFor: number) -> ())?,
}
type Item = { msg: Message, kind: Kind, key: string, till: number, shownAt: number, endsAt: number }

local waiting: { Item } = {}
local showing: Item? = nil
local freeAt, heldUntil = 0, 0
local lastOf: { [string]: number } = {}
local racing = false

-- ============ the two places ============
local gui = K.screen("Director", 4)

type View = {
	holder: Frame,
	body: Frame,
	scale: UIScale,
	band: Frame,
	line: Frame,
	text: TextLabel,
	flags: { Frame },
	flagScales: { UIScale },
	pill: Frame,
	pillScale: UIScale,
	pillText: TextLabel,
	cap: TextLabel,
	art: Frame?,
	room: number,
	alert: boolean,
	turn: number,
}
local FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.28, 0.2),
	NumberSequenceKeypoint.new(0.72, 0.2),
	NumberSequenceKeypoint.new(1, 1),
})
local CENTER = Enum.TextXAlignment.Center
local MIDDLE = Vector2.new(0.5, 0.5)

local function makeView(width: number): View
	local holder = K.frame(gui, UDim2.fromOffset(width, 40), UDim2.new())
	local body = K.frame(holder, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5))
	body.AnchorPoint = MIDDLE
	body.Visible = false
	local band = K.frame(body, UDim2.fromScale(1, 1), UDim2.new(), K.INK)
	K.new("UIGradient", { Transparency = FADE }, band)
	local line = K.frame(body, UDim2.new(1, 0, 0, 2), UDim2.new(0, 0, 1, -2), K.BRASS)
	K.new("UIGradient", { Transparency = FADE }, line)
	local text = K.text(body, "", 28, { Size = UDim2.new(1, -60, 1, -2), Position = UDim2.fromOffset(30, 0), TextXAlignment = CENTER, TextTruncate = Enum.TextTruncate.AtEnd })
	local flags, flagScales = {}, {}
	for i = 1, 2 do
		flags[i] = HudKit.icon(body, "flag", UDim2.fromOffset(28, 28), UDim2.new(0.5, i == 1 and -128 or 128, 0.5, -1), K.CREAM, K.INK)
		flagScales[i] = HudKit.scaler(flags[i])
	end
	local pill = K.frame(body, UDim2.fromOffset(180, 36), UDim2.fromScale(0.5, 0.5), K.CORAL, 18)
	pill.AnchorPoint = MIDDLE
	K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, pill)
	local cap = K.text(pill, "", 18, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(26, 26), BackgroundTransparency = 0, BackgroundColor3 = K.CREAM, TextColor3 = K.INK, FontFace = K.DISPLAY, TextXAlignment = CENTER })
	K.corner(cap, 6)
	return {
		holder = holder, body = body, scale = HudKit.scaler(body), band = band, line = line, text = text,
		flags = flags, flagScales = flagScales, pill = pill, pillScale = HudKit.scaler(pill),
		pillText = K.text(pill, "", 26, { FontFace = K.DISPLAY }),
		cap = cap, art = nil, room = width - 60, alert = false, turn = 0,
	}
end
local top = makeView(620)
top.holder.AnchorPoint = Vector2.new(0.5, 0)
top.holder.Position = UDim2.new(0.5, 0, 0, 76)
HudKit.fit(top.holder, 40)
local low = makeView(560) -- clear of the speedometer to its right
low.holder.AnchorPoint = Vector2.new(0.5, 1)
K.fit(low.holder)
local lowFit = low.holder:FindFirstChildOfClass("UIScale") :: UIScale
local function placeLow() -- above the skid meter
	low.holder.Position = UDim2.new(0.5, 0, 1, -(52 + 20 * lowFit.Scale))
end
lowFit:GetPropertyChangedSignal("Scale"):Connect(placeLow)
placeLow()

-- where the space under the clock begins, in pixels
function Director.under(y: number)
	top.holder.Position = UDim2.new(0.5, 0, 0, y)
end

-- Roughly how wide words come out, for any size. A guess is enough to shrink a long line
-- and, unlike TextScaled, does not flicker while the plate is moving.
local function widthOf(text: string, size: number, wide: number): number
	return (utf8.len(text) or #text) * size * wide
end

local function viewOf(msg: Message): View
	return msg.low and not Prompts.onTouch() and low or top
end

local function dress(view: View, item: Item)
	local msg = item.msg
	view.alert = item.kind.alert == true
	view.band.Visible, view.line.Visible, view.text.Visible = not view.alert, not view.alert, not view.alert
	view.pill.Visible = view.alert
	for _, flag in view.flags do
		flag.Visible = msg.flags == true and not view.alert
	end
	if view.art then
		view.art:Destroy()
		view.art = nil
	end
	local size = item.kind.size
	if not view.alert then
		local display = size >= 24
		view.text.FontFace = display and K.DISPLAY or K.BODY_BOLD
		view.text.TextSize = math.floor(math.min(size, size * view.room / widthOf(msg.text, size, display and 0.47 or 0.55)))
		view.text.Text = msg.text
		view.text.TextColor3 = msg.color or K.CREAM
		view.line.BackgroundColor3 = msg.color or K.BRASS
		return
	end
	local color = msg.color or K.CORAL
	view.pill.BackgroundColor3 = color
	local left, right = 18, 18
	if msg.icon then
		left = 48
		local at, box = UDim2.new(0, 27, 0.5, 0), UDim2.fromOffset(28, 28)
		if Gadgets.byId[msg.icon] then
			view.art = GadgetIcons.draw(view.pill, msg.icon, box, at, K.CREAM, color)
		else
			view.art = HudKit.icon(view.pill, msg.icon, box, at, K.CREAM, color)
		end
	end
	view.cap.Visible = msg.cap ~= nil
	view.cap.Text = msg.cap or ""
	if msg.cap then
		right = 42
	end
	local room = view.room - left - right -- "<rival>'s <gadget> got you" is long: smaller, never cut
	local words = widthOf(msg.text, size, 0.5)
	if words > room then
		size, words = math.floor(size * room / words), room
	end
	view.pill.Size = UDim2.fromOffset(left + words + right, 36)
	view.pillText.Position = UDim2.fromOffset(left, 0)
	view.pillText.Size = UDim2.new(1, -left - right, 1, -2)
	view.pillText.TextXAlignment = CENTER
	view.pillText.TextTruncate = Enum.TextTruncate.AtEnd
	view.pillText.TextSize = size
	view.pillText.Text = msg.text
end

local IN, OUT = Enum.EasingDirection.In, Enum.EasingDirection.Out
local QUAD, BACK = Enum.EasingStyle.Quad, Enum.EasingStyle.Back
local T = HudKit.T

local function enter(view: View, item: Item)
	view.turn += 1
	dress(view, item)
	view.body.Visible = true
	-- it drops in under the clock, and rises in from below
	view.body.Position = UDim2.new(0.5, 0, 0.5, view == top and -12 or 12)
	HudKit.ease(view.body, T.enter, BACK, OUT, { Position = UDim2.fromScale(0.5, 0.5) })
	if view.alert then
		HudKit.punch(view.pillScale, 0.6, 0.16) -- it has to be read at once
		view.scale.Scale = 1
		return
	end
	HudKit.punch(view.scale, item.kind.rank >= 3.5 and 1.35 or 1.12)
	view.band.BackgroundTransparency, view.line.BackgroundTransparency = 1, 1
	view.text.TextTransparency, view.text.TextStrokeTransparency = 1, 1
	K.tween(view.band, T.quick, { BackgroundTransparency = 0 })
	K.tween(view.line, T.quick, { BackgroundTransparency = 0 })
	K.tween(view.text, T.quick, { TextTransparency = 0, TextStrokeTransparency = 0.6 })
	for _, scale in view.flagScales do
		HudKit.punch(scale, 0)
	end
end

local function exit(view: View)
	view.turn += 1
	local mine = view.turn
	if view.alert then
		HudKit.ease(view.pillScale, T.leave, BACK, IN, { Scale = 0 })
	else
		K.tween(view.band, T.leave, { BackgroundTransparency = 1 })
		K.tween(view.line, T.leave, { BackgroundTransparency = 1 })
		K.tween(view.text, T.leave, { TextTransparency = 1, TextStrokeTransparency = 1 })
		HudKit.ease(view.body, T.leave, QUAD, IN, { Position = UDim2.new(0.5, 0, 0.5, view == top and -8 or 8) })
		for _, scale in view.flagScales do
			HudKit.ease(scale, T.leave, QUAD, IN, { Scale = 0 })
		end
	end
	task.delay(T.leave, function()
		if view.turn == mine then
			view.body.Visible = false
		end
	end)
end

-- ============ who is next ============
local function show(item: Item, now: number)
	showing = item
	item.shownAt = now
	item.endsAt = now + (item.msg.seconds or item.kind.stays)
	lastOf[item.msg.kind] = now
	local view = viewOf(item.msg)
	local other = view == top and low or top
	if other.body.Visible then
		exit(other)
	end
	enter(view, item)
end

local function leave(now: number)
	local item = showing
	if not item then
		return
	end
	showing = nil
	freeAt = now + T.leave + GAP
	for _, view in { top, low } do
		if view.body.Visible then
			exit(view)
		end
	end
	if item.msg.done then
		item.msg.done(now - item.shownAt)
	end
end

local function step()
	local now = os.clock()
	local best = nil :: Item?
	for i = #waiting, 1, -1 do
		local item = waiting[i]
		if now > item.till or (item.msg.when and not item.msg.when()) then
			table.remove(waiting, i)
		elseif not best or item.kind.rank >= (best :: Item).kind.rank then -- the older of two equals
			best = item
		end
	end
	local held = now < heldUntil and COUNT_RANK or 0
	local current = showing
	if current then
		local rank = current.kind.rank
		local over = now >= current.endsAt or rank < held or (current.msg.when ~= nil and not current.msg.when())
		if best and not over then
			over = best.kind.rank > rank or (best.kind.rank == rank and now - current.shownAt >= MIN_SHOW)
		end
		if not over then
			return
		end
		leave(now)
		if current.endsAt == math.huge then
			table.insert(waiting, current) -- still true: it comes back afterwards
		elseif rank < held and now - current.shownAt < MIN_SHOW then
			current.till = heldUntil + 1 -- "PERFECT LAUNCH!" is said just before GO!
			table.insert(waiting, current)
		end
	end
	-- nothing starts behind the shutters (Transitions)
	if best and not player:GetAttribute("Covered") and best.kind.rank > held and (now >= freeAt or best.kind.rank >= URGENT) then
		local at = table.find(waiting, best)
		if at then
			table.remove(waiting, at)
		end
		show(best, now)
	end
end
RunService.Heartbeat:Connect(function()
	if showing or #waiting > 0 then
		step()
	end
end)

-- ============ for everyone else ============
function Director.say(msg: Message)
	local kind = KINDS[msg.kind]
	local key = msg.key or msg.text
	local now = os.clock()
	local item: Item = { msg = msg, kind = kind, key = key, till = now + kind.wait, shownAt = 0, endsAt = 0 }
	local current = showing
	if current and current.key == key then
		if current.kind.rank > kind.rank then
			return -- "you're in the lead" says more than "past Rosa"
		end
		showing = nil
		show(item, now) -- the same subject: new words in the same place
		return
	end
	for i, other in waiting do
		if other.key == key then
			if other.kind.rank <= kind.rank then
				waiting[i] = item
			end
			return
		end
	end
	if kind.gap and now - (lastOf[msg.kind] or 0) < kind.gap then
		return
	end
	table.insert(waiting, item)
	step()
end

function Director.cancel(key: string)
	for i = #waiting, 1, -1 do
		if waiting[i].key == key then
			table.remove(waiting, i)
		end
	end
	if showing and showing.key == key then
		leave(os.clock())
	end
end

function Director.clear()
	table.clear(waiting)
	heldUntil = 0
	leave(os.clock())
end

-- keeps the stage empty for the countdown (an attack still gets through)
function Director.hold(seconds: number)
	heldUntil = os.clock() + seconds
	step()
end

function Director.has(key: string): boolean
	if showing and showing.key == key then
		return true
	end
	for _, item in waiting do
		if item.key == key then
			return true
		end
	end
	return false
end

-- News for a toast. True if it was taken: on the road it waits its turn here instead.
function Director.toast(text: string): boolean
	if racing then
		Director.say({ kind = "info", text = text })
	end
	return racing
end

Bus.on("launch", function()
	racing = true
end)
for _, event in { "reset", "finished" } do
	Bus.on(event, function()
		racing = false
		Director.clear()
	end)
end

return Director
