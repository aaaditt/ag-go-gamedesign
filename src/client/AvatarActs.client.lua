--!strict
-- Real players act, too. The rivals have RigMotion; an avatar in a seat would otherwise sit
-- like a parcel. Here its hands hold the wheel and turn it, its body leans into bends, its
-- head looks where the road goes, and its arms go up when something happens.
--
-- Arms are IKControls reaching for two attachments we move; back and neck are turned on
-- top of whatever animation is playing (AnimationConstraint.Transform, after the Animator has
-- written it and before physics reads it). R6 avatars have no elbows and are left alone.
-- Looks only, on each player's own machine.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local InputState = require(Shared:WaitForChild("InputState"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local VictoryPoses = require(Shared:WaitForChild("VictoryPoses"))

local me = Players.LocalPlayer
local NEAR = 130 -- studs from the camera; further off nobody can tell
local FULL_SPEED = 90

-- ============ what they do ============
-- Where each hand goes, from the middle of the body: right, up, forward. `sway` waves them.
type Act = { left: Vector3?, right: Vector3?, sway: number, beat: number, lean: number, nod: number, shake: number? }
local ACTS: { [string]: Act } = {
	cheer = { left = Vector3.new(-1.3, 2.9, 0.1), right = Vector3.new(1.3, 2.9, 0.1), sway = 0.45, beat = 13, lean = -0.12, nod = 0.25 },
	punch = { right = Vector3.new(1, 2.8, 0.5), sway = 0.6, beat = 15, lean = -0.08, nod = 0.15 },
	wave = { right = Vector3.new(1.7, 2.4, 0), sway = 0.6, beat = 12, lean = 0, nod = 0.05 },
	shock = { left = Vector3.new(-1.5, 2, 0.7), right = Vector3.new(1.5, 2, 0.7), sway = 0.2, beat = 32, lean = -0.3, nod = 0.2 },
	dizzy = { left = Vector3.new(-0.7, 1.9, 0.5), right = Vector3.new(0.7, 1.9, 0.5), sway = 0.1, beat = 7, lean = 0.1, nod = -0.1, shake = 0.45 },
	duck = { sway = 0, beat = 1, lean = 0.45, nod = 0.35 }, -- down behind the wheel for a boost
	brace = { sway = 0, beat = 1, lean = 0.3, nod = -0.35 }, -- a hard landing
	shakeFist = { right = Vector3.new(1.1, 2.3, 0.9), sway = 0.45, beat = 24, lean = 0.12, nod = 0 },
}
for id, pose in VictoryPoses do
	ACTS[id] = pose :: any
end
local WHEEL = Vector3.new(0.62, 0.45, 1.35) -- a hand at rest, on the rim

type Arm = { ik: IKControl, target: Attachment, side: number, at: Vector3 }
type Actor = {
	character: Model,
	root: BasePart,
	waist: any, -- AnimationConstraint, or Motor6D on an older rig
	neck: any,
	arms: { Arm },
	look: Vector3,
	turn: number,
	lean: number,
	nod: number,
	act: Act?,
	startedAt: number,
	untilAt: number,
	rank: number, -- a small cheer doesn't cut short a big one
}
local actors: { [Player]: Actor } = {}

local function jointOf(character: Model, name: string): any
	for _, d in character:GetDescendants() do
		if d.Name == name and (d:IsA("AnimationConstraint") or d:IsA("Motor6D")) then
			return d
		end
	end
	return nil
end

local function drop(p: Player)
	local actor = actors[p]
	if actor then
		actors[p] = nil
		for _, arm in actor.arms do
			arm.ik:Destroy()
			arm.target:Destroy()
		end
	end
end

local function seated(p: Player): (Model?, Humanoid?)
	local character = p.Character
	local human = character and character:FindFirstChildOfClass("Humanoid")
	local seat = human and human.SeatPart
	if character and human and seat and seat.Parent and seat.Parent.Name == p.Name .. "_Kart" then
		return character, human
	end
	return nil, nil
end

local function take(p: Player, character: Model, human: Humanoid)
	local root = character:FindFirstChild("HumanoidRootPart")
	if human.RigType ~= Enum.HumanoidRigType.R15 or not (root and root:IsA("BasePart")) then
		return
	end
	local arms: { Arm } = {}
	for _, side in { -1, 1 } do
		local name = side < 0 and "Left" or "Right"
		local hand, upper = character:FindFirstChild(name .. "Hand"), character:FindFirstChild(name .. "UpperArm")
		if hand and upper then
			local target = Instance.new("Attachment")
			target.Name = name .. "HandGoal"
			target.Position = Vector3.new(WHEEL.X * side, WHEEL.Y, -WHEEL.Z)
			target.Parent = root
			local ik = Instance.new("IKControl")
			ik.Type = Enum.IKControlType.Position
			ik.EndEffector = hand
			ik.ChainRoot = upper
			ik.Target = target
			ik.SmoothTime = 0.06
			ik.Parent = human
			table.insert(arms, { ik = ik, target = target, side = side, at = target.Position })
		end
	end
	actors[p] = {
		character = character,
		root = root,
		waist = jointOf(character, "Waist"),
		neck = jointOf(character, "Neck"),
		arms = arms,
		look = root.CFrame.LookVector,
		turn = 0,
		lean = 0,
		nod = 0,
		act = nil,
		startedAt = 0,
		untilAt = 0,
		rank = 0,
	}
end

-- who is in a seat right now; seats and avatars come and go, so just look
task.spawn(function()
	while true do
		for _, p in Players:GetPlayers() do
			local character, human = seated(p)
			local had = actors[p]
			if had and had.character ~= character then
				drop(p)
				had = nil
			end
			if character and human and not had then
				take(p, character, human)
			end
		end
		task.wait(0.4)
	end
end)
Players.PlayerRemoving:Connect(drop)

-- ============ when ============
local function act(name: string, seconds: number, rank: number)
	local actor = actors[me]
	if not actor then
		return
	end
	local now = os.clock()
	if now < actor.untilAt and rank < actor.rank then
		return
	end
	actor.act, actor.startedAt, actor.untilAt, actor.rank = ACTS[name], now, now + seconds, rank
end
local function on(event: string, name: string, seconds: number, rank: number)
	Bus.on(event, function()
		act(name, seconds, rank)
	end)
end
on("perfectLaunch", "punch", 1.1, 2)
on("boostPad", "duck", 0.8, 1)
on("skidBoost", "duck", 0.7, 1)
on("powerBoost", "duck", 0.9, 1)
on("overtook", "punch", 1.1, 2)
on("overtaken", "shakeFist", 1.1, 2)
on("shieldBlocked", "wave", 1.1, 2)
on("incoming", "shock", 0.6, 1)
on("bump", "shakeFist", 0.8, 2)
on("crash", "shock", 0.7, 3)
on("loopDone", "cheer", 0.9, 1)
on("trick", "duck", 0.5, 2) -- tucked in
on("trickLanded", "punch", 0.9, 2)
on("trickBailed", "shock", 0.6, 2)
Bus.on("finished", function() -- a prize paint may bring a pose of its own
	local prize = Rivals.prizeOf(me)
	act(prize and prize.pose or "cheer", 6, 5)
end)
Bus.on("landed", function(impact: number)
	if impact > 28 then
		act("brace", 0.45, 1)
	end
end)
Bus.on("airborne", function()
	act("cheer", 0.9, 1)
end)
Bus.on("playerFrozen", function(seconds: number)
	act("dizzy", math.clamp(tonumber(seconds) or 1, 0.8, 4), 4)
end)

-- ============ every frame ============
RunService.PreSimulation:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam or dt <= 0 then
		return
	end
	local now = os.clock()
	local quick, slow = 1 - math.exp(-14 * dt), 1 - math.exp(-7 * dt)
	for p, actor in actors do
		local root = actor.root
		if not root.Parent then
			continue -- the next look round drops it
		end
		local near = (root.Position - cam.CFrame.Position).Magnitude < NEAR
		for _, arm in actor.arms do
			if arm.ik.Enabled ~= near then
				arm.ik.Enabled = near
			end
		end
		if not near then
			continue
		end
		local cf = root.CFrame
		local pace = math.clamp(root.AssemblyLinearVelocity.Magnitude / FULL_SPEED, 0, 1)
		-- + is to the left. Others' steering isn't sent, but their turning shows it
		local steer
		if p == me then
			steer = -InputState.shownSteer
		else
			steer = math.clamp(actor.look:Cross(cf.LookVector):Dot(cf.UpVector) / dt * 0.8, -1, 1)
		end
		actor.look = cf.LookVector
		actor.turn += (steer - actor.turn) * slow

		local doing = now < actor.untilAt and actor.act or nil
		local since = now - actor.startedAt
		local wave = doing and math.sin(since * doing.beat) * doing.sway or 0
		local spin = actor.turn * 0.9
		for _, arm in actor.arms do
			local want: Vector3? = nil
			if doing then
				want = arm.side < 0 and doing.left or arm.side > 0 and doing.right or nil
			end
			local goal
			if want then
				goal = Vector3.new(want.X + wave * 0.6, want.Y + wave * 0.35 * arm.side, -want.Z)
			else -- round the rim with the wheel
				local a = (arm.side > 0 and 0 or math.pi) + spin
				goal = Vector3.new(math.cos(a) * WHEEL.X, WHEEL.Y + math.sin(a) * WHEEL.X, -WHEEL.Z)
			end
			arm.at = arm.at:Lerp(goal, quick)
			arm.target.Position = arm.at
		end

		local lean, nod = (doing and doing.lean or 0.06), (doing and doing.nod or 0.02)
		actor.lean += (lean - actor.lean) * quick
		actor.nod += (nod - actor.nod) * quick
		local roll = actor.turn * 0.24 * pace
		local yaw, sway = actor.turn * 0.55 * math.max(pace, 0.3), 0
		if doing and doing.shake then
			sway = math.sin(since * 8) * doing.shake
			yaw = math.cos(since * 8) * doing.shake
		end
		if actor.waist and actor.waist.Parent then
			actor.waist.Transform = CFrame.Angles(-actor.lean, 0, roll) * actor.waist.Transform
		end
		if actor.neck and actor.neck.Parent then
			actor.neck.Transform = CFrame.Angles(actor.nod, yaw, roll * 0.6 + sway) * actor.neck.Transform
		end
	end
end)
