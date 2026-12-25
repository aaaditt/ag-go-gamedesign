--!strict
-- Group races. Everyone at the GROUP RACE gate votes on one of three courses, then lines
-- up together with a shared countdown; bots fill the rest of the grid. After the race the
-- crew is asked: rematch, or vote on the next course? Several groups can run at once.
--
-- The server decides everything. A client may only say "I want in", "I want out", "course
-- 1, 2 or 3" and "rematch or next", each checked here. Nobody is ever pulled into a race
-- they didn't ask for: whoever starts, leaves or rebuilds something else in the meantime
-- has a different heat by then, and drops out.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Grid = require(Shared:WaitForChild("Grid"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Bots = require(script.Parent:WaitForChild("Bots"))
local Courses = require(script.Parent:WaitForChild("Courses"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local lobbyUiRemote = remotes:WaitForChild("LobbyUi") :: RemoteEvent

local function remote(name: string): RemoteEvent
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local groupRaceRemote = remote("GroupRace") -- the countdown
local joinQueueRemote = remote("JoinMpQueue")
-- to the server: ("vote", 1..3) | ("leave") | ("answer", "rematch" | "next" | "no")
-- to a client: what its vote or its crew looks like now; see tellGate and tellCrew
local voteRemote = remote("GroupVote")

local spawnKartBus = ServerStorage:WaitForChild("SpawnKartBus", 60) :: BindableEvent

local VOTE_TIME = 15 -- from the first racer at the gate
local LATE_TIME = 7 -- at least this long for somebody who has just joined...
local VOTE_MAX = 30 -- ...but the first one never waits longer than this
local ALL_VOTED = 3 -- everybody has chosen: go sooner
local PICKED_TIME = 3 -- to see what won, while the course gets built
local ANSWER_TIME = 15 -- after the last racer is home
local CHOICES = 3

type Heat = RaceState.Heat
type Member = { heat: Heat?, choice: number? } -- heat: the one they were in when they joined
type Gate = {
	members: { [Player]: Member },
	order: { Player }, -- by arrival: who stands where on the grid
	options: { string },
	last: string?, -- the course this crew has just raced
	opened: number,
	endsAt: number,
	picked: string?,
	why: string?, -- votes | tie | nobody | rematch
}
type Answer = "rematch" | "next" | "no"
type Crew = { heat: Heat, answers: { [Player]: Answer | false }, gone: { [Player]: boolean }, endsAt: number?, racing: number }

local gates: { Gate } = {}
local crews: { [Heat]: Crew } = {}
local rng = Random.new()

-- ============ who may race what ============
local function mayRace(player: Player, id: string): boolean
	local stars = (player:GetAttribute("TotalStars") :: number?) or 0
	return player:GetAttribute("AdminUnlockAll") == true or Tracks.openTo(id, stars)
end

-- one member who has it open brings the others along
local function openToGate(gate: Gate, id: string): boolean
	for _, p in gate.order do
		if mayRace(p, id) then
			return true
		end
	end
	return false
end

-- Keeps the choices they can race and fills up with new ones, from different worlds
-- where possible. The course they have just raced only comes back when nothing else is
-- left; the first world is open to everyone, so with it there are always three.
local function fillOptions(gate: Gate)
	local old = gate.options
	local kept: { [string]: boolean } = {}
	local worlds: { [number]: boolean } = {}
	for _, id in old do
		if openToGate(gate, id) then
			kept[id] = true
			worlds[Tracks.byId[id].world] = true
		end
	end
	local pool: { string } = {}
	for _, t in Tracks.list do
		if not kept[t.id] and t.id ~= gate.last and openToGate(gate, t.id) then
			table.insert(pool, t.id)
		end
	end
	rng:Shuffle(pool)
	local weekly = workspace:GetAttribute("WeeklyCourse") -- pays double, so worth offering
	local at = type(weekly) == "string" and table.find(pool, weekly) or nil
	if at then
		table.insert(pool, 1, table.remove(pool, at) :: string)
	end
	if gate.last and not kept[gate.last] and openToGate(gate, gate.last) then
		table.insert(pool, gate.last)
	end
	local function draw(): string?
		for i, id in pool do
			if id ~= gate.last and not worlds[Tracks.byId[id].world] then
				return table.remove(pool, i)
			end
		end
		return table.remove(pool, 1)
	end
	local options = {}
	for i = 1, CHOICES do
		local id: string? = old[i]
		if not (id and kept[id]) then
			id = draw()
			for _, member in gate.members do
				if member.choice == i then
					member.choice = nil -- they voted for something that is gone
				end
			end
		end
		if id then
			worlds[Tracks.byId[id].world] = true
			table.insert(options, id)
		end
	end
	gate.options = options
end

-- ============ telling the players ============
local function count(gate: Gate): { number }
	local votes = table.create(CHOICES, 0)
	for _, member in gate.members do
		if member.choice then
			votes[member.choice] += 1
		end
	end
	return votes
end

-- times are workspace:GetServerTimeNow(), so every screen counts down together
local function shared(at: number): number
	return workspace:GetServerTimeNow() + at - os.clock()
end

local function send(player: Player, message: { [string]: any })
	if player.Parent then -- the clock below clears out anyone who has just disconnected
		voteRemote:FireClient(player, message)
	end
end

local function tellGate(gate: Gate)
	local voters = {}
	for _, p in gate.order do
		table.insert(voters, { id = p.UserId, name = p.DisplayName, choice = gate.members[p].choice or 0 })
	end
	for _, p in gate.order do
		send(p, {
			phase = gate.picked and "picked" or "vote",
			options = gate.options,
			voters = voters,
			endsAt = shared(gate.endsAt),
			picked = gate.picked,
			why = gate.why,
		})
	end
end

local function tellCrew(crew: Crew)
	local mates = {}
	for p, answer in crew.answers do
		table.insert(mates, { id = p.UserId, name = p.DisplayName, answer = answer or "" })
	end
	for p in crew.answers do
		send(p, {
			phase = "again",
			course = crew.heat.courseId,
			mates = mates,
			racing = crew.racing,
			endsAt = crew.endsAt and shared(crew.endsAt) or nil,
		})
	end
end

local function close(player: Player, why: string?)
	send(player, { phase = "none", why = why })
end

-- for everybody who isn't in it: when the next one starts, and how many are waiting
local function announce()
	local waiting: Gate? = nil
	for _, gate in gates do
		if not gate.picked and #gate.order < Grid.SIZE then
			waiting = gate
			break
		end
	end
	local at = waiting and shared(waiting.endsAt) or nil
	local told = workspace:GetAttribute("GroupRaceAt") :: number?
	if not (at and told) or math.abs(at - told) > 0.3 then -- the same moment never comes out quite equal
		workspace:SetAttribute("GroupRaceAt", at)
	end
	workspace:SetAttribute("GroupRaceWaiting", waiting and #waiting.order or 0)
	local on = 0
	for _ in crews do
		on += 1
	end
	workspace:SetAttribute("GroupRacesOn", on)
end

-- ============ the gate ============
local function gateOf(player: Player): Gate?
	for _, gate in gates do
		if gate.members[player] then
			return gate
		end
	end
	return nil
end

local function dropFromGate(gate: Gate, player: Player, why: string?)
	gate.members[player] = nil
	local i = table.find(gate.order, player)
	if i then
		table.remove(gate.order, i)
	end
	close(player, why)
	if #gate.order == 0 then
		local at = table.find(gates, gate)
		if at then
			table.remove(gates, at)
		end
	end
end

local function hurry(gate: Gate)
	if #gate.order == 1 and #Players:GetPlayers() > 1 then
		return -- a friend may be on the way over
	end
	for _, member in gate.members do
		if not member.choice then
			return
		end
	end
	gate.endsAt = math.min(gate.endsAt, os.clock() + ALL_VOTED)
end

-- Puts people at a gate that is still voting and has room for all of them, or opens one.
local function gather(players: { Player }, last: string?)
	local now = os.clock()
	local gate: Gate? = nil
	for _, g in gates do
		if not g.picked and #g.order + #players <= Grid.SIZE then
			gate = g
			break
		end
	end
	local target: Gate
	if gate then
		target = gate
		target.endsAt = math.min(math.max(target.endsAt, now + LATE_TIME), target.opened + VOTE_MAX)
	else
		target = { members = {}, order = {}, options = {}, last = last, opened = now, endsAt = now + VOTE_TIME, picked = nil, why = nil }
		table.insert(gates, target)
	end
	for _, p in players do
		target.members[p] = { heat = RaceState.currentHeat(p), choice = nil }
		table.insert(target.order, p)
	end
	fillOptions(target)
	tellGate(target)
	announce()
end

local function settle(gate: Gate, id: string, why: string)
	gate.picked, gate.why = id, why
	gate.endsAt = os.clock() + PICKED_TIME
	tellGate(gate)
	task.spawn(Courses.ensure, id) -- build it while they look at the result
end

local function pick(gate: Gate)
	fillOptions(gate) -- an unlock may have been switched off since
	local votes = count(gate)
	local most = 0
	for i in gate.options do
		most = math.max(most, votes[i])
	end
	local best = {}
	for i, id in gate.options do
		if votes[i] == most then
			table.insert(best, id)
		end
	end
	local why = "votes"
	if most == 0 then
		why = "nobody"
	elseif #best > 1 then
		why = "tie"
	end
	settle(gate, best[rng:NextInteger(1, #best)], why)
end

-- ============ the race ============
local ready: { [Player]: Heat } = {}
groupRaceRemote.OnServerEvent:Connect(function(player)
	local heat = RaceState.currentHeat(player)
	if heat then
		ready[player] = heat
	end
end)
Players.PlayerRemoving:Connect(function(player)
	ready[player] = nil
end)

-- Slower rigs are lifted halfway to the best one here, so that driving decides (docs/19,
-- 0.11). KartController drives with it. Bots don't count, and alone there is nobody to catch.
local function lift(racers: { Player })
	local best = 0
	local own: { [Player]: number } = {}
	for _, p in racers do
		own[p] = (p:GetAttribute("StatTopSpeed") :: number?) or 1
		best = math.max(best, own[p])
	end
	for p, top in own do
		p:SetAttribute("LiftTop", best - top > 0.01 and top + (best - top) / 2 or 0)
	end
end
local function unlift(player: Player)
	if player:GetAttribute("LiftTop") then
		player:SetAttribute("LiftTop", nil)
	end
end
RaceState.onLeave(unlift)
local function watchLift(player: Player)
	player:GetAttributeChangedSignal("InGroupRace"):Connect(function()
		if not player:GetAttribute("InGroupRace") then
			unlift(player)
		end
	end)
end
Players.PlayerAdded:Connect(watchLift)
for _, p in Players:GetPlayers() do
	watchLift(p)
end

local function start(gate: Gate)
	local id = gate.picked :: string
	local racers: { Player } = {}
	for _, p in gate.order do
		local humanoid = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			table.insert(racers, p)
			close(p, "start") -- the client locks its launcher until the countdown is over
		else
			close(p, "missed")
		end
	end
	if #racers == 0 then
		return
	end
	local heat = RaceState.startGroup(racers, id)
	lift(racers) -- before anybody can launch: a lifted run sets no records
	if #racers > 1 then -- a crew; somebody alone has the normal results buttons
		crews[heat] = { heat = heat, answers = {}, gone = {}, endsAt = nil, racing = #racers }
	end
	for _, p in racers do
		spawnKartBus:Fire(p)
		lobbyUiRemote:FireClient(p, { action = "enteredPlay" })
	end
	-- synchronized countdown: clients hold the launcher until GO, and it starts once
	-- everybody has the course
	heat.startedAt = os.clock() + 60 -- nobody may launch yet
	task.wait(0.4)
	for _, p in racers do
		if heat.members[p] then
			groupRaceRemote:FireClient(p, { action = "ready?", course = id })
		end
	end
	local latest = os.clock() + 8
	repeat
		task.wait(0.1)
		local waiting = false
		for _, p in racers do
			waiting = waiting or (heat.members[p] ~= nil and ready[p] ~= heat)
		end
	until not waiting or os.clock() > latest
	heat.startedAt = os.clock() - 0.5
	for _, p in racers do
		if heat.members[p] then
			groupRaceRemote:FireClient(p, { action = "countdown", seconds = 3 })
		end
	end
	task.wait(3)
	Bots.go(heat)
end

-- ============ after the race ============
RaceState.onFinish(function(player)
	local heat = RaceState.currentHeat(player)
	local crew = heat and crews[heat]
	if crew and not crew.gone[player] and crew.answers[player] == nil then
		crew.answers[player] = false -- home, no answer yet
		tellCrew(crew)
	end
end)

-- off for another run: neither this crew nor a vote waits for them
RaceState.onLaunch(function(player)
	local heat = RaceState.currentHeat(player)
	local crew = heat and crews[heat]
	if crew and crew.answers[player] ~= nil then
		crew.answers[player] = nil
		crew.gone[player] = true
		close(player)
		tellCrew(crew)
	end
	local gate = gateOf(player)
	if gate then
		dropFromGate(gate, player, "left")
		tellGate(gate)
		announce()
	end
end)

local function stillRacing(crew: Crew): number
	local n = 0
	for p in crew.heat.members do
		if not crew.gone[p] and RaceState.isRacing(p) then
			n += 1
		end
	end
	return n
end

local function decide(crew: Crew)
	crews[crew.heat] = nil
	local staying: { Player } = {}
	local rematch, onward = 0, 0
	for p, answer in crew.answers do
		if answer == "rematch" or answer == "next" then
			table.insert(staying, p)
			rematch += answer == "rematch" and 1 or 0
			onward += answer == "next" and 1 or 0
		else
			close(p)
		end
	end
	if #staying == 0 then
		return
	end
	local last = crew.heat.courseId
	if rematch > onward then
		local now = os.clock()
		local gate: Gate = { members = {}, order = staying, options = { last }, last = nil, opened = now, endsAt = now, picked = nil, why = nil }
		for _, p in staying do
			gate.members[p] = { heat = crew.heat, choice = 1 }
		end
		table.insert(gates, gate)
		settle(gate, last, "rematch")
	else
		gather(staying, last)
	end
end

-- ============ what clients ask for ============
local lastAsk: { [Player]: number } = {}
local lastLeft: { [Player]: number } = {}
local function tooSoon(player: Player): boolean
	local now = os.clock()
	if now - (lastAsk[player] or 0) < 0.12 then
		return true
	end
	lastAsk[player] = now
	return false
end

joinQueueRemote.OnServerEvent:Connect(function(player)
	-- only on foot: at a start line or on the road you are already in a heat
	if tooSoon(player) or gateOf(player) or RaceState.currentHeat(player) or not player.Character then
		return
	end
	if os.clock() - (lastLeft[player] or 0) < 3 then
		return -- they have just left and are still standing in the gate
	end
	gather({ player })
end)

voteRemote.OnServerEvent:Connect(function(player, ask, value)
	if tooSoon(player) then
		return
	end
	if ask == "vote" then
		local gate = gateOf(player)
		if not gate or gate.picked or type(value) ~= "number" then
			return
		end
		local choice = value :: number
		if choice % 1 ~= 0 or choice < 1 or choice > #gate.options then
			return
		end
		gate.members[player].choice = choice
		hurry(gate)
		tellGate(gate)
		announce()
	elseif ask == "leave" then
		local gate = gateOf(player)
		if gate then
			lastLeft[player] = os.clock()
			dropFromGate(gate, player)
			if not gate.picked then
				hurry(gate) -- they may have been the only one still thinking
			end
			tellGate(gate)
			announce()
		end
	elseif ask == "answer" and (value == "rematch" or value == "next" or value == "no") then
		local heat = RaceState.currentHeat(player)
		local crew = heat and crews[heat]
		if not crew or crew.answers[player] == nil then
			return
		end
		if value == "no" then
			crew.answers[player] = nil
			crew.gone[player] = true
			close(player)
		else
			crew.answers[player] = value :: Answer
		end
		tellCrew(crew)
	end
end)

-- ============ the clock ============
local function runGate(gate: Gate, now: number)
	local before = #gate.order
	for i = before, 1, -1 do
		local p = gate.order[i]
		-- another heat than when they joined: they went and did something else
		if not p.Parent or RaceState.currentHeat(p) ~= gate.members[p].heat or RaceState.isRacing(p) then
			dropFromGate(gate, p, "left")
		end
	end
	if #gate.order == 0 then
		return
	end
	if #gate.order ~= before then
		if not gate.picked then
			hurry(gate)
		end
		tellGate(gate)
	end
	if gate.picked and now >= gate.endsAt then
		table.remove(gates, table.find(gates, gate) :: number)
		task.spawn(start, gate)
	elseif not gate.picked and (now >= gate.endsAt or #gate.order >= Grid.SIZE and now >= gate.opened + VOTE_TIME) then
		pick(gate)
	end
end

local function runCrew(crew: Crew, now: number)
	local changed = false
	for p in crew.answers do
		if not p.Parent or RaceState.currentHeat(p) ~= crew.heat then
			crew.answers[p] = nil
			close(p)
			changed = true
		end
	end
	if next(crew.heat.members) == nil then
		crews[crew.heat] = nil
		return
	end
	local racing = stillRacing(crew)
	if racing ~= crew.racing then
		crew.racing = racing
		changed = true
	end
	local waiting, home = 0, 0
	for _, answer in crew.answers do
		home += 1
		waiting += answer == false and 1 or 0
	end
	if racing == 0 and home > 0 then
		if not crew.endsAt then
			crew.endsAt = now + ANSWER_TIME
			changed = true
		end
		if waiting == 0 or now >= crew.endsAt :: number then
			decide(crew)
			return
		end
	elseif crew.heat.ended and home == 0 then
		crews[crew.heat] = nil -- nobody finished, or everybody has gone
		return
	end
	if changed then
		tellCrew(crew)
	end
end

Players.PlayerRemoving:Connect(function(p)
	lastAsk[p], lastLeft[p] = nil, nil
	-- the clock below clears them from gates and crews
end)

announce()
while true do
	task.wait(0.25)
	local now = os.clock()
	for _, gate in table.clone(gates) do
		runGate(gate, now)
	end
	for _, crew in table.clone(crews) do
		runCrew(crew, now)
	end
	announce() -- setting an attribute to what it already is costs nothing
end
