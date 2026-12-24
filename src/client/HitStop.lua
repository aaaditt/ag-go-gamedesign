--!strict
-- Weight: for a blink after a hard hit the camera and the drawn rig hang still, then catch
-- up. The real rig never stops, so the driving is not touched. Off with "Camera shake".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local State = require(Shared:WaitForChild("DriveState"))

local SMASH, CRASH = 0.05, 0.08 -- seconds
local CATCH_UP = 0.1
local TOO_FAR = 30 -- studs; it was put somewhere else

local HitStop = {}
HitStop.on = true -- CameraRig keeps this in step with the setting
HitStop.HARD = 25 -- a crash from here up counts as a hard one

local from: CFrame? = nil
local since, length = 0, 0
local askedFor, answer = CFrame.identity, nil :: CFrame?
local askedAt = 0

local function work(cf: CFrame): CFrame?
	local start = from
	if not start then
		return nil
	end
	local late = os.clock() - since - length
	if late >= CATCH_UP or (start.Position - cf.Position).Magnitude > TOO_FAR then
		from = nil
		return nil
	elseif late <= 0 then
		return start
	end
	local left = 1 - late / CATCH_UP
	return start:Lerp(cf, 1 - left * left) -- moving at once, and in step again by the end
end

-- where to draw a rig that is really at `cf`; nil: just there. Everyone who asks in one
-- frame gets the same answer, or the camera and the rig would shiver against each other.
function HitStop.drawn(cf: CFrame): CFrame?
	if not from then
		return nil
	end
	local now = os.clock()
	if cf ~= askedFor or now - askedAt > 0.01 then -- a parked rig asks the same thing for ever
		askedFor, askedAt, answer = cf, now, work(cf)
	end
	return answer
end

local lastSmash = 0
local function hold(seconds: number)
	local chassis = State.chassis
	if not (HitStop.on and chassis and State.phase == "rolling") then
		return
	end
	local cf = chassis.CFrame
	from = work(cf) or cf
	since, length = os.clock(), seconds
	askedFor, askedAt, answer = cf, since, from
end
Bus.on("smash", function()
	local now = os.clock()
	if now - lastSmash > 0.6 then -- a wall of stacks is one hit
		lastSmash = now
		hold(SMASH)
	end
end)
Bus.on("crash", function(impact: number)
	if impact > HitStop.HARD then
		hold(CRASH)
	end
end)
local function clear()
	from, answer = nil, nil
end
Bus.on("reset", clear)
Bus.on("recovered", clear)

-- which side something went by on, 1 right or -1 left. If nobody says: the side we are
-- steering away from.
function HitStop.sideOf(side: any): number
	if type(side) == "number" and side ~= 0 then
		return side > 0 and 1 or -1
	end
	return State.steer > 0 and -1 or 1
end

return HitStop
