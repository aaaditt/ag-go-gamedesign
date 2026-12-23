--!strict
-- The dock (Courses / Workshop / Gadgets / Leave), the wallet, toasts, and the
-- synchronised countdown for group races.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer

-- Roblox's own player list sits in the top-right corner and swallows clicks meant for
-- LEAVE, the settings gear and DONE. The race HUD already shows who is where.
task.spawn(function()
	local StarterGui = game:GetService("StarterGui")
	for _, kind in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Backpack } do
		for _ = 1, 20 do -- can fail while the core scripts are still starting
			if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, false) then
				break
			end
			task.wait(0.25)
		end
	end
end)
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local lobbyUiRemote = remotes:WaitForChild("LobbyUi") :: RemoteEvent
local exitToLobbyRemote = remotes:WaitForChild("ExitToLobby") :: RemoteEvent

-- a smaller chat box, so it doesn't cover the wallet
task.spawn(function()
	local chat = game:GetService("TextChatService"):WaitForChild("ChatWindowConfiguration", 20)
	if chat and chat:IsA("ChatWindowConfiguration") then
		chat.HeightScale, chat.WidthScale = 0.55, 0.8
	end
end)

local gui = K.screen("Dock", 3)
local dock = K.frame(gui, UDim2.fromOffset(172, 384), UDim2.new(0, 18, 0.5, 36))
dock.AnchorPoint = Vector2.new(0, 0.5)
K.fit(dock)
Prompts.watch(function() -- on a phone, clear of the thumbstick
	dock.Position = UDim2.new(0, 18, 0.5, Prompts.onTouch() and -34 or 36)
end)
K.list(dock, 9)

local wallet = K.frame(dock, UDim2.new(1, 0, 0, 78), UDim2.new(), K.INK, 12)
local coins = K.text(wallet, "", 22, { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -20, 0, 30), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local stars = K.text(wallet, "", 20, { Position = UDim2.fromOffset(14, 40), Size = UDim2.new(1, -20, 0, 28), FontFace = K.DISPLAY })
local function drawWallet()
	coins.Text = K.comma((player:GetAttribute("Coins") :: number?) or 0) .. " coins"
	stars.Text = ("★ %d    Rig %d"):format((player:GetAttribute("TotalStars") :: number?) or 0, (player:GetAttribute("Rating") :: number?) or 0)
end
for _, a in { "Coins", "TotalStars", "Rating" } do
	player:GetAttributeChangedSignal(a):Connect(drawWallet)
end
drawWallet()

local function dockButton(order: number, text: string, color: Color3, onClick: () -> ()): TextButton
	local b = K.button(dock, text, UDim2.new(1, 0, 0, 52), UDim2.new(), color, onClick)
	b.LayoutOrder = order
	b.TextSize = 24
	return b
end
dockButton(1, "COURSES", K.TEAL, function()
	Bus.fire("openMap")
end)
dockButton(2, "WORKSHOP", K.BRASS:Lerp(K.INK, 0.25), function()
	Bus.fire("openGarage")
end)
dockButton(3, "GADGETS", K.INK3, function()
	Bus.fire("openGadgets")
end)
local invite = dockButton(5, "INVITE  +10%", K.INK3, function()
	pcall(function()
		SocialService:PromptGameInvite(player)
	end)
end)
invite.TextSize = 19
invite.Visible = false
task.spawn(function() -- only where Roblox lets this player invite people
	local ok, can = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	invite.Visible = ok and can
end)
local leave = dockButton(4, "LEAVE COURSE", K.INK2, function()
	exitToLobbyRemote:FireServer()
end)
leave.TextSize = 19
leave.Visible = false

-- while racing, only a small way out remains
local quit = K.button(gui, "LEAVE", UDim2.fromOffset(92, 36), UDim2.new(1, -76, 0, 12), K.INK, function()
	exitToLobbyRemote:FireServer()
end)
quit.AnchorPoint = Vector2.new(1, 0)
quit.TextSize = 17
quit.Visible = false

-- ============ toast ============
local toast = K.text(gui, "", 20, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 96), Size = UDim2.fromOffset(520, 48), BackgroundTransparency = 0.05, BackgroundColor3 = K.INK, TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
K.corner(toast, 10)
K.fit(toast)
local toastGui = K.screen("Toasts", 40)
toast.Parent = toastGui
local token = 0
local function showToast(text: string)
	token += 1
	local mine = token
	toast.Text = text
	toast.Visible = true
	task.delay(2.8, function()
		if token == mine then
			toast.Visible = false
		end
	end)
end
Bus.on("toast", showToast)

-- ============ group race countdown ============
local count = K.text(gui, "", 150, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromOffset(400, 200), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.3, Visible = false })
K.fit(count)
task.spawn(function()
	local groupRace = remotes:WaitForChild("GroupRace", 60) :: RemoteEvent?
	if not groupRace then
		return
	end
	groupRace.OnClientEvent:Connect(function(data)
		if data.action ~= "countdown" then
			return
		end
		Bus.fire("launchLock", true)
		count.Visible = true
		for i = data.seconds or 3, 1, -1 do
			count.Text = tostring(i)
			K.pop(count)
			Bus.fire("countTick")
			task.wait(1)
		end
		count.Text = "GO!"
		Bus.fire("countGo")
		Bus.fire("launchLock", false)
		task.delay(1, function()
			count.Visible = false
		end)
	end)
end)

-- ============ routing ============
lobbyUiRemote.OnClientEvent:Connect(function(data: { action: string, text: string? })
	local a = data.action
	if a == "joinMpQueue" then
		local joinQueue = remotes:FindFirstChild("JoinMpQueue")
		if joinQueue and joinQueue:IsA("RemoteEvent") then
			joinQueue:FireServer()
		end
	elseif a == "enteredPlay" or a == "enteredLobby" then
		leave.Visible = a == "enteredPlay"
		Bus.fire("playMode", a == "enteredPlay")
		Bus.fire("reset")
	elseif a == "openGarage" or a == "openMap" or a == "openGadgets" then
		Bus.fire(a)
	elseif a == "toast" then
		showToast(data.text or "")
	end
end)
Bus.on("launch", function()
	dock.Visible = false
	quit.Visible = true
end)
Bus.on("reset", function()
	dock.Visible = true
	quit.Visible = false
end)
