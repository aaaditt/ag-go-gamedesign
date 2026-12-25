--!strict
-- Draws what belongs to our own heat: the rivals, cogs, crates and gates. The server only
-- sends numbers, so nobody sees (or pays for) anyone else's race. Players in other
-- heats on the same course show up as faint ghosts.
--
-- A rival is a distance along the road plus a mood (stalled, boosting, slipping...). Where
-- it sits across the road, how it leans, what it shouts and how it takes a hit are all
-- made up here, from its character. RigMotion does the acting: this only sets `Mood`.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Config = require(Shared:WaitForChild("GameConfig"))
local Grid = require(Shared:WaitForChild("Grid"))
local Company = require(Shared:WaitForChild("Company"))
local Course = require(Shared:WaitForChild("Course"))
local K = require(Shared:WaitForChild("UIKit"))
local KartModel = require(Shared:WaitForChild("KartModel"))
local Quality = require(Shared:WaitForChild("Quality"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local RoadRun = require(Shared:WaitForChild("RoadRun"))
local Hazards = require(Shared:WaitForChild("Hazards"))
local MaskModel = require(Shared:WaitForChild("MaskModel"))
local Masks = require(Shared:WaitForChild("Masks"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local function folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end
-- Bots holds one "Rival_<n>" per rival: a bare Chassis for effects and sounds to hang on.
-- The rig you see is in Bodies, where it can be swapped for a lighter one.
local botsFolder = folder("Bots", workspace)
local bodiesFolder = folder("Bodies", botsFolder)
local propsFolder = folder("ModeProps", workspace)

local fancy = true
Quality.watch(function(on: boolean)
	fancy = on
end)

-- ============ characters ============
type Character = {
	weave: number, -- studs of wandering
	sway: number, -- how quickly it wanders
	cut: number, -- how hard it takes the inside of a corner
	slide: number, -- how far the tail hangs out in one
	horn: number, -- pitch
	pass: string, -- said when it gets past you
	passed: string, -- when you get past it
	hit: string,
	gloats: string, -- the mood for getting past you
	takes: string, -- and for being passed
}
local function character(weave: number, sway: number, cut: number, slide: number, horn: number, pass: string, passed: string, hit: string, gloats: string, takes: string): Character
	return { weave = weave, sway = sway, cut = cut, slide = slide, horn = horn, pass = pass, passed = passed, hit = hit, gloats = gloats, takes = takes }
end
local CHARACTERS: { [string]: Character } = {
	odette = character(2.5, 1, 8, 0.4, 1, "Excuse me, dear!", "Well driven!", "Oh, my hat!", "wave", "wave"),
	bram = character(4.5, 0.7, 5, 0.3, 0.85, "Buzz off!", "Hey, wait!", "My bees!", "punch", "anger"),
	junia = character(1, 1.2, 12, 0.2, 1.2, "Right on time.", "You're early!", "My springs!", "glee", "shock"),
	corvin = character(3.5, 0.8, 8, 0.6, 0.95, "Mind the pots!", "Steady on!", "That'll crack!", "punch", "wave"),
	sabela = character(4, 1.6, 13, 0.7, 1.25, "Watch my line!", "Nice line!", "Whoa, balance!", "punch", "glee"),
	dunstan = character(1.5, 0.5, 4, 0.2, 0.7, "Coming through!", "You little pebble!", "Hmph!", "punch", "anger"),
	ingrid = character(2.5, 1.1, 9, 0.4, 1.1, "Follow my light!", "Bright spark!", "Lights out!", "wave", "shock"),
	tobias = character(3, 0.7, 7, 0.9, 0.8, "Cool runnings!", "Brr, quick!", "Slipping!", "glee", "shock"),
	maren = character(2, 0.6, 11, 0.3, 1.05, "It was in the stars.", "A shooting star!", "I saw stars!", "glee", "wave"),
	calla = character(3, 1.3, 10, 0.5, 1.2, "Handle with care!", "Smooth!", "Don't shatter me!", "punch", "glee"),
	ferro = character(5, 1.8, 13, 1, 1.15, "Like lightning!", "Ha! Again!", "What a jolt!", "punch", "anger"),
	wren = character(0.8, 0.8, 13, 0.4, 0.9, "Keep up.", "Impressive.", "How dare you!", "wave", "anger"),
}

-- ============ name plates ============
type Fading = { item: any, prop: string, base: number }
local TAG_FULL, TAG_GONE = 80, 230 -- studs: solid up to one, invisible from the other
local TAG_W, TAG_H, PLATE_H = 176, 78, 38 -- pixels; a plate needs PLATE_H to itself

local function makeTag(name: string, color: Color3, root: BasePart, nemesis: boolean): (BillboardGui, { Fading }, Frame, TextLabel)
	local tag = K.new("BillboardGui", {
		Name = "Tag",
		Size = UDim2.fromOffset(TAG_W, TAG_H),
		StudsOffsetWorldSpace = Vector3.new(0, 13, 0),
		LightInfluence = 0,
		MaxDistance = TAG_GONE + 20,
		Adornee = root,
	}, nil) :: BillboardGui
	local plate = K.frame(tag, UDim2.new(1, 0, 0, 34), UDim2.new(0, 0, 1, -36), K.INK, 17)
	plate.BackgroundTransparency = 0.18
	-- a small portrait on a disc of the rival's paint
	local rival = Rivals.byName[name]
	local look = rival and rival.look
	local skin = look and look.skin or Color3.fromRGB(226, 176, 138)
	local hat = look and (look.hat == "none" and look.hairColor or look.hatColor) or K.INK3
	local disc = K.shape(plate, 17, 17, 34, 34, color, 17)
	K.shape(disc, 17, 27, 20, 8, look and look.coat or K.INK3, 4)
	K.shape(disc, 17, 18, 17, 17, skin, 9)
	K.shape(disc, 17, 10, 18, 7, hat, 3)
	K.shape(disc, 17, 13, 24, 3, hat, 2)
	for _, x in { 13, 21 } do
		K.shape(disc, x, 18, 4, 4, K.INK, 2)
	end
	local edge = nemesis and K.new("UIStroke", { Color = K.CORAL, Thickness = 3 }, plate) or nil -- the one to beat
	K.text(plate, name, 19, { TextColor3 = nemesis and K.BRASS or K.CREAM, Position = UDim2.fromOffset(42, 0), Size = UDim2.new(1, -50, 1, -2), FontFace = K.DISPLAY, TextTruncate = Enum.TextTruncate.AtEnd })

	local fading: { Fading } = {}
	if edge then
		table.insert(fading, { item = edge, prop = "Transparency", base = 0 })
	end
	for _, item in tag:GetDescendants() do
		if item:IsA("TextLabel") then
			table.insert(fading, { item = item, prop = "TextTransparency", base = 0 })
		elseif item:IsA("Frame") then
			table.insert(fading, { item = item, prop = "BackgroundTransparency", base = item.BackgroundTransparency })
		end
	end

	-- what they shout, above the plate
	local bubble = K.frame(tag, UDim2.new(1, 0, 0, 34), UDim2.new(), K.CREAM, 10)
	bubble.Visible = false
	local words = K.text(bubble, "", 18, { Size = UDim2.fromScale(1, 1), FontFace = K.BODY_BOLD, TextColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center })
	tag.Parent = root
	return tag, fading, bubble, words
end

-- ============ rivals ============
local STALLED, SLOWED, BOOSTING, SLIPPING, BESIDE, BLOCKING, MASKED = 1, 2, 4, 8, 16, 32, 64 -- the server's moods
local MASK_LIFT = 6 -- studs a hop or a float takes a rival off the road: only to look at
type Rival = {
	name: string,
	nemesis: boolean,
	cover: number, -- the side of the road it is keeping shut
	coverUntil: number,
	trickAt: number,
	trickWay: number, -- 0 a front flip, or a roll to that side
	color: Color3,
	who: Character,
	mask: Masks.MaskDef?,
	maskLit: boolean, -- it is using it
	rise: number, -- studs off the road because of it
	root: BasePart,
	holder: Model,
	light: Model, -- always there
	full: Model?, -- made the first time it comes close
	shownBody: Model,
	fading: { Fading },
	tag: BillboardGui,
	tagClear: number,
	bubble: Frame,
	words: TextLabel,
	horn: Sound?,
	slot: Vector3, -- place on the start grid
	lane: number, -- studs right of the centre line once under way
	across: number, -- and right now
	drift: number, -- studs/s sideways, smoothed
	turn: number, -- how much the road bends here, + to the left
	hidden: boolean,
	veil: number, -- how far faded out: 1 is gone
	mood: number,
	hitAt: number,
	spun: boolean,
	shown: number, -- distance drawn
	target: number, -- last distance the server sent
	speed: number,
	ahead: boolean?, -- of us
	passedAt: number,
	push: number, -- studs/s sideways from a bump, dying away
	bumpedAt: number,
	bargeAt: number, -- when the rough ones next lean on you
	nose: number, -- pitch, eased
	feeling: string?, -- the Mood its rig is showing
	feltUntil: number, -- a passing mood lasts to here
	idleUntil: number, -- on the grid: until it does something else
	home: number, -- its place at the finish; 0 = still driving
	away: number, -- studs from the camera
	rank: number, -- how it sorts for a name plate
	plate: boolean, -- has one of the few
	screenX: number,
	screenY: number, -- where its plate goes, in pixels
	lift: number, -- how far it is pushed up to clear a nearer one
	lifted: number,
}
local bots: { Rival } = {}
local runs: { RoadRun.Run } = {} -- the stacks on this course
local hazards: { Hazards.Placed } = {}
local forks: { RaceLine.Fork } = {}
local jumps: { number } = {} -- where the road ends in a ramp
local heatId = 0
local gridKey = ""
local line: SplineUtil.Spline? = nil
local lastStamp, lastArrival = 0, 0
local gridToken = 0
local PAD_HALF = 25 -- the server counts them home at the finish pad's near edge
local homeCount = 0 -- how many are over the line

local function makeBody(name: string, color: Color3, detail: boolean): Model
	local model = Instance.new("Model")
	model.Name = "Body"
	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Vector3.new(6, 2, 9)
	chassis.Anchored = true
	chassis.CanCollide, chassis.CanQuery, chassis.CanTouch = false, false, false
	chassis.Parent = model
	model.PrimaryPart = chassis
	model:SetAttribute("Carried", true) -- we move the chassis; RigMotion brings the rest
	local rival = Rivals.byName[name]
	KartModel.Build(model, chassis, { loadout = rival and rival.rig or {}, paint = color, driver = true, who = name, detail = detail }, false)
	return model
end

-- the glow is on the mask it is wearing; MaskFx, told once, does the rest
local function lightMask(bot: Rival, on: boolean)
	if not bot.mask or bot.maskLit == on then
		return
	end
	bot.maskLit = on
	MaskModel.light(bot.shownBody, on)
	Bus.fire("rivalMask", bot.root, bot.mask.id, on)
end

-- back to the grid
local function lineUp(bot: Rival, slot: Vector3)
	bot.slot = slot
	bot.across, bot.drift, bot.turn = slot.X, 0, 0
	bot.mood, bot.hitAt, bot.spun = 0, 0, false
	bot.shown, bot.target, bot.speed = -slot.Z, -slot.Z, 0
	bot.ahead, bot.passedAt = nil, 0
	bot.push, bot.bumpedAt, bot.bargeAt = 0, 0, os.clock() + 8 + math.random() * 8
	bot.nose, bot.feltUntil, bot.idleUntil, bot.home = 0, 0, 0, 0
	bot.cover, bot.coverUntil, bot.trickAt = 0, 0, 0
	bot.rise = 0
	homeCount = 0
	bot.bubble.Visible = false
	lightMask(bot, false)
end

local function makeBot(i: number, count: number, slot: Vector3, name: string, color: Color3, nemesis: boolean): Rival
	local holder = Instance.new("Model")
	holder.Name = "Rival_" .. i
	local root = Instance.new("Part")
	root.Name = "Chassis"
	root.Size = Vector3.new(6, 2, 9)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide, root.CanQuery, root.CanTouch, root.CastShadow = false, false, false, false
	root.Parent = holder
	holder.PrimaryPart = root
	local tag, fading, bubble, words = makeTag(name, color, root, nemesis)
	holder.Parent = botsFolder
	local light = makeBody(name, color, false)
	light.Parent = bodiesFolder
	local rival = Rivals.byName[name]
	local bot: Rival = {
		name = name,
		nemesis = nemesis,
		cover = 0,
		coverUntil = 0,
		trickAt = 0,
		trickWay = 0,
		color = color,
		who = CHARACTERS[rival and rival.id or ""] or CHARACTERS.odette,
		mask = rival and Masks.byId[Masks.OF_RIVAL[rival.id] or ""] or nil,
		maskLit = false,
		rise = 0,
		root = root,
		holder = holder,
		light = light,
		full = nil,
		shownBody = light,
		fading = fading,
		tag = tag,
		tagClear = 0,
		nose = 0,
		feeling = nil,
		feltUntil = 0,
		idleUntil = 0,
		home = 0,
		away = 0,
		rank = 0,
		plate = false,
		screenX = 0,
		screenY = 0,
		lift = 0,
		lifted = 0,
		bubble = bubble,
		words = words,
		horn = nil,
		slot = slot,
		lane = (i - (count + 1) / 2) * 5.6,
		across = 0,
		drift = 0,
		turn = 0,
		hidden = false,
		veil = 0,
		mood = 0,
		hitAt = 0,
		spun = false,
		shown = 0,
		target = 0,
		speed = 0,
		ahead = nil,
		passedAt = 0,
		push = 0,
		bumpedAt = 0,
		bargeAt = 0,
	}
	lineUp(bot, slot)
	return bot
end

local function has(bot: Rival, mood: number): boolean
	return bit32.band(bot.mood, mood) ~= 0
end

-- ============ moods ============
local function show(bot: Rival, mood: string?)
	if bot.feeling ~= mood then
		bot.feeling = mood
		bot.shownBody:SetAttribute("Mood", mood)
	end
end
-- a mood that passes; what the race is doing to it takes over again afterwards
local function feel(bot: Rival, mood: string, seconds: number)
	bot.feltUntil = os.clock() + seconds
	show(bot, mood)
end

local function moodNow(bot: Rival, now: number): string?
	local l = line
	if has(bot, STALLED) then
		return "dizzy"
	elseif now < bot.feltUntil then
		return bot.feeling
	elseif bot.home > 0 then
		return bot.home <= 3 and "cheer" or "sad"
	elseif bot.shown <= 0 and bot.speed < 1 then -- on the grid: wave, rev, wait
		if now > bot.idleUntil then
			local roll = math.random()
			bot.idleUntil = now + 1.2 + math.random() * 1.6
			if bot.feeling == "wave" or bot.feeling == "rev" or roll > 0.75 then
				return nil
			end
			return roll < 0.35 and "wave" or "rev"
		end
		return bot.feeling
	elseif has(bot, SLIPPING) then
		return "shock"
	elseif has(bot, SLOWED) then
		return "effort"
	elseif has(bot, BOOSTING) then
		return "glee"
	elseif l and bot.shown > l.total * 0.85 then
		return "effort"
	end
	return nil -- RigMotion's own idea: calm, or working at a bend
end

-- Rigs touch: both are pushed apart, both lose a little, and everybody hears about it.
-- Only sideways: a rival's distance down the road belongs to the server.
local ROOM = 8 -- studs between centres that a rival tries to keep
local TOUCH = 6.6 -- and where paint meets paint
local BUMP_EVERY = 0.8
local BARGE_FOR = 1.1
local TRICK_TIME = 0.7
local TRICKSTERS = 0.6 -- of the rivals who take off
local bump: (bot: Rival, road: CFrame, side: number) -> ()

local MARGIN = 7 -- studs from the edge of the road a rival keeps within
local function pose(bot: Rival, i: number, dt: number, now: number, mine: Vector3?)
	local l = line
	if not l then
		return
	end
	local who = bot.who
	local d = math.clamp(bot.shown, 0, l.total)
	local road = RaceLine.frameAt(l, d)
	local ahead = l:TangentAt(math.min(d + 35, l.total - 5))
	local EDGE = l:HalfAt(d) - MARGIN
	local fork, fd, which = RaceLine.forkAt(forks, d)
	local curl = l:CurlAt(d)
	local turnedOff = fork ~= nil and (i * 3 + which * 2) % 5 < 2 -- two or three of the seven take each shortcut
	if fork and turnedOff then
		road = RaceLine.frameAt(fork.line, fd)
		ahead = fork.line:TangentAt(math.min(fd + 35, fork.line.total - 5))
		EDGE = fork.line:HalfAt(fd) - MARGIN
	end
	local ease = 1 - math.exp(-4 * dt)
	bot.turn += (road.LookVector:Cross(ahead):Dot(road.UpVector) - bot.turn) * ease

	-- off the grid in line, over to a lane, wandering, and to the inside of each corner
	local underWay = math.clamp(d / 220, 0, 1)
	local want = bot.lane + math.sin(d / 95 * who.sway + i * 2.3) * who.weave - bot.turn * who.cut
	want = math.clamp(bot.slot.X + (want - bot.slot.X) * underWay, -EDGE - 1, EDGE + 1)
	local gap = not turnedOff and RoadRun.laneAt(runs, d, 90) -- through the open lane, not three abreast
	if gap then
		want = gap + (i % 3 - 1) * 5
	end
	if curl > 0.02 then -- up the walls of a pipe, each their own way
		want += math.sin(d / 80 + i * 2.1) * EDGE * 0.7
	end
	local at = mine and road:PointToObjectSpace(mine)
	if at and underWay == 1 and curl == 0 and has(bot, BLOCKING) and math.abs(at.Y) < 12 and at.Z > 8 and at.Z < 45 then
		-- shuts your side of the road, holds it, then looks again: go the other way
		if now > bot.coverUntil then
			bot.coverUntil = now + (bot.nemesis and 1.3 or 1.9)
			bot.cover = math.clamp(at.X, -EDGE, EDGE)
		end
		want = bot.cover
	end
	if underWay == 1 then -- where the next moving thing won't be, each as near its own lane as it can
		local onFork = fork and turnedOff
		want = Hazards.steer(hazards, onFork and fd or d, bot.speed, workspace:GetServerTimeNow(), bot.lane, 110, onFork and which or 0) or want
	end
	if at and underWay == 1 and curl == 0 then -- give the player room instead of driving through them
		local side = bot.across - at.X
		local level = math.abs(at.Y) < 12
		if level and math.abs(at.Z) < 15 and math.abs(side) < ROOM + 1 then
			want = at.X + (side >= 0 and ROOM or -ROOM)
			if math.abs(want) > EDGE then -- no room by the rail: the other side
				want = at.X - (side >= 0 and ROOM or -ROOM)
			end
		end
		if level and math.abs(at.Z) < 7 and math.abs(side) < 16 and (who.gloats == "punch" or has(bot, BESIDE)) and now > bot.bargeAt then
			-- the rough ones come across at you now and then
			want = at.X
			if now > bot.bargeAt + BARGE_FOR then
				bot.bargeAt = now + 9 + math.random() * 8
			end
		end
		if level and math.abs(at.Z) < 8 and math.abs(side) < TOUCH and bot.rise < MASK_LIFT / 2 and now - bot.bumpedAt > BUMP_EVERY then
			bump(bot, road, side >= 0 and 1 or -1)
		end
	end
	for n, other in bots do -- and each other
		local side = bot.across - other.across
		if n ~= i and underWay == 1 and math.abs(bot.shown - other.shown) < 10 and math.abs(side) < ROOM then
			want += ((side > 0 or (side == 0 and i > n)) and 1 or -1) * (ROOM - math.abs(side))
		end
	end
	want = math.clamp(want, -EDGE - 1, EDGE + 1)
	bot.across = math.clamp(bot.across + bot.push * dt, -EDGE - 1, EDGE + 1)
	bot.push *= math.exp(-5 * dt)
	local before = bot.across
	bot.across += (want - bot.across) * (1 - math.exp(-3 * dt))
	if dt > 0 then
		bot.drift += ((bot.across - before) / dt - bot.drift) * ease
	end

	-- nose where it is going, tail out in corners, leaning with the bend
	local yaw = math.clamp(-bot.drift / math.max(bot.speed, 25), -0.35, 0.35) + bot.turn * who.slide * 0.8
	local roll = math.clamp(bot.turn * 0.22 - bot.drift * 0.006, -0.16, 0.16)
	local pitch, hop, shake = 0, 0, 0
	if has(bot, STALLED) then
		shake = math.sin(now * 55) * 0.12
	elseif has(bot, SLOWED) then
		yaw += math.sin(now * 7) * 0.14
	elseif has(bot, SLIPPING) then
		yaw += math.sin(now * 13) * 0.32
	elseif has(bot, BOOSTING) then
		pitch = 0.07
	end
	local since = now - bot.hitAt
	if since < 0.8 then
		hop = math.sin(math.min(since / 0.55, 1) * math.pi) * 3.4
		roll += math.sin(since * 22) * 0.22 * (1 - since / 0.8)
		if bot.spun then -- shoved: once right round
			yaw += (1 - (1 - since / 0.8) ^ 2) * 2 * math.pi
		end
	end
	local spin = 0
	local flown = (now - bot.trickAt) / TRICK_TIME
	if flown < 1 then -- off a ramp: once right over
		local turn = (1 - (1 - flown) ^ 2) * 2 * math.pi
		hop += math.sin(flown * math.pi) * 4
		spin = bot.trickWay == 0 and -turn or 0
		roll += bot.trickWay * turn
	end
	-- a hop or a float: up off the road and gently back, never up into a loop or a pipe
	local mask = bot.mask
	local flies = mask and (mask.move.kind == "hop" or mask.move.kind == "float")
	local up = flies and has(bot, MASKED) and curl == 0 and road.UpVector.Y > 0.8
	bot.rise += ((up and MASK_LIFT or 0) - bot.rise) * (1 - math.exp(-(up and 5 or 4) * dt))
	hop += bot.rise
	bot.nose += (pitch - bot.nose) * (1 - math.exp(-9 * dt))
	local cf = RaceLine.across(road, bot.across + shake, curl) * CFrame.new(0, 1 + hop, math.max(-bot.shown, 0)) * CFrame.Angles(bot.nose + spin, yaw, roll)
	bot.root.CFrame = cf
	local chassis = bot.shownBody.PrimaryPart
	if chassis then
		chassis.CFrame = cf
	end
end

local function clearBots()
	for _, bot in bots do
		bot.holder:Destroy()
		bot.light:Destroy()
		if bot.full then
			bot.full:Destroy()
		end
	end
	table.clear(bots)
	gridKey = ""
end

local gridRemote = remotes:WaitForChild("BotGrid") :: RemoteEvent
gridRemote.OnClientEvent:Connect(function(id: number, courseId: string, looks: { { name: string, color: Color3, nemesis: boolean? } }, first: number)
	gridToken += 1
	local mine = gridToken
	heatId = id
	lastStamp = 0
	local key = courseId
	for _, look in looks do
		key ..= "|" .. look.name
	end
	if #looks > 0 and key == gridKey then
		-- the same rivals again (every launch lays the grid out afresh): keep their rigs
		for i, bot in bots do
			lineUp(bot, Grid.slot(first + i))
			pose(bot, i, 0, os.clock(), nil)
		end
		return
	end
	clearBots()
	line = nil
	if courseId == "" then
		return
	end
	local track = Course.waitFor(courseId, 20)
	if gridToken ~= mine or not track then
		return -- replaced while the course was arriving
	end
	line = RaceLine.fromTrack(track)
	forks = RaceLine.forksOf(track, line)
	runs = track and line and RoadRun.of(track, line, track.Name) or {}
	table.clear(jumps)
	for _, p in track:GetChildren() do
		if line and p:IsA("BasePart") and p.Name == "GapMarker" then
			table.insert(jumps, line:NearestDist(p.Position) - ((p:GetAttribute("Length") :: number?) or 40) / 2)
		end
	end
	hazards = track and line and Hazards.of(track, line, track.Name) or {}
	for i, look in looks do
		bots[i] = makeBot(i, #looks, Grid.slot(first + i), look.name, look.color, look.nemesis == true)
		pose(bots[i], i, 0, os.clock(), nil)
	end
	gridKey = key
end)

local stateRemote = remotes:WaitForChild("BotState") :: UnreliableRemoteEvent
stateRemote.OnClientEvent:Connect(function(id: number, stamp: number, dists: { number }, moods: { number })
	if id ~= heatId or stamp <= lastStamp then -- another heat, or out of order
		return
	end
	local gap = stamp - lastStamp
	for i, bot in bots do
		local d = dists[i]
		if not d then
			continue
		end
		local moved = d - bot.target
		if lastStamp == 0 or math.abs(moved) > 60 then
			bot.shown, bot.speed = d, 0 -- lined up again, or a long silence: no gliding
		else
			bot.speed = math.max(moved / math.max(gap, 0.01), 0)
		end
		if lastStamp ~= 0 and moved > 0 and moved < 60 then
			for _, ramp in jumps do
				if bot.target < ramp and d >= ramp and math.random() < TRICKSTERS then
					bot.trickAt, bot.trickWay = os.clock(), math.random(-1, 1)
				end
			end
		end
		bot.target = d
		local beside = has(bot, BESIDE)
		bot.mood = moods[i] or 0
		lightMask(bot, has(bot, MASKED))
		if has(bot, BESIDE) and not beside and (bot.nemesis or bot.who.gloats == "punch") and os.clock() - bot.bumpedAt > 6 then
			bot.bargeAt = os.clock() + 0.5 -- first alongside, then across at you
		end
	end
	lastStamp, lastArrival = stamp, os.clock()
end)

local racing = false

-- ============ what they say ============
-- mostly RigMotion's marks and a honk: words are the exception, so they stay funny
local SPEAK_WITHIN = 150
local WORDY = 0.35
local quietUntil = 0
-- a noise from the seat: the same few takes, each rival at their own pitch
local cries: { [Rival]: Sound } = {}
local function cry(bot: Rival, kind: string)
	local cam = workspace.CurrentCamera
	if not cam or (cam.CFrame.Position - bot.root.Position).Magnitude > SPEAK_WITHIN then
		return
	end
	local s = cries[bot]
	if not (s and s.Parent) then
		s = K.new("Sound", {
			Volume = Config.rivalVoice.volume,
			RollOffMinDistance = 25,
			RollOffMaxDistance = 170,
			SoundGroup = SoundService:FindFirstChild("Effects"),
		}, bot.root) :: Sound
		cries[bot] = s :: Sound
		bot.root.Destroying:Once(function()
			cries[bot] = nil
		end)
	end
	local voice = s :: Sound
	local set = Config.rivalVoice :: any
	local takes = set[kind] or set[kind .. (bot.who.horn >= 1 and "High" or "Low")]
	voice.SoundId = "rbxassetid://" .. tostring(takes[math.random(#takes)])
	voice.PlaybackSpeed = math.clamp(bot.who.horn, 0.85, 1.2) * (0.96 + math.random() * 0.08)
	voice:Play()
end
local function say(bot: Rival, text: string, honk: boolean, sure: boolean?)
	local cam = workspace.CurrentCamera
	local now = os.clock()
	if now < quietUntil or not cam or (cam.CFrame.Position - bot.root.Position).Magnitude > SPEAK_WITHIN then
		return
	end
	quietUntil = now + 2.5
	if sure or math.random() < (bot.nemesis and 0.7 or WORDY) then
		bot.words.Text = text
		bot.bubble.Visible = true
		task.delay(1.6, function()
			if bot.words.Text == text then
				bot.bubble.Visible = false
			end
		end)
	end
	if honk then
		local s = bot.horn
		if not s then
			s = K.new("Sound", {
				SoundId = "rbxassetid://" .. tostring(Config.horn[1]),
				Volume = Config.horn[2] * 0.6,
				PlaybackSpeed = bot.who.horn,
				RollOffMinDistance = 30,
				RollOffMaxDistance = 220,
				SoundGroup = SoundService:FindFirstChild("Effects"),
			}, bot.root)
			bot.horn = s
		end
		(s :: Sound):Play()
	end
end

function bump(bot: Rival, road: CFrame, side: number)
	if not racing or has(bot, STALLED) then
		return
	end
	local now = os.clock()
	bot.bumpedAt, bot.bargeAt = now, now + 9 + math.random() * 8
	bot.push = side * 24
	feel(bot, bot.who.takes == "anger" and "anger" or "shock", 1)
	cry(bot, bot.who.takes == "anger" and "grumble" or "yelp")
	local away = -side * road.RightVector
	Bus.fire("bump", away, bot.root.Position + away * 3)
end

local SHOVES = { clapper = true, popper = true }
local fxRemote = remotes:WaitForChild("GadgetFx") :: RemoteEvent
fxRemote.OnClientEvent:Connect(function(fx: { [string]: any })
	if fx.action == "struck" and type(fx.who) == "string" and fx.who:sub(1, 1) == "b" then
		local bot = bots[tonumber(fx.who:sub(2)) or 0]
		if bot then
			bot.hitAt = os.clock()
			bot.spun = SHOVES[fx.gadgetId] == true
			feel(bot, bot.spun and "dizzy" or "shock", bot.spun and 1.5 or 0.8)
			cry(bot, "yelp")
			say(bot, bot.who.hit, false)
		end
	end
end)

-- ============ getting past each other ============
local launchedAt = 0
local myHint: number? = nil
local mateHints: { [Player]: number } = {}
Bus.on("launch", function()
	racing, launchedAt, myHint = true, os.clock(), nil
	Company.racing = true
	table.clear(mateHints)
	table.clear(Company.near)
end)
for _, event in { "reset", "finished" } do
	Bus.on(event, function()
		racing, Company.racing = false, false
	end)
end
Bus.on("finished", function()
	homeCount += 1
end)

-- the nemesis has something to say about it
local function taunt(kind: string)
	for _, bot in bots do
		local rival = bot.nemesis and Rivals.byName[bot.name]
		if rival then
			say(bot, (rival.duel :: any)[kind], kind ~= "start", true)
		end
	end
end
Bus.on("launch", function()
	task.delay(2.5, function()
		if racing then
			taunt("start")
		end
	end)
end)
Bus.on("finalStretch", function()
	taunt("final")
end)
Bus.on("rivalClose", function(name: string)
	local rival = Rivals.byName[name]
	for _, bot in bots do
		if rival and bot.nemesis and bot.name == name then
			feel(bot, "glee", 1)
			say(bot, rival.duel.close, false)
		end
	end
end)

local CLEAR = 6 -- studs in front before it counts, so running level doesn't flicker
local SAME_AGAIN, ANYONE = 6, 1.5 -- seconds before the same rival, or any, is news again
local newsAt = 0
local function watchPasses(l: SplineUtil.Spline, at: Vector3, now: number)
	local mine, hint = l:NearestDist(at, myHint)
	if (l.samples[hint] - at).Magnitude > 150 then
		mine, hint = l:NearestDist(at) -- put back a long way off: look everywhere
	end
	myHint = hint
	local near = Company.near
	table.clear(near)
	Company.dist, Company.total = mine, l.total
	local road = RaceLine.frameAt(l, mine)
	local function note(key: any, name: string, nemesis: boolean, dist: number, root: BasePart)
		local off = root.Position - at
		table.insert(near, { key = key, name = name, nemesis = nemesis, gap = dist - mine, side = off:Dot(road.RightVector), level = math.abs(off:Dot(road.UpVector)) < 14, root = root })
	end
	for _, bot in bots do
		note(bot, bot.name, bot.nemesis, bot.shown, bot.root)
	end
	for _, other in Players:GetPlayers() do
		if other ~= player and player:GetAttribute("InGroupRace") and other:GetAttribute("HeatId") == player:GetAttribute("HeatId") then
			local kart = workspace:FindFirstChild(other.Name .. "_Kart")
			local root = kart and kart:FindFirstChild("Chassis")
			if root and root:IsA("BasePart") and not root.Anchored then
				local d, h = l:NearestDist(root.Position, mateHints[other])
				if (l.samples[h] - root.Position).Magnitude > 150 then
					d, h = l:NearestDist(root.Position)
				end
				mateHints[other] = h
				note(other, other.DisplayName, false, d, root)
			end
		end
	end
	for _, bot in bots do
		local gap = bot.shown - mine
		if math.abs(gap) < CLEAR then
			continue
		end
		local ahead = gap > 0
		local was = bot.ahead
		bot.ahead = ahead
		if was == nil or was == ahead or now - launchedAt < 4 then
			continue
		end
		if now - bot.passedAt < SAME_AGAIN or now - newsAt < ANYONE then
			continue
		end
		bot.passedAt, newsAt = now, now
		if ahead then
			Bus.fire("overtaken", bot.name)
			feel(bot, bot.who.gloats, 1.8)
			cry(bot, "laugh")
			say(bot, bot.who.pass, true)
		else
			Bus.fire("overtook", bot.name)
			feel(bot, bot.who.takes, 1.8)
			cry(bot, bot.who.takes == "anger" and "grumble" or "yelp")
			say(bot, bot.who.passed, math.random() < 0.4)
		end
	end
end

-- ============ cogs, crates, gates ============
-- Only built here. ModeRunner turns them, hides the ones that are taken and lights the gates.
type Shape = Enum.PartType?
local function piece(parent: Model, name: string, size: Vector3, color: Color3, material: Enum.Material, cf: CFrame, shape: Shape, clear: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.Color = color
	p.Material = material
	p.Transparency = clear or 0
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.CFrame = cf
	p.Parent = parent
	return p
end
local CYL, BALL = Enum.PartType.Cylinder, Enum.PartType.Ball
local METAL, NEON, PLANKS = Enum.Material.Metal, Enum.Material.Neon, Enum.Material.WoodPlanks
local GOLD, BRONZE = Color3.fromRGB(246, 188, 72), Color3.fromRGB(150, 92, 34)
local GLOW, LAGOON = Color3.fromRGB(255, 226, 150), Color3.fromRGB(96, 214, 196)
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local function prop(name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	return m
end

-- a brass cog: rim, teeth and a lit hub
local function makeCog(name: string, pos: Vector3)
	local cog, at = prop(name), CFrame.new(pos)
	cog.PrimaryPart = piece(cog, "Rim", Vector3.new(0.9, 4.4, 4.4), GOLD, METAL, at, CYL)
	for i = 0, 3 do
		piece(cog, "Teeth", Vector3.new(0.8, 5.8, 1.3), GOLD, METAL, at * CFrame.Angles(math.rad(i * 45), 0, 0))
	end
	piece(cog, "Face", Vector3.new(1.05, 2.8, 2.8), BRONZE, METAL, at, CYL)
	piece(cog, "Hub", Vector3.new(1.25, 1.4, 1.4), GLOW, NEON, at, CYL)
	cog.Parent = propsFolder
end

-- a brass-bound crate with a lamp on the lid and a pool of light on the road
local function makeCrate(name: string, pos: Vector3)
	local crate, at = prop(name), CFrame.new(pos)
	crate.PrimaryPart = piece(crate, "Box", Vector3.new(4.4, 4.2, 4.4), Color3.fromRGB(184, 128, 74), PLANKS, at)
	for _, y in { -1.5, 1.5 } do
		piece(crate, "Band", Vector3.new(4.7, 0.6, 4.7), GOLD, METAL, at * CFrame.new(0, y, 0))
	end
	piece(crate, "Seal", Vector3.new(4.8, 1.9, 1.9), LAGOON, NEON, at, CYL)
	piece(crate, "Seal", Vector3.new(4.8, 1.9, 1.9), LAGOON, NEON, at * CFrame.Angles(0, math.rad(90), 0), CYL)
	piece(crate, "Lamp", Vector3.one * 1.5, GLOW, NEON, at * CFrame.new(0, 2.6, 0), BALL)
	piece(crate, "Pool", Vector3.new(0.15, 7.5, 7.5), LAGOON, NEON, at * CFrame.new(0, -3.5, 0) * UPRIGHT, CYL, 0.65)
	crate.Parent = propsFolder
end

-- two painted posts and a bar of bunting to drive under
local HALF = 7
local function makeGate(i: number, pos: Vector3, right: Vector3)
	local arch = prop("GateArch_" .. i)
	local flat = Vector3.new(right.X, 0, right.Z).Unit
	local at = CFrame.lookAt(pos, pos + Vector3.yAxis:Cross(flat))
	for _, side in { -1, 1 } do
		local x = side * (HALF + 0.6)
		piece(arch, "Post", Vector3.new(1.1, 16, 1.1), Color3.fromRGB(170, 112, 66), Enum.Material.Wood, at * CFrame.new(x, 6, 0))
		piece(arch, "Collar", Vector3.new(1.5, 1, 1.5), GOLD, METAL, at * CFrame.new(x, 1.5, 0))
		piece(arch, "Stripe", Vector3.new(1.25, 2.6, 1.25), K.CREAM, Enum.Material.SmoothPlastic, at * CFrame.new(x, 6, 0))
		piece(arch, "Lamp", Vector3.one * 2.1, LAGOON, NEON, at * CFrame.new(x, 15, 0), BALL)
	end
	arch.PrimaryPart = piece(arch, "Bar", Vector3.new(HALF * 2 + 1.2, 0.5, 0.5), GOLD, METAL, at * CFrame.new(0, 13.6, 0))
	for n = -2, 2 do
		piece(arch, "Cloth", Vector3.new(1.7, 1.7, 0.15), n % 2 == 0 and K.CORAL or K.CREAM, Enum.Material.Fabric, at * CFrame.new(n * 2.7, 13.2, 0) * CFrame.Angles(0, 0, math.rad(45)))
	end
	arch.Parent = propsFolder

	-- what ModeRunner judges against
	local marker = Instance.new("Part")
	marker.Name = "Gate_" .. i
	marker.Size = Vector3.one
	marker.Transparency = 1
	marker.Anchored = true
	marker.CanCollide, marker.CanQuery, marker.CanTouch = false, false, false
	marker.Position = pos
	marker:SetAttribute("GateIndex", i)
	marker:SetAttribute("HalfWidth", HALF)
	marker.Parent = propsFolder
end

local layoutRemote = remotes:WaitForChild("HeatLayout") :: RemoteEvent
layoutRemote.OnClientEvent:Connect(function(props: { [string]: Vector3 }, gates: { { pos: Vector3, right: Vector3 } })
	propsFolder:ClearAllChildren()
	for name, pos in props do
		if name:sub(1, 4) == "Cog_" then
			makeCog(name, pos)
		else
			makeCrate(name, pos)
		end
	end
	for i, gate in gates do
		makeGate(i, gate.pos, gate.right)
	end
end)

local propRemote = remotes:WaitForChild("HeatProp") :: RemoteEvent
propRemote.OnClientEvent:Connect(function(name: string, there: boolean)
	local p = propsFolder:FindFirstChild(name)
	if p then
		p:SetAttribute("Taken", not there)
	end
end)

-- ============ other players ============
local GHOST = 0.7
local HIDE_WITHIN = 30 -- everyone launches from the same spot; don't sit inside a ghost

local function fade(model: Instance?, amount: number)
	if not model then
		return
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = amount
		end
	end
end

local veils: { [Player]: number } = {} -- how far out of the camera's way
local faded: { [Player]: number } = {}
local fadedAt: { [Player]: number } = {}
task.spawn(function()
	while true do
		task.wait(0.2)
		local cam = workspace.CurrentCamera
		local myKart = workspace:FindFirstChild(player.Name .. "_Kart")
		for _, other in Players:GetPlayers() do
			local kart = workspace:FindFirstChild(other.Name .. "_Kart")
			if other == player then
				continue
			end
			local amount = 0
			if kart and kart:IsA("Model") and myKart and other:GetAttribute("HeatId") ~= player:GetAttribute("HeatId") then
				local near = cam and (cam.CFrame.Position - kart:GetPivot().Position).Magnitude < HIDE_WITHIN
				amount = near and 1 or GHOST
			end
			amount = math.max(amount, veils[other] or 0)
			-- again now and then, for a new rig or avatar: walking every piece is not cheap
			local now = os.clock()
			if amount ~= (faded[other] or 0) or (amount ~= 0 and now - (fadedAt[other] or 0) > 1) then
				faded[other], fadedAt[other] = amount, now
				fade(kart, amount)
				fade(other.Character, amount)
			end
		end
	end
end)
Players.PlayerRemoving:Connect(function(p)
	faded[p], fadedAt[p], veils[p], mateHints[p] = nil, nil, nil, nil
end)

-- a rival right in front of the camera, or between it and our rig, is not drawn at all:
-- a see-through one is still a mess of wheels across the road
local function inTheWay(at: Vector3, eye: Vector3, mine: Vector3, already: boolean): boolean
	local along = mine - eye
	local t = math.clamp((at - eye):Dot(along) / math.max(along:Dot(along), 1), 0, 0.7)
	local more = already and 3 or 0 -- so nobody flickers at the edge of it
	return (at - eye).Magnitude < 17 + more or (eye + along * t - at).Magnitude < 5.5 + more
end

-- the same for the rigs of real players, on this screen only
RunService.RenderStepped:Connect(function()
	local cam = workspace.CurrentCamera
	local myKart = workspace:FindFirstChild(player.Name .. "_Kart") :: Model?
	if not (cam and myKart and #Players:GetPlayers() > 1) then
		return
	end
	local eye, mine = cam.CFrame.Position, myKart:GetPivot().Position
	for _, other in Players:GetPlayers() do
		local kart = other ~= player and workspace:FindFirstChild(other.Name .. "_Kart") :: Model?
		if not kart then
			continue
		end
		local at = kart:GetPivot().Position
		local before = veils[other] or 0
		local veil = 0
		if racing and (at - eye).Magnitude < 60 then
			local close = (20 - (eye - at).Magnitude) / 8
			veil = inTheWay(at, eye, mine, before >= 1) and 1 or math.floor(math.clamp(close, 0, 1) * 3 + 0.5) / 4
		end
		if veil ~= before then
			veil = math.clamp(veil, before - 0.5, before + 0.5)
			veils[other] = veil
			local amount = math.max(veil, other:GetAttribute("HeatId") ~= player:GetAttribute("HeatId") and GHOST or 0)
			faded[other], fadedAt[other] = amount, os.clock()
			fade(kart, amount)
			fade(other.Character, amount)
		end
	end
end)

-- ============ near and far ============
local FULL_IN, FULL_OUT = 110, 160 -- the detailed rig comes in at one and goes at the other
local FULL_MOST = 4 -- and only for the nearest few: each is a hundred parts to move
local builtAt = 0
local function swapBody(bot: Rival, body: Model)
	if body == bot.shownBody then
		return
	end
	MaskModel.light(bot.shownBody, false)
	bot.shownBody.Parent = nil
	bot.shownBody = body
	MaskModel.light(body, bot.maskLit)
	body:SetAttribute("Mood", bot.feeling)
	body:PivotTo(bot.root.CFrame)
	body.Parent = bodiesFolder
	fade(body, bot.veil)
end
local function lookAfter(bot: Rival, now: number)
	local away = bot.away
	local detailed = bot.shownBody ~= bot.light
	local nearer = 0
	for _, other in bots do
		if other.away < away - (detailed and 12 or 0) then -- whoever has it keeps it in a close pack
			nearer += 1
		end
	end
	if fancy and nearer < FULL_MOST and away < (detailed and FULL_OUT or FULL_IN) then
		-- one new rig at a time: each is a hundred parts
		if not bot.full and now - builtAt > 0.3 then
			builtAt = now
			bot.full = makeBody(bot.name, bot.color, true)
		end
		if bot.full then
			swapBody(bot, bot.full)
		end
	else
		swapBody(bot, bot.light)
	end

	local clear = 1
	if bot.plate then
		clear = math.clamp((away - TAG_FULL) / (TAG_GONE - TAG_FULL), 0, 1)
	end
	if bot.hidden then
		clear = 1
	end
	clear = math.clamp(clear, bot.tagClear - 0.25, bot.tagClear + 0.25) -- fades, never blinks
	if math.abs(clear - bot.tagClear) > 0.03 or (clear ~= bot.tagClear and (clear == 0 or clear == 1)) then
		bot.tagClear = clear
		bot.tag.Enabled = clear < 1
		for _, f in bot.fading do
			f.item[f.prop] = f.base + (1 - f.base) * clear
		end
	end
end

-- Only the nearest few on screen get a name plate, and where two would overlap the further
-- one moves up out of the way.
local order: { Rival } = {} -- the same table every time
local function nearerFirst(a: Rival, b: Rival): boolean
	return a.rank < b.rank
end
local function sharePlates(cam: Camera)
	local view = cam.ViewportSize
	local most = cam.CFrame.UpVector.Y < 0.7 and 0 or 2 -- none in a loop: the road is overhead
	table.clear(order)
	for _, bot in bots do
		local at, onScreen = cam:WorldToViewportPoint(bot.root.Position + Vector3.new(0, 13, 0))
		bot.screenX, bot.screenY = at.X, at.Y
		-- whoever has one keeps it unless somebody is clearly nearer
		bot.rank = bot.away * (bot.plate and 0.85 or 1) * (bot.nemesis and 0.6 or 1)
		-- under way, only whoever is ahead: names behind our own rig are just in the way
		local inFront = bot.ahead ~= false or not racing
		if onScreen and inFront and not bot.hidden and bot.away < TAG_GONE then
			table.insert(order, bot)
		else
			bot.plate = false
		end
	end
	table.sort(order, nearerFirst)
	for i, bot in order do
		bot.plate = i <= most
		if not bot.plate then
			continue
		end
		local y = bot.screenY
		for _ = 1, i - 1 do -- moving clear of one can run into another
			for j = 1, i - 1 do
				local other = order[j]
				-- whoever is shouting needs room for the bubble over the plate too
				local over = other.bubble.Visible and TAG_H or PLATE_H
				local under = bot.bubble.Visible and TAG_H or PLATE_H
				local above = other.screenY - y
				if math.abs(other.screenX - bot.screenX) < TAG_W + 6 and above < over and above > -under then
					y = other.screenY - over
				end
			end
		end
		bot.lift = (bot.screenY - y) / TAG_H
		bot.screenY = y
	end
end

local nextCare = 0
local frame = 0
RunService.RenderStepped:Connect(function(dt)
	if not line then
		return
	end
	-- run on from the last word at the speed it implied, easing out any correction
	local now = os.clock()
	-- The server judges by where it sees everybody, a round trip ago; without that added, rivals
	-- would be drawn further back than it counts them.
	local since = math.min(now - lastArrival, 0.3) + (racing and math.min(player:GetNetworkPing(), 0.2) or 0)
	local ease = 1 - math.exp(-10 * dt)
	local cam = workspace.CurrentCamera
	local eye = cam and cam.CFrame.Position or Vector3.zero
	local myKart = workspace:FindFirstChild(player.Name .. "_Kart") :: Model?
	local mine = myKart and myKart:GetPivot().Position
	local care = now >= nextCare
	if care then
		nextCare = now + 0.1
		for _, bot in bots do
			bot.away = (eye - bot.root.Position).Magnitude
		end
		if cam then
			sharePlates(cam)
		end
	end
	local slide = 1 - math.exp(-9 * dt)
	frame += 1
	for i, bot in bots do
		local stalled = has(bot, STALLED)
		local expected = bot.target + (stalled and 0 or bot.speed * since)
		bot.shown += bot.speed * dt * (stalled and 0 or 1)
		bot.shown += (expected - bot.shown) * ease
		-- specks in the distance need only move now and then
		local far = (eye - bot.root.Position).Magnitude > 450
		if not far or (frame + i) % 4 == 0 then
			pose(bot, i, far and dt * 4 or dt, now, mine)
		end
		local hide = mine ~= nil and cam ~= nil and inTheWay(bot.root.Position, eye, mine, bot.hidden)
		if hide ~= bot.hidden then
			bot.hidden = hide
		end
		-- right beside the camera a rig fills half the view: let the road show through it
		local close = (20 - (eye - bot.root.Position).Magnitude) / 8
		local veil = hide and 1 or math.floor(math.clamp(close, 0, 1) * 3 + 0.5) / 4
		if bot.veil ~= veil then -- a few quick steps, so nobody pops
			bot.veil = math.clamp(veil, bot.veil - 0.5, bot.veil + 0.5)
			fade(bot.shownBody, bot.veil)
		end
		if bot.plate and math.abs(bot.lift - bot.lifted) > 0.004 then
			bot.lifted += (bot.lift - bot.lifted) * slide
			bot.tag.SizeOffset = Vector2.new(0, bot.lifted)
		end
		if care then
			if bot.home == 0 and line and bot.shown > 0 and bot.target >= line.total - PAD_HALF then
				homeCount += 1
				bot.home = homeCount
				if homeCount <= 3 then
					cry(bot, "cheer")
				end
			end
			show(bot, moodNow(bot, now))
			lookAfter(bot, now)
		end
	end
	if care and racing and mine and line then
		watchPasses(line, mine, now)
	end
end)
