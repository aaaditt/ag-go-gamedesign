--!strict
-- In-race mechanics that need the local rig: picking up cogs and crates
-- (proximity, then the server validates) and judging gates (pass/miss).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bus = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClientBus"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local collectRemote = remotes:WaitForChild("CollectProp") :: RemoteEvent

local mode: string? = nil
local racing = false
local judgedGates: { [number]: boolean } = {}
local reported: { [Instance]: number } = {}

Bus.on("challenge", function(def)
	mode = def.mode
end)
Bus.on("launch", function()
	racing = true
	table.clear(reported)
	table.clear(judgedGates)
end)
Bus.on("reset", function()
	racing = false
	table.clear(judgedGates)
end)

RunService.Heartbeat:Connect(function()
	if not racing then
		return
	end
	local kart = workspace:FindFirstChild(player.Name .. "_Kart")
	local chassis = kart and kart:FindFirstChild("Chassis")
	if not (chassis and chassis:IsA("BasePart")) then
		return
	end
	local props = workspace:FindFirstChild("ModeProps")
	if not props then
		return
	end

	-- cogs and crates: feedback is instant here, the server confirms
	for _, prop in props:GetChildren() do
		local kind = prop.Name:match("^(%a+)_")
		if not prop:IsA("PVInstance") or kind ~= "Cog" and kind ~= "Crate" then
			continue
		end
		local at = prop:GetPivot().Position
		prop:PivotTo(CFrame.new(at) * CFrame.Angles(0, os.clock() * 2.2, 0))
		local face = (prop:IsA("Model") and prop.PrimaryPart or prop) :: BasePart
		local pieces: { Instance } = prop:IsA("Model") and prop:GetChildren() or { prop }
		if face.Transparency < 0.5 and (reported[prop] or 0) < os.clock() and (chassis.Position - at).Magnitude < 9.5 then
			reported[prop] = os.clock() + 2
			local function veil(amount: number)
				for _, piece in pieces do
					(piece :: BasePart).LocalTransparencyModifier = amount
				end
			end
			veil(1)
			task.delay(2, veil, 0)
			collectRemote:FireServer(prop.Name)
			Bus.fire(kind == "Cog" and "cog" or "crate")
		end
	end

	if mode == "GateRun" then
		local kartVel = chassis.AssemblyLinearVelocity
		for _, marker in props:GetChildren() do
			if marker.Name:sub(1, 5) == "Gate_" and marker:IsA("BasePart") then
				local idx = marker:GetAttribute("GateIndex") :: number?
				if not idx or judgedGates[idx] then
					continue
				end
				local toGate = marker.Position - chassis.Position
				local halfWidth = (marker:GetAttribute("HalfWidth") :: number?) or 7
				-- judge when the kart is passing the gate's plane (close in Z-along-velocity)
				local along = kartVel.Magnitude > 1 and toGate:Dot(kartVel.Unit) or toGate.Magnitude
				if along < 0 and toGate.Magnitude < 60 then
					-- gate is now behind us: pass if we went through the opening
					local lateralDist = (Vector3.new(toGate.X, 0, toGate.Z)
						- (kartVel.Magnitude > 1 and kartVel.Unit * toGate:Dot(kartVel.Unit) or Vector3.zero)).Magnitude
					judgedGates[idx] = true
					if toGate.Magnitude < halfWidth + 4 or lateralDist <= halfWidth then
						Bus.fire("gatePassed", idx)
					else
						Bus.fire("gateMissed", idx)
					end
				end
			end
		end
	end
end)
