--!strict
-- H honks. Everyone near the rig hears it. Some prize paints bring a horn of their own.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Config = require(Shared:WaitForChild("GameConfig"))
local Rivals = require(Shared:WaitForChild("Rivals"))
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
	local prize = Rivals.prizeOf(who)
	local special = prize and prize.horn and Config.horns[prize.horn] or nil
	local s = Instance.new("Sound")
	s.Name = "Horn"
	s.SoundId = "rbxassetid://" .. tostring(special and special.id or Config.horn[1])
	s.Volume = special and special.volume * 0.6 or Config.horn[2]
	s.RollOffMinDistance, s.RollOffMaxDistance = 30, 260
	s.SoundGroup = SoundService:FindFirstChild("Hits", true) :: SoundGroup? -- the limited group
	s.Parent = chassis
	Debris:AddItem(s, 5)
	if not special then
		s:Play()
		return
	end
	local till = os.clock() + 2 -- the first time, it may still be on its way
	while not s.IsLoaded and os.clock() < till do
		task.wait()
	end
	local began = os.clock()
	for _, note in special.notes do
		task.wait(math.max(began + note[1] - os.clock(), 0))
		if not s.Parent then
			return -- pressed again
		end
		s.PlaybackSpeed = note[2]
		s.TimePosition = 0
		s:Play()
		task.wait(note[3])
		s:Stop()
	end
end)
