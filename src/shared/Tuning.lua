--!strict
-- Driving-feel tuning sheet v3 (docs/12-driving-mechanics-spec.md)
-- EVERY number a feel-tester might want to change lives here.

return {
	-- Speed model (docs/12): engine + slope + caps
	-- CASUAL REBALANCE (docs/15 P1): all linear speeds/accels halved vs the
	-- original twitchy tuning. Half speed ⇒ tracks last ~2× longer; the feel is
	-- preserved because caps AND accels scaled together. Angular/time rates below
	-- (steer deg/s, grip /s, drift seconds) are deliberately NOT halved.
	EngineTopSpeed = 50, -- studs/s, what W alone can reach
	EngineAccel = 18, -- studs/s^2 while holding W
	CatchUpAccel = 16, -- at least this below the hill's own limit while holding W: a mistake stings, then you surge back
	CoastDecel = 4, -- studs/s^2 bleed when not holding W on flat/uphill
	BrakeDecel = 36, -- studs/s^2 while holding S, however steep the hill
	FinishDecel = 150, -- after the finish line: stops a 72-speed rig in ~17 studs
	DownhillMaxSpeed = 80, -- absolute ceiling from gravity alone
	DownhillStatShare = 0.45, -- how much of a rig's top-speed stat lifts that ceiling
	-- How steep the road is moves that ceiling: gentle stretches settle lower, steep ones run away
	SlopeCeiling = { 0.95, 1.13 }, -- times it, on gentle road and on steep
	PlungeLift = 0.55, -- added to that where the road drops straight down
	SlopeRange = { 0.06, 0.26 }, -- what counts as gentle and steep (how far the nose points down)
	-- No boost goes past this while the whole run averages more. RaceState refuses a finish that
	-- averages 135, and a faultless driver in the fastest rig could get there. (Gold is about 95.)
	PaceMost = 120, -- studs/s
	BoostFade = 22, -- studs/s^2: how a spent boost runs out, instead of hitting a wall
	RegainRate = 45, -- studs/s^2 back up to speed after a stall
	ExcessDecay = 5, -- studs/s^2 bleed when above your current cap (kept momentum)
	SlopeAccelFactor = 1.3, -- multiplier on g·sin(slope): gentler downhill pull
	UphillDecelFactor = 0.8, -- climbing genuinely costs speed

	-- Steam launch
	LaunchChargeTime = 1.5,
	LaunchMaxSpeed = 90, -- off the launcher at once, with a full boiler
	-- and then the surge: far past anything the hill gives, for a moment
	LaunchSurge = 150, -- studs/s, let go in the green
	LaunchOverSurge = 112, -- boiled over
	LaunchPull = 260, -- studs/s^2 up to it
	LaunchSurgeTime = 1,
	LaunchSettle = 60, -- studs/s^2 back down to racing speed
	LaunchSweetZone = { 0.85, 1.0 },
	LaunchOverSteam = 1.25, -- the bar runs on past the green to here

	-- Steering
	SteerRateDeg = 95, -- deg/s baseline
	SteerHighSpeedPenalty = 0.35, -- fraction lost at high speed
	Grip = 9, -- /s, velocity direction chases heading
	CrestFollow = 0.65, -- how much of the road's own bending carries the rig at once; the rest is grip's

	-- Skid/drift (Mario-Kart mini-turbo, 3 stages)
	-- deg/s in a skid, which holds its side: stick let go, stick into the corner, stick against it
	DriftTurn = { 45, 78, 22 },
	DriftBodyYawDeg = 16, -- how far the body swings into a skid; looks only
	DriftGrip = 3.2,
	DriftStageTimes = { 0.55, 1.2, 2.1 }, -- s held to reach stage 1/2/3
	DriftBoostSpeeds = { 88, 104, 120 }, -- cap during release boost per stage; faster rigs get more, in proportion
	DriftBoostKick = { 12, 22, 34 }, -- studs/s added to whatever speed you carry
	DriftBoostCeiling = 124,
	DriftBoostDurations = { 1.0, 1.5, 2.2 }, -- s of boost per stage
	DriftChargeSteerBonus = 1.6, -- charge rate multiplier at full steering input
	DriftColors = { -- smoke, sparks, flames and the meter all agree on these
		Color3.fromRGB(246, 188, 72), -- stage 1: brass
		Color3.fromRGB(255, 110, 70), -- stage 2: coral
		Color3.fromRGB(120, 240, 214), -- stage 3: storm green
	},

	-- Boost pads
	BoostPadLift = 1.42, -- times the rig's own downhill ceiling, so a pad is felt in any rig
	BoostPadDuration = 1.5,

	-- Loops: what you carry in is what you keep, and you are thrown out of the far side
	LoopSpeed = 70, -- never slower than this on the climb, unless braking
	LoopPull = 80, -- studs/s^2 up to it
	LoopExitLift = 1.12, -- times the downhill ceiling
	LoopExitDuration = 1.1,
	-- tap skid at the very top and the exit is worth far more
	LoopWindow = 0.17, -- s either side of the top
	LoopWarn = 0.9, -- s ahead of it that the ring appears
	LoopPerfectLift = 1.45,
	LoopPerfectDuration = 1.8,

	-- Contact with rivals, walls and the stacks on the road
	SmashCost = 0.8, -- speed kept after ploughing through a stack; tougher rigs keep more
	BumpPush = 26, -- studs/s sideways, dying away
	BumpFade = 5, -- /s
	BumpCost = 0.98, -- speed kept
	CrashFrom = 13, -- studs/s into a wall before it counts as a hit

	-- Glide (airborne, hold Space)
	GlideFallSpeed = 14, -- max fall rate while gliding (studs/s)
	GlideAirSteerMult = 2.0,

	-- Tricks (airborne, tap skid). A landed one pays like a skid stage, by how many
	TrickTime = 0.55, -- s for one spin
	TrickRoom = 0.35, -- s of flight that must be left to start one
	TrickAfter = 0.12, -- s off the ground before the skid button means a trick
	TrickNearly = 0.85, -- landing this far round still counts
	TrickBail = 0.92, -- speed kept when the road comes up before that

	-- Airborne (not gliding)
	AirControlDeg = 25,
	AirControlMost = 110, -- deg/s, gliding, with everything there is
	LevelOutRate = 2.5,
	CannonAside = 16, -- studs/s you can drift sideways while fired from a cannon
	CannonReach = 20, -- and how far off its middle
	-- Jumps (docs/15 P12). The kart flies on its OWN gravity, not workspace's
	-- 196 studs/s² (which made every gap unclearable). Values picked by sweeping
	-- the generator geometry in tools/tracklint.py: every gap clears at every speed.
	AirGravity = 80, -- studs/s² while airborne
	AirMaxFallSpeed = 160, -- terminal fall speed
	JumpLaunchSpeed = 76, -- leaving a ramp (Kicker road) you always carry at least this
	JumpLift = 0, -- extra upward kick off ramps (the 16° ramp angle does the work)

	-- Masks (docs/19). Speeds, heights and lengths are in Masks.lua; this is how they feel
	MaskHopSteerDeg = 50, -- deg/s in a hop, within the road; a float steers as on the ground
	MaskPullRate = 70, -- studs/s^2 towards the racer ahead
	MaskGrip = 1.5, -- times the usual grip
	-- how hard the camera and the flames kick as each ability starts, 0 to 1
	MaskKick = { dash = 0.8, twin = 0.6, hop = 0.35, float = 0.15, charge = 0.6, pull = 0.45, grip = 0.3, boil = 0.35 } :: { [string]: number },

	-- What the level of the part in each slot does (docs/17; words and sums in Knacks.lua).
	-- Lists are by level, 1 to 5. The single numbers come with a level 3 or 5 part.
	-- None of it raises a top speed: a boost lasts longer or comes sooner, never higher.
	Work = {
		-- frame
		SkidLasts = { 1, 1.1, 1.2, 1.3, 1.4 }, -- times a skid boost's seconds
		LooseCharge = 1.1, -- 3: a skid charges at least this fast however the stick is held
		SparkUp = 0.4, -- 5: a one-spark skid pays as two, for this share of the time
		-- engine
		Pickup = { 1, 1.25, 1.5, 1.8, 2.1 }, -- times EngineAccel, CatchUpAccel and RegainRate
		GentleCeiling = 0.99, -- 3: for SlopeCeiling[1]
		WindRescue = 0.9, -- 5: for RespawnSpeedFraction; and a stall ends in a boost
		-- wheels
		TurnFade = { 0.35, 0.32, 0.29, 0.26, 0.23 }, -- SteerHighSpeedPenalty
		Bite = { 1, 1.1, 1.2, 1.3, 1.4 }, -- times Grip
		RailCost = 0.35, -- 3: times what scraping along a rail costs
		ClawTurn = 1.2, -- 5: times how tight a skid turns in; and ice is only road
		-- nose
		PadLasts = { 1, 1.1, 1.2, 1.3, 1.4 }, -- times the seconds of a pad or a loop
		Tow = 2, -- 3: times the slipstream
		Fade = 0.75, -- 5: times BoostFade
		-- wing
		AirTurn = { 1, 1.25, 1.5, 1.75, 2 }, -- times AirControlDeg
		TrickLasts = { 1, 1.2, 1.4, 1.7, 2 }, -- times a trick boost's seconds
		-- 3: a trick pays one step more. 5: one cut short costs nothing and still pays
		-- block
		Shrug = { 1, 0.85, 0.7, 0.6, 0.5 }, -- share of a stall, and of what a stack costs
		Ballast = 0.3, -- 3: share of a bump
		-- 5: a stack flings you on
		LiftBehind = 0, -- a rig that gets the group race's lift works as if each part were this many levels behind the best one there
	},

	-- Recovery (docs/15 P12)
	FallBelowNode = 70, -- airborne this far below your last checkpoint = respawn there
	OffTrackRespawnTime = 1.2, -- s resting on something that isn't the track = respawn

	-- Hover suspension (docs/11; surface-relative since the Wild Geometry update)
	RideHeight = 2.5,
	HoverGain = 10,
	HoverMaxVel = 60,
	GroundRayMargin = 4,
	InvertMinSpeed = 16, -- slower than this on walls/ceiling (normal.Y < 0.15) = you fall off (halved with speeds so loops stay drivable)

	-- Body & camera
	KartSize = Vector3.new(6, 2, 9),
	CameraDistance = 22,
	CameraHeight = 10.5,
	CameraSlope = 0.75, -- how far the shot tilts with the hill: 0 stays level, 1 follows it
	CameraFOVBase = 66,
	CameraFOVMax = 88, -- at DownhillMaxSpeed; boosts go past it
	CameraFOVLimit = 106, -- however many boosts pile up
	CameraRollDeg = 2.4, -- tilt into a corner at full speed (more in a skid)
	CameraLead = 3, -- studs the shot looks into a corner

	-- Respawn
	FallY = -120,
	RespawnSpeedFraction = 0.6,
}
