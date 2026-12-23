--!strict
-- Light, fog and ground colours of the course we are on. Set on each player's own
-- machine, because players on different courses need different skies. In the yard it is
-- always the default course's morning.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Ground = require(Shared:WaitForChild("Ground"))
local Tracks = require(Shared:WaitForChild("Tracks"))

local player = Players.LocalPlayer
local racing = false

local function apply()
	local def = Tracks.byId[racing and Course.idOf(player) or Tracks.DEFAULT]
	local atmo = def.theme.atmosphere
	Lighting.ClockTime = atmo.clockTime
	Lighting.Ambient = atmo.ambient
	Lighting.OutdoorAmbient = atmo.outdoorAmbient
	Lighting.FogColor = atmo.fogColor
	Lighting.FogStart = atmo.fogStart
	Lighting.FogEnd = atmo.fogEnd
	Lighting.Brightness = atmo.brightness
	local a = Lighting:FindFirstChildOfClass("Atmosphere")
	if not a then
		a = Instance.new("Atmosphere")
		a.Parent = Lighting
	end
	a.Density = 0.32
	a.Haze = atmo.haze
	a.Color = atmo.atmoColor
	a.Decay = atmo.atmoDecay or Color3.fromRGB(106, 112, 125)

	local ground = Ground.byStyle[def.theme.propStyle] or Ground.byStyle.vale
	for material, color in ground.colors do
		workspace.Terrain:SetMaterialColor(material, color)
	end
	if ground.water then
		workspace.Terrain.WaterColor = ground.water
	end
end

Bus.on("playMode", function(active: boolean)
	racing = active
	apply()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(apply)
apply()
