--!strict
-- When does holding the launch button build steam, and when does letting go launch?
-- Pure rules, no Roblox: tools/launch_cases.luau plays them like an impatient human.
--
-- Whoever holds it when the rig is ready builds steam, however early they pressed: through
-- the loading, through a countdown (from GO). If the hold began before (gliding over the
-- line, a jump into the gate) letting go straight away calls it off instead of launching.

export type Gate = { was: boolean, charging: boolean, waiting: boolean, carried: boolean }
export type Said = "start" | "go" | "cancel" | nil

local LaunchGate = {}

local MEANT = 0.35 -- this much steam, and an old hold was meant for the launch

function LaunchGate.new(): Gate
	return { was = false, charging = false, waiting = false, carried = false }
end

-- a new rig, or back at the line; what the finger is doing carries on
function LaunchGate.reset(gate: Gate)
	gate.charging, gate.waiting = false, false
end

-- once a frame; `steam` is what has been built up so far
function LaunchGate.step(gate: Gate, held: boolean, locked: boolean, launched: boolean, steam: number): Said
	local pressed = held and not gate.was
	gate.was = held
	if launched then
		gate.charging, gate.waiting = false, false
		return nil
	end
	if locked then
		gate.waiting = held
		if gate.charging then
			gate.charging = false
			return "cancel"
		end
		return nil
	end
	if gate.charging then
		if held then
			return nil
		end
		gate.charging = false
		return gate.carried and steam < MEANT and "cancel" or "go"
	end
	if held then
		gate.carried = not (pressed or gate.waiting)
		gate.waiting = false
		gate.charging = true
		return "start"
	end
	gate.waiting = false
	return nil
end

return LaunchGate
