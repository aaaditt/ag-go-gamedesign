--!strict
-- Awards badges on milestones (DataService's MilestoneBus). Every award needs a badge id
-- in GameConfig.badges; a missing one or 0 is skipped, so this does nothing until the
-- owner has made badges on roblox.com.

local BadgeService = game:GetService("BadgeService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))
local milestoneBus = ServerStorage:WaitForChild("MilestoneBus") :: BindableEvent

local FOR = {
	race = "firstRace",
	clear = "firstClear",
	recruit = "firstBoss",
	allRecruited = "allChampions",
	loop = "loopMaster",
}
local RANKS = { [10] = "rank10", [25] = "rank25", [50] = "rank50" }

local function award(player: Player, name: string?)
	local badgeId = name and (Config.badges :: { [string]: number })[name] or 0
	if badgeId == 0 then
		return
	end
	local okHas, has = pcall(function()
		return BadgeService:UserHasBadgeAsync(player.UserId, badgeId)
	end)
	if okHas and has then
		return
	end
	local ok, err = pcall(function()
		return BadgeService:AwardBadgeAsync(player.UserId, badgeId)
	end)
	if not ok then
		warn(("[BadgeService] %s for %s: %s"):format(name :: string, player.Name, tostring(err)))
	end
end

milestoneBus.Event:Connect(function(player: Player, kind: string, value: any)
	if kind == "rank" then
		for rank, name in RANKS do
			if value >= rank then
				award(player, name)
			end
		end
	else
		award(player, FOR[kind])
	end
end)
