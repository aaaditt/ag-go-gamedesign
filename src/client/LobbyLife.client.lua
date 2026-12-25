--!strict
-- Everything that moves in the yard, run on each player's own machine and only while the
-- camera is there: steam, lamps, the clock, the bell, the airship, paper planes and
-- birds, and the toys (bounce pad, steam cannon, organ keys). A finished job, a collected
-- gift or a new rank rings the bell and blows every whistle in the yard.
--
-- A toy moves only the local player's own character, which this machine already
-- controls, so the server has nothing to check. Everyone else's steps are watched here
-- too, just for the puff and the note.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Config = require(Shared:WaitForChild("GameConfig"))
local K = require(Shared:WaitForChild("UIKit"))
local Quality = require(Shared:WaitForChild("Quality"))

local player = Players.LocalPlayer
local lobby = workspace:WaitForChild("Lobby")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local CENTRE = Vector3.new(0, 1300, 700) -- LobbyGen.LOBBY_CF
local NEAR = 260 -- studs from the middle at which the yard comes alive
local near, fancy = false, false

-- ============ tagged things ============
-- Lists rather than a search each frame. Streaming may add and remove members any time.
local function tagged(tag: string, added: ((any) -> ())?): { [any]: boolean }
	local set: { [any]: boolean } = {}
	local function add(inst: Instance)
		set[inst] = true
		if added then
			added(inst)
		end
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
		set[inst] = nil
	end)
	for _, inst in CollectionService:GetTagged(tag) do
		add(inst)
	end
	return set
end

local function setSteam(e: ParticleEmitter)
	e.Enabled = near and e.Rate > 0 and (fancy or e:GetAttribute("Always") == true)
end
local steam = tagged("LobbySteam", setSteam)
local lamps = tagged("LobbyLamp")
local hands = tagged("LobbyHand")
local pads = tagged("LobbyPad")
local keys = tagged("LobbyKey")
local homes: { [any]: CFrame } = setmetatable({}, { __mode = "k" }) :: any
local ships = tagged("LobbyDrift")

-- ============ sounds ============
local function sound(parent: Instance, key: string, volume: number, pitch: number)
	local def = Config.sounds[key]
	if not def or def[1] == 0 then
		return
	end
	local name = "Life_" .. key
	local s = parent:FindFirstChild(name) :: Sound?
	if not s then
		local made = Instance.new("Sound")
		made.Name = name
		made.SoundId = "rbxassetid://" .. tostring(def[1])
		made.RollOffMinDistance, made.RollOffMaxDistance = 25, 160
		made.SoundGroup = SoundService:FindFirstChild("Effects") :: SoundGroup?
		made.Parent = parent
		s = made
	end
	local voice = s :: Sound
	voice.Volume = volume
	voice.PlaybackSpeed = pitch
	voice.TimePosition = 0
	voice:Play()
end

local function puff(from: Instance?, count: number)
	local e = from and from:FindFirstChild("Steam")
	if e and e:IsA("ParticleEmitter") then
		e:Emit(count)
	end
end

-- ============ the bell ============
local swingFrom = -math.huge
local startled = 0 -- 0..1: a ringing bell sends the birds up, and they settle again
local bells = tagged("LobbyBell", function(bell: Model)
	if homes[bell] then
		return -- streamed out and back: still wired
	end
	homes[bell] = bell:GetPivot()
	bell:GetAttributeChangedSignal("Rung"):Connect(function()
		if near and bell.PrimaryPart then
			swingFrom = os.clock()
			sound(bell.PrimaryPart, "star", 1, 0.55)
		end
	end)
end)

-- only on this machine: it is this player's good news
local function celebrate()
	if not near or os.clock() - swingFrom < 1 then
		return
	end
	swingFrom = os.clock()
	for bell in bells do
		if bell.PrimaryPart then
			sound(bell.PrimaryPart, "star", 0.8, 0.55)
		end
	end
	for e in steam do
		if e.Enabled then
			e:Emit(5)
		end
	end
end
Bus.on("giftClaim", celebrate)
Bus.on("rankUp", celebrate)

-- Jobs are mostly finished on the road, where nobody hears the bell: it rings once you are
-- back in the yard and the shutters are open.
local jobsDone: { [string]: boolean }? = nil
local owedRing = false
local function countJobs(rows: { any })
	local before, now = jobsDone, {}
	for _, job in rows do
		if job.have >= job.goal then
			now[job.text] = true
			owedRing = owedRing or (before ~= nil and not before[job.text])
		end
	end
	if #rows > 0 then -- no rows: the save isn't here yet
		jobsDone = now
	end
end
local function ringIfOwed()
	if owedRing and not player:GetAttribute("Covered") and not player:GetAttribute("Arriving") then
		owedRing = false
		celebrate()
	end
end

-- ============ toys ============
local COOLDOWN = 0.9
local lastThrow = 0
local flight: { velocity: Vector3, ends: number, humanoid: Humanoid, root: BasePart }? = nil

-- Humanoids brake in mid-air, so a throw across the yard has to hold its sideways speed.
RunService.PreSimulation:Connect(function()
	local f = flight
	if not f then
		return
	end
	if os.clock() > f.ends or not f.root.Parent or f.humanoid.Sit then
		flight = nil
		return
	end
	f.root.AssemblyLinearVelocity = Vector3.new(f.velocity.X, f.root.AssemblyLinearVelocity.Y, f.velocity.Z)
end)

local function throw(pad: BasePart, humanoid: Humanoid, root: BasePart)
	local now = os.clock()
	if now - lastThrow < COOLDOWN or humanoid.Sit or humanoid.Health <= 0 then
		return
	end
	lastThrow = now
	local g = workspace.Gravity
	local up = math.sqrt(2 * g * ((pad:GetAttribute("Rise") :: number?) or 20))
	local landAt = pad:GetAttribute("LandAt")
	local velocity = Vector3.new(0, up, 0)
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	if typeof(landAt) == "Vector3" then
		local way = landAt - root.Position
		-- time to come back down to the landing height
		local seconds = (up + math.sqrt(math.max(up * up - 2 * g * way.Y, 0))) / g
		velocity = Vector3.new(way.X / seconds, up, way.Z / seconds)
		flight = { velocity = velocity, ends = now + seconds * 0.96, humanoid = humanoid, root = root }
	end
	root.AssemblyLinearVelocity = velocity
end

local standingOn: { [Player]: Instance } = {}
Players.PlayerRemoving:Connect(function(who)
	standingOn[who] = nil
end)

local function under(root: BasePart): BasePart?
	local p = root.Position
	for pad in pads do
		local off = p - pad.Position
		if off.Y > 0 and off.Y < 6 and Vector2.new(off.X, off.Z).Magnitude < pad:GetAttribute("Width") / 2 then
			return pad
		end
	end
	for key in keys do
		local off = key.CFrame:PointToObjectSpace(p)
		if off.Y > 0 and off.Y < 4.5 and math.abs(off.X) < key.Size.X / 2 and math.abs(off.Z) < key.Size.Z / 2 then
			return key
		end
	end
	return nil
end

local function step()
	for _, who in Players:GetPlayers() do
		local character = who.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local on = root and root:IsA("BasePart") and under(root) or nil
		if on ~= standingOn[who] then
			standingOn[who] = on :: any
			if on and keys[on] then
				local pipe = on:FindFirstChild("Pipe") :: ObjectValue?
				puff(pipe and pipe.Value, 5)
				sound(on, "gatePassed", 0.8, (on:GetAttribute("Note") :: number) * 0.75)
			elseif on then
				puff(on, 14)
				sound(on, "launch", 0.6, on:GetAttribute("LandAt") and 0.85 or 1.15)
			end
		end
		if on and pads[on] and who == player and humanoid then
			throw(on, humanoid, root :: BasePart)
		end
	end
end

-- ============ paper planes and birds ============
-- Two wedges or two wings each, circling the clock tower side of the yard.
type Flyer = { left: Part, right: Part, bird: boolean, radius: number, height: number, speed: number, phase: number }
local flyers: { Flyer } = {}
local flock = Instance.new("Folder")
flock.Name = "YardFlyers"
local flyParts: { BasePart } = {}
local flyFrames: { CFrame } = {}

local function wing(size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = flock
	table.insert(flyParts, p)
	return p
end
local PAPER = { K.CREAM, K.CORAL, K.TEAL }
for i = 1, 9 do
	local bird = i > 5
	local size = bird and Vector3.new(2.2, 0.12, 0.9) or Vector3.new(1, 0.08, 2.6)
	local color = bird and K.INK3 or PAPER[i % #PAPER + 1]
	flyers[i] = {
		left = wing(size, color),
		right = wing(size, color),
		bird = bird,
		radius = bird and 60 + i * 5 or 20 + i * 7,
		height = bird and 40 + i * 2 or 15 + i * 2.5,
		speed = (bird and 0.16 or 0.24) * (i % 2 == 0 and 1 or -1),
		phase = i * 2.4,
	}
end

local function fly(now: number)
	for i, f in flyers do
		local a = f.phase + now * f.speed
		local up = f.height + (f.bird and startled * 16 or 0) + math.sin(now * 0.7 + f.phase) * 3
		local pos = CENTRE + Vector3.new(math.cos(a) * f.radius, up, math.sin(a) * f.radius)
		local way = Vector3.new(-math.sin(a), math.cos(now * 0.7 + f.phase) * 0.12, math.cos(a)) * math.sign(f.speed)
		local body = CFrame.lookAlong(pos, way) * CFrame.Angles(0, 0, math.sign(f.speed) * 0.35)
		local lift = f.bird and math.sin(now * 9 + f.phase) * (0.6 + startled * 0.35) or 0.35
		local half = f.left.Size.X / 2
		flyFrames[i * 2 - 1] = body * CFrame.Angles(0, 0, -lift) * CFrame.new(-half, 0, 0)
		flyFrames[i * 2] = body * CFrame.Angles(0, 0, lift) * CFrame.new(half, 0, 0)
	end
	workspace:BulkMoveTo(flyParts, flyFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- ============ the boards that differ per player ============
local function row(board: string, name: string): TextLabel?
	local panel = lobby:FindFirstChild(board)
	local face = panel and panel:FindFirstChild("Face")
	return face and face:FindFirstChild(name) :: TextLabel?
end

local function drawJobs()
	local rows = K.json(player:GetAttribute("JobsJson")) :: { any }
	countJobs(rows)
	for i, job in rows do
		local t = row("JobsBoard", "Row" .. i)
		if t then
			local done = job.have >= job.goal
			t.Text = ("%s  %d/%d  +%d"):format(job.text, job.have, job.goal, job.coins)
			t.TextColor3 = done and K.GOOD or K.CREAM
		end
	end
end
player:GetAttributeChangedSignal("JobsJson"):Connect(drawJobs)
drawJobs()

local function clockTime(ms: number): string
	return ("%d:%05.2f"):format(math.floor(ms / 60000), ms % 60000 / 1000)
end

local WEEKLY_ROWS, WEEKLY_NEAR = 6, 70
local askedAt = -math.huge
local function askWeekly(eye: Vector3)
	local panel = lobby:FindFirstChild("WeeklyBoard")
	if os.clock() - askedAt < 60 or not (panel and panel:IsA("BasePart")) or (panel.Position - eye).Magnitude > WEEKLY_NEAR then
		return
	end
	local ask = remotes:FindFirstChild("GetWeeklyBoard")
	if not (ask and ask:IsA("RemoteFunction")) then
		return
	end
	askedAt = os.clock()
	task.spawn(function()
		local ok, board = pcall(ask.InvokeServer, ask)
		if not ok or type(board) ~= "table" then
			return
		end
		if #board.rows > 0 then -- otherwise the board keeps "No times yet"
			for i = 1, WEEKLY_ROWS do
				local t, entry = row("WeeklyBoard", "Row" .. i), board.rows[i]
				if t then
					t.Text = entry and ("%d.  %s   %s"):format(entry.rank, entry.name, clockTime(entry.ms)) or ""
				end
			end
		end
		local foot = row("WeeklyBoard", "Foot")
		if foot and board.mine then
			foot.Text = "Your best: " .. clockTime(board.mine)
		end
	end)
end

-- ============ running it all ============
local function wake()
	for e in steam do
		setSteam(e)
	end
	flock.Parent = near and fancy and workspace or nil
end
Quality.watch(function(on)
	fancy = on
	wake()
end)

local function drawClock()
	local t = os.date("*t") :: any
	for h in hands do
		local face = h:GetAttribute("Face")
		if typeof(face) == "CFrame" then
			local turn = h:GetAttribute("Per") == "hour" and (t.hour % 12 + t.min / 60) / 12 or (t.min + t.sec / 60) / 60
			h.CFrame = face * CFrame.Angles(0, 0, -turn * 2 * math.pi) * CFrame.new(0, h.Size.Y / 2, 0.25)
		end
	end
end

local sinceSlow, sinceStep, sinceFlicker = 1, 0, 0
RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local eye = cam.CFrame.Position
	local here = (eye - CENTRE).Magnitude < NEAR
	if here ~= near then
		near = here
		wake()
		drawJobs()
	end
	if not near then
		return
	end

	local now = os.clock()
	sinceSlow += dt
	sinceStep += dt
	sinceFlicker += dt
	if sinceStep > 0.06 then
		sinceStep = 0
		step()
	end
	if sinceSlow > 1 then
		sinceSlow = 0
		drawClock()
		askWeekly(eye)
		ringIfOwed()
	end
	for bell in bells do
		local home, t = homes[bell], now - swingFrom
		if home and t < 5 then
			bell:PivotTo(home * CFrame.Angles(math.sin(t * 6) * 0.6 * math.max(1 - t / 4.8, 0), 0, 0))
		end
	end
	if not fancy then
		return
	end
	if sinceFlicker > 0.1 then
		sinceFlicker = 0
		local i = 0
		for lamp in lamps do
			i += 1
			lamp.Brightness = 1.15 + 0.3 * math.noise(now * 2.2, i * 7.3)
		end
	end
	for ship in ships do
		if ship.PrimaryPart then
			local home = homes[ship]
			if not home then
				home = ship:GetPivot()
				homes[ship] = home
			end
			ship:PivotTo(home * CFrame.new(0, math.sin(now * 0.5) * 1.6, 0) * CFrame.Angles(math.sin(now * 0.4) * 0.02, 0, math.sin(now * 0.6) * 0.03))
		end
	end
	-- rises quickly and sinks back over a few seconds
	local goal = now - swingFrom < 2 and 1 or 0
	startled += (goal - startled) * (1 - math.exp(-(goal == 1 and 3 or 0.8) * dt))
	fly(now)
end)
