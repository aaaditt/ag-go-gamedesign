--!strict
-- After a race of three or more: the camera swings past the prize wheel to a stage beyond
-- the finish, where the first three drop onto their blocks. It plays behind the results
-- cards, in the gap between them, and nothing waits for it. All of it exists only on this
-- machine and only until the next start.
--
-- While it has the camera, the player's CameraHeld attribute is true and CameraRig rests.
-- Fires `podiumDrop`(place), `podiumWinner` and `confetti` for the sound and the crowd.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local K = require(Shared:WaitForChild("UIKit"))
local KartModel = require(Shared:WaitForChild("KartModel"))
local Quality = require(Shared:WaitForChild("Quality"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local VictoryPoses = require(Shared:WaitForChild("VictoryPoses"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local M = Enum.Material
local BRASS, WOOD, CREAM = K.BRASS, Color3.fromRGB(150, 108, 68), K.CREAM

local BREATH = 0.9 -- seconds with your own rig first
local FLY = 1.3
local DROP_TIME, FALL = 0.7, 26
-- left to right as the camera sees them: second, first, third
type Block = { x: number, height: number, color: Color3, turn: number, drop: number, mood: string }
local BLOCKS: { Block } = {
	{ x = 0, height = 7.5, color = Color3.fromRGB(214, 150, 42), turn = 0.3, drop = 1.65, mood = "cheer" },
	{ x = -12.4, height = 5.2, color = Color3.fromRGB(176, 188, 204), turn = 0.55, drop = 1.25, mood = "calm" },
	{ x = 12.4, height = 3.6, color = Color3.fromRGB(198, 124, 78), turn = -0.45, drop = 0.85, mood = "cheer" },
}
local WINNER_AT = 2.1 -- when the winner has landed

type Scene = { folder: Folder, stage: CFrame, rigs: { Model }, trophy: Model, lights: { Attachment } }

local token = 0 -- changes whenever a podium must not go on
local scene: Scene? = nil
local running: RBXScriptConnection? = nil
local finishedAt = 0
local playing = false

local function stop(linger: boolean?)
	token += 1
	if running then
		running:Disconnect()
		running = nil
		if not player:GetAttribute("Covered") then -- the shutters are holding it now
			player:SetAttribute("CameraHeld", nil)
		end
	end
	if scene then
		local folder = scene.folder
		scene = nil
		if linger then
			task.delay(0.8, folder.Destroy, folder)
		else
			folder:Destroy()
		end
	end
end
local function leave() -- off to somewhere else: it stays up until the shutters are shut
	stop(true)
end

-- ============ who is who ============
-- rivals outside the League have only a name and a colour, sent when the grid is laid out
local colors: { [string]: Color3 } = {};
(remotes:WaitForChild("BotGrid") :: RemoteEvent).OnClientEvent:Connect(function(_id: any, _course: any, looks: any)
	if type(looks) == "table" then
		for _, look in looks do
			colors[look.name] = look.color
		end
	end
end)

-- The player themselves, stood beside their rig. `cheerFor` starts them once they are in the
-- world, which an animation needs.
local HERO = 1.25
local CHEER = { [Enum.HumanoidRigType.R15] = "rbxassetid://507770677", [Enum.HumanoidRigType.R6] = "rbxassetid://129423030" }
local function addHero(model: Model, who: Player)
	local character = who.Character
	if not character then
		return
	end
	character.Archivable = true
	local hero = character:Clone()
	local root = hero:FindFirstChild("HumanoidRootPart")
	local human = hero:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and human) then
		hero:Destroy()
		return
	end
	hero.Name = "Hero"
	for _, d in hero:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("Tool") or d:IsA("ForceField") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			d.Anchored = d == root
			if d ~= root then
				d.LocalTransparencyModifier = 0
			end
		end
	end
	human.Sit = false
	human.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hero:ScaleTo(HERO)
	local feet = human.RigType == Enum.HumanoidRigType.R6 and 3 * HERO or human.HipHeight + root.Size.Y / 2
	hero:PivotTo(CFrame.new(4.4, feet - 3.5, -3.4))
	hero.Parent = model
end
local function cheerFor(rig: Model)
	local hero = rig:FindFirstChild("Hero")
	local human = hero and hero:FindFirstChildOfClass("Humanoid")
	local animator = human and human:FindFirstChildOfClass("Animator")
	if not (human and animator) then
		return
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		track:Stop(0)
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = CHEER[human.RigType]
	local track = animator:LoadAnimation(anim)
	track.Looped = true
	track.Priority = Enum.AnimationPriority.Action
	track:Play()
end

-- A pose that came with their paint. The copy kept the hand goals AvatarActs gave the avatar
-- in its seat, so moving those moves its arms.
local function poseHero(rig: Model, t: number)
	local id = rig:GetAttribute("Pose")
	local pose = type(id) == "string" and VictoryPoses[id]
	local hero = rig:FindFirstChild("Hero")
	local root = hero and hero:FindFirstChild("HumanoidRootPart")
	if not (pose and root) then
		return
	end
	local wave = math.sin(t * pose.beat) * pose.sway
	for name, at in { LeftHandGoal = pose.left, RightHandGoal = pose.right } do
		local goal = root:FindFirstChild(name)
		if goal and goal:IsA("Attachment") then
			goal.Position = Vector3.new(at.X + wave * 0.6, at.Y + wave * 0.35, -at.Z) * HERO
		end
	end
end

local function rigOf(name: string, detail: boolean, mine: boolean): Model
	local model = Instance.new("Model")
	model.Name = "PodiumRig"
	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Vector3.new(6, 2, 9)
	chassis.Anchored = true
	chassis.CanCollide, chassis.CanQuery, chassis.CanTouch = false, false, false
	chassis.Parent = model
	model.PrimaryPart = chassis

	local rival = Rivals.byName[name]
	local who: Player? = mine and player or nil
	if not who and not rival and not colors[name] then
		for _, p in Players:GetPlayers() do
			if p.DisplayName == name then
				who = p
			end
		end
	end
	if who then
		local card = (K.json(who:GetAttribute("CardsJson")) :: any)[(who:GetAttribute("ActiveCard") :: number?) or 1] or {}
		KartModel.Build(model, chassis, {
			loadout = card.loadout or {},
			paint = Rivals.paintColor(card.paint),
			levels = K.json(who:GetAttribute("OwnedJson")) :: any,
			driver = who.Character == nil,
			detail = detail,
			mask = who:GetAttribute("MaskId") :: string?, -- an avatar brings its own along
			finish = who:GetAttribute("MaskFinish") :: string?,
			topper = who:GetAttribute("TopperId") :: string?,
		}, false)
		local prize = Rivals.prizeOf(who)
		model:SetAttribute("Pose", prize and prize.pose or nil)
		addHero(model, who)
	else
		local paint = colors[name] or (rival and rival.color) or K.CORAL
		KartModel.Build(model, chassis, { loadout = rival and rival.rig or {}, paint = paint, driver = true, who = name, detail = detail }, false)
	end
	return model
end

-- ============ the stage ============
local function piece(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = "Podium"
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = size.Magnitude > 14
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- cylinders lie along X
local FACING = CFrame.Angles(0, math.rad(90), 0)

local function label(on: BasePart, place: number, name: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0
	gui.Parent = on
	-- on a dark plate: the winner's step shines in the lamp and would swallow its name
	local tall = on.Size.Y * 24
	local metal = BLOCKS[place].color
	local color = place == 1 and BRASS or metal:Lerp(Color3.new(1, 1, 1), 0.3)
	local stacked = tall > 120 -- a low step has room for one line only
	local plate = K.frame(gui, UDim2.new(1, -20, 0, stacked and 100 or 44), UDim2.new(0, 10, 1, stacked and -108 or -50), K.INK, 10)
	K.shade(plate, Color3.new(1, 1, 1), Color3.fromRGB(176, 182, 206))
	K.light(plate, metal, 0.45, nil, nil, 10)
	K.rim(plate, color, 4)
	if stacked then
		K.rivet(plate, UDim2.fromOffset(16, 16))
		K.rivet(plate, UDim2.new(1, -16, 0, 16))
	end
	if stacked then
		K.text(plate, tostring(place), 60, { Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, 0, 0, 60), FontFace = K.DISPLAY, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Center })
		K.text(plate, name, 30, { Position = UDim2.new(0, 6, 1, -38), Size = UDim2.new(1, -12, 0, 34), FontFace = K.DISPLAY, TextColor3 = CREAM, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Center })
	else
		K.text(plate, tostring(place) .. "   " .. name, 30, { Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -12, 1, 0), FontFace = K.DISPLAY, TextColor3 = color, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Center })
	end
end

local function makeTrophy(parent: Instance): Model
	local cup = Instance.new("Model")
	cup.Name = "Trophy"
	local gold = Color3.fromRGB(250, 196, 84)
	local bowl = piece(cup, Vector3.new(4.4, 5, 4.4), CFrame.new(0, 3.4, 0), gold, M.Metal)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = bowl
	piece(cup, Vector3.new(0.6, 4.6, 4.6), CFrame.new(0, 5, 0) * UPRIGHT, gold, M.Metal, Enum.PartType.Cylinder)
	piece(cup, Vector3.new(2, 1, 1), CFrame.new(0, 0.6, 0) * UPRIGHT, gold, M.Metal, Enum.PartType.Cylinder)
	piece(cup, Vector3.new(0.9, 3.2, 3.2), CFrame.new(0, -0.5, 0) * UPRIGHT, WOOD, M.Wood, Enum.PartType.Cylinder)
	for _, side in { -1, 1 } do
		piece(cup, Vector3.new(0.5, 2.6, 2.6), CFrame.new(side * 2.4, 3.9, 0) * FACING, BRASS, M.Metal, Enum.PartType.Cylinder)
	end
	cup.PrimaryPart = bowl
	bowl.PivotOffset = CFrame.new(0, -3.4, 0)
	local glint = K.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 232, 170)),
		Size = NumberSequence.new(0.9, 0),
		Lifetime = NumberRange.new(0.5, 1),
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(180, 180),
		LightEmission = 1,
		Rate = 9,
	}, bowl)
	glint.Name = "Glint"
	cup.Parent = parent
	return cup
end

local function seats(on: BasePart, at: CFrame, count: number, wide: number, world: string)
	local row = Instance.new("Attachment")
	row.Name = "CrowdRow"
	row:SetAttribute("Seats", count)
	row:SetAttribute("Wide", wide)
	row:SetAttribute("World", world)
	row:SetAttribute("Where", "podium")
	row:SetAttribute("Cheer", 0.3)
	row.Parent = on
	row.WorldCFrame = at
	CollectionService:AddTag(row, "CrowdRow")
end

-- `stage` is the middle of the deck's top, looking away from the finish: the camera and the
-- winners' faces are on its +Z side
local function build(stage: CFrame, def: Tracks.TrackDef, order: { string }, place: number, mine: number): Scene?
	local fancy = Quality.fancy()
	local theme = def.theme
	local folder = Instance.new("Folder")
	folder.Name = "PodiumStage"

	local deck = piece(folder, Vector3.new(88, 2, 46), stage * CFrame.new(0, -1, -5), WOOD, M.WoodPlanks)
	piece(folder, Vector3.new(89, 3, 1), stage * CFrame.new(0, -1.4, 18.2), theme.railColor, M.Fabric)
	piece(folder, Vector3.new(120, 12, 12), stage * CFrame.new(0, -62, -5) * UPRIGHT, WOOD, M.Wood, Enum.PartType.Cylinder)
	for _, x in { -1, 1 } do
		piece(folder, Vector3.new(60, 2.4, 2.4), stage * CFrame.new(x * 22, -20, -5) * CFrame.Angles(0, 0, x * math.rad(38)), WOOD, M.Wood)
	end
	-- a great brass wheel behind the winner, so the eye goes there
	local wheel = stage * CFrame.new(0, 17, -10)
	for i = 0, 3 do
		piece(folder, Vector3.new(35, 4.4, 1.2), wheel * CFrame.new(0, 0, -0.3) * CFrame.Angles(0, 0, i * math.pi / 4), BRASS, M.Metal)
	end
	piece(folder, Vector3.new(1.4, 30, 30), wheel * FACING, BRASS, M.Metal, Enum.PartType.Cylinder)
	piece(folder, Vector3.new(1.7, 25, 25), wheel * FACING, K.TEAL, M.WoodPlanks, Enum.PartType.Cylinder)

	for i, spot in BLOCKS do
		local block = piece(folder, Vector3.new(12, spot.height, 13), stage * CFrame.new(spot.x, spot.height / 2, 0), spot.color, M.SmoothPlastic)
		piece(folder, Vector3.new(12.6, 0.7, 13.6), stage * CFrame.new(spot.x, spot.height - 0.35, 0), CREAM, M.WoodPlanks)
		label(block, i, order[i])
	end

	-- the crowd, in steps to either side
	for _, side in { -1, 1 } do
		for step = 0, fancy and 2 or 0 do
			local tall = 2.4 + step * 2.6
			local tier = stage * CFrame.new(side * 31, 0, -8) * CFrame.Angles(0, side * math.rad(-24), 0) * CFrame.new(0, 0, -step * 4.6)
			piece(folder, Vector3.new(25, tall, 4.6), tier * CFrame.new(0, tall / 2, 0), step % 2 == 0 and theme.railColor or CREAM, M.WoodPlanks)
			seats(deck, tier * CFrame.new(0, tall, 0) * CFrame.Angles(0, math.pi, 0), 8, 22, theme.propStyle)
		end
		local mouth = K.new("Attachment", { Name = "ConfettiCannon" }, deck) :: Attachment
		mouth.WorldCFrame = stage * CFrame.new(side * 20, 2, 9) * CFrame.Angles(0, 0, side * math.rad(20))
		CollectionService:AddTag(mouth, "ConfettiCannon")
	end

	-- light: one lamp on all three, and beams you can see
	local lamp = piece(folder, Vector3.one, CFrame.lookAt(stage * Vector3.new(0, 30, 34), stage * Vector3.new(0, 8, 0)), CREAM, M.SmoothPlastic)
	lamp.Transparency = 1
	K.new("SpotLight", { Face = Enum.NormalId.Front, Range = 60, Angle = 62, Brightness = 1.7, Color = Color3.fromRGB(255, 236, 200), Shadows = false }, lamp)
	local lights: { Attachment } = {}
	for i, x in { 0, -30, 30 } do
		local from = K.new("Attachment", { Name = "BeamTop" }, deck) :: Attachment
		from.WorldPosition = stage * Vector3.new(x, i == 1 and 46 or 0, i == 1 and 2 or -16)
		local to = K.new("Attachment", { Name = "BeamEnd" }, deck) :: Attachment
		to.WorldPosition = i == 1 and stage * Vector3.new(0, BLOCKS[1].height, 0) or stage * Vector3.new(x * 0.4, 60, -30)
		K.new("Beam", {
			Attachment0 = from,
			Attachment1 = to,
			Width0 = 2,
			Width1 = 15,
			FaceCamera = true,
			LightEmission = 1,
			LightInfluence = 0,
			Color = ColorSequence.new(Color3.fromRGB(255, 232, 180)),
			Transparency = NumberSequence.new(i == 1 and 0.86 or 0.8, i == 1 and 0.96 or 1),
		}, deck)
		if i > 1 then
			table.insert(lights, to)
		end
	end
	local trophy = makeTrophy(folder)
	trophy:PivotTo(stage * CFrame.new(0, 80, 0)) -- waits out of the picture

	-- a rig a frame: together they are the costly part
	local rigs: { Model } = {}
	for i = 1, 3 do
		task.wait()
		if token ~= mine then
			folder:Destroy()
			return nil
		end
		local rig = rigOf(order[i], fancy, i == place)
		rig:SetAttribute("Mood", i == place and "cheer" or BLOCKS[i].mood)
		rigs[i] = rig
	end
	folder.Parent = workspace
	return { folder = folder, stage = stage, rigs = rigs, trophy = trophy, lights = lights }
end

-- ============ the show ============
local function show(s: Scene)
	local camera = workspace.CurrentCamera
	local stage = s.stage
	local start = camera.CFrame
	local startView = camera.FieldOfView
	local toStart = stage:PointToObjectSpace(start.Position)
	-- round the side of the prize wheel, whichever side is nearer
	local bend = stage * Vector3.new(toStart.X >= 0 and 46 or -46, math.max(toStart.Y, 8) + 12, 66)
	local began = os.clock()
	local dropped: { boolean } = {}
	local won, salute = false, false

	local function frame()
		local t = os.clock() - began
		local kart = workspace:FindFirstChild(player.Name .. "_Kart")
		if not kart or not s.folder.Parent then
			stop()
			return
		end

		-- the camera: over in one sweep, then never quite still
		local drift = math.max(t - FLY, 0)
		local near = math.min(drift / 9, 1)
		local eye = stage * Vector3.new(math.sin(drift * 0.16) * 7, 15 + math.sin(drift * 0.21) * 1.5, 42 - 4 * near * (2 - near))
		-- turned a little right, which puts the winners in the gap left of the results card
		local shot = CFrame.lookAt(eye, stage * Vector3.new(0, 11, 0)) * CFrame.Angles(0, math.rad(-15), 0)
		if t < FLY then
			local a = TweenService:GetValue(t / FLY, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			local along = start.Position:Lerp(bend, a):Lerp(bend:Lerp(shot.Position, a), a)
			shot = CFrame.new(along) * start.Rotation:Lerp(shot.Rotation, a)
		end
		if not player:GetAttribute("CameraHeld") then
			player:SetAttribute("CameraHeld", true) -- a trip that came to nothing let go of it
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = shot
		camera.FieldOfView = startView + (68 - startView) * math.min(t / FLY, 1)

		for i, spot in BLOCKS do
			local since = t - spot.drop
			if since < 0 or dropped[i] then
				continue
			end
			local rig = s.rigs[i]
			local fall = math.min(since / DROP_TIME, 1)
			local up = FALL * (1 - TweenService:GetValue(fall, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out))
			rig:PivotTo(stage * CFrame.new(spot.x, spot.height + 3.5 + up, 0) * CFrame.Angles(0, math.pi + spot.turn, 0))
			if not rig.Parent then
				rig.Parent = s.folder
				cheerFor(rig)
				task.delay(DROP_TIME * 0.36, function() -- the first touch of the bounce
					if scene == s then
						Bus.fire("podiumDrop", i)
					end
				end)
			end
			dropped[i] = fall >= 1
		end
		for _, rig in s.rigs do
			poseHero(rig, t)
		end

		if t >= WINNER_AT then
			if not won then
				won = true
				Bus.fire("podiumWinner")
				Bus.fire("confetti")
			elseif not salute and t > WINNER_AT + 1.1 then
				salute = true
				Bus.fire("confetti")
			end
			local a = TweenService:GetValue(math.min((t - WINNER_AT) / 1.1, 1), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			s.trophy:PivotTo(stage * CFrame.new(0, 48 - 25 * a + math.sin(t * 1.6) * 0.5, 1) * CFrame.Angles(0, t * 1.3, 0))
		end
		for i, light in s.lights do
			local side = i == 1 and -1 or 1
			light.WorldPosition = stage * Vector3.new(side * 14 + math.sin(t * 0.7 + i * 2) * 20, 60, -30)
		end
	end

	player:SetAttribute("CameraHeld", true)
	running = RunService.RenderStepped:Connect(function()
		local ok, why = pcall(frame)
		if not ok then -- whatever went wrong, the camera goes back
			warn("[Podium] " .. tostring(why))
			stop()
		end
	end)
end

-- Is there room beyond the finish? A course that comes back past its own end goes without.
local function stageFor(track: Instance): CFrame?
	local pad = track:FindFirstChild("FinishPad")
	local line = RaceLine.fromTrack(track)
	if not (pad and pad:IsA("BasePart") and line) then
		return nil
	end
	local stage = pad.CFrame * CFrame.new(0, 2, -92)
	for i, sample in line.samples do
		if line.cumDist[i] < line.total - 140 then
			local to = sample - stage.Position
			if math.abs(to.Y) < 70 and to.X * to.X + to.Z * to.Z < 80 * 80 then
				return nil
			end
		end
	end
	return stage
end

local function begin(order: { string }, place: number)
	stop()
	local mine = token
	local track = Course.of(player)
	local def = Tracks.byId[Course.idOf(player)]
	local stage = track and stageFor(track)
	if not (stage and def) then
		return
	end
	local made = build(stage, def, order, place, mine)
	if not made then
		return
	end
	scene = made
	task.wait(math.max(BREATH - (os.clock() - finishedAt), 0))
	if token == mine and playing then
		show(made)
	elseif token == mine then
		stop()
	end
end

Bus.on("finished", function()
	finishedAt = os.clock()
end);
(remotes:WaitForChild("RewardFx") :: RemoteEvent).OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" or not data.finish or type(data.order) ~= "table" or #data.order < 3 then
		return
	end
	-- already off again, or this belongs to an older race
	if not playing or finishedAt == 0 or os.clock() - finishedAt > 8 then
		return
	end
	local ok, why = pcall(begin, data.order, tonumber(data.place) or 0)
	if not ok then
		warn("[Podium] " .. tostring(why))
		stop()
	end
end)

for _, event in { "launch", "reset", "forceReset" } do
	Bus.on(event, function()
		finishedAt = 0
		stop()
	end)
end
Bus.on("playMode", function(on: boolean)
	playing = on
	leave()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(leave)
