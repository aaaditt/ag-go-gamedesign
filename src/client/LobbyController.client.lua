--!strict
-- The dock (wallet with your rank, Courses, Workshop, Gadgets, Leave or Invite), toasts,
-- and the synchronised countdown for group races.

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
local DOCK_W = 226
local dock = K.frame(gui, UDim2.fromOffset(DOCK_W, 390), UDim2.new(0, 18, 0.5, 36))
K.fit(dock)
Prompts.watch(function() -- on a phone, up in the corner: the thumbstick needs the space below
	local touch = Prompts.onTouch()
	dock.AnchorPoint = Vector2.new(0, touch and 0 or 0.5)
	dock.Position = touch and UDim2.fromOffset(12, 6) or UDim2.new(0, 18, 0.5, 40)
end)
K.list(dock, 8)

-- ============ wallet ============
local wallet = K.panel(dock, UDim2.new(1, 0, 0, 88), UDim2.new())
local rankRow = K.frame(wallet, UDim2.new(1, -28, 0, 56), UDim2.fromOffset(14, 12))
local badge = K.shape(rankRow, 27, 28, 52, 52, K.TEAL, 26)
K.edge(badge, 4)
local rankText = K.text(badge, "", 27, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local rankTitle = K.text(rankRow, "", 22, { Position = UDim2.fromOffset(64, 2), Size = UDim2.new(1, -64, 0, 28), FontFace = K.DISPLAY, TextScaled = true })
K.new("UITextSizeConstraint", { MaxTextSize = 23, MinTextSize = 16 }, rankTitle)
local xpTrack = K.frame(rankRow, UDim2.new(1, -66, 0, 12), UDim2.fromOffset(64, 36), Color3.fromRGB(12, 16, 28), 6)
local xpFill = K.frame(xpTrack, UDim2.fromScale(0, 1), UDim2.new(), K.BRASS, 6)

local money = K.frame(wallet, UDim2.new(1, -28, 0, 68), UDim2.fromOffset(14, 10))
K.icon(money, "coin", 28, UDim2.fromOffset(0, 2))
local coins = K.text(money, "", 27, { Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -38, 0, 32), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local stars = K.text(money, "", 24, { Position = UDim2.fromOffset(1, 35), Size = UDim2.fromOffset(90, 30), FontFace = K.DISPLAY })
local rating = K.text(money, "", 22, { Position = UDim2.new(1, -100, 0, 35), Size = UDim2.fromOffset(100, 30), FontFace = K.DISPLAY, TextColor3 = K.SAND, TextXAlignment = Enum.TextXAlignment.Right })

local shownRank: number? = nil
local function drawWallet()
	K.count(coins, (player:GetAttribute("Coins") :: number?) or 0)
	stars.Text = ("★ %d"):format((player:GetAttribute("TotalStars") :: number?) or 0)
	rating.Text = ("Rig %d"):format((player:GetAttribute("Rating") :: number?) or 0)
	local rank = player:GetAttribute("Rank") :: number?
	rankRow.Visible = rank ~= nil
	wallet.Size = UDim2.new(1, 0, 0, rank and 152 or 88)
	money.Position = UDim2.fromOffset(14, rank and 74 or 10)
	if rank then
		local have = (player:GetAttribute("RankXp") :: number?) or 0
		local need = (player:GetAttribute("RankNeed") :: number?) or 0
		rankText.Text = tostring(rank)
		rankTitle.Text = (player:GetAttribute("RankTitle") :: string?) or ""
		K.tween(xpFill, 0.4, { Size = UDim2.fromScale(need > 0 and math.clamp(have / need, 0, 1) or 1, 1) })
		if shownRank and rank > shownRank then
			K.burst(rankRow, UDim2.fromOffset(27, 28), 14)
		end
		shownRank = rank
	end
end
local walletQueued = false
for _, a in { "Coins", "TotalStars", "Rating", "Rank", "RankTitle", "RankXp", "RankNeed" } do
	player:GetAttributeChangedSignal(a):Connect(function()
		if walletQueued then
			return -- the server sets all of these together
		end
		walletQueued = true
		task.defer(function()
			walletQueued = false
			drawWallet()
		end)
	end)
end
drawWallet()

-- ============ dock buttons ============
local function dockButton(order: number, icon: string, text: string, color: Color3, onClick: () -> ()): TextButton
	local b = K.iconButton(dock, icon, text, UDim2.new(1, 0, 0, 50), UDim2.new(), color, onClick)
	b.LayoutOrder = order
	return b
end
dockButton(1, "map", "COURSES", K.TEAL, function()
	Bus.fire("openMap")
end)
dockButton(2, "wrench", "WORKSHOP", K.BRASS:Lerp(K.INK, 0.35), function()
	Bus.fire("openGarage")
end)
dockButton(3, "bolt", "GADGETS", K.INK3, function()
	Bus.fire("openGadgets")
end)
local leave = dockButton(4, "exit", "LEAVE", K.INK2, function()
	exitToLobbyRemote:FireServer()
end)
leave.Visible = false
local invite = dockButton(5, "people", "INVITE +10%", K.INK2, function()
	pcall(function()
		SocialService:PromptGameInvite(player)
	end)
end)
invite.Visible = false
local canInvite, inPlay = false, false
local function lastButton() -- one or the other, so the dock never grows into the thumbstick
	leave.Visible = inPlay
	invite.Visible = canInvite and not inPlay
end
task.spawn(function() -- only where Roblox lets this player invite people
	local ok, can = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	canInvite = ok and can
	lastButton()
end)

-- while racing, only a small way out remains
local quit = K.button(gui, "LEAVE", UDim2.fromOffset(92, 40), UDim2.new(1, -66, 0, 10), K.INK2, function()
	exitToLobbyRemote:FireServer()
end)
quit.AnchorPoint = Vector2.new(1, 0)
quit.TextSize = 18
quit.Visible = false

-- ============ toast ============
local toastGui = K.screen("Toasts", 40)
local TOAST_AT = UDim2.new(0.5, 0, 0, 92)
local toast = K.text(toastGui, "", 22, { AnchorPoint = Vector2.new(0.5, 0), Position = TOAST_AT, Size = UDim2.fromOffset(560, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 0, BackgroundColor3 = K.INK, FontFace = K.BODY_BOLD, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
K.corner(toast, 10)
K.edge(toast, 3)
K.new("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 13), PaddingLeft = UDim.new(0, 20), PaddingRight = UDim.new(0, 20) }, toast)
K.fit(toast)
local token = 0
local function showToast(text: string)
	token += 1
	local mine = token
	toast.Text = text
	toast.Visible = true
	toast.Position = TOAST_AT - UDim2.fromOffset(0, 26)
	K.tween(toast, 0.18, { Position = TOAST_AT })
	K.pop(toast)
	task.delay(math.clamp(1.6 + #text * 0.035, 2.6, 6), function() -- long news stays longer
		if token == mine then
			toast.Visible = false
		end
	end)
end
Bus.on("toast", showToast)

-- ============ group race countdown ============
-- times it and locks the launch; the race HUD draws the numbers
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
		for _ = data.seconds or 3, 1, -1 do
			Bus.fire("countTick")
			task.wait(1)
		end
		Bus.fire("countGo")
		Bus.fire("launchLock", false)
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
		inPlay = a == "enteredPlay"
		lastButton()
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
