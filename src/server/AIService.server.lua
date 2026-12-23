--!strict
-- M2 (docs/13 W2.1–W2.6): bot opponents on the racing line + live positions.
-- Bots are kinematic followers of a Catmull-Rom line built from the respawn
-- nodes — smooth, cheap, deterministic. (Physical bot karts: later milestone.)
-- They wait at the start, go when the player launches, and finish places lock.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SplineUtil = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SplineUtil"))
local Tracks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tracks"))
local RaceLine = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RaceLine"))
local KartParts = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("KartParts"))
local Rivals = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rivals"))
local KartModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("KartModel"))

-- each bot gets its own deterministic mix of parts, so no two rigs match
local function botLoadout(i: number): { [string]: string }
	local out = {}
	for k, slot in KartParts.SLOTS do
		local parts = KartParts.bySlot[slot]
		out[slot] = parts[(i * (k + 1) + k * 2) % #parts + 1].id
	end
	return out
end

local BOT_COUNT = 7
local BOT_COLORS: { Color3 } = {}
for i = 1, BOT_COUNT do
	BOT_COLORS[i] = Rivals.list[(i * 5) % #Rivals.list + 1].color
end
-- target cruise speeds per bot (difficulty spread; rubber-band scales these)
-- Halved with the casual rebalance (docs/15 P1) to match the slower player kart.
local BOT_SPEEDS = { 31, 34, 37, 39, 42, 44, 47 }
-- rigs get faster as parts are bought and upgraded, so later worlds field faster bots
local WORLD_PACE = { 1, 1.06, 1.12, 1.18 }
local RUBBERBAND_RANGE = 700 -- studs of gap at which the full factor applies
local RUBBERBAND_MIN, RUBBERBAND_MAX = 0.85, 1.25
local SLOPE_SPEED_BONUS = 1.4 -- downhill tangent multiplier cap

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local launchRemote = remotes:WaitForChild("RequestLaunch") :: RemoteEvent
local respawnRemote = remotes:WaitForChild("RequestRespawn") :: RemoteEvent

-- ============ racing line ============
local function buildSpline(): SplineUtil.Spline?
	return RaceLine.fromTrack(workspace:WaitForChild("Track", 120))
end

local line: SplineUtil.Spline? = buildSpline()

-- ============ bot karts ============
type Bot = {
	model: Model,
	chassis: Part,
	dist: number,
	lateral: number,
	cruise: number,
	finished: boolean,
	place: number?,
	frozenUntil: number,
	slowUntil: number,
	attackAt: number,
	tag: TextLabel,
	baseColor: Color3,
	paint: { BasePart }, -- body parts tinted when frozen
}

local botsFolder = Instance.new("Folder")
botsFolder.Name = "Bots"
botsFolder.Parent = workspace

local bots: { Bot } = {}
local raceActive = false
local finishCounter = 0
local activeBotCount = BOT_COUNT
local cruiseOverride: number? = nil

local function makeBot(i: number): Bot
	local model = Instance.new("Model")
	model.Name = "BotKart_" .. i

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Vector3.new(6, 2, 9)
	chassis.Color = BOT_COLORS[i]
	chassis.Material = Enum.Material.SmoothPlastic
	chassis.Anchored = true
	chassis.CanCollide = false -- ghosts in M2; physical bumping is a later milestone
	chassis.Parent = model
	model.PrimaryPart = chassis

	local paint = KartModel.Build(model, chassis, { loadout = botLoadout(i), paint = BOT_COLORS[i], driver = true }, false)

	-- name tag, so rivals read as people
	local tag = Instance.new("BillboardGui")
	tag.Name = "Tag"
	tag.Size = UDim2.fromOffset(150, 26)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 9.5, 0)
	tag.MaxDistance = 220
	local tagText = Instance.new("TextLabel")
	tagText.Size = UDim2.fromScale(1, 1)
	tagText.BackgroundTransparency = 1
	tagText.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
	tagText.TextSize = 18
	tagText.TextColor3 = Color3.fromRGB(255, 244, 220)
	tagText.TextStrokeTransparency = 0.5
	tagText.Text = Rivals.list[(i * 5) % #Rivals.list + 1].name
	tagText.Parent = tag
	tag.Adornee = chassis
	tag.Parent = model

	model.Parent = botsFolder

	return {
		model = model,
		chassis = chassis,
		dist = -(i * 9), -- staggered grid behind the line
		lateral = (i - (BOT_COUNT + 1) / 2) * 4.5,
		cruise = BOT_SPEEDS[i],
		finished = false,
		place = nil,
		frozenUntil = 0,
		slowUntil = 0,
		attackAt = 0,
		tag = tagText,
		baseColor = BOT_COLORS[i],
		paint = paint,
	}
end

local function paintBot(bot: Bot, color: Color3)
	for _, part in bot.paint do
		part.Color = color
	end
end

local function poseBot(bot: Bot)
	local l = line
	if not l then
		return
	end
	local d = math.max(bot.dist, 0)
	-- drift gently across the lane instead of running on rails
	local weave = math.sin(d / 95 + bot.cruise) * 5 * math.clamp(d / 200, 0, 1)
	bot.model:PivotTo(RaceLine.frameAt(l, d) * CFrame.new(bot.lateral + weave, 1, 0))
end

local function resetBots()
	raceActive = false
	finishCounter = 0
	for i, bot in bots do
		bot.dist = -(i * 9)
		bot.finished = false
		bot.place = nil
		bot.frozenUntil = 0
		bot.slowUntil = 0
		bot.attackAt = os.clock() + 9 + i * 3
		paintBot(bot, bot.baseColor)
		local active = i <= activeBotCount
		bot.model.Parent = active and botsFolder or nil
		if active then
			poseBot(bot)
		end
	end
end

for i = 1, BOT_COUNT do
	local bot = makeBot(i)
	table.insert(bots, bot)
	poseBot(bot)
end

-- ============ player progress tracking ============
type Progress = { dist: number, hint: number }
local playerProgress: { [Player]: Progress } = {}

local function trackPlayer(player: Player)
	playerProgress[player] = { dist = 0, hint = 1 }
end
Players.PlayerAdded:Connect(trackPlayer)
for _, p in Players:GetPlayers() do
	trackPlayer(p)
end
Players.PlayerRemoving:Connect(function(p)
	playerProgress[p] = nil
end)

-- ============ race control ============
launchRemote.OnServerEvent:Connect(function()
	if not raceActive then
		raceActive = true
	end
end)

respawnRemote.OnServerEvent:Connect(function(player, nodeIdx)
	if (tonumber(nodeIdx) or 1) <= 1 then
		if not player:GetAttribute("InGroupRace") then
			resetBots() -- one player restarting must not restart everyone's race
		end
		local prog = playerProgress[player]
		if prog then
			prog.dist = 0
			prog.hint = 1
		end
	end
end)

-- ============ per-challenge bot grid config (from ChallengeService) ============
local ServerStorage = game:GetService("ServerStorage")
task.spawn(function()
	local bus = ServerStorage:WaitForChild("BotConfigBus", 30) :: BindableEvent?
	if not bus then
		return
	end
	bus.Event:Connect(function(config: { count: number?, cruiseOverride: number?, rivalId: string? })
		activeBotCount = math.clamp(config.count or BOT_COUNT, 0, BOT_COUNT)
		cruiseOverride = config.cruiseOverride
		-- a Showdown puts that track's rival, in their own paint, in the first rig
		local rival = config.rivalId and Rivals.byId[config.rivalId]
		local lead = bots[1]
		lead.baseColor = rival and rival.color or BOT_COLORS[1]
		lead.tag.Text = rival and rival.name or Rivals.list[5 % #Rivals.list + 1].name
		resetBots()
	end)
end)

-- ============ track swaps rebuild the racing line ============
task.spawn(function()
	local bus = ServerStorage:WaitForChild("TrackChangedBus", 60) :: BindableEvent?
	if not bus then
		return
	end
	bus.Event:Connect(function()
		line = buildSpline()
		for _, prog in playerProgress do
			prog.dist = 0
			prog.hint = 1
		end
		resetBots()
	end)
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
local lastAttack = 0

-- a bot close behind (or beside) the leading player takes a shot, with warning
local function maybeAttack(bot: Bot, now: number)
	if now < bot.attackAt or now - lastAttack < 7 then
		return
	end
	for player, prog in playerProgress do
		local gap = prog.dist - bot.dist
		if prog.dist > 300 and gap > -20 and gap < ATTACK_REACH then
			bot.attackAt = now + 16 + math.random() * 10
			lastAttack = now
			local fx = remotes:FindFirstChild("GadgetFx") :: RemoteEvent?
			if fx then
				fx:FireClient(player, { action = "incoming", from = bot.tag.Text, seconds = WARNING })
			end
			task.delay(WARNING, function()
				if raceActive and player.Parent and not bot.finished then
					hitRacer(player, 0.9, bot.tag.Text)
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
		local prog = playerProgress[fromPlayer]
		local playerDist = prog and prog.dist or 0

		-- collect candidates by along-track distance from the caster
		local candidates: { { bot: Bot?, player: Player?, gap: number } } = {}
		for _, bot in bots do
			if bot.finished then
				continue
			end
			local gap = bot.dist - playerDist
			if effect.behindOnly and gap >= 0 then
				continue
			end
			if effect.aheadOnly and gap <= 0 then
				continue
			end
			if effect.range and math.abs(gap) > effect.range then
				continue
			end
			if bot.model.Parent then
				table.insert(candidates, { bot = bot, gap = math.abs(gap) })
			end
		end
		-- in a group race, other players are fair game too
		if fromPlayer:GetAttribute("InGroupRace") then
			for other, otherProg in playerProgress do
				local gap = otherProg.dist - playerDist
				local inRange = not effect.range or math.abs(gap) <= effect.range
				local rightSide = not (effect.behindOnly and gap >= 0) and not (effect.aheadOnly and gap <= 0)
				if other ~= fromPlayer and other:GetAttribute("InGroupRace") and inRange and rightSide then
					table.insert(candidates, { player = other, gap = math.abs(gap) })
				end
			end
		end
		table.sort(candidates, function(a, b)
			return a.gap < b.gap
		end)

		local maxTargets = effect.targets or #candidates
		for i = 1, math.min(maxTargets, #candidates) do
			local hitPlayer = candidates[i].player
			if hitPlayer then
				hitRacer(hitPlayer, (effect.stallTime or 0) + (effect.slowTime or 0) * 0.5, fromPlayer.DisplayName)
				continue
			end
			local bot = candidates[i].bot :: Bot
			if effect.slowTime then
				bot.slowUntil = os.clock() + effect.slowTime
			end
			if effect.knockback then
				bot.dist = math.max(bot.dist - effect.knockback, 0)
			end
			if effect.stallTime then
				bot.frozenUntil = os.clock() + effect.stallTime
			end
			poseBot(bot)
		end
	end)
end)

-- ============ main loop ============
local positionTick = 0

RunService.Heartbeat:Connect(function(dt)
	if not raceActive then
		return
	end
	local l = line
	if not l then
		return
	end

	-- furthest player progress (rubber-band reference)
	local leadPlayerDist = 0
	for player, prog in playerProgress do
		local kart = workspace:FindFirstChild(player.Name .. "_Kart")
		local chassis = kart and kart:FindFirstChild("Chassis")
		if chassis and chassis:IsA("BasePart") then
			local d, hint = l:NearestDist(chassis.Position, prog.hint)
			-- only accept forward-ish movement (avoids snapping across switchbacks)
			if d > prog.dist - 80 then
				prog.dist = math.max(prog.dist, d)
				prog.hint = hint
			end
			leadPlayerDist = math.max(leadPlayerDist, prog.dist)
		end
	end

	-- advance bots
	local now = os.clock()
	local track = Tracks.byId[(workspace:GetAttribute("ActiveTrackId") :: string?) or ""]
	local pace = track and WORLD_PACE[track.world] or 1
	for i, bot in bots do
		if bot.finished or i > activeBotCount then
			continue
		end
		if now < bot.frozenUntil then
			paintBot(bot, Color3.fromRGB(150, 220, 255))
			continue
		elseif bot.paint[1] and bot.paint[1].Color ~= bot.baseColor then
			paintBot(bot, bot.baseColor)
		end
		local gap = leadPlayerDist - bot.dist
		local rubber = math.clamp(1 + (gap / RUBBERBAND_RANGE) * 0.35, RUBBERBAND_MIN, RUBBERBAND_MAX)
		local tangent = l:TangentAt(math.max(bot.dist, 0))
		local slope = math.clamp(1 + math.max(-tangent.Y, 0) * 1.2, 1, SLOPE_SPEED_BONUS)
		local cruise = cruiseOverride or bot.cruise * pace
		local slow = now < bot.slowUntil and 0.5 or 1
		maybeAttack(bot, now)
		bot.dist += cruise * rubber * slope * slow * dt
		if bot.dist >= l.total then
			bot.finished = true
			finishCounter += 1
			bot.place = finishCounter
			bot.dist = l.total
		end
		poseBot(bot)
	end

	-- live positions for players (10x/s)
	positionTick += dt
	if positionTick >= 0.1 then
		positionTick = 0
		-- racing players (started moving) count in each other's positions
		local racingPlayers = 0
		for _, prog in playerProgress do
			if prog.dist > 5 then
				racingPlayers += 1
			end
		end
		racingPlayers = math.max(racingPlayers, 1)
		for player, prog in playerProgress do
			local ahead = 0
			for i, bot in bots do
				if i <= activeBotCount and bot.dist > prog.dist then
					ahead += 1
				end
			end
			for other, otherProg in playerProgress do
				if other ~= player and otherProg.dist > 5 and otherProg.dist > prog.dist then
					ahead += 1
				end
			end
			player:SetAttribute("RacePosition", ahead + 1)
			player:SetAttribute("RacersTotal", activeBotCount + racingPlayers)
		end
	end
end)
