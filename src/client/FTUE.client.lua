--!strict
-- docs/15 P8: first-time user experience. A coached overlay that runs once (until
-- the persisted tutorialDone flag is set), advancing off real ClientBus events
-- with timed fallbacks so it never gets stuck. Replayable from Settings (which
-- flips tutorialDone back to false). Pure overlay — never blocks input.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Bus = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClientBus"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local saveRemote = remotes:WaitForChild("SaveSettings") :: RemoteEvent

-- ============ state from settings ============
local done = false
local function pullDone()
	local json = player:GetAttribute("SettingsJson") :: string?
	if json then
		local ok, t = pcall(HttpService.JSONDecode, HttpService, json)
		if ok and type(t) == "table" and type(t.tutorialDone) == "boolean" then
			done = t.tutorialDone
		end
	end
end
pullDone()

-- ============ overlay ============
local gui = Instance.new("ScreenGui")
gui.Name = "FTUEGui"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local banner = Instance.new("TextLabel")
banner.Size = UDim2.new(0.6, 0, 0, 60)
banner.Position = UDim2.new(0.2, 0, 0.16, 0)
banner.BackgroundColor3 = Color3.fromRGB(24, 32, 52)
banner.BackgroundTransparency = 0.15
banner.TextColor3 = Color3.new(1, 1, 1)
banner.Font = Enum.Font.GothamMedium
banner.TextSize = 18
banner.TextWrapped = true
banner.Visible = false
banner.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = banner

local skip = Instance.new("TextButton")
skip.Size = UDim2.new(0, 90, 0, 26)
skip.Position = UDim2.new(0.8, -94, 0.16, -30)
skip.BackgroundColor3 = Color3.fromRGB(70, 70, 84)
skip.TextColor3 = Color3.new(1, 1, 1)
skip.Font = Enum.Font.Gotham
skip.TextSize = 13
skip.Text = "Skip"
skip.Visible = false
skip.Parent = gui
local skipCorner = Instance.new("UICorner")
skipCorner.CornerRadius = UDim.new(0, 6)
skipCorner.Parent = skip

-- ============ step machine ============
local steps = {
	{ text = "Welcome to Tumbledown Works. Hold SPACE to build steam, then let go in the green.", event = "launch", timeout = 14 },
	{ text = "Steer with A and D, and hold W for the engine. The hill does the rest.", timeout = 5 },
	{ text = "Hold SHIFT while turning to skid. Let go for a boost; the longer the skid, the bigger the kick.", event = "skidBoost", timeout = 8 },
	{ text = "Off a ramp? Hold SPACE to glide.", timeout = 6 },
	{ text = "Press Q to use your gadget. Drive through glowing crates to refill it.", timeout = 6 },
}

local active = false
local idx = 0
local advance: () -> ()

local function finish()
	if not active then
		return
	end
	active = false
	done = true
	banner.Text = "That's everything. You can replay this from Settings."
	banner.Visible = true
	skip.Visible = false
	saveRemote:FireServer(HttpService:JSONEncode({ tutorialDone = true }))
	task.delay(4, function()
		if not active then
			banner.Visible = false
		end
	end)
end

local function showStep()
	local s = steps[idx]
	if not s then
		finish()
		return
	end
	banner.Text = s.text
	banner.Visible = true
	skip.Visible = true
	local myIdx = idx
	if s.timeout then
		task.delay(s.timeout, function()
			if active and idx == myIdx then
				advance()
			end
		end)
	end
end

advance = function()
	if not active then
		return
	end
	idx += 1
	if idx > #steps then
		finish()
	else
		showStep()
	end
end

local function start()
	if active or done then
		return
	end
	active = true
	idx = 1
	showStep()
end

-- advance on the matching gameplay event for the current step
local function eventAdvance(name: string)
	if active and steps[idx] and steps[idx].event == name then
		advance()
	end
end
Bus.on("launch", function()
	eventAdvance("launch")
end)
Bus.on("skidBoost", function()
	eventAdvance("skidBoost")
end)
Bus.on("finished", function()
	if active then
		finish()
	end
end)

skip.Activated:Connect(finish)

-- start when entering play mode for the first time; restart if Settings replays it
Bus.on("playMode", function(on: boolean)
	if on then
		start()
	elseif active then
		-- left play mode mid-tutorial: hide but don't mark done (resumes next play)
		active = false
		banner.Visible = false
		skip.Visible = false
	end
end)

player:GetAttributeChangedSignal("SettingsJson"):Connect(function()
	local was = done
	pullDone()
	-- "Replay tutorial" sets tutorialDone=false → allow it to run again
	if was and not done then
		start()
	end
end)
