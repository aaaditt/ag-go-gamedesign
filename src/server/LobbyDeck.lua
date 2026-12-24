--!strict
-- The lookout deck: down a ramp at the yard's edge, under the marble run's funnel. A climb up
-- through the funnel's eye to a bell that everybody hears, a big cannon, bounce pads and a
-- heap of cushions. The pads are LobbyPads: LobbyLife throws the local player's own character
-- and nothing else. Walled in all round, higher than anything here can throw you.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local YardRun = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("YardRun"))
local Kit = require(script.Parent:WaitForChild("LobbyKit"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))

local part, solid, drum = Kit.part, Kit.solid, Kit.drum
local M = Enum.Material
local v = Vector3.new
local at = CFrame.new

local Deck = {}
Deck.DOOR = 11 -- which piece of the yard's railing is left out

-- Everything is laid out from the yard's middle through the door: `along` studs out, `side`
-- studs to the right.
local AXIS = CFrame.Angles(0, math.rad(Deck.DOOR * 11.25 - 180), 0)
local FLOOR = YardRun.DECK.Y
local EYE = v(YardRun.DECK.X, 0, YardRun.DECK.Z).Magnitude -- how far out the funnel's middle is
local ROUND = 30 -- the round part's radius
local NEAR, FAR = 80, 104 -- the square part in front of it
local LEFT, RIGHT = -8, 56
local HEAP_SIDE, HEAP_ALONG = 16, 88
local SKY = 75

local function on(side: number, y: number, along: number): CFrame
	return AXIS * at(side, y, -along)
end
local function spot(side: number, y: number, along: number): Vector3
	return on(side, y, along).Position
end

local function wall(deck: Folder, size: Vector3, cf: CFrame)
	local w = solid(deck, "Wall", size, cf, Kit.INK)
	w.Transparency = 1
	w.CanQuery = false
	w.CastShadow = false
end

-- railing between two spots on the deck's edge, and the unseen wall over it
local function fence(deck: Folder, a: Vector3, b: Vector3)
	local cf = CFrame.lookAt((a + b) / 2, b)
	local long = (b - a).Magnitude
	solid(deck, "Rail", v(1, 0.8, long + 0.4), cf * at(0, 4.4, 0), Kit.BRASS, M.Metal)
	solid(deck, "Post", v(1.2, 5.4, 1.2), at(a + v(0, 2.7, 0)), Kit.INK, M.Metal)
	local guard = part(deck, "Guard", v(0.3, 3.4, long), cf * at(0, 2.4, 0), Kit.CREAM, M.Glass)
	guard.Transparency = 0.8
	local tall = SKY - FLOOR
	wall(deck, v(1.4, tall, long + 1.2), cf * at(0, tall / 2, 0))
end
local function edge(deck: Folder, side0: number, along0: number, side1: number, along1: number, pieces: number)
	local a, b = spot(side0, FLOOR, along0), spot(side1, FLOOR, along1)
	for i = 1, pieces do
		fence(deck, a:Lerp(b, (i - 1) / pieces), a:Lerp(b, i / pieces))
	end
end

local function ground(deck: Folder)
	local middle = spot(0, FLOOR, EYE)
	drum(deck, "DeckFloor", middle - v(0, 4, 0), 4, ROUND * 2, Kit.WOOD, M.WoodPlanks, true)
	drum(deck, "DeckRim", middle - v(0, 3.4, 0), 2.6, ROUND * 2 + 2, Kit.BRASS, M.Metal)
	drum(deck, "DeckUnder", middle - v(0, 14, 0), 10, 42, Kit.INK, M.Metal)
	drum(deck, "DeckUnder", middle - v(0, 24, 0), 10, 20, Kit.BRASS, M.Metal)
	drum(deck, "DeckRing", middle, 0.06, 27, Kit.BRASS, M.Metal)
	drum(deck, "DeckRing", middle, 0.12, 25.6, Kit.STONE, M.Limestone)
	-- a hair lower than the round part, so the two never flicker
	solid(deck, "DeckFloor", v(RIGHT - LEFT, 4, FAR - NEAR), on((LEFT + RIGHT) / 2, FLOOR - 2.06, (NEAR + FAR) / 2), Kit.STONE, M.Slate)
	part(deck, "DeckRim", v(RIGHT - LEFT + 2, 2, FAR - NEAR + 2), on((LEFT + RIGHT) / 2, FLOOR - 2.4, (NEAR + FAR) / 2), Kit.BRASS, M.Metal)

	-- the ramp down from the yard, solid right through
	local from, to = 74, 90
	local ramp = Kit.wedge(deck, "Ramp", v(13, -FLOOR, to - from), on(0, FLOOR / 2, (from + to) / 2), Kit.WOOD, M.WoodPlanks)
	ramp.CanCollide, ramp.CanQuery = true, true
	for _, s in { -1, 1 } do
		wall(deck, v(1.6, SKY + 10, 8.4), on(s * 7.2, (SKY - 10) / 2, 77))
		local slope = on(s * 6.8, FLOOR / 2 + 4, (from + to) / 2) * CFrame.Angles(math.atan(FLOOR / (to - from)), 0, 0)
		solid(deck, "RampRail", v(0.7, 0.7, 17.6), slope, Kit.BRASS, M.Metal)
		for _, along in { 80, 89 } do
			local y = FLOOR * (along - from) / (to - from)
			solid(deck, "RampPost", v(0.8, 4.4, 0.8), on(s * 6.8, y + 1.9, along), Kit.INK, M.Metal)
		end
		-- the way in, seen from the yard
		solid(deck, "DoorPost", v(1.8, 14, 1.8), on(s * 7.8, 7, 73.2), Kit.TEAL, M.Metal)
		part(deck, "DoorLamp", Vector3.one * 2, on(s * 7.8, 15, 73.2), Kit.GLOW, M.Neon, Kit.BALL)
	end
	local sign = part(deck, "DoorSign", v(14, 3.6, 0.6), on(0, 11.6, 73.2), Kit.INK, M.Metal)
	Kit.label(sign, Enum.NormalId.Back, "LOOKOUT DECK", Kit.CREAM, "Climb up and ring the bell")
	Kit.label(sign, Enum.NormalId.Front, "THE YARD", Kit.CREAM)
	part(deck, "DoorSignTrim", v(14.8, 4.4, 0.4), on(0, 11.6, 73.2), Kit.BRASS, M.Metal)

	edge(deck, 8, NEAR, RIGHT, NEAR, 4)
	edge(deck, RIGHT, NEAR, RIGHT, FAR, 2)
	-- where the round part meets the square one, as angles from the way in
	local open = math.acos((EYE - FAR) / ROUND)
	local shut = math.asin(LEFT / ROUND) + 2 * math.pi
	edge(deck, RIGHT, FAR, ROUND * math.sin(open), FAR, 3)
	local PIECES = 16
	local function rim(i: number): (number, number)
		local a = open + (shut - open) * i / PIECES
		return ROUND * math.sin(a), EYE - ROUND * math.cos(a)
	end
	for i = 1, PIECES do
		local s0, a0 = rim(i - 1)
		local s1, a1 = rim(i)
		edge(deck, s0, a0, s1, a1, 1)
	end
	local s, a = rim(PIECES)
	edge(deck, s, a, LEFT, NEAR, 1)
	wall(deck, v(3, SKY - FLOOR, 1.4), on(LEFT + 0.6, (SKY + FLOOR) / 2, NEAR))

	-- timbers round the deck that carry the funnel; none where rigs fly in or roll out
	for _, turn in { 30, 60, 115, 145, 175, 265, 295, 325 } do
		local post = at(middle) * CFrame.Angles(0, math.rad(-turn), 0) * at(0, 0, -32)
		local tall = 34
		part(deck, "Timber", v(1.8, tall, 1.8), post * at(0, tall / 2 - 3, 0), Kit.WOOD, M.Wood)
		part(deck, "TimberArm", v(1, 1, 9), post * at(0, tall - 8, 3) * CFrame.Angles(math.rad(-25), 0, 0), Kit.WOOD, M.Wood)
		part(deck, "TimberLamp", Vector3.one * 1.8, post * at(0, tall - 2, 0), Kit.GLOW, M.Neon, Kit.BALL)
	end
	Kit.light(part(deck, "DeckLamp", Vector3.one * 1.8, on(LEFT, FLOOR + 6.4, NEAR + 1), Kit.GLOW, M.Neon, Kit.BALL), 30, 1)
	Kit.light(part(deck, "DeckLamp", Vector3.one * 1.8, on(RIGHT, FLOOR + 6.4, FAR), Kit.GLOW, M.Neon, Kit.BALL), 30, 1)
end

-- ============ things to play with ============
local function pad(deck: Folder, foot: Vector3, width: number, rise: number, landAt: Vector3?)
	drum(deck, "PadRim", foot, 0.5, width + 1.4, Kit.BRASS, M.Metal, true)
	local plate = drum(deck, "Pad", foot, 0.7, width, landAt and Kit.IRON or Kit.CORAL, landAt and M.DiamondPlate or M.Fabric, true)
	plate:SetAttribute("Rise", rise)
	plate:SetAttribute("Width", width)
	if landAt then
		plate:SetAttribute("LandAt", Kit.LOBBY_CF:PointToWorldSpace(landAt))
	else
		drum(deck, "PadDot", foot + v(0, 0.68, 0), 0.08, width * 0.45, Kit.CREAM, M.Fabric)
	end
	Kit.steam(plate, 0, 5, 16)
	CollectionService:AddTag(plate, "LobbyPad")
end

local HEAP = spot(HEAP_SIDE, FLOOR, HEAP_ALONG)
local LAND = HEAP + v(0, 6, 0)

local function heap(deck: Folder)
	drum(deck, "Heap", HEAP, 1.4, 15, Kit.TEAL, M.Fabric, true)
	drum(deck, "Heap", HEAP, 2.8, 11, Kit.CREAM, M.Fabric, true)
	local colors = { Kit.CORAL, Kit.BRASS, Kit.TEAL, Kit.CREAM }
	for i = 1, 12 do
		local round = at(HEAP) * CFrame.Angles(0, i * 2.4, 0)
		local out = i <= 7 and 6.2 or 3
		local high = i <= 7 and 1.5 or 3
		Kit.egg(deck, "Cushion", v(5.4, 2.2, 4.2), round * at(0, high, -out) * CFrame.Angles(0.25, i, 0), colors[i % 4 + 1], M.Fabric)
	end
end

local function cannon(deck: Folder)
	local foot = spot(50, FLOOR, HEAP_ALONG)
	pad(deck, foot, 6, 30, LAND)
	-- half a barrel leaning over the plate, open towards the heap
	local aim = CFrame.lookAt(foot, v(HEAP.X, foot.Y, HEAP.Z)) * at(0, 1, 0.4) * CFrame.Angles(math.rad(72), 0, 0)
	for k = -2, 2 do
		local stave = aim * CFrame.Angles(0, 0, math.rad(k * 38)) * at(0, -4.2, -7)
		part(deck, "CannonStave", v(3.1, 0.8, 14), stave, Kit.BRASS, M.Metal)
		part(deck, "CannonLip", v(3.6, 1.4, 1.6), stave * at(0, -0.3, -6.6), Kit.CORAL, M.Metal)
		part(deck, "CannonHoop", v(3.4, 1.2, 1.2), stave * at(0, -0.3, 2), Kit.INK, M.Metal)
	end
	for _, s in { -1, 1 } do
		local wheel = CFrame.lookAt(foot, v(HEAP.X, foot.Y, HEAP.Z)) * at(s * 5.6, 3.4, 2.6)
		part(deck, "CannonWheel", v(0.9, 6.6, 6.6), wheel, Kit.WOOD, M.Wood, Kit.CYL)
		part(deck, "CannonTyre", v(0.7, 7.4, 7.4), wheel, Kit.IRON, M.Metal, Kit.CYL)
		part(deck, "CannonHub", v(1.4, 2, 2), wheel, Kit.BRASS, M.Metal, Kit.CYL)
	end
	local sign = part(deck, "ToySign", v(9, 2.2, 0.4), on(41, FLOOR + 1.5, 82) * CFrame.Angles(math.rad(15), 0, 0), Kit.INK, M.Metal)
	Kit.label(sign, Enum.NormalId.Front, "BIG CANNON: STEP ON THE PLATE", Kit.CREAM)
end

-- ============ the climb ============
local STEPS, STEP_UP, STEP_TURN = 11, 3.65, 56
local TOP = FLOOR + (STEPS + 1) * STEP_UP -- just over the funnel's rim

local function climb(deck: Folder, lobby: Folder)
	-- angles count from the way in, towards the cannon's side
	local core = on(0, 0, EYE) * CFrame.Angles(0, math.pi, 0)
	local function round(degrees: number, y: number, out: number): CFrame
		return core * CFrame.Angles(0, math.rad(degrees), 0) * at(0, y, -out)
	end
	drum(deck, "ClimbCore", spot(0, FLOOR, EYE), TOP - FLOOR - 1, 5, Kit.IRON, M.Metal, true)
	for _, k in { 0.02, 0.35, 0.68 } do
		drum(deck, "ClimbBand", spot(0, FLOOR + (TOP - FLOOR) * k, EYE), 1, 5.8, Kit.BRASS, M.Metal)
	end
	for i = 1, STEPS do
		local spin = 100 + (STEPS - i) * STEP_TURN
		local y = FLOOR + i * STEP_UP
		local kind = i % 3
		if kind == 0 then -- a cog lying flat
			local foot = round(spin, y - 0.8, 7.4).Position
			drum(deck, "ClimbCog", foot, 0.8, 5.6, Kit.BRASS, M.Metal, true)
			for k = 0, 2 do
				part(deck, "ClimbTooth", v(6.8, 0.6, 1.1), at(foot + v(0, 0.35, 0)) * CFrame.Angles(0, math.rad(k * 60), 0), Kit.BRASS, M.Metal)
			end
		elseif kind == 1 then -- a crate
			solid(deck, "ClimbCrate", v(5.6, 2, 5), round(spin, y - 1, 7.4), Kit.WOOD, M.WoodPlanks)
			part(deck, "ClimbCrateBand", v(5.8, 0.5, 5.2), round(spin, y - 1, 7.4), Kit.IRON, M.Metal)
		else -- a cushion on a plank
			solid(deck, "ClimbPlank", v(5.8, 0.9, 5), round(spin, y - 0.45, 7.4), i % 2 == 0 and Kit.TEAL or Kit.CORAL, M.Fabric)
		end
		part(deck, "ClimbArm", v(0.8, 0.8, 5), round(spin, y - 1.6, 4.5), Kit.IRON, M.Metal)
	end

	-- the top: a small round floor, and a balcony towards the yard with a plate to leap from
	local middle = spot(0, TOP, EYE)
	drum(deck, "TopFloor", middle - v(0, 1, 0), 1, 10.4, Kit.WOOD, M.WoodPlanks, true)
	drum(deck, "TopRim", middle - v(0, 0.8, 0), 0.7, 11.2, Kit.BRASS, M.Metal)
	local LEAP = math.deg(math.atan2(HEAP_SIDE, EYE - HEAP_ALONG)) -- towards the heap
	solid(deck, "TopBalcony", v(8, 0.9, 11), round(LEAP, TOP - 0.52, 8.5), Kit.WOOD, M.WoodPlanks)
	for _, s in { -1, 1 } do
		solid(deck, "TopRail", v(0.6, 0.6, 9), round(LEAP, TOP + 3.4, 9.5) * at(s * 3.8, 0, 0), Kit.BRASS, M.Metal)
		for _, z in { -4.2, 4.2 } do
			solid(deck, "TopPost", v(0.6, 3.6, 0.6), round(LEAP, TOP + 1.8, 9.5) * at(s * 3.8, 0, z), Kit.INK, M.Metal)
		end
	end
	pad(deck, round(LEAP, TOP - 0.1, 11.4).Position, 4, 9, LAND)
	local sign = part(deck, "ToySign", v(5, 1.2, 0.3), round(LEAP, TOP + 1.8, 14.2), Kit.INK, M.Metal)
	Kit.label(sign, Enum.NormalId.Back, "LEAP OFF HERE", Kit.CREAM)

	-- the bell hangs over the round floor, high enough to stand under
	local frame = at(middle) * (AXIS - AXIS.Position)
	for _, s in { -1, 1 } do
		solid(deck, "BellPost", v(0.8, 12, 0.8), frame * at(s * 4.4, 6, 0), Kit.WOOD, M.Wood)
	end
	part(deck, "BellBeam", v(10.4, 1, 1), frame * at(0, 12.2, 0), Kit.WOOD, M.Wood)
	for i, w in { 11, 7.6, 4 } do
		drum(deck, "BellRoof", middle + v(0, 11.6 + i * 1.3, 0), 1.4, w, i % 2 == 1 and Kit.TEAL or Kit.CREAM, M.Metal)
	end
	part(deck, "BellFlag", v(0.3, 5, 0.3), at(middle + v(0, 19, 0)), Kit.BRASS, M.Metal)
	part(deck, "BellPennant", v(4, 2, 0.2), at(middle + v(2, 20.4, 0)), Kit.CORAL, M.Fabric)
	Kit.light(part(deck, "BellLamp", Vector3.one * 1.2, frame * at(3.4, 11, 0), Kit.GLOW, M.Neon, Kit.BALL), 26, 1.2)

	local bell = Kit.model(deck, "LookoutBell")
	bell.PrimaryPart = part(bell, "Yoke", v(5, 0.5, 0.5), frame * at(0, 11.4, 0), Kit.IRON, M.Metal)
	Kit.egg(bell, "Dome", v(2.8, 3.2, 2.8), frame * at(0, 9.8, 0), Kit.BRASS, M.Metal)
	drum(bell, "Skirt", middle + v(0, 8.1, 0), 1.3, 3.3, Kit.BRASS, M.Metal)
	drum(bell, "Lip", middle + v(0, 7.8, 0), 0.5, 3.9, Kit.BRASS, M.Metal)
	local pull = part(bell, "Pull", v(0.3, 3.4, 0.3), at(middle + v(0, 6.4, 0)), Kit.CORAL, M.Fabric)
	CollectionService:AddTag(bell, "LobbyBell")

	-- the clock tower answers, so the whole yard hears it
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ring for everyone"
	prompt.ObjectText = "Lookout bell"
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = pull
	local last = -math.huge
	prompt.Triggered:Connect(function()
		local now = os.clock()
		if now - last < 2 then
			return
		end
		last = now
		for _, one in { bell, lobby:FindFirstChild("Bell") } do
			one:SetAttribute("Rung", ((one:GetAttribute("Rung") :: number?) or 0) + 1)
		end
	end)
end

function Deck.build(lobby: Folder)
	local deck = Instance.new("Folder")
	deck.Name = "LookoutDeck"
	ground(deck)
	heap(deck)
	cannon(deck)
	pad(deck, spot(30, FLOOR, 98.5), 6, 18)
	pad(deck, spot(41, FLOOR, 98.5), 6, 24)
	climb(deck, lobby)

	local trim = Instance.new("Folder")
	for _, thing in deck:GetChildren() do
		if thing:IsA("BasePart") and not thing.CanCollide then
			thing.Parent = trim
		end
	end
	local root = LodChunks.root(deck, "Trim")
	root:SetAttribute("Yard", true)
	LodChunks.split(root, trim, 1.4, 5)
	deck.Parent = lobby
end

return Deck
