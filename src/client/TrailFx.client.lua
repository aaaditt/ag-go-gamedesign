--!strict
-- The trails sold in the shop (Extras): what streams out behind a rig while it boosts or
-- dashes, for our own rig and for the others in the heat. Looks only.
--
-- Loose pieces (bubbles, confetti, leaves, notes, steam rings) start with most of the rig's own
-- speed, so they drift back slowly: the chase camera sees them, and never flies through a wall
-- of them. Everything is pooled, counted, and thinner with light graphics.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Extras = require(Shared:WaitForChild("Extras"))
local K = require(Shared:WaitForChild("UIKit"))
local Masks = require(Shared:WaitForChild("Masks"))
local Quality = require(Shared:WaitForChild("Quality"))
local RigMoments = require(Shared:WaitForChild("RigMoments"))
local State = require(Shared:WaitForChild("DriveState"))
local Tuning = require(Shared:WaitForChild("Tuning"))

local player = Players.LocalPlayer
local SIGHT = 240 -- studs from the camera
local OTHERS = 4 -- other racers with a trail at the same time
local OWN_MOST, OTHER_MOST = 18, 8 -- loose pieces for one rig; half with light graphics
local CLEAR = 9 -- studs before the camera: a piece this close would hide the road
local CARRY = 0.84 -- share of the rig's speed a loose piece starts with
local DASHES = { dash = true, twin = true, charge = true } -- mask abilities that burn like a boost

local fancy = true
Quality.watch(function(on: boolean)
	fancy = on
end)

-- sits at the origin, so its attachments' places are world places
local stage = Instance.new("Folder")
stage.Name = "TrailFx"
stage.Parent = workspace
local anchor = K.new("Part", { Name = "Anchor", Size = Vector3.one, Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, CFrame = CFrame.identity }, stage) :: Part

local rgb = Color3.fromRGB
local rng = Random.new()

type Run = {
	root: BasePart,
	kind: string,
	own: boolean,
	untilAt: number,
	count: number, -- loose pieces out now
	owed: number, -- pieces to come
	side: number,
	fixed: Fixed?,
}
type Fixed = { step: (cf: CFrame, now: number) -> (), stop: () -> () }

-- ============ loose pieces ============
type Piece = { shape: Enum.PartType, size: Vector3, at: CFrame, color: Color3?, clear: number?, neon: boolean? }
type Flight = {
	pieces: { Piece },
	colors: { Color3 },
	every: number, -- seconds between two
	life: number,
	rise: number, -- studs/s up at the start
	fall: number, -- studs/s2 down
	sway: number, -- studs from side to side
	tumble: number, -- radians a second; 0 stays upright and faces the camera
	out: number, -- studs/s to the sides
	from: Vector3, -- half the space behind the rig where they start
}
local BLOCK, BALL = Enum.PartType.Block, Enum.PartType.Ball
local FLIGHTS: { [string]: Flight } = {
	bubbles = {
		pieces = {
			{ shape = BALL, size = Vector3.one * 1.6, at = CFrame.identity, clear = 0.4 },
			{ shape = BALL, size = Vector3.one * 0.36, at = CFrame.new(-0.4, 0.44, 0.46), color = Color3.new(1, 1, 1), clear = 0.05, neon = true }, -- the light on it
		},
		colors = { rgb(150, 224, 255), rgb(255, 176, 226), rgb(190, 255, 214), rgb(255, 236, 160) },
		every = 0.055, life = 1.15, rise = 5, fall = -2, sway = 0.7, tumble = 0, out = 4, from = Vector3.new(2.6, 0.8, 0.6),
	},
	confetti = {
		pieces = { { shape = BLOCK, size = Vector3.new(0.5, 0.06, 0.8), at = CFrame.identity } },
		colors = { rgb(255, 92, 88), rgb(255, 206, 64), rgb(64, 190, 255), rgb(120, 224, 110), rgb(214, 120, 255) },
		every = 0.045, life = 0.8, rise = 11, fall = 26, sway = 0.3, tumble = 13, out = 9, from = Vector3.new(1.6, 0.4, 0.3),
	},
	leaves = {
		pieces = {
			{ shape = BLOCK, size = Vector3.new(0.85, 0.06, 0.85), at = CFrame.Angles(0, math.rad(45), 0) },
			{ shape = BLOCK, size = Vector3.new(0.1, 0.1, 0.7), at = CFrame.new(0, 0, 0.75), color = rgb(110, 66, 38) },
		},
		colors = { rgb(226, 88, 34), rgb(244, 164, 40), rgb(178, 44, 36), rgb(206, 128, 46) },
		every = 0.07, life = 1.1, rise = 5, fall = 7, sway = 1.6, tumble = 3.2, out = 5, from = Vector3.new(3.2, 0.5, 0.6),
	},
	notes = {
		pieces = {
			{ shape = BALL, size = Vector3.one * 0.62, at = CFrame.new(-0.25, -0.5, 0) },
			{ shape = BLOCK, size = Vector3.new(0.13, 1.35, 0.13), at = CFrame.new(0.02, 0.14, 0) },
			{ shape = BLOCK, size = Vector3.new(0.55, 0.2, 0.13), at = CFrame.new(0.27, 0.68, 0) * CFrame.Angles(0, 0, math.rad(-24)) },
		},
		colors = { K.BRASS, K.CORAL, rgb(96, 214, 206), K.CREAM },
		every = 0.12, life = 1.2, rise = 6, fall = 2, sway = 0.9, tumble = 0, out = 5, from = Vector3.new(2.4, 0.5, 0.4),
	},
}
type Bit = {
	kind: string,
	run: Run,
	parts: { Part },
	pos: Vector3,
	vel: Vector3,
	born: number,
	seed: number,
	spin: CFrame, -- how it lay at the start
	axis: Vector3,
	faded: number,
}
local spare: { [string]: { { Part } } } = {}
local bits: { Bit } = {}

local function takeParts(kind: string, flight: Flight): { Part }
	local idle = spare[kind]
	local parts = idle and table.remove(idle)
	if not parts then
		local made: { Part } = {}
		for i, p in flight.pieces do
			made[i] = K.new("Part", {
				Shape = p.shape,
				Size = p.size,
				Transparency = p.clear or 0,
				Material = p.neon and Enum.Material.Neon or Enum.Material.SmoothPlastic,
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
			}, nil) :: Part
		end
		parts = made
	end
	local color = flight.colors[rng:NextInteger(1, #flight.colors)]
	for i, part in parts :: { Part } do
		part.Color = flight.pieces[i].color or color
		part.LocalTransparencyModifier = 0
	end
	return parts :: { Part }
end
local function dropBit(i: number)
	local bit = bits[i]
	bits[i] = bits[#bits]
	bits[#bits] = nil
	bit.run.count -= 1
	for _, part in bit.parts do
		part.Parent = nil
	end
	local idle = spare[bit.kind] or {}
	spare[bit.kind] = idle
	table.insert(idle, bit.parts)
end

local function throw(run: Run, flight: Flight, cf: CFrame, vel: Vector3, now: number)
	run.side = -run.side
	local from = flight.from
	local at = cf * Vector3.new(run.side * rng:NextNumber(0.2, 1) * from.X, -0.8 + rng:NextNumber(-1, 1) * from.Y, 5 + rng:NextNumber(-1, 1) * from.Z)
	local parts = takeParts(run.kind, flight)
	table.insert(bits, {
		kind = run.kind,
		run = run,
		parts = parts,
		pos = at,
		vel = vel * CARRY + cf.RightVector * run.side * flight.out * rng:NextNumber(0.3, 1) + Vector3.yAxis * flight.rise * rng:NextNumber(0.7, 1.2),
		born = now,
		seed = rng:NextNumber(0, 6),
		spin = CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0),
		axis = rng:NextUnitVector(),
		faded = 0,
	})
	run.count += 1
	for _, part in parts do
		part.CFrame = CFrame.new(at)
		part.Parent = stage
	end
end

local moving: { BasePart }, places: { CFrame } = {}, {}
local function moveBits(dt: number, now: number, eye: CFrame)
	table.clear(moving)
	table.clear(places)
	for i = #bits, 1, -1 do
		local bit = bits[i]
		local flight = FLIGHTS[bit.kind]
		local age = now - bit.born
		if age >= flight.life or (bit.pos - eye.Position):Dot(eye.LookVector) < CLEAR then
			dropBit(i)
			continue
		end
		bit.vel -= Vector3.yAxis * flight.fall * dt
		bit.pos += bit.vel * dt
		local wave = math.sin(age * 5 + bit.seed)
		local at = bit.pos + eye.RightVector * wave * flight.sway * math.min(age * 3, 1)
		local turn
		if flight.tumble > 0 then
			turn = CFrame.fromAxisAngle(bit.axis, age * flight.tumble + bit.seed) * bit.spin
		else
			turn = eye.Rotation * CFrame.Angles(0, 0, wave * 0.3)
		end
		local cf = CFrame.new(at) * turn
		local faded = math.floor(math.clamp((age / flight.life - 0.7) / 0.3, 0, 1) * 5) / 5 -- in five steps
		for n, part in bit.parts do
			table.insert(moving, part)
			table.insert(places, cf * flight.pieces[n].at)
			if faded ~= bit.faded then
				part.LocalTransparencyModifier = faded
			end
		end
		bit.faded = faded
	end
	if #moving > 0 then
		workspace:BulkMoveTo(moving, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- ============ steam rings: two bent beams each ============
type Ring = { a: Attachment, b: Attachment, near: Beam, far: Beam, run: Run?, at: CFrame, vel: Vector3, born: number }
local spareRings: { Ring } = {}
local rings: { Ring } = {}
local RING_EVERY, RING_LIFE = 0.17, 0.95
local ACROSS = CFrame.Angles(math.rad(90), 0, 0) -- a flat ring, stood up across the road
local QUARTER = CFrame.Angles(0, math.rad(-90), 0)

local function mark(): Attachment
	return K.new("Attachment", {}, anchor) :: Attachment
end
local function puffRing(run: Run, cf: CFrame, vel: Vector3, now: number)
	local ring = table.remove(spareRings)
	if not ring then
		local a, b = mark(), mark()
		local function half(): Beam
			return K.new("Beam", { Attachment0 = a, Attachment1 = b, Segments = 14, FaceCamera = true, LightEmission = 0.35, LightInfluence = 0.3, Color = ColorSequence.new(rgb(250, 250, 255)), Enabled = false }, anchor) :: Beam
		end
		ring = { a = a, b = b, near = half(), far = half(), run = nil, at = cf, vel = vel, born = now }
	end
	local r = ring :: Ring
	r.run, r.at, r.vel, r.born = run, cf * CFrame.new(0, 0.2, 6) * ACROSS, vel * CARRY + Vector3.yAxis * 3, now
	run.count += 1
	table.insert(rings, r)
end
local function moveRings(dt: number, now: number)
	for i = #rings, 1, -1 do
		local r = rings[i]
		local t = (now - r.born) / RING_LIFE
		if t >= 1 then
			r.near.Enabled, r.far.Enabled = false, false
			if r.run then
				r.run.count -= 1
				r.run = nil
			end
			rings[i] = rings[#rings]
			rings[#rings] = nil
			table.insert(spareRings, r)
			continue
		end
		r.at += r.vel * dt
		local radius = 0.9 + 2.6 * (1 - (1 - t) ^ 2)
		local wide = 0.95 * (1 - t * t) + 0.05
		r.a.CFrame = r.at * CFrame.new(-radius, 0, 0) * QUARTER
		r.b.CFrame = r.at * CFrame.new(radius, 0, 0) * QUARTER
		local bend = radius * 4 / 3
		r.near.CurveSize0, r.near.CurveSize1 = bend, -bend
		r.far.CurveSize0, r.far.CurveSize1 = -bend, bend
		for _, b in { r.near, r.far } do
			b.Width0, b.Width1 = wide, wide
			b.Transparency = NumberSequence.new(0.15 + 0.7 * t)
			b.Enabled = true
		end
	end
end

-- ============ fixed to the rig: sparks, gold dust, lightning ============
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
-- fitted the first time a rig needs it, and gone with the rig
local function fitted(root: BasePart, name: string, build: (at: (Vector3) -> Attachment) -> { any }): { any }
	local known = root:FindFirstChild(name)
	if not known then
		local holder = Instance.new("Folder")
		holder.Name = name
		for _, item in build(function(pos)
			return K.new("Attachment", { Position = pos }, root)
		end) do
			item.Name = name .. "Piece"
			local link = K.new("ObjectValue", { Value = item }, holder)
			link.Name = "Item"
		end
		holder.Parent = root
		known = holder
	end
	local list = {}
	for _, link in (known :: Instance):GetChildren() do
		if link:IsA("ObjectValue") and link.Value then
			table.insert(list, link.Value :: any)
		end
	end
	return list
end
local function switched(list: { any }, rate: number): Fixed
	for _, item in list do
		if item:IsA("ParticleEmitter") then
			item.Rate = rate
		end
		item.Enabled = true
	end
	return {
		step = function() end,
		stop = function()
			for _, item in list do
				item.Enabled = false
			end
		end,
	}
end

local FIXED: { [string]: (run: Run, much: number) -> Fixed } = {
	sparks = function(run, much)
		return switched(fitted(run.root, "SparkTrail", function(at)
			local out = {}
			for i, x in { -2.6, 2.6 } do
				out[i] = K.new("ParticleEmitter", {
					Enabled = false,
					Texture = SPARKLE,
					EmissionDirection = Enum.NormalId.Back,
					Speed = NumberRange.new(14, 34),
					SpreadAngle = Vector2.new(34, 26),
					Acceleration = Vector3.new(0, -60, 0),
					VelocityInheritance = 0.75,
					Lifetime = NumberRange.new(0.25, 0.55),
					Rotation = NumberRange.new(0, 360),
					Size = NumberSequence.new(1.15, 0),
					Color = ColorSequence.new(rgb(255, 232, 150), rgb(255, 92, 28)),
					LightEmission = 1,
					LightInfluence = 0,
				}, at(Vector3.new(x, -2.4, 4.4)))
			end
			return out
		end), math.ceil(46 * much))
	end,
	golddust = function(run, much)
		return switched(fitted(run.root, "GoldTrail", function(at)
			return {
				K.new("ParticleEmitter", {
					Enabled = false,
					Texture = SPARKLE,
					EmissionDirection = Enum.NormalId.Back,
					Speed = NumberRange.new(2, 9),
					SpreadAngle = Vector2.new(80, 60),
					VelocityInheritance = 0.82,
					Drag = 0.4,
					Lifetime = NumberRange.new(0.7, 1.2),
					Rotation = NumberRange.new(0, 360),
					RotSpeed = NumberRange.new(-120, 120),
					Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 1), NumberSequenceKeypoint.new(0.45, 0.25), NumberSequenceKeypoint.new(0.7, 0.9), NumberSequenceKeypoint.new(1, 0) }), -- twinkles
					Color = ColorSequence.new(rgb(255, 246, 190), rgb(255, 188, 44)),
					LightEmission = 0.9,
					LightInfluence = 0,
				}, at(Vector3.new(0, -0.4, 5))),
				K.new("Trail", {
					Enabled = false,
					Attachment0 = at(Vector3.new(-2.8, -1.4, 4.6)),
					Attachment1 = at(Vector3.new(2.8, -1.4, 4.6)),
					Color = ColorSequence.new(rgb(255, 226, 120), rgb(255, 170, 30)),
					Transparency = NumberSequence.new(0.5, 1),
					WidthScale = NumberSequence.new(1, 0.35),
					Lifetime = 0.5,
					MinLength = 0.6,
					LightEmission = 0.5,
					LightInfluence = 0,
				}, run.root),
			}
		end), math.ceil(54 * much))
	end,
	-- two ribbons whose ends jump about, which leaves a jagged line in the air
	lightning = function(run, much)
		local bolts = {}
		for i, side in { -1, 1 } do
			local a, b = mark(), mark()
			local glow = i == 1 and rgb(60, 130, 255) or rgb(150, 70, 255)
			bolts[i] = {
				a = a,
				b = b,
				side = side,
				jag = Vector3.zero,
				trail = K.new("Trail", { Attachment0 = a, Attachment1 = b, FaceCamera = true, Color = ColorSequence.new(glow:Lerp(rgb(255, 255, 255), 0.35), glow), Transparency = NumberSequence.new(0, 0.6), Lifetime = 0.16 + 0.16 * much, MinLength = 0.2, LightEmission = 0.35, LightInfluence = 0, Enabled = false }, anchor) :: Trail,
			}
		end
		local nextAt, last = 0, nil :: Vector3?
		return {
			step = function(cf, now)
				local jumped = last ~= nil and (cf.Position - last).Magnitude > 30 -- put back on the road
				last = cf.Position
				local jump = now >= nextAt
				if jump then
					nextAt = now + 0.028
				end
				for _, bolt in bolts do
					if jump then
						bolt.jag = Vector3.new(rng:NextNumber(-1.3, 1.3), rng:NextNumber(-0.9, 1.5), 0)
					end
					local at = Vector3.new(bolt.side * 3.4, -0.6, 4.8) + bolt.jag
					bolt.a.Position, bolt.b.Position = cf * at, cf * (at + Vector3.new(0, 0.42, 0))
					if jumped then
						bolt.trail:Clear()
					end
					bolt.trail.Enabled = true
				end
			end,
			stop = function()
				for _, bolt in bolts do
					bolt.trail.Enabled = false
					task.delay(0.5, function()
						bolt.trail:Destroy()
						bolt.a:Destroy()
						bolt.b:Destroy()
					end)
				end
			end,
		}
	end,
}

-- ============ who has one going ============
local runs: { [Player]: Run } = {}

local function trailOf(who: Player): string?
	local e = Extras.byId[(who:GetAttribute("TrailId") :: string?) or ""]
	return e and e.kind == "trail" and e.id or nil
end
local function stop(who: Player)
	local run = runs[who]
	if run then
		runs[who] = nil
		if run.fixed then
			run.fixed.stop()
		end
	end
end
local function burn(who: Player, root: BasePart, seconds: number)
	local kind = trailOf(who)
	local untilAt = os.clock() + seconds
	local run = runs[who]
	if run and run.root == root and run.kind == kind then
		run.untilAt = math.max(run.untilAt, untilAt)
		return
	end
	stop(who)
	if not kind then
		return
	end
	local own = who == player
	if not own then
		local n = 0
		for other in runs do
			n += other ~= player and 1 or 0
		end
		if n >= OTHERS then
			return
		end
	end
	local new: Run = { root = root, kind = kind, own = own, untilAt = untilAt, count = 0, owed = 1, side = 1, fixed = nil }
	local build = FIXED[kind]
	if build then
		new.fixed = build(new, (fancy and 1 or 0.4) * (own and 1 or 0.6))
	end
	runs[who] = new
end

RunService.RenderStepped:Connect(function(dt: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local now = os.clock()
	local mine = State.chassis
	if mine and State.phase == "rolling" and (State.boost > 0 or DASHES[State.mask]) then
		burn(player, mine, 0.12)
	end
	for who, run in runs do
		if now >= run.untilAt or not run.root:IsDescendantOf(workspace) then
			stop(who)
			continue
		end
		local cf = run.root.CFrame
		if run.fixed then
			run.fixed.step(cf, now)
			continue
		end
		local flight = FLIGHTS[run.kind]
		local most = math.ceil((run.own and OWN_MOST or OTHER_MOST) * (fancy and 1 or 0.5))
		local thin = (fancy and 1 or 2) * (run.own and 1 or 1.8)
		run.owed = math.min(run.owed + dt / ((flight and flight.every or RING_EVERY) * thin), 2)
		while run.owed >= 1 do
			run.owed -= 1
			if run.count < most then
				if flight then
					throw(run, flight, cf, run.root.AssemblyLinearVelocity, now)
				else
					puffRing(run, cf, run.root.AssemblyLinearVelocity, now)
				end
			end
		end
	end
	if #bits > 0 then
		moveBits(dt, now, cam.CFrame)
	end
	if #rings > 0 then
		moveRings(dt, now)
	end
end)
Players.PlayerRemoving:Connect(stop)

-- ============ the others in our heat ============
local function rigOf(who: Player): BasePart?
	local kart = workspace:FindFirstChild(who.Name .. "_Kart")
	local root = kart and kart:FindFirstChild("Chassis")
	local cam = workspace.CurrentCamera
	if root and root:IsA("BasePart") and cam and (cam.CFrame.Position - root.Position).Magnitude < SIGHT then
		return root
	end
	return nil
end
local remotes = ReplicatedStorage:WaitForChild("Remotes")
task.spawn(function()
	local remote = remotes:WaitForChild("RigMoment") :: RemoteEvent
	remote.OnClientEvent:Connect(function(who: Player?, name: string)
		local stageNow = RigMoments.BOOSTS[name]
		local root = who and who ~= player and (stageNow or name == "launch") and rigOf(who)
		if who and root then
			burn(who, root, stageNow and (Tuning.DriftBoostDurations[stageNow] or Tuning.BoostPadDuration) or Tuning.LaunchSurgeTime)
		end
	end)
end)
task.spawn(function()
	local remote = remotes:WaitForChild("MaskFx") :: RemoteEvent
	remote.OnClientEvent:Connect(function(fx: any)
		if type(fx) ~= "table" or type(fx.by) ~= "string" then
			return
		end
		local userId = tonumber(fx.by:sub(2))
		local who = userId and Players:GetPlayerByUserId(userId)
		local def = Masks.byId[fx.mask or ""]
		if not (who and def) or who == player or not DASHES[def.move.kind] then
			return
		end
		local root = rigOf(who)
		if root then
			burn(who, root, tonumber(fx.seconds) or def.move.seconds)
		end
	end)
end)
