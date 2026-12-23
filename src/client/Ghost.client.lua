--!strict
-- Race your own best run: records every drive, and plays the fastest one down this course
-- back as a see-through rig. GhostService keeps the drives; the format is explained there.
-- For looks only. "ghost" in Settings turns it off (the best drive is still kept).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local K = require(Shared:WaitForChild("UIKit"))
local KartModel = require(Shared:WaitForChild("KartModel"))
local Rivals = require(Shared:WaitForChild("Rivals"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local runRemote = remotes:WaitForChild("GhostRun") :: RemoteEvent
local getFn = remotes:WaitForChild("GetGhost") :: RemoteFunction

local SAMPLE = 12 -- bytes
local STEP = 1 / 8 -- seconds between samples
local MAX_SAMPLES = 300 * 8
local TINT = Color3.fromRGB(176, 226, 232)

type Drive = { t: number, data: buffer }
type Recording = { courseId: string, origin: Vector3, data: buffer, count: number, seconds: number }

local best: { [string]: Drive } = {}
local asked: { [string]: number } = {}
local inPlay = false
local startedAt = 0
local recording: Recording? = nil
local finished: Recording? = nil

local function chassisOf(): BasePart?
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	return chassis and chassis:IsA("BasePart") and chassis or nil
end

-- the start line of the course we are on: drives are stored relative to it
local function originOf(): Vector3?
	local track = Course.of(player)
	local pad = track and track:FindFirstChild("StartPad")
	local mark = pad and pad:FindFirstChild("KartSpawn")
	return mark and mark:IsA("Attachment") and mark.WorldPosition or nil
end

-- ============ recording ============
local scratch = buffer.create(MAX_SAMPLES * SAMPLE) -- reused; a finished drive is copied out
local lastCF, lastT = CFrame.identity, 0

local function put(run: Recording, cf: CFrame)
	local o = run.count * SAMPLE
	local p = (cf.Position - run.origin) * 8
	local rx, ry, rz = cf:ToOrientation()
	buffer.writei16(run.data, o, math.clamp(math.round(p.X), -32768, 32767))
	buffer.writei16(run.data, o + 2, math.clamp(math.round(p.Y), -32768, 32767))
	buffer.writei16(run.data, o + 4, math.clamp(math.round(p.Z), -32768, 32767))
	buffer.writei16(run.data, o + 6, math.round(rx * 10000))
	buffer.writei16(run.data, o + 8, math.round(ry * 10000))
	buffer.writei16(run.data, o + 10, math.round(rz * 10000))
	run.count += 1
end

local function record(run: Recording, now: number, cf: CFrame)
	while run.count * STEP <= now do -- a slow frame may owe several samples
		if run.count >= MAX_SAMPLES then
			recording = nil
			return
		end
		local due = run.count * STEP
		local share = now > lastT and math.clamp((due - lastT) / (now - lastT), 0, 1) or 1
		put(run, lastCF:Lerp(cf, share))
	end
	lastCF, lastT = cf, now
end

-- ============ the ghost ============
type Ghost = { model: Model, parts: { BasePart }, tag: BillboardGui, look: string, shown: number }
local ghost: Ghost? = nil
local playing: Drive? = nil
local playOrigin = Vector3.zero

local function hide()
	playing = nil
	if ghost then
		ghost.model.Parent = nil
	end
end

local function build(): Ghost
	local json, active = player:GetAttribute("CardsJson"), (player:GetAttribute("ActiveCard") :: number?) or 1
	local card = (K.json(json) :: any)[active] or {}
	local look = active .. tostring(json) -- the same rig as last time needs no rebuilding
	if ghost and ghost.look == look then
		return ghost
	end
	if ghost then
		ghost.model:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "GhostRig"
	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Vector3.new(6, 2, 9)
	chassis.Anchored = true
	chassis.CanCollide, chassis.CanQuery, chassis.CanTouch = false, false, false
	chassis.Parent = model
	model.PrimaryPart = chassis
	KartModel.Build(model, chassis, {
		loadout = card.loadout or {},
		paint = Rivals.paintColor(card.paint),
		driver = true,
		detail = false,
	}, false)

	local parts: { BasePart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = false
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			d.Color = d.Color:Lerp(TINT, 0.65)
			table.insert(parts, d)
		elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Light") then
			d.Enabled = false
		elseif d:IsA("Decal") then
			d.Transparency = 0.8
		end
	end
	local tag = K.new("BillboardGui", { Name = "Tag", Size = UDim2.fromOffset(150, 24), StudsOffsetWorldSpace = Vector3.new(0, 9.5, 0), MaxDistance = 220, Adornee = chassis }, model)
	K.text(tag, "", 16, { Name = "Words", Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextColor3 = TINT, TextStrokeTransparency = 0.6, TextXAlignment = Enum.TextXAlignment.Center })
	local made: Ghost = { model = model, parts = parts, tag = tag, look = look, shown = 0 }
	ghost = made
	return made
end

local function setShown(g: Ghost, hidden: number)
	if g.shown == hidden then
		return
	end
	g.shown = hidden
	for _, part in g.parts do
		part.LocalTransparencyModifier = hidden
	end
	g.tag.Enabled = hidden < 1
end

local function start()
	local drive = best[Course.idOf(player)]
	local origin = originOf()
	if not drive or not origin or K.json(player:GetAttribute("SettingsJson")).ghost == false then
		hide()
		return
	end
	local g = build()
	local words = g.tag:FindFirstChild("Words") :: TextLabel
	words.Text = ("Your best  %.2f"):format(drive.t)
	setShown(g, 1) -- it starts right where we do
	playing, playOrigin = drive, origin
	g.model:PivotTo(CFrame.new(origin))
	g.model.Parent = workspace
end

local function poseAt(data: buffer, i: number): CFrame
	local o = i * SAMPLE
	local at = Vector3.new(buffer.readi16(data, o), buffer.readi16(data, o + 2), buffer.readi16(data, o + 4)) / 8
	return CFrame.new(playOrigin + at)
		* CFrame.fromOrientation(buffer.readi16(data, o + 6) / 10000, buffer.readi16(data, o + 8) / 10000, buffer.readi16(data, o + 10) / 10000)
end

RunService.RenderStepped:Connect(function()
	local drive, g = playing, ghost
	if not drive or not g then
		return
	end
	local last = buffer.len(drive.data) // SAMPLE - 1
	local along = (os.clock() - startedAt) / STEP
	if along >= last then
		hide() -- home already
		return
	end
	local i = math.floor(along)
	local a, b = poseAt(drive.data, i), poseAt(drive.data, i + 1)
	local jumped = (a.Position - b.Position).Magnitude > 30 -- a rescue: don't slide across the valley
	local cf = jumped and a or a:Lerp(b, along - i)
	g.model:PivotTo(cf)

	-- never in the way: gone when close to the camera or on top of us, faint nearby
	local cam, mine = workspace.CurrentCamera, chassisOf()
	local toRig = mine and (mine.Position - cf.Position).Magnitude or 100
	local hidden = 0.6
	if cam and mine then
		local eye = cam.CFrame.Position
		local view = mine.Position - eye
		local t = math.clamp((cf.Position - eye):Dot(view) / math.max(view:Dot(view), 1), 0, 1)
		if (cf.Position - eye).Magnitude < 18 or (eye + view * t - cf.Position).Magnitude < 9 then
			hidden = 1
		elseif toRig < 24 then
			hidden = 0.82
		end
	end
	setShown(g, hidden)
end)

RunService.Heartbeat:Connect(function()
	local run = recording
	local chassis = run and chassisOf()
	if run and chassis then
		record(run, os.clock() - startedAt, chassis.CFrame)
	end
end)

-- ============ fetching ============
local function fetch()
	local id = Course.idOf(player)
	if not inPlay or best[id] or os.clock() - (asked[id] or -99) < 30 then
		return
	end
	asked[id] = os.clock()
	task.spawn(function()
		local ok, got = pcall(function()
			return getFn:InvokeServer(id)
		end)
		if ok and type(got) == "table" and typeof(got.data) == "buffer" and buffer.len(got.data) >= 2 * SAMPLE and not best[id] then
			best[id] = got
		end
	end)
end

Bus.on("playMode", function(on: boolean)
	inPlay = on
	if on then
		fetch()
	else
		recording = nil
		hide()
	end
end)
player:GetAttributeChangedSignal("CourseId"):Connect(function()
	hide()
	fetch()
end)

Bus.on("launch", function()
	startedAt = os.clock()
	recording = nil
	local origin, chassis = originOf(), chassisOf()
	if origin and chassis then
		lastCF, lastT = chassis.CFrame, 0
		recording = { courseId = Course.idOf(player), origin = origin, data = scratch, count = 0, seconds = 0 }
	end
	start()
end)

Bus.on("reset", function()
	recording = nil
	hide()
	fetch() -- the first try may have been too early, or the read failed
end)

Bus.on("finished", function(seconds: number)
	local run = recording
	recording = nil
	finished = nil
	if run and run.count >= 2 then
		local copy = buffer.create(run.count * SAMPLE)
		buffer.copy(copy, 0, run.data, 0, run.count * SAMPLE)
		run.data, run.seconds = copy, seconds
		finished = run
	end
end)

-- the server believed that finish and it beats the kept one
runRemote.OnClientEvent:Connect(function(courseId: string)
	local run = finished
	if run and run.courseId == courseId then
		finished = nil
		best[courseId] = { t = run.seconds, data = run.data }
		runRemote:FireServer(courseId, run.data)
	end
end)
