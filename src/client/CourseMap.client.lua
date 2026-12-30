--!strict
-- Choosing a course, in two views: PICTURES, a card for each of the twelve, a column to a
-- world; and MAP, one drawn landscape from the Vale to the Reef with a trail through them all.
-- Tap a course: the sheet beside it shows its picture and says what is wild about it. The
-- ticket below holds its six ways to race; pick one, and RACE goes there.
-- Each view is built once, when it is first wanted; after that only stars, locks and markers
-- change.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tracks = require(Shared:WaitForChild("Tracks"))
local Challenges = require(Shared:WaitForChild("Challenges"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local Course = require(Shared:WaitForChild("Course"))
local Goals = require(Shared:WaitForChild("Goals"))
local K = require(Shared:WaitForChild("UIKit"))
local CoursePreview = require(script.Parent:WaitForChild("CoursePreview"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local selectTrackRemote = remotes:WaitForChild("SelectTrack") :: RemoteEvent
local enterPlayRemote = remotes:WaitForChild("EnterPlay") :: RemoteEvent

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- ============ shell: 1340 x 636 ============
-- A phone is short, not narrow: this much wider still shows at the same size there.
local W, H = 1340, 636
local MAP_Y, MAP_W, MAP_H = 64, 1010, 404
local LAND_W = MAP_W / #Tracks.WORLDS
local ART_W = 310 -- the width the lands are drawn at
local gui = K.screen("CourseMap", 20)
-- larger than the screen, so it also covers the strip beside Roblox's top bar
local shade = K.new("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 500, 1, 500), BackgroundColor3 = rgb(20, 26, 44), Text = "", AutoButtonColor = false, Selectable = false, Visible = false }, gui) :: TextButton
local panel = K.frame(shade, UDim2.fromOffset(W, H), UDim2.fromScale(0.5, 0.5))
panel.AnchorPoint = Vector2.new(0.5, 0.5)
K.fitIn(panel, W + 28, H + 16)

K.sign(panel, "COURSES", UDim2.fromOffset(188, 50), UDim2.fromOffset(0, 2), K.TEAL)
local starPlate = K.frame(panel, UDim2.fromOffset(102, 46), UDim2.fromOffset(200, 4), K.INK, 23)
K.edge(starPlate, 2)
local starText = K.text(starPlate, "", 27, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Center })
local medalPlate = K.frame(panel, UDim2.fromOffset(136, 46), UDim2.fromOffset(312, 4), K.INK, 23)
K.edge(medalPlate, 2)
local function medalDisc(parent: Instance, x: number, y: number, px: number): Frame
	local disc = K.shape(parent, x, y, px, px, K.INK2, px / 2)
	K.new("UIStroke", { Color = rgb(12, 16, 28), Thickness = 1.5 }, disc)
	return disc
end
local plateDisc = medalDisc(medalPlate, 27, 23, 26)
plateDisc.BackgroundColor3 = HudKit.MEDALS[3]
K.text(plateDisc, "1", 19, { Size = UDim2.fromScale(1, 1), FontFace = K.DISPLAY, TextColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center })
local medalText = K.text(medalPlate, "", 23, { Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -54, 1, -2), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
-- some events ask for a rig of a certain rating
local rigPlate = K.frame(panel, UDim2.fromOffset(160, 46), UDim2.fromOffset(458, 4), K.INK, 23)
K.edge(rigPlate, 2)
local rigText = K.text(rigPlate, "", 23, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local weekRibbon, weekText = K.ribbon(panel, "", UDim2.fromOffset(410, 40), UDim2.fromOffset(630, 7), 21)
local weekLock = K.icon(weekRibbon, "lock", 24, UDim2.fromOffset(12, 8))
local function close()
	K.close(shade)
end
local closeButton = K.button(panel, "CLOSE", UDim2.fromOffset(124, 48), UDim2.new(1, -124, 0, 3), K.INK3, close)
closeButton.TextSize = 25
local setView: (view: string) -> ()
local view = "" -- "pictures" | "map"
local viewButton = K.button(panel, "", UDim2.fromOffset(148, 48), UDim2.new(1, -284, 0, 3), K.TEAL, function()
	setView(view == "map" and "pictures" or "map")
end)
viewButton.TextSize = 25

local map = K.frame(panel, UDim2.fromOffset(MAP_W, MAP_H), UDim2.fromOffset(0, MAP_Y), K.INK2)
map.ClipsDescendants = true
map.Visible = false
local gallery = K.frame(panel, UDim2.fromOffset(MAP_W, MAP_H), UDim2.fromOffset(0, MAP_Y), K.BLUEPRINT:Lerp(K.INK, 0.6))
gallery.Visible = false
local rim = K.frame(panel, UDim2.fromOffset(MAP_W, MAP_H), UDim2.fromOffset(0, MAP_Y))
K.edge(rim, 5)

-- ============ what is open ============
local function starsNow(): number
	return (player:GetAttribute("TotalStars") :: number?) or 0
end
local function unlocked(): boolean
	return player:GetAttribute("AdminUnlockAll") == true
end
local function isOpen(world: number): boolean
	return unlocked() or Tracks.worldUnlocked(world, starsNow())
end
local function isCourseOpen(id: string): boolean -- the course of the week always is
	return unlocked() or Tracks.openTo(id, starsNow())
end
local function needOf(world: number): string
	local need = Tracks.WORLDS[world].stars - starsNow()
	return ("%d more %s"):format(need, need == 1 and "star" or "stars")
end
-- What the server will ask. A group race may have brought you to a course you haven't
-- opened: its Grand Race is still yours while you are there.
local function mayEnter(def: Challenges.ChallengeDef): boolean
	if unlocked() then
		return true
	elseif not isCourseOpen(def.trackId) then
		return def.mode == "GrandRace" and def.trackId == Course.idOf(player)
	end
	return Challenges.rated(def, (player:GetAttribute("Rating") :: number?) or 0)
end

-- ============ the sheet: the chosen course ============
local SHEET_W = W - MAP_W - 16
local sheet = K.frame(panel, UDim2.fromOffset(SHEET_W, MAP_H), UDim2.fromOffset(W - SHEET_W, MAP_Y), K.BLUEPRINT:Lerp(K.INK, 0.6))
K.edge(sheet, 5)
K.blueprint(sheet, SHEET_W, MAP_H)
-- its road, small, on a corner of the picture; without a picture the road is all of it
local inset: Frame? = nil
local real, shut = false, false
local function placeInset()
	if inset then
		inset.Visible = real and not shut
	end
end
local picture = CoursePreview.picture(sheet, 8, 8, SHEET_W - 16, 168, {
	line = 6,
	words = 27,
	onPhoto = function(photo: boolean)
		real = photo
		placeInset()
	end,
})
local corner = K.frame(sheet, UDim2.fromOffset(112, 72), UDim2.fromOffset(SHEET_W - 126, 98), K.INK, 6)
corner.BackgroundTransparency = 0.2
corner.ZIndex = 2
corner.Visible = false
inset = corner
local sketch = CoursePreview.sketch(corner, 9, 8, 94, 56, 3, 30)
local hook = K.text(sheet, "", 23, { Position = UDim2.fromOffset(14, 180), Size = UDim2.fromOffset(SHEET_W - 28, 98), FontFace = K.BODY_BOLD, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center })
local levelRow = K.frame(sheet, UDim2.fromOffset(101, 17), UDim2.fromOffset(SHEET_W / 2 - 104, 289))
local levelText = K.text(sheet, "", 23, { Position = UDim2.fromOffset(SHEET_W / 2 + 10, 281), Size = UDim2.fromOffset(110, 32), FontFace = K.DISPLAY })
local badges = K.frame(sheet, UDim2.fromOffset(SHEET_W - 16, 70), UDim2.fromOffset(8, 324))
local badgeRow = K.list(badges, 6, Enum.FillDirection.Horizontal)
badgeRow.Wraps = true
badgeRow.HorizontalAlignment = Enum.HorizontalAlignment.Center
badgeRow.VerticalAlignment = Enum.VerticalAlignment.Center
local sheetShows = ""

-- ============ the four lands ============
-- Clipping may not work on turned shapes, so those keep inside their own land.
type Land = { sky: { Color3 }, draw: (Frame, number, number) -> () }
local sails: Frame? = nil
local LANDS: { Land } = {
	{ -- Windmill Vale: harvest hills
		sky = { rgb(255, 226, 168), rgb(250, 202, 128) },
		draw = function(land, w, h)
			K.shape(land, 60, 92, 62, 62, rgb(255, 244, 206), 31)
			K.shape(land, 80, h + 70, 460, 400, rgb(206, 170, 82), 200)
			K.shape(land, 262, h + 50, 380, 330, rgb(184, 158, 70), 165)
			K.shape(land, 150, h + 90, 520, 300, rgb(146, 146, 66), 150)
			for i = 0, 4 do -- hay bales
				K.shape(land, 40 + i * 58, h - 26 - i % 2 * 14, 22, 15, rgb(236, 198, 106), 6)
			end
			-- the mill
			K.shape(land, 246, 186, 30, 84, rgb(246, 232, 204), 4)
			K.shape(land, 246, 146, 38, 20, rgb(170, 78, 58), 8)
			K.shape(land, 246, 214, 12, 24, rgb(120, 74, 48), 5)
			local hub = K.shape(land, 246, 146, 10, 10, rgb(110, 70, 46), 5)
			local cross = K.shape(land, 246, 146, 96, 96, K.INK)
			cross.BackgroundTransparency = 1
			K.shape(cross, 48, 48, 92, 7, rgb(150, 100, 62), 2)
			K.shape(cross, 48, 48, 7, 92, rgb(150, 100, 62), 2)
			hub.ZIndex = 2
			sails = cross
		end,
	},
	{ -- Kiln Canyon: mesas and smoking chimneys
		sky = { rgb(246, 168, 112), rgb(222, 112, 78) },
		draw = function(land, w, h)
			K.shape(land, 70, 264, 116, 190, rgb(176, 84, 58), 14)
			K.shape(land, 250, 280, 150, 230, rgb(160, 72, 52), 14)
			K.shape(land, 70, 196, 116, 12, rgb(206, 116, 78))
			K.shape(land, 250, 200, 150, 12, rgb(196, 104, 72))
			for i, x in { 128, 158, 188 } do
				local tall = 120 + i % 2 * 46
				K.shape(land, x, h - 60 - tall / 2, 22, tall, rgb(122, 54, 44), 3)
				K.shape(land, x, h - 60 - tall, 28, 8, rgb(92, 42, 38), 3)
				for puff = 1, 3 do
					K.shape(land, x + puff * 7, h - 66 - tall - puff * 19, 14 + puff * 6, 14 + puff * 6, rgb(255, 230, 208), 20).BackgroundTransparency = 0.25 + puff * 0.16
				end
			end
			K.shape(land, w / 2, h - 18, w, 100, rgb(136, 60, 46))
			for i = 0, 5 do -- brickwork
				K.shape(land, 32 + i * 50, h - 40 + i % 2 * 18, 34, 10, rgb(164, 80, 58), 2)
			end
		end,
	},
	{ -- Lantern Glacier: peaks in the blue hour
		sky = { rgb(38, 50, 104), rgb(92, 124, 190) },
		draw = function(land, w, h)
			K.shape(land, 254, 86, 46, 46, rgb(240, 244, 255), 23)
			K.shape(land, 243, 78, 42, 42, rgb(46, 60, 116), 21)
			for i = 0, 9 do
				K.shape(land, 18 + i * 31 % 290, 62 + i * 47 % 90, 3, 3, rgb(255, 255, 255), 2)
			end
			-- a peak is a square on its corner with the lower half behind the snow
			K.shape(land, 92, 296, 124, 124, rgb(120, 150, 206), nil, 45)
			K.shape(land, 214, 300, 130, 130, rgb(98, 128, 190), nil, 45)
			K.shape(land, 92, 224, 24, 24, rgb(240, 248, 255), nil, 45)
			K.shape(land, 214, 224, 24, 24, rgb(240, 248, 255), nil, 45)
			K.shape(land, w / 2, h - 44, w, 124, rgb(214, 230, 246))
			K.shape(land, 90, h - 14, 260, 70, rgb(186, 210, 238), 35)
			for i = 0, 3 do -- lamp posts along the ice
				local x, y = 38 + i * 78, h - 92 + i % 2 * 16
				K.shape(land, x, y, 30, 30, rgb(255, 196, 110), 15).BackgroundTransparency = 0.65
				K.shape(land, x, y + 18, 4, 36, rgb(50, 58, 92))
				K.shape(land, x, y, 13, 16, rgb(255, 222, 140), 4)
			end
		end,
	},
	{ -- Stormglass Reef: crystals under a violet storm
		sky = { rgb(66, 42, 98), rgb(150, 84, 146) },
		draw = function(land, w, h)
			for i = 0, 4 do
				K.shape(land, 30 + i * 62, 60 + i % 2 * 12, 92, 40, rgb(84, 64, 116), 20)
			end
			local bolt = rgb(255, 240, 176)
			K.shape(land, 226, 106, 7, 48, bolt, 2, 24)
			K.shape(land, 228, 130, 30, 6, bolt, 2, 12)
			K.shape(land, 228, 154, 7, 48, bolt, 2, 24)
			K.shape(land, w / 2, h - 26, w, 150, rgb(44, 92, 122))
			for i, x in { 44, 78, 112, 206, 242, 274 } do
				local tall = 70 + i * 37 % 54
				K.shape(land, x, h - 70 - tall / 2, 22, tall, i % 2 == 0 and rgb(240, 146, 206) or rgb(126, 222, 220), 5, (i % 3 - 1) * 13)
				K.shape(land, x - 4, h - 74 - tall / 2, 5, tall * 0.6, rgb(255, 236, 250), 2, (i % 3 - 1) * 13)
			end
			for row = 0, 1 do
				for i = 0, 5 do
					K.shape(land, 26 + i * 52, h - 48 + row * 28, 44, 9, rgb(84, 150, 176), 5).BackgroundTransparency = 0.3
				end
			end
		end,
	},
}

-- ============ the trail ============
-- neighbours sit high and low in turn, so every name has room
local spots: { Vector2 } = {}
for i in Tracks.list do
	spots[i] = Vector2.new(math.clamp((i - 0.5) * MAP_W / #Tracks.list, 64, MAP_W - 64), i % 2 == 0 and 124 or 288)
end
local function curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: number): Vector2
	return ((b * 2) + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t * t + (b * 3 - a - c * 3 + d) * t * t * t) / 2
end

type Node = { picture: CoursePreview.Picture, tag: Frame, stars: TextLabel, here: Frame, face: Frame, beaten: Frame, medals: { Frame }, ring: UIStroke, weekly: Frame }
type Print = { button: TextButton, picture: CoursePreview.Picture, stars: TextLabel, here: Frame, ring: UIStroke, weekly: Frame }
-- down: the sheet is over the land; seen: drawn at least once
type Veil = { frame: Frame, need: TextLabel, down: boolean, seen: boolean }
local nodes: { [string]: Node } = {} -- on the map
local prints: { [string]: Print } = {} -- in the gallery
local veils: { Veil } = {}
-- which lands were shut when the save arrived, so one that opened since can be unveiled
local closedAtStart: { [number]: boolean } = {}
task.spawn(function()
	while player:GetAttribute("CardsJson") == nil do
		task.wait(0.5)
	end
	for w, world in Tracks.WORLDS do
		closedAtStart[w] = starsNow() < world.stars
	end
end)
local chosen: string = Tracks.DEFAULT
local way = 1 -- which of its six events
local inPlay = false
Bus.on("playMode", function(on: boolean)
	inPlay = on
end)
local refresh: () -> ()
local turnTicket: () -> ()

local function choose(id: string)
	if chosen == id then
		return
	end
	chosen = id
	-- the same kind of race as before, if it can be had there
	if not mayEnter(Challenges.ladderFor(id)[way]) then
		way = 1
	end
	refresh()
	turnTicket()
end
-- a tap also takes a gamepad on to what comes next
local function press(id: string)
	Bus.fire("uiClick")
	choose(id)
	K.select(panel:FindFirstChild("Go", true) :: GuiObject?)
end

local function hereFlag(parent: Instance, x: number, y: number): Frame
	local flag = K.shape(parent, x, y, 34, 34, K.CORAL, 17)
	K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, flag)
	K.icon(flag, "flag", 20, UDim2.fromOffset(8, 7))
	return flag
end
local function numberDisc(parent: Instance, x: number, y: number, n: number)
	local disc = K.shape(parent, x, y, 30, 30, K.INK, 15)
	K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, disc)
	K.text(disc, tostring(n), 21, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
end

-- ============ the pictures ============
local function buildGallery()
	local GAP = 10
	local wide = (MAP_W - GAP * (#Tracks.WORLDS + 1)) / #Tracks.WORLDS
	local function left(world: number): number
		return GAP + (world - 1) * (wide + GAP)
	end
	for w, world in Tracks.WORLDS do
		K.sign(gallery, world.name, UDim2.fromOffset(wide, 36), UDim2.fromOffset(left(w), 9), world.color:Lerp(K.INK, 0.35), 23)
	end
	for i, t in Tracks.list do
		local b = K.button(gallery, "", UDim2.fromOffset(wide, 110), UDim2.fromOffset(left(t.world), 53 + (t.order - 1) * 116), Tracks.WORLDS[t.world].color:Lerp(K.INK, 0.35), function()
			choose(t.id)
			K.select(panel:FindFirstChild("Go", true) :: GuiObject?)
		end)
		b.Name = t.id
		b.SelectionGained:Connect(function()
			choose(t.id)
		end)
		local photo = CoursePreview.picture(b, 4, 4, wide - 8, 98, { foot = 32, line = 3, most = 34, words = 22 })
		photo.show(t.id)
		local band = K.frame(b, UDim2.fromOffset(wide - 8, 32), UDim2.fromOffset(4, 70), K.INK)
		band.BackgroundTransparency = 0.2
		K.text(band, t.name, 21, { Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -86, 1, -2), FontFace = K.DISPLAY, TextTruncate = Enum.TextTruncate.AtEnd })
		local got = K.text(band, "", 21, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0), Size = UDim2.new(0, 70, 1, -2), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Right })
		numberDisc(b, 23, 23, i)
		local weekly = K.ribbon(b, "2x COINS", UDim2.fromOffset(92, 28), UDim2.fromOffset(wide - 100, 9), 21)
		prints[t.id] = {
			button = b,
			picture = photo,
			stars = got,
			here = hereFlag(b, 60, 23),
			ring = b:FindFirstChildOfClass("UIStroke") :: UIStroke,
			weekly = weekly,
		}
	end
end

-- ============ the map ============
local function buildMap()
	for w, world in Tracks.WORLDS do
		local look = LANDS[w]
		local land = K.frame(map, UDim2.fromOffset(LAND_W, MAP_H), UDim2.fromOffset((w - 1) * LAND_W, 0), Color3.new(1, 1, 1))
		land.ClipsDescendants = true
		K.shade(land, look.sky[1], look.sky[2])
		local size = LAND_W / ART_W
		local art = K.frame(land, UDim2.fromOffset(ART_W, MAP_H), UDim2.fromOffset(0, MAP_H * (1 - size)))
		K.new("UIScale", { Scale = size }, art)
		look.draw(art, ART_W, MAP_H)
		if w > 1 then -- a fold in the paper between two lands
			local fold = K.shape(map, (w - 1) * LAND_W, MAP_H / 2, 3, MAP_H, K.INK)
			fold.BackgroundTransparency = 0.7
		end
	end

	for i = 1, #spots - 1 do
		local before, after = spots[i - 1] or spots[i], spots[i + 2] or spots[i + 1]
		-- one road from course to course; the ends go under the course buttons
		local STEPS = 10
		for layer = 1, 2 do
			local from = spots[i]
			for step = 1, STEPS do
				local to = curve(before, spots[i], spots[i + 1], after, step / STEPS)
				local way, mid = to - from, (from + to) / 2
				local wide = layer == 1 and 15 or 8
				K.shape(map, mid.X, mid.Y, way.Magnitude + wide * 0.6, wide, layer == 1 and K.INK or K.PAPER, wide // 2, math.deg(math.atan2(way.Y, way.X)))
				from = to
			end
		end
	end

	-- a locked land is under a dust sheet; its courses show through it, dark
	for w in Tracks.WORLDS do
		local veil = K.frame(map, UDim2.fromOffset(LAND_W, MAP_H), UDim2.fromOffset((w - 1) * LAND_W, 0), rgb(20, 26, 44))
		veil.BackgroundTransparency = 0.28
		veil.ZIndex = 2
		local plate = K.frame(veil, UDim2.fromOffset(214, 36), UDim2.fromOffset((LAND_W - 214) / 2, MAP_H - 42), K.INK, 18)
		K.edge(plate, 2)
		K.icon(plate, "lock", 22, UDim2.fromOffset(14, 6), K.BRASS)
		local need = K.text(plate, "", 21, { Position = UDim2.fromOffset(42, 0), Size = UDim2.new(1, -52, 1, -2), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
		veil.Active = true
		veil.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				K.shake(plate)
			end
		end)
		veils[w] = { frame = veil, need = need, down = closedAtStart[w] == true, seen = false }
	end

	for w, world in Tracks.WORLDS do
		local plate = K.sign(map, world.name, UDim2.fromOffset(238, 38), UDim2.fromOffset((w - 0.5) * LAND_W - 119, 12), world.color:Lerp(K.INK, 0.35), 23)
		plate.ZIndex = 4
	end

	for i, t in Tracks.list do
		local at = spots[i]
		local rival = Rivals.byId[t.rivalId]
		local b = K.new("TextButton", { Name = t.id, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at.X, at.Y), Size = UDim2.fromOffset(112, 72), BackgroundColor3 = Tracks.WORLDS[t.world].color:Lerp(K.INK, 0.12), Text = "", ZIndex = 5 }, map) :: TextButton
		K.corner(b, 10)
		K.dress(b, 10)
		K.new("UIScale", {}, b) -- to pop with
		local ring = K.new("UIStroke", { Color = K.CREAM, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b) :: UIStroke
		local photo = CoursePreview.picture(b, 3, 3, 106, 66, { line = 3, most = 24, radius = 8 })
		photo.show(t.id)
		numberDisc(b, 13, 62, i)
		-- the rival's colours, ticked once they are beaten
		local face = K.shape(b, 101, 62, 28, 28, rival.color, 14)
		K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, face)
		local beaten = K.icon(face, "tick", 20, UDim2.fromOffset(4, 4), K.INK)
		local here = hereFlag(b, 10, 8)

		local tag = K.shape(map, math.clamp(at.X, 76, MAP_W - 84), at.Y + 42, 0, 68, K.INK, 8)
		tag.AnchorPoint = Vector2.new(0.5, 0) -- hangs from its course: it is shorter until there is a medal
		tag.AutomaticSize = Enum.AutomaticSize.X
		tag.BackgroundTransparency = 0.18
		tag.ZIndex = 4
		K.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, tag)
		K.text(tag, t.name, 22, { Size = UDim2.fromOffset(94, 28), AutomaticSize = Enum.AutomaticSize.X, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center }) -- never narrower than the lamps
		local got = K.text(tag, "", 21, { Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 0, 25), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Center })
		-- one lamp per event, in the metal of its medal
		local row = K.frame(tag, UDim2.fromOffset(93, 12), UDim2.new(0.5, -46, 0, 52))
		local medals = {}
		for e = 1, #Challenges.ladderFor(t.id) do
			medals[e] = medalDisc(row, 6 + (e - 1) * 16, 5, 11)
		end
		local weekly = K.ribbon(map, "2x COINS", UDim2.fromOffset(96, 28), UDim2.fromOffset(math.clamp(at.X - 48, 6, MAP_W - 102), at.Y - 66), 21)
		weekly.Rotation = -4
		weekly.ZIndex = 6
		nodes[t.id] = { picture = photo, tag = tag, stars = got, here = here, face = face, beaten = beaten, medals = medals, ring = ring, weekly = weekly }

		b.SelectionGained:Connect(function()
			choose(t.id)
		end)
		b.Activated:Connect(function()
			if chosen ~= t.id then
				K.pop(b)
			end
			press(t.id)
		end)
	end
end

-- ============ the ticket ============
local ticket = K.ticket(panel, UDim2.fromOffset(W, 152), UDim2.fromOffset(0, H - 152), shade.BackgroundColor3)
local band = K.frame(ticket, UDim2.new(0, 104, 1, -16), UDim2.fromOffset(18, 8), K.TEAL, 6)
K.new("UIScale", {}, band)
turnTicket = function() -- the ticket is swapped for the next one
	ticket.Position = UDim2.fromOffset(0, H - 152 + 22)
	K.spring(ticket, 0.26, { Position = UDim2.fromOffset(0, H - 152) })
	K.pop(band)
end
local bandNumber = K.text(band, "", 58, { Size = UDim2.new(1, 0, 1, -4), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local tName = K.text(ticket, "", 34, { Position = UDim2.fromOffset(138, 6), Size = UDim2.fromOffset(300, 44), FontFace = K.DISPLAY, TextColor3 = K.INK })
local tWorld = K.text(ticket, "", 21, { Position = UDim2.fromOffset(138, 48), Size = UDim2.fromOffset(300, 28), TextColor3 = K.PAPER_INK, TextTruncate = Enum.TextTruncate.AtEnd })
local rivalDot = K.shape(ticket, 151, 113, 26, 26, K.CORAL, 13)
K.new("UIStroke", { Color = K.INK, Thickness = 2 }, rivalDot)
local tRival = K.text(ticket, "", 21, { Position = UDim2.fromOffset(173, 82), Size = UDim2.fromOffset(268, 62), FontFace = K.BODY_BOLD, TextColor3 = K.INK, TextWrapped = true })
K.dashes(ticket, 450, 6, 140, true, rgb(196, 176, 140))

-- the ways to race it: one key per event, the ring round its icon in the metal of its medal
local WAY_WORDS = { GrandRace = "RACE", BeatClock = "CLOCK", CogRush = "COGS", GateRun = "GATES", Duel = "DUEL", Showdown = "SHOWDOWN" }
local WAY_W = 97
type Way = { button: TextButton, ring: UIStroke, medal: UIStroke, icon: Frame, lock: Frame, stars: TextLabel, word: TextLabel }
local ways: { Way } = {}
for e, def in Challenges.ladderFor(Tracks.DEFAULT) do -- the same six on every course
	local function take()
		if way ~= e then
			way = e
			refresh()
		end
	end
	local b = K.button(ticket, "", UDim2.fromOffset(WAY_W, 82), UDim2.fromOffset(464 + (e - 1) * (WAY_W + 6), 9), K.INK2, function()
		take()
		K.select(panel:FindFirstChild("Go", true) :: GuiObject?)
	end)
	b.SelectionGained:Connect(take)
	local disc = K.shape(b, 26, 26, 38, 38, K.INK, 19)
	ways[e] = {
		button = b,
		ring = b:FindFirstChildOfClass("UIStroke") :: UIStroke,
		medal = K.new("UIStroke", { Color = K.INK3, Thickness = 3 }, disc) :: UIStroke,
		icon = HudKit.icon(disc, HudKit.MODE_ICON[def.mode], UDim2.fromOffset(23, 23), UDim2.fromScale(0.5, 0.5), K.CREAM, K.INK),
		lock = K.icon(disc, "lock", 24, UDim2.fromOffset(7, 6), K.SAND),
		stars = K.text(b, "", 15, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -5, 0, 12), Size = UDim2.fromOffset(48, 26), TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Right }),
		word = K.text(b, WAY_WORDS[def.mode], 21, { Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 0, 28), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center }),
	}
end
local tWay = K.text(ticket, "", 22, { Position = UDim2.fromOffset(464, 92), Size = UDim2.fromOffset(616, 28), FontFace = K.BODY_BOLD, TextColor3 = K.INK, TextTruncate = Enum.TextTruncate.AtEnd })
local tGoal = K.text(ticket, "", 21, { Position = UDim2.fromOffset(464, 118), Size = UDim2.fromOffset(616, 28), TextColor3 = K.PAPER_INK, TextTruncate = Enum.TextTruncate.AtEnd })
K.dashes(ticket, 1092, 6, 140, true, rgb(196, 176, 140))

local goNote: TextLabel
local going = false
-- The order matters, as in JobsUI: the event list takes a course's first event when it finds
-- itself on another course, so the course has to have changed here before the event is chosen.
local function race()
	local def = Challenges.ladderFor(chosen)[way]
	if not mayEnter(def) then
		K.shake(goNote)
		return
	elseif going then
		return
	elseif player:GetAttribute("InGroupRace") then
		Bus.fire("toast", "Finish or leave the group race first.")
		return
	end
	close()
	local elsewhere = def.trackId ~= Course.idOf(player)
	if inPlay and not elsewhere then
		Bus.fire("pickEvent", def) -- already on its start line
		return
	end
	going = true
	-- a course nobody has loaded takes the server a moment to build
	Bus.fire("travel", "course", def.trackId, elsewhere and 4 or nil)
	task.wait(0.26) -- behind the shutters
	if elsewhere then
		selectTrackRemote:FireServer(def.trackId)
		local till = os.clock() + 3
		while Course.idOf(player) ~= def.trackId do
			if os.clock() > till then
				going = false
				Bus.fire("toast", "Couldn't get to that course. Try once more.")
				return
			end
			task.wait()
		end
	end
	Bus.fire("pickEvent", def)
	enterPlayRemote:FireServer() -- no-op if already at the start line
	going = false
end
local go = K.button(ticket, "RACE", UDim2.fromOffset(212, 84), UDim2.fromOffset(1106, 14), K.CORAL, race)
go.Name = "Go"
go.TextSize = 42
K.edge(go, 4)
goNote = K.text(ticket, "", 22, { Position = UDim2.fromOffset(1106, 106), Size = UDim2.fromOffset(212, 34), FontFace = K.DISPLAY, TextColor3 = K.BAD_INK, TextXAlignment = Enum.TextXAlignment.Center })

-- ============ drawing ============
local function clock(seconds: number): string
	return ("%d:%05.2f"):format(seconds // 60, seconds % 60)
end
local function timeLeft(): string
	local ends = workspace:GetAttribute("WeeklyEnds")
	if type(ends) ~= "number" then
		return ""
	end
	local hours = math.max((ends - workspace:GetServerTimeNow()) // 3600, 0)
	if hours >= 48 then
		return (", %d days left"):format(hours // 24)
	end
	return hours >= 2 and (", %d hours left"):format(hours) or ", ends soon"
end

local function starsOn(id: string, starsBy: { [string]: any }): (number, number)
	local got, of = 0, 0
	for _, c in Challenges.ladderFor(id) do
		got += starsBy[c.id] or 0
		of += 3
	end
	return got, of
end

local function drawMap(starsBy: { [string]: any }, medalsBy: { [string]: any })
	local wins = K.json(player:GetAttribute("RivalWinsJson"))
	local week, active = workspace:GetAttribute("WeeklyCourse"), Course.idOf(player)
	for w in Tracks.WORLDS do
		local veil = veils[w]
		local open = isOpen(w)
		if open and veil.frame.Visible and veil.down then -- opened since you last looked
			veil.down = false
			K.burst(map, UDim2.fromOffset((w - 0.5) * LAND_W, 176), 26)
			K.leave(veil.frame, 0.7, { Position = UDim2.fromOffset((w - 1) * LAND_W, -MAP_H - 10) })
			task.delay(0.75, function()
				veil.frame.Visible = veil.down
			end)
		elseif not open then
			veil.down = true
			veil.frame.Visible = true
			veil.frame.Position = UDim2.fromOffset((w - 1) * LAND_W, 0)
			veil.need.Text = needOf(w) .. " to open"
		elseif not veil.seen then
			veil.frame.Visible = false
		end
		veil.seen = true
	end
	for _, t in Tracks.list do
		local node = nodes[t.id]
		local open = isCourseOpen(t.id)
		local got, of = starsOn(t.id, starsBy)
		node.picture.lock(not open and "" or nil) -- the plate on its land says what it takes
		node.weekly.Visible = t.id == week
		node.here.Visible = t.id == active
		node.face.Visible = open
		node.beaten.Visible = (wins[t.rivalId] or 0) >= 2
		node.stars.Visible = open
		node.stars.Text = got >= of and "★ all" or ("★ %d of %d"):format(got, of)
		local won = false
		for e, c in Challenges.ladderFor(t.id) do
			local medal = medalsBy[c.id] or 0
			won = won or medal > 0
			node.medals[e].BackgroundColor3 = HudKit.MEDALS[medal] or K.INK3
		end
		for _, disc in node.medals do
			disc.Visible = open and won -- twelve rows of empty lamps are only noise
		end
		node.tag.Size = UDim2.fromOffset(0, not open and 30 or won and 68 or 54)
		local on = t.id == chosen
		node.ring.Color = on and K.BRASS or K.CREAM
		node.ring.Thickness = on and 8 or 4
	end
end

local RIM = rgb(12, 16, 28)
local function drawGallery(starsBy: { [string]: any })
	local week, active = workspace:GetAttribute("WeeklyCourse"), Course.idOf(player)
	for _, t in Tracks.list do
		local card = prints[t.id]
		local open = isCourseOpen(t.id)
		local got, of = starsOn(t.id, starsBy)
		card.picture.lock(not open and needOf(t.world) or nil)
		card.stars.Text = not open and "" or got >= of and "★ all" or ("★ %d/%d"):format(got, of)
		card.here.Visible = t.id == active
		card.weekly.Visible = t.id == week
		local on = t.id == chosen
		card.ring.Color = on and K.BRASS or RIM
		card.ring.Thickness = on and 5 or 2
	end
end

local function drawTicket(starsBy: { [string]: any }, medalsBy: { [string]: any })
	local t = Tracks.byId[chosen]
	local world, rival = Tracks.WORLDS[t.world], Rivals.byId[t.rivalId]
	local ladder = Challenges.ladderFor(t.id)
	local open = isCourseOpen(t.id)
	local double = workspace:GetAttribute("WeeklyCourse") == t.id
	local got, of = starsOn(t.id, starsBy)
	local won = K.json(player:GetAttribute("RivalWinsJson"))[t.rivalId] or 0

	if sheetShows ~= t.id then
		sheetShows = t.id
		hook.Text = t.hook
		picture.show(t.id)
		sketch.show(t.id)
		CoursePreview.badges(badges, t.id)
		levelText.Text = CoursePreview.level(levelRow, t.id, 17)
	end
	picture.lock(not open and needOf(t.world) .. " to open" or nil)
	shut = not open
	placeInset()

	band.BackgroundColor3 = world.color:Lerp(K.INK, 0.12)
	bandNumber.Text = tostring(table.find(Tracks.list, t) or "")
	tName.Text = t.name
	tWorld.Text = ("%s, ★ %d of %d"):format(world.name, got, of)
	rivalDot.BackgroundColor3 = rival.color
	tRival.Text = won >= 2 and ("You beat %s. %s is yours."):format(rival.name, rival.paintName)
		or ("Rival: %s. %s for %s."):format(rival.name, won == 1 and "1 more win" or "2 wins", rival.paintName)

	for e, c in ladder do
		local look, on, may = ways[e], e == way, mayEnter(c)
		look.button.BackgroundColor3 = on and K.TEAL or may and K.INK2 or K.INK3
		look.ring.Color = on and K.BRASS or RIM
		look.ring.Thickness = on and 5 or 2
		look.medal.Color = HudKit.MEDALS[medalsBy[c.id] or 0] or K.INK3
		look.icon.Visible, look.lock.Visible = may, not may
		look.stars.Text = K.stars(starsBy[c.id] or 0, 3)
		look.stars.TextTransparency = may and 0 or 0.5
		look.word.TextTransparency = may and 0 or 0.35
	end

	local def = ladder[way]
	local may = mayEnter(def)
	tWay.Text = def.blurb
	tGoal.TextColor3 = may and K.PAPER_INK or K.BAD_INK
	if may then
		local best = K.json(player:GetAttribute("BestTimesJson"))[def.id]
		local medal = Challenges.medalFor(def, best)
		local reward = Goals.topReward(def) + ((starsBy[def.id] or 0) == 0 and Goals.FIRST_CLEAR or 0)
		tGoal.Text = ("%s. %s. Up to %s coins."):format(
			type(best) == "number" and "Best " .. clock(best) or "No time yet",
			def.par and medal < 3 and ("%s medal: beat %s"):format(Challenges.MEDAL_NAMES[medal + 1], clock(def.par[medal + 1])) or "Gold medal won",
			K.comma(double and reward * 2 or reward)
		)
	elseif not open then
		tGoal.Text = ("%s to open %s. Every event has 3."):format(needOf(t.world), world.name)
	else
		tGoal.Text = ("Needs a rig rated %d. Yours is %d. See the Workshop."):format(def.ratingRequired, (player:GetAttribute("Rating") :: number?) or 0)
	end
	go.Text = may and "RACE" or "LOCKED"
	go.BackgroundColor3 = may and K.CORAL or K.INK3
	goNote.Text = not may and (open and ("Needs rig %d"):format(def.ratingRequired) or needOf(t.world)) or double and "DOUBLE COINS" or t.id == Course.idOf(player) and "You are here" or ""
	goNote.TextColor3 = (not may or double) and K.BAD_INK or K.PAPER_INK
end

refresh = function()
	local starsBy = K.json(player:GetAttribute("StarsJson"))
	local medalsBy = K.json(player:GetAttribute("MedalsJson"))
	local week = workspace:GetAttribute("WeeklyCourse")
	starText.Text = ("★ %d"):format(starsNow())
	rigText.Text = ("Rig rating %d"):format((player:GetAttribute("Rating") :: number?) or 0)
	medalText.Text = ("%d/%d"):format((player:GetAttribute("MedalTotal") :: number?) or 0, Challenges.MILESTONES[#Challenges.MILESTONES].medals)
	if view == "map" then
		drawMap(starsBy, medalsBy)
	else
		drawGallery(starsBy)
	end
	drawTicket(starsBy, medalsBy)

	local featured = type(week) == "string" and Tracks.byId[week]
	weekRibbon.Visible = featured ~= nil and featured ~= false
	if featured then
		local open = isCourseOpen(featured.id)
		weekRibbon.BackgroundColor3 = open and K.CORAL or K.INK3
		weekLock.Visible = not open
		weekText.Text = open and ("2x COINS: %s%s"):format(featured.name, timeLeft())
			or ("Locked, 2x coins: %s%s"):format(featured.name, timeLeft())
	end
end

-- its flag may be under a closed world's cover, so the ribbon picks it too
local weekPick = K.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 5 }, weekRibbon) :: TextButton
weekPick.Activated:Connect(function()
	local week = workspace:GetAttribute("WeeklyCourse")
	if type(week) == "string" and Tracks.byId[week] then
		choose(week)
	end
end)

local queued = false
local function queueDraw()
	if queued or not K.isOpen(shade) then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		refresh()
	end)
end
for _, attr in { "TotalStars", "Rating", "StarsJson", "BestTimesJson", "MedalsJson", "MedalTotal", "RivalWinsJson", "AdminUnlockAll", "CourseId" } do
	player:GetAttributeChangedSignal(attr):Connect(queueDraw)
end
for _, attr in { "WeeklyCourse", "WeeklyEnds" } do
	workspace:GetAttributeChangedSignal(attr):Connect(queueDraw)
end

-- ============ the two views ============
local turning: Tween? = nil
local function stopMill()
	if turning then
		turning:Cancel()
		turning = nil
	end
end
setView = function(to: string)
	view = to
	if to == "map" and not next(nodes) then
		buildMap()
	elseif to == "pictures" and not next(prints) then
		buildGallery()
	end
	map.Visible, gallery.Visible = to == "map", to == "pictures"
	viewButton.Text = to == "map" and "PICTURES" or "MAP"
	refresh()
	stopMill()
	if sails and to == "map" then -- the mill turns while you look
		sails.Rotation = 0
		turning = game:GetService("TweenService"):Create(sails, TweenInfo.new(14, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 })
		;(turning :: Tween):Play()
	end
end

-- a world that has opened since you last saw the map: its sheet comes off before your eyes
local function newlyOpen(): boolean
	for w in Tracks.WORLDS do
		local veil = veils[w]
		local shut = veil and veil.down or not veil and closedAtStart[w]
		if shut and isOpen(w) then
			return true
		end
	end
	return false
end

Bus.on("openMap", function()
	if K.isOpen(shade) then
		return
	end
	chosen = Course.idOf(player)
	way = 1
	for e, c in Challenges.ladderFor(chosen) do
		if c.id == player:GetAttribute("ChallengeId") and mayEnter(c) then
			way = e
		end
	end
	setView(newlyOpen() and "map" or view ~= "" and view or "pictures")
	local first = view == "map" and map:FindFirstChild(chosen) or gallery:FindFirstChild(chosen)
	K.open(shade, panel, first :: GuiObject?, stopMill)
end)
Bus.on("launch", close)

-- the pictures come in the background, one at a time, the ones most likely wanted first
task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	task.wait(6)
	local ids = { Course.idOf(player) }
	for _, open in { true, false } do
		for _, t in Tracks.list do
			if isCourseOpen(t.id) == open and not table.find(ids, t.id) then
				table.insert(ids, t.id)
			end
		end
	end
	CoursePreview.preload(ids)
end)
