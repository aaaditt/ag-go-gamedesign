--!strict
-- docs/15 P16: 🛠 ADMIN test panel. Only appears for players the server flagged
-- IsAdmin (everyone in Studio; the creator + GameConfig.adminUserIds live).
--   * Unlock everything (episodes, CC-gated challenges, characters) — a bypass
--   * Play any of the 9 tracks in one click
--   * +10,000 coins for trying garage parts
--   * Skip ahead checkpoints mid-race to preview a track (no leaderboard time)
-- Every action is re-validated on the server (AdminService.server.lua).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tracks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tracks"))
local Bus = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClientBus"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local adminRemote = remotes:WaitForChild("AdminCommand") :: RemoteEvent
local selectTrackRemote = remotes:WaitForChild("SelectTrack") :: RemoteEvent
local enterPlayRemote = remotes:WaitForChild("EnterPlay") :: RemoteEvent

-- not an admin (yet)? wait quietly; non-admins never see anything
if not player:GetAttribute("IsAdmin") then
	player:GetAttributeChangedSignal("IsAdmin"):Wait()
end

-- ============ UI ============
local gui = Instance.new("ScreenGui")
gui.Name = "AdminGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.Parent = player:WaitForChild("PlayerGui")

local toggle = Instance.new("TextButton")
toggle.Size = UDim2.new(0.1, 0, 0.05, 0)
toggle.Position = UDim2.new(0.25, 0, 0.01, 0)
toggle.BackgroundColor3 = Color3.fromRGB(170, 60, 60)
toggle.TextScaled = true
toggle.Font = Enum.Font.GothamBold
toggle.TextColor3 = Color3.new(1, 1, 1)
toggle.Text = "🛠 ADMIN"
toggle.Parent = gui
local toggleCorner = Instance.new("UICorner")
toggleCorner.Parent = toggle

local panel = Instance.new("ScrollingFrame")
panel.Size = UDim2.new(0, 380, 0, 500)
panel.Position = UDim2.new(0.25, 0, 0.08, 0)
panel.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.ScrollBarThickness = 6
panel.CanvasSize = UDim2.new()
panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
panel.Visible = false
panel.Parent = gui
local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 10)
panelCorner.Parent = panel
local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 10)
padding.PaddingBottom = UDim.new(0, 10)
padding.PaddingLeft = UDim.new(0, 12)
padding.PaddingRight = UDim.new(0, 16)
padding.Parent = panel
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 6)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = panel

toggle.Activated:Connect(function()
	panel.Visible = not panel.Visible
end)

local order = 0
local function place(item: GuiObject)
	order += 1
	item.LayoutOrder = order
	item.Parent = panel
end

local function heading(text: string, color: Color3?)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 24)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 17
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = color or Color3.fromRGB(255, 215, 90)
	label.Text = text
	place(label)
end

local function button(text: string, color: Color3, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 32)
	b.BackgroundColor3 = color
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 15
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = text
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b
	b.Activated:Connect(onClick)
	place(b)
	return b
end

heading("ADMIN / TEST PANEL", Color3.fromRGB(255, 120, 110))

local info = Instance.new("TextLabel")
info.Size = UDim2.new(1, 0, 0, 36)
info.BackgroundTransparency = 1
info.Font = Enum.Font.Gotham
info.TextSize = 14
info.TextWrapped = true
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextColor3 = Color3.fromRGB(210, 210, 220)
place(info)

local function renderInfo()
	local active = Tracks.byId[(workspace:GetAttribute("ActiveTrackId") :: string?) or ""]
	info.Text = ("Track: %s   ·   Coins: %d   ·   CC: %d"):format(
		active and active.name or "—",
		(player:GetAttribute("Coins") :: number?) or 0,
		(player:GetAttribute("CC") :: number?) or 0
	)
end

local unlockButton = button("", Color3.fromRGB(60, 130, 70), function()
	adminRemote:FireServer("setUnlockAll", not player:GetAttribute("AdminUnlockAll"))
end)
local function renderUnlock()
	local on = player:GetAttribute("AdminUnlockAll") == true
	unlockButton.Text = "Unlock everything: " .. (on and "ON" or "OFF")
	unlockButton.BackgroundColor3 = on and Color3.fromRGB(60, 130, 70) or Color3.fromRGB(90, 90, 100)
end

heading("Play any track")
local EP_COLORS = { Color3.fromRGB(70, 120, 70), Color3.fromRGB(140, 100, 55), Color3.fromRGB(60, 100, 150) }
for ep = 1, #Tracks.EPISODE_NAMES do
	heading(("Episode %d · %s"):format(ep, Tracks.EPISODE_NAMES[ep]), Color3.fromRGB(190, 190, 200))
	for _, track in Tracks.list do
		if track.episode == ep then
			button(("▶  %s"):format(track.name), EP_COLORS[ep], function()
				selectTrackRemote:FireServer(track.id)
				-- then drop straight into the kart (a no-op if already in play mode)
				task.delay(0.3, function()
					enterPlayRemote:FireServer()
				end)
				panel.Visible = false
			end)
		end
	end
end

heading("Test tools")
button("+10,000 coins", Color3.fromRGB(150, 120, 40), function()
	adminRemote:FireServer("giveCoins", 10000)
end)
for _, count in { 5, 20 } do
	button(("⏩  Skip ahead %d checkpoints (mid-race)"):format(count), Color3.fromRGB(80, 80, 140), function()
		adminRemote:FireServer("markSkipped")
		Bus.fire("adminSkip", count)
	end)
end

for _, attr in { "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(attr):Connect(renderUnlock)
end
for _, attr in { "Coins", "CC" } do
	player:GetAttributeChangedSignal(attr):Connect(renderInfo)
end
workspace:GetAttributeChangedSignal("ActiveTrackId"):Connect(renderInfo)
renderUnlock()
renderInfo()
