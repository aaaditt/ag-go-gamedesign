--!strict
-- Placeholder until the drawn masks arrive (docs/19, WP3 owns this file): the plain mask icon
-- in the mask's colour.

local K = require(script.Parent:WaitForChild("UIKit"))
local Masks = require(script.Parent:WaitForChild("Masks"))

local MaskIcons = {}

function MaskIcons.draw(parent: Instance, maskId: string, size: UDim2, pos: UDim2, _finishId: string?, dark: boolean?): Frame
	local holder = K.new("Frame", { Name = "MaskIcon", Size = size, Position = pos, BackgroundTransparency = 1 }, parent) :: Frame
	local def = Masks.byId[maskId]
	K.icon(holder, "mask", math.max(size.X.Offset, 24), UDim2.new(), dark and K.INK3 or def and def.color or K.CREAM)
	return holder
end

return MaskIcons
