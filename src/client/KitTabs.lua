--!strict
-- The two tabs over the gadget shelf and the mask picker: one kit, two screens. Opening
-- either one closes the other, since only one menu is ever open.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))

local KitTabs = {}

local TABS = { { "GADGET", "openGadgets", "bolt" }, { "MASK", "openMasks", "mask" } }

function KitTabs.draw(panel: GuiObject, here: "GADGET" | "MASK")
	for i, tab in TABS do
		local name, event, icon = tab[1], tab[2], tab[3]
		local size, pos = UDim2.fromOffset(176, 58), UDim2.fromOffset(28 + (i - 1) * 186, 20)
		if name == here then
			local plate = K.frame(panel, size, pos, K.TEAL, 8)
			K.edge(plate, 3)
			K.icon(plate, icon, 30, UDim2.fromOffset(18, 14), K.CREAM, K.TEAL)
			K.text(plate, name, 28, { Position = UDim2.fromOffset(60, 0), Size = UDim2.new(1, -64, 1, -2), FontFace = K.DISPLAY })
		else
			local b, words = K.iconButton(panel, icon, name, size, pos, K.INK3, function()
				Bus.fire(event)
			end)
			b.Name, words.TextSize = "OtherTab", 28
		end
	end
end

return KitTabs
