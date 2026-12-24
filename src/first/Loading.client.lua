--!strict
-- The first thing a player sees. A title screen while the game arrives, then the shutters,
-- then a short flight down into the yard that ends exactly where the normal camera sits.
-- It runs before anything else has replicated, so it requires only its neighbour, Wipe.
--
-- It may never trap anybody: after MOST seconds the title goes whatever is missing, every
-- step after that is timed, and a last timer cleans up even if something here has failed.
-- While any of it is on, the player's `Arriving` attribute is true; the yard's own screens
-- wait for it to clear.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local LEAST, MOST = 1.5, 12 -- seconds the title stays up
local FLIGHT = 3.4 -- seconds
local LAST_RESORT = MOST + 7 -- longer than everything below put together
local STEP = "YardFlight"

local startedAt = os.clock()
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
player:SetAttribute("Arriving", true)

local cleanups: { () -> () } = {}
local finished = false
local function finish()
	if finished then
		return
	end
	finished = true
	pcall(RunService.UnbindFromRenderStep, RunService, STEP)
	for _, fn in cleanups do
		pcall(fn)
	end
	player:SetAttribute("Arriving", nil)
end
task.delay(LAST_RESORT, finish)

local wipeModule = script.Parent:WaitForChild("Wipe", 5)
if not wipeModule then
	finish()
	return
end
local Wipe = require(wipeModule) :: any
local new, shape = Wipe.new, Wipe.shape
local rgb = Color3.fromRGB

local calm = false -- the device asks for less movement
pcall(function()
	calm = (GuiService :: any).ReducedMotionEnabled == true
end)

-- ============ the title ============
local gui = Wipe.screen("Title", 100, playerGui) :: ScreenGui
table.insert(cleanups, function()
	gui:Destroy()
end)
local CENTRE = Enum.TextXAlignment.Center

local sky = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), Active = true }, gui)
new("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(34, 46, 84)),
		ColorSequenceKeypoint.new(0.5, rgb(142, 104, 128)),
		ColorSequenceKeypoint.new(0.8, rgb(250, 176, 112)),
		ColorSequenceKeypoint.new(1, rgb(255, 214, 142)),
	}),
}, sky)
-- drawn for 1280x720 and scaled; the hills run on past both sides for wide screens
local stage = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1 }, sky)
local stageScale = new("UIScale", { Scale = Wipe.scale() }, stage) :: UIScale

shape(stage, 990, 470, 300, 300, rgb(255, 224, 160), 150).BackgroundTransparency = 0.7
shape(stage, 990, 470, 190, 190, rgb(255, 240, 200), 95)
shape(stage, -260, 1010, 1500, 1000, rgb(166, 98, 92), 480)
shape(stage, 1490, 1060, 1700, 1000, rgb(150, 86, 88), 480)
shape(stage, 640, 1370, 4400, 1500, rgb(78, 58, 80), 700)
new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(4400, 800), BackgroundColor3 = rgb(78, 58, 80) }, stage)

local gears: { { frame: Frame, speed: number } } = {}
for _, g in {
	{ 172, 190, 250, Wipe.BRASS, 26 },
	{ 330, 330, 150, Wipe.CORAL, -43 },
	{ 1112, 170, 210, Wipe.TEAL, -31 },
	{ 966, 74, 130, Wipe.BRASS, 50 },
} do
	table.insert(gears, { frame = Wipe.gear(stage, g[1], g[2], g[3], (g[4] :: any):Lerp(rgb(60, 56, 92), 0.35), rgb(60, 56, 92)), speed = g[5] :: number })
end

-- the enamel sign, let down on two chains
local SIGN_W, SIGN_H = 700, 232
local hang = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, calm and -100 or -560), Size = UDim2.fromOffset(SIGN_W, 480), BackgroundTransparency = 1 }, stage)
for _, x in { 90, SIGN_W - 90 } do
	for y = -390, 228, 22 do
		local link = shape(hang, x, y, 10, 20, Wipe.BRASS, 5)
		link.BackgroundTransparency = 1
		new("UIStroke", { Color = rgb(196, 140, 58), Thickness = 4 }, link)
	end
end
local sign = shape(hang, SIGN_W / 2, 230 + SIGN_H / 2, SIGN_W, SIGN_H, Wipe.TEAL, 18)
new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), rgb(188, 196, 206)), Rotation = 90 }, sign)
new("UIStroke", { Color = Wipe.BRASS, Thickness = 8 }, sign)
local function words(parent: Instance, text: string, size: number, x: number, y: number, w: number, h: number, color: Color3, font: Font): TextLabel
	return new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, Text = text, TextSize = size, TextColor3 = color, FontFace = font, TextXAlignment = CENTRE, TextWrapped = true }, parent)
end
words(sign, "TUMBLEDOWN", 100, SIGN_W / 2 + 4, 88, SIGN_W, 120, rgb(14, 74, 76), Wipe.DISPLAY) -- its shadow
words(sign, "TUMBLEDOWN", 100, SIGN_W / 2, 83, SIGN_W, 120, Wipe.CREAM, Wipe.DISPLAY)
local ribbon = shape(sign, SIGN_W / 2, 180, 300, 66, Wipe.CORAL, 8)
new("UIStroke", { Color = Wipe.CREAM, Thickness = 3 }, ribbon)
words(ribbon, "WORKS", 50, 150, 31, 300, 60, Wipe.CREAM, Wipe.DISPLAY)
local LIT, UNLIT = rgb(255, 236, 170), rgb(150, 106, 62)
local bulbs: { Frame } = {}
for i = 0, 15 do
	table.insert(bulbs, shape(sign, 26 + i * (SIGN_W - 52) / 15, 16, 11, 11, UNLIT, 6))
end
for i = 15, 0, -1 do -- back along the bottom, so the light runs round; behind the ribbon it rests
	if i <= 4 or i >= 11 then
		table.insert(bulbs, shape(sign, 26 + i * (SIGN_W - 52) / 15, SIGN_H - 16, 11, 11, UNLIT, 6))
	end
end

-- the hill is the progress bar
local ROAD = 860
local road = shape(stage, 640, 566, ROAD, 16, rgb(44, 36, 58), 8, 4)
local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Wipe.BRASS }, road)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, fill)
shape(road, ROAD - 4, -34, 6, 76, Wipe.CREAM, 3)
for x = 0, 2 do
	for y = 0, 1 do
		shape(road, ROAD + 8 + x * 16, -62 + y * 16, 16, 16, (x + y) % 2 == 0 and Wipe.CREAM or Wipe.INK)
	end
end
local rig = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(120, 90), BackgroundTransparency = 1, ZIndex = 3 }, road)
local body = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, rig)
shape(body, 24, 24, 12, 34, rgb(112, 74, 48), 3) -- chimney
shape(body, 24, 8, 20, 8, Wipe.BRASS, 3)
shape(body, 66, 22, 30, 30, rgb(255, 206, 160), 15) -- driver
shape(body, 64, 12, 34, 14, rgb(112, 74, 48), 7)
shape(body, 74, 23, 16, 12, Wipe.BRASS, 6)
shape(body, 75, 23, 9, 7, rgb(150, 220, 230), 4)
shape(body, 44, 33, 34, 8, Wipe.TEAL, 4, 12) -- scarf
shape(body, 60, 52, 108, 32, Wipe.CORAL, 14) -- tub
shape(body, 60, 40, 116, 9, Wipe.CREAM, 4)
local wheels: { Frame } = {}
for _, x in { 28, 92 } do
	local wheel = shape(rig, x, 72, 36, 36, Wipe.INK, 18)
	shape(wheel, 18, 18, 24, 24, Wipe.BRASS, 12)
	shape(wheel, 18, 18, 24, 4, Wipe.INK)
	shape(wheel, 18, 18, 4, 24, Wipe.INK)
	table.insert(wheels, wheel)
end

local status = words(stage, "Loading", 25, 640, 634, 700, 32, Wipe.CREAM, Wipe.DISPLAY)
local tip = words(stage, "", 25, 640, 676, 1000, 40, Wipe.CREAM, Wipe.BODY)
-- every one of these has to be true: they are the first lesson
local TIPS = {
	"Hold the launcher and let go in the green for a perfect start.",
	"Skid through a corner, then let go for a boost.",
	"Off a jump you can glide. It carries you over the gaps.",
	"In the air, tap skid and steer for a trick. Land it for a boost.",
	"Glowing crates refill your gadget.",
	"In a pipe you can drive up the walls and over the ceiling.",
	"Orange lines on the course drawings are shortcuts.",
	"Boost and you burst straight through things on the road.",
	"Steam jets on the road throw you forward. Aim for them!",
	"Stars open new worlds and new gadgets.",
	"Better parts change how your rig drives, not just how it looks.",
	"One course each week pays double coins. Look for the ribbon on the map.",
	"Beat a rival in two Showdowns to win their paint.",
}
local tipAt = math.random(#TIPS)
tip.Text = "TIP: " .. TIPS[tipAt]

-- ours is up: take Roblox's away
pcall(ReplicatedFirst.RemoveDefaultLoadingScreen, ReplicatedFirst)

if not calm then
	TweenService:Create(hang, TweenInfo.new(0.75, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(640, -100) }):Play()
end

-- ============ what we are waiting for ============
local function hasScreen(name: string): boolean
	return playerGui:FindFirstChild(name) ~= nil
end
local STEPS: { { words: string, ready: () -> boolean } } = {
	{ words = "Loading the game", ready = function()
		return game:IsLoaded()
	end },
	{ words = "Loading the yard", ready = function()
		local lobby = workspace:FindFirstChild("Lobby")
		return lobby ~= nil and lobby:FindFirstChild("SpawnPlatform") ~= nil
	end },
	{ words = "Loading your character", ready = function()
		local character = player.Character
		return character ~= nil and character:FindFirstChild("HumanoidRootPart") ~= nil and character:FindFirstChildOfClass("Humanoid") ~= nil
	end },
	{ words = "Loading your save", ready = function()
		return player:GetAttribute("CardsJson") ~= nil
	end },
	{ words = "Loading the menus", ready = function()
		return hasScreen("Dock") and hasScreen("Yard")
	end },
}
local function progress(): (number, string?)
	local done, waiting = 0, nil :: string?
	for _, step in STEPS do
		if step.ready() then
			done += 1
		elseif not waiting then
			waiting = step.words
		end
	end
	return done / #STEPS, waiting
end

local shown, target = 0, 0
local rolled, sincePuff, sinceBulb, lit, sinceTip = 0, 0, 0, 0, 0
local drawing = RunService.RenderStepped:Connect(function(dt: number)
	dt = math.min(dt, 0.1)
	stageScale.Scale = Wipe.scale()
	-- glides, but never past what has really arrived
	local before = shown
	shown += (target - shown) * (1 - math.exp(-5 * dt))
	if target >= 1 and shown > 0.985 then
		shown = 1
	end
	rolled += (shown - before) * ROAD
	fill.Size = UDim2.fromScale(math.max(shown, 0.02), 1)
	rig.Position = UDim2.fromOffset(50 + shown * (ROAD - 110), 2)
	for _, wheel in wheels do
		wheel.Rotation = rolled * 3.2
	end
	if calm then
		return
	end
	local now = os.clock()
	body.Position = UDim2.fromOffset(0, math.sin(now * 22) * 1.3)
	hang.Rotation = math.sin(now * 1.7) * 0.7
	for _, g in gears do
		g.frame.Rotation += g.speed * dt
	end
	sincePuff += dt
	if sincePuff > 0.22 then
		sincePuff = 0
		local puff = shape(rig, 24, 2, 12, 12, Wipe.CREAM, 20)
		puff.BackgroundTransparency = 0.3
		TweenService:Create(puff, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(-24, -46), Size = UDim2.fromOffset(38, 38), BackgroundTransparency = 1 }):Play()
		task.delay(0.95, puff.Destroy, puff)
	end
	sinceBulb += dt
	if sinceBulb > 0.09 then
		sinceBulb = 0
		lit += 1
		for i, bulb in bulbs do
			bulb.BackgroundColor3 = (i - lit) % 4 == 0 and LIT or UNLIT
		end
	end
	sinceTip += dt
	if sinceTip > 4 then
		sinceTip = 0
		tipAt = tipAt % #TIPS + 1
		tip.Text = "TIP: " .. TIPS[tipAt]
		tip.TextTransparency = 1
		TweenService:Create(tip, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
	end
end)
table.insert(cleanups, function()
	drawing:Disconnect()
end)

-- ============ the flight ============
-- The standard camera keeps running underneath: each frame it works out where it would be
-- and we draw our own view over it. So there is nothing to hand back, and the blend ends on
-- its exact position.
local function fly(platform: BasePart, root: BasePart)
	local hint = Wipe.screen("Flight", 36, playerGui) :: ScreenGui
	table.insert(cleanups, function()
		hint:Destroy()
	end)
	local how = "Press any key to skip"
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		how = "Tap to skip"
	elseif UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		how = "Press any button to skip"
	end
	local note = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -26), Size = UDim2.fromOffset(420, 32), BackgroundTransparency = 1, Text = how, TextSize = math.max(24 * Wipe.scale(), 15), TextColor3 = Wipe.CREAM, FontFace = Wipe.BODY }, hint)
	new("UIStroke", { Color = Wipe.INK, Thickness = 2 }, note)

	local at = platform.CFrame
	local from, bend = at * Vector3.new(-58, 60, 4), at * Vector3.new(-20, 46, 42)
	local title = at * Vector3.new(6, 34, -112) -- the sign over the Works
	local facing = root.CFrame.LookVector
	local flat = Vector3.new(facing.X, 0, facing.Z)
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
	local look = (flat + Vector3.new(0, -0.22, 0)).Unit

	local over = false
	local t = 0
	local skipping = false
	local pressed = UserInputService.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.MouseMovement and kind ~= Enum.UserInputType.Focus then
			skipping = true
		end
	end)
	table.insert(cleanups, function()
		pressed:Disconnect()
	end)
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Last.Value + 1, function(dt: number)
		local cam = workspace.CurrentCamera
		local humanoid = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
		if over or not cam or not humanoid or workspace:FindFirstChild(player.Name .. "_Kart") then
			over = true
			return
		end
		if humanoid.MoveDirection.Magnitude > 0.1 then
			skipping = true
		end
		t += dt * (skipping and 8 or 1) / FLIGHT
		local a = math.min(t, 1)
		a = a * a * (3 - 2 * a)
		-- where the standard camera wants to be, once it looks the way we end up looking
		local focus = cam.Focus.Position
		local home = focus - look * math.min((cam.CFrame.Position - focus).Magnitude, 40)
		local eye = from:Lerp(bend, a):Lerp(bend:Lerp(home, a), a)
		local aim = title:Lerp(home + look * 60, math.min(a * 1.15, 1))
		if t >= 1 then
			cam.CFrame = CFrame.lookAlong(home, look)
			over = true
			return
		end
		cam.CFrame = CFrame.lookAt(eye, aim)
	end)
	local giveUp = os.clock() + FLIGHT + 1
	while not over and os.clock() < giveUp do
		task.wait()
	end
	pcall(RunService.UnbindFromRenderStep, RunService, STEP)
end

-- ============ running it ============
local ok, problem = pcall(function()
	while os.clock() - startedAt < MOST do
		local share, waiting = progress()
		target = share
		status.Text = waiting or "Ready"
		if share >= 1 and shown >= 1 and os.clock() - startedAt > LEAST then
			break
		end
		task.wait(0.05)
	end

	local shutters = Wipe.shutters("TitleWipe", 101, playerGui)
	table.insert(cleanups, shutters.destroy)
	shutters.shut("The yard", Wipe.CORAL)
	task.wait(Wipe.SHUT + 0.12)
	drawing:Disconnect()
	gui:Destroy()

	local lobby = workspace:FindFirstChild("Lobby")
	local platform = lobby and lobby:FindFirstChild("SpawnPlatform")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	shutters.open()
	if not calm and platform and platform:IsA("BasePart") and root and root:IsA("BasePart") and (root.Position - platform.Position).Magnitude < 120 then
		fly(platform, root)
	else
		task.wait(Wipe.OPEN)
	end
end)
if not ok then
	warn("[Loading] " .. tostring(problem))
end
finish()
