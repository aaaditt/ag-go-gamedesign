--!strict
-- What to call each control, for whatever the player is holding right now.

local UserInputService = game:GetService("UserInputService")

local Prompts = {}

local WORDS: { [string]: { [Enum.PreferredInput]: string } } = {
	launch = {
		[Enum.PreferredInput.KeyboardAndMouse] = "HOLD SPACE to build steam. Let go in the green!",
		[Enum.PreferredInput.Gamepad] = "HOLD A to build steam. Let go in the green!",
		[Enum.PreferredInput.Touch] = "HOLD the STEAM button. Let go in the green!",
	},
	steer = {
		[Enum.PreferredInput.KeyboardAndMouse] = "A and D steer. W is the engine, S the brake.",
		[Enum.PreferredInput.Gamepad] = "Left stick steers. R2 is the engine, L2 the brake.",
		[Enum.PreferredInput.Touch] = "Steer with the arrows. The engine runs by itself.",
	},
	skid = {
		[Enum.PreferredInput.KeyboardAndMouse] = "Hold SHIFT in a corner to skid. Let go for a boost!",
		[Enum.PreferredInput.Gamepad] = "Hold R1 in a corner to skid. Let go for a boost!",
		[Enum.PreferredInput.Touch] = "Hold SKID in a corner. Let go for a boost!",
	},
	trick = {
		[Enum.PreferredInput.KeyboardAndMouse] = "In the air, tap SHIFT for a trick. Land it for a boost!",
		[Enum.PreferredInput.Gamepad] = "In the air, tap R1 for a trick. Land it for a boost!",
		[Enum.PreferredInput.Touch] = "In the air, tap SKID for a trick. Land it for a boost!",
	},
	glide = {
		[Enum.PreferredInput.KeyboardAndMouse] = "You're flying! Hold SPACE to glide.",
		[Enum.PreferredInput.Gamepad] = "You're flying! Hold A to glide.",
		[Enum.PreferredInput.Touch] = "You're flying! Hold the GLIDE button.",
	},
	gadget = {
		[Enum.PreferredInput.KeyboardAndMouse] = "Press Q to use your gadget. Glowing crates refill it.",
		[Enum.PreferredInput.Gamepad] = "Press X to use your gadget. Glowing crates refill it.",
		[Enum.PreferredInput.Touch] = "Tap the big GADGET dial on the right. Glowing crates refill it.",
	},
	mask = {
		[Enum.PreferredInput.KeyboardAndMouse] = "Your mask is ready! Press E.",
		[Enum.PreferredInput.Gamepad] = "Your mask is ready! Press B.",
		[Enum.PreferredInput.Touch] = "Your mask is ready! Tap the glowing mask.",
	},
	skip = {
		[Enum.PreferredInput.KeyboardAndMouse] = "Press any key to skip",
		[Enum.PreferredInput.Gamepad] = "Press any button to skip",
		[Enum.PreferredInput.Touch] = "Tap to skip",
	},
	recover = {
		[Enum.PreferredInput.KeyboardAndMouse] = "R  back on the road      hold R  restart      H  horn",
		[Enum.PreferredInput.Gamepad] = "Y  back on the road      hold Y  restart      L1  horn",
		[Enum.PreferredInput.Touch] = "",
	},
}

function Prompts.get(what: string): string
	local words = WORDS[what]
	return words[UserInputService.PreferredInput] or words[Enum.PreferredInput.KeyboardAndMouse]
end

function Prompts.onTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- runs now, and again whenever the player switches device
function Prompts.watch(fn: () -> ())
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fn)
	fn()
end

return Prompts
