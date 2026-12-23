--!strict
-- In-race mechanics that need the local rig: picking up cogs and crates (proximity, then
-- the server validates) and judging gates (pass or miss). Also brings those things to life:
-- turning, bobbing, bursts, and the streak counter over the rig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))
local Quality = require(Shared:WaitForChild("Quality"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local collectRemote = remotes:WaitForChild("CollectProp") :: RemoteEvent
local props = workspace:WaitForChild("ModeProps")

local MOVE_WITHIN = 380 -- studs from the camera
local GRAB = 9.5
local STREAK_GAP = 3 -- seconds between cogs before a run is over (the sound uses the same)

local mode: string? = nil
local racing = false
local fancy = true
Quality.watch(function(on: boolean)
	fancy = on
end)

-- ============ bursts (pooled) ============
local anchor = Instance.new("Part") -- at the origin, so its attachments' CFrames are the world's
anchor.Name = "PickupFx"
anchor.Size = Vector3.one
anchor.Transparency = 1
anchor.Anchored = true
anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = false, false, false
anchor.CFrame = CFrame.identity
anchor.Parent = workspace

type Spout = { at: Attachment, spark: ParticleEmitter, puff: ParticleEmitter }
local spouts: { Spout } = {}
for i = 1, 5 do
	local at = K.new("Attachment", {}, anchor) :: Attachment
	spouts[i] = {
		at = at,
		spark = K.new("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Size = NumberSequence.new(1.5, 0),
			Lifetime = NumberRange.new(0.25, 0.6),
			Speed = NumberRange.new(18, 40),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 3,
			LightEmission = 1,
			LightInfluence = 0,
			VelocityInheritance = 0,
			Enabled = false,
		}, at),
		puff = K.new("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/smoke_main.dds",
			Size = NumberSequence.new(1.5, 5),
			Transparency = NumberSequence.new(0.4, 1),
			Lifetime = NumberRange.new(0.3, 0.6),
			Speed = NumberRange.new(8, 18),
			SpreadAngle = Vector2.new(180, 180),
			Rotation = NumberRange.new(0, 360),
			Enabled = false,
		}, at),
	}
end
local nextSpout = 1
local function burst(at: Vector3, color: Color3, sparks: number, puffs: number)
	local s = spouts[nextSpout]
	nextSpout = nextSpout % #spouts + 1
	s.at.CFrame = CFrame.new(at)
	s.spark.Color, s.puff.Color = ColorSequence.new(color), ColorSequence.new(color:Lerp(K.CREAM, 0.5))
	s.spark:Emit(fancy and sparks or math.ceil(sparks / 2))
	if puffs > 0 then
		s.puff:Emit(puffs)
	end
end

-- ============ streaks ============
local streakTag = K.new("BillboardGui", { Name = "Streak", Size = UDim2.fromOffset(190, 60), StudsOffsetWorldSpace = Vector3.new(0, 10, 0), AlwaysOnTop = true, LightInfluence = 0, Enabled = false, ResetOnSpawn = false }, player:WaitForChild("PlayerGui")) :: BillboardGui
local streakText = K.text(streakTag, "", 40, { Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.3 })
local streakScale = K.new("UIScale", {}, streakText) :: UIScale
local streakToken = 0
local HEAT = { K.BRASS, Color3.fromRGB(255, 150, 66), K.CORAL }
local function heatOf(run: number): Color3
	return HEAT[math.clamp(run // 5 + 1, 1, #HEAT)]
end
local function showStreak(run: number, words: string, root: BasePart)
	streakToken += 1
	local mine = streakToken
	if run < 2 then
		streakTag.Enabled = false
		return
	end
	streakTag.Adornee = root
	streakTag.Enabled = true
	streakText.Text = ("%s x%d"):format(words, run)
	streakText.TextColor3 = heatOf(run)
	streakScale.Scale = 1.3 + math.min(run, 15) * 0.03
	TweenService:Create(streakScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 0.8 + math.min(run, 15) * 0.02 }):Play()
	task.delay(1.4, function()
		if streakToken == mine then
			streakTag.Enabled = false
		end
	end)
end

-- ============ what is standing on the course ============
type Item = { model: Model, name: string, cog: boolean, at: Vector3, parts: { BasePart }, hidden: boolean, grabbedUntil: number, phase: number, turn: number, scale: number, popAt: number, growAt: number }
local items: { [Instance]: Item } = {}
type Gate = { index: number, pos: Vector3, half: number }
local gates: { [Instance]: Gate } = {}
local judged: { [number]: boolean } = {}

local function seen(item: Item, yes: boolean)
	for _, p in item.parts do
		p.LocalTransparencyModifier = yes and 0 or 1
	end
end
local function scaleTo(item: Item, to: number)
	if math.abs(to - item.scale) > 0.02 or (to == 1 and item.scale ~= 1) then
		item.scale = to
		item.model:ScaleTo(to)
	end
end

local POP, GROW = 0.2, 0.7 -- seconds
local function pop(item: Item, now: number, chassis: BasePart?)
	local t = (now - item.popAt) / POP
	if t >= 1 then
		item.popAt = 0
		seen(item, false)
		scaleTo(item, 1)
		return
	end
	local at = item.at + Vector3.new(0, t * 3, 0)
	if chassis and (chassis.Position - item.at).Magnitude < 40 then -- ours, not a rival's
		at = at:Lerp(chassis.Position + Vector3.new(0, 4, 0), t * t)
	end
	scaleTo(item, t < 0.35 and 1 + t or math.max(1.35 * (1 - t) / 0.65, 0.1))
	item.turn += 0.5
	item.model:PivotTo(CFrame.new(at) * CFrame.Angles(0, item.turn, 0))
end

-- near: 0 to 1 as our rig bears down on it. It gets excited: quicker, bigger, rattling.
local function idle(item: Item, now: number, dt: number, near: number)
	item.turn = (item.turn + (item.cog and 2.4 or 0.9) * (1 + near * 3) * dt) % (2 * math.pi)
	local up = math.sin(now * 2.4 + item.phase) * 0.45
	local tilt = 0
	if not item.cog then
		-- now and then a crate hops, as if something inside wants out
		local beat = (now * 0.55 + item.phase) % 1
		if beat < 0.22 then
			up += math.sin(beat / 0.22 * math.pi) * 1.1
		elseif beat < 0.5 then
			tilt = math.sin((beat - 0.22) * 60) * 0.14 * (1 - (beat - 0.22) / 0.28)
		end
		tilt += math.sin(now * 26) * 0.1 * near
	end
	local scale = 1 + near * near * 0.2
	if item.growAt > 0 then
		local t = now - item.growAt
		if t > GROW then
			item.growAt = 0
		else
			scale = math.max(1 - math.exp(-7 * t) * math.cos(t * 15), 0.1)
		end
	end
	scaleTo(item, scale)
	item.model:PivotTo(CFrame.new(item.at + Vector3.new(0, up, 0)) * CFrame.Angles(0, item.turn, tilt))
end

local function show(item: Item, now: number)
	-- gone as soon as we touch it; the server's word (Taken) settles it
	local hidden = item.model:GetAttribute("Taken") == true or now < item.grabbedUntil
	if hidden == item.hidden then
		return
	end
	item.hidden = hidden
	local cam = workspace.CurrentCamera
	local watched = cam ~= nil and (cam.CFrame.Position - item.at).Magnitude < 250
	item.popAt, item.growAt = 0, 0
	if hidden and watched then
		item.popAt = now -- it swells and is snatched away; `move` hides it at the end
	else
		seen(item, not hidden)
		if watched then
			item.growAt = now
		end
	end
	if cam and (cam.CFrame.Position - item.at).Magnitude < 250 then
		burst(item.at, item.cog and K.BRASS or K.TEAL:Lerp(K.CREAM, 0.3), hidden and 14 or 6, hidden and not item.cog and 8 or 0)
	end
end

-- arches shake when a rig goes through, and the next one's lamps beat
type Arch = { model: Model, rest: CFrame, lamps: { BasePart }, hitAt: number, missed: boolean }
local arches: { [number]: Arch } = {}
local nextGate = 0
local LAMP = 2.1
local FEET, FEET_BACK = CFrame.new(0, -15, 0), CFrame.new(0, 15, 0)
local function moveArches(now: number, eye: Vector3)
	for index, arch in arches do
		if arch.hitAt > 0 then
			local t = now - arch.hitAt
			local sway = 0
			if t < 1.2 then
				sway = math.sin(t * 17) * math.exp(-3.6 * t) * 0.15
			else
				arch.hitAt = 0
			end
			local lean = arch.missed and CFrame.Angles(0, 0, sway * 0.5) or CFrame.Angles(sway, 0, 0)
			arch.model:PivotTo(arch.rest * FEET * lean * FEET_BACK)
		end
		if index == nextGate and (arch.rest.Position - eye).Magnitude < MOVE_WITHIN then
			local size = LAMP * (1.1 + math.sin(now * 7) * 0.2)
			for _, lamp in arch.lamps do
				lamp.Size = Vector3.new(size, size, size)
			end
		end
	end
end

-- the next gate to take burns brass; the rest wait in teal
local WAITING = Color3.fromRGB(96, 214, 196)
local function paintGate(index: number, color: Color3)
	local arch = arches[index]
	if arch then
		for _, lamp in arch.lamps do
			lamp.Color = color
			lamp.Size = Vector3.new(LAMP, LAMP, LAMP)
		end
	end
end
local function lightNext()
	local best: number? = nil
	for _, g in gates do
		if not judged[g.index] and (best == nil or g.index < best) then
			best = g.index
		end
	end
	nextGate = best or 0
	if best then
		paintGate(best, K.BRASS)
	end
end

local function added(inst: Instance)
	local kind = inst.Name:match("^(%a+)_")
	if inst:IsA("Model") and (kind == "Cog" or kind == "Crate") then
		local parts: { BasePart } = {}
		for _, p in inst:GetChildren() do
			if p:IsA("BasePart") then
				table.insert(parts, p)
			end
		end
		local at = inst:GetPivot().Position
		local item: Item = { model = inst, name = inst.Name, cog = kind == "Cog", at = at, parts = parts, hidden = false, grabbedUntil = 0, phase = (at.X + at.Z) * 0.05, turn = (at.X + at.Z) * 0.05, scale = 1, popAt = 0, growAt = 0 }
		items[inst] = item
		inst:GetAttributeChangedSignal("Taken"):Connect(function()
			if inst:GetAttribute("Taken") then
				item.grabbedUntil = 0 -- confirmed: from here only the server brings it back
			end
			show(item, os.clock())
		end)
	elseif kind == "GateArch" and inst:IsA("Model") then
		local lamps: { BasePart } = {}
		for _, p in inst:GetChildren() do
			if p.Name == "Lamp" and p:IsA("BasePart") then
				table.insert(lamps, p)
			end
		end
		local index = tonumber(inst.Name:match("%d+$"))
		if index then
			arches[index] = { model = inst, rest = inst:GetPivot(), lamps = lamps, hitAt = 0, missed = false }
		end
	elseif kind == "Gate" and inst:IsA("BasePart") then
		local index = inst:GetAttribute("GateIndex") :: number?
		if index then
			gates[inst] = { index = index, pos = inst.Position, half = (inst:GetAttribute("HalfWidth") :: number?) or 7 }
			lightNext()
		end
	end
end
props.ChildAdded:Connect(added)
props.ChildRemoved:Connect(function(inst)
	items[inst], gates[inst] = nil, nil
	for index, arch in arches do
		if arch.model == inst then
			arches[index] = nil
		end
	end
end)
for _, inst in props:GetChildren() do
	added(inst)
end

-- ============ race state ============
local cogRun, lastCog, gateRun = 0, 0, 0
Bus.on("challenge", function(def)
	mode = def.mode
end)
local function clear()
	table.clear(judged)
	cogRun, gateRun = 0, 0
	streakTag.Enabled = false
	for _, g in gates do
		paintGate(g.index, WAITING)
	end
	lightNext()
end
Bus.on("launch", function()
	racing = true
	clear()
end)
Bus.on("reset", function()
	racing = false
	clear()
end)

-- ============ every step ============
-- judged when the rig passes the gate's plane, going the way it is going
local function judge(chassis: BasePart)
	local velocity = chassis.AssemblyLinearVelocity
	if velocity.Magnitude <= 1 then
		return
	end
	local way = velocity.Unit
	for _, g in gates do
		if judged[g.index] then
			continue
		end
		local toGate = g.pos - chassis.Position
		local along = toGate:Dot(way)
		if along >= 0 or toGate.Magnitude >= 60 then
			continue
		end
		-- the gate is just behind us: a pass if we went through the opening
		judged[g.index] = true
		local aside = (Vector3.new(toGate.X, 0, toGate.Z) - way * along).Magnitude
		if toGate.Magnitude < g.half + 4 or aside <= g.half then
			gateRun += 1
			paintGate(g.index, K.GOOD)
			burst(g.pos + Vector3.new(0, 13, 0), K.GOOD, 26, 0)
			burst(chassis.Position, heatOf(gateRun), 12 + math.min(gateRun, 8), 0)
			showStreak(gateRun, "Gates", chassis)
			Bus.fire("gatePassed", g.index)
		else
			gateRun = 0
			paintGate(g.index, K.BAD)
			Bus.fire("gateMissed", g.index)
		end
		local arch = arches[g.index]
		if arch then
			arch.hitAt, arch.missed = os.clock(), gateRun == 0
		end
		lightNext()
	end
end

RunService.Heartbeat:Connect(function(dt)
	if next(items) == nil and next(gates) == nil then
		return
	end
	local now = os.clock()
	local cam = workspace.CurrentCamera
	local eye = cam and cam.CFrame.Position or Vector3.zero
	local kart = racing and workspace:FindFirstChild(player.Name .. "_Kart")
	local root = kart and kart:FindFirstChild("Chassis")
	local chassis = root and root:IsA("BasePart") and root or nil

	for _, item in items do
		if item.hidden then
			if item.popAt > 0 then
				pop(item, now, chassis)
			end
			if item.grabbedUntil > 0 and now >= item.grabbedUntil then
				item.grabbedUntil = 0
				show(item, now) -- the server never confirmed it
			end
			continue
		end
		if (item.at - eye).Magnitude > MOVE_WITHIN then
			continue
		end
		local gap = chassis and (chassis.Position - item.at).Magnitude or math.huge
		idle(item, now, dt, math.clamp(1 - gap / 80, 0, 1))

		-- feedback is instant here; the server confirms
		if chassis and gap < GRAB then
			item.grabbedUntil = now + 2
			show(item, now)
			collectRemote:FireServer(item.name)
			if item.cog then
				cogRun = now - lastCog < STREAK_GAP and cogRun + 1 or 1
				lastCog = now
				burst(chassis.Position + Vector3.yAxis * 2, heatOf(cogRun), 6 + math.min(cogRun, 14), 0)
				showStreak(cogRun, "Cogs", chassis)
				Bus.fire("cog")
			else
				Bus.fire("crate")
			end
		end
	end

	moveArches(now, eye)
	if mode == "GateRun" and chassis then
		judge(chassis)
	end
end)
