--!strict
-- The mask's meter: its picture on a round enamel face, inside a ring of lamps that fills
-- with Nerve. MaskController hangs one over the gadget button; on a touchscreen it is the
-- face of the button itself. Everything is a share of the parent's size, so it fits both.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local K = require(Shared:WaitForChild("UIKit"))
local MaskIcons = require(Shared:WaitForChild("MaskIcons"))
local Masks = require(Shared:WaitForChild("Masks"))
local State = require(Shared:WaitForChild("DriveState"))

local player = game:GetService("Players").LocalPlayer
local TICKS = 24
local MIDDLE = Vector2.new(0.5, 0.5)
local HALF = UDim2.fromScale(0.5, 0.5)

local NerveDial = {}

-- fills `parent`, which must be square
function NerveDial.new(parent: GuiObject)
	local body = K.frame(parent, UDim2.fromScale(1, 1), HALF, K.INK) -- this shakes; the button stays put
	body.AnchorPoint = MIDDLE
	body.ZIndex = 3
	K.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, body)
	local rim = K.edge(body, 3)
	local halo = K.new("UIStroke", { Thickness = 5, Transparency = 1 }, K.frame(body, UDim2.new(1, 8, 1, 8), UDim2.fromOffset(-4, -4))) :: UIStroke
	K.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, halo.Parent)

	local ticks: { Frame } = {}
	for i = 1, TICKS do
		local a = (i - 1) / TICKS * 2 * math.pi
		local t = K.frame(body, UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.5 + math.sin(a) * 0.42, 0.5 - math.cos(a) * 0.42), K.CREAM)
		t.AnchorPoint, t.Rotation = MIDDLE, math.deg(a)
		ticks[i] = t
	end

	local picture: Frame? = nil
	local drawnAs = ""
	local function draw()
		local id = State.maskId
		local px = math.floor(parent.Size.X.Offset * 0.6)
		local finish = (player:GetAttribute("MaskFinish") :: string?) or "plain"
		local as = ("%s %s %d"):format(id, finish, px)
		if as == drawnAs or not Masks.byId[id] or px < 8 then
			return
		end
		drawnAs = as
		if picture then
			picture:Destroy()
		end
		local p = MaskIcons.draw(body, id, UDim2.fromOffset(px, px), HALF, finish)
		p.AnchorPoint, p.Position = MIDDLE, HALF
		picture = p
	end

	local shown, wasReady, wasUsing = -1, false, false
	RunService.RenderStepped:Connect(function()
		if not parent.Visible then
			return
		end
		draw()
		local def = Masks.byId[State.maskId]
		if not def then
			return
		end
		local lit = math.floor(State.nerve * TICKS + 0.001)
		local using = State.mask ~= ""
		if lit ~= shown or State.maskReady ~= wasReady or using ~= wasUsing then
			if State.maskReady and not wasReady then
				K.pop(body)
			end
			shown, wasReady, wasUsing = lit, State.maskReady, using
			local on = State.maskReady and def.color or def.color:Lerp(K.INK, 0.3)
			for i, t in ticks do
				t.BackgroundColor3 = i <= lit and on or K.CREAM
				t.BackgroundTransparency = i <= lit and 0 or 0.84
			end
			body.BackgroundColor3 = using and def.color:Lerp(K.INK, 0.35) or State.maskReady and def.color:Lerp(K.INK, 0.65) or K.INK
			halo.Color = def.color
			rim.Thickness = State.maskReady and 4 or 3
		end
		halo.Transparency = State.maskReady and 0.35 + 0.35 * math.sin(os.clock() * 5) or using and 0.2 or 1
	end)

	-- "not yet"
	Bus.on("maskNo", function()
		if parent.Visible then
			K.shake(body)
		end
	end)
	Bus.on("maskUsed", function()
		HudKit.punch(body:FindFirstChildOfClass("UIScale") :: UIScale, 1.3)
	end)
	K.new("UIScale", {}, body):SetAttribute("Rest", 1) -- a pop in the middle of a punch must not keep its size
	return body
end

return NerveDial
