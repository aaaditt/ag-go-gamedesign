--!strict
-- The landmark beside the yard: a marble run made of real course shapes (pipe, coil, cannon,
-- funnel) at a fifth of the size, held up by islets and balloons. Shared/YardRun has the
-- shape, LittleRigs (client) sends the rigs round. Nothing here can be touched.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrackShape = require(Shared:WaitForChild("TrackShape"))
local YardRun = require(Shared:WaitForChild("YardRun"))
local Kit = require(script.Parent:WaitForChild("LobbyKit"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))

local part, drum = Kit.part, Kit.drum
local M = Enum.Material
local v = Vector3.new
local at = CFrame.new
local S = YardRun.SCALE
local ROAD = Color3.fromRGB(84, 112, 178)
local THICK = 0.9
local MOST_TURN, MOST_LENGTH = 14, 14 -- degrees and studs in one piece of road
local PIPE_STEPS, STAVES = 7, 8

local Run = {}

type Step = TrackShape.Step

-- one straight piece from the start of step `a` to the end of step `b`
local function span(a: Step, b: Step): (CFrame, number)
	local from = YardRun.place(a.mid * at(0, 0, a.length / 2)).Position
	local to = YardRun.place(b.mid * at(0, 0, -b.length / 2)).Position
	local up = a.mid.UpVector + b.mid.UpVector
	local middle = (from + to) / 2
	-- `place` turns directions too
	local turned = (YardRun.place(CFrame.new(up)).Position - YardRun.place(CFrame.identity).Position)
	return CFrame.lookAt(middle, to, turned), (to - from).Magnitude
end

-- how far the road turns from one step to the next, in degrees
local function bend(a: Step, b: Step): number
	return math.deg(math.acos(math.clamp(a.mid.LookVector:Dot(b.mid.LookVector), -1, 1)))
end

local function road(trim: Folder, shape: TrackShape.Shape)
	local steps = shape.steps
	local first, turned, long, laid = 1, 0, 0, 0
	for i, step in steps do
		local after = steps[i + 1]
		turned += i > first and bend(steps[i - 1], step) or 0
		long += step.length * S
		local ends = not after or after.seg ~= step.seg or after.run ~= step.run
		if step.curl > 0 or (after and after.curl > 0) then
			ends = ends or i - first + 1 >= PIPE_STEPS
		else
			ends = ends or turned + bend(step, after) > MOST_TURN or long > MOST_LENGTH
		end
		if not ends then
			continue
		end
		local cf, length = span(steps[first], step)
		local mid = steps[(first + i) // 2]
		laid += 1
		local bright = laid % 2 == 0
		if mid.curl > 0.004 then
			-- a pipe: glass staves, with road along the bottom
			local curl, arc = mid.curl / S, mid.arc * S
			local wide = arc * 2 / STAVES
			for k = 1, STAVES do
				local lean = (k - 0.5 - STAVES / 2) * wide * curl
				local spot = cf * at(math.sin(lean) / curl, (1 - math.cos(lean)) / curl, 0) * CFrame.Angles(0, 0, lean)
				local floor = k == STAVES / 2 or k == STAVES / 2 + 1
				local stave = part(trim, "PipeStave", v(wide + 0.3, 0.5, length + 0.1), spot, floor and ROAD or Kit.TEAL, floor and M.SmoothPlastic or M.Glass)
				if not floor then
					stave.Transparency = 0.55
				end
				if bright then
					part(trim, "PipeHoop", v(wide + 0.5, 0.9, 1), spot * at(0, -0.4, 0), Kit.BRASS, M.Metal)
				end
			end
		else
			local half = mid.half * S
			-- in a bend the outer edge is longer, or the pieces gape there
			local more = math.rad(mid.yaw * (i - first + 1)) * (half + 0.3)
			part(trim, "RunRoad", v(half * 2, THICK, length + math.abs(more) + 0.3), cf * at(0, -THICK / 2 + 0.3, 0), ROAD)
			for _, s in { -1, 1 } do
				part(trim, "RunRail", v(0.8, 1.6, length + s * more + 0.4), cf * at(s * (half + 0.3), 0.4, 0), bright and Kit.CREAM or Kit.CORAL)
			end
		end
		first, turned, long = i + 1, 0, 0
	end
end

local function cannon(run: Folder, trim: Folder, lip: CFrame)
	local barrel = lip * CFrame.Angles(math.rad(20), 0, 0) * at(0, 4.4, 2.5)
	for k = 0, 7 do
		local round = CFrame.Angles(0, 0, math.rad(k * 45))
		part(trim, "BarrelStave", v(6.6, 0.9, 12), barrel * round * at(0, -7.4, 0), Kit.BRASS, M.Metal)
		part(trim, "BarrelHoop", v(7.4, 1.6, 1.8), barrel * round * at(0, -7.8, -5.4), Kit.CORAL, M.Metal)
		part(trim, "BarrelHoop", v(7.2, 1.4, 1.4), barrel * round * at(0, -7.7, 3.4), Kit.INK, M.Metal)
	end
	for _, s in { -1, 1 } do
		local wheel = lip * at(s * 9.6, 0, 3)
		part(trim, "CannonWheel", v(1.2, 13, 13), wheel, Kit.WOOD, M.Wood, Kit.CYL)
		part(trim, "CannonTyre", v(0.9, 14.4, 14.4), wheel, Kit.IRON, M.Metal, Kit.CYL)
		part(trim, "CannonHub", v(2, 4, 4), wheel, Kit.BRASS, M.Metal, Kit.CYL)
	end
	-- the smoke leaves along the part's own X
	local muzzle = part(run, "Muzzle", Vector3.one, barrel * at(0, 0, -6) * CFrame.Angles(0, math.rad(90), 0), Kit.INK)
	muzzle.Transparency = 1
	Kit.steam(muzzle, 0, 11, 26)
	CollectionService:AddTag(muzzle, "YardMuzzle")
end

local function islet(trim: Folder, top: Vector3, width: number)
	drum(trim, "Islet", top - v(0, 3, 0), 3, width, Kit.WOOD, M.WoodPlanks)
	drum(trim, "IsletRim", top - v(0, 2.6, 0), 1.6, width + 1.4, Kit.BRASS, M.Metal)
	drum(trim, "IsletUnder", top - v(0, 3 + width * 0.16, 0), width * 0.16, width * 0.72, Kit.INK, M.Metal)
	drum(trim, "IsletUnder", top - v(0, 3 + width * 0.3, 0), width * 0.14, width * 0.36, Kit.BRASS, M.Metal)
end

local function balloon(trim: Folder, foot: CFrame, reach: number, color: Color3)
	local top = at(foot.Position + v(0, reach, 0))
	Kit.egg(trim, "Balloon", v(17, 19, 17), top * at(0, 9, 0), color, M.Fabric)
	Kit.egg(trim, "BalloonBand", v(17.4, 19.2, 6), top * at(0, 9, 0), Kit.CREAM, M.Fabric)
	drum(trim, "BalloonCollar", top.Position - v(0, 1.6, 0), 2, 4, Kit.BRASS, M.Metal)
	for _, s in { -1, 1 } do
		local from, to = top.Position - v(0, 1, 0), foot * v(s * 6.2, 0.5, 0)
		local line = CFrame.lookAt((from + to) / 2, to)
		part(trim, "BalloonLine", v(0.35, 0.35, (to - from).Magnitude), line, Kit.INK, M.Fabric)
	end
end

local function lift(trim: Folder, shape: TrackShape.Shape)
	local foot, top = YardRun.lift(shape)
	local way = CFrame.lookAt(foot, top)
	local length = (top - foot).Magnitude
	for _, s in { -1, 1 } do
		part(trim, "LiftBeam", v(0.9, 1.6, length), way * at(s * 3.6, -0.6, -length / 2), Kit.WOOD, M.Wood)
	end
	part(trim, "LiftBed", v(6.4, 0.4, length), way * at(0, -0.8, -length / 2), Kit.IRON, M.Metal)
	local cleats = math.floor(length / 5)
	for i = 1, cleats - 1 do
		part(trim, "LiftCleat", v(6.4, 0.5, 0.7), way * at(0, -0.4, -i * 5), Kit.BRASS, M.Metal)
	end
	for _, p in { foot, top } do
		drum(trim, "Turntable", p - v(0, 0.7, 0), 0.8, 13, Kit.IRON, M.DiamondPlate)
		islet(trim, p - v(0, 0.7, 0), 16)
	end
	-- a striped roof over the top one, where the rigs set out
	for k = 0, 3 do
		local post = CFrame.new(top) * CFrame.Angles(0, math.rad(k * 90), 0) * at(5.4, 5, 5.4)
		part(trim, "ShedPost", v(0.7, 11, 0.7), post, Kit.BRASS, M.Metal)
	end
	for i, w in { 18, 13, 7 } do
		drum(trim, "ShedRoof", top + v(0, 8.8 + i * 1.6, 0), 1.7, w, i % 2 == 1 and Kit.CORAL or Kit.CREAM, M.Fabric)
	end
	balloon(trim, way * at(0, 0, -length * 0.5) * CFrame.Angles(math.rad(-39), 0, 0), 20, Kit.TEAL)
end

function Run.build(lobby: Folder)
	local shape = YardRun.shape()
	local run = Instance.new("Folder")
	run.Name = "YardRun"
	local trim = Instance.new("Folder")

	road(trim, shape)
	local lip = YardRun.lip(shape)
	cannon(run, trim, lip)
	lift(trim, shape)

	-- the coil turns round an axle with a gear at each end
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local pipe: { Step }, bend: { Step } = {}, {}
	for _, step in shape.steps do
		if step.kind == "loop" then
			local p = YardRun.place(step.mid).Position
			low = v(math.min(low.X, p.X), math.min(low.Y, p.Y), math.min(low.Z, p.Z))
			high = v(math.max(high.X, p.X), math.max(high.Y, p.Y), math.max(high.Z, p.Z))
		elseif step.curl > 0 then
			table.insert(pipe, step)
		elseif step.yaw > 0 and #pipe > 0 and low.X > high.X then
			table.insert(bend, step)
		end
	end
	local middle = (low + high) / 2
	islet(trim, v(middle.X, low.Y - 1.4, middle.Z), 52)
	local axle = (lip - lip.Position) + middle
	part(trim, "Axle", v(42, 2, 2), axle, Kit.IRON, M.Metal, Kit.CYL)
	for _, s in { -1, 1 } do
		Kit.gear(trim, axle * at(s * 20, 0, 0), 6, s < 0 and Kit.TEAL or Kit.BRASS, 0.5)
		for _, z in { -1, 1 } do
			local tall = middle.Y - low.Y + 3
			local leg = axle * at(s * 18, -tall / 2, z * 4) * CFrame.Angles(math.rad(-z * 30), 0, 0)
			part(trim, "AxleLeg", v(1.4, tall + 2, 1.4), leg, Kit.WOOD, M.Wood)
		end
	end
	local bulb = part(trim, "RunLamp", Vector3.one * 2.4, at(middle), Kit.GLOW, M.Neon, Kit.BALL)
	Kit.light(bulb, 40, 1.2)

	for i, step in { pipe[math.floor(#pipe * 0.25)], pipe[math.floor(#pipe * 0.75)], bend[#bend // 2] } do
		local foot = YardRun.place(step.mid)
		balloon(trim, foot, step.curl > 0 and 26 or 16, i % 2 == 0 and Kit.BRASS or Kit.CORAL)
	end

	local root = LodChunks.root(run, "Trim")
	root:SetAttribute("Yard", true)
	LodChunks.split(root, trim, 1.4, 5)
	run.Parent = lobby
end

return Run
