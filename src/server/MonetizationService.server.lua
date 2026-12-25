--!strict
-- Everything bought with Robux (docs/19 section 5). Developer products are coin packs, passes
-- are the starter pack and VIP. All ids live in GameConfig; 0 means "not for sale", and then
-- Roblox is never asked about it.
--
-- What must hold here: a purchase is never lost and never given twice. DataService does the
-- giving (GrantPurchase) and says yes only once it is in a written save; it remembers each
-- receipt, so asking it again is always safe.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local Shop = require(Shared:WaitForChild("Shop"))
local grantPurchase = ServerStorage:WaitForChild("GrantPurchase") :: BindableFunction
local milestoneBus = ServerStorage:WaitForChild("MilestoneBus") :: BindableEvent

local coinsBoughtBus = Instance.new("BindableEvent") -- (player, coins, pack) for AnalyticsService
coinsBoughtBus.Name = "CoinsBoughtBus"
coinsBoughtBus.Parent = ServerStorage

-- ============ passes ============
type Pass = { key: string, id: number, attribute: string }
local passes: { Pass } = {}
for key, attribute in { starterPack = "HasStarterPack", vipDoubleCoins = "VIPDoubleCoins" } do
	local id = (Config.gamepasses :: { [string]: number })[key] or 0
	if id ~= 0 then
		table.insert(passes, { key = key, id = id, attribute = attribute })
	end
end

-- Whether Roblox answered, and whether they own it.
local function ask(player: Player, pass: Pass): (boolean, boolean)
	local ok, owns = pcall(function(): boolean
		if pass.key == "starterPack" then
			-- its things are kept for good, so a free trial, which also counts as "owns", is not enough
			return (MarketplaceService :: any):GetPassOwnershipAsync(player, pass.id).Owned == true
		end
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
	end)
	if not ok then
		warn(("[Monetization] Could not ask about %s for %s: %s"):format(pass.key, player.Name, tostring(owns)))
	end
	return ok, ok and owns == true
end

-- The starter pack's things go into the save. DataService gives them once in a lifetime, so
-- this may run at every visit. It keeps trying for as long as they are here.
local STARTER: Shop.Item = Shop.PASSES[1]
for _, item in Shop.PASSES do
	if item.id == "starterPack" then
		STARTER = item
	end
end
local giving: { [Player]: boolean } = {}
local function giveStarter(player: Player)
	if giving[player] then
		return
	end
	giving[player] = true
	local pause = 2
	while player.Parent do
		local ok, given = pcall(function()
			return grantPurchase:Invoke(player, { finish = STARTER.finish, paint = STARTER.paint, once = "starter" }, "pass_starter")
		end)
		if ok and given == true then
			break
		end
		task.wait(pause)
		pause = math.min(pause * 2, 60)
	end
	giving[player] = nil
end

local function has(player: Player, pass: Pass)
	player:SetAttribute(pass.attribute, true) -- VIP: DataService reads it at every payout
	if pass.key == "starterPack" then
		task.spawn(giveStarter, player)
	end
end

-- on joining: until Roblox answers, because one failed call must not cost somebody their VIP
local SECOND_LOOK = 45 -- seconds: bought just before they left, Roblox may not know it yet as they return
local function checkPass(player: Player, pass: Pass)
	local pause, looked = 2, false
	while player.Parent do
		local answered, owns = ask(player, pass)
		if answered then
			if owns then
				has(player, pass)
			end
			if owns or looked then
				return
			end
			looked = true
			task.wait(SECOND_LOOK)
		else
			task.wait(pause)
			pause = math.min(pause * 2, 60)
		end
	end
end
local function welcome(player: Player)
	for _, pass in passes do
		task.spawn(checkPass, player, pass)
	end
end
Players.PlayerAdded:Connect(welcome)
for _, p in Players:GetPlayers() do
	welcome(p)
end

-- Just bought. Roblox can go on saying "no" for a little while, so a "no" is asked again too.
local ASK_EVERY, ASK_TIMES = 5, 13 -- seconds; now and then for a minute
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
	if not purchased then
		return
	end
	for _, pass in passes do
		if pass.id == passId then
			for try = 1, ASK_TIMES do
				local _, owns = ask(player, pass)
				if owns then
					has(player, pass)
					milestoneBus:Fire(player, "purchase")
					return
				end
				if try < ASK_TIMES then
					task.wait(ASK_EVERY)
				end
				if not player.Parent then
					return -- the check on joining gives it to them next time
				end
			end
			warn(("[Monetization] %s bought %s, but Roblox does not show it yet. The next visit will."):format(player.Name, pass.key))
		end
	end
end)

-- ============ developer products: coin packs ============
type Pack = { coins: number, name: string }
local packs: { [number]: Pack } = {} -- by product id
for _, item in Shop.COINS do
	local id = Config.products[item.id] or 0
	if id ~= 0 and item.coins then
		if packs[id] then
			warn(("[Monetization] GameConfig.products has the id %d twice: %s and %s"):format(id, packs[id].name, item.id))
		else
			packs[id] = { coins = item.coins, name = item.id }
		end
	end
end
for id, coins in Config.productCoins do -- anything sold outside the shop
	if id ~= 0 and coins > 0 and not packs[id] then
		packs[id] = { coins = coins, name = "product" .. id }
	end
end

-- Roblox asks again only when they next buy something or join, so a save that failed is
-- worth a few more tries now. Giving the same receipt again changes nothing.
local SAVE_PAUSES = { 5, 15, 30 }
local function giveCoins(player: Player, pack: Pack, receiptId: string): boolean
	for try = 0, #SAVE_PAUSES do
		if try > 0 then
			task.wait(SAVE_PAUSES[try])
			if not player.Parent then
				return false
			end
		end
		local ok, granted = pcall(function()
			return grantPurchase:Invoke(player, pack.coins, receiptId)
		end)
		if ok and granted == true then
			return true
		end
		if not ok then
			warn(("[Monetization] Granting %s to %s failed: %s"):format(pack.name, player.Name, tostring(granted)))
		end
	end
	return false
end

-- Only one script may own ProcessReceipt; this is it. Roblox can hand over the same receipt
-- more than once, even after a yes, so it is only counted the first time.
local counted: { [string]: boolean } = {}
MarketplaceService.ProcessReceipt = function(receipt)
	local pack = packs[receipt.ProductId]
	if not pack then
		-- Don't take money for nothing: it stays open until the id is in GameConfig.
		warn(("[Monetization] Product %d is not in GameConfig.products; its purchase stays open"):format(receipt.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player or not giveCoins(player, pack, receipt.PurchaseId) then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- Roblox asks again when they are back
	end
	if not counted[receipt.PurchaseId] then
		counted[receipt.PurchaseId] = true
		milestoneBus:Fire(player, "purchase")
		coinsBoughtBus:Fire(player, pack.coins, pack.name)
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end
