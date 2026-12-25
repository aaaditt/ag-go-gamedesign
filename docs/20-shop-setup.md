# 20. Setting up the shop: four products, two passes

**Done on 2026-12-25** with Aadit's OK: all four products and both passes exist, are on sale at the prices below, and their ids are in
`GameConfig.lua`. Managed pricing and free trials are off on all six. Pictures: `docs/shop-icons`. In Studio a pouch bought twice paid
2,500 coins each time, and both passes gave their goods. Still open: one real purchase in the live game.

The shop works without any of this: it sells mask finishes for coins. Each item below appears in it by itself
once its id is in the game. Allow about half an hour, plus the questionnaire.

Steps marked **(docs)** follow Roblox's own pages, read on 2026-12-25. Steps marked **(look)** describe a screen those
pages do not spell out, so the wording there may differ.

## 1. Before anything goes on sale

1. **Content questionnaire.** Go to <https://create.roblox.com/dashboard/creations>, choose Tumbledown Works, then
   **Publish settings > Content ratings** (docs). Digital purchases must be declared. Nothing sold here is random, so paid
   random items: **no**. Rewards for coming back exist (calendar, daily jobs, gifts), but nothing is lost by staying away.
   Send it in again whenever an answer changes.
2. **Publish the version with the shop first**, with all ids still 0. Then create the items. A product sold
   before the game knows its id takes the money and gives nothing until the id is in.
3. **Pictures.** One per item, square, at most 512 x 512, `.png`, `.jpg` or `.bmp`. Roblox cuts it to a circle: keep
   the subject in the middle (docs). Without one, Roblox shows a plain icon.

## 2. The four coin packs (developer products)

For each row (docs):

1. <https://create.roblox.com/dashboard/creations> > Tumbledown Works > **Monetization > Developer Products**.
2. **Create developer product**.
3. Upload the picture. Copy name, description and price from the table. Category: whichever is closest to currency.
4. **Save Changes**.
5. Back in the list, point at its picture, press **...** and **Copy Asset ID**. Note it beside the name.

| Goes in the game as | Name | Description | Price |
|---|---|---|---|
| `pouch` | Pouch of Coins | 2,500 coins for rig parts, upgrades and mask finishes. | 49 |
| `crate` | Crate of Coins | 7,000 coins for rig parts, upgrades and mask finishes. | 119 |
| `cart` | Cart of Coins | 16,000 coins for rig parts, upgrades and mask finishes. | 249 |
| `vault` | Vault of Coins | 40,000 coins for rig parts, upgrades and mask finishes. | 549 |

The number of coins comes from the game (`Shop.COINS` in `src/shared/Shop.lua`), not from the description. If one changes,
change both.

## 3. The two passes

For each row (docs for 1-4):

1. Same game, **Monetization > Passes**.
2. **Create pass**.
3. Upload the picture, copy name and description, choose the closest category.
4. **Create pass**.
5. Open the pass, find its **Sales** settings, switch **Item for Sale** on, enter the price and save (look).
6. In the list, point at its picture, press **...** and **Copy Asset ID** (docs).

| Goes in the game as | Name | Description | Price |
|---|---|---|---|
| `starterPack` | Starter Pack | The Bright Copper finish for your masks, and Copperline paint for your rig with a ribbon of light behind it. Looks only. Yours for good. | 79 |
| `vipDoubleCoins` | VIP Pass | Events pay 50% more coins, for good, and your masks get the Rose Gold finish. Jobs, gifts and rank rewards stay the same. | 299 |

**Leave free trials off** for both: **Monetization > Shop > Free Trials** (docs). They are off unless you switch them on. The
starter pack is safe either way (a trial gives nothing), but the shop would have no way to explain that.

## 4. Where the ids go

In `src/shared/GameConfig.lua`, near the bottom. Replace each 0 with its number, without quotes or commas inside it:

```lua
products = { pouch = 0, crate = 0, cart = 0, vault = 0 }
```
```lua
gamepasses = {
	starterPack = 0,
	vipDoubleCoins = 0,
},
```

Leave `productCoins` empty. It is only for products sold outside this shop.

Check each number twice. A coin id under the wrong name sells the wrong pack: the shop shows Roblox's price for that
id beside the coins of the name it stands under. The same id used twice is reported in the server's output.
The ids can go in a few at a time; an item with 0 stays hidden.

## 5. Try it, then publish

1. In Studio, play, open the shop and check every card: name, coins and price belong together. Studio
   purchases are pretend and cost nothing.
2. Buy one pack: the coins arrive once. Buy it again: once more.
3. Publish. Then buy the smallest pack once for real, leave, rejoin: the coins are still there, and only once.
4. Buy the starter pack: the finish and the paint go on by themselves. Rejoin: still there.
5. **Monetization > Developer Products > ... > Dynamic Price Check** (docs): add your own account, choose **Price pinned**, wait
   a few minutes and open the shop. Every Robux price must show the pretend number. Then switch it off.

New items take part in managed pricing by default, so players in some countries pay between 30% and 100% of the price you set
(docs). The shop always shows each player their own price.

## 6. Good to know

- **Selling outside the game.** Under **Monetization > Shop**, items marked **Listed** are also sold on the game's page (docs). That works here:
  the goods arrive on the next visit.
- **To stop selling something**, take it off sale on Roblox. The shop then says "Not available right now". Putting its id back to 0
  hides it, but do that for a pass only if nobody owns it: the id is how the game knows its owners. A coin pack's id
  should stay too, for purchases still on their way.
- **Never change what a pass gives** after somebody has bought it, except to add to it.
- **"I paid and got nothing."** Coins are confirmed to Roblox only after they are saved. If saving failed, they arrive when the
  player rejoins. Ask them to do that first.
- **Can a purchase get lost?** Run `python tools/test_money.py 600` after any change to DataService, SaveRules or MonetizationService. It
  runs the real code on two pretend servers with crashes, failing writes, lost answers and quick rejoins. On 2026-12-25: 54,530 purchases
  and 11,429 crashes, none lost, none given twice; five bugs put in on purpose were all caught. The shop asks for Robux only while the
  player attribute `SaveReady` is on. What it can't cover: Roblox itself, and somebody's first real purchase.
