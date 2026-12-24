--!strict
-- The hole in the air behind another rig, rival or real racer. Sit in it for a moment and it
-- pulls you along; swing out, or run up close, and you are flung past.
--
-- Fires "slipstream"(on), "draft"(lift, pull) while it pulls (KartController adds `lift` to
-- its downhill ceiling and `pull` studs/s^2 towards it), and "powerBoost" for the slingshot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Company = require(Shared:WaitForChild("Company"))
local Director = require(Shared:WaitForChild("Director"))
local K = require(Shared:WaitForChild("UIKit"))
local State = require(Shared:WaitForChild("DriveState"))
local Tuning = require(Shared:WaitForChild("Tuning"))

-- ============ knobs ============
local REACH, NEAREST = 42, 9 -- studs behind the other rig
local WIDE = 7 -- studs to either side
local CATCH = 0.9 -- seconds tucked in before it pulls
local LIFT, PULL = 0.07, 14
local READY = 1.6 -- seconds tucked in before leaving it flings you
local KICK, FLING = 16, 1.1 -- studs/s more, for so many seconds
local AGAIN = 3 -- seconds before the next
local MIN_SPEED = 45

local tucked, slack = 0, 0
local pulling = false
local restUntil = 0
local ahead: Company.Near? = nil

-- strokes of air from their tail to us
local STROKES = 7
local strokes: { Part } = {}
local folder = Instance.new("Folder")
folder.Name = "Slipstream"
folder.Parent = workspace
for i = 1, STROKES do
	local p = Instance.new("Part")
	p.Size = Vector3.new(0.18, 0.18, 7)
	p.Material = Enum.Material.Neon
	p.Color = K.CREAM
	p.Transparency = 1
	p.Anchored, p.CastShadow = true, false
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.Parent = folder
	strokes[i] = p
end

local function setPull(on: boolean)
	if on ~= pulling then
		pulling = on
		Bus.fire("slipstream", on)
		Bus.fire("draft", on and LIFT or 0, on and PULL or 0)
		if on then
			Director.say({ kind = "callout", key = "slip", text = "SLIPSTREAM", color = K.CREAM, low = true })
		end
	end
end

local function fling()
	restUntil = os.clock() + AGAIN
	local cap = math.min(State.speed + KICK, math.max(Tuning.DriftBoostSpeeds[2], Tuning.DownhillMaxSpeed * 1.2))
	if cap > State.speed and State.boost < 0.3 then -- never cuts a better boost short
		Bus.fire("powerBoost", cap, FLING)
	end
	Director.say({ kind = "callout", key = "slip", text = "SLINGSHOT!", color = K.BRASS, low = true })
end

-- tucked in behind whom?
local function find(): Company.Near?
	local best: Company.Near? = nil
	for _, near in Company.near do
		if near.level and near.gap > 4 and near.gap < REACH and math.abs(near.side) < WIDE and (not best or near.gap < (best :: Company.Near).gap) then
			best = near
		end
	end
	return best
end

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local rig = State.chassis
	local able = Company.racing and rig ~= nil and State.phase == "rolling" and State.grounded and not State.braking and State.speed > MIN_SPEED
	local found = able and now > restUntil and find() or nil
	if found then
		ahead = found
		slack = 0
		tucked += dt
		if tucked > CATCH then
			setPull(true)
		end
		if tucked > READY and found.gap < NEAREST then
			tucked = 0
			setPull(false)
			fling()
		end
	elseif tucked > 0 then
		slack += dt
		if slack > 0.15 or not able then
			local earned = tucked > READY and able
			tucked = 0
			setPull(false)
			if earned then
				fling()
			end
		end
	end

	local who = ahead
	local strength = math.clamp((tucked - 0.3) / CATCH, 0, 1)
	for i, p in strokes do
		if strength > 0 and who and rig and who.root.Parent then
			local from, to = who.root.Position, rig.Position
			local t = (now * 1.9 + i / STROKES) % 1
			local a = i * 2.4
			local look = CFrame.lookAt(from:Lerp(to, t), to + rig.CFrame.LookVector * -0.1)
			p.CFrame = look * CFrame.new(math.cos(a) * 4.2, 1.2 + math.sin(a) * 2, 0)
			p.Transparency = 1 - 0.55 * strength * math.sin(t * math.pi)
		elseif p.Transparency < 1 then
			p.Transparency = 1
		end
	end
end)
