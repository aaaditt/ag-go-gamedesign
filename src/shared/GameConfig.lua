--!strict
-- docs/15 P7–P9: the OWNER PLUG-IN SHEET. Every external asset / Roblox-account
-- id the shipped systems need lives here. Everything defaults to 0 / "" so the
-- systems run as safe no-ops until you paste real ids. Nothing else needs editing.
--
-- All audio is free to use on Roblox: music is APM Music, effects are Pro Sound
-- Effects and Daily Sounds (made from scratch). Avoid other uploads: many are copied.

return {
	-- ===== Sounds =====
	-- { asset id, volume, pitch }. Keep pitch near 1: speeding a sound up is what
	-- made the old ones feel rushed. id 0 = silent.
	sounds = {
		uiClick = { 138409154614452, 0.5 }, -- Toggle Click
		uiOpen = { 9119719993, 0.35 }, -- Switches Clicks
		countTick = { 106623224876186, 0.8 }, -- Tiny Click
		countGo = { 9114402205, 0.35 }, -- car horn
		fitted = { 9118046636, 0.7 }, -- Ratchet Wrench
		buy = { 9113728625, 0.6 }, -- Cash Register
		launch = { 9116496050, 0.7 }, -- Pressure Air Release
		skidBoost = { 80984744279155, 0.7 }, -- Fast Whoosh
		boostPad = { 9125648149, 0.6 }, -- Zoom Up
		shield = { 9126072453, 0.5 }, -- Sparkle Tone
		shieldBlocked = { 9125782644, 0.8 }, -- Pot Clank
		frozen = { 9114277402, 0.6 }, -- Electric Zaps
		gadget = { 9126229255, 0.7 }, -- Whoosh By, for a gadget without a sound of its own
		incoming = { 80890994815283, 0.5 }, -- Warning Beeps
		crate = { 9120957636, 0.45 }, -- Wood Crash
		coin = { 130378474223829, 0.5 }, -- Coin Pickup
		gatePassed = { 9126073001, 0.5 }, -- Bell Tone Ding
		gateMissed = { 91501650514390, 0.4 }, -- Error Buzz
		star = { 9126073318, 0.6 }, -- Bell Tone Ding, longer
		bump = { 9126155907, 0.7 }, -- Undercarriage Bump: rig against rig, and lower against a wall
		land = { 9126155907, 0.5 }, -- Undercarriage Bump
		finishWin = { 9120974700, 0.7 }, -- crowd surge
		finishLose = { 96795857757261, 0.4 }, -- Power Down
		stingFirst = { 9114898154, 0.45 }, -- Kazoo Fanfare 5: first over the line
		stingGood = { 9114898444, 0.4 }, -- Kazoo Fanfare 3: a good finish
		rankUp = { 9114898840, 0.45 }, -- Kazoo Fanfare 9, over the bell below
		rankBell = { 132377870366381, 0.5 }, -- Clear Bell Ding
		perfectLaunch = { 132377870366381, 0.55 }, -- Clear Bell Ding
		skidStage = { 9118046636, 0.5 }, -- Ratchet Wrench: the skid winds up a notch
		overtook = { 9126073026, 0.4 }, -- Bell Tone Ding, short
		overtaken = { 9119226279, 0.5 }, -- Slow Whoosh, Airy Rumble
		finalStretch = { 9113584754, 0.5 }, -- Brass Hand Bell: the last-lap bell
		gateBell = { 9114556826, 0.5 }, -- Gas Pump Bell: the group race vote opens
		wipeShut = { 9113059926, 0.35 }, -- Air Chuff: the shutters close
		wipeOpen = { 9119226279, 0.35 }, -- Slow Whoosh, Airy Rumble: and open
		-- gadgets (the Glass Dome is `shield`)
		kickvalve = { 9113059926, 0.8 }, -- Air Chuff
		clapper = { 9113552058, 0.7 }, -- Boom, Deep Resonant Impact
		slick = { 86074928120719, 0.7 }, -- Bubble Pops
		tether = { 9125731958, 0.5 }, -- Phasey Whoosh, Undulating Energy
		coldsnap = { 9125611419, 0.7 }, -- Ice Freeze, Large Piece Crackles
		popper = { 9119669074, 0.9 }, -- Suction Pop, Thumb Out of Bottle
		overdrive = { 9125578928, 0.6 }, -- Giant Steam Chuff
		arc = { 9114237487, 0.45 }, -- Electric Arcing
		stopwatch = { 131569005745256, 0.8 }, -- Clock Ticking
	} :: { [string]: { number } },

	-- several takes of one thing; one is picked at random
	takes = {
		pass = { 9119228137, 9119227893, 9119227910 }, -- Slow Whoosh, Beefy, Airy Pass By
		thunderFar = { 9120018172, 9120018216 }, -- Thunder, Distant Boom
		thunderNear = { 9120016256, 9120020523, 93488774972627 }, -- Thunder Cracks, Lightning, Crack
		partyHorn = { 9117240781, 9117240797, 9117241248, 9117241274, 9117241450, 9117241455, 9117241719 }, -- Party Horns
	} :: { [string]: { number } },

	horn = { 9114661198, 0.9 }, -- bus horn, heard around the rig
	-- Horns that come with a prize paint (Rivals). The same sounds as elsewhere in this file,
	-- played as notes: { seconds in, pitch, seconds long }
	horns = {
		toot = { id = 9114661198, volume = 0.9, notes = { { 0, 1.12, 0.16 }, { 0.24, 1.12, 0.34 } } }, -- the bus horn, twice
		bell = { id = 132377870366381, volume = 0.9, notes = { { 0, 1.1, 0.3 }, { 0.3, 0.88, 0.7 } } }, -- Clear Bell Ding, high then low
		kazoo = { id = 9114898840, volume = 0.6, notes = { { 0, 1.1, 1.2 } } }, -- Kazoo Fanfare 9
		whistle = { id = 9120252715, volume = 1, notes = { { 0, 1.1, 0.4 }, { 0.5, 1.1, 1.3 } } }, -- Train Steam, Lonely Whistle
		conch = { id = 9113890366, volume = 0.9, notes = { { 0, 0.9, 1.8 } } }, -- Conch Shell, Long Notes
	} :: { [string]: { id: number, volume: number, notes: { { number } } } },
	-- rivals when they are hit or passed: cartoon yelps and grumbles (a person playing a
	-- seahorse, Pro Sound Effects), pitched per rival
	-- What rivals say without words, all from Pro Sound Effects. Laughs come in a high and a
	-- low set, picked by the rival's own pitch (their horn in HeatView).
	rivalVoice = {
		volume = 0.55,
		yelp = { 9118863343, 9118865866, 9118866347, 9118862378, 9118865249, 9118863348 },
		laughHigh = { 9119956929, 9119956786, 9119956778, 9114396841 }, -- Teen Girl Giggle, Female Laugh
		laughLow = { 9116452733, 9116452853, 9116452494 }, -- Male Laugh Reaction, Male Laugh
		cheerHigh = { 9114398347, 9114398144, 9114398346 }, -- Playful Squeals
		cheerLow = { 9116452672, 9116452741 }, -- Male Laugh 3, Male Laugh Reaction 1
		grumble = { 9118480732, 9118480409, 9118480950, 9118479846 }, -- Deep Mumbled Nonsense
	},
	friendCoinMultiplier = 1.1, -- while a friend is in the same server

	-- loops that follow the rig: { asset id, loudest volume }
	loops = {
		purr = { 9116389552, 0.35 }, -- Deep Fluttering Purr: standing still and pulling away
		engine = { 9112787518, 0.32 }, -- Go Kart Engine Constant
		whir = { 9125784565, 0.14 }, -- Propeller Whir: top speed and boosts
		boiler = { 9119525460, 0.22 }, -- Air Hiss: steam building on the launcher
		wind = { 9125742262, 0.45 }, -- Airy Whooshing
		glide = { 9125597791, 0.45 }, -- Hang Glider, Fabric Flapping
		rollRough = { 9114206844, 0.28 }, -- Dumpster Rumble: wood and stone under the wheels
		rollGrit = { 9118029220, 0.22 }, -- Raining Sand: grit under the wheels
		rollIce = { 9119525460, 0.09 }, -- Air Hiss: runners on ice
		skidStone = { 9120399077, 0.26 }, -- Long Tire Squeal
		skidDirt = { 9118771237, 0.45 }, -- Sand Slide
		skidIce = { 9119195079, 0.45 }, -- Slice Ice, Big Slide
		scrape = { 9112832551, 0.32 }, -- Muffler Drag: along the rail
	} :: { [string]: { number } },
	-- What each road material sounds like: shares of rollRough, rollGrit and rollIce, and
	-- which skid it makes. Anything else sounds like Slate.
	surfaces = {
		Cobblestone = { rough = 0.8, grit = 0.6, ice = 0, skid = "skidDirt" },
		Brick = { rough = 0.5, grit = 1, ice = 0, skid = "skidDirt" },
		Slate = { rough = 0.4, grit = 0.7, ice = 0, skid = "skidStone" },
		WoodPlanks = { rough = 1, grit = 0.2, ice = 0, skid = "skidStone" },
		Ice = { rough = 0.1, grit = 0, ice = 1, skid = "skidIce" },
	} :: { [string]: { rough: number, grit: number, ice: number, skid: string } },
	-- The big moments (RideSounds.client), layered from sounds used elsewhere in this file:
	-- { asset id, loudest volume, pitch }
	ride = {
		-- loops, their loudness set by what the rig is doing
		pressure = { 9119525460, 0.4 }, -- Air Hiss: steam building as you run up a cannon
		flight = { 9120697823, 0.6 }, -- Howling Wind, Light Rumbling: fired across a gap
		dive = { 9125629689, 0.6 }, -- Wind Whoosh, Arctic Chill: dropping fast
		-- one-shots
		boom = { 9113552058, 1, 0.85 }, -- Boom, Deep Resonant Impact
		crack = { 9120016256, 0.35, 0.95 }, -- Thunder Crack: the bite on the front of the boom
		steam = { 9125578928, 0.55, 0.95 }, -- Giant Steam Chuff: smoke out of the barrel
		slam = { 9113552058, 0.7, 1 }, -- the boom again, touching down
		slamBody = { 9126155907, 0.7, 0.8 }, -- Undercarriage Bump, low
		spin = { 9126229255, 0.6, 1 }, -- Whoosh By: a trick
		spinAir = { 9119227893, 0.3, 1 }, -- Slow Whoosh, Beefy: under it
		chordLow = { 132377870366381, 0.45, 0.8 }, -- Clear Bell Ding, three notes of a major chord
		chordMid = { 132377870366381, 0.4, 1 },
		chordHigh = { 132377870366381, 0.4, 1.2 },
		landAir = { 9125648149, 0.4, 1 }, -- Zoom Up: the boost a landed trick pays
		thud = { 9126155907, 0.8, 0.8 }, -- Undercarriage Bump, muffled: landed mid-trick
		jet = { 9125578928, 0.6, 1 }, -- Giant Steam Chuff: a geyser throws you
		pop = { 9119669074, 0.7, 0.9 }, -- Suction Pop: into a bumper
	} :: { [string]: { number } },
	-- The moving things on the road, heard from where they are (HazardSounds.client):
	-- { asset id, loudest volume, pitch }
	hazards = {
		pendulum = { 9119228137, 0.7, 0.85 }, -- Slow Whoosh, Beefy, Airy Pass By
		roller = { 9114206844, 0.6, 0.85 }, -- Dumpster Rumble
		stomper = { 9113552058, 0.7, 1 }, -- Boom, Deep Resonant Impact
		sweeper = { 9120829478, 0.7, 0.9 }, -- Wood Creak
		doors = { 9120957636, 0.5, 0.9 }, -- Wood Crash, only its first knock
		geyser = { 9119525460, 0.6, 0.95 }, -- Air Hiss
		bumpers = { 132377870366381, 0.6, 0.85 }, -- Clear Bell Ding, its pitch wobbled into a boing
	} :: { [string]: { number } },
	-- how each engine part sounds: pitch, loudness
	engineVoice = {
		windup = { 1.06, 0.55 },
		kettle = { 0.86, 0.9 },
		twin = { 0.95, 1.05 },
		turbine = { 1.08, 0.8 },
		coil = { 1.12, 0.7 },
	} :: { [string]: { number } },

	-- What a place sounds like. A bed is short takes laid over each other so no seam is
	-- heard; spots are single sounds now and then, somewhere around you.
	ambience = {
		yard = {
			every = { 14, 30 },
			beds = {
				{ volume = 0.1, takes = { 9112875543 } }, -- Spanish Party: laughter and talk
				{ volume = 0.18, takes = { 9114518794, 9114518578 } }, -- Foliage Rustle, Breeze
			},
			spots = {
				{ 9120252715, 0.3 }, -- Train Steam, Lonely Whistle, Distant
				{ 9114892161, 0.35 }, -- Jungle Bird, Distant
				{ 9118047756, 0.25 }, -- Ratchet Wrench Winding
				{ 9120750794, 0.25 }, -- Wind Chimes
			},
		},
		vale = {
			every = { 6, 14 },
			beds = {
				{ volume = 0.35, takes = { 9114518794, 9114518578 } }, -- Foliage Rustle, Breeze
			},
			spots = {
				{ 9114894182, 0.4 }, -- Bird Trill, Three Short Bursts
				{ 9114892615, 0.35 }, -- Bird Chortle, High Pitched Trill
				{ 9113845099, 0.3 }, -- Cockatiel, Whistling Chirps
				{ 9114892161, 0.4 }, -- Jungle Bird, Distant
				{ 9120829478, 0.5 }, -- Wood Creak: a mill turning
				{ 9118714213, 0.4 }, -- Rope Creaks: sails and rigging
				{ 9116204459, 0.3 }, -- Lamb, Distant Birds
				{ 9113238141, 0.25 }, -- Baby Goats, Horse, Rooster
			},
		},
		kiln = {
			every = { 9, 20 },
			beds = {
				{ volume = 0.3, takes = { 9120697823, 9120698168, 9120697982, 9120698420 } }, -- Howling Wind, Light Rumbling
			},
			spots = {
				{ 9125598512, 0.3 }, -- Hawk
				{ 9116327452, 0.4 }, -- Loose Rocks
				{ 9117986116, 0.3 }, -- Fire Bursts, Gas Jet Hiss: a kiln burning
				{ 9113950421, 0.25 }, -- Coyote, Echo, Distant
			},
		},
		lantern = {
			every = { 8, 18 },
			beds = {
				{ volume = 0.3, takes = { 9125629689, 9125631142, 9125629971 } }, -- Wind Whoosh, Arctic Chill
			},
			spots = {
				{ 9114858761, 0.4 }, -- Ice Cracks 2
				{ 9114858767, 0.4 }, -- Ice Cracks 1
				{ 9114858583, 0.35 }, -- Ice Crackle, Large Block
				{ 9120749869, 0.25 }, -- Wind Chimes: the lanterns
				{ 9120829478, 0.3 }, -- Wood Creak
			},
		},
		reef = {
			every = { 9, 20 },
			beds = {
				{ volume = 0.3, takes = { 9120612561, 9120612556, 9120614869, 9119679792 } }, -- Waves Roll In
				{ volume = 0.22, takes = { 9118029218, 9118032880 } }, -- Rain
			},
			spots = {
				{ 9120621122, 0.4 }, -- Wave, Spraying Hiss
				{ 9113467570, 0.3 }, -- Boat Slide, Wood: a hull shifting
				{ 9113890366, 0.18 }, -- Conch Shell, Long Notes: a ship's horn
			},
		},
	} :: { [string]: { every: { number }, beds: { { volume: number, takes: { number } } }, spots: { { number } } } },

	-- The people watching: { asset id, loudest volume }. Always under the music.
	crowd = {
		murmur = { 9113273896, 0.16 }, -- Bar Crowd Yelling 2, 84 s: the low bed
		children = { 9116180788, 0.1 }, -- Kids Game, Distant Children Playing, 11 s: over it, now and then
		cheer = { 9120974700, 0.5 }, -- Wrestling Crowd 9, 5 s: swells for what you do
		horn = 0.16, -- volume of takes.partyHorn
	},

	-- a call that welcomes you to each world's start line: { asset id, volume }
	intro = {
		{ 9114898444, 0.26 }, -- Kazoo Fanfare 3
		{ 9114898840, 0.26 }, -- Kazoo Fanfare 9
		{ 9120750794, 0.4 }, -- Wind Chimes
		{ 9113890366, 0.26 }, -- Conch Shell, Long Notes
	} :: { { number } },

	-- one track for the yard, one per world
	music = {
		lobby = 9048058406, -- Ant Farm (a), Josh Powell
		[1] = 1846302205, -- Banjo Boogie, Jerry Burnham
		[2] = 1840347412, -- Way Out West, Richard Warren Gilks
		[3] = 1842199428, -- Ian's Reel
		[4] = 1837560230, -- Classic Chase, Garry Hardman
	} :: { [any]: number },

	-- ===== Badge ids (create on roblox.com ▸ your game ▸ Badges; 0 = skip) =====
	badges = {
		firstRace = 0, -- finish your first race
		firstClear = 0, -- clear your first challenge
		firstBoss = 0, -- recruit your first champion
		allChampions = 0, -- recruit every champion
		loopMaster = 0, -- complete a full loop track
		rank10 = 0, -- reach rank 10
		rank25 = 0, -- reach rank 25
		rank50 = 0, -- reach rank 50
	},

	-- ===== Monetization (create Developer Products / Passes; 0 = disabled) =====
	-- Developer products grant coins (consumable). productCoins maps a product id
	-- to the number of coins it grants.
	productCoins = {
		-- [123456789] = 1000,
	} :: { [number]: number },
	-- Game passes (one-time). starterPack grants a bonus on first owned-check.
	gamepasses = {
		starterPack = 0, -- e.g. bonus coins + a part
		vipDoubleCoins = 0, -- doubles race coin rewards while owned
	},

	-- ===== Admin / test panel (docs/15 P16) =====
	-- Everyone is an admin inside Roblox Studio playtests. In the live game, only
	-- the place's creator and these user ids get the ADMIN panel.
	adminUserIds = {
		-- 123456789,
	} :: { number },

	-- ===== Tunable economy multipliers (safe to tweak) =====
	vipCoinMultiplier = 2,
}
