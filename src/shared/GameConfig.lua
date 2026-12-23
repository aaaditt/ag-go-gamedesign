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
		gadget = { 9126229255, 0.7 }, -- Whoosh By
		incoming = { 80890994815283, 0.5 }, -- Warning Beeps
		crate = { 9120957636, 0.45 }, -- Wood Crash
		coin = { 130378474223829, 0.5 }, -- Coin Pickup
		gatePassed = { 9126073001, 0.5 }, -- Bell Tone Ding
		gateMissed = { 91501650514390, 0.4 }, -- Error Buzz
		star = { 9126073318, 0.6 }, -- Bell Tone Ding, longer
		land = { 9126155907, 0.5 }, -- Undercarriage Bump
		finishWin = { 9120974700, 0.7 }, -- crowd surge
		finishLose = { 96795857757261, 0.5 }, -- Power Down
	} :: { [string]: { number } },

	horn = { 9114661198, 0.9 }, -- bus horn, heard around the rig
	friendCoinMultiplier = 1.1, -- while a friend is in the same server

	-- loops that follow the rig
	loops = {
		engine = { 9112787518, 0.35 }, -- Go Kart Engine Constant
		wind = { 9125742262, 0.5 }, -- Airy Whooshing
		skid = { 9120399077, 0.3 }, -- Long Tire Squeal
	} :: { [string]: { number } },
	-- how each engine part sounds: pitch, loudness
	engineVoice = {
		windup = { 1.15, 0.5 },
		kettle = { 0.8, 0.9 },
		twin = { 0.95, 1.1 },
		turbine = { 1.25, 0.8 },
		coil = { 1.35, 0.7 },
	} :: { [string]: { number } },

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
