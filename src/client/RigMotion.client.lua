--!strict
-- Turns the moving pieces of every rig nearby (KartModel's MOVERS): wheels roll and
-- steer, keys and fans spin. Looks only; runs on each player's own machine.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local InputState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("InputState"))

local RANGE = 260 -- studs from the camera; further away nobody can tell
local STEER = math.rad(24)
local MAX_TURN = math.rad(70) -- per frame: faster than this and wheels seem to run backwards

type Mover = { group: Model, hub: BasePart, weld: Weld?, rest: CFrame, kind: string, radius: number, front: boolean, angle: number }
type Rig = { root: BasePart, movers: { Mover }, lastPos: Vector3, lastLook: Vector3, speed: number, steer: number }
local rigs: { [Instance]: Rig } = {}

local function added(inst: Instance)
	local group = inst :: Model
	local rig = group.Parent
	local hub = group:WaitForChild("Hub", 5)
	if not (rig and rig:IsA("Model") and hub and hub:IsA("BasePart")) then
		return
	end
	local root = rig.PrimaryPart or rig:WaitForChild("Chassis", 5)
	if not (root and root:IsA("BasePart")) then
		return
	end
	local entry = rigs[rig]
	if not entry then
		entry = { root = root, movers = {}, lastPos = root.Position, lastLook = root.CFrame.LookVector, speed = 0, steer = 0 }
		rigs[rig] = entry
	end
	table.insert(entry.movers, {
		group = group,
		hub = hub,
		weld = hub:FindFirstChild("MoverWeld") :: Weld?,
		rest = group:GetAttribute("Rest") :: CFrame,
		kind = group:GetAttribute("Kind") :: string,
		radius = group:GetAttribute("Radius") :: number,
		front = group:GetAttribute("Front") == true,
		angle = 0,
	})
end
CollectionService:GetInstanceAddedSignal("RigMover"):Connect(added)
for _, inst in CollectionService:GetTagged("RigMover") do
	task.spawn(added, inst)
end

local mine = Players.LocalPlayer.Name .. "_Kart"
RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam or dt <= 0 then
		return
	end
	for model, rig in rigs do
		if not model.Parent then
			rigs[model] = nil
			continue
		end
		local cf = rig.root.CFrame
		local moved = cf.Position - rig.lastPos
		local look = cf.LookVector
		local turn = rig.lastLook:Cross(look):Dot(cf.UpVector) / dt
		rig.lastPos, rig.lastLook = cf.Position, look
		local inView = model:IsDescendantOf(workspace)
		if inView and (cam.CFrame.Position - cf.Position).Magnitude > RANGE then
			continue
		end
		local speed = moved.Magnitude < 30 and moved:Dot(look) / dt or 0 -- a jump is a respawn
		local ease = 1 - math.exp(-12 * dt)
		rig.speed += (speed - rig.speed) * ease
		local steer = model.Name == mine and -InputState.shownSteer or math.clamp(turn * 0.8, -1, 1)
		rig.steer += (steer - rig.steer) * ease
		for _, m in rig.movers do
			local pose
			if m.kind == "wheel" then
				m.angle -= math.min(rig.speed * dt / m.radius, MAX_TURN)
				pose = CFrame.Angles(0, m.front and rig.steer * STEER or 0, 0) * CFrame.Angles(m.angle, 0, 0)
			else -- idles, then races with the rig
				m.angle += math.min((1.5 + rig.speed * 0.25) * dt, MAX_TURN)
				pose = CFrame.Angles(0, 0, m.angle)
			end
			m.angle %= 2 * math.pi
			if m.weld then
				m.weld.C0 = m.rest * pose
			else
				m.group:PivotTo(cf * m.rest * pose)
			end
		end
	end
end)
