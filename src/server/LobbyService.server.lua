--!strict
-- docs/14: lobby-first flow. Players spawn on foot in the Lobby; portals
-- enter play mode (kart at track), open garage/map, or tease multiplayer.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local LobbyGen = require(script.Parent:WaitForChild("LobbyGen"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")

local enterPlayRemote = Instance.new("RemoteEvent")
enterPlayRemote.Name = "EnterPlay"
enterPlayRemote.Parent = remotes
local exitToLobbyRemote = Instance.new("RemoteEvent")
exitToLobbyRemote.Name = "ExitToLobby"
exitToLobbyRemote.Parent = remotes
local lobbyUiRemote = Instance.new("RemoteEvent")
lobbyUiRemote.Name = "LobbyUi"
lobbyUiRemote.Parent = remotes

-- kart spawning is owned by KartService; we drive it over a bindable
local spawnKartBus = Instance.new("BindableEvent")
spawnKartBus.Name = "SpawnKartBus"
spawnKartBus.Parent = ServerStorage
local despawnKartBus = Instance.new("BindableEvent")
despawnKartBus.Name = "DespawnKartBus"
despawnKartBus.Parent = ServerStorage

-- build the lobby only if the place doesn't carry a hand-designed one
local lobby = workspace:FindFirstChild("Lobby") :: Folder?
if not lobby then
	lobby = LobbyGen.Build()
	;(lobby :: Folder).Parent = workspace
	print("[LobbyService] Lobby built — redesign it freely in Studio (keep anchor names)")
end
local lobbyFolder = lobby :: Folder

local inPlayMode: { [Player]: boolean } = {}

-- The kart has just been destroyed, but the player's client still controls the
-- character and may hold it in the old seat for a moment, which undoes a single
-- teleport. Repeat until they are actually standing in the yard.
local function teleportToLobby(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local spawnPlatform = lobbyFolder:FindFirstChild("SpawnPlatform") :: BasePart?
	if not (character and root and root:IsA("BasePart") and humanoid and spawnPlatform) then
		return
	end
	local target = spawnPlatform.CFrame * CFrame.new(0, 4, 0)
	local arrived = 0
	for _ = 1, 30 do
		if inPlayMode[player] or player.Character ~= character or humanoid.Health <= 0 then
			return -- already racing again, or respawning in the lobby anyway
		end
		if not humanoid.SeatPart and (root.Position - target.Position).Magnitude < 60 then
			arrived += 1
			if arrived >= 3 then -- stayed there: the client agrees
				return
			end
		else
			arrived = 0
			humanoid.Sit = false
			root.AssemblyLinearVelocity = Vector3.zero
			character:PivotTo(target)
		end
		task.wait(0.1)
	end
	warn(("[LobbyService] could not return %s to the lobby"):format(player.Name))
end

local function enterPlay(player: Player)
	if inPlayMode[player] then
		return
	end
	inPlayMode[player] = true
	spawnKartBus:Fire(player)
	lobbyUiRemote:FireClient(player, { action = "enteredPlay" })
end

-- a group race puts its racers in a rig without coming through here
spawnKartBus.Event:Connect(function(player: Player)
	inPlayMode[player] = true
end)

local function exitToLobby(player: Player)
	inPlayMode[player] = nil
	player:SetAttribute("InGroupRace", nil)
	despawnKartBus:Fire(player)
	lobbyUiRemote:FireClient(player, { action = "enteredLobby" })
	teleportToLobby(player)
end

-- The yard is walled in, but if somebody gets out anyway they come straight back.
local RESCUE_Y = LobbyGen.LOBBY_CF.Position.Y - 20
task.spawn(function()
	while true do
		task.wait(0.5)
		local spawnPlatform = lobbyFolder:FindFirstChild("SpawnPlatform") :: BasePart?
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local racing = inPlayMode[player] or player:GetAttribute("InGroupRace") or workspace:FindFirstChild(player.Name .. "_Kart")
			if spawnPlatform and character and root and root:IsA("BasePart") and not racing and root.Position.Y < RESCUE_Y then
				root.AssemblyLinearVelocity = Vector3.zero
				character:PivotTo(spawnPlatform.CFrame * CFrame.new(0, 4, 0))
			end
		end
	end
end)

-- portal touch wiring (by anchor name; survives full lobby redesigns)
local debounce: { [Player]: number } = {}
local function onPortalTouch(portalName: string, hit: BasePart)
	local character = hit.Parent
	local player = character and Players:GetPlayerFromCharacter(character :: Model)
	if not player then
		return
	end
	local now = os.clock()
	if (debounce[player] or 0) > now then
		return
	end
	debounce[player] = now + 1.5

	if portalName == "PlayPortal" then
		enterPlay(player)
	elseif portalName == "GaragePortal" then
		lobbyUiRemote:FireClient(player, { action = "openGarage" })
	elseif portalName == "MapBoard" then
		lobbyUiRemote:FireClient(player, { action = "openMap" })
	elseif portalName == "GadgetStand" then
		lobbyUiRemote:FireClient(player, { action = "openGadgets" })
	elseif portalName == "MultiplayerPortal" then
		lobbyUiRemote:FireClient(player, { action = "joinMpQueue" })
	end
end

for _, name in { "PlayPortal", "GaragePortal", "MapBoard", "MultiplayerPortal", "GadgetStand" } do
	task.spawn(function()
		local anchor = lobbyFolder:WaitForChild(name, 30)
		if anchor and anchor:IsA("BasePart") then
			anchor.Touched:Connect(function(hit)
				onPortalTouch(name, hit)
			end)
		else
			warn(("[LobbyService] Lobby anchor '%s' missing — that portal is dead until restored"):format(name))
		end
	end)
end

-- A new character always stands in the lobby (KartService drops the kart), so play
-- mode has to end too, or PLAY would stay a no-op and the race HUD would stick.
local function watchCharacter(player: Player)
	player.CharacterAdded:Connect(function()
		if inPlayMode[player] or player:GetAttribute("InGroupRace") then
			inPlayMode[player] = nil
			player:SetAttribute("InGroupRace", nil)
			lobbyUiRemote:FireClient(player, { action = "enteredLobby" })
		end
	end)
end
Players.PlayerAdded:Connect(watchCharacter)
for _, p in Players:GetPlayers() do
	watchCharacter(p)
end

enterPlayRemote.OnServerEvent:Connect(enterPlay)
exitToLobbyRemote.OnServerEvent:Connect(exitToLobby)

Players.PlayerRemoving:Connect(function(p)
	inPlayMode[p] = nil
	debounce[p] = nil
end)
