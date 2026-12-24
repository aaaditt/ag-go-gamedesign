--!strict
-- The dock (wallet with your rank, Courses, Workshop, Gadgets, Leave or Invite), toasts,
-- and the synchronised countdown for group races.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Director = require(Shared:WaitForChild("Director"))
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local KartParts = require(Shared:WaitForChild("KartParts"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local Tracks = require(Shared:WaitForChild("Tracks"))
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
local dockAt = dock.Position
local docked = false -- wanted on the screen
local AWAY = UDim2.fromOffset(-DOCK_W * 1.6 - 40, 0)
Prompts.watch(function() -- on a phone, up in the corner: the thumbstick needs the space below
	local touch = Prompts.onTouch()
	dock.AnchorPoint = Vector2.new(0, touch and 0 or 0.5)
	dockAt = touch and UDim2.fromOffset(12, 6) or UDim2.new(0, 18, 0.5, 40)
	dock.Position = docked and dockAt or dockAt + AWAY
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
local purse = K.icon(money, "coin", 28, UDim2.fromOffset(0, 2))
local coins = K.text(money, "", 27, { Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -38, 0, 32), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
local stars = K.text(money, "", 24, { Position = UDim2.fromOffset(1, 35), Size = UDim2.fromOffset(90, 30), FontFace = K.DISPLAY })
local rating = K.text(money, "", 22, { Position = UDim2.new(1, -100, 0, 35), Size = UDim2.fromOffset(100, 30), FontFace = K.DISPLAY, TextColor3 = K.SAND, TextXAlignment = Enum.TextXAlignment.Right })

-- Coins earned while nobody can see the wallet (a race, the title) wait until it is back,
-- and then fly in.
coins.Text = "0"
local shownCoins: number? = nil
local function purseAt(): Vector2
	return purse.AbsolutePosition + purse.AbsoluteSize / 2
end
local function dropIn(from: Vector2, count: number)
	K.coins(gui, from, purseAt(), count, function()
		K.wiggle(purse)
	end)
end
local function drawCoins()
	local now = player:GetAttribute("Coins") :: number?
	if not now or now == shownCoins or not docked or player:GetAttribute("Covered") then
		return
	end
	local gain = now - (shownCoins or now)
	shownCoins = now
	if gain <= 0 then
		K.count(coins, now)
		return
	end
	local middle = gui.AbsolutePosition + gui.AbsoluteSize * Vector2.new(0.5, 0.6)
	dropIn(middle, math.clamp(math.ceil(gain / 60), 3, 8))
	task.delay(0.65, function() -- when the first one lands
		if shownCoins == now then
			K.count(coins, now)
		end
	end)
end
Bus.on("jobDone", function(at: Vector2)
	dropIn(at, 5)
end)

-- ============ "something new" dots ============
type News = { dot: Frame?, count: () -> number, seen: number? }
local function starsNow(): number
	return (player:GetAttribute("TotalStars") :: number?) or 0
end
local news: { [string]: News } = {
	openMap = { count = function() -- worlds
		local n = 0
		for i in Tracks.WORLDS do
			n += Tracks.worldUnlocked(i, starsNow()) and 1 or 0
		end
		return n
	end },
	openGadgets = { count = function()
		local n = 0
		for _, g in Gadgets.list do
			n += starsNow() >= g.starsNeeded and 1 or 0
		end
		return n
	end },
	openGarage = { seen = 0, count = function() -- parts you could buy right now
		local owned, have, n = K.json(player:GetAttribute("OwnedJson")), (player:GetAttribute("Coins") :: number?) or 0, 0
		for _, slot in KartParts.SLOTS do
			for _, part in KartParts.bySlot[slot] do
				n += not owned[part.id] and part.cost <= have and 1 or 0
			end
		end
		return n
	end },
}
local function drawNews()
	if player:GetAttribute("CardsJson") == nil then
		return -- the save isn't here yet: nothing to compare with
	end
	for _, item in news do
		local n = item.count()
		item.seen = math.min(item.seen or n, n)
		local dot = item.dot
		if dot then
			local fresh = n > (item.seen :: number)
			if fresh and not dot.Visible then
				dot.Size = UDim2.fromOffset(2, 2)
				K.spring(dot, 0.4, { Size = UDim2.fromOffset(20, 20) })
			end
			dot.Visible = fresh
		end
	end
end
for event, item in news do
	Bus.on(event, function()
		item.seen = nil
		drawNews()
	end)
end

local shownRank: number? = nil
local function drawWallet()
	drawCoins()
	drawNews()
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
for _, a in { "Coins", "CardsJson", "OwnedJson", "TotalStars", "Rating", "Rank", "RankTitle", "RankXp", "RankNeed" } do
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
local dockWords: { [TextButton]: TextLabel } = {}
local function dockButton(order: number, icon: string, text: string, color: Color3, onClick: () -> ()): TextButton
	local b, words = K.iconButton(dock, icon, text, UDim2.new(1, 0, 0, 50), UDim2.new(), color, onClick)
	b.LayoutOrder = order
	dockWords[b] = words
	return b
end
local function leaveCourse()
	Bus.fire("travel", "yard")
	task.wait(0.26) -- behind the shutters
	exitToLobbyRemote:FireServer()
end
news.openMap.dot = K.dot(dockButton(1, "map", "COURSES", K.TEAL, function()
	Bus.fire("openMap")
end))
news.openGarage.dot = K.dot(dockButton(2, "wrench", "WORKSHOP", K.BRASS:Lerp(K.INK, 0.35), function()
	Bus.fire("openGarage")
end))
news.openGadgets.dot = K.dot(dockButton(3, "bolt", "GADGETS", K.INK3, function()
	Bus.fire("openGadgets")
end))
drawNews()
local leave = dockButton(4, "exit", "LEAVE", K.INK2, leaveCourse)
leave.Visible = false
local invite = dockButton(5, "people", "INVITE +10%", K.INK2, function()
	pcall(function()
		SocialService:PromptGameInvite(player)
	end)
end)
invite.Visible = false
local canInvite, inPlay = false, false
-- with a friend about, the button that asks for company takes you to them instead
local race = dockButton(6, "people", "RACE A FRIEND", K.CORAL, function()
	local joinQueue = remotes:FindFirstChild("JoinMpQueue")
	if joinQueue and joinQueue:IsA("RemoteEvent") then
		joinQueue:FireServer()
	end
end)
race.Visible = false
local function lastButton() -- one or the other, so the dock never grows into the thumbstick
	leave.Visible = inPlay
	local friend = player:GetAttribute("FriendHere") == true
	race.Visible = friend and not inPlay
	invite.Visible = canInvite and not friend and not inPlay
	-- at the start line the grid is the view: only pictures there
	for button, words in dockWords do
		words.Visible = not inPlay
		button.Size = inPlay and UDim2.fromOffset(60, 50) or UDim2.new(1, 0, 0, 50)
	end
end
player:GetAttributeChangedSignal("FriendHere"):Connect(lastButton)
task.spawn(function() -- only where Roblox lets this player invite people
	local ok, can = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	canInvite = ok and can
	lastButton()
end)

-- while racing, only a small way out remains
-- it takes two taps: one slip of the thumb must not throw a race away
local quit: TextButton
local sureUntil = 0
quit = K.button(gui, "LEAVE", UDim2.fromOffset(92, 40), UDim2.new(1, -66, 0, 10), K.INK2, function()
	if os.clock() < sureUntil then
		sureUntil = 0
		quit.Text = "LEAVE"
		leaveCourse()
		return
	end
	sureUntil = os.clock() + 2.5
	quit.Text = "SURE?"
	task.delay(2.6, function()
		if os.clock() >= sureUntil then
			quit.Text = "LEAVE"
		end
	end)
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
	if Director.toast(text) then -- mid-race: it waits its turn with the other messages
		return
	end
	token += 1
	local mine = token
	toast.Text = text
	toast.Visible = true
	toast.Position = TOAST_AT - UDim2.fromOffset(0, 26)
	K.tween(toast, 0.18, { Position = TOAST_AT })
	K.pop(toast)
	task.delay(math.clamp(1.6 + #text * 0.035, 2.6, 6), function() -- long news stays longer
		if token ~= mine then
			return
		end
		K.leave(toast, 0.25, { Position = UDim2.new(0.5, 0, 0, -toast.AbsoluteSize.Y - 80) })
		task.wait(0.26)
		if token == mine then
			toast.Visible = false
		end
	end)
end
Bus.on("toast", showToast)

-- ============ group race countdown ============
-- times it and locks the launch; the race HUD draws the numbers
local countRun = 0
Bus.on("playMode", function(on: boolean)
	if not on then
		countRun += 1
		Bus.fire("launchLock", false)
	end
end)
task.spawn(function()
	local groupRace = remotes:WaitForChild("GroupRace", 60) :: RemoteEvent?
	if not groupRace then
		return
	end
	groupRace.OnClientEvent:Connect(function(data)
		if data.action == "ready?" then -- the count waits until every racer has the course
			Bus.fire("launchLock", true)
			Course.waitFor(data.course, 8)
			groupRace:FireServer()
			return
		elseif data.action ~= "countdown" then
			return
		end
		countRun += 1
		local mine = countRun
		Bus.fire("launchLock", true)
		for _ = data.seconds or 3, 1, -1 do
			Bus.fire("countTick")
			task.wait(1)
			if countRun ~= mine then
				return -- left, or lined up again; whoever moved the count on unlocks
			end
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
-- ============ the dock comes and goes ============
local racing = false
local dockRun = 0
local function placeDock()
	local want = not racing and not player:GetAttribute("Arriving")
	if want ~= docked then
		docked = want
		dockRun += 1
		local mine = dockRun
		if want then
			dock.Visible = true
			K.spring(dock, 0.42, { Position = dockAt })
		else
			K.leave(dock, 0.25, { Position = dockAt + AWAY })
			task.delay(0.26, function()
				if dockRun == mine then
					dock.Visible = false
				end
			end)
		end
	end
	if docked and not player:GetAttribute("Covered") then
		task.delay(0.45, drawCoins) -- once the wallet has settled
	end
end
for _, attr in { "Arriving", "Covered" } do
	player:GetAttributeChangedSignal(attr):Connect(placeDock)
end
Bus.on("chargeStart", function() -- clear the view of the grid
	racing = true
	placeDock()
end)
Bus.on("launch", function()
	racing = true
	quit.Visible = true
	placeDock()
end)
Bus.on("reset", function()
	racing = false
	quit.Visible = false
	placeDock()
end)
dock.Position = dockAt + AWAY
dock.Visible = false
placeDock()
