--!strict
-- Brings every rig nearby to life by turning its MOVERS (see RigKit): wheels roll and steer,
-- cranks spin, the body bounces and leans, the driver leans further, scarves and flags stream
-- out behind, and the engine puffs. Looks only; runs on each player's own machine.
--
-- Drivers act, too. Set the attribute `Mood` on any rig model (from any script) to one of
-- the ACTS below and its face, arms, bounce and speech marks follow; clear it (nil) and the
-- driver goes back to minding the road. Setting `LookAt` (a Vector3) gives it something to
-- stare at; otherwise it watches the bend, whoever is alongside, or, parked, the camera.
--
-- Rivals set the attribute `Carried` on their rig: its owner then moves only the root, and
-- every other piece is placed here, once a frame, in one BulkMoveTo for all rigs together.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local InputState = require(Shared:WaitForChild("InputState"))
local K = require(Shared:WaitForChild("UIKit"))
local Quality = require(Shared:WaitForChild("Quality"))
local RigMoments = require(Shared:WaitForChild("RigMoments"))
local State = require(Shared:WaitForChild("DriveState"))
local Tuning = require(Shared:WaitForChild("Tuning"))
local HitStop = require(script.Parent:WaitForChild("HitStop"))
local RigShow = require(script.Parent:WaitForChild("RigShow"))

local RANGE = 260 -- studs from the camera; further away nobody can tell
local LEAN_RANGE = 130 -- moving a whole body costs more than a wheel, so only up close
local LEAN_LIGHT = 70 -- the same with light graphics
local FACE_RANGE = 95 -- faces and arms are lost beyond this
local STEER = math.rad(24)
local MAX_TURN = math.rad(70) -- per frame: faster than this and wheels seem to run backwards
local BODY_LEAN = math.rad(4.5)
local DRIVER_LEAN = math.rad(13)
local FULL_SPEED = 90 -- studs/s at which leaning and flapping reach their most
local LOW = CFrame.new(0, -2, 0) -- the body leans about its axles
local LOW_BACK = LOW:Inverse()
local NECK, NECK_BACK = CFrame.new(0, -0.95, 0), CFrame.new(0, 0.95, 0)
local SHOULDER, SHOULDER_BACK = CFrame.new(0, 0, 1.1), CFrame.new(0, 0, -1.1)

-- ============ moods ============
-- A pose is a list of numbers, so moving from one mood to the next is a dozen small springs.
local EYE, PUPIL, BROW, FROWN, WIDE, OPEN, SMILE, LEAN, NOD, ARM_L, ARM_R, SWAY = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12
local POSE = 12
type Act = {
	pose: { number },
	beat: number, -- how fast the arms and the bounce go
	fist: boolean?, -- the arm pumps instead of waving
	bounce: number?, -- studs the whole rig hops
	shiver: number?, -- an engine being revved
	camera: boolean?, -- plays to the camera
	dizzy: boolean?,
	kick: number?, -- studs/s the body jumps when it starts
	mark: string?, -- see `marks`
	again: number?, -- seconds until the next one
}
local ACTS: { [string]: Act } = {
	--               eye  pupil brow  frown wide  open smile lean  nod   armL  armR  sway
	calm = { pose = { 1, 1, 0, 0, 1, 0.9, 0.25, 0, 0, 0, 0, 0 }, beat = 1 },
	effort = { pose = { 0.62, 0.9, -0.12, 0.35, 1.15, 1.7, -0.05, 0.24, 0.12, 0.05, 0.05, 0 }, beat = 1, mark = "sweat", again = 4 },
	rev = { pose = { 0.7, 0.9, -0.1, 0.4, 1.3, 2, 0.3, 0.2, 0.1, 0.1, 0.1, 0.12 }, beat = 24, fist = true, shiver = 0.07 },
	glee = { pose = { 1.12, 1.15, 0.16, -0.15, 1.25, 2.7, 0.2, -0.08, 0.1, 0.1, 0.1, 0.12 }, beat = 9, kick = 2.5, mark = "note", again = 1.6 },
	punch = { pose = { 1.12, 1.15, 0.18, -0.1, 1.3, 3, 0.2, -0.12, 0.2, 0, 1.5, 0.45 }, beat = 13, fist = true, kick = 4, mark = "note" },
	wave = { pose = { 1.05, 1.1, 0.14, -0.15, 1.2, 1.6, 0.45, -0.05, 0.05, 0, 1.8, 0.45 }, beat = 9, camera = true },
	anger = { pose = { 0.72, 0.75, -0.16, 0.6, 1.1, 2.1, -0.4, 0.1, 0.05, 0, 1.35, 0.42 }, beat = 17, fist = true, kick = 2, mark = "!!" },
	shock = { pose = { 1.35, 0.55, 0.26, -0.25, 0.6, 3.2, 0, -0.22, 0.1, 1.1, 1.1, 0.1 }, beat = 30, fist = true, kick = 5, mark = "?!" },
	dizzy = { pose = { 1.1, 0.7, 0.1, -0.35, 0.9, 2.2, -0.2, -0.05, 0, 0.35, 0.35, 0.15 }, beat = 6, dizzy = true, kick = -4, mark = "stars", again = 0.5 },
	cheer = { pose = { 1.1, 1.2, 0.18, -0.2, 1.35, 3.2, 0.2, -0.12, 0.2, 1.7, 1.7, 0.35 }, beat = 9, bounce = 0.5, camera = true, kick = 4, mark = "note", again = 1.2 },
	sad = { pose = { 0.55, 0.95, 0.06, -0.5, 0.95, 0.9, -0.45, 0.4, -0.24, -0.35, -0.35, 0 }, beat = 1, kick = -2, mark = "...", again = 3.5 },
}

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
	shown3: number,
	load: Load?, -- its pieces, on a carried rig
}
-- pieces that move as one: where each sits from its hub, and the hub from the rig's root
type Load = { at: CFrame, parts: { BasePart }, offsets: { CFrame } }
-- a loose piece of a face, moved about by hand
type Feature = { part: BasePart, mesh: SpecialMesh, at: CFrame, side: number, slot: number? }
type Face = {
	head: BasePart,
	load: Load?,
	headMesh: SpecialMesh?,
	whites: { Feature },
	pupils: { Feature },
	brows: { Feature },
	mouth: { Feature },
	drawn: { number }, -- what the pieces were last set to
}
-- a rig moved away from its chassis, for looks: tricks and hard hits
type Loose = {
	axis: Vector3,
	turn: number, -- of a trick: 0 to 1, once round
	hurry: boolean, -- on the ground already
	weld: Weld?, -- the rider's seat, while we move it
	c0: CFrame,
	seatAt: CFrame,
	hidden: { BasePart },
	away: boolean,
}
type Puff = { at: Attachment, style: string, emitter: ParticleEmitter? }
type Rig = {
	root: BasePart,
	movers: { Mover },
	fixed: Load?, -- everything outside the movers, on a carried rig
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
	pitchSpeed: number,
	wobble: number, -- loose wheels, dying away
	nextPuff: number,
	seed: number,
	near: boolean,
	-- the driver
	face: Face?,
	chestMesh: SpecialMesh?,
	chestDrawn: number,
	bob: number, -- squash and stretch, following the body a moment late
	bobSpeed: number,
	act: Act,
	actAt: number,
	oofUntil: number, -- a hard landing shows
	pose: { number },
	poseSpeed: { number },
	nextMark: number,
	blinkAt: number,
	gazeAt: number, -- when to choose somewhere new to look
	watched: BasePart?,
	yaw: number, -- of the head
	tilt: number,
	loose: Loose?,
	slamUntil: number, -- squashed by a hard landing
	show: RigShow.Show?, -- another player's flames and dust
}
local rigs: { [Instance]: Rig } = {}

-- a rider is posed after whatever carries it
local ORDER: { [string]: number } = { wheel = 0, body = 1, driver = 2 }
local function meshOf(p: Instance?): SpecialMesh?
	return p and p:FindFirstChildOfClass("SpecialMesh")
end
local function features(group: Instance, name: string): { Feature }
	local found: { Feature } = {}
	for _, side in { "L", "R" } do
		local part = group:FindFirstChild(name .. side)
		local mesh = meshOf(part)
		if part and part:IsA("BasePart") and mesh then
			table.insert(found, { part = part, mesh = mesh, at = part:GetAttribute("At") :: CFrame, side = side == "L" and -1 or 1 })
		end
	end
	return found
end

-- Worked out the first time a rig is seen, while its pieces are all in step, and kept.
local loads: { [Instance]: Load } = setmetatable({}, { __mode = "k" }) :: any
local function loadOf(holder: Instance, hub: BasePart, root: BasePart): Load
	local known = loads[holder]
	if known then
		return known
	end
	local load: Load = { at = root.CFrame:ToObjectSpace(hub.CFrame), parts = {}, offsets = {} }
	for _, d in holder:GetDescendants() do
		if not d:IsA("BasePart") or d == root then
			continue
		end
		if hub == root and d:FindFirstAncestor("Mover") then
			continue -- that mover has it
		end
		table.insert(load.parts, d)
		table.insert(load.offsets, hub.CFrame:ToObjectSpace(d.CFrame))
	end
	loads[holder] = load
	return load
end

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
			fixed = nil,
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
			pitchSpeed = 0,
			wobble = 0,
			nextPuff = 0,
			seed = math.random() * 100,
			near = false,
			face = nil,
			chestMesh = nil,
			chestDrawn = 0,
			bob = 0,
			bobSpeed = 0,
			act = ACTS.calm,
			actAt = 0,
			oofUntil = 0,
			pose = table.clone(ACTS.calm.pose),
			poseSpeed = table.create(POSE, 0),
			nextMark = 0,
			blinkAt = os.clock() + math.random() * 4,
			gazeAt = 0,
			watched = nil,
			yaw = 0,
			tilt = 0,
			loose = nil,
			slamUntil = 0,
			show = nil,
		}
		if not rig:IsDescendantOf(workspace) then
			entry.heaveSpeed = -5 -- set down on the workshop's stand with a bounce
		end
		rigs[rig] = entry
	end
	local kind = group:GetAttribute("Kind") :: string
	local load: Load? = nil
	if rig:GetAttribute("Carried") then
		load = loadOf(group, hub, root)
		entry.fixed = loadOf(rig, root, root)
	end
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
		shown = 99, -- not a pose, so the first one is always drawn
		shown2 = 99,
		shown3 = 99,
		load = load,
	})
	table.sort(entry.movers, function(a, b)
		return rank(a) < rank(b)
	end)
	if kind == "driver" then
		entry.chestMesh = meshOf(hub)
	elseif kind == "head" then
		group:WaitForChild("MouthL", 5) -- one sent by the server can arrive in pieces
		entry.face = {
			head = hub,
			load = load,
			headMesh = meshOf(hub),
			whites = features(group, "White"),
			pupils = features(group, "Pupil"),
			brows = features(group, "Brow"),
			mouth = features(group, "Mouth"),
			drawn = table.create(10, 99),
		}
		if load and entry.face then
			for _, set in { entry.face.brows, entry.face.mouth } do
				for _, f in set do
					f.slot = table.find(load.parts, f.part)
				end
			end
		end
	elseif kind == "body" then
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

-- ============ speech marks ============
-- "!", notes, drops and stars over a head, from a small shared pool. Sizes are in studs, so
-- they shrink with distance and never cover the race.
type Mark = { gui: BillboardGui, box: Frame, kinds: { [string]: GuiObject }, stars: { TextLabel }, rig: Rig?, kind: string, born: number, life: number }
local WORDS: { [string]: Color3 } = { ["!"] = K.BRASS, ["?!"] = K.CREAM, ["!!"] = K.CORAL, ["..."] = K.CREAM }
local LIFE: { [string]: number } = { stars = 0.8, note = 1.1, sweat = 0.9, ["..."] = 1.8 }

local function blob(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, turn: number, round: number)
	local f = K.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(w, h), Rotation = turn, BackgroundColor3 = color, BorderSizePixel = 0 }, parent)
	K.new("UICorner", { CornerRadius = UDim.new(round, 0) }, f)
end
local function word(parent: Instance, text: string, color: Color3, size: number): TextLabel
	return K.text(parent, text, 14, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		FontFace = K.DISPLAY,
		TextScaled = true,
		TextColor3 = color,
		TextStrokeColor3 = K.INK,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
end
local function group(parent: Instance): Frame
	return K.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, parent)
end

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local pool: { Mark } = {}
local function makeMark(): Mark
	local gui = K.new("BillboardGui", { Name = "RigMark", Size = UDim2.fromScale(3.4, 3.4), LightInfluence = 0, MaxDistance = 130, Enabled = false, ResetOnSpawn = false }, playerGui) :: BillboardGui
	local box = K.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1 }, gui) :: Frame
	local kinds: { [string]: GuiObject } = {}
	for text, color in WORDS do
		kinds[text] = word(box, text, color, 1)
	end
	local note = group(box)
	for _, edge in { 0.05, 0 } do -- an ink copy behind makes the outline
		local color = edge > 0 and K.INK or K.BRASS
		blob(note, 0.38, 0.74, 0.32 + edge * 2, 0.24 + edge * 2, color, -20, 0.5)
		blob(note, 0.52, 0.46, 0.07 + edge * 2, 0.6 + edge, color, 0, 0.3)
		blob(note, 0.64, 0.25, 0.26 + edge * 2, 0.11 + edge * 2, color, 28, 0.4)
	end
	kinds.note = note
	local sweat = group(box)
	for _, x in { 0.2, 0.82 } do
		blob(sweat, x, 0.52, 0.17, 0.34, K.INK, x < 0.5 and 24 or -24, 0.5)
		blob(sweat, x, 0.52, 0.11, 0.27, Color3.fromRGB(150, 220, 246), x < 0.5 and 24 or -24, 0.5)
	end
	kinds.sweat = sweat
	local sky = group(box)
	local stars: { TextLabel } = {}
	for n = 1, 3 do
		stars[n] = word(sky, "★", n == 2 and K.CREAM or K.BRASS, 0.42)
	end
	kinds.stars = sky
	for _, item in kinds do
		item.Visible = false
	end
	return { gui = gui, box = box, kinds = kinds, stars = stars, rig = nil, kind = "!", born = 0, life = 0 }
end

local function showMark(rig: Rig, kind: string, now: number)
	local best: Mark? = nil
	for _, m in pool do
		if m.rig == rig then
			if m.kind == kind then
				m.life = now - m.born + (LIFE[kind] or 1) -- still up: keep it there
				return
			end
			best = m
			break
		elseif not best or (best.rig and (not m.rig or m.born < best.born)) then
			best = m
		end
	end
	if (not best or (best.rig and best.rig ~= rig)) and #pool < 5 then
		best = makeMark()
		table.insert(pool, best :: Mark)
	end
	local m = best :: Mark
	m.kinds[m.kind].Visible = false
	m.kinds[kind].Visible = true
	m.rig, m.kind, m.born, m.life = rig, kind, now, LIFE[kind] or 1
	local face = rig.face
	m.gui.Adornee = face and face.head or rig.root
	m.gui.StudsOffsetWorldSpace = Vector3.new(0, face and 3.3 or 9, 0)
	m.box.Size = UDim2.new()
	m.gui.Enabled = true
end

local function moveMarks(now: number)
	for _, m in pool do
		local rig = m.rig
		if not rig then
			continue
		end
		local age = now - m.born
		local left = m.life - age
		if left <= 0 or rig.faded or not rig.root.Parent then
			m.rig = nil
			m.gui.Enabled = false
			m.gui.Adornee = nil
			continue
		end
		-- springs open past its size, and shuts quickly
		local size = math.min(1 - math.exp(-9 * age) * math.cos(age * 20), left / 0.12)
		m.box.Size = UDim2.fromScale(size, size)
		local x, y = 0.5, 0.5
		if m.kind == "note" then
			x, y = 0.5 + math.sin(age * 7) * 0.12, 0.6 - age * 0.35
		elseif m.kind == "sweat" then
			y = 0.75 + age * 0.4
		elseif m.kind == "stars" then
			y = 0.85
			for n, star in m.stars do
				local turn = now * 6 + n * 2.094
				star.Position = UDim2.fromScale(0.5 + math.cos(turn) * 0.42, 0.5 + math.sin(turn) * 0.14)
				star.ZIndex = math.sin(turn) > 0 and 2 or 1
			end
		end
		m.box.Position = UDim2.fromScale(x, y)
	end
end

-- ============ faces ============
-- Eyes only slide and stretch their meshes, which moves no part. Brows and mouth tilt, so
-- those are placed again, and only when they have really changed.
local function changed(drawn: { number }, i: number, to: number, by: number): boolean
	if math.abs(drawn[i] - to) < by then
		return false
	end
	drawn[i] = to
	return true
end
local function setFeature(f: Face, q: Feature, at: CFrame)
	if f.load and q.slot then
		f.load.offsets[q.slot] = at
	else
		q.part.CFrame = f.head.CFrame * at
	end
end
local function drawFace(f: Face, p: { number }, open: number, lookX: number, lookY: number, swirl: number, squash: number)
	local d = f.drawn
	local eye, pupil = math.max(p[EYE] * open, 0.1), p[PUPIL]
	local a, b = changed(d, 1, eye, 0.03), changed(d, 2, pupil, 0.03)
	if a then
		for _, w in f.whites do
			w.mesh.Scale = Vector3.new(1, eye, 1)
		end
	end
	local c = changed(d, 3, lookX, 0.008)
	local e = changed(d, 4, lookY, 0.008)
	local s = changed(d, 5, swirl, 0.05)
	if a or b or c or e or s then
		for _, q in f.pupils do
			q.mesh.Scale = Vector3.new(pupil, pupil * math.min(eye, 1), 1)
			if swirl > 0 then
				q.mesh.Offset = Vector3.new(math.cos(swirl) * 0.13, math.sin(swirl) * q.side * 0.13, 0)
			else
				q.mesh.Offset = Vector3.new(lookX, lookY, 0)
			end
		end
	end
	a, b = changed(d, 6, p[BROW], 0.01), changed(d, 7, p[FROWN], 0.02)
	if a or b then
		for _, q in f.brows do
			setFeature(f, q, q.at * CFrame.new(0, p[BROW], 0) * CFrame.Angles(0, 0, q.side * p[FROWN]))
		end
	end
	a, b, c = changed(d, 8, p[WIDE], 0.03), changed(d, 9, p[OPEN], 0.05), changed(d, 10, p[SMILE], 0.02)
	if a or b or c then
		local alone = #f.mouth == 1 -- a light rig's mouth is one piece: it opens, but can't curl
		local apart = 0.16 * (p[WIDE] - 1) - 0.03 * (p[OPEN] - 1) -- wide open, the halves meet
		for _, q in f.mouth do
			q.mesh.Scale = Vector3.new(p[WIDE], p[OPEN], 1)
			if not alone then
				setFeature(f, q, q.at * CFrame.new(q.side * apart, 0, 0) * CFrame.Angles(0, 0, q.side * p[SMILE]))
			end
		end
	end
	local mesh = f.headMesh
	if mesh and math.abs(mesh.Scale.Y - (1 + squash)) > 0.01 then
		mesh.Scale = Vector3.new(1 - squash * 0.5, 1 + squash, 1) -- not in depth: the face would sink in
	end
end

-- ============ every frame ============
local mine = Players.LocalPlayer.Name .. "_Kart"
local own: Rig? = nil

local function kick(rig: Rig, up: number, nose: number, wobble: number)
	rig.heaveSpeed += up
	rig.pitchSpeed += nose
	rig.wobble = math.min(rig.wobble + wobble, 1)
end
-- what happens to our own rig: it has a real person in it, so the rig does the acting
local function mineDoes(event: string, up: number, nose: number, wobble: number, mark: string?)
	Bus.on(event, function()
		local rig = own
		if rig then
			kick(rig, up, nose, wobble)
			if mark then
				showMark(rig, mark, os.clock())
			end
		end
	end)
end
mineDoes("launch", -5, 0.8, 0.5)
mineDoes("perfectLaunch", 3, 0, 0, "note")
mineDoes("boostPad", -3.5, 0.6, 0.2)
mineDoes("skidBoost", -3.5, 0.6, 0.2)
mineDoes("powerBoost", -4, 0.7, 0.3)
mineDoes("overtook", 2.5, 0, 0, "note")
mineDoes("bump", 3, 0, 0.7)
mineDoes("crash", 4, 0.9, 1)
mineDoes("loopDone", -3.5, 0.6, 0.2)
mineDoes("gatePassed", 1.5, 0, 0)
mineDoes("trickLanded", -3.5, 0.6, 0.3, "note")
mineDoes("trickBailed", 4, 0.9, 1)
mineDoes("skidStart", 3.5, 0, 0.15) -- a hop into the skid
local SLAM, SLAM_TIME = 60, 0.45 -- studs/s, seconds
local function slam(rig: Rig)
	rig.slamUntil = os.clock() + SLAM_TIME
	kick(rig, -13, 0, 1)
end
Bus.on("landed", function(impact: number)
	if own and impact > SLAM then
		slam(own)
	elseif own then
		kick(own, -math.clamp(impact * 0.05, 1, 4), 0, math.clamp(impact / 90, 0.2, 0.8))
	end
end)
Bus.on("playerFrozen", function(seconds: number)
	local rig = own
	if not rig then
		return
	end
	kick(rig, 5, 0, 1)
	local over = os.clock() + math.clamp(tonumber(seconds) or 1, 0.4, 5)
	while os.clock() < over and own == rig do
		showMark(rig, "stars", os.clock())
		task.wait(0.4)
	end
end)

-- who or what a driver looks at, thought about a few times a second
local WATCH_WITHIN = 26
local function chooseGaze(rig: Rig)
	local best: BasePart? = nil
	local near = WATCH_WITHIN
	if math.abs(rig.speed) > 4 then
		for model, other in rigs do
			if other ~= rig and other.near and model.Name ~= "GhostRig" then
				local away = (other.root.Position - rig.root.Position).Magnitude
				if away > 1 and away < near then
					best, near = other.root, away
				end
			end
		end
	end
	rig.watched = best
end

-- the turn a mover makes from its rest pose
local function flap(speed: number, now: number, seed: number): (number, number)
	local wind = math.clamp(speed / FULL_SPEED, 0, 1)
	local droop = math.rad(62) * (1 - wind) ^ 2 + math.sin(now * 13 + seed) * 0.16 * wind
	local sway = math.sin(now * (2 + wind * 9) + seed) * (0.05 + 0.2 * wind)
	return droop, sway
end

-- ============ off its wheels ============
-- A trick turns the whole rig right round, rider and all, about its middle; a hard hit holds
-- it still for a moment (HitStop); a hard landing sinks the rider with the body. The chassis
-- stays where it is, so the camera and the physics never notice. The axles are fixed to the
-- chassis: they hide while the rest is away from it.
local SPIN_AT, SPIN_BACK = CFrame.new(0, 1.2, 0), CFrame.new(0, -1.2, 0)
local SPINS: { [string]: Vector3 } = {
	rollLeft = Vector3.zAxis,
	rollRight = -Vector3.zAxis,
	front = -Vector3.xAxis,
	back = Vector3.xAxis,
}
local trickSeen = 0 -- our own: when the one we last drew began

local function looseOf(rig: Rig): Loose
	local l = rig.loose
	if not l then
		l = { axis = Vector3.zAxis, turn = 1, hurry = false, weld = nil, c0 = CFrame.identity, seatAt = CFrame.identity, hidden = {}, away = false }
		rig.loose = l
	end
	return l :: Loose
end
local function startSpin(rig: Rig, trick: string)
	local l = looseOf(rig)
	l.axis, l.turn, l.hurry = SPINS[trick] or Vector3.zAxis, 0, false
end

local function holdRider(l: Loose, model: Model, root: BasePart)
	if l.weld and l.weld.Parent then
		return
	end
	local seat = model:FindFirstChildOfClass("Seat")
	local weld = seat and seat:FindFirstChild("SeatWeld")
	if seat and weld and weld:IsA("Weld") then
		l.weld, l.c0, l.seatAt = weld, weld.C0, root.CFrame:ToObjectSpace(seat.CFrame)
	end
end
local function hideAxles(l: Loose, model: Model, root: BasePart)
	l.away = true
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p ~= root and not p:IsA("Seat") then
			p.LocalTransparencyModifier = 1
			table.insert(l.hidden, p)
		end
	end
end
local function showAxles(l: Loose)
	l.away = false
	for _, p in l.hidden do
		p.LocalTransparencyModifier = 0
	end
	table.clear(l.hidden)
end

-- What to move everything by now, measured from the chassis, or nil for nothing. `sink` is
-- how far the rider goes down with the body.
local function looseNow(rig: Rig, l: Loose, model: Model, cf: CFrame, held: CFrame?, sink: number, dt: number): CFrame?
	local move: CFrame? = nil
	if l.turn < 1 then
		-- landed too soon: whip round the rest of the way
		l.turn = math.min(l.turn + dt / (l.hurry and 0.12 or Tuning.TrickTime), 1)
		if l.turn < 1 then
			local eased = (l.turn + l.turn * l.turn * (3 - 2 * l.turn)) / 2
			move = SPIN_AT * CFrame.fromAxisAngle(l.axis, eased * 2 * math.pi) * SPIN_BACK
		end
	end
	if held then
		local back = cf:ToObjectSpace(held)
		move = move and back * move or back
	end
	local wasAway = l.away
	if move and not wasAway then
		hideAxles(l, model, rig.root)
	elseif wasAway and not move then
		showAxles(l)
	end
	if move or sink ~= 0 then
		holdRider(l, model, rig.root)
		if l.weld then
			l.weld.C0 = l.seatAt:Inverse() * (move or CFrame.identity) * CFrame.new(0, sink, 0) * l.seatAt * l.c0
		end
	elseif l.weld then
		l.weld.C0 = l.c0
		l.weld = nil
	end
	return move or (wasAway and CFrame.identity or nil) -- once more at rest, to put it all back
end

-- ============ the others in our heat ============
-- What their rigs just did, passed on by the server a word at a time (see RigMoments).
task.spawn(function()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RigMoment") :: RemoteEvent
	remote.OnClientEvent:Connect(function(who: Player?, name: string)
		local model = who and workspace:FindFirstChild(who.Name .. "_Kart")
		local rig = model and rigs[model]
		if not rig or rig == own then
			return
		end
		if RigMoments.TRICKS[name] then
			startSpin(rig, name)
			return
		end
		local show = rig.show or RigShow.fit(rig.root)
		rig.show = show
		local much = fancy and 1 or 0.5
		local stage = RigMoments.BOOSTS[name]
		if stage then
			kick(rig, -3.5, 0.6, 0.2)
			RigShow.burn(show, stage, Tuning.DriftBoostDurations[stage] or Tuning.BoostPadDuration)
		elseif name == "launch" then
			kick(rig, -5, 0.8, 0.5)
			show.steam:Emit(math.ceil(18 * much))
			RigShow.burn(show, 0, Tuning.LaunchSurgeTime)
		elseif name == "land" or name == "slam" then
			if rig.loose then
				rig.loose.hurry = true
			end
			if name == "slam" then
				slam(rig)
			end
			show.dust:Emit(math.ceil((name == "slam" and 22 or 9) * much))
		end
	end)
end)

-- every piece of every carried rig, sent to the engine together
local bulkParts: { BasePart }, bulkPlaces: { CFrame } = {}, {}
local bulkCount = 0
local function carry(load: Load, root: CFrame)
	local hub = root * load.at
	local offsets = load.offsets
	local n = bulkCount
	for i, part in load.parts do
		n += 1
		bulkParts[n] = part
		bulkPlaces[n] = hub * offsets[i]
	end
	bulkCount = n
end
local function carryAll(rig: Rig, root: CFrame)
	carry(rig.fixed :: Load, root)
	for _, m in rig.movers do
		if m.load then
			carry(m.load, root)
		end
	end
end
local function sendBulk()
	for i = #bulkParts, bulkCount + 1, -1 do -- fewer than last frame
		bulkParts[i] = nil
		bulkPlaces[i] = nil
	end
	if bulkCount > 0 then
		workspace:BulkMoveTo(bulkParts, bulkPlaces, Enum.BulkMoveMode.FireCFrameChanged)
	end
	bulkCount = 0
end

RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam or dt <= 0 then
		return
	end
	local eye = cam.CFrame.Position
	local now = os.clock()
	local step = math.min(dt, 1 / 30)
	moveMarks(now)
	for model, rig in rigs do
		if not model.Parent then
			rigs[model] = nil
			if own == rig then
				own = nil
			end
			continue
		end
		if rig.show and rig.show.burning and now > rig.show.burnUntil then
			RigShow.cool(rig.show)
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
		rig.near = away < FACE_RANGE
		if rig.fixed and away > LEAN_RANGE then -- only its place on the road shows from here
			if moved.Magnitude > 0.001 or turn ~= 0 then
				carryAll(rig, cf)
			end
			continue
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
		if isMine then
			own = rig
		end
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

		-- what mood is the driver in?
		local acting = rig.near and rig.face ~= nil and not faded
		local mood = model:GetAttribute("Mood")
		local act = type(mood) == "string" and ACTS[mood] or nil
		if not act then
			act = ACTS.calm
			if now < rig.oofUntil then
				act = ACTS.shock
			elseif pace > 0.5 and math.abs(rig.steer) > 0.4 then
				act = ACTS.effort
			end
		end
		local doing = act :: Act
		if doing ~= rig.act then
			rig.act, rig.actAt, rig.nextMark = doing, now, now
			rig.heaveSpeed += doing.kick or 0
			if doing.dizzy then
				rig.wobble = 1
			end
		end
		local mark = doing.mark
		if mark and inWorld and rig.near and not faded and now >= rig.nextMark then
			rig.nextMark = now + (doing.again or 1e9)
			-- everyday effort shows on the face; only a mood somebody asked for gets a mark
			if mood or now < rig.oofUntil then
				showMark(rig, mark, now)
			end
		end

		-- springs: landing squashes the body down on its wheels, then it stretches and settles
		local jolt = math.clamp(rise - rig.rise, -12, 12)
		rig.rise = rise
		rig.heaveSpeed -= jolt * 0.38
		rig.heaveSpeed += (-170 * rig.heave - 9 * rig.heaveSpeed) * step
		local slammed = math.clamp((rig.slamUntil - now) / 0.15, 0, 1)
		-- a real person is sitting in ours, and only sinks with it after a hard landing
		local most = slammed > 0 and 0.85 or isMine and 0.5 or 0.75
		rig.heave = math.clamp(rig.heave + rig.heaveSpeed * step, -most, most)
		if rig.heave < -0.62 and rise > -4 and rig.speed > 20 and not isMine then
			rig.oofUntil = now + 0.45
		end
		local pull = math.clamp((rig.speed - before) / dt * 0.0016, -0.07, 0.07)
		rig.pitchSpeed += ((pull - rig.pitch) * 110 - 9 * rig.pitchSpeed) * step
		rig.pitch = math.clamp(rig.pitch + rig.pitchSpeed * step, -0.16, 0.16)
		rig.wobble = math.min(rig.wobble + math.max(math.abs(jolt) - 3, 0) * 0.04, 1) * math.exp(-2.6 * dt)

		local leaning = away < LEAN_LIGHT or (away < LEAN_RANGE and fancy) or isMine
		local heave, roll, pitch = 0, 0, 0
		if leaning then
			-- the road's hum; the player's own engine shivers even when parked
			local hum = math.sin(now * 41 + rig.seed) * 0.035 * pace
			if isMine then
				hum += math.sin(now * 57) * 0.012
			end
			hum += math.sin(now * 74) * (doing.shiver or 0)
			hum += math.abs(math.sin((now - rig.actAt) * doing.beat * 0.5)) * (doing.bounce or 0)
			heave, roll, pitch = rig.heave + hum, rig.steer * BODY_LEAN * pace, rig.pitch
			if isMine then -- KartController already leans and pitches our own chassis
				roll, pitch = roll * 0.25, pitch * 0.4
			end
			-- the driver is softer than the rig: squashed and stretched a moment later
			rig.bobSpeed += ((-rig.heaveSpeed * 0.035 - rig.bob) * 260 - 13 * rig.bobSpeed) * step
			rig.bob = math.clamp(rig.bob + rig.bobSpeed * step, -0.2, 0.2)
		end
		local wobble = 0
		if rig.wobble > 0.02 then
			wobble = rig.wobble
		end

		-- the driver's face and arms
		local p = rig.pose
		local yaw, tilt, tip = rig.yaw, rig.tilt + p[NOD], 0 -- too far off to act: hold the pose
		local side, pump = 0, 0
		local gazeX, gazeY = 0, 0
		if acting then
			local want, speeds = doing.pose, rig.poseSpeed
			for i = 1, POSE do
				speeds[i] += ((want[i] - p[i]) * 230 - 19 * speeds[i]) * step
				p[i] += speeds[i] * step
			end
			local osc = math.sin((now - rig.actAt) * doing.beat) * p[SWAY]
			if doing.fist then
				pump = osc
			else
				side = osc
			end

			if now > rig.gazeAt then
				rig.gazeAt = now + 0.25 + math.random() * 0.1
				chooseGaze(rig)
			end
			local spot: any = model:GetAttribute("LookAt")
			local parkedUp = math.abs(rig.speed) < 4
			if typeof(spot) ~= "Vector3" then
				spot = nil
				if rig.watched then
					spot = rig.watched.Position
				elseif inWorld and (doing.camera or (parkedUp and away < 70)) then
					spot = eye
				end
			end
			local wantYaw, wantTilt = rig.steer * 0.5 * pace, 0
			if spot then
				local to = cf:PointToObjectSpace(spot)
				local reach = parkedUp and 1.75 or 1.1 -- eyes on the road, mostly
				wantYaw = math.clamp(math.atan2(-to.X, -to.Z), -reach, reach)
				wantTilt = math.clamp(math.atan2(to.Y - 4.5, math.sqrt(to.X * to.X + to.Z * to.Z)), -0.35, 0.45)
			end
			-- the eyes get there first and the head comes after
			local follow = 1 - math.exp(-7 * dt)
			rig.yaw += (wantYaw - rig.yaw) * follow
			rig.tilt += (wantTilt - rig.tilt) * follow
			yaw, tilt = rig.yaw, rig.tilt + p[NOD]
			gazeX = -math.clamp((wantYaw - rig.yaw) * 0.5 + wantYaw * 0.08, -1, 1) * 0.15
			gazeY = math.clamp((wantTilt - rig.tilt) * 0.5 + wantTilt * 0.1, -1, 1) * 0.12
			if doing.dizzy then
				local since = now - rig.actAt
				yaw = 0
				if since < 0.8 then -- right round, twice, slowing
					yaw = (1 - (1 - since / 0.8) ^ 2) * 4 * math.pi
				end
				tilt, tip = math.cos(now * 7) * 0.24, math.sin(now * 7) * 0.24
			end
		end
		-- where the body and driver are now, measured from the chassis
		local held: CFrame? = nil
		if isMine and inWorld then
			held = HitStop.drawn(cf)
			if State.trick ~= "" and State.trickAt ~= trickSeen then
				trickSeen = State.trickAt
				startSpin(rig, State.trick)
			elseif rig.loose then
				rig.loose.hurry = State.trick == ""
			end
		end
		local loose = rig.loose
		if not loose and (held or slammed > 0) then
			loose = looseOf(rig)
		end
		local spin = loose and looseNow(rig, loose, model :: Model, cf, held, rig.heave * slammed, dt) or nil
		local bodyAt, driverAt = CFrame.identity, CFrame.identity
		local bodyMoved, driverMoved = false, false
		for _, m in rig.movers do
			local a, b, c = 0, 0, 0 -- the numbers that make up this mover's pose
			local pose
			if m.kind == "wheel" then
				m.angle = (m.angle - math.clamp(rig.speed * dt / m.radius, -MAX_TURN, MAX_TURN)) % (2 * math.pi)
				a, b = m.angle, m.front and rig.steer * STEER or 0
				if leaning then -- knocked wheels wobble, and splay as the body comes down on them
					local out = m.rest.X < 0 and -1 or 1
					c = math.clamp(heave * out * 0.22, -0.14, 0.14) + math.sin(now * 31 + m.rest.X * 2 + m.rest.Z) * wobble * 0.14
				end
				pose = CFrame.Angles(0, b, c) * CFrame.Angles(a, 0, 0)
			elseif m.kind == "body" then
				a, b = heave, roll + pitch * 2
				pose = CFrame.new(0, heave, 0) * LOW * CFrame.Angles(pitch, 0, roll) * LOW_BACK
			elseif m.kind == "driver" then
				a, b, c = leaning and rig.steer * DRIVER_LEAN * pace or 0, pitch * 2, rig.bob
				if rig.face then
					b += p[LEAN]
				end
				pose = CFrame.new(0, c * 1.2, 0) * CFrame.Angles(-b, a * 0.6, a)
				local mesh = rig.chestMesh
				if mesh and math.abs(rig.chestDrawn - c) > 0.008 then
					rig.chestDrawn = c
					mesh.Scale = Vector3.new(1 - c * 0.5, 1 + c, 1 - c * 0.5)
				end
			elseif m.kind == "head" then
				a, b, c = yaw, tilt, tip + rig.bob
				pose = CFrame.new(0, rig.bob * 1.6, 0) * NECK * CFrame.Angles(0, a, 0) * CFrame.Angles(b, 0, tip) * NECK_BACK
			elseif m.kind == "armL" or m.kind == "armR" then
				local left = m.kind == "armL"
				a = left and p[ARM_L] or p[ARM_R]
				-- the other arm goes the other way, and one at rest stays on the wheel
				local raised = math.clamp(math.abs(a) * 1.4, 0.3, 1)
				local lift = math.max(a, 0)
				b = side * raised - lift * 0.14 -- up means out as well, clear of the hat
				a += pump * raised
				if left then
					b = -b
				end
				pose = CFrame.new(0, lift * 0.45, 0) * SHOULDER * CFrame.Angles(0, 0, b) * CFrame.Angles(a, 0, 0) * SHOULDER_BACK
			elseif m.kind == "helm" then
				a = rig.steer * 1.4
				pose = CFrame.Angles(a, 0, 0)
			elseif m.kind == "flap" then
				a, b = flap(rig.speed, now, rig.seed)
				a = math.clamp(a + rig.heaveSpeed * 0.07, -0.6, 1.4) -- thrown about by bumps
				pose = CFrame.Angles(a, b, 0)
			elseif m.kind == "sway" then -- a topper that turns with the corners
				a = math.sin(now * 1.3 + rig.seed) * 0.35 + rig.steer * 0.6 * pace
				b = math.sin(now * (3 + pace * 6)) * 0.05
				pose = CFrame.Angles(0, a, 0) * CFrame.Angles(0, 0, b)
			elseif m.kind == "bob" then -- one that nods and hops on the spot
				local beat = now * 4 + rig.seed
				a, b = math.abs(math.sin(beat)) * (0.05 + pace * 0.07), math.sin(beat) * (0.05 + pace * 0.05)
				pose = CFrame.new(0, a, 0) * CFrame.Angles(0, 0, b)
			elseif m.kind == "peek" then -- out of its door, a look round, and in again
				a = math.clamp(math.sin(now * 1.8 + rig.seed) * 2.5, -0.2, 1) * 0.6
				pose = CFrame.new(0, 0, a)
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

			local still = math.abs(a - m.shown) < 0.002 and math.abs(b - m.shown2) < 0.002 and math.abs(c - m.shown3) < 0.002
			if spin and not m.on then
				still = false
			end
			local carrier = m.on == "body" and bodyAt or m.on == "driver" and driverAt or CFrame.identity
			local carried = m.on == "body" and bodyMoved or m.on == "driver" and driverMoved
			local place = m.rest * pose
			if spin and not m.on then -- the rest ride on these
				place = spin * place
			end
			if m.kind == "body" then
				bodyAt, bodyMoved = place, not still
			elseif m.kind == "driver" then
				driverAt, driverMoved = carrier * place, carried or not still
			end
			if m.weld then
				if not still then
					m.weld.C0 = place -- whatever rides on it follows by itself
				end
			elseif m.load then
				if carried or not still then
					m.load.at = carrier * place
				end
			elseif carried or not still then
				m.group:PivotTo(cf * carrier * place)
			end
			if not still then
				m.shown, m.shown2, m.shown3 = a, b, c
			end
			local face = rig.face
			if m.kind == "head" and face and acting then
				local open = 1
				local blink = now - rig.blinkAt
				if blink > 0.14 then
					rig.blinkAt = now + 1.4 + math.random() * 3.6
				elseif blink > 0 then
					open = math.abs(blink / 0.07 - 1)
				end
				local swirl = 0
				if doing.dizzy then
					swirl = now * 11 % (2 * math.pi) + 0.1
				end
				drawFace(face, p, open, gazeX, gazeY, swirl, rig.bob * 0.7)
			end
		end
		if rig.fixed then
			carryAll(rig, cf)
		end

		if fancy and not faded and inWorld and away < LEAN_RANGE and (rig.speed > 6 or doing.shiver) and now > rig.nextPuff then
			rig.nextPuff = now + 0.34 - 0.24 * math.max(pace, doing.shiver and 0.8 or 0)
			for _, puff in rig.puffs do
				local e = puff.emitter or emitterFor(puff)
				e:Emit(1)
			end
		end
	end
	sendBulk()
end)
