--!strict
-- Small 3D pictures of single rig parts, for the workshop's cards and the results card.

local CollectionService = game:GetService("CollectionService")

local KartModel = require(script.Parent:WaitForChild("KartModel"))
local KartParts = require(script.Parent:WaitForChild("KartParts"))
local K = require(script.Parent:WaitForChild("UIKit"))

local LIGHT = Color3.fromRGB(255, 240, 214)

-- where the camera stands: ahead and to the left, unless the part's good side is elsewhere
local FRONT, BACK = Vector3.new(-1, 0.55, -0.9), Vector3.new(-0.9, 0.55, 1)
local FROM: { [string]: Vector3 } = {
	cuckoo = Vector3.new(-0.6, 0.35, 1), -- the clock face looks back
	organ = Vector3.new(-1, 0.4, 0.8),
	stainedglass = Vector3.new(-0.3, 0.2, 1),
	gramophone = Vector3.new(-0.7, 0.3, -1),
}

-- KartModel only builds whole rigs. Build two that differ in this one slot: whatever the
-- plain one hasn't got is the part itself.
local function fingerprint(p: BasePart): string
	return ("%s %s %s"):format(tostring(p.Size), tostring(p.CFrame), tostring(p.Color))
end
local function plainRig(partSlot: string, id: string, detail: boolean): Model
	local loadout = table.clone(KartParts.DEFAULT_LOADOUT)
	loadout[partSlot] = id
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Size = Vector3.new(6, 2, 9)
	root.Anchored = true
	root.CFrame = CFrame.new()
	root.Parent = model
	KartModel.Build(model, root, { loadout = loadout, paint = K.CORAL, detail = detail }, false)
	for _, d in model:GetDescendants() do
		if d:HasTag("RigMover") then
			CollectionService:RemoveTag(d, "RigMover") -- a picture has nothing to spin
		end
	end
	return model
end
local function partPicture(part: KartParts.Part): Model
	local rig = plainRig(part.slot, part.id, part.slot ~= "frame" or part.showpiece == true)
	if part.slot == "frame" then
		return rig -- the body decides where everything goes: show it with wheels on
	elseif part.slot == "wheels" then -- one is enough
		for _, d in rig:GetChildren() do
			if d:IsA("Model") and d:GetAttribute("Kind") == "wheel" then
				d.Parent = nil
				rig:Destroy()
				return d
			end
		end
		return rig
	end
	local other = KartParts.bySlot[part.slot][1]
	if other == part then
		other = KartParts.bySlot[part.slot][2]
	end
	local plain = plainRig(part.slot, other.id, true)
	local common: { [string]: boolean } = {}
	for _, d in plain:GetDescendants() do
		if d:IsA("BasePart") then
			common[fingerprint(d)] = true
		end
	end
	plain:Destroy()
	for _, d in rig:GetDescendants() do
		if d:IsA("BasePart") and (common[fingerprint(d)] or d.Transparency >= 1) then
			d:Destroy()
		end
	end
	return rig
end

local PartPicture = {}

function PartPicture.draw(holder: Frame, part: KartParts.Part)
	local vp = K.new("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(165, 165, 175), LightColor = LIGHT, LightDirection = Vector3.new(1, -1.6, 0.9) }, holder) :: ViewportFrame
	local cam = K.new("Camera", { FieldOfView = 24 }, vp) :: Camera
	vp.CurrentCamera = cam
	local model = partPicture(part)
	model.Parent = vp
	local box, size = model:GetBoundingBox()
	local from = FROM[part.id] or (part.slot == "wing" and BACK or FRONT)
	local away = size.Magnitude / 2 / math.tan(math.rad(12)) * (part.slot == "frame" and 0.72 or 0.92)
	cam.CFrame = CFrame.lookAt(box.Position + from.Unit * away, box.Position)
end

return PartPicture
