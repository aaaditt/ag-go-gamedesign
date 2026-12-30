--!strict
-- The dock (your rank and coins, and a button for each screen), toasts, and the
-- synchronised countdown for group races. The dock starts empty: each button arrives after
-- a race, when it has something to offer (Newcomer.steps).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local Course = require(Shared:WaitForChild("Course"))
local Director = require(Shared:WaitForChild("Director"))
local Gadgets = require(Shared:WaitForChild("Gadgets"))
local Newcomer = require(Shared:WaitForChild("Newcomer"))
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
local rewardRemote = remotes:WaitForChild("RewardFx") :: RemoteEvent
local exitToLobbyRemote = remotes:WaitForChild("ExitToLobby") :: RemoteEvent

-- a smaller chat box, so it doesn't cover the wallet
task.spawn(function()
	local chat = game:GetService("TextChatService"):WaitForChild("ChatWindowConfiguration", 20)
	if chat and chat:IsA("ChatWindowConfiguration") then
		chat.HeightScale, chat.WidthScale = 0.55, 0.8
	end
end)

-- With a mouse or a gamepad the dock is a column on the left: signs with words. On a phone
-- that side belongs to the thumbstick, so there it is one row of tiles along the top.
local gui = K.screen("Dock", 3)
local DOCK_W, WALLET_H, ROW_H, TILE_W, TILE_H = 226, 130, 50, 104, 92
local dock = K.frame(gui, UDim2.new(), UDim2.new())
K.fit(dock)
local dockList = K.list(dock, 8)
local dockAt, dockAway = UDim2.new(), UDim2.new()
local docked = false -- wanted on the screen

-- ============ wallet ============
local wallet = K.panel(dock, UDim2.new(), UDim2.new())
wallet.Visible = false
local badge = K.shape(wallet, 41, 40, 52, 52, K.TEAL, 26)
K.edge(badge, 4)
local rankText = K.text(badge, "", 27, { Size = UDim2.new(1, 0, 1, -2), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
local rankTitle = K.text(wallet, "", 22, { Position = UDim2.fromOffset(78, 14), Size = UDim2.new(1, -92, 0, 28), FontFace = K.DISPLAY, TextScaled = true })
K.new("UITextSizeConstraint", { MaxTextSize = 23, MinTextSize = 16 }, rankTitle)
local xpTrack = K.frame(wallet, UDim2.new(1, -94, 0, 12), UDim2.fromOffset(78, 48), Color3.fromRGB(12, 16, 28), 6)
local xpFill = K.frame(xpTrack, UDim2.fromScale(0, 1), UDim2.new(), K.BRASS, 6)

-- the coins open the shop, once there is a shop button to say so. No second stop for a
-- gamepad: the button does the same
local shopOpen = false
local money = K.new("TextButton", { BackgroundColor3 = Color3.fromRGB(12, 16, 28), Text = "", AutoButtonColor = false, Selectable = false }, wallet) :: TextButton
K.corner(money, 10)
money.Activated:Connect(function()
	if shopOpen then
		Bus.fire("uiClick")
		Bus.fire("openShop")
	end
end)
local purse = K.icon(money, "coin", 28, UDim2.new(0, 10, 0.5, 0))
purse.AnchorPoint = Vector2.new(0, 0.5)
local coins = K.text(money, "", 27, { Position = UDim2.fromOffset(48, 0), Size = UDim2.new(1, -52, 1, -2), FontFace = K.DISPLAY, TextColor3 = K.BRASS })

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
	if not now or now == shownCoins or not docked or not wallet.Visible or player:GetAttribute("Covered") then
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

local shownRank: number? = nil
local function drawWallet()
	drawCoins()
	local rank = player:GetAttribute("Rank") :: number?
	if rank then
		local have = (player:GetAttribute("RankXp") :: number?) or 0
		local need = (player:GetAttribute("RankNeed") :: number?) or 0
		rankText.Text = tostring(rank)
		rankTitle.Text = (player:GetAttribute("RankTitle") :: string?) or ""
		K.tween(xpFill, 0.4, { Size = UDim2.fromScale(need > 0 and math.clamp(have / need, 0, 1) or 1, 1) })
		if shownRank and rank > shownRank then
			K.burst(wallet, badge.Position, 14)
		end
		shownRank = rank
	end
end

-- ============ dock buttons ============
local inPlay = false
type Entry = {
	button: TextButton,
	icon: GuiObject,
	iconScale: UIScale,
	words: TextLabel,
	long: string, -- beside the icon
	short: string, -- under it, on a phone
	step: string, -- its name in Newcomer.steps
	met: boolean, -- has made its entrance
	here: () -> boolean, -- has a place in the dock right now
}
local entries: { Entry } = {}
local function yard(): boolean
	return not inPlay
end
local function anywhere(): boolean
	return true
end
local function entry(step: string, icon: string, long: string, short: string, color: Color3, here: () -> boolean, onClick: () -> ()): TextButton
	local b, words = K.iconButton(dock, icon, long, UDim2.new(), UDim2.new(), color, onClick)
	b.LayoutOrder = #entries + 1
	b.Visible = false
	local drawing = b:FindFirstChild("Icon") :: GuiObject
	table.insert(entries, { button = b, icon = drawing, iconScale = K.new("UIScale", {}, drawing), words = words, long = long, short = short, step = step, met = false, here = here })
	return b
end
local function leaveCourse()
	Bus.fire("travel", "yard")
	task.wait(0.26) -- behind the shutters
	exitToLobbyRemote:FireServer()
end
local function friendHere(): boolean
	return player:GetAttribute("FriendHere") == true
end
local canInvite = false

-- Only the RACE sign is coral, so nothing here competes with it
entry("courses", "map", "COURSES", "COURSES", K.TEAL, anywhere, function()
	Bus.fire("openMap")
end)
entry("workshop", "wrench", "WORKSHOP", "WORKSHOP", K.INK3, yard, function()
	Bus.fire("openGarage")
end)
entry("kit", "bolt", "KIT", "KIT", K.INK3, anywhere, function()
	Bus.fire("openGadgets")
end)
local function giftsReady(): number
	return (player:GetAttribute("GiftsReady") :: number?) or 0
end
-- the one dot in the game: tap here and you will receive something
local giftDot = K.dot(entry("rewards", "gift", "REWARDS", "REWARDS", K.INK3, yard, function()
	Bus.fire("openRewards", giftsReady() > 0 and "today" or nil)
end))
entry("shop", "cart", "SHOP", "SHOP", K.INK3, yard, function()
	Bus.fire("openShop")
end)
-- with a friend about, the button that asks for company takes you to them instead
entry("friend", "people", "RACE A FRIEND", "FRIEND", K.INK2, function()
	return yard() and friendHere()
end, function()
	local joinQueue = remotes:FindFirstChild("JoinMpQueue")
	if joinQueue and joinQueue:IsA("RemoteEvent") then
		joinQueue:FireServer(true) -- a button, not a step into the gate: no wait after leaving
	end
end)
entry("invite", "people", "INVITE +10%", "INVITE", K.INK2, function()
	return yard() and canInvite and not friendHere()
end, function()
	pcall(function()
		SocialService:PromptGameInvite(player)
	end)
end)
local leave = entry("leave", "exit", "LEAVE", "LEAVE", K.INK2, function()
	return inPlay
end, leaveCourse)

-- Events finished. The server says; without its word, the events that have a time or stars
-- and what was finished since are the least it can be.
local before: number? = nil -- when the save arrived
local sinceThen = 0
local function count(attr: string): number
	local n = 0
	for _ in K.json(player:GetAttribute(attr)) do
		n += 1
	end
	return n
end
local function saveIsHere(): boolean
	return player:GetAttribute("BestTimesJson") ~= nil and player:GetAttribute("TotalStars") ~= nil
end
local function steps(): Newcomer.Steps
	local stars = (player:GetAttribute("TotalStars") :: number?) or 0
	local gadgets = 0
	for _, g in Gadgets.list do
		gadgets += stars >= g.starsNeeded and 1 or 0
	end
	local known = math.max(count("BestTimesJson"), count("StarsJson"), (before or 0) + sinceThen)
	return Newcomer.steps({
		finishes = math.max((player:GetAttribute("Finishes") :: number?) or 0, known),
		gadgets = gadgets,
		mask = next(K.json(player:GetAttribute("MasksJson"))) ~= nil,
		gifts = giftsReady() + ((player:GetAttribute("GiftsTaken") :: number?) or 0),
		regular = (before or 0) > 0,
		all = player:GetAttribute("AdminUnlockAll") == true,
	})
end

-- a new button swells into its place and gives a little wave
local function arrive(e: Entry, wait: number)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local scale = e.button:FindFirstChildOfClass("UIScale") or K.new("UIScale", {}, e.button)
	scale.Scale = 0.01
	task.delay(wait, function()
		K.spring(scale, 0.45, { Scale = 1 })
		task.wait(0.3)
		K.wiggle(e.icon)
		K.burst(e.button, UDim2.fromScale(0.5, 0.5), 8)
	end)
end

local settledAt = math.huge -- when the dock is in its place, and an entrance would be seen
local function arrange()
	leave.Visible = inPlay -- the way out never waits for a save
	if not saveIsHere() then
		return
	end
	local first = before == nil
	if first then
		before = Newcomer.is(player) and 0 or math.max(count("BestTimesJson"), count("StarsJson"), 1)
	end
	local open = steps() :: any
	local onStage = docked and os.clock() >= settledAt and not player:GetAttribute("Covered")
	local new = 0
	for _, e in entries do
		if e.step == "leave" then
			continue
		end
		local want = (open[e.step] or e.met) and e.here() -- what has arrived never goes again
		if first and open[e.step] then
			e.met = true -- had it before
		elseif want and not e.met then
			if onStage then
				e.met = true
				arrive(e, new * 0.35)
				new += 1
			else
				want = false -- waits until somebody is looking
			end
		end
		e.button.Visible = want
	end
	-- the wallet comes with the first button: before that there is nothing to spend on
	wallet.Visible = entries[1].met
	shopOpen = open.shop
	giftDot.Visible = giftsReady() > 0
	drawWallet()
end

-- at the start line the grid is the view: only pictures there
local function shape()
	local touch = Prompts.onTouch()
	dockList.FillDirection = touch and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical
	-- the column hangs from a fixed top, so nothing moves when a button joins it
	dock.AnchorPoint = Vector2.new(0, touch and 0 or 0.5)
	dock.Size = touch and UDim2.fromOffset(DOCK_W + 6 * (TILE_W + 8), TILE_H) or UDim2.fromOffset(DOCK_W, WALLET_H + 6 * (ROW_H + 8))
	dockAt = touch and UDim2.fromOffset(12, 6) or UDim2.new(0, 18, 0.6, 0)
	dockAway = touch and UDim2.fromOffset(0, -160) or UDim2.fromOffset(-DOCK_W * 1.6 - 40, 0)
	K.tween(dock, 0, { Position = docked and dockAt or dockAt + dockAway }) -- also ends one still heading for the old place

	wallet.Size = touch and UDim2.fromOffset(DOCK_W, TILE_H) or UDim2.new(1, 0, 0, WALLET_H)
	badge.Position = UDim2.fromOffset(41, touch and TILE_H / 2 or 40)
	rankTitle.Visible, xpTrack.Visible = not touch, not touch -- too small to read there; REWARDS has them
	money.Position = touch and UDim2.fromOffset(74, 3) or UDim2.fromOffset(12, 74)
	money.Size = touch and UDim2.new(1, -78, 1, -6) or UDim2.new(1, -24, 0, 44)
	money.BackgroundTransparency = touch and 1 or 0
	for _, e in entries do
		e.words.Visible = not inPlay
		e.words.Text = touch and e.short or e.long
		e.words.TextSize = touch and 21 or 24
		e.words.TextXAlignment = touch and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
		e.words.Position = touch and UDim2.new(0, 0, 1, -36) or UDim2.fromOffset(56, 0)
		e.words.Size = touch and UDim2.new(1, 0, 0, 28) or UDim2.new(1, -62, 1, -4)
		e.button.Size = touch and UDim2.fromOffset(TILE_W, TILE_H) or inPlay and UDim2.fromOffset(60, ROW_H) or UDim2.new(1, 0, 0, ROW_H)
		e.iconScale.Scale = touch and 1.4 or 1
		e.icon.AnchorPoint = Vector2.new(touch and 0.5 or 0, 0.5)
		e.icon.Position = touch and UDim2.new(0.5, 0, 0, inPlay and TILE_H / 2 or 34) or UDim2.new(0, 14, 0.5, -1)
	end
end
Prompts.watch(shape)

local arranging = false
for _, a in { "Coins", "TotalStars", "BestTimesJson", "StarsJson", "Finishes", "Rank", "RankTitle", "RankXp", "RankNeed", "MasksJson", "GiftsReady", "FriendHere", "AdminUnlockAll" } do
	player:GetAttributeChangedSignal(a):Connect(function()
		if arranging then
			return -- the server sets most of these together
		end
		arranging = true
		task.defer(function()
			arranging = false
			arrange()
		end)
	end)
end
rewardRemote.OnClientEvent:Connect(function(data: any)
	if type(data) == "table" and data.finish and data.success then
		sinceThen += 1
	end
end)
arrange()
task.spawn(function() -- only where Roblox lets this player invite people
	local ok, can = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	canInvite = ok and can
	arrange()
end)

-- while racing, only a small way out remains
-- it takes two taps: one slip of the thumb must not throw a race away
local quit: TextButton
local sureUntil = 0
local askedAt = 0 -- a double click is one answer, not two
local nothingToLose = false -- the race is over: one tap will do
local QUIT_AT = UDim2.new(1, -66, 0, 8)
Bus.on("finished", function()
	nothingToLose = true
	if gui.AbsoluteSize.Y < 500 then -- a phone: the results card fills the right side
		quit.AnchorPoint, quit.Position = Vector2.zero, UDim2.fromOffset(12, 8)
	end
end)
for _, event in { "launch", "reset", "travel" } do
	Bus.on(event, function()
		nothingToLose = false
		quit.AnchorPoint, quit.Position = Vector2.new(1, 0), QUIT_AT
	end)
end
quit = K.button(gui, "LEAVE", UDim2.fromOffset(92, 44), QUIT_AT, K.INK2, function()
	if not nothingToLose and os.clock() - askedAt < 0.35 then
		return
	end
	if nothingToLose or os.clock() < sureUntil then
		sureUntil = 0
		quit.Text = "LEAVE"
		leaveCourse()
		return
	end
	askedAt, sureUntil = os.clock(), os.clock() + 2.5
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
		shape()
		arrange()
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
			settledAt = os.clock() + 0.44
			K.spring(dock, 0.42, { Position = dockAt })
		else
			settledAt = math.huge
			local selected = GuiService.SelectedObject
			if selected and selected:IsDescendantOf(dock) then
				GuiService.SelectedObject = nil -- nobody can see it any more
			end
			K.leave(dock, 0.25, { Position = dockAt + dockAway })
			task.delay(0.26, function()
				if dockRun == mine then
					dock.Visible = false
				end
			end)
		end
	end
	if docked and not player:GetAttribute("Covered") then
		task.delay(0.45, arrange) -- what is new makes its entrance once the dock has settled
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
dock.Position = dockAt + dockAway
dock.Visible = false
placeDock()
