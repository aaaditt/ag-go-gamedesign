--!strict
-- Brings every rig nearby to life by turning its MOVERS (see RigKit): wheels roll and steer,
-- cranks spin, the body bounces and leans, the driver leans further, scarves and flags stream
-- out behind, and the engine puffs. Looks only; runs on each player's own machine.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InputState = require(Shared:WaitForChild("InputState"))
local Quality = require(Shared:WaitForChild("Quality"))

local RANGE = 260 -- studs from the camera; further away nobody can tell
local LEAN_RANGE = 130 -- moving a whole body costs more than a wheel, so only up close
local STEER = math.rad(24)
local MAX_TURN = math.rad(70) -- per frame: faster than this and wheels seem to run backwards
local BODY_LEAN = math.rad(4.5)
local DRIVER_LEAN = math.rad(13)
local FULL_SPEED = 90 -- studs/s at which leaning and flapping reach their most
local LOW = CFrame.new(0, -2, 0) -- the body leans about its axles
local LOW_BACK = LOW:Inverse()

type Mover = {
	group: Model,
	hub: BasePart,
	weld: Weld?,
	rest: CFrame,
	kind: string,
	on: string?,
	radius: number,
	front: boolean,
	angle: number,
	shown: number, -- the pose last drawn, so still things cost nothing
	shown2: number,
}
type Puff = { at: Attachment, style: string, emitter: ParticleEmitter? }
type Rig = {
	root: BasePart,
	movers: { Mover },
	puffs: { Puff },
	skin: BasePart?, -- the body's hub: whoever fades the rig fades this too
	numbers: { SurfaceGui }, -- fading a part leaves its writing behind, so hide that here
	faded: boolean,
	lastPos: Vector3,
	lastLook: Vector3,
	speed: number,
	steer: number,
	rise: number, -- speed up or down, for the springs
	heave: number,
	heaveSpeed: number,
	pitch: number,
	nextPuff: number,
	seed: number,
}
local rigs: { [Instance]: Rig } = {}

-- a rider is posed after whatever carries it
local ORDER: { [string]: number } = { wheel = 0, body = 1, driver = 2 }
local function rank(m: Mover): number
	return ORDER[m.kind] or 3
end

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
	local weld: Instance? = nil
	if not hub.Anchored then
		weld = hub:WaitForChild("MoverWeld", 5)
		if not weld then
			return
		end
	end
	if not group.Parent then
		return -- replaced while we waited
	end
	local entry = rigs[rig]
	if not entry then
		entry = {
			root = root,
			movers = {},
			puffs = {},
			skin = nil,
			numbers = {},
			faded = false,
			lastPos = root.Position,
			lastLook = root.CFrame.LookVector,
			speed = 0,
			steer = 0,
			rise = 0,
			heave = 0,
			heaveSpeed = 0,
			pitch = 0,
			nextPuff = 0,
			seed = math.random() * 100,
		}
		rigs[rig] = entry
	end
	local kind = group:GetAttribute("Kind") :: string
	table.insert(entry.movers, {
		group = group,
		hub = hub,
		weld = weld :: Weld?,
		rest = group:GetAttribute("Rest") :: CFrame,
		kind = kind,
		on = group:GetAttribute("On") :: string?,
		radius = group:GetAttribute("Radius") :: number,
		front = group:GetAttribute("Front") == true,
		angle = 0,
		shown = 0,
		shown2 = 0,
	})
	table.sort(entry.movers, function(a, b)
		return rank(a) < rank(b)
	end)
	if kind == "body" then
		entry.skin = hub
		for _, d in group:GetDescendants() do
			if d:IsA("SurfaceGui") then
				table.insert(entry.numbers, d)
			end
		end
		for _, a in hub:GetChildren() do
			if a:IsA("Attachment") and a.Name == "Puff" then
				table.insert(entry.puffs, { at = a, style = a:GetAttribute("Style") :: string })
			end
		end
	end
end
CollectionService:GetInstanceAddedSignal("RigMover"):Connect(added)
for _, inst in CollectionService:GetTagged("RigMover") do
	task.spawn(added, inst)
end

local fancy = true
task.spawn(Quality.watch, function(on: boolean)
	fancy = on
end)

-- ============ exhaust ============
type Look = { texture: string, color: Color3, size: number, life: number, rise: number, clear: number, light: number }
local PUFFS: { [string]: Look } = {
	steam = { texture = "smoke_main", color = Color3.fromRGB(244, 246, 250), size = 2.6, life = 0.7, rise = 7, clear = 0.55, light = 0.1 },
	smoke = { texture = "smoke_main", color = Color3.fromRGB(86, 82, 88), size = 2.2, life = 0.55, rise = 4, clear = 0.5, light = 0 },
	sparks = { texture = "sparkles_main", color = Color3.fromRGB(196, 170, 255), size = 0.8, life = 0.35, rise = 9, clear = 0, light = 1 },
}
local function emitterFor(p: Puff): ParticleEmitter
	local look = PUFFS[p.style] or PUFFS.steam
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/" .. look.texture .. ".dds"
	e.Color = ColorSequence.new(look.color)
	e.Size = NumberSequence.new(look.size * 0.3, look.size)
	e.Transparency = NumberSequence.new(look.clear, 1)
	e.Lifetime = NumberRange.new(look.life * 0.7, look.life)
	e.Speed = NumberRange.new(look.rise * 0.6, look.rise)
	e.SpreadAngle = Vector2.new(18, 18)
	e.Rotation = NumberRange.new(0, 360)
	e.LightEmission = look.light
	e.LightInfluence = 1 - look.light
	e.Rate = 0 -- fired by hand, a puff at a time
	e.Parent = p.at
	p.emitter = e
	return e
end

-- ============ every frame ============
local mine = Players.LocalPlayer.Name .. "_Kart"

-- the turn a mover makes from its rest pose
local function flap(speed: number, now: number, seed: number): (number, number)
	local wind = math.clamp(speed / FULL_SPEED, 0, 1)
	local droop = math.rad(62) * (1 - wind) ^ 2 + math.sin(now * 13 + seed) * 0.16 * wind
	local sway = math.sin(now * (2 + wind * 9) + seed) * (0.05 + 0.2 * wind)
	return droop, sway
end

RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam or dt <= 0 then
		return
	end
	local eye = cam.CFrame.Position
	local now = os.clock()
	local step = math.min(dt, 1 / 30)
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
		local inWorld = model:IsDescendantOf(workspace)
		local away = 20 -- the workshop preview is always close
		if inWorld then
			away = (eye - cf.Position).Magnitude
		end
		if away > RANGE then
			continue
		end

		local faded = rig.skin ~= nil and rig.skin.LocalTransparencyModifier > 0.5
		if faded ~= rig.faded then
			rig.faded = faded
			for _, gui in rig.numbers do
				gui.Enabled = not faded
			end
		end

		local isMine = model.Name == mine
		local steady = moved.Magnitude < 30 -- a jump is a respawn
		local speed = 0
		local rise = 0
		if steady then
			speed = moved:Dot(look) / dt
			rise = moved:Dot(cf.UpVector) / dt
		end
		local ease = 1 - math.exp(-12 * dt)
		local before = rig.speed
		rig.speed += (speed - rig.speed) * ease
		local steer = isMine and -InputState.shownSteer or math.clamp(turn * 0.8, -1, 1)
		rig.steer += (steer - rig.steer) * ease
		local pace = math.clamp(math.abs(rig.speed) / FULL_SPEED, 0, 1)

		-- springs: landing pushes the body down on its wheels, then it settles
		local jolt = math.clamp(rise - rig.rise, -12, 12)
		rig.rise = rise
		rig.heaveSpeed -= jolt * 0.3
		rig.heaveSpeed += (-150 * rig.heave - 14 * rig.heaveSpeed) * step
		rig.heave = math.clamp(rig.heave + rig.heaveSpeed * step, -0.45, 0.45)
		local pull = math.clamp((rig.speed - before) / dt * 0.0012, -0.05, 0.05)
		rig.pitch += (pull - rig.pitch) * (1 - math.exp(-5 * dt))

		local leaning = away < LEAN_RANGE and (fancy or isMine)
		local heave, roll, pitch = 0, 0, 0
		if leaning then
			-- the road's hum; the player's own engine shivers even when parked
			local hum = math.sin(now * 41 + rig.seed) * 0.035 * pace
			if isMine then
				hum += math.sin(now * 57) * 0.012
			end
			heave, roll, pitch = rig.heave + hum, rig.steer * BODY_LEAN * pace, rig.pitch
			if isMine then -- KartController already leans and pitches our own chassis
				roll, pitch = roll * 0.25, 0
			end
		end

		-- where the body and driver are now, measured from the chassis
		local bodyAt, driverAt = CFrame.identity, CFrame.identity
		local bodyMoved, driverMoved = false, false
		for _, m in rig.movers do
			local a, b = 0, 0 -- the two numbers that make up this mover's pose
			local pose
			if m.kind == "wheel" then
				m.angle = (m.angle - math.clamp(rig.speed * dt / m.radius, -MAX_TURN, MAX_TURN)) % (2 * math.pi)
				a, b = m.angle, m.front and rig.steer * STEER or 0
				pose = CFrame.Angles(0, b, 0) * CFrame.Angles(a, 0, 0)
			elseif m.kind == "body" then
				a, b = heave, roll + pitch * 2
				pose = CFrame.new(0, heave, 0) * LOW * CFrame.Angles(pitch, 0, roll) * LOW_BACK
			elseif m.kind == "driver" then
				a, b = leaning and rig.steer * DRIVER_LEAN * pace or 0, pitch
				pose = CFrame.Angles(-pitch * 2, a * 0.6, a)
			elseif m.kind == "helm" then
				a = rig.steer * 1.4
				pose = CFrame.Angles(a, 0, 0)
			elseif m.kind == "flap" then
				a, b = flap(rig.speed, now, rig.seed)
				pose = CFrame.Angles(a, b, 0)
			else -- idles, then races with the rig
				m.angle = (m.angle + math.min((1.5 + math.abs(rig.speed) * 0.25) * dt, MAX_TURN)) % (2 * math.pi)
				a = m.angle
				if m.kind == "spinX" then
					pose = CFrame.Angles(-a, 0, 0)
				elseif m.kind == "spinY" then
					pose = CFrame.Angles(0, a, 0)
				else
					pose = CFrame.Angles(0, 0, a)
				end
			end

			local still = math.abs(a - m.shown) < 0.002 and math.abs(b - m.shown2) < 0.002
			local carrier = m.on == "body" and bodyAt or m.on == "driver" and driverAt or CFrame.identity
			local carried = m.on == "body" and bodyMoved or m.on == "driver" and driverMoved
			local place = m.rest * pose
			if m.kind == "body" then
				bodyAt, bodyMoved = place, not still
			elseif m.kind == "driver" then
				driverAt, driverMoved = carrier * place, carried or not still
			end
			if m.weld then
				if not still then
					m.weld.C0 = place -- whatever rides on it follows by itself
				end
			elseif carried or not still then
				m.group:PivotTo(cf * carrier * place)
			end
			if not still then
				m.shown, m.shown2 = a, b
			end
		end

		if fancy and not faded and inWorld and away < LEAN_RANGE and rig.speed > 6 and now > rig.nextPuff then
			rig.nextPuff = now + 0.34 - 0.24 * pace
			for _, p in rig.puffs do
				local e = p.emitter or emitterFor(p)
				e:Emit(1)
			end
		end
	end
end)
