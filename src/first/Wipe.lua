--!strict
-- The game's one screen wipe: two iron shutters whose gear teeth mesh in the middle, and a
-- turning gear with the name of where you are going. The title screen and Transitions both
-- use it. It lives in ReplicatedFirst and requires nothing, so it works before the rest of
-- the game has arrived; that is also why the colours repeat UIKit's.

local TweenService = game:GetService("TweenService")

local Wipe = {}

Wipe.SHUT, Wipe.OPEN = 0.28, 0.42 -- seconds
Wipe.INK = Color3.fromRGB(24, 32, 52)
Wipe.INK2 = Color3.fromRGB(38, 50, 78)
Wipe.INK3 = Color3.fromRGB(58, 74, 110)
Wipe.CREAM = Color3.fromRGB(255, 244, 220)
Wipe.BRASS = Color3.fromRGB(246, 188, 72)
Wipe.CORAL = Color3.fromRGB(242, 92, 66)
Wipe.TEAL = Color3.fromRGB(38, 160, 150)
Wipe.DISPLAY = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
Wipe.BODY = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.ExtraBold)

local MIDDLE = Vector2.new(0.5, 0.5)

function Wipe.new(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class :: any) :: any
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
	end
	for k, val in props do
		inst[k] = val
	end
	inst.Parent = parent
	return inst
end
local new = Wipe.new

-- a plain shape by its centre, in pixels
function Wipe.shape(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, radius: number?, rotation: number?): Frame
	local f = new("Frame", { AnchorPoint = MIDDLE, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = color, Rotation = rotation or 0 }, parent)
	if radius then
		new("UICorner", { CornerRadius = UDim.new(0, radius) }, f)
	end
	return f
end

-- turn the frame it returns and the whole gear turns
function Wipe.gear(parent: Instance, x: number, y: number, px: number, color: Color3, hub: Color3): Frame
	local g = Wipe.shape(parent, x, y, px, px, color)
	g.BackgroundTransparency = 1
	for i = 0, 3 do
		Wipe.shape(g, px / 2, px / 2, px, px * 0.17, color, px * 0.03, i * 45)
	end
	Wipe.shape(g, px / 2, px / 2, px * 0.76, px * 0.76, color, px)
	Wipe.shape(g, px / 2, px / 2, px * 0.56, px * 0.56, color:Lerp(hub, 0.35), px)
	Wipe.shape(g, px / 2, px / 2, px * 0.6, px * 0.09, color)
	Wipe.shape(g, px / 2, px / 2, px * 0.09, px * 0.6, color)
	Wipe.shape(g, px / 2, px / 2, px * 0.22, px * 0.22, hub, px)
	return g
end

function Wipe.screen(name: string, order: number, parent: Instance): ScreenGui
	return new("ScreenGui", {
		Name = name,
		DisplayOrder = order,
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.None, -- under the top bar and the notch too
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, parent)
end

-- how much smaller than 1280x720 this screen is
function Wipe.scale(): number
	local cam = workspace.CurrentCamera
	local size = cam and cam.ViewportSize or Vector2.new(1280, 720)
	return math.clamp(math.min(size.X / 1280, size.Y / 720), 0.3, 1.8)
end

export type Shutters = {
	shut: (words: string, color: Color3?) -> (), -- takes Wipe.SHUT seconds
	open: () -> (), -- takes Wipe.OPEN seconds
	destroy: () -> (),
}

local TEETH, DEPTH = 10, 40

function Wipe.shutters(name: string, order: number, parent: Instance): Shutters
	local gui = Wipe.screen(name, order, parent)
	gui.Enabled = false

	-- each half is a plate with every other tooth; shut, the teeth fill each other's gaps
	local halves: { Frame } = {}
	local shutAt = { UDim2.new(0.5, -DEPTH / 2, 0, 0), UDim2.new(0.5, DEPTH / 2, 0, 0) }
	local openAt = { UDim2.new(0, -DEPTH - 20, 0, 0), UDim2.new(1, DEPTH + 20, 0, 0) }
	for side = 1, 2 do
		local edge = 2 - side -- the meshing edge: right of the left half, left of the right one
		local half = new("Frame", { AnchorPoint = Vector2.new(edge, 0), Position = openAt[side], Size = UDim2.new(0.5, 80, 1, 0), BackgroundColor3 = side == 1 and Wipe.INK2 or Wipe.INK3:Lerp(Wipe.INK2, 0.5) }, gui)
		for i = 1, 3 do -- plates riveted together
			new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(i / 4, 0), Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = Wipe.INK, BackgroundTransparency = 0.4 }, half)
		end
		new("Frame", { AnchorPoint = Vector2.new(edge, 0), Position = UDim2.new(edge, edge == 1 and -26 or 26, 0, 0), Size = UDim2.new(0, 8, 1, 0), BackgroundColor3 = Wipe.BRASS }, half)
		for row = side, TEETH, 2 do
			-- a pixel over on every side, or a line of daylight shows between the teeth
			local tooth = new("Frame", { AnchorPoint = Vector2.new(1 - edge, 0.5), Position = UDim2.new(edge, edge == 1 and -1 or 1, (row - 0.5) / TEETH, 0), Size = UDim2.new(0, DEPTH + 2, 1 / TEETH, 4), BackgroundColor3 = half.BackgroundColor3 }, half)
			new("Frame", { AnchorPoint = Vector2.new(edge, 0), Position = UDim2.fromScale(edge, 0), Size = UDim2.new(0, 6, 1, 0), BackgroundColor3 = Wipe.BRASS }, tooth)
		end
		halves[side] = half
	end

	local badge = new("Frame", { AnchorPoint = MIDDLE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(520, 330), BackgroundTransparency = 1, ZIndex = 5 }, gui) :: Frame
	local size = new("UIScale", { Scale = 0 }, badge) :: UIScale
	local gear = Wipe.gear(badge, 260, 130, 230, Wipe.BRASS, Wipe.INK)
	local plate = Wipe.shape(badge, 260, 280, 440, 72, Wipe.CORAL, 10)
	new("UIStroke", { Color = Wipe.CREAM, Thickness = 4 }, plate)
	local label = new("TextLabel", { Size = UDim2.new(1, -28, 1, -8), Position = UDim2.fromOffset(14, 3), BackgroundTransparency = 1, FontFace = Wipe.DISPLAY, TextScaled = true, TextColor3 = Wipe.CREAM, Text = "" }, plate) :: TextLabel
	new("UITextSizeConstraint", { MaxTextSize = 44, MinTextSize = 12 }, label)

	local turning = TweenService:Create(gear, TweenInfo.new(2.4, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1), { Rotation = 360 })
	local run = 0
	local isShut = false

	local function move(to: { UDim2 }, info: TweenInfo)
		for side, half in halves do
			TweenService:Create(half, info, { Position = to[side] }):Play()
		end
	end
	local self = {}
	function self.shut(words: string, color: Color3?)
		label.Text = words:upper()
		plate.BackgroundColor3 = color or Wipe.CORAL
		if isShut then
			return
		end
		isShut = true
		run += 1
		gui.Enabled = true
		halves[1].Active, halves[2].Active = true, true -- no pressing what can't be seen
		gear.Rotation = 0
		turning:Play()
		move(shutAt, TweenInfo.new(Wipe.SHUT, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
		TweenService:Create(size, TweenInfo.new(Wipe.SHUT, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = Wipe.scale() }):Play()
	end
	function self.open()
		if not isShut then
			return
		end
		isShut = false
		run += 1
		local mine = run
		halves[1].Active, halves[2].Active = false, false
		move(openAt, TweenInfo.new(Wipe.OPEN, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
		TweenService:Create(size, TweenInfo.new(Wipe.OPEN * 0.6, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
		task.delay(Wipe.OPEN + 0.05, function()
			if run == mine then
				turning:Cancel()
				gui.Enabled = false
			end
		end)
	end
	function self.destroy()
		run += 1
		turning:Cancel()
		gui:Destroy()
	end
	return self
end

return Wipe
