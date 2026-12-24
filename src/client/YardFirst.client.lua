--!strict
-- The yard before your first race: one clear thing to do. A glowing path runs from your feet
-- to the race gate, under an arrow and the words FIRST RACE. Every other sign, board and
-- doorway stays dim until you have finished a race; then they all light up for good.
-- All of it is on this player's machine only: regulars in the same yard see it as ever.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))
local Newcomer = require(Shared:WaitForChild("Newcomer"))

local player = Players.LocalPlayer
local lobby = workspace:WaitForChild("Lobby")

local GOLD, PALE = Color3.fromRGB(255, 206, 96), Color3.fromRGB(255, 244, 206)
local STEPS = 7 -- chevrons on the avenue
local EVERY = 1 / 15 -- seconds between two pictures of the running light
local SIDE_DOORS = { "GaragePortal", "MultiplayerPortal" }

local new, racing = false, false

-- ============ keeping the rest quiet ============
type Undo = () -> ()
local quiet: { [Instance]: Undo } = {}
local links: { RBXScriptConnection } = {}

-- the race gate's own sign is the one that stays lit
local function isRaceSign(at: Vector3): boolean
	local gate = lobby:FindFirstChild("PlayPortal")
	return gate ~= nil and gate:IsA("BasePart") and (gate.Position - at).Magnitude < 32
end

local function hush(inst: Instance)
	if quiet[inst] then
		return
	end
	if inst:IsA("SurfaceGui") then
		local on = inst.Parent
		if inst.Enabled and on and on:IsA("BasePart") and not isRaceSign(on.Position) then
			local was = inst.Brightness -- dimmed, still readable: an empty board looks broken
			inst.Brightness = was * 0.4
			quiet[inst] = function()
				inst.Brightness = was
			end
		end
	elseif inst:IsA("ParticleEmitter") then
		local door = inst:FindFirstAncestorWhichIsA("BasePart")
		if inst.Enabled and door and table.find(SIDE_DOORS, door.Name) then
			inst.Enabled = false
			quiet[inst] = function()
				inst.Enabled = true
			end
		end
	elseif inst:IsA("ProximityPrompt") and inst.Enabled then
		inst.Enabled = false
		quiet[inst] = function()
			inst.Enabled = true
		end
	elseif inst:IsA("BasePart") and table.find(SIDE_DOORS, inst.Name) then
		local was = inst.Transparency -- (Lod sets LocalTransparencyModifier for its own ends)
		inst.Transparency = 0.9
		quiet[inst] = function()
			inst.Transparency = was
		end
	end
end

local function hushAll()
	-- Lod takes signs out of the yard and puts them back, and late ones may still arrive
	table.insert(links, lobby.DescendantAdded:Connect(hush))
	for _, inst in lobby:GetDescendants() do
		hush(inst)
	end
end

local function wakeAll()
	for _, link in links do
		link:Disconnect()
	end
	table.clear(links)
	for _, undo in quiet do
		undo()
	end
	table.clear(quiet)
end

-- ============ the way to the gate ============
local guide: Folder? = nil
local chevrons: { { BasePart } } = {}
local arrow: BillboardGui? = nil
local beam: Beam? = nil

local function strip(parent: Instance, size: Vector3, cf: CFrame): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = GOLD
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

local function holdBeam()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not beam or not root then
		return
	end
	local foot = root:FindFirstChild("FirstRaceFoot") :: Attachment?
	if not foot then
		local made = Instance.new("Attachment")
		made.Name = "FirstRaceFoot"
		made.Position = Vector3.new(0, -2.4, 0)
		made.Parent = root
		foot = made
	end
	beam.Attachment0 = foot
end

local function build(gate: BasePart, spawnAt: BasePart)
	local folder = Instance.new("Folder")
	folder.Name = "FirstRaceGuide"
	guide = folder
	local from = Vector3.new(spawnAt.Position.X, spawnAt.Position.Y + 0.35, spawnAt.Position.Z)
	local to = Vector3.new(gate.Position.X, from.Y, gate.Position.Z)
	local way = CFrame.lookAt(from, to)
	local length = (to - from).Magnitude
	table.clear(chevrons)
	for i = 1, STEPS do
		local at = way * CFrame.new(0, 0, -length * (i + 0.4) / (STEPS + 1))
		local pair: { BasePart } = {}
		for _, side in { -1, 1 } do
			table.insert(pair, strip(folder, Vector3.new(7, 0.12, 1.8), at * CFrame.new(side * 2.5, 0, 0) * CFrame.Angles(0, math.rad(-side * 40), 0)))
		end
		chevrons[i] = pair
	end

	-- from wherever you have wandered to
	local target = strip(folder, Vector3.one, CFrame.new(to))
	target.Transparency = 1
	local far = Instance.new("Attachment")
	far.Parent = target
	local line = Instance.new("Beam")
	line.Attachment1 = far
	line.FaceCamera = true
	line.Width0, line.Width1 = 0.5, 2
	line.LightEmission, line.LightInfluence = 1, 0
	line.Color = ColorSequence.new(GOLD)
	line.Transparency = NumberSequence.new(0.75, 0.25)
	line.Segments = 1
	line.Parent = folder
	beam = line

	local bill = Instance.new("BillboardGui")
	bill.Name = "FirstRaceSign"
	bill.Size = UDim2.fromOffset(300, 128)
	bill.StudsOffsetWorldSpace = Vector3.new(0, 11, 0)
	bill.AlwaysOnTop = true
	bill.LightInfluence = 0
	bill.MaxDistance = 260
	bill.Adornee = target
	bill.ResetOnSpawn = false
	local words = K.text(bill, "FIRST RACE", 46, { Size = UDim2.new(1, 0, 0, 58), FontFace = K.DISPLAY, TextColor3 = PALE, TextXAlignment = Enum.TextXAlignment.Center })
	K.new("UIStroke", { Color = K.INK, Thickness = 4 }, words)
	-- a fat arrow head pointing down at the gate
	local head = K.frame(bill, UDim2.fromOffset(90, 46), UDim2.new(0.5, -45, 0, 64))
	for _, side in { -1, 1 } do
		local leg = K.frame(head, UDim2.fromOffset(52, 17), UDim2.new(0.5, side * 16, 0.5, 0), GOLD, 6)
		leg.AnchorPoint = Vector2.new(0.5, 0.5)
		leg.Rotation = -side * 45
		K.new("UIStroke", { Color = K.INK, Thickness = 3 }, leg)
	end
	bill.Parent = folder
	arrow = bill
	folder.Parent = workspace
	holdBeam()
end

local since = 0
local turning: RBXScriptConnection? = nil
local function turn(dt: number)
	since += dt
	if since < EVERY then
		return
	end
	since = 0
	local now = os.clock()
	local lit = now * 7 % (STEPS + 2)
	for i, pair in chevrons do
		local near = math.clamp(1 - math.abs(lit - i) / 1.6, 0, 1)
		for _, p in pair do
			p.Transparency = 0.55 - 0.55 * near
			p.Color = GOLD:Lerp(PALE, near)
		end
	end
	if arrow then
		arrow.StudsOffsetWorldSpace = Vector3.new(0, 11 + math.sin(now * 3.4) * 1.1, 0)
	end
end

local function refresh()
	-- not over the title's flight, nor on a course
	local wanted = new and not racing and not player:GetAttribute("Arriving")
	if wanted and not guide then
		local gate, spawnAt = lobby:WaitForChild("PlayPortal", 20), lobby:WaitForChild("SpawnPlatform", 20)
		-- a hand-made yard may lack them; and it may have changed while we waited
		if guide or not new or not (gate and gate:IsA("BasePart") and spawnAt and spawnAt:IsA("BasePart")) then
			return
		end
		build(gate, spawnAt)
		wanted = new and not racing and not player:GetAttribute("Arriving")
	end
	if guide then
		guide.Parent = wanted and workspace or nil
	end
	if wanted and not turning then
		turning = RunService.Heartbeat:Connect(turn)
	elseif not wanted and turning then
		turning:Disconnect()
		turning = nil
	end
end

local function clear()
	if guide then
		guide:Destroy()
	end
	guide, arrow, beam = nil, nil, nil
	table.clear(chevrons)
end

Newcomer.watch(player, function(now)
	new = now
	if now then
		hushAll()
	else
		wakeAll()
	end
	refresh()
	if not now then
		clear()
	end
end)
Bus.on("playMode", function(on: boolean)
	racing = on
	refresh()
end)
player:GetAttributeChangedSignal("Arriving"):Connect(refresh)
player.CharacterAdded:Connect(function(character)
	character:WaitForChild("HumanoidRootPart", 10)
	holdBeam()
end)
