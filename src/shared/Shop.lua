--!strict
-- What the shop sells (docs/19). Prices in Robux are never written here: the shop asks Roblox,
-- which may show each player a different one. Ids live in GameConfig; 0 hides the item.

export type Item = { id: string, name: string, text: string, coins: number?, finish: string?, paint: string?, pass: boolean? }

local Shop = {}

Shop.PASSES = {
	{ id = "starterPack", name = "Starter Pack", text = "The Bright Copper mask finish, and Copperline rig paint with a ribbon of light.", finish = "copper", paint = "copperline", pass = true },
	{ id = "vipDoubleCoins", name = "VIP Pass", text = "Half as many coins again from every event, for good, and the Rose Gold mask finish.", finish = "rosegold", pass = true },
} :: { Item }

Shop.COINS = {
	{ id = "pouch", name = "Pouch", text = "2,500 coins", coins = 2500 },
	{ id = "crate", name = "Crate", text = "7,000 coins", coins = 7000 },
	{ id = "cart", name = "Cart", text = "16,000 coins", coins = 16000 },
	{ id = "vault", name = "Vault", text = "40,000 coins", coins = 40000 },
} :: { Item }

return Shop
