--!strict
-- Shared mutable input state: TouchHUD (and future gamepad mapper) writes,
-- KartController merges with keyboard each frame.

return {
	steer = 0, -- -1..1
	shownSteer = 0, -- what the rig is really doing (keyboard, touch and pad merged)
	shownGlide = false, -- glide held, on whatever they play with
	skidding = false, -- tyres sliding on the road right now
	throttle = false,
	brake = false,
	drift = false,
	launchHeld = false, -- pre-launch boiler charge
	glideHeld = false, -- airborne glide
	racerAhead = false, -- somebody the Lodestone can pull us towards (MaskController)
}
