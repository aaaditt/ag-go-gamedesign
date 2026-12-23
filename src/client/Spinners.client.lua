--!strict
-- Turns anything tagged "Spinner" (windmill sails, yard gears, the show rig)
-- locally, so moving scenery costs no network traffic. Attributes: SpinAxis
-- (local axis), SpinSpeed (radians/second).

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local MAX_DIST = 1600
local TAG = "Spinner"

local spinners: { [Model]: boolean } = {}
local function add(model: Instance)
	if model:IsA("Model") then
		spinners[model] = true
	end
end
CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(model)
	spinners[model :: Model] = nil
end)
for _, model in CollectionService:GetTagged(TAG) do
	add(model)
end

RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local eye, look = cam.CFrame.Position, cam.CFrame.LookVector
	for model in spinners do
		if model.PrimaryPart then
			local pivot = model:GetPivot()
			local away = pivot.Position - eye
			-- nothing behind the camera needs to turn (60 studs of slack for its size and shadow)
			if away.Magnitude < MAX_DIST and away:Dot(look) > -60 then
				local axis = (model:GetAttribute("SpinAxis") :: Vector3?) or Vector3.yAxis
				local speed = (model:GetAttribute("SpinSpeed") :: number?) or 0.5
				model:PivotTo(pivot * CFrame.fromAxisAngle(axis, speed * dt))
			end
		end
	end
end)
