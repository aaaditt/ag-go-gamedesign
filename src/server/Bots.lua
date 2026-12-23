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
local Grid = require(Shared:WaitForChild("Grid"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Courses = require(script.Parent:WaitForChild("Courses"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local MAX_BOTS = 7
-- target cruise speeds per bot (difficulty spread; rubber-band scales these)
-- Halved with the casual rebalance (docs/15 P1) to match the slower player kart.
local BOT_SPEEDS = { 31, 34, 37, 39, 42, 44, 47 }
-- rigs get faster as parts are bought and upgraded, so later worlds field faster bots
local WORLD_PACE = { 1, 1.06, 1.12, 1.18 }
local RUBBERBAND_RANGE = 700 -- studs of gap at which the full factor applies
local RUBBERBAND_MIN, RUBBERBAND_MAX = 0.85, 1.25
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

export type Config = { count: number, cruiseOverride: number?, rivalId: string? }
type Bot = {
	name: string,
	dist: number,
	cruise: number,
	finished: boolean,
	frozenUntil: number,
	slowUntil: number,
	attackAt: number,
}
type BotGrid = {
	line: SplineUtil.Spline,
	first: number, -- grid places taken by players
	pace: number,
	bots: { Bot },
	moving: boolean,
	home: { [any]: number }, -- when each bot or player crossed the line
	lastAttack: number,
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
	local dists, frozen = {}, {}
	for i, bot in grid.bots do
		dists[i] = bot.dist
		frozen[i] = now < bot.frozenUntil
	end
	for player in heat.members do
		stateRemote:FireClient(player, heat.id, now, dists, frozen)
	end
end

local function lineUp(grid: BotGrid)
	grid.moving = false
	table.clear(grid.home)
	for i, bot in grid.bots do
		bot.dist = -Grid.slot(grid.first + i).Z
		bot.finished = false
		bot.frozenUntil, bot.slowUntil = 0, 0
		bot.attackAt = os.clock() + 9 + i * 3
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
		pace = WORLD_PACE[Tracks.byId[heat.courseId].world] or 1,
		bots = {},
		moving = false,
		home = {},
		lastAttack = 0,
		sinceSend = 0,
		sincePlaces = 0,
	}
	local looks = {}
	for i = 1, math.clamp(config.count, 0, MAX_BOTS) do
		-- a Showdown puts that course's rival, in their own paint, in the first rig
		local who = i == 1 and config.rivalId and Rivals.byId[config.rivalId] or Rivals.list[(i * 5) % #Rivals.list + 1]
		grid.bots[i] = {
			name = who.name,
			dist = 0,
			cruise = config.cruiseOverride or BOT_SPEEDS[i] * grid.pace,
			finished = false,
			frozenUntil = 0,
			slowUntil = 0,
			attackAt = 0,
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

-- ============ hits on players ============
local function hitRacer(player: Player, seconds: number, from: string)
	local fx = remotes:FindFirstChild("GadgetFx") :: RemoteEvent?
	if not fx then
		return
	end
	if os.clock() < ((player:GetAttribute("ShieldUntil") :: number?) or 0) then
		fx:FireClient(player, { action = "shieldBlocked" })
	else
		fx:FireClient(player, { action = "stalled", duration = math.clamp(seconds, 0.6, 2.2), from = from })
	end
end

local WARNING = 1.3 -- seconds of notice: long enough to raise a Glass Dome
local ATTACK_REACH = 260

-- a bot close behind (or beside) a player takes a shot, with warning
local function maybeAttack(heat: RaceState.Heat, grid: BotGrid, bot: Bot, now: number)
	if now < bot.attackAt or now - grid.lastAttack < 7 then
		return
	end
	for player in heat.members do
		local dist = progressOf(player).dist
		local gap = dist - bot.dist
		if RaceState.isRacing(player) and dist > 300 and gap > -20 and gap < ATTACK_REACH then
			bot.attackAt = now + 16 + math.random() * 10
			grid.lastAttack = now
			local fx = remotes:FindFirstChild("GadgetFx") :: RemoteEvent?
			if fx then
				fx:FireClient(player, { action = "incoming", from = bot.name, seconds = WARNING })
			end
			task.delay(WARNING, function()
				if grids[heat] == grid and RaceState.isRacing(player) and not bot.finished then
					hitRacer(player, 0.9, bot.name)
				end
			end)
			return
		end
	end
	bot.attackAt = now + 3
end

-- ============ gadget effects (from GadgetService) ============
task.spawn(function()
	local bus = ServerStorage:WaitForChild("BotEffectBus", 30) :: BindableEvent?
	if not bus then
		return
	end
	bus.Event:Connect(function(fromPlayer: Player, effect: { [string]: any })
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
		local candidates: { { bot: Bot?, player: Player?, gap: number } } = {}
		for _, bot in grid.bots do
			if not bot.finished and inReach(bot.dist) then
				table.insert(candidates, { bot = bot, gap = math.abs(bot.dist - from) })
			end
		end
		for other in heat.members do
			local dist = progressOf(other).dist
			if other ~= fromPlayer and RaceState.isRacing(other) and inReach(dist) then
				table.insert(candidates, { player = other, gap = math.abs(dist - from) })
			end
		end
		table.sort(candidates, function(a, b)
			return a.gap < b.gap
		end)

		local hits: { string } = {}
		for i = 1, math.min(effect.targets or #candidates, #candidates) do
			local hitPlayer, bot = candidates[i].player, candidates[i].bot
			table.insert(hits, hitPlayer and hitPlayer.DisplayName or bot and bot.name or "")
			if hitPlayer then
				hitRacer(hitPlayer, (effect.stallTime or 0) + (effect.slowTime or 0) * 0.5, fromPlayer.DisplayName)
			elseif bot then
				if effect.slowTime then
					bot.slowUntil = os.clock() + effect.slowTime
				end
				if effect.knockback then
					bot.dist = math.max(bot.dist - effect.knockback, 0)
				end
				if effect.stallTime then
					bot.frozenUntil = os.clock() + effect.stallTime
				end
			end
		end
		local fx = remotes:FindFirstChild("GadgetFx") :: RemoteEvent?
		if fx then
			fx:FireClient(fromPlayer, { action = "hits", names = hits })
		end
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
	-- only forward-ish movement (avoids snapping across switchbacks), and no further than
	-- anyone could have driven: others' places and the bots' pace depend on this
	if d > prog.dist - 80 and d <= RaceState.reach(player) then
		prog.dist = math.max(prog.dist, d)
		prog.hint = hint
	end
end

local function moveBots(heat: RaceState.Heat, grid: BotGrid, lead: number, now: number, dt: number)
	for _, bot in grid.bots do
		if bot.finished or now < bot.frozenUntil then
			continue
		end
		local gap = lead - bot.dist
		local rubber = math.clamp(1 + (gap / RUBBERBAND_RANGE) * 0.35, RUBBERBAND_MIN, RUBBERBAND_MAX)
		local tangent = grid.line:TangentAt(math.max(bot.dist, 0))
		local slope = math.clamp(1 + math.max(-tangent.Y, 0) * 1.2, 1, SLOPE_SPEED_BONUS)
		local slow = now < bot.slowUntil and 0.5 or 1
		maybeAttack(heat, grid, bot, now)
		bot.dist += bot.cruise * rubber * slope * slow * dt
		if bot.dist >= grid.line.total - PAD_HALF then
			grid.home[bot] = grid.home[bot] or now
		end
		if bot.dist >= grid.line.total then
			bot.finished = true
			bot.dist = grid.line.total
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
		local lead = 0 -- furthest player: the rubber-band reference
		for player in heat.members do
			follow(player, grid.line)
			lead = math.max(lead, progressOf(player).dist)
		end
		moveBots(heat, grid, lead, now, dt)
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
