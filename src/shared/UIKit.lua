--!strict
-- The interface kit: one look for every screen. Workshop signage: cream enamel
-- plates on ink navy, brass for value, coral for the one thing to press.
-- Panels are authored in pixels for a 1280x720 screen and scaled to fit.

local TweenService = game:GetService("TweenService")
local Bus = require(script.Parent:WaitForChild("ClientBus"))

local K = {}

K.INK = Color3.fromRGB(24, 32, 52)
K.INK2 = Color3.fromRGB(38, 50, 78)
K.INK3 = Color3.fromRGB(58, 74, 110)
K.CREAM = Color3.fromRGB(255, 244, 220)
K.SAND = Color3.fromRGB(196, 190, 184)
K.BRASS = Color3.fromRGB(246, 188, 72)
K.CORAL = Color3.fromRGB(242, 92, 66)
K.TEAL = Color3.fromRGB(38, 160, 150)
K.GOOD = Color3.fromRGB(110, 214, 140)
K.BAD = Color3.fromRGB(255, 128, 112)

K.DISPLAY = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
K.BODY = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.SemiBold)
K.BODY_BOLD = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.ExtraBold)

type Props = { [string]: any }

function K.new(class: string, props: Props, parent: Instance?): any
	local inst = Instance.new(class)
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
	end
	for k, val in props do
		(inst :: any)[k] = val
	end
	inst.Parent = parent
	return inst
end

function K.corner(target: GuiObject, px: number)
	K.new("UICorner", { CornerRadius = UDim.new(0, px) }, target)
end

function K.screen(name: string, order: number?): ScreenGui
	return K.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		DisplayOrder = order or 0,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui"))
end

-- keeps a pixel-authored panel the same share of any screen
function K.fit(target: GuiObject)
	local scale = K.new("UIScale", {}, target) :: UIScale
	local function update()
		local cam = workspace.CurrentCamera
		if cam then
			local vp = cam.ViewportSize
			scale.Scale = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.42, 1.6)
		end
	end
	update()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
end

function K.frame(parent: Instance, size: UDim2, pos: UDim2, color: Color3?, radius: number?): Frame
	local f = K.new("Frame", { Size = size, Position = pos, BackgroundColor3 = color or K.INK, BackgroundTransparency = color and 0 or 1 }, parent)
	if radius then
		K.corner(f, radius)
	end
	return f
end

function K.text(parent: Instance, text: string, size: number, props: Props?): TextLabel
	local t = K.new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = K.BODY,
		Text = text,
		TextSize = size,
		TextColor3 = K.CREAM,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	}, nil)
	for k, val in props or {} do
		(t :: any)[k] = val
	end
	t.Parent = parent
	return t
end

function K.button(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3, onClick: () -> ()): TextButton
	local b = K.new("TextButton", {
		Size = size,
		Position = pos,
		BackgroundColor3 = color,
		AutoButtonColor = true,
		FontFace = K.DISPLAY,
		Text = text,
		TextSize = 20,
		TextColor3 = K.CREAM,
	}, parent) :: TextButton
	K.corner(b, 8)
	b.Activated:Connect(function()
		Bus.fire("uiClick")
		onClick()
	end)
	return b
end

function K.list(parent: Instance, pad: number, dir: Enum.FillDirection?): UIListLayout
	return K.new("UIListLayout", {
		Padding = UDim.new(0, pad),
		FillDirection = dir or Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, parent)
end

function K.clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

function K.pop(target: GuiObject)
	local scale = target:FindFirstChild("PopScale") :: UIScale?
	-- one UIScale per object: reuse the fit scale as the resting size
	local fit = target:FindFirstChildOfClass("UIScale")
	local s = scale or fit
	if not s then
		return
	end
	local rest = s:GetAttribute("Rest") or s.Scale
	s.Scale = (rest :: number) * 0.92
	TweenService:Create(s, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = rest }):Play()
end

function K.tween(target: Instance, seconds: number, goal: Props)
	TweenService:Create(target, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
end

function K.stars(n: number, of: number): string
	return string.rep("★", n) .. string.rep("☆", math.max(of - n, 0))
end

function K.comma(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

function K.json(attr: any): { [string]: any }
	if type(attr) ~= "string" then
		return {}
	end
	local ok, t = pcall(function()
		return game:GetService("HttpService"):JSONDecode(attr)
	end)
	return (ok and type(t) == "table") and t or {}
end

return K
