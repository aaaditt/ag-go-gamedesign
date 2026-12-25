--!strict
-- What our own rig is doing right now. KartController writes it every step; the camera,
-- the instruments and the effects only read it, so none of them can change the driving.

return {
	phase = "none" :: string, -- none, ready (on the launcher), rolling, over (past the line)
	chassis = nil :: BasePart?,
	charge = 0, -- boiler pressure, 0 to Tuning.LaunchOverSteam
	charging = false,
	speed = 0,
	steer = 0,
	braking = false,
	grounded = false,
	normal = Vector3.yAxis,
	groundDist = 3.5, -- chassis centre to the road
	ground = nil :: BasePart?, -- the piece of road under us
	drifting = false,
	slide = 0, -- radians the body is swung away from where it is going
	driftTime = 0,
	stage = 0, -- skid charge, 0 to 3
	boost = 0, -- seconds of boost left
	boostStage = 0, -- the skid stage that paid for it; 0 = a pad or a gadget
	scraping = false,
	railSide = 0, -- which side the rail is on: 1 right, -1 left
	onFork = false, -- on a shortcut
	wrongWay = false,
	trick = "", -- being spun right now: rollLeft, rollRight, front or back
	trickAt = 0, -- os.clock() when it began
	style = 0, -- this race's stunt score (StyleScore)
	maskOk = false, -- a mask's ability may start now
	mask = "", -- the kind of ability running, "" for none
	maskFlight = false, -- off the ground by a mask's hop or float, until it lands
	maskFlies = nil :: boolean?,
	maskId = "", -- the mask we race with, "" for none (MaskController)
	nerve = 0, -- how full the mask's meter is, 0 to 1 (MaskController)
	maskFlies = nil :: boolean?, -- would a hop or float find room here? nil: this mask does neither (KartController)
	maskReady = false, -- full, and the pause after the last use is over (MaskController)
}
