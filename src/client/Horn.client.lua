--!strict
-- H honks. Everyone near the rig hears it.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Config = require(Shared:WaitForChild("GameConfig"))
local honkRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Honk") :: RemoteEvent

local function honk()
	honkRemote:FireServer()
end
Bus.on("horn", honk)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and (input.KeyCode == Enum.KeyCode.H or input.KeyCode == Enum.KeyCode.ButtonL1) then
		honk()
	end
end)

honkRemote.OnClientEvent:Connect(function(who: Player)
	local kart = who and workspace:FindFirstChild(who.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if not chassis then
		return
	end
	local old = chassis:FindFirstChild("Horn")
	if old then -- one horn per rig, however fast it is pressed
		old:Destroy()
	end
	local s = Instance.new("Sound")
	s.Name = "Horn"
	s.SoundId = "rbxassetid://" .. tostring(Config.horn[1])
	s.Volume = Config.horn[2]
	s.RollOffMinDistance, s.RollOffMaxDistance = 30, 260
	s.SoundGroup = SoundService:FindFirstChild("Effects") :: SoundGroup?
	s.Parent = chassis
	s:Play()
	Debris:AddItem(s, 4)
end)
