--!strict
-- docs/15 P7–P9: the OWNER PLUG-IN SHEET. Every external asset / Roblox-account
-- id the shipped systems need lives here. Everything defaults to 0 / "" so the
-- systems run as safe no-ops until you paste real ids. Nothing else needs editing.
--
-- Use only audio you have the rights to (your own, or CC0).

return {
	-- ===== Sounds =====
	-- Each entry is a Roblox asset id (number), or { file, pitch, volume } using a
	-- sound that ships with the client. 0 = silent. Swap in your own ids any time.
	sounds = {
		uiClick = { "rbxasset://sounds/volume_slider.ogg", 1.4, 0.5 },
		uiOpen = { "rbxasset://sounds/volume_slider.ogg", 0.8, 0.6 },
		launch = { "rbxasset://sounds/impact_explosion_03.mp3", 1.6, 0.7 },
		skidBoost = { "rbxasset://sounds/action_jump.mp3", 0.7, 0.9 },
		boostPad = { "rbxasset://sounds/action_jump.mp3", 1.3, 0.8 },
		shield = { "rbxasset://sounds/impact_water.mp3", 1.7, 0.6 },
		shieldBlocked = { "rbxasset://sounds/action_jump_land.mp3", 1.8, 1 },
		frozen = { "rbxasset://sounds/impact_explosion_03.mp3", 2.4, 0.6 },
		gatePassed = { "rbxasset://sounds/volume_slider.ogg", 2, 0.8 },
		gateMissed = { "rbxasset://sounds/action_jump_land.mp3", 0.6, 0.9 },
		finishWin = { "rbxasset://sounds/action_get_up.mp3", 1.4, 0.9 },
		finishLose = { "rbxasset://sounds/action_get_up.mp3", 0.6, 0.8 },
		coin = { "rbxasset://sounds/volume_slider.ogg", 1.6, 1 },
		star = { "rbxasset://sounds/volume_slider.ogg", 2.2, 1 },
		crate = { "rbxasset://sounds/action_jump.mp3", 1.8, 0.8 },
		gadget = { "rbxasset://sounds/impact_explosion_03.mp3", 2, 0.5 },
		incoming = { "rbxasset://sounds/volume_slider.ogg", 0.5, 1 },
		land = { "rbxasset://sounds/action_jump_land.mp3", 0.8, 0.8 },
		buy = { "rbxasset://sounds/action_jump_land.mp3", 1.4, 0.8 },
		engineLoop = 0, -- looped; pitch tracks speed
		windLoop = 0, -- looped ambient
		music = 0, -- looped background track
	} :: { [string]: any },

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
