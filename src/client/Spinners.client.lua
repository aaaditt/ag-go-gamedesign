--!strict
-- Turns anything tagged "Spinner" (windmill sails, yard gears, the show rig)
-- locally, so moving scenery costs no network traffic. Attributes: SpinAxis
-- (local axis), SpinSpeed (radians/second).

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local MAX_DIST = 1600

RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local eye = cam.CFrame.Position
	for _, model in CollectionService:GetTagged("Spinner") do
		if model:IsA("Model") and model.PrimaryPart and model:IsDescendantOf(workspace) then
			local pivot = model:GetPivot()
			if (pivot.Position - eye).Magnitude < MAX_DIST then
				local axis = (model:GetAttribute("SpinAxis") :: Vector3?) or Vector3.yAxis
				local speed = (model:GetAttribute("SpinSpeed") :: number?) or 0.5
				model:PivotTo(pivot * CFrame.fromAxisAngle(axis, speed * dt))
			end
		end
	end
end)
