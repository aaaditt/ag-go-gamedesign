--!strict
-- Event list for the loaded course, on the right of the start line.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Challenges = require(Shared:WaitForChild("Challenges"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local Bus = require(Shared:WaitForChild("ClientBus"))
local K = require(Shared:WaitForChild("UIKit"))
local Course = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Course"))

local player = Players.LocalPlayer
local setChallengeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetChallenge") :: RemoteEvent

local gui = K.screen("EventList", 1)
local panel = K.frame(gui, UDim2.fromOffset(310, 520), UDim2.new(1, -20, 0.5, 10), K.INK, 16)
panel.AnchorPoint = Vector2.new(1, 0.5)
panel.BackgroundTransparency = 0.08
panel.Visible = false
K.fit(panel)
local title = K.text(panel, "", 28, { Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -36, 0, 36), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local rows = K.frame(panel, UDim2.new(1, -24, 1, -60), UDim2.fromOffset(12, 50))
K.list(rows, 7)

local chosen: string? = nil
local inPlay = false

local function pick(def: Challenges.ChallengeDef)
	chosen = def.id
	setChallengeRemote:FireServer(def.id)
	Bus.fire("challenge", def)
end

local function draw()
	K.clear(rows)
	local trackId = Course.idOf(player)
	local rating = (player:GetAttribute("Rating") :: number?) or 0
	local stars = K.json(player:GetAttribute("StarsJson"))
	title.Text = Tracks.byId[trackId].name:upper()
	for i, def in Challenges.ladderFor(trackId) do
		local locked = rating < def.ratingRequired and not player:GetAttribute("AdminUnlockAll")
		local on = def.id == chosen
		local b = K.new("TextButton", { Size = UDim2.new(1, 0, 0, 68), LayoutOrder = i, BackgroundColor3 = on and K.TEAL:Lerp(K.INK, 0.3) or K.INK2, Text = "", AutoButtonColor = not locked }, rows) :: TextButton
		K.corner(b, 9)
		local dim = locked and 0.45 or 0
		K.text(b, def.name, 20, { Position = UDim2.fromOffset(12, 5), Size = UDim2.new(1, -84, 0, 28), FontFace = K.DISPLAY, TextTransparency = dim, TextTruncate = Enum.TextTruncate.AtEnd })
		K.text(b, locked and ("Needs a %d-rated rig"):format(def.ratingRequired) or def.blurb, 14, { Position = UDim2.fromOffset(12, 31), Size = UDim2.new(1, -20, 0, 34), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = locked and K.BAD or K.SAND })
		K.text(b, K.stars(stars[def.id] or 0, 3), 18, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 6), Size = UDim2.fromOffset(66, 26), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = K.BRASS, TextTransparency = dim })
		if not locked then
			b.Activated:Connect(function()
				pick(def)
				draw()
			end)
		end
	end
end

-- pick the first event when a course loads (or keep the current one if it fits)
local function sync()
	local trackId = Course.idOf(player)
	local current = chosen and Challenges.byId[chosen]
	if current and current.trackId == trackId then
		pick(current)
	else
		pick(Challenges.ladderFor(trackId)[1])
	end
	draw()
end

-- "next event" on the results card: may be on another course
Bus.on("pickEvent", function(def: Challenges.ChallengeDef)
	chosen = def.id
	if def.trackId == Course.idOf(player) then
		sync()
	end
end)

player:GetAttributeChangedSignal("CourseId"):Connect(function()
	task.delay(0.3, sync)
end)
for _, attr in { "Rating", "StarsJson", "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if panel.Visible then
			draw()
		end
	end)
end
Bus.on("playMode", function(active: boolean)
	inPlay = active
	panel.Visible = active and not player:GetAttribute("InGroupRace")
	if active and not player:GetAttribute("InGroupRace") then
		sync()
	elseif active then
		Bus.fire("challenge", Challenges.ladderFor(Course.idOf(player))[1])
	end
end)
Bus.on("launch", function()
	panel.Visible = false
end)
Bus.on("reset", function()
	panel.Visible = inPlay and not player:GetAttribute("InGroupRace")
	if panel.Visible then
		draw()
	end
end)
