--!strict
-- Flames, landing dust and launch steam for another player's rig. Fitted the first time
-- that rig does something; it all hangs on the rig and goes when the rig goes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local K = require(Shared:WaitForChild("UIKit"))
local Tuning = require(Shared:WaitForChild("Tuning"))

local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

export type Show = { flames: { ParticleEmitter }, dust: ParticleEmitter, steam: ParticleEmitter, burnUntil: number, burning: boolean }

local RigShow = {}

-- the last is a pad's or a gadget's, as in DriveFx
local COLORS: { [number]: ColorSequence } = { [0] = ColorSequence.new(Color3.fromRGB(255, 160, 60)) }
for i, color in Tuning.DriftColors do
	COLORS[i] = ColorSequence.new(color)
end

local function puffs(at: Attachment, spread: Vector2, size: number, clear: number): ParticleEmitter
	return K.new("ParticleEmitter", {
		Enabled = false,
		Texture = SMOKE,
		EmissionDirection = Enum.NormalId.Back,
		Speed = NumberRange.new(10, 22),
		SpreadAngle = spread,
		Drag = 2.5,
		Lifetime = NumberRange.new(0.3, 0.6),
		Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new(size * 0.35, size),
		Transparency = NumberSequence.new(clear, 1),
		Color = ColorSequence.new(K.CREAM),
		LightInfluence = 1,
	}, at) :: ParticleEmitter
end

-- `root` is the middle of the rig, 3.5 studs over the road
function RigShow.fit(root: BasePart): Show
	local flames: { ParticleEmitter } = {}
	for i, x in { -1.5, 1.5 } do
		flames[i] = K.new("ParticleEmitter", {
			Enabled = false,
			Texture = FIRE,
			EmissionDirection = Enum.NormalId.Back,
			Speed = NumberRange.new(8, 16),
			SpreadAngle = Vector2.new(9, 9),
			Lifetime = NumberRange.new(0.12, 0.24),
			Size = NumberSequence.new(1.9, 0.2),
			Transparency = NumberSequence.new(0.25, 1),
			LightEmission = 0.6,
			LightInfluence = 0,
			Brightness = 1.4,
			LockedToPart = true,
			Rate = 30,
		}, K.new("Attachment", { Position = Vector3.new(x, -0.9, 5.4) }, root))
	end
	return {
		flames = flames,
		dust = puffs(K.new("Attachment", { Position = Vector3.new(0, -2.9, 0) }, root), Vector2.new(180, 8), 2.6, 0.55),
		steam = puffs(K.new("Attachment", { Position = Vector3.new(0, -1, 6) }, root), Vector2.new(60, 22), 5, 0.55),
		burnUntil = 0,
		burning = false,
	}
end

function RigShow.burn(show: Show, stage: number, seconds: number)
	for _, e in show.flames do
		e.Color = COLORS[stage] or COLORS[0]
		e.Enabled = true
	end
	show.burnUntil, show.burning = os.clock() + seconds, true
end
function RigShow.cool(show: Show)
	show.burning = false
	for _, e in show.flames do
		e.Enabled = false
	end
end

return RigShow
