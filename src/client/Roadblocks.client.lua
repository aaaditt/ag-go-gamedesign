--!strict
-- Builds the stacks and strips of RoadRun, and the strips of the route itself, on this player's machine and says when the rig
-- meets one: "smash" (did it cost anything, where) and "laneBoost". Each racer has their
-- own set; it is whole again at every start.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Hazards = require(Shared:WaitForChild("Hazards"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local RoadRun = require(Shared:WaitForChild("RoadRun"))
local State = require(Shared:WaitForChild("DriveState"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Quality = require(Shared:WaitForChild("Quality"))

local player = Players.LocalPlayer
local M = Enum.Material
local CYL, BALL, BLOCK = Enum.PartType.Cylinder, Enum.PartType.Ball, Enum.PartType.Block
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local ROAD = 1.5 - RaceLine.HEIGHT -- the surface, measured from the driving line
local TOUCH = 5.4 -- studs from the middle of a rig to the middle of a stack
local INK, BOOST = Color3.fromRGB(28, 32, 48), Color3.fromRGB(255, 164, 52)

local folder = Instance.new("Folder")
folder.Name = "Roadblocks"
folder.Parent = workspace

type Stack = { model: Model, at: CFrame, world: number, broken: boolean }
type Strip = { at: CFrame, used: boolean }
local stacks: { Stack } = {}
local strips: { Strip } = {}

local function piece(into: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Shape = shape or BLOCK
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = size.Magnitude > 5
	p.Parent = into
	return p
end
local rgb = Color3.fromRGB

-- one per world, about 4 studs across, standing on the road
local LOOKS: { (Model, CFrame, number) -> () } = {
	function(m, at, n) -- hay bales
		for level = 0, n % 2 do
			local bale = at * CFrame.new(0, 1.5 + level * 2.9, 0) * CFrame.Angles(0, math.rad(level * 24 + n * 9), 0)
			piece(m, Vector3.new(4.6, 2.9, 3.4), bale, rgb(212, 158, 58), M.SmoothPlastic)
			piece(m, Vector3.new(0.3, 3.05, 3.55), bale * CFrame.new(-1.2, 0, 0), rgb(255, 244, 214), M.SmoothPlastic)
			piece(m, Vector3.new(0.3, 3.05, 3.55), bale * CFrame.new(1.2, 0, 0), rgb(255, 244, 214), M.SmoothPlastic)
		end
	end,
	function(m, at, n) -- pots
		local glaze = ({ rgb(46, 86, 140), rgb(226, 104, 58), rgb(60, 176, 170) })[n % 3 + 1]
		piece(m, Vector3.one * 4, at * CFrame.new(0, 2, 0), glaze, M.SmoothPlastic, BALL)
		piece(m, Vector3.new(1.4, 2.2, 2.2), at * CFrame.new(0, 4, 0) * UPRIGHT, rgb(244, 226, 190), M.SmoothPlastic, CYL)
		piece(m, Vector3.new(0.5, 3, 3), at * CFrame.new(0, 4.8, 0) * UPRIGHT, glaze, M.SmoothPlastic, CYL)
	end,
	function(m, at, n) -- snowmen
		piece(m, Vector3.one * 4, at * CFrame.new(0, 1.7, 0), rgb(240, 245, 255), M.Snow, BALL)
		piece(m, Vector3.one * 2.8, at * CFrame.new(0, 4.4, 0), rgb(240, 245, 255), M.Snow, BALL)
		piece(m, Vector3.new(0.7, 3, 3), at * CFrame.new(0, 3.3, 0) * UPRIGHT, n % 2 == 0 and rgb(226, 74, 62) or rgb(255, 160, 70), M.Fabric, CYL)
		piece(m, Vector3.new(1.4, 1.8, 1.8), at * CFrame.new(0, 6.1, 0) * UPRIGHT, INK, M.Fabric, CYL)
		piece(m, Vector3.new(0.45, 0.45, 1.6), at * CFrame.new(0, 4.4, 1.8), rgb(255, 132, 44), M.SmoothPlastic)
	end,
	function(m, at, n) -- barrels
		local paint = ({ rgb(236, 118, 158), rgb(84, 206, 196), rgb(250, 206, 110) })[n % 3 + 1]
		piece(m, Vector3.new(4.8, 3.6, 3.6), at * CFrame.new(0, 2.4, 0) * UPRIGHT, paint, M.WoodPlanks, CYL)
		for _, y in { 0.9, 3.9 } do
			piece(m, Vector3.new(0.5, 3.9, 3.9), at * CFrame.new(0, y, 0) * UPRIGHT, rgb(54, 48, 84), M.Metal, CYL)
		end
	end,
}

local function drawStrip(at: CFrame)
	piece(folder, Vector3.new(13, 0.3, 18), at * CFrame.new(0, 0.1, 0), INK, M.DiamondPlate)
	for _, x in { -6.7, 6.7 } do
		piece(folder, Vector3.new(0.6, 0.6, 18), at * CFrame.new(x, 0.15, 0), rgb(222, 170, 72), M.Metal)
	end
	for i = -1, 1 do
		for _, side in { -1, 1 } do -- two bars leaning together make an arrow
			piece(folder, Vector3.new(1.3, 0.3, 6.6), at * CFrame.new(side * 2.2, 0.3, i * 5.4) * CFrame.Angles(0, math.rad(side * 42), 0), BOOST, M.Neon)
		end
	end
end

-- the same up the wall of a pipe: laid in narrow planks that follow the curve
local function drawCurved(s: Hazards.Strip)
	local function on(x: number, z: number): CFrame
		return RaceLine.across(s.cf * CFrame.new(0, -ROAD, z), s.lane + x, s.curl) * CFrame.new(0, ROAD, 0)
	end
	for i = -1, 1 do
		piece(folder, Vector3.new(4.5, 0.3, 18), on(i * 4.35, 0) * CFrame.new(0, 0.1, 0), INK, M.DiamondPlate)
		for _, side in { -1, 1 } do
			piece(folder, Vector3.new(1.3, 0.3, 6.6), on(side * 2.2, i * 5.4) * CFrame.new(0, 0.35, 0) * CFrame.Angles(0, math.rad(side * 42), 0), BOOST, M.Neon)
		end
	end
	for _, x in { -6.7, 6.7 } do
		piece(folder, Vector3.new(0.6, 0.6, 18), on(x, 0) * CFrame.new(0, 0.15, 0), rgb(222, 170, 72), M.Metal)
	end
end

local playing = false
local built = "" -- the course it was built for
local buildRun = 0
local function clear()
	buildRun += 1
	built = ""
	folder:ClearAllChildren()
	table.clear(stacks)
	table.clear(strips)
end
local function wanted(): boolean
	local id = (player:GetAttribute("ChallengeId") :: string?) or ""
	return playing and not id:find("_gates") and not id:find("_cogs") -- those have their own things to steer for
end
local function build()
	clear()
	if not wanted() then
		return
	end
	local id = Course.idOf(player)
	local mine = buildRun
	built = id
	local track = Course.waitFor(id, 40)
	local line = track and RaceLine.fromTrack(track)
	local def = Tracks.byId[id]
	if not (track and line and def) or buildRun ~= mine then
		return
	end
	for _, s in Hazards.stripsOf(track, line, id) do
		local at = RaceLine.across(s.cf * CFrame.new(0, -ROAD, 0), s.lane, s.curl) * CFrame.new(0, ROAD, 0)
		if s.curl > 0.001 then
			drawCurved(s)
		else
			drawStrip(at)
		end
		table.insert(strips, { at = at, used = false })
	end
	for _, run in RoadRun.of(track, line, id) do
		if run.bare then
			continue
		end
		for lane = -1, 1 do
			if lane ~= run.open then
				for i = -1, 1 do
					local at = RaceLine.frameAt(line, run.d + math.abs(i) * -3) * CFrame.new(lane * RoadRun.LANE + i * 5, ROAD, 0)
					local m = Instance.new("Model")
					LOOKS[def.world](m, at, #stacks)
					m.Parent = folder
					table.insert(stacks, { model = m, at = at, world = def.world, broken = false })
				end
			end
		end
		local at = RaceLine.frameAt(line, run.d + RoadRun.STRIP) * CFrame.new(run.open * RoadRun.LANE, ROAD, 0)
		drawStrip(at)
		table.insert(strips, { at = at, used = false })
	end
end
Bus.on("playMode", function(on: boolean)
	playing = on
	build()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(build)
player:GetAttributeChangedSignal("ChallengeId"):Connect(build)
Bus.on("reset", function() -- whole again, unless nothing was touched
	for _, s in stacks do
		if s.broken then
			build()
			return
		end
	end
	for _, s in strips do
		s.used = false
	end
end)

-- its own pieces fly, thrown the way the rig was going
local function burst(stack: Stack, push: Vector3)
	stack.broken = true
	local bits = stack.model:GetChildren()
	for i, bit in bits do
		local p = bit :: Part
		p.CastShadow = false
		p.Anchored = false
		p.AssemblyLinearVelocity = push * (0.7 + math.random() * 0.5) + Vector3.new(math.random(-26, 26), math.random(28, 60), math.random(-26, 26))
		p.AssemblyAngularVelocity = Vector3.new(math.random(-14, 14), math.random(-14, 14), math.random(-14, 14))
		if Quality.fancy() and i <= 2 then
			for _ = 1, 3 do
				local chip = piece(stack.model, p.Size * 0.28, p.CFrame * CFrame.new(math.random(-2, 2), math.random(-1, 1), math.random(-1, 1)), p.Color, p.Material)
				chip.Anchored = false
				chip.AssemblyLinearVelocity = push * 0.8 + Vector3.new(math.random(-34, 34), math.random(24, 70), math.random(-34, 34))
			end
		end
	end
	Debris:AddItem(stack.model, 1.6)
end

local NEAR = TOUCH + 2.4 -- past a stack by no more than this: a near miss
local closeAt, hitAt = 0, 0
local sinceRivals = 0
RunService.Heartbeat:Connect(function(dt)
	if built == "" then
		return
	end
	local chassis = State.chassis
	if chassis and State.phase == "rolling" then
		local pos = chassis.Position
		local hit, close = false, false
		local now = os.clock()
		for _, s in stacks do
			if not s.broken then
				local off = s.at:PointToObjectSpace(pos) -- the road may lean
				if math.abs(off.Y) < 8 and off.X * off.X + off.Z * off.Z < TOUCH * TOUCH then
					burst(s, chassis.AssemblyLinearVelocity)
					hit = true
				elseif math.abs(off.Y) < 8 and off.X * off.X + off.Z * off.Z < NEAR * NEAR then
					close = true
				end
			end
		end
		if hit then -- a boosting rig goes straight through
			Bus.fire("smash", State.boost > 0)
			closeAt, hitAt = 0, now
		elseif close and now - hitAt > 1 and State.speed > 40 then
			closeAt = now
		elseif closeAt > 0 and now - closeAt > 0.2 then -- clean past it
			closeAt = 0
			Bus.fire("nearMiss")
		end
		for _, s in strips do
			if not s.used then
				local at = s.at:PointToObjectSpace(pos)
				if math.abs(at.X) < 8.5 and math.abs(at.Z) < 11 and math.abs(at.Y) < 8 then
					s.used = true
					Bus.fire("laneBoost")
				end
			end
		end
	end
	-- rivals who miss the gap break things too
	sinceRivals += dt
	if sinceRivals > 0.06 then
		sinceRivals = 0
		local bots = workspace:FindFirstChild("Bots")
		local bodies = bots and bots:FindFirstChild("Bodies")
		for _, body in bodies and bodies:GetChildren() or {} do
			local cf = (body :: Model):GetPivot()
			for _, s in stacks do
				if not s.broken and (cf.Position - s.at.Position).Magnitude < TOUCH + 1 then
					burst(s, cf.LookVector * 60)
				end
			end
		end
	end
end)
