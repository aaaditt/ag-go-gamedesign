--!strict
-- The yard shows off what people have built: everybody's rig stands in a bay with their
-- name on it, and the turntable carries the last Grand Race winner's. Also the horn,
-- and noticing friends.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local KartModel = require(Shared:WaitForChild("KartModel"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local LobbyGen = require(script.Parent:WaitForChild("LobbyGen"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local lobby = workspace:WaitForChild("Lobby")

local BAYS = LobbyGen.BAYS -- nearest the race gate first, clear of the gates and boards

local function rigOf(player: Player): any
	local ok, cards = pcall(function()
		return HttpService:JSONDecode(player:GetAttribute("CardsJson") :: string)
	end)
	return ok and cards[(player:GetAttribute("ActiveCard") :: number?) or 1] or nil
end

local function rigModel(name: string, player: Player, card: any, at: CFrame, winner: boolean): Model
	local levels: any = nil
	pcall(function()
		levels = HttpService:JSONDecode(player:GetAttribute("OwnedJson") :: string)
	end)
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Chassis"
	root.Size = Vector3.new(6, 2, 9)
	root.Anchored = true
	root.CanCollide = false
	root.CFrame = at
	root.Parent = model
	model.PrimaryPart = root
	KartModel.Build(model, root, {
		loadout = card.loadout,
		paint = Rivals.paintColor(card.paint),
		driver = winner,
		detail = winner,
		levels = levels,
		who = player.Name,
		mask = player:GetAttribute("MaskId") :: string?,
		finish = player:GetAttribute("MaskFinish") :: string?,
		topper = player:GetAttribute("TopperId") :: string?,
	}, false)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			LodChunks.trimShadow(p, 2.6) -- eight rigs of a hundred parts each: only their bodies cast
		end
	end
	return model
end

-- a name over a rig, with a smaller line under it
local function sign(model: Model, name: string, under: string, up: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(13, 3.6)
	gui.StudsOffsetWorldSpace = Vector3.new(0, up, 0)
	gui.MaxDistance = 90
	gui.LightInfluence = 0
	local function line(words: string, color: Color3, top: number, height: number)
		local t = Instance.new("TextLabel")
		t.Position = UDim2.fromScale(0, top)
		t.Size = UDim2.fromScale(1, height)
		t.BackgroundTransparency = 1
		t.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
		t.TextScaled = true
		t.TextColor3 = color
		t.TextStrokeColor3 = Color3.fromRGB(24, 32, 52)
		t.TextStrokeTransparency = 0.3
		t.Text = words
		t.Parent = gui
	end
	line(name, Color3.fromRGB(255, 244, 220), 0, 0.56)
	line(under, Color3.fromRGB(246, 188, 72), 0.56, 0.42)
	gui.Adornee = model.PrimaryPart
	gui.Parent = model
end

local function standing(player: Player): string
	local stars = (player:GetAttribute("TotalStars") :: number?) or 0
	local title = player:GetAttribute("RankTitle")
	if type(title) == "string" and title ~= "" then
		return ("%s  ★ %d"):format(title, stars)
	end
	return ("★ %d"):format(stars)
end

-- ============ bays ============
local bays: { [Player]: number } = {}
local parked: { [Player]: Model } = {}
local redrawing: { [Player]: boolean } = {}

local function park(player: Player)
	if redrawing[player] then
		return
	end
	redrawing[player] = true
	task.delay(0.5, function() -- several changes at once draw one rig
		redrawing[player] = nil
		local bay, card = bays[player], rigOf(player)
		if not (player.Parent and bay and card) then
			return
		end
		if parked[player] then
			parked[player]:Destroy()
		end
		local model = rigModel("Rig_" .. player.Name, player, card, LobbyGen.LOBBY_CF * BAYS[bay], false)
		sign(model, player.DisplayName, standing(player), 5.4)
		model.Parent = lobby
		parked[player] = model
	end)
end

local function arrive(player: Player)
	for i = 1, #BAYS do
		local free = true
		for _, taken in bays do
			free = free and taken ~= i
		end
		if free then
			bays[player] = i
			break
		end
	end
	for _, attr in { "CardsJson", "ActiveCard", "OwnedJson", "TotalStars", "RankTitle", "TopperId" } do
		player:GetAttributeChangedSignal(attr):Connect(function()
			park(player)
		end)
	end
	park(player)
end

-- ============ friends ============
local function lookForFriends()
	local all = Players:GetPlayers()
	for _, player in all do
		local here = false
		for _, other in all do
			if other ~= player and not here then
				local ok, yes = pcall(player.IsFriendsWithAsync, player, other.UserId)
				here = ok and yes
			end
		end
		if player.Parent then
			player:SetAttribute("FriendHere", here or nil)
		end
	end
end

Players.PlayerAdded:Connect(function(player)
	arrive(player)
	lookForFriends()
end)
for _, player in Players:GetPlayers() do
	arrive(player)
end
task.spawn(lookForFriends)
Players.PlayerRemoving:Connect(function(player)
	bays[player] = nil
	if parked[player] then
		parked[player]:Destroy()
		parked[player] = nil
	end
	task.delay(1, lookForFriends)
end)

-- ============ the turntable ============
local milestoneBus = ServerStorage:WaitForChild("MilestoneBus") :: BindableEvent
milestoneBus.Event:Connect(function(player: Player, kind: string)
	local old, card = lobby:FindFirstChild("ShowRig"), rigOf(player)
	if kind ~= "win" or not (old and old:IsA("Model") and card) then
		return
	end
	local model = rigModel("ShowRig", player, card, old:GetPivot(), true)
	model:SetAttribute("SpinAxis", Vector3.yAxis)
	model:SetAttribute("SpinSpeed", 0.4)
	sign(model, player.DisplayName, standing(player), 7)
	old:Destroy()
	model.Parent = lobby
	CollectionService:AddTag(model, "Spinner")
end)

-- ============ the horn ============
local honkRemote = Instance.new("RemoteEvent")
honkRemote.Name = "Honk"
honkRemote.Parent = remotes
local lastHonk: { [Player]: number } = {}
honkRemote.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if now - (lastHonk[player] or 0) < 0.7 or not workspace:FindFirstChild(player.Name .. "_Kart") then
		return
	end
	lastHonk[player] = now
	honkRemote:FireAllClients(player)
end)
Players.PlayerRemoving:Connect(function(player)
	lastHonk[player] = nil
end)
