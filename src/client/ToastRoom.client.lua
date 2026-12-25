--!strict
-- Keeps the toast (drawn by LobbyController) off the results card and the news plates. Those
-- carry the tag "ToastClear". The toast stays at the top, in the middle of the width that is
-- left beside a panel on the right, and goes below a plate on the left.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local K = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UIKit"))

local WIDEST = 560
local EDGE = 12 -- pixels free on either side
local LIFT = 86 -- the toast rests 92 down in its parent; below a plate it needs only a little

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("Toasts") :: ScreenGui
local toast = gui:FindFirstChildOfClass("TextLabel") or gui:WaitForChild("TextLabel") :: TextLabel

-- LobbyController moves the toast within its parent, so the parent is what moves here
local window = K.frame(gui, UDim2.fromScale(1, 1), UDim2.new())
local room = K.frame(window, UDim2.fromScale(1, 1), UDim2.new())
toast.Parent = room

local right, top = 0, 0
local function place(ease: number)
	local all = gui.AbsoluteSize
	local wantRight, wantTop = all.X, 0
	for _, panel in CollectionService:GetTagged("ToastClear") do
		if panel:IsA("GuiObject") and panel.Visible and panel:IsDescendantOf(playerGui) then
			local at, size = panel.AbsolutePosition - gui.AbsolutePosition, panel.AbsoluteSize
			if at.Y + size.Y <= 0 or at.X >= all.X then
				continue -- still, or again, off the screen
			elseif at.X + size.X / 2 > all.X / 2 then
				wantRight = math.min(wantRight, at.X)
			else
				wantTop = math.max(wantTop, at.Y + size.Y + 5)
			end
		end
	end
	if wantTop > 0 then -- never off the bottom
		wantTop = math.max(math.min(wantTop, all.Y - toast.AbsoluteSize.Y - 10), 1)
	end
	right += (wantRight - right) * ease
	top += (wantTop - top) * ease
	if math.abs(wantTop - top) < 1 then
		top = wantTop
	end
	window.Position = UDim2.fromOffset(0, top)
	window.Size = UDim2.fromOffset(right, all.Y - top)
	window.ClipsDescendants = top > 0 -- it leaves upwards: not across the plate
	room.Position = UDim2.fromOffset(0, top > 0 and -LIFT or 0)
	local scale = toast:FindFirstChildOfClass("UIScale")
	toast.Size = UDim2.fromOffset(math.min(WIDEST, math.max(right - 2 * EDGE, 100) / (scale and scale.Scale or 1)), 0)
end

local following: RBXScriptConnection? = nil
local function follow()
	if toast.Visible and not following then
		place(1)
		following = RunService.RenderStepped:Connect(function(dt)
			place(math.min(dt * 16, 1))
		end)
	elseif not toast.Visible and following then
		following:Disconnect()
		following = nil
	end
end
toast:GetPropertyChangedSignal("Visible"):Connect(follow)
follow()
