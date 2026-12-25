--!strict
-- The course map: one drawn landscape from the Vale to the Reef with a trail through all
-- twelve courses. Tap a course: the sheet beside the map draws its road and says what is
-- wild about it, the ticket below holds your record, and RACE goes there.
-- Drawn once, on first opening; after that only stars, locks and markers change.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tracks = require(Shared:WaitForChild("Tracks"))
local Challenges = require(Shared:WaitForChild("Challenges"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local HudKit = require(Shared:WaitForChild("HudKit"))
local Course = require(Shared:WaitForChild("Course"))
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

K.sign(panel, "COURSES", UDim2.fromOffset(200, 50), UDim2.fromOffset(0, 2), K.TEAL)
local starPlate = K.frame(panel, UDim2.fromOffset(118, 46), UDim2.fromOffset(216, 4), K.INK, 23)
K.edge(starPlate, 2)
local starText = K.text(starPlate, "", 27, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextColor3 = K.BRASS, TextXAlignment = Enum.TextXAlignment.Center })
local medalPlate = K.frame(panel, UDim2.fromOffset(150, 46), UDim2.fromOffset(348, 4), K.INK, 23)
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
local rigPlate = K.frame(panel, UDim2.fromOffset(186, 46), UDim2.fromOffset(512, 4), K.INK, 23)
K.edge(rigPlate, 2)
local rigText = K.text(rigPlate, "", 23, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local weekRibbon, weekText = K.ribbon(panel, "", UDim2.fromOffset(490, 40), UDim2.fromOffset(712, 7), 21)
local weekLock = K.icon(weekRibbon, "lock", 24, UDim2.fromOffset(12, 8))
local function close()
	K.close(shade)
end
local closeButton = K.button(panel, "CLOSE", UDim2.fromOffset(124, 48), UDim2.new(1, -124, 0, 3), K.INK3, close)
closeButton.TextSize = 25

local map = K.frame(panel, UDim2.fromOffset(MAP_W, MAP_H), UDim2.fromOffset(0, MAP_Y), K.INK2)
map.ClipsDescendants = true
local rim = K.frame(panel, UDim2.fromOffset(MAP_W, MAP_H), UDim2.fromOffset(0, MAP_Y))
K.edge(rim, 5)

-- ============ the sheet: the chosen course, drawn ============
local SHEET_W = W - MAP_W - 16
local sheet = K.frame(panel, UDim2.fromOffset(SHEET_W, MAP_H), UDim2.fromOffset(W - SHEET_W, MAP_Y), K.BLUEPRINT:Lerp(K.INK, 0.6))
K.edge(sheet, 5)
K.blueprint(sheet, SHEET_W, MAP_H)
local sketch = CoursePreview.sketch(sheet, 24, 20, SHEET_W - 48, 164, 6)
local hook = K.text(sheet, "", 23, { Position = UDim2.fromOffset(14, 194), Size = UDim2.fromOffset(SHEET_W - 28, 130), FontFace = K.BODY_BOLD, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center })
local badges = K.frame(sheet, UDim2.fromOffset(SHEET_W - 16, 70), UDim2.fromOffset(8, 326))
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
	spots[i] = Vector2.new(math.clamp((i - 0.5) * MAP_W / #Tracks.list, 54, MAP_W - 50), i % 2 == 0 and 124 or 288)
end
local function curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: number): Vector2
	return ((b * 2) + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t * t + (b * 3 - a - c * 3 + d) * t * t * t) / 2
end

type Node = { button: TextButton, tag: Frame, stars: TextLabel, here: Frame, beaten: Frame, medals: { Frame }, ring: UIStroke, weekly: Frame }
-- down: the sheet is over the land; seen: drawn at least once
type Veil = { frame: Frame, need: TextLabel, down: boolean, seen: boolean }
local nodes: { [string]: Node } = {}
local veils: { Veil } = {}
-- which lands were shut when the save arrived, so one that opened since can be unveiled
local closedAtStart: { [number]: boolean } = {}
task.spawn(function()
	while player:GetAttribute("CardsJson") == nil do
		task.wait(0.5)
	end
	for w, world in Tracks.WORLDS do
		closedAtStart[w] = ((player:GetAttribute("TotalStars") :: number?) or 0) < world.stars
	end
end)
local chosen: string = Tracks.DEFAULT
local inPlay = false
Bus.on("playMode", function(on: boolean)
	inPlay = on
end)
local refresh: () -> ()
local turnTicket: () -> ()

local function build()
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

	-- a locked land is under a dust sheet; its courses stay hidden until it opens
	for w in Tracks.WORLDS do
		local veil = K.frame(map, UDim2.fromOffset(LAND_W, MAP_H), UDim2.fromOffset((w - 1) * LAND_W, 0), rgb(20, 26, 44))
		veil.BackgroundTransparency = 0.28
		veil.ZIndex = 2
		local disc = K.shape(veil, LAND_W / 2, 176, 92, 92, K.INK2, 46)
		K.edge(disc, 4)
		K.icon(disc, "lock", 48, UDim2.fromOffset(22, 20), K.BRASS)
		local need = K.text(veil, "", 29, { Position = UDim2.fromOffset(0, 236), Size = UDim2.new(1, 0, 0, 38), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
		K.text(veil, "to open this world", 21, { Position = UDim2.fromOffset(0, 270), Size = UDim2.new(1, 0, 0, 28), TextXAlignment = Enum.TextXAlignment.Center })
		veil.Active = true
		veil.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				K.shake(disc) -- "locked", said twice
				K.shake(need)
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
		local color = Tracks.WORLDS[t.world].color:Lerp(K.INK, 0.12)
		local b = K.new("TextButton", { Name = t.id, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at.X, at.Y), Size = UDim2.fromOffset(76, 76), BackgroundColor3 = color, Text = tostring(i), TextSize = 34, FontFace = K.DISPLAY, TextColor3 = K.CREAM, ZIndex = 5 }, map) :: TextButton
		K.corner(b, 38)
		K.dress(b, 38)
		K.new("UIScale", {}, b) -- to pop with
		local ring = K.new("UIStroke", { Color = K.CREAM, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b) :: UIStroke
		-- the rival's colours, ticked once they are beaten
		local face = K.shape(b, 68, 62, 28, 28, rival.color, 14)
		K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, face)
		local beaten = K.icon(face, "tick", 20, UDim2.fromOffset(4, 4), K.INK)
		local here = K.shape(b, 8, 8, 36, 36, K.CORAL, 18)
		K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, here)
		K.icon(here, "flag", 22, UDim2.fromOffset(8, 7))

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
		nodes[t.id] = { button = b, tag = tag, stars = got, here = here, beaten = beaten, medals = medals, ring = ring, weekly = weekly }

		local function choose()
			if chosen ~= t.id then
				chosen = t.id
				refresh()
				K.pop(b)
				turnTicket()
			end
		end
		b.SelectionGained:Connect(choose)
		b.Activated:Connect(function()
			Bus.fire("uiClick")
			choose()
			K.select(panel:FindFirstChild("Go", true) :: GuiObject?)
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
local tName = K.text(ticket, "", 36, { Position = UDim2.fromOffset(142, 8), Size = UDim2.fromOffset(510, 44), FontFace = K.DISPLAY, TextColor3 = K.INK })
local tWorld = K.text(ticket, "", 21, { Position = UDim2.fromOffset(142, 52), Size = UDim2.fromOffset(510, 28), TextColor3 = K.PAPER_INK, TextTruncate = Enum.TextTruncate.AtEnd })
local rivalDot = K.shape(ticket, 156, 114, 28, 28, K.CORAL, 14)
K.new("UIStroke", { Color = K.INK, Thickness = 2 }, rivalDot)
local tRival = K.text(ticket, "", 21, { Position = UDim2.fromOffset(180, 88), Size = UDim2.fromOffset(476, 52), FontFace = K.BODY_BOLD, TextColor3 = K.INK, TextWrapped = true })
local function fact(x: number, w: number, label: string): (TextLabel, TextLabel)
	K.text(ticket, label, 21, { Position = UDim2.fromOffset(x, 12), Size = UDim2.fromOffset(w, 28), TextColor3 = K.PAPER_INK })
	local big = K.text(ticket, "", 34, { Position = UDim2.fromOffset(x, 40), Size = UDim2.fromOffset(w, 42), FontFace = K.DISPLAY, TextColor3 = K.INK })
	local small = K.text(ticket, "", 21, { Position = UDim2.fromOffset(x, 86), Size = UDim2.fromOffset(w, 54), TextColor3 = K.PAPER_INK, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	return big, small
end
local tStars, tEvents = fact(674, 180, "Stars")
local tMedals: { Frame } = {}
for e = 1, 6 do
	tMedals[e] = medalDisc(ticket, 685 + (e - 1) * 27, 128, 21)
end
local tBest, tMedal = fact(862, 216, "Best Grand Race")
K.dashes(ticket, 1088, 6, 140, true, rgb(196, 176, 140))
local go = K.button(ticket, "RACE", UDim2.fromOffset(212, 84), UDim2.fromOffset(1106, 14), K.CORAL, function()
	local id = chosen
	close()
	if inPlay and id == Course.idOf(player) then
		return -- already on its start line
	end
	-- a course nobody has loaded takes the server a moment to build
	Bus.fire("travel", "course", id, player:GetAttribute("InGroupRace") and 1.2 or 3)
	if inPlay then
		task.wait(0.26) -- behind the shutters
	end
	selectTrackRemote:FireServer(id)
	task.wait(0.3)
	enterPlayRemote:FireServer() -- no-op if already at the start line
end)
go.Name = "Go"
go.TextSize = 42
K.edge(go, 4)
local goNote = K.text(ticket, "", 22, { Position = UDim2.fromOffset(1106, 106), Size = UDim2.fromOffset(212, 34), FontFace = K.DISPLAY, TextColor3 = K.BAD_INK, TextXAlignment = Enum.TextXAlignment.Center })

-- ============ drawing ============
local function isOpen(world: number): boolean
	return player:GetAttribute("AdminUnlockAll") == true or Tracks.worldUnlocked(world, (player:GetAttribute("TotalStars") :: number?) or 0)
end
local function isCourseOpen(id: string): boolean -- the course of the week always is
	return player:GetAttribute("AdminUnlockAll") == true or Tracks.openTo(id, (player:GetAttribute("TotalStars") :: number?) or 0)
end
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

refresh = function()
	local starsBy = K.json(player:GetAttribute("StarsJson"))
	local wins = K.json(player:GetAttribute("RivalWinsJson"))
	local total = (player:GetAttribute("TotalStars") :: number?) or 0
	local active = Course.idOf(player)
	local week = workspace:GetAttribute("WeeklyCourse")
	local medalsBy = K.json(player:GetAttribute("MedalsJson"))
	local function light(discs: { Frame }, trackId: string, unlit: Color3)
		for e, c in Challenges.ladderFor(trackId) do
			if discs[e] then
				discs[e].BackgroundColor3 = HudKit.MEDALS[medalsBy[c.id] or 0] or unlit
			end
		end
	end
	starText.Text = ("★ %d"):format(total)
	rigText.Text = ("Rig rating %d"):format((player:GetAttribute("Rating") :: number?) or 0)
	medalText.Text = ("%d/%d"):format((player:GetAttribute("MedalTotal") :: number?) or 0, Challenges.MILESTONES[#Challenges.MILESTONES].medals)

	for w, world in Tracks.WORLDS do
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
		elseif not veil.seen then
			veil.frame.Visible = false
		end
		veil.seen = true
		local need = world.stars - total
		veil.need.Text = ("%d more %s"):format(need, need == 1 and "star" or "stars")
	end
	for _, t in Tracks.list do
		local node = nodes[t.id]
		local open = isCourseOpen(t.id)
		local got, of = 0, 0
		for _, c in Challenges.ladderFor(t.id) do
			got += starsBy[c.id] or 0
			of += 3
		end
		node.button.Visible, node.tag.Visible = open, open
		node.weekly.Visible = open and t.id == week
		node.here.Visible = t.id == active
		node.beaten.Visible = (wins[t.rivalId] or 0) >= 2
		node.stars.Text = got >= of and "★ all" or ("★ %d of %d"):format(got, of)
		light(node.medals, t.id, K.INK3)
		local won = false
		for _, c in Challenges.ladderFor(t.id) do
			won = won or (medalsBy[c.id] or 0) > 0
		end
		for _, disc in node.medals do
			disc.Visible = won -- twelve rows of empty lamps are only noise
		end
		node.tag.Size = UDim2.fromOffset(0, won and 68 or 54)
		local on = t.id == chosen
		node.ring.Color = on and K.BRASS or K.CREAM
		node.ring.Thickness = on and 8 or 4

		if on then
			local world, rival = Tracks.WORLDS[t.world], Rivals.byId[t.rivalId]
			local won = wins[t.rivalId] or 0
			band.BackgroundColor3 = world.color:Lerp(K.INK, 0.12)
			bandNumber.Text = node.button.Text
			tName.Text = t.name
			if sheetShows ~= t.id then
				sheetShows = t.id
				hook.Text = t.hook
				sketch.show(t.id)
				CoursePreview.badges(badges, t.id)
			end
			tWorld.Text = ("%s. %s."):format(world.name, world.blurb)
			rivalDot.BackgroundColor3 = rival.color
			tRival.Text = won >= 2 and ("You beat %s. The %s paint is yours."):format(rival.name, rival.paintName)
				or ("Rival: %s. Win %s to earn %s paint."):format(rival.name, won == 1 and "once more" or "two Showdowns", rival.paintName)
			tStars.Text = ("★ %d of %d"):format(got, of)
			local cleared = 0
			for _, c in Challenges.ladderFor(t.id) do
				cleared += (starsBy[c.id] or 0) > 0 and 1 or 0
			end
			tEvents.Text = ("%d of 6 cleared"):format(cleared)
			light(tMedals, t.id, rgb(214, 194, 156))
			local raceDef = Challenges.ladderFor(t.id)[1]
			local best = K.json(player:GetAttribute("BestTimesJson"))[raceDef.id]
			local medal = Challenges.medalFor(raceDef, best)
			tBest.Text = type(best) == "number" and clock(best) or "No time yet"
			tMedal.Text = medal == 3 and "Gold medal time"
				or raceDef.par and ("%s medal: beat %s"):format(Challenges.MEDAL_NAMES[medal + 1], clock(raceDef.par[medal + 1])) or ""
			goNote.Text = t.id == week and "DOUBLE COINS" or t.id == active and "You are here" or ""
			goNote.TextColor3 = t.id == week and K.BAD_INK or K.PAPER_INK
		end
	end

	local featured = type(week) == "string" and Tracks.byId[week]
	weekRibbon.Visible = featured ~= nil and featured ~= false
	if featured then
		local open = isCourseOpen(featured.id)
		weekRibbon.BackgroundColor3 = open and K.CORAL or K.INK3
		weekLock.Visible = not open
		weekText.Text = open and ("DOUBLE COINS: %s%s"):format(featured.name, timeLeft())
			or ("Locked, double coins: %s%s"):format(featured.name, timeLeft())
	end
end

-- its flag may be under a closed world's cover, so the ribbon picks it too
local weekPick = K.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 5 }, weekRibbon) :: TextButton
weekPick.Activated:Connect(function()
	local week = workspace:GetAttribute("WeeklyCourse")
	if type(week) == "string" and Tracks.byId[week] then
		chosen = week
		refresh()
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

local turning: Tween? = nil
Bus.on("openMap", function()
	if not next(nodes) then
		build()
	end
	chosen = Course.idOf(player)
	refresh()
	K.open(shade, panel, nodes[chosen].button, function()
		if turning then
			turning:Cancel()
			turning = nil
		end
	end)
	if sails and not turning then -- the mill turns while you look
		sails.Rotation = 0
		turning = game:GetService("TweenService"):Create(sails, TweenInfo.new(14, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 })
		;(turning :: Tween):Play()
	end
end)
Bus.on("launch", close)
