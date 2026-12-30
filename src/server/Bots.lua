--!strict
-- Rivals and race positions, one grid per heat. A bot is only a distance along the
-- driving line: the server moves the numbers, and HeatView draws the rigs on the
-- screens of that heat's racers. They wait at the start and go when a racer launches.
-- How they drive and fight is in Pack.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local Grid = require(Shared:WaitForChild("Grid"))
local Challenges = require(Shared:WaitForChild("Challenges"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Masks = require(Shared:WaitForChild("Masks"))
local Courses = require(script.Parent:WaitForChild("Courses"))
local Pack = require(script.Parent:WaitForChild("Pack"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local MAX_BOTS = 7
-- An event may name its rival's cruising speed (Tracks.rivalCruise); this one is the usual.
local USUAL_CRUISE = 47
local WORLD_PACE = { 1, 1.06, 1.12, 1.18 }
local PEACE = 3 -- stars; rivals leave anyone with fewer alone, so the first race is only driving
local SEND_EVERY = 1 / 15
local PAD_HALF = 25 -- the line ends mid finish pad; racers are home at its near edge

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local gridRemote = Instance.new("RemoteEvent") -- who is on the grid
gridRemote.Name = "BotGrid"
gridRemote.Parent = remotes
local stateRemote = Instance.new("UnreliableRemoteEvent") -- where they are, many times a second
stateRemote.Name = "BotState"
stateRemote.Parent = remotes

export type Config = { count: number, cruiseOverride: number?, rivalId: string?, peaceful: boolean? }
type Bot = {
	name: string,
	run: Pack.Rival, -- its place on the road and its race
	attackAt: number,
	attackedAt: number, -- when its last attack landed
	mask: Masks.MaskDef?,
}
type BotGrid = {
	line: SplineUtil.Spline,
	first: number, -- grid places taken by players
	peaceful: boolean, -- company in an event against the clock: nobody attacks
	bots: { Bot },
	field: Pack.Field,
	racers: { [Player]: Pack.Racer },
	moving: boolean,
	home: { [any]: number }, -- when each bot or player crossed the line
	nextAttack: number,
	sinceSend: number,
	sincePlaces: number,
}
type Progress = { dist: number, hint: number, place: number? } -- place: set at the finish

local Bots = {}

local grids: { [RaceState.Heat]: BotGrid } = {}
local progress: { [Player]: Progress } = {}

local function progressOf(player: Player): Progress
	local p = progress[player]
	if not p then
		p = { dist = 0, hint = 1, place = nil }
		progress[player] = p
	end
	return p
end

local function sendState(heat: RaceState.Heat, grid: BotGrid)
	if #grid.bots == 0 then
		return
	end
	local now = os.clock()
	local rough = not grid.field.gentle
	local dists, moods = {}, {}
	for i, bot in grid.bots do
		local run = bot.run
		dists[i] = run.dist
		-- what HeatView should act out: 1 stalled, 2 slowed, 4 boosting, 8 slipping,
		-- 16 alongside somebody and leaning on them, 32 in front of them and in the way,
		-- 64 using its mask
		moods[i] = (now < run.frozenUntil and 1 or 0)
			+ (now < run.slowUntil and 2 or 0)
			+ (now < run.boostUntil and 4 or 0)
			+ (now < run.slipUntil and 8 or 0)
			+ (rough and run.play == "side" and 16 or 0)
			+ (rough and run.play == "lead" and (run.nemesis or i % 2 == 0) and 32 or 0)
			+ (now < run.maskUntil and 64 or 0)
	end
	for player in heat.members do
		stateRemote:FireClient(player, heat.id, now, dists, moods)
	end
end

local function lineUp(grid: BotGrid)
	grid.moving = false
	table.clear(grid.home)
	table.clear(grid.racers)
	grid.field.startedAt = nil
	local now = os.clock()
	grid.nextAttack = now + 9
	for i, bot in grid.bots do
		Pack.lineUp(bot.run, -Grid.slot(grid.first + i).Z)
		bot.attackAt = now + 9 + i * 3
		bot.attackedAt = 0
	end
end

local function setOff(grid: BotGrid)
	grid.moving = true
	Pack.start(grid.field, os.clock())
end

-- the pace of each course, worked out once
local profiles: { [SplineUtil.Spline]: Pack.Profile } = setmetatable({}, { __mode = "k" }) :: any
local function profileOf(courseId: string, track: Instance, line: SplineUtil.Spline): Pack.Profile
	local known = profiles[line]
	if known then
		return known
	end
	local pads: { number }, flights: { Pack.Flight } = {}, {}
	for _, part in track:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		local flat = part:GetAttribute("CannonFlat") :: number?
		if part.Name == "BoostPad" then
			table.insert(pads, (line:NearestDist(part.Position)))
		elseif flat then
			local seconds = part:GetAttribute("CannonTime") :: number
			local from = line:NearestDist(part.Position)
			local to = from
			while to < line.total and ((line:PosAt(to) - part.Position) * Vector3.new(1, 0, 1)).Magnitude < flat * seconds do
				to += 5
			end
			table.insert(flights, { from = from, to = to, speed = (to - from) / seconds })
		end
	end
	local par = Challenges.byId[courseId .. "_race"].par :: { number }
	local profile = Pack.profile(line, pads, flights, par[3] / Pack.CLEAN)
	profiles[line] = profile
	return profile
end

function Bots.setUp(heat: RaceState.Heat, config: Config)
	local course = Courses.ensure(heat.courseId)
	local line = course.line
	if not line then
		return
	end
	local first, top, members, newest = 0, 0, 0, math.huge
	for player, place in heat.members do
		first = math.max(first, place)
		local has = (player:GetAttribute("TotalStars") :: number?) or 0
		newest = math.min(newest, has)
		top += (player:GetAttribute("StatTopSpeed") :: number?) or 1
		members += 1
	end
	top = members > 0 and top / members or 1
	local def = Tracks.byId[heat.courseId]
	local count = math.clamp(config.count, 0, MAX_BOTS)
	-- the same rivals for everybody in the heat: as quick as its racers have shown themselves to
	-- be, easier while they are new, easier or harder as the event asks, in rigs about as good
	local usualTop = Pack.WORLD_TOP[def.world] or 1
	local rig = 1 + (usualTop + (top - usualTop) * Pack.RIG_SHARE - 1) * Tuning.DownhillStatShare
	local shade = 0
	for player in heat.members do
		local form = (player:GetAttribute("RaceForm") :: number?) or 0
		shade += Pack.shadeFor(form, (player:GetAttribute("TotalStars") :: number?) or 0, rig) / members
	end
	if config.cruiseOverride then
		local usual = USUAL_CRUISE * (WORLD_PACE[def.world] or 1) * (1 + 0.02 * (def.order - 1))
		shade += (config.cruiseOverride / usual - 1) * 0.5
	end
	local field = Pack.newField(profileOf(heat.courseId, course.track, line), count, def.world, shade)
	field.rig = rig
	field.gentle = config.peaceful == true or newest < PEACE
	local grid: BotGrid = {
		line = line,
		first = first,
		peaceful = config.peaceful == true,
		bots = {},
		field = field,
		racers = {},
		moving = false,
		home = {},
		nextAttack = 0,
		sinceSend = 0,
		sincePlaces = 0,
	}
	-- A different field every race: this course's own rival leads it, in the quickest rig, and
	-- the rest are drawn from the League. The Foundress is saved for the last world.
	local lead = Rivals.byId[config.rivalId or def.rivalId]
	local names = {}
	for _, r in Rivals.list do
		if r ~= lead and (r.id ~= "wren" or def.world == 4) then
			table.insert(names, r)
		end
	end
	Random.new():Shuffle(names)
	local looks = {}
	for i = 1, count do
		local who = (i == count and lead or names[i]) :: Rivals.RivalDef
		grid.bots[i] = { name = who.name, run = field.rivals[i], attackAt = 0, attackedAt = 0, mask = Masks.byId[Masks.OF_RIVAL[who.id] or ""] }
		looks[i] = { name = who.name, color = who.color, nemesis = who == lead }
	end
	lineUp(grid)
	grids[heat] = grid
	for player in heat.members do
		gridRemote:FireClient(player, heat.id, heat.courseId, looks, first)
	end
end

-- a group race starts on its countdown, whether or not anybody has launched yet
function Bots.go(heat: RaceState.Heat)
	local grid = grids[heat]
	if grid then
		setOff(grid)
	end
end

-- ============ race control ============
RaceState.onLaunch(function(player)
	progress[player] = nil -- nothing carries over from the last run
	local grid = grids[RaceState.heatOf(player)]
	if grid then
		setOff(grid)
	end
end)

-- back at the start: line the bots up again, unless a group race is still on
RaceState.onClear(function(player)
	progress[player] = nil
	local heat = RaceState.currentHeat(player)
	local grid = heat and grids[heat]
	if heat and grid and not heat.isGroup then
		lineUp(grid)
		sendState(heat, grid)
	end
end)

RaceState.onLeave(function(player)
	progress[player] = nil
	if player.Parent then
		gridRemote:FireClient(player, 0, "", {})
	end
end)
RaceState.onHeatClosed(function(heat)
	grids[heat] = nil
end)

-- ============ hits ============
local fxRemote: RemoteEvent? = nil -- made by GadgetService, which loads on its own
local function fx(): RemoteEvent?
	fxRemote = fxRemote or remotes:FindFirstChild("GadgetFx") :: RemoteEvent?
	return fxRemote
end
local function tell(heat: RaceState.Heat, message: { [string]: any })
	local remote = fx()
	for player in remote and heat.members or {} do
		(remote :: RemoteEvent):FireClient(player, message)
	end
end

type Hit = { who: string, t: number } -- a racer, and seconds until it lands
local function cast(heat: RaceState.Heat, gadgetId: string, by: string, hits: { Hit }, seconds: number?)
	tell(heat, { action = "cast", gadgetId = gadgetId, by = by, hits = hits, seconds = seconds })
end

-- true if it got through; a Glass Dome stops it
local function hitRacer(heat: RaceState.Heat, player: Player, wanted: number, from: string, by: string, gadgetId: string): boolean
	local remote = fx()
	if not remote then
		return false
	end
	local dodged = os.clock() < ((player:GetAttribute("DodgeUntil") :: number?) or 0)
	local blocked = dodged or os.clock() < ((player:GetAttribute("ShieldUntil") :: number?) or 0)
	local seconds = math.clamp(wanted, 0.6, 2.2)
	if blocked then
		remote:FireClient(player, { action = "shieldBlocked", dodged = dodged })
	else
		remote:FireClient(player, { action = "stalled", duration = seconds, from = from, gadgetId = gadgetId })
	end
	tell(heat, { action = "struck", gadgetId = gadgetId, by = by, who = "p" .. player.UserId, seconds = seconds, blocked = blocked })
	return not blocked
end

local WARNING = 1.3 -- seconds of notice: long enough to raise a Glass Dome
local PLAYER_WARNING = 0.9 -- and of an attack by another player
local STALL = 0.9

-- what a bot reaches for, by how far the player is in front of it
local function weaponFor(gap: number): string?
	if gap > 70 and gap < 260 then
		return math.random() < 0.6 and "popper" or "arc"
	elseif gap > -20 and gap <= 70 then
		return math.random() < 0.6 and "clapper" or "coldsnap"
	elseif gap > -120 and gap <= -20 then
		return "slick"
	end
	return nil
end

-- a bot near a player takes a shot, with warning. Stall the bot in time and it can't.
local function maybeAttack(heat: RaceState.Heat, grid: BotGrid, index: number, now: number)
	local bot = grid.bots[index]
	if grid.peaceful or now < bot.attackAt or now < grid.nextAttack then
		return
	end
	for player in heat.members do
		local dist = progressOf(player).dist
		local stars = (player:GetAttribute("TotalStars") :: number?) or 0
		local weapon = stars >= PEACE and RaceState.isRacing(player) and dist > 300 and weaponFor(dist - bot.run.dist)
		if not weapon then
			continue
		end
		bot.attackAt = now + 22 + math.random() * 12
		bot.attackedAt = now + WARNING + (Gadgets.byId[weapon].travel or 0)
		grid.nextAttack = now + 14 + math.random() * 7
		local me, who = "b" .. index, "p" .. player.UserId
		local remote = fx()
		if remote then
			remote:FireClient(player, { action = "incoming", from = bot.name, by = me, gadgetId = weapon, seconds = WARNING })
		end
		local function still(): boolean
			return grids[heat] == grid and grid.moving and heat.members[player] ~= nil and RaceState.isRacing(player)
		end
		task.delay(WARNING, function()
			if not still() then
				return
			end
			if bot.run.finished or os.clock() < bot.run.frozenUntil then
				if remote then
					remote:FireClient(player, { action = "incomingOff" })
				end
				return
			end
			local travel = Gadgets.byId[weapon].travel or 0
			cast(heat, weapon, me, { { who = who, t = travel } })
			task.wait(travel)
			if still() then
				hitRacer(heat, player, STALL, bot.name, me, weapon)
			end
		end)
		return
	end
	bot.attackAt = now + 3
end

-- Rivals' masks never touch anybody, so nobody is warned. Not among newcomers or against the
-- clock, and never within two seconds of the same rival's attack, before or after.
local MASK_REST = 2
local function maybeMask(grid: BotGrid, bot: Bot, now: number)
	local mask = bot.mask
	if not mask or grid.field.gentle or now < bot.attackedAt + MASK_REST then
		return
	end
	if Pack.useMask(grid.field, bot.run, mask.move.seconds, now) then
		bot.attackAt = math.max(bot.attackAt, now + MASK_REST)
	end
end

-- ============ gadget effects (from GadgetService) ============
task.spawn(function()
	local bus = ServerStorage:WaitForChild("BotEffectBus", 30) :: BindableEvent?
	if not bus then
		return
	end
	bus.Event:Connect(function(fromPlayer: Player, effect: Gadgets.GadgetDef)
		local heat = RaceState.currentHeat(fromPlayer)
		local grid = heat and grids[heat]
		if not (heat and grid) then
			return
		end
		local from = progressOf(fromPlayer).dist
		local function inReach(dist: number): boolean
			local gap = dist - from
			return not (effect.behindOnly and gap >= 0)
				and not (effect.aheadOnly and gap <= 0)
				and not (effect.range and math.abs(gap) > effect.range)
		end

		-- everyone in the heat is fair game, nearest first
		local candidates: { { who: string, bot: Bot?, player: Player?, gap: number } } = {}
		for i, bot in grid.bots do
			if not bot.run.finished and inReach(bot.run.dist) then
				table.insert(candidates, { who = "b" .. i, bot = bot, gap = math.abs(bot.run.dist - from) })
			end
		end
		for other in heat.members do
			local dist = progressOf(other).dist
			if other ~= fromPlayer and RaceState.isRacing(other) and inReach(dist) then
				table.insert(candidates, { who = "p" .. other.UserId, player = other, gap = math.abs(dist - from) })
			end
		end
		table.sort(candidates, function(a, b)
			return a.gap < b.gap
		end)

		local travel = effect.travel or 0
		local by = "p" .. fromPlayer.UserId
		local hits: { Hit } = {}
		local latest = 0
		for i = 1, math.min(effect.targets or #candidates, #candidates) do
			local t = candidates[i].player and math.max(travel, PLAYER_WARNING) or travel
			hits[i] = { who = candidates[i].who, t = t }
			latest = math.max(latest, t)
		end
		cast(heat, effect.id, by, hits, effect.boostDuration)
		local remote = fx()
		for i in hits do
			local victim = candidates[i].player
			if victim and remote then
				remote:FireClient(victim, { action = "incoming", from = fromPlayer.DisplayName, by = by, gadgetId = effect.id, seconds = hits[i].t })
			end
		end

		-- each lands when it gets there; then the user hears who it got
		local names: { string } = {}
		for i, hit in hits do
			local victim, bot = candidates[i].player, candidates[i].bot
			task.delay(hit.t, function()
				if grids[heat] ~= grid then
					return
				end
				if victim then
					if heat.members[victim] and RaceState.isRacing(victim) then
						local seconds = (effect.stallTime or 0) + (effect.slowTime or 0) * 0.5
						if hitRacer(heat, victim, seconds, fromPlayer.DisplayName, by, effect.id) then
							table.insert(names, victim.DisplayName)
						end
					end
				elseif bot and grid.moving and not bot.run.finished then
					local now, run = os.clock(), bot.run
					if effect.slowTime then
						run.slowUntil = now + effect.slowTime
					end
					if effect.stallTime then
						run.frozenUntil = now + effect.stallTime
					end
					local pushed = math.max(run.dist - (effect.knockback or 0), 0)
					Pack.lose(run, math.max(run.dist - pushed, 0), now)
					run.dist = math.min(run.dist, pushed)
					table.insert(names, bot.name)
					tell(heat, { action = "struck", gadgetId = effect.id, by = by, who = hit.who, seconds = effect.stallTime or effect.slowTime or 1, blocked = false })
				end
			end)
		end
		task.delay(#hits > 0 and latest + 0.05 or 0, function()
			if remote and fromPlayer.Parent then
				remote:FireClient(fromPlayer, { action = "hits", names = names, aimed = #hits })
			end
		end)
	end)
end)

-- ============ main loop ============
local function follow(player: Player, line: SplineUtil.Spline)
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if not (chassis and chassis:IsA("BasePart")) then
		return
	end
	local prog = progressOf(player)
	local d, hint = line:NearestDist(chassis.Position, prog.hint)
	if (line.samples[hint] - chassis.Position).Magnitude > 150 then -- put down somewhere else
		local far, farHint = line:NearestDist(chassis.Position)
		if (line.samples[farHint] - chassis.Position).Magnitude < 60 then
			d, hint = far, farHint
		end
	end
	-- only forward-ish movement (avoids snapping across switchbacks), and no further than
	-- anyone could have driven: others' places and the bots' pace depend on this
	if d > prog.dist - 80 and d <= RaceState.reach(player) then
		prog.dist = math.max(prog.dist, d)
		prog.hint = hint
	end
end

local function moveBots(heat: RaceState.Heat, grid: BotGrid, racers: { Pack.Racer }, now: number, dt: number)
	local length = grid.line.total
	Pack.step(grid.field, racers, now, dt)
	for i, bot in grid.bots do
		local run = bot.run
		if run.finished then
			continue
		end
		if run.burst then
			cast(heat, "kickvalve", "b" .. i, {}, 1.4)
		end
		if now >= run.frozenUntil then
			maybeAttack(heat, grid, i, now)
			maybeMask(grid, bot, now)
		end
		if run.dist >= length - PAD_HALF then
			grid.home[bot] = grid.home[bot] or now
		end
		if run.dist >= length then
			run.finished = true
			run.dist = length
		end
	end
end

-- Everyone already home is ahead, wherever they stopped; the rest go by distance.
-- `final` is the place that pays: a rival then has to be clearly further along (the server
-- may see an honest finisher a little behind), and another player has to have really driven
-- there, not just say so.
local FINISH_SLACK = 10
-- who was let past at the line, by whom: when they are home too, that one is not ahead of
-- them as well, or a close finish has two seconds and no winner
local yielded: { [Player]: { [Player]: boolean } } = {}
Players.PlayerRemoving:Connect(function(player)
	yielded[player] = nil
end)
local function placeOf(heat: RaceState.Heat, grid: BotGrid, player: Player, final: boolean): number
	local mine = progressOf(player).dist + (final and FINISH_SLACK or 0)
	local ahead = 0
	if final then
		yielded[player] = {}
	end
	for racer in grid.home do
		local past = yielded[racer :: any]
		ahead += racer ~= player and not (past and past[player]) and 1 or 0
	end
	for _, bot in grid.bots do
		ahead += not grid.home[bot] and bot.run.dist > mine and 1 or 0
	end
	for other in heat.members do
		local further = other ~= player and not grid.home[other] and progressOf(other).dist > math.max(mine, 5)
		if further and (not final or RaceState.nearFinish(other)) then
			ahead += 1
			if final then
				yielded[player][other] = true
			end
		end
	end
	return ahead + 1
end

-- The place that pays is fixed here, the moment the server accepts the finish. It accepts
-- one a little before the line, to allow for network delay, so rivals who are ahead but
-- not home yet count too: reporting early can't jump anyone.
RaceState.onFinish(function(player)
	local heat = RaceState.currentHeat(player)
	local grid = heat and grids[heat]
	if not (heat and grid) then
		return
	end
	follow(player, grid.line)
	local place = placeOf(heat, grid, player, true)
	grid.home[player] = os.clock()
	progressOf(player).place = place
	player:SetAttribute("RacePosition", place)
end)

-- everyone's names in order, with the player at the place they were paid for
function Bots.standings(player: Player): { string }
	local heat = RaceState.currentHeat(player)
	local grid = heat and grids[heat]
	if not (heat and grid) then
		return {}
	end
	local rows: { { name: string, home: number, dist: number } } = {}
	for _, bot in grid.bots do
		table.insert(rows, { name = bot.name, home = grid.home[bot] or math.huge, dist = bot.run.dist })
	end
	for other in heat.members do
		if other ~= player then
			table.insert(rows, { name = other.DisplayName, home = grid.home[other] or math.huge, dist = progressOf(other).dist })
		end
	end
	table.sort(rows, function(a, b)
		if a.home ~= b.home then
			return a.home < b.home
		end
		return a.dist > b.dist
	end)
	local names = {}
	for _, row in rows do
		table.insert(names, row.name)
	end
	table.insert(names, math.clamp(progressOf(player).place or 1, 1, #names + 1), player.DisplayName)
	return names
end

-- On the last stretch places are told as they will be paid, or a close finish would show one
-- place on the line and another on the card.
local function publishPlaces(heat: RaceState.Heat, grid: BotGrid)
	local started = 0
	for player in heat.members do
		started += progressOf(player).dist > 5 and 1 or 0
	end
	for player in heat.members do
		player:SetAttribute("RacePosition", progressOf(player).place or placeOf(heat, grid, player, RaceState.nearFinish(player)))
		player:SetAttribute("RacersTotal", #grid.bots + math.max(started, 1))
	end
end

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	for heat, grid in grids do
		if not grid.moving then
			continue
		end
		local racers: { Pack.Racer } = {} -- the players on the road
		for player in heat.members do
			follow(player, grid.line)
			local dist = progressOf(player).dist
			if RaceState.isRacing(player) and dist > 5 then
				local racer = grid.racers[player]
				if not racer then
					racer = Pack.newRacer()
					racer.dist, racer.speed = dist, Tuning.DownhillMaxSpeed
					grid.racers[player] = racer
				end
				racer.speed += ((dist - racer.dist) / math.max(dt, 0.001) - racer.speed) * (1 - math.exp(-3.5 * dt))
				racer.dist, racer.u = dist, Pack.timeAt(grid.field.profile, dist)
				table.insert(racers, racer)
			end
		end
		moveBots(heat, grid, racers, now, dt)
		grid.sinceSend += dt
		if grid.sinceSend >= SEND_EVERY then
			grid.sinceSend = 0
			sendState(heat, grid)
		end
		grid.sincePlaces += dt
		if grid.sincePlaces >= 0.1 then
			grid.sincePlaces = 0
			publishPlaces(heat, grid)
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	progress[p] = nil
end)

return Bots
