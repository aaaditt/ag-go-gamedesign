--!strict
-- Phase 1: spawns one kart per player, seats them, hands physics ownership
-- to their client, and handles respawn requests.

local HttpService = game:GetService("HttpService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Tuning = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tuning"))
local Rivals = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rivals"))
local DriverModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DriverModel"))
local MaskModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MaskModel"))
local RigKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RigKit"))
local KartParts = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("KartParts"))
local KartModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("KartModel"))
local Grid = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Grid"))
local Course = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Course"))
local Courses = require(script.Parent:WaitForChild("Courses"))
local RaceState = require(script.Parent:WaitForChild("RaceState"))

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage

local respawnRemote = Instance.new("RemoteEvent")
respawnRemote.Name = "RequestRespawn"
respawnRemote.Parent = remotes

local launchRemote = Instance.new("RemoteEvent")
launchRemote.Name = "RequestLaunch"
launchRemote.Parent = remotes

-- Rigs pass through each other: everyone drives their own on their own machine, so a
-- bump would look different to each of them. Rays cast in this group skip them too.
local RACERS = "Racers"
PhysicsService:RegisterCollisionGroup(RACERS)
PhysicsService:CollisionGroupSetCollidable(RACERS, RACERS, false)
local function makeRacer(model: Instance)
	local function set(part: Instance)
		if part:IsA("BasePart") then
			part.CollisionGroup = RACERS
		end
	end
	for _, d in model:GetDescendants() do
		set(d)
	end
	model.DescendantAdded:Connect(set)
end

-- the start line; a group race fills the grid
local function getSpawnCFrame(player: Player): CFrame
	local heat = RaceState.heatOf(player)
	local at = Courses.spawnCFrame(heat.courseId)
	if not heat.isGroup then
		return at
	end
	return at * CFrame.new(Grid.slot(heat.members[player] or 1))
end

local kartsByPlayer: { [Player]: Model } = {}

-- A rival's paint comes with their hat. It stays on in the yard, where people can see it.
local DRIVER_HEAD = 2.1 -- hats and masks are made for a driver with a head this wide
local HAT_SIZE = 1.2 -- a little large, to go over hair
-- an empty model to build one in, round the middle of a head
local function headPiece(name: string): (Model, Part)
	local model = Instance.new("Model")
	model.Name = name
	local middle = Instance.new("Part")
	middle.Name = "Middle"
	middle.Size = Vector3.one * 0.2
	middle.Transparency = 1
	middle.CanCollide, middle.CanQuery, middle.CanTouch = false, false, false
	middle.Anchored = true
	middle.CFrame = CFrame.new()
	middle.Parent = model
	model.PrimaryPart = middle
	return model, middle
end
local function putOn(piece: Model, character: Model, head: BasePart)
	for _, p in piece:GetDescendants() do
		if p:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = head, p
			weld.Parent = p
			p.Massless = true
			p.Anchored = false
		end
	end
	piece.Parent = character
end

local function wearHat(player: Player, character: Model)
	local old = character:FindFirstChild("TrophyHat")
	if old then
		old:Destroy()
	end
	local paint: string? = nil
	pcall(function()
		local cards = HttpService:JSONDecode(player:GetAttribute("CardsJson") :: string)
		paint = cards[(player:GetAttribute("ActiveCard") :: number?) or 1].paint
	end)
	local rival = paint and Rivals.byId[paint]
	local head = character:FindFirstChild("Head")
	if not (rival and rival.look.hat ~= "none" and head and head:IsA("BasePart")) then
		return
	end
	local hat, middle = headPiece("TrophyHat")
	DriverModel.hat(RigKit.new(hat, middle, false, rival.color, false, 0), rival.look)
	hat:ScaleTo(head.Size.Y * HAT_SIZE / DRIVER_HEAD)
	hat:PivotTo(head.CFrame)
	putOn(hat, character, head)
	hat:SetAttribute("Reach", DriverModel.reach(rival.look)) -- for the mask, which keeps clear of it
end

-- The mask a player has on: always, in the yard and in a race. Nothing at all while MaskId
-- is "" or not there yet.
local MASK_SIZE = 1.08 -- just clear of the skin
local MASK_FRONT = 1.05 -- where the face is on the head it was made for
local function wearMask(player: Player, character: Model)
	for _, old in character:GetChildren() do
		if old.Name == "Mask" and old:IsA("Model") then -- never an accessory that happens to be called that
			old:Destroy()
		end
	end
	local id = player:GetAttribute("MaskId")
	local head = character:FindFirstChild("Head")
	if type(id) ~= "string" or not MaskModel.exists(id) or not (head and head:IsA("BasePart")) then
		return
	end
	local size = head.Size
	-- An old block head is a wide part with a narrow mesh in it, so its height is the one to go
	-- by; a modern head is as wide as it says, within reason.
	local wide = head:IsA("MeshPart") and math.clamp(size.X, size.Y * 0.8, size.Y * 1.35) or size.Y
	local scale = wide * MASK_SIZE / DRIVER_HEAD
	local hat = character:FindFirstChild("TrophyHat")
	local reach = hat and hat:GetAttribute("Reach") :: number?
	if reach then
		reach = reach * head.Size.Y * HAT_SIZE / DRIVER_HEAD / scale -- the hat has a size of its own
	end
	local mask, middle = headPiece("Mask")
	local finish = player:GetAttribute("MaskFinish")
	MaskModel.build(RigKit.new(mask, middle, false, Color3.new(), false, 0), id, type(finish) == "string" and finish or nil, reach)
	mask:ScaleTo(scale)
	-- against the front of the face, however deep the head is
	local face = head:FindFirstChild("FaceFrontAttachment")
	local front = face and face:IsA("Attachment") and face.Position.Z or -size.Z / 2
	mask:PivotTo(head.CFrame * CFrame.new(0, size.Y * 0.05, front + MASK_FRONT * scale))
	putOn(mask, character, head)
end

-- several changes at once (a mask and its finish, a head arriving in pieces) dress them once
local dressing: { [Player]: boolean } = {}
local function dress(player: Player)
	if dressing[player] then
		return
	end
	dressing[player] = true
	task.delay(0.1, function()
		dressing[player] = nil
		local character = player.Character
		if player.Parent and character and character.Parent then
			wearMask(player, character)
		end
	end)
end

-- which parts at which levels: a rig built from anything else is out of date
local function fittedOf(player: Player): string
	local ok, words = pcall(function()
		local cards = HttpService:JSONDecode(player:GetAttribute("CardsJson") :: string)
		local levels = HttpService:JSONDecode(player:GetAttribute("OwnedJson") :: string)
		local loadout = KartParts.sanitize(cards[(player:GetAttribute("ActiveCard") :: number?) or 1].loadout)
		local bits = {}
		for i, slot in KartParts.SLOTS do
			bits[i] = loadout[slot] .. tostring(levels[loadout[slot]] or 1)
		end
		return table.concat(bits, " ")
	end)
	return ok and words or ""
end

local function buildKart(player: Player): Model
	local kart = Instance.new("Model")
	kart.Name = player.Name .. "_Kart"
	kart:SetAttribute("Fitted", fittedOf(player))

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Tuning.KartSize
	chassis.Color = Color3.fromRGB(200, 60, 50)
	chassis.Material = Enum.Material.SmoothPlastic
	chassis.CustomPhysicalProperties = PhysicalProperties.new(2, 0.4, 0.2, 1, 1)
	chassis.Parent = kart
	kart.PrimaryPart = chassis

	-- the look comes from the player's active rig card
	local card: any = nil
	pcall(function()
		local cards = HttpService:JSONDecode(player:GetAttribute("CardsJson") :: string)
		card = cards[(player:GetAttribute("ActiveCard") :: number?) or 1]
	end)
	local levels: any = nil
	pcall(function()
		levels = HttpService:JSONDecode(player:GetAttribute("OwnedJson") :: string)
	end)
	KartModel.Build(kart, chassis, {
		loadout = card and card.loadout or {},
		paint = Rivals.paintColor(card and card.paint),
		levels = levels, -- upgrades show as finer metal and more fittings
		topper = player:GetAttribute("TopperId") :: string?,
	}, true)

	-- a prize paint trails two ribbons of light
	local prize = Rivals.prizeById[card and card.paint or ""]
	for _, side in prize and { -1, 1 } or {} do
		local ends = {}
		for i, y in { 0.2, 1.1 } do
			local at = Instance.new("Attachment")
			at.Name = "Ribbon"
			at.Position = Vector3.new(side * (4.2 - i), y, 4.4) -- on a slant, so it shows from behind
			at.Parent = chassis
			ends[i] = at
		end
		local ribbon = Instance.new("Trail")
		ribbon.Name = "Ribbon"
		ribbon.Attachment0, ribbon.Attachment1 = ends[1], ends[2]
		ribbon.Color = ColorSequence.new((prize :: Rivals.PrizePaint).ribbon[1], (prize :: Rivals.PrizePaint).ribbon[2])
		ribbon.Transparency = NumberSequence.new(0.1, 1)
		ribbon.WidthScale = NumberSequence.new(1, 0.2)
		ribbon.LightEmission = 0.25
		ribbon.LightInfluence = 0
		ribbon.Lifetime = 0.55
		ribbon.MinLength = 0.5
		ribbon.Parent = chassis
	end

	local seat = Instance.new("Seat")
	seat.Size = Vector3.new(3, 1, 3)
	seat.Color = Color3.fromRGB(50, 50, 50)
	seat.Transparency = 1
	seat.CFrame = chassis.CFrame * CFrame.new(KartModel.seat(card and card.loadout or {}))
	seat.Parent = kart
	local seatWeld = Instance.new("WeldConstraint")
	seatWeld.Part0 = chassis
	seatWeld.Part1 = seat
	seatWeld.Parent = chassis

	-- Lock the rider in: Space is the launch key, NOT "jump out of the kart"
	-- until they get out: on foot they jump as before
	local giveBack: (() -> ())? = nil
	local function release()
		if giveBack then
			giveBack()
			giveBack = nil
		end
	end
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occupant = seat.Occupant
		release()
		if occupant then
			local power, usesPower = occupant.JumpPower, occupant.UseJumpPower
			giveBack = function()
				occupant.JumpPower, occupant.UseJumpPower = power, usesPower
				occupant:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
			end
			occupant.JumpPower = 0
			occupant.UseJumpPower = true
			occupant:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		end
	end)
	kart.Destroying:Connect(release)

	-- movers the client drives (forces start zeroed)
	local att = Instance.new("Attachment")
	att.Name = "RootAttachment"
	att.Parent = chassis

	local lv = Instance.new("LinearVelocity")
	lv.Name = "Mover"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = 0 -- client enables on launch
	lv.VectorVelocity = Vector3.zero
	lv.Parent = chassis

	local ao = Instance.new("AlignOrientation")
	ao.Name = "Aligner"
	ao.Attachment0 = att
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Responsiveness = 60
	ao.MaxTorque = 0 -- client enables on launch
	ao.Parent = chassis

	return kart
end

local function placeKart(player: Player, cf: CFrame, anchored: boolean)
	local kart = kartsByPlayer[player]
	if not kart or not kart.PrimaryPart then
		return
	end
	local chassis = kart.PrimaryPart :: Part
	chassis.AssemblyLinearVelocity = Vector3.zero
	chassis.AssemblyAngularVelocity = Vector3.zero
	kart:PivotTo(cf * CFrame.new(0, 3, 0))
	chassis.Anchored = anchored
end

-- Seat:Sit() is silently ignored while the humanoid is still leaving another seat
-- (every kart rebuild), which would launch an empty kart and drop the player into
-- the void. So put the rider next to the seat and ask until it has actually worked.
local function seatRider(player: Player, kart: Model, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 5)
	local seat = kart:FindFirstChildOfClass("Seat")
	if not (humanoid and humanoid:IsA("Humanoid") and seat) then
		return
	end
	for _ = 1, 30 do
		if kartsByPlayer[player] ~= kart or player.Character ~= character or humanoid.Health <= 0 then
			return -- replaced or gone: someone else is handling it
		end
		if seat.Occupant == humanoid then
			return
		end
		if humanoid.SeatPart and humanoid.SeatPart ~= seat then
			humanoid.Sit = false
		else
			character:PivotTo(seat.CFrame * CFrame.new(0, 3, 0))
			seat:Sit(humanoid)
		end
		task.wait(0.1)
	end
	warn(("[KartService] could not seat %s"):format(player.Name))
end

local spawnTurn: { [Player]: number } = {} -- goes up with every rig given or taken away

local function spawnKartFor(player: Player, character: Model)
	local turn = (spawnTurn[player] or 0) + 1
	spawnTurn[player] = turn
	Courses.ensure(RaceState.heatOf(player).courseId) -- a new course takes a moment
	if spawnTurn[player] ~= turn or player.Character ~= character then
		return -- they left, or asked again, meanwhile
	end
	RaceState.clear(player)
	local old = kartsByPlayer[player]
	if old then
		old:Destroy()
	end

	local kart = buildKart(player)
	kartsByPlayer[player] = kart
	makeRacer(kart)
	kart.Parent = workspace
	placeKart(player, getSpawnCFrame(player), true) -- anchored until launch

	task.wait(0.2) -- let physics settle before seating
	wearHat(player, character)
	wearMask(player, character) -- after the hat: it makes room for the brim
	seatRider(player, kart, character)
	-- NOTE: network ownership is granted at launch — SetNetworkOwner errors on anchored parts
end

-- Lobby-first flow (docs/14): karts spawn only when LobbyService says so.
local function despawnKart(player: Player)
	spawnTurn[player] = (spawnTurn[player] or 0) + 1
	RaceState.leave(player)
	local kart = kartsByPlayer[player]
	if kart then
		kart:Destroy()
		kartsByPlayer[player] = nil
	end
end

task.spawn(function()
	local spawnBus = ServerStorage:WaitForChild("SpawnKartBus", 60) :: BindableEvent?
	local despawnBus = ServerStorage:WaitForChild("DespawnKartBus", 60) :: BindableEvent?
	if spawnBus then
		spawnBus.Event:Connect(function(player: Player)
			local character = player.Character
			if character then
				spawnKartFor(player, character)
			end
		end)
	end
	if despawnBus then
		despawnBus.Event:Connect(despawnKart)
	end
end)

-- dying/resetting while in play mode drops the kart (player respawns in lobby)
Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		despawnKart(player)
		makeRacer(character)
		character.ChildAdded:Connect(function(child) -- the avatar's own head may replace the first one
			if child.Name == "Head" then
				dress(player)
			end
		end)
		dress(player)
	end)
	player.CharacterAppearanceLoaded:Connect(function()
		dress(player)
	end)
	-- an upgrade shows at once on a rig that waits at the line
	player:GetAttributeChangedSignal("OwnedJson"):Connect(function()
		local kart, character = kartsByPlayer[player], player.Character
		if kart and character and not RaceState.isRacing(player) and kart:GetAttribute("Fitted") ~= fittedOf(player) then
			spawnKartFor(player, character)
		end
	end)
	for _, attr in { "MaskId", "MaskFinish" } do -- written by DataService when the choice changes
		player:GetAttributeChangedSignal(attr):Connect(function()
			dress(player)
		end)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	spawnTurn[player] = nil
	local kart = kartsByPlayer[player]
	if kart then
		kart:Destroy()
		kartsByPlayer[player] = nil
	end
end)

-- Garage equips rebuild the kart (DataService fires after loadout changes)
task.spawn(function()
	local bus = ServerStorage:WaitForChild("RebuildKartBus", 30) :: BindableEvent?
	if not bus then
		return
	end
	bus.Event:Connect(function(player: Player)
		local character = player.Character
		if character and kartsByPlayer[player] then -- on foot in the lobby: nothing to rebuild
			spawnKartFor(player, character)
		end
	end)
end)

-- The rider's screen already thinks it launched; a fresh rig puts it back at the start.
local lastRefusal: { [Player]: number } = {}
local refusing: { [Player]: Model } = {} -- the rig it is about
local function refuseLaunch(player: Player, kart: Model, why: string?)
	if refusing[player] == kart then
		return -- the answer to this one is already on its way
	end
	-- never leave one unanswered: that screen would show a race on a rig that stands still
	local wait = 1 - (os.clock() - (lastRefusal[player] or 0))
	if wait > 0 then
		refusing[player] = kart
		task.wait(wait)
		if refusing[player] == kart then
			refusing[player] = nil
		end
		if not player.Parent or kartsByPlayer[player] ~= kart or RaceState.isRacing(player) then
			return -- a rig built meanwhile has put that screen back at the line already
		end
	end
	lastRefusal[player] = os.clock()
	local ui = remotes:FindFirstChild("LobbyUi") :: RemoteEvent?
	if ui and why then
		ui:FireClient(player, { action = "toast", text = why })
	end
	if player.Character then
		spawnKartFor(player, player.Character)
	end
end
Players.PlayerRemoving:Connect(function(player)
	lastRefusal[player], refusing[player] = nil, nil
end)

-- Launch: only the server may unanchor; then physics ownership goes to the rider.
-- `pressed` is the rig they launched: if it has been replaced since, their screen goes back to
-- the line when the new one arrives, and that one must still be standing there.
launchRemote.OnServerEvent:Connect(function(player, pressed)
	local kart = kartsByPlayer[player]
	if not kart or pressed ~= kart then
		return
	end
	local chassis = kart.PrimaryPart
	-- only a rig still held at the start line can launch: otherwise repeating the
	-- request mid-race would refill gadgets and restart the clock
	if not chassis or not chassis.Anchored or RaceState.isRacing(player) then
		return
	end
	local ok, why = RaceState.begin(player) -- everything else that happens at launch hangs off this
	if not ok then
		refuseLaunch(player, kart, why)
		return
	end
	chassis.Anchored = false
	for _, part in kart:GetDescendants() do
		if part:IsA("BasePart") and not part.Anchored then
			part:SetNetworkOwner(player)
		end
	end
end)

-- Respawn: client asks with the node index it last passed; server validates range.
respawnRemote.OnServerEvent:Connect(function(player, nodeIdx)
	if not kartsByPlayer[player] then
		return
	end
	local nodes = Courses.ensure(Course.idOf(player)).nodes
	local wanted = tonumber(nodeIdx) or 1
	if wanted ~= wanted or #nodes == 0 then -- NaN
		return
	end
	local idx = math.clamp(math.floor(wanted), 1, #nodes)
	-- asking for checkpoint 1 is a restart; being held back to it mid-run is not
	local restart = idx == 1 or RaceState.get(player) == nil
	if idx > RaceState.allowedNode(player) then
		if player:GetAttribute("IsAdmin") then
			RaceState.skipTo(player, idx)
			player:SetAttribute("RunTainted", true) -- no leaderboard time for this run
		else
			idx = RaceState.allowedNode(player)
		end
	end
	if restart then
		idx = 1
		RaceState.clear(player)
	end
	placeKart(player, restart and getSpawnCFrame(player) or nodes[idx], restart) -- node 1 = start pad, re-anchor for launch
	local character = player.Character
	local kart = kartsByPlayer[player]
	if character and kart then
		seatRider(player, kart, character)
	end
end)
