--!strict
-- Light, sky, air and ground colours of the course we are on. Set on each player's own
-- machine, because players on different courses need different skies. The yard has a
-- clear morning of its own. Weather.client adds what falls from the sky.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Ground = require(Shared:WaitForChild("Ground"))
local Quality = require(Shared:WaitForChild("Quality"))
local Tracks = require(Shared:WaitForChild("Tracks"))

local player = Players.LocalPlayer
local terrain = workspace.Terrain

local rgb = Color3.fromRGB
local YARD: Tracks.Atmosphere = {
	clockTime = 9.2,
	brightness = 2.8,
	sunTint = rgb(20, 14, 4),
	ambient = rgb(108, 108, 116),
	outdoorAmbient = rgb(146, 146, 152),
	exposure = 0.05,
	shadowSoftness = 0.25,
	density = 0.24,
	clearTo = 250,
	blend = 0.2,
	haze = 0.9,
	glare = 0.2,
	airColor = rgb(214, 228, 242),
	airDecay = rgb(150, 176, 206),
	cloudCover = 0.5,
	cloudDensity = 0.2,
	cloudColor = rgb(255, 252, 246),
	wind = Vector3.new(7, 0, 4),
	stars = 0,
	sunSize = 14,
	moonSize = 0,
	bloom = 0.35,
	bloomThreshold = 1.6,
	sunRays = 0.07,
	saturation = 0.1,
	contrast = 0.07,
	tint = rgb(255, 252, 246),
}

-- ============ the effects this script owns ============
-- The place file may already hold some of these; use that one instead of stacking a second.
local function own(class: string, parent: Instance): any
	local found = parent:FindFirstChildOfClass(class)
	if found then
		return found
	end
	local made = Instance.new(class :: any) :: Instance
	made.Parent = parent
	return made
end

local air = own("Atmosphere", Lighting) :: Atmosphere
local sky = own("Sky", Lighting) :: Sky
local clouds = own("Clouds", terrain) :: Clouds
local bloom = own("BloomEffect", Lighting) :: BloomEffect
local rays = own("SunRaysEffect", Lighting) :: SunRaysEffect
local depth = own("DepthOfFieldEffect", Lighting) :: DepthOfFieldEffect
local tonemap = own("ColorGradingEffect", Lighting) :: ColorGradingEffect
tonemap.TonemapperPreset = Enum.TonemapperPreset.Default
-- by name: other scripts may flash the screen with a ColorCorrection of their own
local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "WorldGrade"
grade.Parent = Lighting

sky.CelestialBodiesShown = true
bloom.Size = 26
rays.Spread = 0.7
-- only ever on in the yard, and only on what is far away
depth.NearIntensity = 0
depth.FarIntensity = 0.14
depth.FocusDistance = 40
depth.InFocusRadius = 70
Lighting.GlobalShadows = true
Lighting.PrioritizeLightingQuality = false -- a racer needs to see far before it needs fine shading
Lighting.EnvironmentDiffuseScale = 0.3
Lighting.EnvironmentSpecularScale = 0.7 -- brass and iron need something to reflect
pcall(function()
	terrain.GrassLength = 0.5
end)

-- ============ showing a look ============
local racing = false
local fancy = false
local current: Tracks.Atmosphere? = nil
local turn = 0

local function applyQuality()
	local look = current or YARD
	rays.Enabled = fancy and look.sunRays > 0
	depth.Enabled = fancy and look == YARD
	Lighting.GlobalShadows = fancy
	-- crisp shadows and lamps that light things; the soft, cheaper look where they'd cost too much
	Lighting.LightingStyle = fancy and Enum.LightingStyle.Realistic or Enum.LightingStyle.Soft
	pcall(function() -- grass blades: some clients may not let scripts switch them
		terrain.Decoration = fancy
	end)
end

local function set(look: Tracks.Atmosphere, style: string)
	Lighting.ClockTime = look.clockTime
	Lighting.Brightness = look.brightness
	Lighting.ColorShift_Top = look.sunTint
	Lighting.Ambient = look.ambient
	Lighting.OutdoorAmbient = look.outdoorAmbient
	Lighting.ShadowSoftness = look.shadowSoftness
	air.Density = look.density
	air.StartDistance = look.clearTo
	air.Offset = look.blend
	air.Haze = look.haze
	air.Glare = look.glare
	air.Color = look.airColor
	air.Decay = look.airDecay
	clouds.Cover = look.cloudCover
	clouds.Density = look.cloudDensity
	clouds.Color = look.cloudColor
	workspace.GlobalWind = look.wind
	sky.StarCount = look.stars
	sky.SunAngularSize = look.sunSize
	sky.MoonAngularSize = look.moonSize
	bloom.Intensity = look.bloom
	bloom.Threshold = look.bloomThreshold
	rays.Intensity = look.sunRays
	grade.Saturation = look.saturation
	grade.Contrast = look.contrast
	grade.TintColor = look.tint

	local ground = Ground.byStyle[style] or Ground.byStyle.vale
	for material, color in ground.colors do
		terrain:SetMaterialColor(material, color)
	end
	local water = ground.water
	if water then
		terrain.WaterColor = water.color
		terrain.WaterTransparency = water.clear
		terrain.WaterReflectance = water.shine
		terrain.WaterWaveSize = water.waves
		terrain.WaterWaveSpeed = water.waveSpeed
	end
end

local DARK = TweenInfo.new(0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
local LIGHT = TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)

-- Fades through dark: sliding the clock from night to morning would race the sun across
-- the sky, and the ground changes colour all at once anyway.
local function refresh()
	local look, style, ground = YARD, "yard", "vale" -- the yard floats above the default course
	if racing then
		local def = Tracks.byId[Course.idOf(player)] or Tracks.byId[Tracks.DEFAULT]
		look, style, ground = def.theme.atmosphere, def.theme.propStyle, def.theme.propStyle
	end
	if look == current then
		return
	end
	local first = current == nil
	current = look
	turn += 1
	local mine = turn
	if not first then
		-- Transitions closes its shutters over most changes; swap the sky behind them
		task.wait()
		while player:GetAttribute("Covered") == "closing" do
			task.wait()
		end
		if turn ~= mine then
			return
		end
	end
	local hidden = player:GetAttribute("Covered") ~= nil
	if not first and not hidden then
		TweenService:Create(Lighting, DARK, { ExposureCompensation = -4 }):Play()
		task.wait(DARK.Time)
		if turn ~= mine then
			return -- changed again meanwhile; the newer call finishes the fade
		end
	end
	set(look, ground)
	applyQuality()
	Lighting:SetAttribute("Weather", style) -- Weather.client follows this
	if hidden then
		Lighting.ExposureCompensation = look.exposure
	else
		TweenService:Create(Lighting, LIGHT, { ExposureCompensation = look.exposure }):Play()
	end
end

Bus.on("playMode", function(active: boolean)
	racing = active
	refresh()
end)
player:GetAttributeChangedSignal("CourseId"):Connect(refresh)
refresh()
Quality.watch(function(now)
	fancy = now
	applyQuality()
end)
