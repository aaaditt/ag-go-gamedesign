--!strict
-- Pictures of trails and toppers for the shop and the rewards screen. A topper is its real
-- model in a small 3D view; a trail is a flat drawing, because 3D views show no effects.
-- Each returns a function that moves it: call it once a frame, or not at all.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Extras = require(Shared:WaitForChild("Extras"))
local K = require(Shared:WaitForChild("UIKit"))
local RigKit = require(Shared:WaitForChild("RigKit"))
local TopperModel = require(Shared:WaitForChild("TopperModel"))

export type Step = (now: number) -> ()
local rgb = Color3.fromRGB

local Pictures = {}

-- ============ toppers ============
local MIDDLE = Vector3.new(0, 1.45, 0)
local function lookAt(cam: Camera, angle: number)
	cam.CFrame = CFrame.lookAt(MIDDLE + Vector3.new(math.sin(angle) * 9, 3, math.cos(angle) * 9), MIDDLE)
end

-- `live`: its own moving pieces move too (RigMotion does that)
function Pictures.topper(parent: Instance, id: string, px: number, live: boolean): Step
	local view = K.new("ViewportFrame", { Size = UDim2.fromOffset(px, px), BackgroundTransparency = 1, Ambient = rgb(168, 168, 180), LightColor = rgb(255, 240, 214), LightDirection = Vector3.new(-1, -1.5, -0.9) }, parent) :: ViewportFrame
	local cam = K.new("Camera", { FieldOfView = 24 }, view) :: Camera
	view.CurrentCamera = cam
	local model = Instance.new("Model")
	model.Name = "Topper"
	local root = Instance.new("Part")
	root.Name = "Chassis"
	root.Size = Vector3.one * 0.2
	root.Transparency = 1
	root.Anchored = true
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	local kit = RigKit.new(model, root, false, K.CORAL, false, 0)
	kit.mount(Vector3.zero, 3, function()
		TopperModel.build(kit, id)
	end)
	if not live then
		for _, d in model:GetChildren() do
			CollectionService:RemoveTag(d, "RigMover")
		end
	end
	model.Parent = view
	lookAt(cam, -0.6)
	return function(now)
		lookAt(cam, now * 0.8)
	end
end

-- ============ trails ============
-- one drawn piece, `px` square, in the middle of its holder
type Draw = (holder: Frame, px: number, i: number) -> ()
type Flow = {
	count: number,
	size: number, -- of a piece, as a share of the picture
	speed: number,
	draw: Draw,
	place: (t: number, i: number, now: number) -> (number, number, number), -- up, turn, scale
}
local CONFETTI = { rgb(255, 92, 88), rgb(255, 206, 64), rgb(64, 190, 255), rgb(120, 224, 110), rgb(214, 120, 255) }
local LEAVES = { rgb(226, 88, 34), rgb(244, 164, 40), rgb(196, 54, 42) }
local BUBBLES = { rgb(150, 224, 255), rgb(255, 176, 226), rgb(190, 255, 214) }
local NOTES = { K.BRASS, K.CORAL, rgb(96, 214, 206) }
local function wave(i: number): number -- a different height for each piece
	return math.sin(i * 2.4) * 0.22
end
local function sparkle(holder: Frame, px: number, color: Color3)
	for _, turn in { 0, 90 } do
		K.shape(holder, px / 2, px / 2, px, px * 0.22, color, px, turn + 20)
	end
	K.shape(holder, px / 2, px / 2, px * 0.42, px * 0.42, Color3.new(1, 1, 1), px)
end
local FLOWS: { [string]: Flow } = {
	sparks = {
		count = 9, size = 0.13, speed = 1.3,
		draw = function(holder, px, i)
			K.shape(holder, px / 2, px / 2, px * 1.5, px * 0.3, i % 2 == 0 and rgb(255, 232, 150) or rgb(255, 122, 40), px)
		end,
		place = function(t, i)
			return wave(i) * 0.8 * t + t * t * 0.42 - 0.1, -20 - 40 * t + i * 4, 1.1 - 0.7 * t
		end,
	},
	leaves = {
		count = 7, size = 0.17, speed = 0.55,
		draw = function(holder, px, i)
			K.shape(holder, px / 2, px / 2, px * 0.66, px * 0.66, LEAVES[i % 3 + 1], px // 7, 45)
			K.shape(holder, px * 0.5, px * 0.98, px * 0.1, px * 0.42, rgb(140, 84, 46))
		end,
		place = function(t, i, now)
			return wave(i) + math.sin(now * 3 + i) * 0.06, now * 90 + i * 50, 1
		end,
	},
	confetti = {
		count = 11, size = 0.12, speed = 0.85,
		draw = function(holder, px, i)
			K.shape(holder, px / 2, px / 2, px * 0.6, px, CONFETTI[i % 5 + 1], 2)
		end,
		place = function(t, i, now)
			return wave(i) * 1.3 * (0.3 + t), now * 260 + i * 70, 1
		end,
	},
	bubbles = {
		count = 6, size = 0.24, speed = 0.45,
		draw = function(holder, px, i)
			local color = BUBBLES[i % 3 + 1]
			local ball = K.shape(holder, px / 2, px / 2, px, px, color, px)
			ball.BackgroundTransparency = 0.66
			K.new("UIStroke", { Color = color, Thickness = math.max(px / 14, 1.5) }, ball)
			K.shape(holder, px * 0.33, px * 0.3, px * 0.24, px * 0.17, Color3.new(1, 1, 1), px, -30)
		end,
		place = function(t, i, now)
			return wave(i) - t * 0.14 + math.sin(now * 2 + i) * 0.03, 0, 0.6 + 0.4 * math.abs(math.sin(i * 1.7))
		end,
	},
	rings = {
		count = 4, size = 0.5, speed = 0.5,
		draw = function(holder, px)
			local ring = K.shape(holder, px / 2, px / 2, px * 0.5, px, K.CREAM, px)
			ring.BackgroundTransparency = 1
			K.new("UIStroke", { Color = rgb(246, 248, 255), Thickness = math.max(px / 9, 2) }, ring)
		end,
		place = function(t)
			return 0, 0, 0.25 + 0.75 * t
		end,
	},
	notes = {
		count = 5, size = 0.27, speed = 0.5,
		draw = function(holder, px, i)
			local color = NOTES[i % 3 + 1]
			K.shape(holder, px * 0.34, px * 0.8, px * 0.46, px * 0.34, color, px, -20)
			K.shape(holder, px * 0.52, px * 0.45, px * 0.1, px * 0.8, color)
			K.shape(holder, px * 0.68, px * 0.16, px * 0.38, px * 0.16, color, px // 12, 24)
		end,
		place = function(t, i, now)
			return wave(i) - t * 0.08 + math.sin(now * 5 + i * 2) * 0.05, math.sin(now * 4 + i) * 14, 1
		end,
	},
	lightning = { -- drawn below, piece to piece
		count = 0, size = 0, speed = 1,
		draw = function() end,
		place = function()
			return 0, 0, 1
		end,
	},
	golddust = {
		count = 11, size = 0.14, speed = 0.4,
		draw = function(holder, px, i)
			sparkle(holder, px, i % 2 == 0 and rgb(255, 214, 90) or rgb(255, 240, 180))
		end,
		place = function(_, i, now)
			return wave(i) * 0.9, 0, 0.35 + 0.65 * math.abs(math.sin(now * 3.4 + i * 1.3))
		end,
	},
}

local BOLT = 6 -- pieces in one
local function lightning(holder: Frame, px: number): Step
	local bars: { { Frame } } = {}
	for row = 1, 2 do
		bars[row] = {}
		for i = 1, BOLT do
			bars[row][i] = K.shape(holder, 0, 0, 10, math.max(px * 0.045, 3), row == 1 and rgb(176, 206, 255) or rgb(216, 176, 255), 3)
		end
	end
	local drawn = -1
	return function(now)
		local beat = math.floor(now * 11)
		if beat == drawn then
			return
		end
		drawn = beat
		for row, list in bars do
			local y0 = row == 1 and 0.34 or 0.68
			local x, y = px * 0.72, px * y0
			for i, bar in list do
				local nx = px * (0.72 - 0.7 * i / BOLT)
				local ny = px * (y0 + math.sin(beat * 7.3 + i * 2.1 + row) * 0.06 + (i % 2 == 0 and 0.09 or -0.09))
				local dx, dy = nx - x, ny - y
				bar.Position = UDim2.fromOffset((x + nx) / 2, (y + ny) / 2)
				bar.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + 3, bar.Size.Y.Offset)
				bar.Rotation = math.deg(math.atan2(dy, dx))
				x, y = nx, ny
			end
		end
	end
end

-- the rig that leaves the trail, `px` wide, facing right
local function drawRig(parent: Instance, px: number, x: number, y: number)
	local rig = K.frame(parent, UDim2.fromOffset(px, px), UDim2.fromOffset(x, y))
	rig.ZIndex = 5
	local function bit(bx: number, by: number, w: number, h: number, color: Color3, round: number, turn: number?): Frame
		return K.shape(rig, bx * px, by * px, w * px, h * px, color, math.ceil(round * px), turn)
	end
	bit(0.2, 0.34, 0.08, 0.26, rgb(120, 78, 36), 0.02, -14) -- its chimney
	bit(0.36, 0.38, 0.3, 0.2, K.INK2, 0.06) -- the seat
	local body = bit(0.52, 0.53, 0.92, 0.26, K.CORAL, 0.09)
	K.shade(body, Color3.new(1, 1, 1), rgb(176, 160, 170))
	bit(0.54, 0.51, 0.9, 0.05, K.BRASS, 0.02)
	bit(0.95, 0.5, 0.09, 0.13, rgb(255, 240, 180), 0.05) -- the headlamp
	for _, wheel in { 0.27, 0.77 } do
		bit(wheel, 0.71, 0.32, 0.32, K.INK, 0.16)
		bit(wheel, 0.71, 0.18, 0.18, K.BRASS, 0.09)
	end
end

-- a small rig on the right, driving off with its trail behind it
function Pictures.trail(parent: Instance, id: string, px: number): Step
	local holder = K.frame(parent, UDim2.fromOffset(px, px), UDim2.new())
	local flow = FLOWS[id]
	if not flow then
		return function() end
	end
	local step: Step
	if id == "lightning" then
		step = lightning(holder, px)
	else
		if id == "golddust" then
			local band = K.shape(holder, px * 0.4, px * 0.52, px * 0.76, px * 0.26, Color3.new(1, 1, 1), 4)
			K.new("UIGradient", { Color = ColorSequence.new(rgb(255, 180, 40), rgb(255, 226, 130)), Transparency = NumberSequence.new(1, 0.45) }, band)
		end
		local pieces: { { frame: Frame, scale: UIScale } } = {}
		local size = math.max(math.floor(px * flow.size), 6)
		for i = 1, flow.count do
			local f = K.shape(holder, 0, 0, size, size, K.INK)
			f.BackgroundTransparency = 1
			flow.draw(f, size, i)
			pieces[i] = { frame = f, scale = K.new("UIScale", {}, f) }
		end
		step = function(now)
			for i, piece in pieces do
				local t = (now * flow.speed + i / flow.count) % 1
				local up, turn, scale = flow.place(t, i, now)
				piece.frame.Position = UDim2.fromOffset(px * (0.74 - 0.68 * t), px * (0.52 + up))
				piece.frame.Rotation = turn
				piece.scale.Scale = scale * math.min(t * 8, (1 - t) * 5, 1) + 0.01 -- grows in, shrinks away
			end
		end
	end
	drawRig(holder, math.floor(px * 0.4), px * 0.62, px * 0.29)
	step(0.37)
	return step
end

function Pictures.draw(parent: Instance, e: Extras.Extra, px: number, live: boolean): Step
	if e.kind == "topper" then
		return Pictures.topper(parent, e.id, px, live)
	end
	return Pictures.trail(parent, e.id, px)
end

return Pictures
