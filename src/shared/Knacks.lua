--!strict
-- What a part's LEVEL does on the road, slot by slot, on top of its stats: something that
-- grows with every level, and a knack of its own at levels 3 and 5. KartController drives
-- with the numbers, the Workshop shows them, tools/test_upgrades.py checks them. The numbers
-- themselves are in Tuning.Work.

local KartParts = require(script.Parent:WaitForChild("KartParts"))
local Tuning = require(script.Parent:WaitForChild("Tuning"))

local W = Tuning.Work

export type Work = {
	-- frame
	skidLasts: number,
	charge: number, -- slowest a skid charges while it isn't steered out
	doubleSpark: boolean,
	-- engine
	pickup: number,
	gentle: number, -- for Tuning.SlopeCeiling[1]
	secondWind: boolean,
	-- wheels
	turnFade: number,
	bite: number,
	railCost: number,
	claw: number,
	-- nose
	padLasts: number,
	tow: number,
	fade: number,
	-- wing
	airTurn: number,
	trickLasts: number,
	showOff: boolean,
	catsFeet: boolean,
	-- block
	shrug: number,
	bump: number,
	ram: boolean,
}
export type Knack = { name: string, text: string }
export type Fact = { label: string, words: string, value: number, less: boolean? } -- less: a smaller number is better

local Knacks = {}

Knacks.FIRST, Knacks.SECOND = 3, 5 -- the levels that bring one

-- texts have to fit two lines in the Workshop: at most 95 letters
local KNACKS: { [string]: { [number]: Knack } } = {
	frame = {
		[3] = { name = "Loose Slide", text = "Skids charge fast even when you hardly steer." },
		[5] = { name = "Double Spark", text = "A short skid with one spark goes as fast as two." },
	},
	engine = {
		[3] = { name = "Long Legs", text = "Holds more speed wherever the hill is gentle." },
		[5] = { name = "Second Wind", text = "A stall ends in a boost, and a rescue hardly slows you." },
	},
	wheels = {
		[3] = { name = "Rail Rollers", text = "Little side wheels. Rubbing along a rail hardly slows you." },
		[5] = { name = "Claw Tread", text = "Skids turn in tighter, and ice grips like dry road." },
	},
	nose = {
		[3] = { name = "Strong Tow", text = "The slipstream behind another rig pulls twice as hard." },
		[5] = { name = "Slippery", text = "When a boost ends, you keep its speed for longer." },
	},
	wing = {
		[3] = { name = "Show-Off", text = "Every landed trick pays one step more." },
		[5] = { name = "Cat's Feet", text = "Land in the middle of a trick and it still pays." },
	},
	block = {
		[3] = { name = "Ballast", text = "Rivals bounce off you. A bump costs no speed." },
		[5] = { name = "Battering Ram", text = "Smash a stack and it flings you forward." },
	},
}

function Knacks.of(slot: string, level: number): Knack?
	return KNACKS[slot][level]
end
-- the next one a part of this level will get
function Knacks.ahead(slot: string, level: number): (Knack?, number)
	local at = level < Knacks.FIRST and Knacks.FIRST or Knacks.SECOND
	return level < Knacks.SECOND and KNACKS[slot][at] or nil, at
end

local function levelOf(slot: string, loadout: { [string]: string }, levels: { [string]: number }): number
	return math.clamp(levels[loadout[slot] or KartParts.DEFAULT_LOADOUT[slot]] or 1, 1, KartParts.MAX_LEVEL)
end

-- `least`: by slot, treat the part as at least this level (a lifted rig in a group race)
function Knacks.work(loadout: { [string]: string }, levels: { [string]: number }, least: { [string]: number }?): Work
	local function level(slot: string): number
		return math.max(levelOf(slot, loadout, levels), least and least[slot] or 1)
	end
	local frame, engine, wheels = level("frame"), level("engine"), level("wheels")
	local nose, wing, block = level("nose"), level("wing"), level("block")
	return {
		skidLasts = W.SkidLasts[frame],
		charge = frame >= 3 and W.LooseCharge or 0,
		doubleSpark = frame >= 5,
		pickup = W.Pickup[engine],
		gentle = engine >= 3 and W.GentleCeiling or Tuning.SlopeCeiling[1],
		secondWind = engine >= 5,
		turnFade = W.TurnFade[wheels],
		bite = W.Bite[wheels],
		railCost = wheels >= 3 and W.RailCost or 1,
		claw = wheels >= 5 and W.ClawTurn or 1,
		padLasts = W.PadLasts[nose],
		tow = nose >= 3 and W.Tow or 1,
		fade = nose >= 5 and W.Fade or 1,
		airTurn = W.AirTurn[wing],
		trickLasts = W.TrickLasts[wing],
		showOff = wing >= 3,
		catsFeet = wing >= 5,
		shrug = W.Shrug[block],
		bump = block >= 3 and W.Ballast or 1,
		ram = block >= 5,
	}
end

-- what this player's rig does now, from what the server says they own and have fitted
function Knacks.ofPlayer(player: Player): Work
	local function rigOf(who: Player): ({ [string]: string }, { [string]: number })
		local function read(name: string): any
			local ok, t = pcall(function()
				return game:GetService("HttpService"):JSONDecode(who:GetAttribute(name) :: string)
			end)
			return ok and type(t) == "table" and t or {}
		end
		local card = read("CardsJson")[(who:GetAttribute("ActiveCard") :: number?) or 1]
		return KartParts.sanitize(card and card.loadout), read("OwnedJson")
	end
	local loadout, levels = rigOf(player)
	local least: { [string]: number } = {}
	-- a lifted run counts for no record (DataService), so more help is fair
	if ((player:GetAttribute("LiftTop") :: number?) or 0) > 0 then
		for _, other in game:GetService("Players"):GetPlayers() do
			if other ~= player and other:GetAttribute("InGroupRace") and other:GetAttribute("CourseId") == player:GetAttribute("CourseId") then
				local theirs, at = rigOf(other)
				for _, slot in KartParts.SLOTS do
					least[slot] = math.max(least[slot] or 1, levelOf(slot, theirs, at) - W.LiftBehind)
				end
			end
		end
	end
	return Knacks.work(loadout, levels, least)
end

-- ============ sums shared with KartController ============
-- the most a hill alone gives a rig with this top-speed stat
function Knacks.ceiling(top: number): number
	return Tuning.DownhillMaxSpeed * (1 + (top - 1) * Tuning.DownhillStatShare)
end
-- share of its speed a rig keeps after ploughing through a stack
function Knacks.smashKeeps(tough: number, work: Work): number
	return 1 - math.max(1 - Tuning.SmashCost - (tough - 1) * 0.25, 0.04) * work.shrug
end

-- ============ in plain words ============
-- Two things to notice on the road for each slot, worked out for a whole rig.
local HIT = 0.9 -- seconds a rival's gadget stalls you for (STALL in Bots)
function Knacks.facts(slot: string, stats: KartParts.Stats, work: Work): { Fact }
	local function fact(label: string, form: string, value: number, less: boolean?): Fact
		return { label = label, words = form:format(value), value = value, less = less }
	end
	if slot == "frame" then
		return {
			fact("Full skid charge in", "%.2f s", Tuning.DriftStageTimes[3] / (Tuning.DriftChargeSteerBonus * stats.drift), true),
			fact("Full skid boost lasts", "%.1f s", Tuning.DriftBoostDurations[3] * work.skidLasts),
		}
	elseif slot == "engine" then
		return { -- from the speed a wall leaves you with
			fact("Back up to speed in", "%.1f s", (Tuning.DownhillMaxSpeed - 36) / (Tuning.CatchUpAccel * stats.accel * work.pickup), true),
			fact("Speed on gentle hills", "%.0f", Knacks.ceiling(stats.topSpeed) * work.gentle),
		}
	elseif slot == "wheels" then
		return {
			fact("Turning at full speed", "%.0f°/s", Tuning.SteerRateDeg * stats.handling * (1 - work.turnFade)),
			fact("Grip", "%.0f", 100 * work.bite),
		}
	elseif slot == "nose" then
		return {
			fact("Downhill speed", "%.0f", Knacks.ceiling(stats.topSpeed)),
			fact("Boost pads push for", "%.1f s", Tuning.BoostPadDuration * work.padLasts),
		}
	elseif slot == "wing" then
		return {
			fact("Turning in the air", "%.0f°/s", Tuning.AirControlDeg * stats.air * work.airTurn),
			fact("Trick boost lasts", "%.1f s", Tuning.DriftBoostDurations[work.showOff and 2 or 1] * work.trickLasts),
		}
	end
	return {
		fact("Stalled by a hit for", "%.2f s", HIT / stats.tough * work.shrug, true),
		-- a battering ram loses none: 1 only keeps the bar full
		fact("Speed lost in a stack", work.ram and "none" or "%.0f%%", work.ram and 1 or 100 * (1 - Knacks.smashKeeps(stats.tough, work)), true),
	}
end

return Knacks
