--!strict
-- Builds the moving things of Hazards on this player's machine, moves them by the shared
-- clock and says when the rig meets one: "smash" (did it cost anything), "bump" as well for
-- those that throw you aside, "powerBoost" and "geyser" for a jet. Red and cream hurts;
-- orange and light helps. Passing one closely without touching it is a "nearMiss".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Hazards = require(Shared:WaitForChild("Hazards"))
local K = require(Shared:WaitForChild("UIKit"))
local Quality = require(Shared:WaitForChild("Quality"))
local RaceLine = require(Shared:WaitForChild("RaceLine"))
local State = require(Shared:WaitForChild("DriveState"))
local Tracks = require(Shared:WaitForChild("Tracks"))

local player = Players.LocalPlayer
local M = Enum.Material
local CYL, BALL, BLOCK = Enum.PartType.Cylinder, Enum.PartType.Ball, Enum.PartType.Block
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder standing up
local ENDWAYS = CFrame.Angles(0, math.rad(90), 0) -- and one lying along the road
local rgb = Color3.fromRGB
local RED, CREAM, INK, BOOST = rgb(222, 58, 46), K.CREAM, rgb(28, 32, 48), rgb(255, 164, 52)
local DIM = rgb(120, 70, 40)

local ANIMATE = 500 -- studs from the camera
local AGAIN = 1 -- seconds before the same one can hit again
local CLOSE = 2.5 -- studs: past one by no more than this is a near miss
local JET_SPEED, JET_TIME = 118, 1.6 -- what a geyser throws you to

local folder = Instance.new("Folder")
folder.Name = "Hazards"
folder.Parent = workspace

type Paint = { color: Color3, material: Enum.Material }
type Look = { post: Paint, beam: Paint, trim: Paint, body: Paint, band: Paint, glow: Color3 }
local function paint(r: number, g: number, b: number, material: Enum.Material): Paint
	return { color = rgb(r, g, b), material = material }
end
local LOOKS: { Look } = {
	{ -- timber, hay and brass
		post = paint(158, 104, 60, M.WoodPlanks), beam = paint(122, 78, 44, M.Wood), trim = paint(226, 172, 72, M.Metal),
		body = paint(226, 174, 68, M.SmoothPlastic), band = paint(150, 98, 46, M.Fabric), glow = rgb(255, 208, 120),
	},
	{ -- brick, clay and iron
		post = paint(184, 92, 64, M.Brick), beam = paint(70, 68, 78, M.Metal), trim = paint(236, 196, 150, M.SmoothPlastic),
		body = paint(208, 112, 66, M.SmoothPlastic), band = paint(62, 60, 70, M.Metal), glow = rgb(255, 150, 66),
	},
	{ -- ice, lanterns and dark iron
		post = paint(56, 64, 92, M.Metal), beam = paint(44, 50, 74, M.Metal), trim = paint(236, 243, 255, M.Snow),
		body = paint(146, 208, 240, M.Ice), band = paint(40, 46, 68, M.Metal), glow = rgb(255, 198, 104),
	},
	{ -- coral, crystal and ship's timber
		post = paint(122, 80, 70, M.WoodPlanks), beam = paint(88, 58, 64, M.Wood), trim = paint(255, 132, 124, M.SmoothPlastic),
		body = paint(108, 214, 210, M.SmoothPlastic), band = paint(236, 118, 158, M.SmoothPlastic), glow = rgb(170, 255, 236),
	},
}

type Mover = { part: Part, slot: number, offset: CFrame }
type Thing = {
	h: Hazards.Placed,
	movers: { Mover },
	jet: { Part }, -- a geyser's
	vent: Part?,
	light: PointLight?,
	shade: Part?, -- under a stomper
	level: number, -- the glow, jet or shade it shows now, in tenths
	hitAt: number,
	pass: number, -- on the way past it: 0 nothing yet, 1 it was close, 2 it hit
	hopAt: { number }, -- when each bumper was last hit
}
local things: { Thing } = {}

local function piece(into: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Shape = shape or BLOCK
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = size.Magnitude > 9 and size.Y > 1 and Quality.fancy()
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = into
	return p
end

-- red and cream tiles across the road from `from` to `to`
local function tiles(into: Instance, h: Hazards.Placed, from: number, to: number, deep: number)
	local n = math.clamp(math.round((to - from) / 5.5), 4, 14)
	local wide = (to - from) / n
	for i = 1, n do
		local at = Hazards.on(h, from + (i - 0.5) * wide)
		piece(into, Vector3.new(wide, 0.24, deep), at * CFrame.new(0, 0.1, 0), i % 2 == 0 and CREAM or RED, M.SmoothPlastic)
	end
end

-- a frame over the road to hang things from: its beam at `high`
local function gantry(into: Instance, h: Hazards.Placed, look: Look, world: number, high: number)
	local out = h.half + 7
	piece(into, Vector3.new(out * 2 + 12, 4, 5), h.cf * CFrame.new(0, high + 2, 0), look.beam.color, look.beam.material)
	piece(into, Vector3.new(out * 2 + 5, 3, 4), h.cf * CFrame.new(0, -7, 0), look.beam.color, look.beam.material)
	for _, side in { -1, 1 } do
		piece(into, Vector3.new(5, high + 9, 5), h.cf * CFrame.new(side * out, high / 2 - 4, 0), look.post.color, look.post.material)
		piece(into, Vector3.new(6.4, 3, 6.4), h.cf * CFrame.new(side * out, 1, 0), look.trim.color, look.trim.material)
		piece(into, Vector3.new(2.4, 12, 2.4), h.cf * CFrame.new(side * (out - 4.5), high - 4, 0) * CFrame.Angles(0, 0, side * math.rad(-45)), look.beam.color, look.beam.material)
		for i, y in { 0.36, 0.52 } do -- seen from afar: this one hurts
			piece(into, Vector3.new(5.5, 3, 5.5), h.cf * CFrame.new(side * out, high * y, 0), i == 1 and RED or CREAM, M.SmoothPlastic)
		end
		local top = h.cf * CFrame.new(side * out, high + 4, 0)
		if world == 1 then
			piece(into, Vector3.one * 5, top * CFrame.new(0, 2, 0), look.trim.color, look.trim.material, BALL)
		elseif world == 2 then -- a chimney pot
			piece(into, Vector3.new(4, 4.4, 4.4), top * CFrame.new(0, 2, 0) * UPRIGHT, look.body.color, look.body.material, CYL)
			piece(into, Vector3.new(1, 5.6, 5.6), top * CFrame.new(0, 4, 0) * UPRIGHT, look.trim.color, look.trim.material, CYL)
		elseif world == 3 then -- a lantern
			piece(into, Vector3.new(3.4, 4, 3.4), top * CFrame.new(0, 2, 0), look.glow, M.Neon)
			piece(into, Vector3.new(5, 1.2, 5), top * CFrame.new(0, 4.6, 0), look.trim.color, look.trim.material)
		else
			piece(into, Vector3.one * 4.4, top * CFrame.new(0, 1.6, 0), look.trim.color, look.trim.material, BALL)
			piece(into, Vector3.new(1.8, 7, 1.8), top * CFrame.new(1, 3.6, 0) * CFrame.Angles(0, 0.6, -0.3), look.body.color, look.body.material)
		end
	end
end

type Move = (slot: number, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?) -> Part

-- a fat round thing lying along the road, a red and cream target on each end
local function barrel(move: Move, look: Look, world: number, at: CFrame, r: number, long: number)
	move(1, Vector3.new(long, r * 2, r * 2), at * ENDWAYS, look.body.color, look.body.material, CYL)
	for i = -1, 1 do
		local color = i == 0 and look.band.color or RED
		move(1, Vector3.new(long * 0.12, r * 2 + 0.7, r * 2 + 0.7), at * CFrame.new(0, 0, i * long * 0.36) * ENDWAYS, color, i == 0 and look.band.material or M.SmoothPlastic, CYL)
	end
	for ring, share in { 0.84, 0.56, 0.28 } do
		local wide = r * 2 * share
		move(1, Vector3.new(long + ring * 0.4, wide, wide), at * ENDWAYS, ring == 2 and CREAM or RED, M.SmoothPlastic, CYL)
	end
	for i = 0, 3 do -- something on the rim, so that you see it turn
		local rim = at * CFrame.Angles(0, 0, i * math.pi / 2 + 0.4) * CFrame.new(0, r, 0)
		if world == 4 then
			move(1, Vector3.new(1.6, 2.6, 1.6), rim * CFrame.Angles(0.4, 0.8, 0), look.glow, M.SmoothPlastic)
		elseif world == 3 then
			move(1, Vector3.new(1.2, 0.9, long * 0.5), rim, look.glow, M.Neon)
		else
			move(1, Vector3.new(1.4, 0.9, long * 0.56), rim, look.trim.color, look.trim.material)
		end
	end
end

local BUILD: { [string]: (Model, Hazards.Placed, Look, number, Move, Thing) -> () } = {
	pendulum = function(m, h, look, world, move)
		local r, rod = Hazards.bob(h)
		if not h.framed then
			gantry(m, h, look, world, Hazards.PIVOT)
		end
		tiles(m, h, math.max(h.lane - h.reach - r, -h.half), math.min(h.lane + h.reach + r, h.half), 7 * h.size)
		move(1, Vector3.new(6, 5, 5), ENDWAYS, look.trim.color, look.trim.material, CYL)
		move(1, Vector3.new(1.8, rod, 1.8), CFrame.new(0, -rod / 2, 0), look.beam.color, look.beam.material)
		barrel(move, look, world, CFrame.new(0, -rod, 0), r, 8 * h.size)
	end,
	roller = function(m, h, look, world, move)
		local r, long = Hazards.drum(h)
		tiles(m, h, math.max(h.lane - h.reach - r, -h.half), math.min(h.lane + h.reach + r, h.half), long * 0.8)
		barrel(move, look, world, CFrame.identity, r, long)
	end,
	stomper = function(m, h, look, world, move, thing)
		local w, deep = Hazards.block(h)
		if not h.framed then
			gantry(m, h, look, world, Hazards.PIVOT)
		end
		local under = Hazards.on(h, h.lane)
		piece(m, Vector3.new(4.6, 7, 6.4), h.cf * CFrame.new(h.lane, Hazards.PIVOT + 2, 0), look.trim.color, look.trim.material)
		local shade = piece(m, Vector3.new(w, 0.26, deep), under * CFrame.new(0, 0.12, 0), INK, M.SmoothPlastic)
		shade.Transparency = 0.8
		thing.shade = shade
		for _, side in { -1, 1 } do -- where it will land
			piece(m, Vector3.new(1.4, 0.3, deep + 2.8), under * CFrame.new(side * (w / 2 + 0.7), 0.14, 0), RED, M.SmoothPlastic)
			piece(m, Vector3.new(w, 0.3, 1.4), under * CFrame.new(0, 0.14, side * (deep / 2 + 0.7)), CREAM, M.SmoothPlastic)
		end
		move(1, Vector3.new(2.6, 25, 2.6), CFrame.new(0, 21, 0), look.beam.color, look.beam.material)
		move(1, Vector3.new(w, 9, deep), CFrame.new(0, 4.8, 0), look.body.color, look.body.material)
		move(1, Vector3.new(w + 0.8, 1.4, deep + 0.8), CFrame.new(0, 0.7, 0), look.band.color, look.band.material)
		move(1, Vector3.new(w + 0.8, 1.6, deep + 0.8), CFrame.new(0, 9.4, 0), look.trim.color, look.trim.material)
		for i = 1, 5 do
			move(1, Vector3.new(w / 5, 4.6, deep + 0.6), CFrame.new((i - 3) * w / 5, 4.4, 0), i % 2 == 0 and CREAM or RED, M.SmoothPlastic)
		end
	end,
	sweeper = function(m, h, look, world, move)
		local mid = h.cf * CFrame.new(h.lane, 0, 0)
		for i = 1, 16 do -- as far as the arm goes
			local wide = h.reach * 2 * math.pi / 16
			piece(m, Vector3.new(wide * 0.8, 0.24, 1.8), mid * CFrame.Angles(0, i * math.pi / 8, 0) * CFrame.new(0, 0.1, h.reach), i % 2 == 0 and CREAM or RED, M.SmoothPlastic)
		end
		piece(m, Vector3.new(1.4, 11, 11), mid * CFrame.new(0, 0.6, 0) * UPRIGHT, look.beam.color, look.beam.material, CYL)
		piece(m, Vector3.new(9, 5.4, 5.4), mid * CFrame.new(0, 4.5, 0) * UPRIGHT, look.post.color, look.post.material, CYL)
		move(1, Vector3.new(4, 7, 7), CFrame.new(0, 3.8, 0) * UPRIGHT, look.trim.color, look.trim.material, CYL)
		move(1, Vector3.one * 6, CFrame.new(0, 10, 0), world == 3 and look.glow or look.body.color, world == 3 and M.Neon or look.body.material, BALL)
		local long = (h.reach - 5) / 6
		for i = 1, 6 do
			move(1, Vector3.new(long, 3, 3), CFrame.new(3 + (i - 0.5) * long, 3.6, 0), i % 2 == 0 and CREAM or RED, M.SmoothPlastic)
		end
		move(1, Vector3.one * 5.4, CFrame.new(h.reach - 1.6, 3.6, 0), look.body.color, look.body.material, BALL)
		move(1, Vector3.new(h.reach * 0.3, 2.4, 2.4), CFrame.new(-h.reach * 0.15, 3.6, 0), look.beam.color, look.beam.material)
		move(1, Vector3.new(3, 5, 5), CFrame.new(-h.reach * 0.3, 3.6, 0), look.band.color, look.band.material)
	end,
	doors = function(m, h, look, world, move)
		if not h.framed then
			gantry(m, h, look, world, 24)
		end
		tiles(m, h, -h.half, h.half, 4)
		local w = Hazards.door(h)
		for slot = 1, 2 do
			move(slot, Vector3.new(w, 15, 2.4), CFrame.new(0, 7.8, 0), look.post.color, look.post.material)
			for i, y in { 3, 6.6, 10.2 } do
				move(slot, Vector3.new(w + 0.1, 2.6, 3), CFrame.new(0, y, 0), i == 2 and CREAM or RED, M.SmoothPlastic)
			end
			for _, side in { -1, 1 } do
				move(slot, Vector3.new(1.4, 16, 3.6), CFrame.new(side * (w / 2 - 0.7), 8.2, 0), look.band.color, look.band.material)
				move(slot, Vector3.new(1, 9, 1), CFrame.new(side * w * 0.3, 20, 0), look.beam.color, look.beam.material)
			end
			move(slot, Vector3.new(3.4, 4, 4), CFrame.new(0, 13, 0) * ENDWAYS, look.trim.color, look.trim.material, CYL)
		end
	end,
	geyser = function(m, h, look, _, _, thing)
		local at = Hazards.on(h, h.lane)
		local s = h.size
		piece(m, Vector3.new(0.7, 13 * s, 13 * s), at * CFrame.new(0, 0.1, 0) * UPRIGHT, look.trim.color, look.trim.material, CYL)
		piece(m, Vector3.new(0.8, 10.4 * s, 10.4 * s), at * CFrame.new(0, 0.15, 0) * UPRIGHT, look.beam.color, look.beam.material, CYL)
		local vent = piece(m, Vector3.new(0.9, 8 * s, 8 * s), at * CFrame.new(0, 0.2, 0) * UPRIGHT, DIM, M.Neon, CYL)
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness, light.Shadows = BOOST, 34, 0, false
		light.Parent = vent
		thing.vent, thing.light = vent, light
		for i = 0, 2 do -- this way
			for _, side in { -1, 1 } do
				piece(m, Vector3.new(1.4, 0.3, 6.6), at * CFrame.new(side * 2.2, 0.15, -9 * s - i * 5) * CFrame.Angles(0, math.rad(side * 42), 0), BOOST, M.Neon)
			end
		end
		for i = 1, 8 do -- the jet: leaning the way it throws you
			local core = i % 2 == 1
			local p = piece(m, Vector3.one * (2.6 + i * 0.55) * s, at, core and BOOST or CREAM, core and M.Neon or M.SmoothPlastic, BALL)
			p.Transparency, p.CastShadow = 1, false
			table.insert(thing.jet, p)
			table.insert(thing.movers, { part = p, slot = 1, offset = CFrame.new(math.sin(i * 2.1) * 0.9, i * 2.4, -i * 0.8) })
		end
	end,
	bumpers = function(m, h, look, world, move)
		local s = h.size
		local r = Hazards.POST * s
		for i, post in Hazards.POSTS do
			local at = Hazards.on(h, h.lane + post.X * s) * CFrame.new(0, 0, post.Z * s)
			piece(m, Vector3.new(0.4, r * 3.2, r * 3.2), at * UPRIGHT, i % 2 == 0 and CREAM or RED, M.SmoothPlastic, CYL)
			piece(m, Vector3.new(7, r * 1.7, r * 1.7), at * CFrame.new(0, 3.5, 0) * UPRIGHT, look.post.color, look.post.material, CYL)
			piece(m, Vector3.new(1.4, r * 1.9, r * 1.9), at * CFrame.new(0, 1.2, 0) * UPRIGHT, CREAM, M.SmoothPlastic, CYL)
			piece(m, Vector3.one * r * 1.8, at * CFrame.new(0, 7.4, 0), world == 3 and look.glow or look.trim.color, world == 3 and M.Neon or look.trim.material, BALL)
			move(i, Vector3.new(1.8, r * 2.3, r * 2.3), UPRIGHT, RED, M.SmoothPlastic, CYL)
			move(i, Vector3.new(0.7, r * 2.45, r * 2.45), UPRIGHT, look.body.color, look.body.material, CYL)
		end
	end,
}

-- where each moving group is now
local frames: { CFrame } = {}
local function place(thing: Thing, t: number, parts: { BasePart }, cframes: { CFrame })
	local h = thing.h
	local kind = h.kind
	local a, b, c = Hazards.pose(h, t)
	local level = 0
	if kind == "pendulum" then
		frames[1] = h.cf * CFrame.new(h.lane, Hazards.PIVOT, 0) * CFrame.Angles(0, 0, c)
	elseif kind == "roller" then
		frames[1] = Hazards.on(h, a) * CFrame.new(0, b, 0) * CFrame.Angles(0, 0, c)
	elseif kind == "stomper" then
		frames[1] = h.cf * CFrame.new(a, b, 0)
		level = math.round(c * 10)
		if thing.shade and level ~= thing.level then
			thing.shade.Transparency = 0.8 - level * 0.07
		end
	elseif kind == "sweeper" then
		frames[1] = h.cf * CFrame.new(a, 0, 0) * CFrame.Angles(0, c, 0)
	elseif kind == "doors" then
		frames[1], frames[2] = h.cf * CFrame.new(-a, 0, 0), h.cf * CFrame.new(a, 0, 0)
	elseif kind == "geyser" then
		level = math.round(math.max(b, c * 0.7) * 10) + (b > 0.05 and 100 or 0)
		if level ~= thing.level then
			local glow = level % 100 / 10
			if (b > 0.05) ~= (thing.level >= 100) then
				for i, p in thing.jet do
					p.Transparency = b <= 0.05 and 1 or i % 2 == 1 and 0.1 or 0.3
				end
			end
			if thing.vent and thing.light then
				thing.vent.Color = DIM:Lerp(BOOST, math.min(glow, 1))
				thing.light.Brightness = glow * 3
			end
		end
		local at = Hazards.on(h, a)
		for i, mover in thing.movers do -- each ball rises as far as the jet is strong, and dances
			local up = b * (1 + 0.08 * math.sin(t * 17 + i * 1.7))
			table.insert(parts, mover.part)
			table.insert(cframes, at * CFrame.new(mover.offset.Position * h.size * up))
		end
		thing.level = level
		return
	else
		local now = os.clock()
		for i, post in Hazards.POSTS do
			local since = now - (thing.hopAt[i] or 0)
			local hop = since < 1.5 and 2.4 * math.exp(-3 * since) * math.abs(math.sin(since * 11)) or 0
			frames[i] = Hazards.on(h, h.lane + post.X * h.size) * CFrame.new(0, 3.9 + 0.5 * math.sin(t * 2.4 + i) + hop, post.Z * h.size)
		end
	end
	thing.level = level
	for _, mover in thing.movers do
		table.insert(parts, mover.part)
		table.insert(cframes, frames[mover.slot] * mover.offset)
	end
end

local playing = false
local buildRun = 0
local function clear()
	buildRun += 1
	folder:ClearAllChildren()
	table.clear(things)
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
	local mine = buildRun
	local id = Course.idOf(player)
	local def = Tracks.byId[id]
	local track = Course.waitFor(id, 40)
	local line = track and RaceLine.fromTrack(track)
	if not (track and line and def) or buildRun ~= mine then
		return
	end
	local look = LOOKS[def.world] or LOOKS[1]
	for _, h in Hazards.of(track, line, id) do
		local m = Instance.new("Model")
		m.Name = h.kind
		local thing: Thing = { h = h, movers = {}, jet = {}, vent = nil, light = nil, shade = nil, level = -1, hitAt = 0, pass = 0, hopAt = {} }
		local function move(slot: number, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
			local p = piece(m, size, h.cf * offset, color, material, shape)
			table.insert(thing.movers, { part = p, slot = slot, offset = offset })
			return p
		end
		BUILD[h.kind](m, h, look, def.world, move, thing)
		local parts: { BasePart }, cframes: { CFrame } = {}, {}
		place(thing, workspace:GetServerTimeNow(), parts, cframes)
		for i, p in parts do
			p.CFrame = cframes[i]
		end
		m.Parent = folder
		table.insert(things, thing)
		task.wait() -- one a frame
		if buildRun ~= mine then
			return
		end
	end
end
Bus.on("playMode", function(on: boolean)
	playing = on
	build()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(build)
player:GetAttributeChangedSignal("ChallengeId"):Connect(build)
Bus.on("reset", function()
	for _, thing in things do
		thing.hitAt, thing.pass = 0, 0
	end
end)

local function hit(thing: Thing, way: number, at: Vector3, x: number, z: number)
	local h = thing.h
	thing.hitAt = os.clock()
	if h.kind == "geyser" then
		Bus.fire("powerBoost", JET_SPEED, JET_TIME)
		Bus.fire("geyser", at)
		return
	end
	if h.kind == "bumpers" then
		local nearest, gap = 1, math.huge
		for i, post in Hazards.POSTS do
			local away = Vector3.new(x - h.lane, 0, z) - post * h.size
			if away.Magnitude < gap then
				nearest, gap = i, away.Magnitude
			end
		end
		thing.hopAt[nearest] = os.clock()
		Bus.fire("bumperHit", h)
	end
	local free = State.boost > 0 -- a boosting rig goes straight through
	Bus.fire("smash", free)
	if not free and (h.kind == "bumpers" or h.kind == "sweeper") then
		local away = Hazards.on(h, x).RightVector * way
		Bus.fire("bump", away, at - away * 3)
	end
end

local parts: { BasePart }, cframes: { CFrame } = {}, {}
RunService.PreRender:Connect(function()
	local camera = workspace.CurrentCamera
	if #things == 0 or not camera then
		return
	end
	local t = workspace:GetServerTimeNow()
	local eye = camera.CFrame.Position
	table.clear(parts)
	table.clear(cframes)
	for _, thing in things do
		if (thing.h.cf.Position - eye).Magnitude < ANIMATE then
			place(thing, t, parts, cframes)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

RunService.Heartbeat:Connect(function()
	local chassis = State.chassis
	if #things == 0 or not chassis or State.phase ~= "rolling" then
		return
	end
	local t, now = workspace:GetServerTimeNow(), os.clock()
	local pos = chassis.Position
	for _, thing in things do
		local h = thing.h
		if (h.cf.Position - pos).Magnitude < math.min(h.half, 34) + h.depth + 34 then
			local x, y, z = Hazards.localOf(h, pos)
			local way = now - thing.hitAt > AGAIN and Hazards.touch(h, t, x, y, z, 0)
			if way then
				hit(thing, way, pos, x, z)
				thing.pass = 2
			elseif z < -h.depth - CLOSE then -- behind us
				if thing.pass == 1 then
					Bus.fire("nearMiss")
				end
				thing.pass = 0
			elseif thing.pass == 0 and h.kind ~= "geyser" and State.speed > 40 and Hazards.touch(h, t, x, y, z, CLOSE) then
				thing.pass = 1
			end
		else
			thing.pass = 0
		end
	end
end)
