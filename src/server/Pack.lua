--!strict
-- How rivals race. Pure numbers, no instances, so it also runs offline (see docs/15, P26).
--
-- Every rival has an honest race: `u`, seconds of a clean run done so far, growing by its
-- `skill` each second and never looking at anybody. That alone decides who finishes ahead of
-- whom. Where it is on the road (`dist`) keeps the same order with the gaps squeezed, except
-- that two or three rivals per racer fight: they tuck in behind, attack, run alongside, lead
-- and slip up, in turns. Over the last fifth the fights settle into the honest order.
-- All of it is done by driving a little faster or slower (EFFORT), never by moving a rig.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Tuning = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning"))
local SplineUtil = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SplineUtil"))

local Pack = {}

-- ============ knobs ============
Pack.NEMESIS = 0.98 -- 1 is a clean run without skids or gadgets, about 4% off gold
Pack.FIELD = { 0.965, 0.93, 0.88, 0.82, 0.76, 0.7 } -- the rest, best first
Pack.FORM = 0.02 -- how much better or worse a rival may be on the day
Pack.NEWCOMER = 0.15 -- slower for someone without stars...
Pack.GROWN = 15 -- ...and not at all from this many
Pack.CLEAN = 0.96 -- gold is this much of a clean run (Challenges.GOLD)
Pack.MATCH = 0.985 -- once a racer's own pace is known, the nemesis is this much of it...
Pack.HELP = 0.2 -- ...and less for those below a clean run, by this much of what they lack
Pack.LEARN = 0.4 -- how much the latest race counts towards that pace
Pack.KNOWN = { 0.7, 1.42 } -- paces believed; 1 is a clean run, a full set of parts driven cleanly about 1.32
Pack.WORLD_TOP = { 1, 1.06, 1.12, 1.18 } -- the top-speed stat a world expects
Pack.RIG_SHARE = 0.6 -- how much of a better rig than that its rivals match
Pack.FIGHTERS = 3 -- rivals fighting each racer
Pack.AHEAD, Pack.BEHIND = 150, 110 -- studs the honest gaps are squeezed into
Pack.CLOSE_AHEAD, Pack.CLOSE_BEHIND = 75, 60 -- and for the fighters at the finish
Pack.EFFORT = { 0.8, 1.14 } -- of a rig's own pace at that spot: dawdling, and pressing on
Pack.BACK_EFFORT = 0.68 -- those at the back may dawdle more
Pack.WAITS = { 40, 120, 0.6 } -- from so far ahead of the nearest racer it may ease off more, down to this
Pack.BURST = 0.94 -- of a full skid boost, with flames showing
Pack.BURST_EVERY = 7 -- seconds, for one trying to catch up
Pack.SETTLE = { 0.8, 0.96 } -- share of the course over which fights give way to the honest order
Pack.ATTACK_EVERY = { 3.5, 6.5 } -- seconds between two attacks on the same racer
Pack.MASK_FIRST = { 12, 20 } -- seconds after the off before a rival uses its mask...
Pack.MASK_EVERY = { 22, 34 } -- ...and between two uses
Pack.MASK_MOST = 1.7 -- seconds an ability lasts, at most

-- ============ the road's own pace ============
export type Profile = { speed: { number }, time: { number }, flight: { boolean }, total: number, clean: number }
export type Flight = { from: number, to: number, speed: number }
local STEP = 10

-- `speed` is what KartController makes of this road with a starter rig and W held down.
-- Hazards, bends and jumps take some of that away: `time` is stretched so that the whole
-- course takes `seconds`, a measured clean run (Challenges' gold times come from the same).
function Pack.profile(line: SplineUtil.Spline, pads: { number }, flights: { Flight }, seconds: number): Profile
	local profile: Profile = { speed = {}, time = {}, flight = {}, total = line.total, clean = 1 }
	local lo, hi = Tuning.SlopeRange[1], Tuning.SlopeRange[2]
	local v, lift, boost, t = Tuning.DownhillMaxSpeed, 1, 0, 0
	for i = 1, math.ceil(line.total / STEP) + 1 do
		local d = (i - 1) * STEP
		local down = -line:TangentAt(math.min(d, line.total - 5)).Y
		local up = line:UpAt(d).Y
		local dt = STEP / v
		local steep, falling = math.clamp((down - lo) / (hi - lo), 0, 1), math.clamp((down - 0.5) / 0.4, 0, 1)
		local want = Tuning.SlopeCeiling[1] + (Tuning.SlopeCeiling[2] - Tuning.SlopeCeiling[1]) * steep + Tuning.PlungeLift * falling
		lift += (want - lift) * (1 - math.exp(-(want > lift and falling > 0 and 5 or 1.2) * dt))
		local cap = Tuning.DownhillMaxSpeed * lift
		boost -= dt
		for _, pad in pads do
			if d >= pad and d < pad + STEP then
				boost = Tuning.BoostPadDuration
				v = math.max(v, Tuning.DownhillMaxSpeed * Tuning.BoostPadLift)
			end
		end
		local pull = down > 0 and down * 26 + 1 or down * 21
		if v < cap or pull < 0 then
			v = math.min(v + pull * dt, math.max(v, cap))
		end
		if up < 0.85 then -- loops hold you up to speed
			v = math.max(v, Tuning.LoopSpeed)
		end
		v = math.max(v, Tuning.EngineTopSpeed)
		if v > cap and boost <= 0 then
			v = math.max(cap, v - Tuning.BoostFade * dt)
		end
		local shown, flying = v, false
		for _, f in flights do
			if d >= f.from and d < f.to then
				shown, flying = f.speed, true
			end
		end
		profile.speed[i], profile.time[i], profile.flight[i] = shown, t, flying
		t += STEP / shown
	end
	profile.clean = t / seconds
	for i, spent in profile.time do
		profile.time[i] = spent / profile.clean
	end
	return profile
end

local function at(list: { number }, d: number): number
	local x = math.clamp(d / STEP, 0, #list - 1.001)
	local i = math.floor(x)
	return list[i + 1] + (list[i + 2] - list[i + 1]) * (x - i)
end
function Pack.speedAt(profile: Profile, d: number): number
	return at(profile.speed, d)
end
-- seconds of a clean run it takes to get there; behind the line counts too
function Pack.timeAt(profile: Profile, d: number): number
	return d < 0 and d / Tuning.DownhillMaxSpeed or at(profile.time, d)
end

-- ============ the field ============
export type Racer = { dist: number, speed: number, u: number, nextAttack: number, settled: boolean }
export type Play = "none" | "chase" | "attack" | "side" | "lead" | "slip"
export type Rival = {
	index: number,
	nemesis: boolean,
	skill: number,
	react: number, -- seconds after the off
	surge: number, -- how hard it leaves
	hold: number,
	u: number,
	dist: number,
	speed: number,
	finished: boolean,
	frozenUntil: number,
	slowUntil: number,
	boostUntil: number,
	maskUntil: number, -- its mask is lit: a boost by another name
	maskAt: number, -- when it may be used next; 0 = not worked out yet
	slipUntil: number,
	slipAt: number,
	recoverUntil: number, -- hit just now: no fighting
	mark: Racer?, -- whom it fights
	play: Play,
	playUntil: number,
	offset: number, -- studs ahead of the mark it is after
	burstAt: number,
	burst: boolean, -- lit the flames this step
}
export type Field = {
	profile: Profile,
	rivals: { Rival },
	rig: number, -- times the starter rig's pace
	gentle: boolean, -- nobody leans on or blocks this lot
	startedAt: number?,
	nextShare: number,
}

local function between(range: { number }): number
	return range[1] + (range[2] - range[1]) * math.random()
end

function Pack.lineUp(rival: Rival, dist: number)
	rival.dist, rival.u, rival.speed, rival.finished = dist, dist / Tuning.DownhillMaxSpeed, 0, false
	rival.frozenUntil, rival.slowUntil, rival.boostUntil, rival.slipUntil, rival.recoverUntil = 0, 0, 0, 0, 0
	rival.slipAt = 0
	rival.maskUntil, rival.maskAt = 0, 0
	rival.mark, rival.play, rival.playUntil, rival.offset, rival.burstAt, rival.burst = nil, "none", 0, 0, 0, false
	-- everyone leaves hard: the nemesis with you, two who may beat you away, the rest in a bunch
	local quick = rival.nemesis or rival.index % 3 == 1
	rival.react = quick and math.random() * 0.12 or 0.1 + math.random() * 0.3
	rival.surge = quick and 143 + math.random() * 9 or 116 + math.random() * 22
	rival.hold = quick and 0.95 + math.random() * 0.4 or 0.7 + math.random() * 0.35
end

-- What a race says about somebody's pace. `form` 0: nothing known yet.
function Pack.learn(form: number, clean: number, seconds: number): number
	local pace = math.clamp(clean / math.max(seconds, 1), Pack.KNOWN[1], Pack.KNOWN[2])
	return form <= 0 and pace or form + (pace - form) * Pack.LEARN
end

-- How much better or worse than usual a field should be for this racer. It is settled before
-- the start: nobody speeds up in a race because somebody is winning it.
function Pack.shadeFor(form: number, stars: number, rig: number): number
	if form <= 0 then
		return -Pack.NEWCOMER * math.max(0, 1 - stars / Pack.GROWN)
	end
	local pace = math.clamp(form, Pack.KNOWN[1], Pack.KNOWN[2])
	return pace * (Pack.MATCH - Pack.HELP * math.max(1 - pace, 0)) / rig - Pack.NEMESIS
end

-- `shade`: an event may want its rival a little easier or harder
function Pack.newField(profile: Profile, count: number, world: number, shade: number): Field
	local rivals: { Rival } = {}
	for i = 1, count do
		local nemesis = i == count
		local base = nemesis and Pack.NEMESIS or Pack.FIELD[math.clamp(count - i, 1, #Pack.FIELD)]
		local rival: Rival = {
			index = i, nemesis = nemesis, skill = base + shade + 0.005 * (world - 1) + (math.random() * 2 - 1) * Pack.FORM,
			react = 0, surge = 0, hold = 0, u = 0, dist = 0, speed = 0, finished = false,
			frozenUntil = 0, slowUntil = 0, boostUntil = 0, maskUntil = 0, maskAt = 0, slipUntil = 0, slipAt = 0, recoverUntil = 0,
			mark = nil, play = "none", playUntil = 0, offset = 0, burstAt = 0, burst = false,
		}
		rivals[i] = rival
	end
	return { profile = profile, rivals = rivals, rig = 1, gentle = true, startedAt = nil, nextShare = 0 }
end

function Pack.newRacer(): Racer
	return { dist = 0, speed = 0, u = 0, nextAttack = 0, settled = false }
end

-- ============ who fights whom ============
local STUDS = 78 -- in a second of clean running
local function share(field: Field, racers: { Racer })
	local free: { [Rival]: boolean } = {}
	for _, rival in field.rivals do
		free[rival] = not rival.finished
	end
	local was: { [Rival]: Racer? } = {}
	for _, rival in field.rivals do
		was[rival] = rival.mark
		rival.mark = nil
	end
	local lead: Racer? = nil
	for _, racer in racers do
		if not lead or racer.dist > (lead :: Racer).dist then
			lead = racer
		end
	end
	local led = false
	for _, rival in field.rivals do -- the nemesis is after whoever leads
		if rival.nemesis and free[rival] and lead then
			rival.mark = lead
			free[rival] = false
			led = true
		end
	end
	local most = math.min(Pack.FIGHTERS, math.max(math.floor(#field.rivals / math.max(#racers, 1)), 1))
	for round = 1, most do
		for _, racer in racers do
			if round == 1 and racer == lead and led then
				continue -- has the nemesis
			end
			local best, bestCost = nil :: Rival?, math.huge
			for _, rival in field.rivals do
				if free[rival] then
					local cost = 0.5 * math.abs(rival.dist - racer.dist) + math.abs(rival.u - racer.u) * STUDS - (was[rival] == racer and 40 or 0)
					if cost < bestCost then
						best, bestCost = rival, cost
					end
				end
			end
			if best then
				best.mark = racer
				free[best] = false
			end
		end
	end
	for _, rival in field.rivals do
		if rival.mark ~= was[rival] then
			rival.play = "none"
		end
	end
end

-- ============ the honest order, squeezed ============
local function squeezed(rival: Rival, racers: { Racer }): number
	local above, below = nil :: Racer?, nil :: Racer?
	for _, racer in racers do
		if racer.u >= rival.u then
			if not above or racer.u < (above :: Racer).u then
				above = racer
			end
		elseif not below or racer.u > (below :: Racer).u then
			below = racer
		end
	end
	local fights = rival.mark ~= nil
	local up, down = math.huge, math.huge -- honest studs to each
	local room = math.huge -- between two racers: never past the middle, so nobody is passed over
	if above then
		up = (above.u - rival.u) * STUDS
	end
	if below then
		down = (rival.u - below.u) * STUDS
	end
	if above and below then
		room = math.max(above.dist - below.dist, 0) / 2
	end
	if above and up <= down then
		local most = fights and Pack.CLOSE_BEHIND or Pack.BEHIND
		return above.dist - math.min(most * up / (most + up), room)
	elseif below then
		local most = fights and Pack.CLOSE_AHEAD or Pack.AHEAD
		return below.dist + math.min(most * down / (most + down), room)
	end
	return rival.dist
end

-- ============ a fight, in turns ============
local function setPlay(rival: Rival, play: Play, now: number, least: number, most: number, offset: number)
	rival.play, rival.playUntil, rival.offset = play, now + least + math.random() * (most - least), offset
end

local function fight(rival: Rival, mark: Racer, now: number, settling: boolean)
	local gap = rival.dist - mark.dist
	local better = math.clamp((rival.u - mark.u) * 0.5, -1, 1) -- the better one leads for longer
	local over = now >= rival.playUntil
	local play = rival.play
	if play == "none" then
		if gap > 4 then
			setPlay(rival, "lead", now, 3, 6, math.clamp(gap, 12, 34))
		else
			setPlay(rival, "chase", now, 1, 3, -14 - 8 * math.random())
		end
	elseif play == "chase" then
		if gap > 8 then -- they have dropped back past us
			setPlay(rival, "lead", now, 3, 5, 14 + 12 * math.random())
		elseif over and now >= mark.nextAttack and gap > -60 and now >= rival.recoverUntil and not settling then
			mark.nextAttack = now + between(Pack.ATTACK_EVERY)
			setPlay(rival, "attack", now, 3.5, 4.5, 15)
			rival.boostUntil, rival.burst = now + 1.5, true
		end
	elseif play == "attack" then
		if gap > -4 then
			setPlay(rival, "side", now, 1, 2.2, 1.5)
		elseif over then
			setPlay(rival, "chase", now, 2, 4, -14 - 10 * math.random())
		end
	elseif play == "side" then
		if over then
			if math.random() < 0.72 + 0.25 * better then
				setPlay(rival, "lead", now, 3.5 + 1.5 * better, 6.5 + 2 * better, 14 + 14 * math.random())
			else
				setPlay(rival, "chase", now, 2.5, 5, -13 - 9 * math.random())
			end
		end
	elseif play == "lead" then
		if gap < -5 then -- passed: tuck in and come again
			setPlay(rival, "chase", now, 1.5, 4, -13 - 10 * math.random())
		elseif over then
			setPlay(rival, "slip", now, 2.5, 3, -16)
			rival.slipUntil = now + 0.9 -- a mistake anyone can see
		end
	elseif over then -- slipped
		setPlay(rival, "chase", now, 1.5, 4, -13 - 10 * math.random())
	end
end

-- ============ a step ============
function Pack.start(field: Field, now: number)
	if not field.startedAt then
		field.startedAt = now
		for _, rival in field.rivals do
			rival.slipAt = now + 9 + math.random() * 18
		end
	end
end

local LAUNCH = 2.6 -- seconds before anybody fights
-- `racers`: those on the road now. Empty: everyone just drives home.
function Pack.step(field: Field, racers: { Racer }, now: number, dt: number)
	local since = now - (field.startedAt or now)
	local profile = field.profile
	if #racers > 0 and since > LAUNCH and now >= field.nextShare then
		field.nextShare = now + 1
		share(field, racers)
	end
	for _, rival in field.rivals do
		rival.burst = false
		if rival.finished then
			continue
		end
		local d = rival.dist
		local spot = math.clamp(math.floor(d / STEP) + 1, 1, #profile.speed)
		local flying = profile.flight[spot] == true
		local road = Pack.speedAt(profile, d) * (flying and 1 or field.rig)
		local through = math.clamp(d / profile.total, 0, 1)
		local mark = rival.mark

		if since < LAUNCH then
			-- off the line like a player's rig: straight to speed, a surge, and settling
			local t = since - rival.react
			local pace = 0
			if t > 0 then
				pace = math.min(Tuning.LaunchMaxSpeed + Tuning.LaunchPull * t, rival.surge)
				if t > rival.hold then
					pace = math.max(rival.surge - Tuning.LaunchSettle * (t - rival.hold), road)
				end
			end
			if now < rival.frozenUntil then
				pace = 0
			end
			rival.speed = pace
			rival.dist += pace * dt
			rival.u = Pack.timeAt(profile, rival.dist)
			continue
		end

		local held = now < rival.frozenUntil or now < rival.slowUntil
		if not held then
			local scale = field.rig * rival.skill
			rival.u += scale * dt
		end
		if now >= rival.slipAt then
			rival.slipAt = now + 14 + math.random() * 18
			if not mark and #racers > 0 then
				rival.slipUntil = now + 0.9
			end
		end

		local low, high = (mark and Pack.EFFORT[1] or Pack.BACK_EFFORT) * profile.clean, Pack.EFFORT[2] * math.max(rival.skill, 1)
		local clear, leading = math.huge, false -- studs to the nearest racer; in front of any?
		for _, racer in racers do
			clear = math.min(clear, math.abs(d - racer.dist))
			leading = leading or d > racer.dist
		end
		local eased = leading and math.clamp((clear - Pack.WAITS[1]) / (Pack.WAITS[2] - Pack.WAITS[1]), 0, 1) or 0
		low += (Pack.WAITS[3] * profile.clean - low) * eased
		local pace = road * rival.skill * profile.clean
		if #racers > 0 then
			local goal = squeezed(rival, racers)
			local goSpeed = 0
			for _, racer in racers do -- how fast the goal itself is moving
				goSpeed = math.max(goSpeed, racer.speed)
			end
			if mark then
				goSpeed = mark.speed
				local w = math.clamp((through - Pack.SETTLE[1]) / (Pack.SETTLE[2] - Pack.SETTLE[1]), 0, 1)
				w = w * w * (3 - 2 * w)
				if w > 0 and rival.nemesis and not mark.settled then -- into the last stretch side by side
					mark.settled = true
					setPlay(rival, "side", now, 2, 3, 3)
				end
				fight(rival, mark, now, w > 0.35)
				goal = mark.dist + rival.offset + (goal - mark.dist - rival.offset) * w
			end
			pace = goSpeed + (goal - d) * 0.8
			if mark and goal - d > 25 and now >= rival.burstAt and now >= rival.recoverUntil then
				rival.burstAt = now + Pack.BURST_EVERY
				rival.boostUntil, rival.burst = now + 1.5, true
			end
		end
		if through > 0.88 and eased < 1 then
			low = math.max(low, math.min(rival.skill, 0.96) * 0.97 * profile.clean) -- nobody waits in front of the line
		end
		if now < rival.boostUntil then
			high = math.max(high, Tuning.DriftBoostCeiling * Pack.BURST / road)
		end
		pace = math.clamp(pace, road * low, road * high)
		if flying then
			pace = math.clamp(pace, road * 0.94, road * 1.06)
		elseif now < rival.frozenUntil then
			pace = 0
		elseif now < rival.slowUntil then
			pace = road * 0.5
		elseif now < rival.slipUntil then
			pace = road * 0.7
		end
		rival.speed = pace == 0 and 0 or rival.speed + (pace - rival.speed) * (1 - math.exp(-4 * dt))
		rival.dist += rival.speed * dt
	end
end

-- A rival's mask. It only lifts the limit on its pace for a moment, as a skid boost of its own
-- does, so where it is trying to be, and who beats whom, stay as they were. True if used.
function Pack.useMask(field: Field, rival: Rival, seconds: number, now: number): boolean
	if rival.maskAt == 0 then
		if field.startedAt then
			rival.maskAt = (field.startedAt :: number) + between(Pack.MASK_FIRST)
		end
		return false
	end
	if now < rival.maskAt or rival.finished then
		return false
	end
	local busy = now < math.max(rival.frozenUntil, rival.slowUntil, rival.slipUntil, rival.boostUntil, rival.recoverUntil)
	local spot = math.clamp(math.floor(rival.dist / STEP) + 1, 1, #field.profile.speed)
	if busy or rival.play == "attack" or field.profile.flight[spot] then
		return false -- as soon as that is over
	end
	seconds = math.min(seconds, Pack.MASK_MOST)
	rival.boostUntil, rival.maskUntil = now + seconds, now + seconds
	rival.maskAt = now + between(Pack.MASK_EVERY)
	return true
end

-- ground lost to a gadget: twice over in the honest race, or the squeeze would hand it back
function Pack.lose(rival: Rival, studs: number, now: number)
	rival.u -= 2 * studs / STUDS
	rival.boostUntil, rival.maskUntil, rival.recoverUntil = 0, 0, now + 4
	rival.play = "none"
end

return Pack
