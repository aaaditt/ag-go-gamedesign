--!strict
-- The little junk rigs that run round the model marble run beside the yard (LobbyRun). They
-- live on this machine only and go by the server's clock, so everybody sees the same ones.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local YardRun = require(Shared:WaitForChild("YardRun"))

local CENTRE = Vector3.new(0, 1300, 700) -- LobbyGen.LOBBY_CF
local HOME = CFrame.new(CENTRE)
local NEAR = 330
local RIGS = 6
local RIDE = 0.45 -- over the road's middle line
local SWING = 4.5 -- studs up the pipe's walls

local path = YardRun.path(YardRun.shape())
local knots = path.knots

-- ============ the rigs ============
local rgb = Color3.fromRGB
local PAINTS = { rgb(242, 92, 66), rgb(38, 160, 150), rgb(222, 170, 72), rgb(255, 244, 220), rgb(196, 96, 150), rgb(110, 170, 82) }
local WOOD, IRON, BRASS, SKIN = rgb(150, 106, 68), rgb(52, 58, 74), rgb(222, 170, 72), rgb(232, 184, 140)
local M = Enum.Material

local folder = Instance.new("Folder")
folder.Name = "LittleRigs"
local parts: { BasePart } = {}
local offsets: { { CFrame } } = {} -- per rig, in the order of `parts`
local frames: { CFrame } = {}

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local function build(i: number)
	local paint = PAINTS[i]
	local mine: { CFrame } = {}
	offsets[i] = mine
	local function add(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		if shape then
			p.Shape = shape
		end
		p.Size, p.Color, p.Material = size, color, material
		p.Parent = folder
		table.insert(parts, p)
		table.insert(mine, cf)
	end
	local CYL, BALL = Enum.PartType.Cylinder, Enum.PartType.Ball
	-- a chassis, one of three bodies, four wheels and somebody driving; faces -Z
	add(Vector3.new(2.6, 0.5, 6), CFrame.new(0, 1.1, 0), WOOD, M.WoodPlanks)
	local kind = i % 3
	if kind == 0 then -- a barrel on its side
		add(Vector3.new(4.4, 2.6, 2.6), CFrame.new(0, 2.2, -0.6) * CFrame.Angles(0, math.rad(90), 0), paint, M.Wood, CYL)
	elseif kind == 1 then -- a crate with a snout
		add(Vector3.new(2.8, 1.6, 3), CFrame.new(0, 2.1, 0.8), paint, M.WoodPlanks)
		add(Vector3.new(1.8, 1.1, 2), CFrame.new(0, 1.9, -1.7), BRASS, M.Metal)
	else -- a tub
		add(Vector3.new(3, 1.9, 4.6), CFrame.new(0, 2.2, -0.2), paint, M.SmoothPlastic)
	end
	for _, z in { -2, 2.1 } do
		local size = z < 0 and 1.8 or 2.4
		for _, s in { -1, 1 } do
			add(Vector3.new(0.7, size, size), CFrame.new(s * 1.9, size / 2, z), IRON, M.Rubber, CYL)
		end
	end
	add(Vector3.one * 1.5, CFrame.new(0, 4, 0.4), SKIN, M.SmoothPlastic, BALL)
	add(Vector3.new(0.7, 1.7, 1.7), CFrame.new(0, 4.6, 0.4) * UPRIGHT, PAINTS[i % #PAINTS + 1], M.Fabric, CYL)
	add(Vector3.new(1.9, 0.7, 0.7), CFrame.new(0.9, 3.4, 2.4) * UPRIGHT, BRASS, M.Metal, CYL)
end
for i = 1, RIGS do
	build(i)
end

-- ============ where they are ============
local hints = table.create(RIGS, 1) -- the knot each rig passed last
local function whereabouts(i: number, t: number): CFrame
	local k = hints[i]
	if t < knots[k].at then
		k = 1
	end
	while k < #knots - 1 and knots[k + 1].at <= t do
		k += 1
	end
	hints[i] = k
	local a, b = knots[k], knots[k + 1]
	local span = b.at - a.at
	local f = span > 0 and (t - a.at) / span or 0
	local cf = a.cf:Lerp(b.cf, f)
	local curl = a.curl + (b.curl - a.curl) * f
	if curl > 0.001 then -- weave up the walls, more the further the pipe has closed
		local lean = math.sin(t * 2.4 + i) * SWING * curl * math.min(curl * 6.8, 1)
		cf *= CFrame.new(math.sin(lean) / curl, (1 - math.cos(lean)) / curl, 0) * CFrame.Angles(0, 0, lean)
	elseif t > path.fire and t < path.land then -- one somersault
		local turn = (t - path.fire) / (path.land - path.fire)
		cf *= CFrame.new(0, 2, 0) * CFrame.Angles(turn * turn * (3 - 2 * turn) * 2 * math.pi, 0, 0) * CFrame.new(0, -2, 0)
	end
	return HOME * cf * CFrame.new(0, RIDE, 0)
end

local function boom()
	for _, muzzle in CollectionService:GetTagged("YardMuzzle") do
		local smoke = muzzle:FindFirstChild("Steam")
		if smoke and smoke:IsA("ParticleEmitter") then
			smoke:Emit(16)
		end
		local def = Config.sounds.launch
		if def and def[1] ~= 0 then
			local s = muzzle:FindFirstChild("Boom") :: Sound?
			if not s then
				local made = Instance.new("Sound")
				made.Name = "Boom"
				made.SoundId = "rbxassetid://" .. tostring(def[1])
				made.Volume, made.PlaybackSpeed = 0.35, 0.7
				made.RollOffMinDistance, made.RollOffMaxDistance = 15, 110 -- the plaza stays quiet
				made.SoundGroup = SoundService:FindFirstChild("Effects") :: SoundGroup?
				made.Parent = muzzle
				s = made
			end
			(s :: Sound):Play()
		end
	end
end

local shown = false
local before = table.create(RIGS, 0)
RunService.PreRender:Connect(function()
	local cam = workspace.CurrentCamera
	-- no muzzle, no run: a yard designed by hand may not have one
	local near = cam ~= nil and (cam.CFrame.Position - CENTRE).Magnitude < NEAR and #CollectionService:GetTagged("YardMuzzle") > 0
	if near ~= shown then
		shown = near
		folder.Parent = near and workspace or nil
	end
	if not near then
		return
	end
	local now = workspace:GetServerTimeNow()
	local n = 0
	for i = 1, RIGS do
		local t = (now + path.lap * i / RIGS) % path.lap
		local cf = whereabouts(i, t)
		for _, offset in offsets[i] do
			n += 1
			frames[n] = cf * offset
		end
		if before[i] < path.fire and t >= path.fire and t - path.fire < 0.5 then
			boom()
		end
		before[i] = t
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end)
