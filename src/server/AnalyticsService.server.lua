--!strict
-- Where do new players stop? One funnel, each step logged once per player: first visit,
-- first launch, first finish, second race, first purchase. The counts come from the saved
-- profile, so coming back another day carries on where it stopped. Studio runs log nothing.

local AnalyticsService = game:GetService("AnalyticsService")
local ServerStorage = game:GetService("ServerStorage")

local milestoneBus = ServerStorage:WaitForChild("MilestoneBus") :: BindableEvent

local function step(player: Player, number: number, name: string)
	pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, number, name)
	end)
end

milestoneBus.Event:Connect(function(player: Player, kind: string, value: any)
	if kind == "visit" then
		step(player, 1, "First visit")
	elseif kind == "launch" and value == 1 then
		step(player, 2, "First launch")
	elseif kind == "finish" and value == 1 then
		step(player, 3, "First finish")
	elseif kind == "secondRace" then
		step(player, 4, "Second race")
	elseif kind == "purchase" then -- only a player's first one counts; Roblox ignores repeats
		step(player, 5, "First purchase")
	end
end)

-- what paid coins turn into (Robux income is on Roblox's own dashboard)
local coinsBoughtBus = ServerStorage:WaitForChild("CoinsBoughtBus") :: BindableEvent
coinsBoughtBus.Event:Connect(function(player: Player, coins: number, productId: number)
	pcall(function()
		AnalyticsService:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Source,
			"Coins",
			coins,
			(player:GetAttribute("Coins") :: number?) or coins,
			Enum.AnalyticsEconomyTransactionType.IAP.Name,
			"Product " .. productId
		)
	end)
end)
