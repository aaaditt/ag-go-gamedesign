--!strict
-- Draws what belongs to our own heat: the bots, cogs, crates and gates. The server only
-- sends numbers, so nobody sees (or pays for) anyone else's race. Players in other
-- heats on the same course show up as faint ghosts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Grid = require(Shared:WaitForChild("Grid"))
local Course = require(Shared:WaitForChild("Course"))
local KartModel = require(Shared:WaitForChild("KartModel"))
local KartParts = require(Shared:WaitForChild("KartParts"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local SplineUtil = require(Shared:WaitForChild("SplineUtil"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local function folder(name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = workspace
	return f
end
local botsFolder = folder("Bots")
local propsFolder = folder("ModeProps")

-- ============ bots ============
local FROZEN = Color3.fromRGB(150, 220, 255)
type BotView = {
	model: Model,
	paint: { BasePart },
	color: Color3,
	slot: Vector3, -- place on the start grid
	lane: number, -- studs right of the centre line once under way
	hidden: boolean,
	frozen: boolean,
	shown: number, -- distance drawn
	target: number, -- last distance the server sent
	speed: number,
}
local bots: { BotView } = {}
local heatId = 0
local line: SplineUtil.Spline? = nil
local lastStamp, lastArrival = 0, 0
local gridToken = 0

-- each bot gets its own deterministic mix of parts, so no two rigs match
local function loadoutFor(i: number): { [string]: string }
	local out = {}
	for k, slot in KartParts.SLOTS do
		local parts = KartParts.bySlot[slot]
		out[slot] = parts[(i * (k + 1) + k * 2) % #parts + 1].id
	end
	return out
end

local function makeBot(i: number, count: number, slot: Vector3, name: string, color: Color3): BotView
	local model = Instance.new("Model")
	model.Name = "BotKart_" .. i
	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Vector3.new(6, 2, 9)
	chassis.Color = color
	chassis.Material = Enum.Material.SmoothPlastic
	chassis.Anchored = true
	chassis.CanCollide = false
	chassis.Parent = model
	model.PrimaryPart = chassis
	local paint = KartModel.Build(model, chassis, { loadout = loadoutFor(i), paint = color, driver = true }, false)

	-- name tag, so rivals read as people
	local tag = Instance.new("BillboardGui")
	tag.Name = "Tag"
	tag.Size = UDim2.fromOffset(150, 26)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 9.5, 0)
	tag.MaxDistance = 220
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
	text.TextSize = 18
	text.TextColor3 = Color3.fromRGB(255, 244, 220)
	text.TextStrokeTransparency = 0.5
	text.Text = name
	text.Parent = tag
	tag.Adornee = chassis
	tag.Parent = model
	model.Parent = botsFolder
	return {
		model = model,
		paint = paint,
		color = color,
		slot = slot,
		lane = (i - (count + 1) / 2) * 6,
		hidden = false,
		frozen = false,
		shown = -slot.Z,
		target = -slot.Z,
		speed = 0,
	}
end

local function pose(bot: BotView, i: number)
	local l = line
	if not l then
		return
	end
	local d = math.clamp(bot.shown, 0, l.total)
	-- drift gently across the lane instead of running on rails
	local weave = math.sin(d / 95 + i * 2.3) * 5 * math.clamp(d / 200, 0, 1)
	-- leave the grid in line, then ease over to a lane
	local across = bot.slot.X + (bot.lane - bot.slot.X) * math.clamp(d / 220, 0, 1)
	bot.model:PivotTo(RaceLine.frameAt(l, d) * CFrame.new(across + weave, 1, math.max(-bot.shown, 0)))
end

local gridRemote = remotes:WaitForChild("BotGrid") :: RemoteEvent
gridRemote.OnClientEvent:Connect(function(id: number, courseId: string, looks: { { name: string, color: Color3 } }, first: number)
	gridToken += 1
	local mine = gridToken
	for _, bot in bots do
		bot.model:Destroy()
	end
	table.clear(bots)
	heatId = id
	lastStamp = 0
	if #looks == 0 then
		return
	end
	local track = Course.waitFor(courseId, 20)
	if gridToken ~= mine or not track then
		return -- replaced while the course was arriving
	end
	line = RaceLine.fromTrack(track)
	for i, look in looks do
		bots[i] = makeBot(i, #looks, Grid.slot(first + i), look.name, look.color)
		pose(bots[i], i)
	end
end)

local stateRemote = remotes:WaitForChild("BotState") :: UnreliableRemoteEvent
stateRemote.OnClientEvent:Connect(function(id: number, stamp: number, dists: { number }, frozen: { boolean })
	if id ~= heatId or stamp <= lastStamp then -- another heat, or out of order
		return
	end
	local gap = stamp - lastStamp
	for i, bot in bots do
		local d = dists[i]
		if not d then
			continue
		end
		local moved = d - bot.target
		if lastStamp == 0 or math.abs(moved) > 60 then
			bot.shown, bot.speed = d, 0 -- lined up again, or a long silence: no gliding
		else
			bot.speed = math.max(moved / math.max(gap, 0.01), 0)
		end
		bot.target = d
		if frozen[i] ~= bot.frozen then
			bot.frozen = frozen[i]
			for _, part in bot.paint do
				part.Color = bot.frozen and FROZEN or bot.color
			end
		end
	end
	lastStamp, lastArrival = stamp, os.clock()
end)

-- ============ cogs, crates, gates ============
local function prop(name: string, size: Vector3, color: Color3, pos: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.Position = pos
	p.Parent = propsFolder
	return p
end

-- a brass cog: rim, teeth and hub (ModeRunner spins it)
local function makeCog(name: string, pos: Vector3)
	local cog = Instance.new("Model")
	cog.Name = name
	local gold, dark = Color3.fromRGB(246, 188, 72), Color3.fromRGB(150, 92, 34)
	local function piece(size: Vector3, color: Color3, cf: CFrame, round: boolean)
		local p = prop(name, size, color, pos)
		p.Material = Enum.Material.Metal
		p.Shape = round and Enum.PartType.Cylinder or Enum.PartType.Block
		p.CFrame = CFrame.new(pos) * cf
		p.Parent = cog
		return p
	end
	cog.PrimaryPart = piece(Vector3.new(0.9, 4.4, 4.4), gold, CFrame.new(), true)
	for i = 0, 3 do
		piece(Vector3.new(0.8, 5.8, 1.3), gold, CFrame.Angles(math.rad(i * 45), 0, 0), false)
	end
	piece(Vector3.new(1.1, 1.8, 1.8), dark, CFrame.new(), true)
	cog.Parent = propsFolder
end

local layoutRemote = remotes:WaitForChild("HeatLayout") :: RemoteEvent
layoutRemote.OnClientEvent:Connect(function(props: { [string]: Vector3 }, gates: { { pos: Vector3, right: Vector3 } })
	propsFolder:ClearAllChildren()
	for name, pos in props do
		if name:sub(1, 4) == "Cog_" then
			makeCog(name, pos)
		else
			prop(name, Vector3.one * 4.5, Color3.fromRGB(120, 240, 214), pos).Transparency = 0.25
		end
	end
	for i, gate in gates do
		for _, side in { -1, 1 } do
			local at = gate.pos + gate.right * (side * 7) + Vector3.new(0, 3.5, 0)
			prop(("GatePost_%d_%d"):format(i, side), Vector3.new(1.5, 9, 1.5), Color3.fromRGB(90, 200, 255), at)
		end
		-- what ModeRunner judges against
		local marker = prop("Gate_" .. i, Vector3.one, Color3.new(), gate.pos)
		marker.Transparency = 1
		marker:SetAttribute("GateIndex", i)
		marker:SetAttribute("HalfWidth", 7)
	end
end)

local propRemote = remotes:WaitForChild("HeatProp") :: RemoteEvent
propRemote.OnClientEvent:Connect(function(name: string, there: boolean)
	local p = propsFolder:FindFirstChild(name)
	if p and p:IsA("Model") then
		for _, piece in p:GetChildren() do
			(piece :: BasePart).Transparency = there and 0 or 1
		end
	elseif p and p:IsA("BasePart") then
		p.Transparency = there and 0.25 or 1
	end
end)

-- ============ other players ============
local GHOST = 0.7
local HIDE_WITHIN = 30 -- everyone launches from the same spot; don't sit inside a ghost

local function fade(model: Instance?, amount: number)
	if not model then
		return
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = amount
		end
	end
end

local faded: { [Player]: number } = {}
task.spawn(function()
	while true do
		task.wait(0.2)
		local cam = workspace.CurrentCamera
		local myKart = workspace:FindFirstChild(player.Name .. "_Kart")
		for _, other in Players:GetPlayers() do
			local kart = workspace:FindFirstChild(other.Name .. "_Kart")
			if other == player then
				continue
			end
			local amount = 0
			if kart and kart:IsA("Model") and myKart and other:GetAttribute("HeatId") ~= player:GetAttribute("HeatId") then
				local near = cam and (cam.CFrame.Position - kart:GetPivot().Position).Magnitude < HIDE_WITHIN
				amount = near and 1 or GHOST
			end
			if amount ~= 0 or (faded[other] or 0) ~= 0 then
				faded[other] = amount
				fade(kart, amount)
				fade(other.Character, amount)
			end
		end
	end
end)
Players.PlayerRemoving:Connect(function(p)
	faded[p] = nil
end)

-- a rival right in front of the camera, or between it and our rig, turns to glass
local function inTheWay(at: Vector3, eye: Vector3, mine: Vector3): boolean
	local along = mine - eye
	local t = math.clamp((at - eye):Dot(along) / math.max(along:Dot(along), 1), 0, 0.8)
	return (at - eye).Magnitude < 15 or (eye + along * t - at).Magnitude < 9
end

RunService.RenderStepped:Connect(function(dt)
	if not line or #bots == 0 then
		return
	end
	-- run on from the last word at the speed it implied, easing out any correction
	local since = math.min(os.clock() - lastArrival, 0.3)
	local ease = 1 - math.exp(-10 * dt)
	local cam = workspace.CurrentCamera
	local myKart = workspace:FindFirstChild(player.Name .. "_Kart") :: Model?
	for i, bot in bots do
		local expected = bot.target + (bot.frozen and 0 or bot.speed * since)
		bot.shown += bot.speed * dt * (bot.frozen and 0 or 1)
		bot.shown += (expected - bot.shown) * ease
		pose(bot, i)
		local hide = cam ~= nil
			and myKart ~= nil
			and inTheWay(bot.model:GetPivot().Position, cam.CFrame.Position, myKart:GetPivot().Position)
		if hide ~= bot.hidden then
			bot.hidden = hide
			fade(bot.model, hide and 0.85 or 0)
		end
	end
end)
