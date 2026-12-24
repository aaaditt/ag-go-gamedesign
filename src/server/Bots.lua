--!strict
-- Rivals and race positions, one grid per heat. A bot is only a distance along the
-- driving line: the server moves the numbers, and HeatView draws the rigs on the
-- screens of that heat's racers. They wait at the start and go when a racer launches.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local Grid = require(Shared:WaitForChild("Grid"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Courses = require(script.Parent:WaitForChild("Courses"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local MAX_BOTS = 7
-- cruise speeds, slowest rival to quickest; the slope and PACE come on top. A tidy run in
-- a starter rig averages about 73 studs/s, just above the quickest of these.
local BOT_SPEEDS = { 31, 34, 37, 39, 42, 44, 47 }
local PACE = 1.29
-- How each spreads that speed over the course: + starts fast and tires, - finishes fast.
-- It keeps places changing without changing anybody's total time much.
local FADE = { 0.04, 0, 0.06, -0.04, 0.08, -0.07, 0.1 }
local START_SURGE, SURGE_UNTIL = 1.25, 800 -- quick off the line, so there is someone to chase
-- rigs get faster as parts are bought and upgraded, so later worlds field faster bots
local WORLD_PACE = { 1, 1.06, 1.12, 1.18 }
-- Every bot drives its own race ("own", its honest distance). What the racers see is that
-- race with the long gaps squeezed: ahead of the first player by never more than
-- AHEAD_SPAN, behind the last by never more than BEHIND_SPAN. Squeezing never changes who is
-- in front, so company is always near and the better run still wins.
local AHEAD_SPAN, BEHIND_SPAN = 260, 90
local SQUEEZE_PULL = 1.2 -- /s, how briskly a bot moves to its squeezed place
local PULL_MIN, PULL_MAX = 0.6, 1.5 -- of its own speed, so it never looks towed
-- The strongest rival races whoever leads: it swaps places with them down to the last
-- stretch, then drives flat out in a rig as quick as theirs, so the finish is a real one.
-- Not for newcomers, who should win a race or two first.
local CHASE_FROM = 6 -- stars
local CHASE_UNTIL = 0.8 -- of the course
local CHASE_SWING = 26 -- studs ahead of the player and behind, by turns
local CHASE_FINISH = 0.97 -- of the player's own top speed
local SLOPE_SPEED_BONUS = 1.4 -- downhill tangent multiplier cap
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
	dist: number, -- where it is: places and finishing go by this
	own: number, -- where its own race has got to
	speed: number,
	fade: number,
	cruise: number,
	finished: boolean,
	frozenUntil: number,
	slowUntil: number,
	attackAt: number,
	boostUntil: number,
	boostAt: number,
	slipUntil: number, -- a small mistake
	slipAt: number,
}
type BotGrid = {
	line: SplineUtil.Spline,
	first: number, -- grid places taken by players
	pace: number,
	peaceful: boolean, -- company in an event against the clock: nobody attacks
	bots: { Bot },
	moving: boolean,
	home: { [any]: number }, -- when each bot or player crossed the line
	nextAttack: number,
	lead: number, -- the players' foremost and hindmost distances, for the squeeze
	tail: number,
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
	local dists, moods = {}, {}
	for i, bot in grid.bots do
		dists[i] = bot.dist
		-- what HeatView should act out: 1 stalled, 2 slowed, 4 boosting, 8 slipping
		moods[i] = (now < bot.frozenUntil and 1 or 0)
			+ (now < bot.slowUntil and 2 or 0)
			+ (now < bot.boostUntil and 4 or 0)
			+ (now < bot.slipUntil and 8 or 0)
	end
	for player in heat.members do
		stateRemote:FireClient(player, heat.id, now, dists, moods)
	end
end

local function lineUp(grid: BotGrid)
	grid.moving = false
	grid.lead, grid.tail = 0, 0
	table.clear(grid.home)
	local now = os.clock()
	grid.nextAttack = now + 9
	for i, bot in grid.bots do
		bot.dist = -Grid.slot(grid.first + i).Z
		bot.own, bot.speed = bot.dist, 0
		bot.finished = false
		bot.frozenUntil, bot.slowUntil, bot.boostUntil, bot.slipUntil = 0, 0, 0, 0
		bot.attackAt = now + 9 + i * 3
		bot.boostAt = now + 8 + math.random() * 16
		bot.slipAt = now + 6 + math.random() * 20
	end
end

function Bots.setUp(heat: RaceState.Heat, config: Config)
	local line = Courses.ensure(heat.courseId).line
	if not line then
		return
	end
	local first = 0
	for _, place in heat.members do
		first = math.max(first, place)
	end
	local grid: BotGrid = {
		line = line,
		first = first,
		pace = (WORLD_PACE[Tracks.byId[heat.courseId].world] or 1) * (1 + 0.02 * (Tracks.byId[heat.courseId].order - 1)),
		peaceful = config.peaceful == true,
		bots = {},
		moving = false,
		home = {},
		nextAttack = 0,
		lead = 0,
		tail = 0,
		sinceSend = 0,
		sincePlaces = 0,
	}
	-- A different field every race: this course's own rival leads it, in the quickest rig, and
	-- the rest are drawn from the League. The Foundress is saved for the last world.
	local def = Tracks.byId[heat.courseId]
	local lead = Rivals.byId[config.rivalId or def.rivalId]
	local field = {}
	for _, r in Rivals.list do
		if r ~= lead and (r.id ~= "wren" or def.world == 4) then
			table.insert(field, r)
		end
	end
	Random.new():Shuffle(field)
	local looks = {}
	local count = math.clamp(config.count, 0, MAX_BOTS)
	for i = 1, count do
		local who = (i == count and lead or field[i]) :: Rivals.RivalDef
		grid.bots[i] = {
			name = who.name,
			dist = 0,
			own = 0,
			speed = 0,
			fade = config.count == 1 and 0.08 or FADE[i],
			cruise = (config.cruiseOverride or BOT_SPEEDS[i] * grid.pace) * PACE,
			finished = false,
			frozenUntil = 0,
			slowUntil = 0,
			attackAt = 0,
			boostUntil = 0,
			boostAt = 0,
			slipUntil = 0,
			slipAt = 0,
		}
		looks[i] = { name = who.name, color = who.color }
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
		grid.moving = true
	end
end

-- ============ race control ============
RaceState.onLaunch(function(player)
	progress[player] = nil -- nothing carries over from the last run
	local grid = grids[RaceState.heatOf(player)]
	if grid then
		grid.moving = true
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
local PEACE = 3 -- stars; rivals leave anyone with fewer alone, so the first race is only driving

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
		local weapon = stars >= PEACE and RaceState.isRacing(player) and dist > 300 and weaponFor(dist - bot.dist)
		if not weapon then
			continue
		end
		bot.attackAt = now + 22 + math.random() * 12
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
			if bot.finished or os.clock() < bot.frozenUntil then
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

-- ============ the squeeze ============
-- own distance to shown distance
local function squeezed(grid: BotGrid, own: number): number
	if own > grid.lead then
		local g = own - grid.lead
		return grid.lead + AHEAD_SPAN * g / (AHEAD_SPAN + g)
	elseif own < grid.tail then
		local g = grid.tail - own
		return grid.tail - BEHIND_SPAN * g / (BEHIND_SPAN + g)
	end
	return own
end
-- and back
local function unsqueezed(grid: BotGrid, shown: number): number
	if shown > grid.lead then
		local g = math.min(shown - grid.lead, AHEAD_SPAN * 0.9)
		return grid.lead + AHEAD_SPAN * g / (AHEAD_SPAN - g)
	elseif shown < grid.tail then
		local g = math.min(grid.tail - shown, BEHIND_SPAN * 0.9)
		return grid.tail - BEHIND_SPAN * g / (BEHIND_SPAN - g)
	end
	return shown
end
-- Ground lost to a gadget counts in the bot's own race too, up to three times over;
-- otherwise the squeeze would hand it straight back.
local function lose(grid: BotGrid, bot: Bot, studs: number)
	bot.own = math.min(bot.own - studs, math.max(bot.own - studs * 3, unsqueezed(grid, bot.dist)))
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
			if not bot.finished and inReach(bot.dist) then
				table.insert(candidates, { who = "b" .. i, bot = bot, gap = math.abs(bot.dist - from) })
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
				elseif bot and grid.moving and not bot.finished then
					local now = os.clock()
					if effect.slowTime then
						bot.slowUntil = now + effect.slowTime
					end
					if effect.stallTime then
						bot.frozenUntil = now + effect.stallTime
					end
					if effect.knockback then
						local pushed = math.max(bot.dist - effect.knockback, 0)
						local lost = bot.dist - pushed
						bot.dist = pushed
						lose(grid, bot, lost)
					end
					bot.boostUntil = 0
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

local function moveBots(heat: RaceState.Heat, grid: BotGrid, anyone: boolean, now: number, dt: number)
	local length = grid.line.total
	local top, stars = 1, 0 -- the best rig and the most stars among the racers
	for player in heat.members do
		top = math.max(top, (player:GetAttribute("StatTopSpeed") :: number?) or 1)
		stars = math.max(stars, (player:GetAttribute("TotalStars") :: number?) or 0)
	end
	local chaser = stars >= CHASE_FROM and grid.bots[#grid.bots] or nil
	for i, bot in grid.bots do
		if bot.finished then
			continue
		end
		local tangent = grid.line:TangentAt(math.max(bot.dist, 0))
		local slope = math.clamp(1 + math.max(-tangent.Y, 0) * 1.2, 1, SLOPE_SPEED_BONUS)
		local through = math.clamp(bot.own / length, 0, 1)
		local normal = bot.cruise * slope * (1 + bot.fade * (1 - 2 * through))
		if bot.own < SURGE_UNTIL then
			normal *= START_SURGE
		end

		if bot == chaser and anyone and grid.lead > 250 then
			if through < CHASE_UNTIL then
				local aim = grid.lead + CHASE_SWING * math.sin(now * 0.4)
				normal *= 1 + math.clamp((aim - bot.own) / 90, -0.25, 0.35)
			else
				normal = math.max(normal, Tuning.DownhillMaxSpeed * (1 + (top - 1) * Tuning.DownhillStatShare) * CHASE_FINISH)
			end
		end

		-- a burst now and then when there is a player to catch, and the odd mistake
		if now >= bot.boostAt then
			bot.boostAt = now + 14 + math.random() * 12
			local gap = grid.lead - bot.dist
			if anyone and gap > 20 and gap < 220 and now > bot.slowUntil and now > bot.frozenUntil then
				bot.boostUntil = now + 1.4
				cast(heat, "kickvalve", "b" .. i, {}, 1.4)
			end
		end
		if now >= bot.slipAt then
			bot.slipAt = now + 14 + math.random() * 18
			bot.slipUntil = now + 0.9
		end
		local pace = normal
		if now < bot.frozenUntil then
			pace = 0
		elseif now < bot.slowUntil then
			pace *= 0.5
		elseif now < bot.boostUntil then
			pace *= 1.3
		elseif now < bot.slipUntil then
			pace *= 0.65
		end
		if now >= bot.frozenUntil then
			maybeAttack(heat, grid, i, now)
		end

		if anyone then
			bot.own += pace * dt
			if now < bot.frozenUntil or now < bot.slowUntil then
				-- the step above already left out this much; this is the "three times over"
				bot.own += (normal - pace) * dt
				lose(grid, bot, (normal - pace) * dt)
			end
			local pull = (squeezed(grid, bot.own) - bot.dist) * SQUEEZE_PULL
			pace = math.clamp(pace + pull, pace * PULL_MIN, pace * PULL_MAX)
		else -- nobody left to keep company: drive home
			bot.own = bot.dist
		end
		bot.speed = pace == 0 and 0 or bot.speed + (pace - bot.speed) * (1 - math.exp(-4 * dt))
		bot.dist += bot.speed * dt

		if bot.dist >= length - PAD_HALF then
			grid.home[bot] = grid.home[bot] or now
		end
		if bot.dist >= length then
			bot.finished = true
			bot.dist = length
		end
	end
end

-- Everyone already home is ahead, wherever they stopped; the rest go by distance.
-- `final` is the place that pays: a rival then has to be clearly further along (the server
-- may see an honest finisher a little behind), and another player has to have really driven
-- there, not just say so.
local FINISH_SLACK = 10
local function placeOf(heat: RaceState.Heat, grid: BotGrid, player: Player, final: boolean): number
	local mine = progressOf(player).dist + (final and FINISH_SLACK or 0)
	local ahead = 0
	for racer in grid.home do
		ahead += racer ~= player and 1 or 0
	end
	for _, bot in grid.bots do
		ahead += not grid.home[bot] and bot.dist > mine and 1 or 0
	end
	for other in heat.members do
		local further = other ~= player and not grid.home[other] and progressOf(other).dist > math.max(mine, 5)
		ahead += further and (not final or RaceState.nearFinish(other)) and 1 or 0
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
		table.insert(rows, { name = bot.name, home = grid.home[bot] or math.huge, dist = bot.dist })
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

local function publishPlaces(heat: RaceState.Heat, grid: BotGrid)
	local started = 0
	for player in heat.members do
		started += progressOf(player).dist > 5 and 1 or 0
	end
	for player in heat.members do
		player:SetAttribute("RacePosition", progressOf(player).place or placeOf(heat, grid, player, false))
		player:SetAttribute("RacersTotal", #grid.bots + math.max(started, 1))
	end
end

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	for heat, grid in grids do
		if not grid.moving then
			continue
		end
		local lead, tail = 0, math.huge -- of the players on the road: what the squeeze works from
		for player in heat.members do
			follow(player, grid.line)
			local dist = progressOf(player).dist
			if RaceState.isRacing(player) and dist > 5 then
				lead, tail = math.max(lead, dist), math.min(tail, dist)
			end
		end
		local anyone = lead > 0
		if anyone then
			grid.lead, grid.tail = lead, tail
		end
		moveBots(heat, grid, anyone, now, dt)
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
