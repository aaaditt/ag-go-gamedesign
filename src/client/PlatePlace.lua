--!strict
-- Where a news plate hangs (RankUp, VisitCard): on the left of a result, clear of its card;
-- on the right in the yard, clear of the dock. Plates use K.fit and an anchor of 0.5, 0.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HudKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HudKit"))

return function(glide: HudKit.Glide, width: number, yard: boolean)
	local vp = workspace.CurrentCamera.ViewportSize
	local half = width / 2 * math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.42, 1.6) -- as K.fit
	local narrow = vp.X < 1000
	if yard then -- on a phone it stops short of the jump button
		glide.moveTo(UDim2.new(1, -half - (narrow and 104 or 24), 0, narrow and 8 or 84))
	else
		glide.moveTo(UDim2.fromOffset(half + (narrow and 12 or 30), narrow and 8 or 84))
	end
end
