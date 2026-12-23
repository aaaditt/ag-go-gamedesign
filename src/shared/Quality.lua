--!strict
-- Fancy graphics or light ones. "FANCY GRAPHICS" in Settings decides; until it is touched,
-- computers get the fancy ones and phones don't.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Quality = {}

function Quality.fancy(): boolean
	local player = Players.LocalPlayer
	local ok, settings = pcall(function()
		return HttpService:JSONDecode(player:GetAttribute("SettingsJson") :: string)
	end)
	if ok and type(settings) == "table" and type(settings.fancy) == "boolean" then
		return settings.fancy
	end
	return UserInputService.PreferredInput ~= Enum.PreferredInput.Touch
end

-- runs now, and again whenever the answer may have changed
function Quality.watch(fn: (boolean) -> ())
	local last: boolean? = nil
	local function check()
		local now = Quality.fancy()
		if now ~= last then
			last = now
			fn(now)
		end
	end
	Players.LocalPlayer:GetAttributeChangedSignal("SettingsJson"):Connect(check)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(check)
	check()
end

return Quality
