--!strict
-- When does holding the launch button build steam, and when does letting go launch?
-- Pure rules, no Roblox: tools/launch_cases.luau plays them like an impatient human.
--
-- Holding through a countdown counts: steam builds from GO. A button still held from
-- before (gliding over the line, jumping in the yard) does not: that needs a fresh press.

export type Gate = { was: boolean, charging: boolean, waiting: boolean }
export type Said = "start" | "go" | "cancel" | nil

local LaunchGate = {}

function LaunchGate.new(): Gate
	return { was = false, charging = false, waiting = false }
end

-- a new rig, or back at the line; what the finger is doing carries on
function LaunchGate.reset(gate: Gate)
	gate.charging, gate.waiting = false, false
end

-- once a frame
function LaunchGate.step(gate: Gate, held: boolean, locked: boolean, launched: boolean): Said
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
		return "go"
	end
	local start = held and (pressed or gate.waiting)
	gate.waiting = false
	if start then
		gate.charging = true
		return "start"
	end
	return nil
end

return LaunchGate
