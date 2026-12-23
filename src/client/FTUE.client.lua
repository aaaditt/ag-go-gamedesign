--!strict
-- First-race coaching: one short tip at a time, shown when it is useful and gone once
-- done. Runs until settings.tutorialDone is saved; Settings can replay it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bus = require(Shared:WaitForChild("ClientBus"))
local InputState = require(Shared:WaitForChild("InputState"))
local Prompts = require(Shared:WaitForChild("Prompts"))
local K = require(Shared:WaitForChild("UIKit"))

local player = Players.LocalPlayer
local saveRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SaveSettings") :: RemoteEvent

local gui = K.screen("Tips", 4)
local card = K.frame(gui, UDim2.fromOffset(620, 52), UDim2.new(0.5, 0, 1, -156), K.INK, 12)
card.AnchorPoint = Vector2.new(0.5, 1)
card.Visible = false
K.fit(card)
K.new("UIStroke", { Color = K.BRASS, Thickness = 3 }, card)
local label = K.text(card, "", 21, { Size = UDim2.new(1, -24, 1, 0), Position = UDim2.fromOffset(12, 0), FontFace = K.BODY_BOLD, TextXAlignment = Enum.TextXAlignment.Center })

local learned: { [string]: boolean } = {}
local showing: string? = nil
local racing, raceTime, steered = false, 0, 0

local function tutorialDone(): boolean
	return K.json(player:GetAttribute("SettingsJson")).tutorialDone == true
end

local function hide()
	showing = nil
	card.Visible = false
end
local function show(tip: string, seconds: number?)
	if learned[tip] or tutorialDone() then
		return
	end
	showing = tip
	label.Text = Prompts.get(tip)
	card.Visible = true
	K.pop(card)
	if seconds then
		task.delay(seconds, function()
			if showing == tip then
				hide()
			end
		end)
	end
end
local function learn(tip: string)
	learned[tip] = true
	if showing == tip then
		hide()
	end
end

Bus.on("launch", function()
	racing, raceTime = true, 0
	hide()
	task.delay(1.5, function()
		if racing then
			show("steer", 8)
		end
	end)
end)
Bus.on("reset", function()
	racing = false
	hide()
end)
Bus.on("skidBoost", function()
	learn("skid")
end)
Bus.on("airborne", function()
	show("glide", 2.5)
end)
Bus.on("gadgetUsed", function()
	learn("gadget")
end)
Bus.on("finished", function()
	racing = false
	hide()
	if not tutorialDone() then
		saveRemote:FireServer(HttpService:JSONEncode({ tutorialDone = true }))
	end
end)

RunService.Heartbeat:Connect(function(dt)
	if not racing then
		return
	end
	raceTime += dt
	steered += math.abs(InputState.shownSteer) * dt
	if steered > 1.5 then
		learn("steer")
	end
	if InputState.glideHeld and showing == "glide" then
		learn("glide")
	end
	-- a skid only pays in a corner, so wait for one
	if not showing and raceTime > 8 and math.abs(InputState.shownSteer) > 0.6 then
		show("skid", 7)
	elseif not showing and raceTime > 22 and ((player:GetAttribute("GadgetCharges") :: number?) or 0) > 0 then
		show("gadget", 7)
	end
end)

player:GetAttributeChangedSignal("SettingsJson"):Connect(function()
	if not tutorialDone() then
		table.clear(learned) -- "Replay tutorial"
		steered = 0
	end
end)
