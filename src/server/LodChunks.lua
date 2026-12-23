--!strict
-- Packs decoration into chunks that Lod.client.lua can take out of the world and put back
-- as the camera comes and goes. Only ever give it things that nothing collides with, casts
-- rays at or looks up by name. Everything is put together before it is sent, so clients get
-- whole chunks and a late change never follows.

local CollectionService = game:GetService("CollectionService")

-- how far off it is still worth drawing: "Far" is the horizon
export type Kind = "Big" | "Mid" | "Small" | "Far"

local REMOVE_PER_FRAME = 150
local NEON = Enum.Material.Neon

local LodChunks = {}

-- the middle one of a part's three measures: what decides whether you see it from afar
function LodChunks.girth(p: BasePart): number
	local s = p.Size
	return s.X + s.Y + s.Z - math.max(s.X, s.Y, s.Z) - math.min(s.X, s.Y, s.Z)
end

-- shadows cost as much as drawing the thing again: only broad things keep theirs
function LodChunks.trimShadow(p: BasePart, girth: number)
	if p.CastShadow and (p.Material == NEON or LodChunks.girth(p) < girth) then
		p.CastShadow = false
	end
end

-- the folder chunks go into; clients find it by its tag
function LodChunks.root(parent: Instance, name: string): Folder
	local root = Instance.new("Folder")
	root.Name = name
	CollectionService:AddTag(root, "LodRoot")
	root.Parent = parent
	return root
end

-- sends `folder` as one chunk
function LodChunks.send(root: Instance, folder: Instance, kind: Kind)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local all = folder:GetDescendants()
	for _, p in all do
		if p:IsA("BasePart") then
			local at, half = p.Position, Vector3.one * p.Size.Magnitude / 2
			local a, b = at - half, at + half
			low = Vector3.new(math.min(low.X, a.X), math.min(low.Y, a.Y), math.min(low.Z, a.Z))
			high = Vector3.new(math.max(high.X, b.X), math.max(high.Y, b.Y), math.max(high.Z, b.Z))
		end
	end
	if low.X > high.X then
		return -- nothing in it
	end
	folder.Name = kind
	folder:SetAttribute("Centre", (low + high) / 2)
	folder:SetAttribute("Radius", (high - low).Magnitude / 2)
	folder:SetAttribute("Count", #all) -- tells clients when it has all arrived
	folder.Parent = root
end

-- Sends what is in `loose` as up to three chunks. Parts thinner than `fine` studs (by their
-- middle measure) are detail, those of `broad` and up are seen from afar.
function LodChunks.split(root: Instance, loose: Instance, fine: number, broad: number)
	local big, mid, small = Instance.new("Folder"), Instance.new("Folder"), Instance.new("Folder")
	for _, item in loose:GetChildren() do
		local home = big
		if item:IsA("BasePart") then
			local seen = LodChunks.girth(item)
			if item.Material == NEON then
				seen *= 1.8 -- a light carries further
			end
			if seen < fine then
				home = small
			elseif seen < broad then
				home = mid
			end
		end
		item.Parent = home
	end
	LodChunks.send(root, big, "Big")
	LodChunks.send(root, mid, "Mid")
	LodChunks.send(root, small, "Small")
	loose:Destroy()
end

-- Returns a function that waits a frame whenever this job has had its share of one
function LodChunks.pacer(seconds: number): () -> ()
	local began = os.clock()
	return function()
		if os.clock() - began > seconds then
			task.wait()
			began = os.clock()
		end
	end
end

-- Takes a whole tree away over several frames. Destroying thousands of parts at once
-- stalls the server and everybody's game.
function LodChunks.remove(top: Instance)
	for _, root in top:GetDescendants() do
		if CollectionService:HasTag(root, "LodRoot") then
			root:SetAttribute("Leaving", true) -- clients let go of what they have put aside
		end
	end
	if CollectionService:HasTag(top, "LodRoot") then
		top:SetAttribute("Leaving", true)
	end
	local gone = 0
	local function clear(from: Instance)
		for _, child in from:GetChildren() do
			if child:IsA("Folder") then
				clear(child)
			end
			child:Destroy()
			gone += 1
			if gone >= REMOVE_PER_FRAME then
				gone = 0
				task.wait()
			end
		end
	end
	clear(top)
	top:Destroy()
end

return LodChunks
