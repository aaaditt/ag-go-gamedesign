--!strict
-- Takes what is too far away to be seen out of this player's world, and puts it back
-- before it matters: other courses, far stretches of road, distant detail, the yard while
-- racing. The server packs decoration into chunks (LodChunks); a chunk is hidden by
-- parenting it to nil on this machine only, so its parts cost nothing at all and tagged
-- things inside (spinners, steam) switch themselves off.
--
-- Nothing that rigs drive on or touch is ever taken away: rails and loops are only made
-- invisible. The work is spread over frames, nearest first.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Quality = require(Shared:WaitForChild("Quality"))

local player = Players.LocalPlayer

type Reach = { Big: number, Mid: number, Small: number, Far: number, Rail: number }
-- studs from the camera to the nearest edge of a chunk
local FANCY: Reach = { Big = 2600, Mid = 1400, Small = 800, Far = 1500, Rail = 1400 }
local LIGHT: Reach = { Big = 1500, Mid = 750, Small = 400, Far = 1500, Rail = 700 }
local YARD_RACING = 450 -- the yard hangs behind the first course's start line
local SLACK = 1.12 -- hidden this much further out than shown, so nothing flips back and forth
local SCAN_EVERY = 0.15
local JUMP = 150 -- the camera moved this far between frames: a cut, not a drive
local CALM, URGENT = 120, 500 -- parts to switch per frame; urgent = missing and close by
local CELL = 240 -- rails are switched in cells this wide

type Item = {
	kind: string,
	centre: Vector3,
	radius: number,
	size: number, -- how many parts, about
	shown: boolean,
	yard: boolean,
	away: number,
	folder: Instance?, -- a chunk...
	ready: boolean, -- ...that has all arrived
	parts: { BasePart }, -- ...or parts that stay and only turn invisible
}
type Root = { inst: Instance, items: { Item }, cells: { [string]: Item }, links: { RBXScriptConnection } }

local roots: { [Instance]: Root } = {}
local reach = FANCY
local playing = false
local extras: { Vector3 } = {} -- places the course intro is about to look at
local queue: { Item } = {}
local nextScan = 0

-- ============ what there is ============
local function newItem(kind: string, centre: Vector3, radius: number, yard: boolean): Item
	return { kind = kind, centre = centre, radius = radius, size = 0, shown = true, yard = yard, away = 0, folder = nil, ready = true, parts = {} }
end

local function addChunk(root: Root, folder: Instance, yard: boolean)
	local centre, radius = folder:GetAttribute("Centre"), folder:GetAttribute("Radius")
	if typeof(centre) ~= "Vector3" or type(radius) ~= "number" then
		return
	end
	for _, item in root.items do
		if item.folder == folder then
			return -- we put it back ourselves
		end
	end
	local item = newItem(folder.Name, centre, radius, yard)
	item.folder = folder
	item.ready = false
	item.size = (folder:GetAttribute("Count") :: number?) or 1
	table.insert(root.items, item)
	nextScan = 0
end

-- rails, loops and the yard's floor: solid, so they stay, but far ones needn't be drawn
local function addSolid(root: Root, part: Instance, yard: boolean)
	if not part:IsA("BasePart") or part.Transparency >= 1 then
		return
	end
	local kind = "Big"
	if part.Name == "Rail" then
		kind = "Rail"
	elseif not yard and part.Name:sub(1, 5) ~= "Road_" then
		return
	end
	local p = part.Position
	local at = Vector3.new(p.X // CELL, p.Y // CELL, p.Z // CELL)
	local key = ("%s %d %d %d"):format(kind, at.X, at.Y, at.Z)
	local cell = root.cells[key]
	if not cell then
		cell = newItem(kind, (at + Vector3.one / 2) * CELL, CELL * 0.87, yard)
		root.cells[key] = cell
		table.insert(root.items, cell)
	end
	table.insert(cell.parts, part)
	cell.size += 1
	if not cell.shown then
		part.LocalTransparencyModifier = 1
	end
end

-- The server is taking this away. It cannot see that we hold some of it back.
local function forget(inst: Instance)
	local root = roots[inst]
	if not root then
		return
	end
	roots[inst] = nil
	for _, link in root.links do
		link:Disconnect()
	end
	local held: { Instance } = {}
	for _, item in root.items do
		if item.folder and not item.shown then
			table.insert(held, item.folder)
		end
	end
	task.spawn(function() -- thousands of parts between them: a few at a time, or the game stalls
		local gone = 0
		for _, folder in held do
			for _, piece in folder:GetChildren() do
				piece:Destroy()
				gone += 1
				if gone % 40 == 0 then
					task.wait()
				end
			end
			folder:Destroy()
		end
	end)
end

local function addRoot(inst: Instance)
	local owner = inst.Parent
	if roots[inst] or not owner or not inst:IsDescendantOf(workspace) or inst:GetAttribute("Leaving") then
		return
	end
	local root: Root = { inst = inst, items = {}, cells = {}, links = {} }
	roots[inst] = root
	local yard = inst:GetAttribute("Yard") == true
	local function chunk(child: Instance)
		addChunk(root, child, yard)
	end
	local function solid(child: Instance)
		addSolid(root, child, yard)
	end
	table.insert(root.links, inst.ChildAdded:Connect(chunk))
	table.insert(root.links, owner.ChildAdded:Connect(solid))
	table.insert(root.links, inst:GetAttributeChangedSignal("Leaving"):Connect(function()
		forget(inst)
	end))
	table.insert(root.links, inst.AncestryChanged:Connect(function()
		if not inst:IsDescendantOf(workspace) then
			forget(inst)
		end
	end))
	for _, child in inst:GetChildren() do
		chunk(child)
	end
	for _, child in owner:GetChildren() do
		solid(child)
	end
end
CollectionService:GetInstanceAddedSignal("LodRoot"):Connect(addRoot)
for _, inst in CollectionService:GetTagged("LodRoot") do
	addRoot(inst)
end

-- ============ showing and hiding ============
local function switch(root: Root, item: Item)
	local show = not item.shown
	item.shown = show
	local folder = item.folder
	if folder then
		-- fails only if it was destroyed meanwhile; then there is nothing left to show
		local ok = pcall(function()
			(folder :: any).Parent = show and root.inst or nil
		end)
		if not ok then
			item.ready = false
			item.folder = nil
		end
		return
	end
	for _, part in item.parts do
		part.LocalTransparencyModifier = show and 0 or 1
	end
end

local owners: { [Item]: Root } = {} -- of what is in the queue

local function scan(eye: Vector3)
	table.clear(queue)
	table.clear(owners)
	for _, root in roots do
		for _, item in root.items do
			local folder = item.folder
			if folder and not item.ready then
				-- hiding half a chunk could lose the other half
				item.ready = #folder:GetDescendants() >= item.size
			end
			if not item.ready then
				continue
			end
			local away = (item.centre - eye).Magnitude
			for _, at in extras do
				away = math.min(away, (item.centre - at).Magnitude)
			end
			away -= item.radius
			local limit = (reach :: any)[item.kind] or reach.Big
			if item.yard and playing then
				limit = math.min(limit, YARD_RACING)
			end
			if item.shown then
				limit *= SLACK
			end
			item.away = away
			if (away < limit) ~= item.shown then
				table.insert(queue, item)
				owners[item] = root
			end
		end
	end
	-- last is done first: near things to show, then far things to hide
	table.sort(queue, function(a, b)
		if a.shown ~= b.shown then
			return a.shown
		end
		if a.shown then
			return a.away < b.away
		end
		return a.away > b.away
	end)
end

local lastEye = Vector3.zero
RunService.PreRender:Connect(function()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local eye = cam.CFrame.Position
	local now = os.clock()
	if now >= nextScan or (eye - lastEye).Magnitude > JUMP then
		nextScan = now + SCAN_EVERY
		scan(eye)
	end
	lastEye = eye

	local spent = 0
	while #queue > 0 do
		local item = queue[#queue]
		local urgent = not item.shown and item.away < reach.Small
		if spent > 0 and spent + item.size > (urgent and URGENT or CALM) then
			break
		end
		table.remove(queue)
		local root = owners[item]
		if root and roots[root.inst] == root then
			switch(root, item)
			spent += item.size
		end
	end
end)

Quality.watch(function(fancy)
	reach = fancy and FANCY or LIGHT
	nextScan = 0
end)

-- ============ the course intro ============
-- IntroCourse cuts to the finish, then to the loop or the middle, within two seconds of
-- arriving. Keep those places ready until the player sets off.
local seen: { [string]: boolean } = {}
local visit = 0
local function arrive()
	visit += 1
	local mine = visit
	extras = {}
	local id = Course.idOf(player)
	if not playing or seen[id] then
		return
	end
	local track = Course.waitFor(id, 20)
	local line = track and track:FindFirstChild("DrivingLine")
	local finish = track and track:FindFirstChild("FinishPad")
	if visit ~= mine or not line or not (finish and finish:IsA("BasePart")) then
		return
	end
	seen[id] = true
	local marks = line:GetChildren()
	table.sort(marks, function(a, b)
		return a.Name < b.Name
	end)
	local middle, lowest = marks[math.ceil(#marks / 2)], 0
	for _, mark in marks do
		if mark:IsA("Attachment") and mark.WorldCFrame.UpVector.Y < lowest then
			middle, lowest = mark, mark.WorldCFrame.UpVector.Y
		end
	end
	extras = { finish.Position }
	if middle and middle:IsA("Attachment") then
		table.insert(extras, middle.WorldPosition)
	end
	nextScan = 0
	task.delay(12, function()
		if visit == mine then
			extras = {}
		end
	end)
end
Bus.on("playMode", function(on: boolean)
	playing = on
	nextScan = 0
	arrive()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(arrive)
Bus.on("launch", function()
	extras = {}
end)
