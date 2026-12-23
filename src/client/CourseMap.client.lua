--!strict
-- Course map: four world columns, three courses each, with stars earned.
-- Picking a course asks the server to load it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tracks = require(Shared:WaitForChild("Tracks"))
local Challenges = require(Shared:WaitForChild("Challenges"))
local Rivals = require(Shared:WaitForChild("Rivals"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))
local Course = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Course"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local selectTrackRemote = remotes:WaitForChild("SelectTrack") :: RemoteEvent
local enterPlayRemote = remotes:WaitForChild("EnterPlay") :: RemoteEvent

local gui = K.screen("CourseMap", 20)
local shade = K.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(), BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, Visible = false }, gui)
local panel = K.frame(shade, UDim2.fromOffset(1160, 610), UDim2.fromScale(0.5, 0.5), K.INK, 18)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
K.fit(panel)
K.text(panel, "COURSES", 40, { Position = UDim2.fromOffset(32, 18), Size = UDim2.fromOffset(300, 48), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local starText = K.text(panel, "", 24, { Position = UDim2.fromOffset(230, 24), Size = UDim2.fromOffset(300, 40), FontFace = K.DISPLAY })
K.button(panel, "CLOSE", UDim2.fromOffset(110, 42), UDim2.new(1, -142, 0, 22), K.INK3, function()
	shade.Visible = false
end)
local columns = K.frame(panel, UDim2.new(1, -64, 1, -106), UDim2.fromOffset(32, 84))

local function draw()
	K.clear(columns)
	local stars = K.json(player:GetAttribute("StarsJson"))
	local total = (player:GetAttribute("TotalStars") :: number?) or 0
	local active = Course.idOf(player)
	starText.Text = ("★ %d"):format(total)
	for w, world in Tracks.WORLDS do
		local open = player:GetAttribute("AdminUnlockAll") == true or Tracks.worldUnlocked(w, total)
		local col = K.frame(columns, UDim2.fromOffset(262, 504), UDim2.fromOffset((w - 1) * 278, 0), K.INK2, 14)
		local head = K.frame(col, UDim2.new(1, 0, 0, 104), UDim2.new(), open and world.color:Lerp(K.INK, 0.25) or K.INK3, 14)
		K.text(head, world.name, 27, { Position = UDim2.fromOffset(16, 12), Size = UDim2.new(1, -32, 0, 34), FontFace = K.DISPLAY })
		K.text(head, world.blurb, 15, { Position = UDim2.fromOffset(16, 46), Size = UDim2.new(1, -32, 0, 44), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		if not open then
			K.text(col, ("Opens at %d ★"):format(world.stars), 26, { Position = UDim2.fromOffset(0, 230), Size = UDim2.new(1, 0, 0, 36), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
			K.text(col, ("%d to go"):format(world.stars - total), 18, { Position = UDim2.fromOffset(0, 266), Size = UDim2.new(1, 0, 0, 26), TextColor3 = K.SAND, TextXAlignment = Enum.TextXAlignment.Center })
			continue
		end
		for _, t in Tracks.list do
			if t.world ~= w then
				continue
			end
			local got = 0
			for _, c in Challenges.ladderFor(t.id) do
				got += (stars[c.id] or 0)
			end
			local here = t.id == active
			local card = K.new("TextButton", { Size = UDim2.new(1, -24, 0, 118), Position = UDim2.fromOffset(12, 116 + (t.order - 1) * 128), BackgroundColor3 = here and K.INK3 or K.INK, Text = "", AutoButtonColor = true }, col) :: TextButton
			K.corner(card, 10)
			if here then
				K.new("UIStroke", { Color = K.BRASS, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
			end
			K.text(card, t.name, 24, { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 30), FontFace = K.DISPLAY })
			K.text(card, "Rival: " .. Rivals.byId[t.rivalId].name, 15, { Position = UDim2.fromOffset(14, 42), Size = UDim2.new(1, -28, 0, 20), TextColor3 = K.SAND })
			K.text(card, ("★ %d / 18"):format(got), 20, { Position = UDim2.fromOffset(14, 78), Size = UDim2.fromOffset(110, 28), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
			local go = K.text(card, "RACE", 18, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 76), Size = UDim2.fromOffset(76, 30), BackgroundTransparency = 0, BackgroundColor3 = K.CORAL, FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
			K.corner(go, 7)
			card.Activated:Connect(function()
				selectTrackRemote:FireServer(t.id)
				shade.Visible = false
				task.delay(0.3, function()
					enterPlayRemote:FireServer() -- no-op if already at the start line
				end)
			end)
		end
	end
end

for _, attr in { "TotalStars", "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if shade.Visible then
			draw()
		end
	end)
end
Bus.on("openMap", function()
	shade.Visible = true
	draw()
	K.pop(panel)
end)
Bus.on("launch", function()
	shade.Visible = false
end)
