--!strict
-- Turns anything tagged "Spinner" (windmill sails, yard gears, the show rig)
-- locally, so moving scenery costs no network traffic. Attributes: SpinAxis
-- (local axis), SpinSpeed (radians/second).
--
-- What each part does is worked out once; after that a turn is one read per spinner and a
-- single bulk move for all of them. Far ones turn in fewer, bigger steps. Whatever Lod has
-- taken out of the world loses its tag signal here and costs nothing.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local MAX_DIST = 1600
local TAG = "Spinner"

type Spinner = {
	hub: BasePart,
	pivot: CFrame, -- the turning point, seen from the hub
	parts: { BasePart },
	rest: { CFrame }, -- each part, seen from the turning point
	axis: Vector3,
	speed: number,
	owed: number, -- seconds not yet turned
	whole: boolean, -- has parts that move by themselves: turn it as a model
}
local spinners: { [Model]: { RBXScriptConnection } } = {}
local ready: { [Model]: Spinner } = {} -- forgotten whenever the model changes

local function learn(model: Model): Spinner?
	local hub = model.PrimaryPart
	if not hub then
		return nil -- still arriving
	end
	local pivot = model:GetPivot()
	local spinner: Spinner = {
		hub = hub,
		pivot = hub.CFrame:ToObjectSpace(pivot),
		parts = {},
		rest = {},
		axis = (model:GetAttribute("SpinAxis") :: Vector3?) or Vector3.yAxis,
		speed = (model:GetAttribute("SpinSpeed") :: number?) or 0.5,
		owed = 0,
		whole = false,
	}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(spinner.parts, d)
			table.insert(spinner.rest, pivot:ToObjectSpace(d.CFrame))
			spinner.whole = spinner.whole or not d.Anchored
		elseif CollectionService:HasTag(d, "RigMover") then
			spinner.whole = true
		end
	end
	ready[model] = spinner
	return spinner
end

local function add(model: Instance)
	if model:IsA("Model") and not spinners[model] then
		local function changed()
			ready[model] = nil
		end
		spinners[model] = { model.DescendantAdded:Connect(changed), model.DescendantRemoving:Connect(changed) }
	end
end
CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(inst)
	local model = inst :: Model
	for _, link in spinners[model] or {} do
		link:Disconnect()
	end
	spinners[model], ready[model] = nil, nil
end)
for _, model in CollectionService:GetTagged(TAG) do
	add(model)
end

-- how long a spinner may wait between turns; nobody sees the steps from there
local function patience(away: number): number
	if away < 250 then
		return 0
	elseif away < 600 then
		return 1 / 31
	end
	return 1 / 16
end

local parts: { BasePart } = {}
local frames: { CFrame } = {}
RunService.PreRender:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local eye, look = cam.CFrame.Position, cam.CFrame.LookVector
	table.clear(parts)
	table.clear(frames)
	for model in spinners do
		local spinner = ready[model] or learn(model)
		if not spinner then
			continue
		end
		local hub = spinner.hub.CFrame
		local to = hub.Position - eye
		local away = to.Magnitude
		-- nothing behind the camera needs to turn (60 studs of slack for its size and shadow)
		if away > MAX_DIST or to:Dot(look) < -60 then
			continue
		end
		spinner.owed += dt
		if spinner.owed < patience(away) then
			continue
		end
		-- from where the hub is now: the thing it sits on may be moving too
		local pivot = hub * spinner.pivot
		local turned = (pivot * CFrame.fromAxisAngle(spinner.axis, spinner.speed * spinner.owed)):Orthonormalize()
		spinner.owed = 0
		if spinner.whole then
			model:PivotTo(turned)
			continue
		end
		for i, part in spinner.parts do
			table.insert(parts, part)
			table.insert(frames, turned * spinner.rest[i])
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
