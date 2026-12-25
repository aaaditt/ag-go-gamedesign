--!strict
-- The Works yard: the walk-around lobby. Runs ONCE; if a Lobby exists in the
-- saved place (hand-designed) it is never touched. Scripts only need the named
-- anchor parts: SpawnPlatform, PlayPortal, GaragePortal, MultiplayerPortal,
-- MapBoard, GadgetStand. Nicer with, but fine without: HomeBay, ShowRig, Marquee, JobsBoard,
-- TopBoard, BellLever, Bell. Whatever scripts look up in here by name must be solid, touchable
-- or listed in NAMED: the rest goes into chunks that clients put away while racing.
--
-- This file lays the ground, the edge and the gates. LobbyWorks is the building behind
-- them, LobbyFair is what stands on the plaza, LobbyDeck is the lookout deck beside it and
-- LobbyRun the marble run over that. Budget: 1,400 parts and 10 PointLights, and 900 and 4 for the last two.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tracks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tracks"))
local Kit = require(script.Parent:WaitForChild("LobbyKit"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))
local Works = require(script.Parent:WaitForChild("LobbyWorks"))
local Fair = require(script.Parent:WaitForChild("LobbyFair"))
local Deck = require(script.Parent:WaitForChild("LobbyDeck"))
local Run = require(script.Parent:WaitForChild("LobbyRun"))

local part, solid, drum = Kit.part, Kit.solid, Kit.drum
local M = Enum.Material
local v = Vector3.new
local at = CFrame.new
local WALL_TOP = 75 -- higher than any toy can throw you

local NAMED = { Marquee = true, BellLever = true, Bell = true, Airship = true, ShowRig = true, Turntable = true, HomeBay = true }

local LobbyGen = {}

-- unseen, so nobody can fall or be thrown off
local function wall(lobby: Folder, size: Vector3, cf: CFrame)
	local w = solid(lobby, "Wall", size, cf, Kit.INK)
	w.Transparency = 1
	w.CanQuery = false -- the camera may look through
	w.CastShadow = false
end

local function ground(lobby: Folder)
	drum(lobby, "PlazaFloor", v(0, -6, 0), 6, 150, Color3.fromRGB(158, 146, 138), M.Cobblestone, true)
	drum(lobby, "Rim", v(0, -4.5, 0), 3, 154, Kit.BRASS, M.Metal, true)
	drum(lobby, "Under", v(0, -22, 0), 16, 116, Kit.INK, M.Metal)
	drum(lobby, "Under", v(0, -40, 0), 18, 70, Kit.IRON, M.Metal)
	drum(lobby, "Under", v(0, -54, 0), 14, 26, Kit.BRASS, M.Metal)

	-- paving, each layer a little prouder than the last so they never flicker
	drum(lobby, "PavingEdge", v(0, 0, 0), 0.08, 108, Kit.BRASS, M.Metal)
	drum(lobby, "Paving", v(0, 0, 0), 0.14, 106, Color3.fromRGB(186, 122, 92), M.Brick)
	drum(lobby, "PavingEdge", v(0, 0, 0), 0.2, 50, Kit.BRASS, M.Metal)
	drum(lobby, "Paving", v(0, 0, 0), 0.26, 48, Kit.STONE, M.Limestone)
	part(lobby, "AvenueEdge", v(15.4, 0.32, 104), at(0, 0.16, -3), Kit.BRASS, M.Metal)
	part(lobby, "Avenue", v(14, 0.38, 104), at(0, 0.19, -3), Kit.WOOD, M.WoodPlanks)
	for i = 0, 4 do -- arrows to the race gate
		for _, s in { -1, 1 } do
			local arm = at(s * 1.9, 0.4, 26 - i * 15) * CFrame.Angles(0, math.rad(-s * 40), 0)
			part(lobby, "Arrow", v(5.6, 0.1, 1.5), arm, Kit.CORAL, M.SmoothPlastic)
		end
	end
end

local function edge(lobby: Folder, anchor: BasePart)
	local LAMP_TOP = 17
	local function lampAt(k: number): Vector3
		return (CFrame.Angles(0, math.rad(22.5 + k * 45), 0) * at(0, LAMP_TOP, 70)).Position
	end
	for k = 0, 31 do
		local a = CFrame.Angles(0, math.rad(k * 11.25), 0)
		-- 15 to 17 lead through the Works to the balcony, 11 down to the lookout deck
		if (k < 15 or k > 17) and k ~= Deck.DOOR then
			solid(lobby, "Rail", v(14.6, 0.8, 1), a * at(0, 4.4, 73), Kit.BRASS, M.Metal)
			part(lobby, "Kerb", v(14.6, 1, 1.4), a * at(0, 0.5, 73), Kit.STONE, M.Limestone)
			local guard = part(lobby, "Guard", v(14.6, 3.4, 0.3), a * at(0, 2.6, 73), Kit.CREAM, M.Glass)
			guard.Transparency = 0.8
			solid(lobby, "Post", v(1.2, 5.4, 1.2), a * at(7.2, 2.7, 73), Kit.INK, M.Metal)
			wall(lobby, v(14.8, WALL_TOP, 1), a * at(0, WALL_TOP / 2, 73.6))
		end
	end
	for k = 0, 7 do
		local top = lampAt(k)
		local foot = v(top.X, 0, top.Z)
		drum(lobby, "LampFoot", foot, 1.6, 2.6, Kit.BRASS, M.Metal, true)
		drum(lobby, "LampPost", foot, 15, 0.9, Kit.INK, M.Metal, true)
		local bulb = part(lobby, "Lamp", Vector3.one * 2.6, at(foot + v(0, 16.2, 0)), Kit.GLOW, M.Neon, Kit.BALL)
		drum(lobby, "LampCap", foot + v(0, 17.2, 0), 0.7, 3, Kit.INK, M.Metal)
		if k < 2 or k > 5 then -- the front half is lit by the Works
			Kit.light(bulb, 32, 1)
		end
		if k ~= 3 then -- 3 to 4 would cross the Works
			Kit.rope(anchor, top, lampAt(k + 1), 4, 13, k % 2 == 0 and "lamps" or "flags")
		end
	end

	-- the Works and its balcony: close the corners, and the air above the bridge
	for _, s in { -1, 1 } do
		wall(lobby, v(1, WALL_TOP, 8), at(s * 22, WALL_TOP / 2, -73))
		wall(lobby, v(1, 30, 8), at(s * 13.6, 15, -101.4))
	end
	wall(lobby, v(44, WALL_TOP - 28, 1), at(0, 28 + (WALL_TOP - 28) / 2, -75))
	wall(lobby, v(28, 30, 1), at(0, 15, -105.2))
end

-- Two pillars, a sign and a glowing doorway. The doorway carries the anchor's name.
local function gateway(lobby: Folder, cf: CFrame, name: string, words: string, under: string, color: Color3, big: number)
	local half = 8.5 * big
	local signY, signW, signH = 18 * big + 3, 21 * big, 6.4 * big
	for _, s in { -1, 1 } do
		local foot = (cf * at(s * half, 0, 0)).Position
		solid(lobby, "GateFoot", v(5, 2.4, 5), cf * at(s * half, 1.2, 0), Kit.STONE, M.Limestone)
		drum(lobby, "GatePillar", foot, 18 * big, 3.2, color, M.Metal, true)
		for _, y in { 5, 11 } do
			drum(lobby, "GateBand", foot + v(0, y * big, 0), 0.8, 3.8, Kit.BRASS, M.Metal)
		end
		part(lobby, "GateLamp", Vector3.one * 2.4, cf * at(s * (signW / 2 + 0.4), signY + signH / 2 + 1, 0), Kit.GLOW, M.Neon, Kit.BALL)
	end
	part(lobby, "GateBeam", v(half * 2 + 4, 1.6, 2.6), cf * at(0, 16.6 * big, 0), Kit.INK, M.Metal)
	local sign = part(lobby, "GateSign", v(signW, signH, 1.6), cf * at(0, signY, 0), Kit.INK, M.Metal)
	Kit.label(sign, Enum.NormalId.Back, words, Kit.CREAM, under)
	Kit.label(sign, Enum.NormalId.Front, words, Kit.CREAM, under)
	part(lobby, "SignTrim", v(signW + 1.4, signH + 1.4, 1.2), cf * at(0, signY, 0), color, M.Metal)
	local bulbs = math.floor(signW / 2.6)
	for i = 0, bulbs do
		part(lobby, "SignBulb", Vector3.one * 0.7, cf * at((i / bulbs - 0.5) * signW, signY - signH / 2 - 0.4, 1), Kit.GLOW, M.Neon, Kit.BALL)
	end
	part(lobby, "GateStep", v(half * 2 - 3, 0.5, 5), cf * at(0, 0.25, 0), Kit.BRASS, M.DiamondPlate)

	local door = part(lobby, name, v(half * 2 - 3, 15.4 * big, 1.6), cf * at(0, 8 * big, 0), color, M.Neon)
	door.Transparency = 0.55
	door.CanTouch = true
	door.CastShadow = false
	local motes = Kit.steam(door, 5, 2, 3)
	motes.Name = "Motes"
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(Kit.CREAM)
	motes.Size = NumberSequence.new(0.7, 0)
	motes.EmissionDirection = Enum.NormalId.Back
	return door
end

function LobbyGen.Build(): Folder
	local lobby = Instance.new("Folder")
	lobby.Name = "Lobby"

	-- holds the ropes' attachments, so they can use the same coordinates as the parts
	local anchor = part(lobby, "RopeAnchor", Vector3.one, CFrame.identity, Kit.INK)
	anchor.Transparency = 1

	ground(lobby)
	edge(lobby, anchor)

	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "SpawnPlatform"
	spawnLoc.Size = v(12, 1, 10)
	spawnLoc.CFrame = Kit.LOBBY_CF * at(0, 0.3, 44) -- faces the race gate
	spawnLoc.Anchored = true
	spawnLoc.Neutral = true
	spawnLoc.Duration = 0
	spawnLoc.Color = Kit.TEAL
	spawnLoc.Material = M.DiamondPlate
	spawnLoc.TopSurface = Enum.SurfaceType.Smooth
	spawnLoc.Parent = lobby
	part(lobby, "SpawnTrim", v(13, 0.9, 11), at(0, 0.25, 44), Kit.BRASS, M.Metal)

	-- all three gates face the spawn, clear of the panels at the screen's edges
	local race = gateway(lobby, at(0, 0, -56), "PlayPortal", "RACE", "Walk in to start", Kit.CORAL, 1.2)
	Kit.light(race, 30, 1.4)
	gateway(lobby, at(-38, 0, -42) * CFrame.Angles(0, math.rad(24), 0), "GaragePortal", "WORKSHOP", "Build your rig", Kit.BRASS, 1)
	gateway(lobby, at(38, 0, -42) * CFrame.Angles(0, math.rad(-24), 0), "MultiplayerPortal", "GROUP RACE", "Slower rigs get a lift", Kit.TEAL, 1)

	Works.build(lobby, Tracks.byId[Tracks.DEFAULT].name)
	Fair.build(lobby, anchor)
	Run.build(lobby)
	Deck.build(lobby)

	local trim = Instance.new("Folder")
	for _, thing in lobby:GetChildren() do
		local loose = thing:IsA("Model") or (thing:IsA("BasePart") and not thing.CanCollide and not thing.CanTouch)
		if loose and not NAMED[thing.Name] then
			thing.Parent = trim
		end
	end
	local root = LodChunks.root(lobby, "Trim")
	root:SetAttribute("Yard", true)
	LodChunks.split(root, trim, 1.4, 5)
	return lobby
end

LobbyGen.LOBBY_CF = Kit.LOBBY_CF
LobbyGen.BAYS = Fair.BAYS

return LobbyGen
