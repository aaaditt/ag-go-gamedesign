# Retention, selling and ratings: what current sources say (25 December 2026)

How to read this:

- **[S]** sourced: the linked page was read, directly or through a page-reading tool.
- **[S2]** seen only in a search summary; the page itself was not opened, or refused to load. Check before relying on it.
- **[F]** forum opinion. No Roblox staff member said it.
- **[I]** our inference or design choice, not a sourced fact.
- **[?]** could not be confirmed.

Roblox documentation pages below were marked as last updated 18 December 2026.

## 1. What good retention looks like

- Roblox's retention guide gives **no target number** for day 1 or day 7. **[S]** https://create.roblox.com/docs/en-us/production/analytics/retention.md
- Roblox does compare a game with its genre or with similar games, at the 50th and 90th percentiles. The 30% and 45% in that page's sample response are labelled as examples, not real benchmarks. **[S]** https://create.roblox.com/docs/en-us/cloud/guides/analytics/benchmarks.md
- Benchmark scorecards are reported to need 100+ daily players. **[S2]** https://devforum.roblox.com/t/analytics-view-retention-by-acquisition-source-and-select-your-benchmark-set/4010157
- GameAnalytics data, over 500 Roblox games with 1M+ monthly players, August 2025 to July 2026 **[S]** https://gamedevreports.substack.com/p/gameanalytics-key-roblox-and-roblox

| Measure | Median | Top 1% |
| --- | --- | --- |
| Day 1 | 10.3% | 22.2% |
| Day 7 | 1.6% | 9.1% |
| Day 30 | 0.5% | 4.7% |
| Game session | 9.8 min | 21.1 min (top 5%: 16.6) |

- These games are already large, so a small new game may well score lower. The same article says including smaller games would lower the numbers. **[S]**
- In 2025 data, median day-1 retention rises with session length: 4.31% at 0-3 minutes, 7.91% at 7-12, 11.46% at 19-24. This is a correlation, not proof of cause. **[S]** https://www.gameanalytics.com/cn/reports/2025-roblox-report
- The often-quoted "20% is good, 40% is excellent" is considered inflated by GameAnalytics. **[S2]** Same Substack article.
- **[?]** No racing or kart benchmark was found.

### What Roblox's home page rewards

**[S]** https://create.roblox.com/docs/en-us/discovery.md

- Most important signals: play-through rate, first-play bounce rate (under 60 seconds, and 61-180 seconds), play days per user (day 1, days 2-7, days 8-28), and playtime per user, capped at 60 minutes per user per day.
- Next: days played with friends, qualified sessions, days on which a user spends, Robux spent.
- **[I]** Gifts timed beyond 60 minutes a day earn nothing in this signal. The first 3 minutes and a second day matter more.

## 2. First session, day 2 and week 1

### First session

- Players should have fun within 5 minutes; avoid long tutorials; deliver a joyful moment at the end of the first loop, then preview further progress. **[S]** https://create.roblox.com/docs/en-us/production/analytics/retention.md and https://create.roblox.com/docs/en-us/production/analytics/engagement.md
- Keep enough content open at the start for the first session to be fun. **[S]** Same engagement page.

### Playtime gifts

- Roblox supplies an official Engagement Rewards package for timed gifts and daily streaks. Its suggested gift times are **10, 30 and 60 minutes**. Its timer resets each session. **[S]** https://create.roblox.com/docs/en-us/resources/feature-packages/engagement-rewards.md
- Car Race for Eggs, a Roblox racing game, gives its first gift at **5 minutes**. **[S]** https://allthings.how/car-race-for-eggs-starter-guide-world-1-to-the-mustung/
- Toilet Tower Defense used 9 gifts spread over up to 6 hours. **[S2]** https://www.sportskeeda.com/roblox-news/toilet-tower-defense-rewards-update-daily-rewards-toilet-man
- Drift Carts resets playtime rewards every 12 hours and daily rewards each day. **[S2]** https://sportskeeda.com/roblox-news/roblox-drift-carts-beginners-guide

### Daily rewards

- Roblox's example is a 7-day streak: consumables first, a lasting item on day 7. **[S]** Engagement Rewards page above.
- Car Race for Eggs uses 7 days, with its headline pet on day 7. **[S]** Guide above.
- Toilet Tower Defense does not reset the streak after a missed day **[S2]**. A current community kit also pauses instead of resetting **[S]** https://devforum.roblox.com/t/time-rewards-system-roblox-daily-rewards-playtime-gifts-gui-7-day-streak-6-timed-gifts/4849901
- A counter-view: fixed login bonuses teach players to collect and leave, and rewards inside play work better. The article offers no data for this. **[S]** https://rowatcher.com/news/reward-schedules-in-roblox-why-daily-login-bonuses-backfire

### Quests and reward tracks

**[S]** https://create.roblox.com/docs/en-us/production/game-design/season-pass-design.md

- Start with **10 tiers** over **1 month**, then at least **1 week** of rest.
- New missions daily, mixing easy, medium and hard, from at least 3 categories. Missions should never require spending paid currency.
- Weekly missions sit on top of the daily ones. Double XP in the last week helps late players catch up.
- Someone who buys the premium track mid-season should receive the premium rewards for tiers already completed.
- Example price: Jailbreak's Season 25 premium track cost 349 Robux. **[S2]** Search summary only; the source page was not identified.

### Unlockable characters and abilities

- Roblox ties day-7 retention to progression: short and long goals, variety, balanced difficulty. **[S]** Retention page above.
- **[?]** No source gave a trustworthy "unlock the first character after N races" number. The numbers in section 7 are ours.
- Mario Kart Tour changed its tour about every 2 weeks, with a monthly Gold Pass at about $5 and a 2-week trial. **[S2]** https://www.videogameschronicle.com/guide/mario-kart-tour-guide/ and other guides

### Update cadence

- One Roblox page calls weekly updates ideal **[S]** https://create.roblox.com/docs/en-us/production/monetization.md; another says small updates every 2-4 weeks and big ones every 2-3 months are common **[S]** (retention page).

### Bringing players back

- Experience notifications need 100+ visits and reach opted-in users aged 13+. False time pressure is banned, and play may not depend on opting in. **[S]** https://create.roblox.com/docs/en-us/production/promotion/experience-notifications.md
- Referral rewards for both the inviter and the invited friend are an official feature. **[S]** https://create.roblox.com/docs/en-us/production/promotion/referral-system.md

### First purchase

- Roblox suggests welcome offers and first-purchase discounts, but names no price. **[S]** https://create.roblox.com/docs/en-us/production/analytics/monetization.md
- A 2019 forum thread suggests anything from 68 to 198 Robux, normally under 30% off the contents, offered 10-20 minutes into play. Old, and opinion. **[F]** https://devforum.roblox.com/t/poll-starter-pack-price-points/397653
- Only 1.4% of Roblox's 132 million daily users were payers in Q1 2026, by Roblox's own statement. **[S]** https://fortune.com/2026/05/20/exclusive-advocacy-groups-file-complaint-roblox-manipulative-design/

## 3. Selling: current rules and APIs

### Products

| Type | Use | Price | Creator receives |
| --- | --- | --- | --- |
| Developer product | Repeatable | 1 to 1 billion Robux | 70% |
| Pass | Bought once | Minimum not confirmed **[?]** | 70% |
| Subscription in Robux | Monthly | 49 Robux or more | 70% every month |
| Subscription in local currency | Monthly | $2.99, 4.99, 7.99, 9.99 or 14.99 | 70% first month, then 100% |

**[S]** https://create.roblox.com/docs/en-us/production/monetization/developer-products.md, https://create.roblox.com/docs/en-us/production/monetization/subscriptions.md, https://create.roblox.com/docs/en-us/get-started/monetization.md

- Cashing out: 30,000 earned Robux minimum at $0.0038 each ($114). A $0.0054 rate covers certain purchases by age-verified US adults in eligible games, which must keep players in R15-style characters for 100% of active playtime. **[S]** https://create.roblox.com/docs/en-us/production/monetization/developer-exchange.md and https://create.roblox.com/docs/en-us/production/monetization/18-plus-devex-rate.md
- Creator Rewards also pays 5 Robux a day when an "Active Spender" plays 10+ minutes and the game is among their first three that day. **[S]** https://create.roblox.com/docs/en-us/creator-rewards.md
- Roblox Plus members pay 10-20% less, and Roblox covers the difference. **[S]** https://create.roblox.com/docs/en-us/production/monetization/roblox-plus.md

### APIs

- Developer products must be granted in `ProcessReceipt`, never from `PromptProductPurchaseFinished`. **[S]** Developer products page.
- `GetProductInfo` is deprecated; use `GetProductInfoAsync`. **[S]** https://create.roblox.com/docs/en-us/reference/engine/classes/MarketplaceService.md
- Pass free trials have been available since 2 December 2026. They are off by default and last one session. During a trial `UserOwnsGamePassAsync` returns true and the purchase-finished event fires as a success, so permanent items must wait for `GetPassOwnershipAsync().Owned`. **[S]** https://create.roblox.com/docs/en-us/production/monetization/passes.md
- Subscriptions: check `IsEligibleToPurchaseSubscription` in PolicyService. **[S]** https://create.roblox.com/docs/en-us/reference/engine/classes/PolicyService.md

### Showing prices

- New games and new items join managed pricing **by default**. Regional prices run from 30% to 100% of the default price. **[S]** https://create.roblox.com/docs/en-us/production/monetization/managed-pricing.md
- A price typed into the interface will not follow the regional price, so a player sees one number and pays another. Fetch it at run time, on the client. Creator Hub has a Dynamic Price Check tool. **[S]** https://create.roblox.com/docs/en-us/production/monetization/regional-pricing.md
- Price tests usually need about 60,000 transactions in 30 days, so they are irrelevant for now. **[S]** https://create.roblox.com/docs/en-us/production/monetization/price-optimization.md
- Subscriptions must state price and duration for each option. **[S]** Subscriptions page.

### Paid random items

**[S]** https://create.roblox.com/docs/en-us/production/monetization/paid-random-items.md and https://about.roblox.com/community-standards

- Covers anything random bought with Robux **or with a currency that can be bought with Robux**. It includes wheels, crates, luck boosts, paid shop refreshes, and bundles or purchase sequences containing one random item.
- Every outcome and its percentage must be shown before purchase and total 100%. Every outcome must be of some use to the buyer.
- `ArePaidRandomItemsRestricted` must be respected for each player; trading needs `IsPaidItemTradingAllowed`.
- Random rewards for actions that involve no Robux or in-game currency need no odds.
- **[I]** If coins are ever sold for Robux, any random item bought with coins becomes a paid random item.

### Misleading offers

- Banned: "deceptive, sensational, duplicative, or otherwise misleading content or metadata" used to drive discovery, monetization or engagement. Also banned: removing something people paid for without proper notice. **[S]** https://about.roblox.com/community-standards
- Item descriptions should be accurate and truthful. **[S]** https://create.roblox.com/docs/en-us/production/game-design/monetization-foundations.md
- **[?]** No Roblox rule was found that names fake countdowns or invented "was" prices in shops. **[I]** Treat both as misleading.

### Rewarding players for actions

| Action | Status |
| --- | --- |
| Playing for time, daily visits | Allowed: Roblox publishes the package **[S]** |
| Inviting friends | Allowed: official referral feature **[S]** |
| Watching a video ad | Allowed under conditions: 2,000+ unique visitors a month, approved questionnaire, clear opt-in, no random reward **[S]** https://create.roblox.com/docs/en-us/production/promotion/rewarded-video-ads.md |
| Joining the Roblox group | Supported by `GroupService:PromptJoinAsync` and membership checks **[S]** https://create.roblox.com/docs/en-us/reference/engine/classes/GroupService.md. Forum posters call rewards for it allowed **[F]** https://devforum.roblox.com/t/boundaries-of-in-game-rewards/3051700. No official statement found **[?]** |
| Favouriting | Forum opinion says allowed **[F]** (same thread). No official statement found **[?]** |
| Liking | **Avoid.** An older Community Rules text, quoted in 2019 and 2025, allowed promo codes only if "not in exchange for something (e.g., in exchange for a thumb up on your game)" **[F]** https://devforum.roblox.com/t/providing-in-game-reward-for-a-specific-amount-of-likes/3491484. That sentence is not on the current Community Standards page **[S]**. Its present status is unknown **[?]**. Forum posters say games cannot detect a like, so a promise of a reward for one would be false **[F]** |
| Following on Discord, X and so on | Links and handles may not appear in the game, only on its details page **[S]** https://create.roblox.com/docs/en-us/production/promotion/social-media-links.md |
| Prizes of Robux or real value | Not allowed for contests or games of chance **[S]** Community Standards |

The Roblox help-centre pages for the Community Standards refused automated reading. The about.roblox.com copy was read instead. The Terms of Use and promo-code pages were not read.

## 4. What players dislike

- **Selling power.** In a summary of Disney Speedstorm reviews, pay-to-win monetization was the most prominent complaint, while the driving was the most praised part. **[S]** https://vaporlens.app/app/1537830/disney_speedstorm.md
- **Taking away an earnable path.** Speedstorm changed its premium pass from earnable tokens to real money only, and the community protested **[S]** https://pcgamer.com/games/racing/disney-speestorm-community-up-in-arms-as-premium-pass-can-no-longer-be-earned-through-gameplay-starting-with-the-next-season-if-you-want-it-youll-have-to-pay-for-it. The new price was $9.99 **[S2]** https://kotaku.com/disney-speedstorm-golden-pass-token-changes-season-7-1851401421
- **Screen-filling offers and paywalled basics.** "The Gamepass shouldn't be advertised from 90% of the screen"; another poster leaves games where running is paid (2020). **[F]** https://devforum.roblox.com/t/moral-qualms-about-monetization/862147
- **Playtime gifts as the only hook.** "Both young and old players will leave a game and never join back if they are only hooked on the playtime rewards" (2025). **[F]** https://devforum.roblox.com/t/how-effective-are-playtime-reward/3652644
- **Purchases that feel like nothing.** One developer's article blames vague promises and no visible change after buying. Anecdotal. **[S]** https://rowatcher.com/news/the-roblox-free-to-play-illusion-what-players-think-they-bought
- **False scarcity.** A May 2026 complaint to the FTC by advocacy groups names scarcity marketing and time-based rewards among Roblox's harms. These are allegations. **[S]** https://fairplayforkids.org/investigate-roblox-for-harming-kids-advocacy-groups-urge-ftc/
- **[?]** No representative player survey and no Reddit threads were found. The Roblox evidence here is a handful of forum posts.

## 5. The content questionnaire

It is now the **Content Ratings Questionnaire**, and it produces two results: a Roblox maturity rating and IARC regional ratings. **[S]** https://create.roblox.com/docs/en-us/production/promotion/content-ratings.md

What it asks that rewards or purchases could touch **[S]**:

- **Digital purchases, cash-convertible rewards or NFTs.** Developer products, passes and random rewards are the listed examples. Cash-convertible rewards and NFTs are not supported at all.
- **Paid random items.** Guidance describes keys, unknown craft results and drop boosts as part of this. That wording sits in the section for social apps; the exact wording shown to games was not seen **[?]**.
- **Gambling.** Playable gambling, even simulated, is banned. Unplayable gambling imagery such as slot machines or roulette wheels limits the game to 13+. Paid random items are not counted here.
- **Chat, blocking, reporting, private servers.** Most games answer yes to communication.
- **Also relevant to a cartoon racer:** violence (including against robots and vehicles), free-form drawing and media sharing (both 16+).

If an update changes any answer, the questionnaire **must** be resubmitted. Wrong answers can lead to moderation. **[S]**

**[I]** Nothing in Roblox's own maturity descriptors mentions ordinary purchases, daily rewards or quests, so these should not raise the Roblox rating by themselves.

### The European (PEGI) risk

PEGI, which supplies the IARC rating for most of Europe, added criteria for games submitted from June 2026. **[S]** https://www.lewissilkin.com/insights/2026/03/18/pegi-announces-major-update-to-age-rating-criteria-what-games-businesses-need-to-102mn9y and https://www.reedsmith.com/articles/pegi-launches-interactive-risk-categories-overhauls-age-ratings-for-loot-boxes-in-game-spending-and-communication-features/

| Feature | Minimum PEGI rating |
| --- | --- |
| Rewards for returning (daily quests, streaks) | 7 |
| Players punished for not returning (lost progress or content) | 12 |
| Time-limited or quantity-limited purchase offers | 12 |
| Paid random items | 16 |

**[?]** Neither article mentions IARC, and Roblox's guide does not say whether its questionnaire asks these questions. Look for them when filling it in.

### Leaving 16+

**[S]** https://create.roblox.com/docs/en-us/production/publishing/kids-and-select.md

- Answering "No" to the restricted-content question alone gives "Content May Vary", which is 16+ only.
- Reaching ages 5-15 needs the full questionnaire (Minimal or Mild for 5-8; up to Moderate for 9-15), an ID-verified adult account or age-estimated minor, 2-step verification, and either 2 months of Roblox Plus or Premium or a refundable 1,000 Robux fee (https://create.roblox.com/docs/en-us/production/publishing/publish-games-and-places.md).
- It also needs **100 unique plays by "highly engaged" age-checked players in 60 days**. A 50,000 Robux refundable fee skips that wait.
- **[I]** For a game with almost no players, this audience limit matters more than any reward system.

## 6. Notes for this project

Read from the repository, nothing changed.

- The design documents already say that parts affecting stats are never sold for Robux. The complaints in section 4 support keeping that rule.
- `MonetizationService.server.lua` sells coins, a double-coins pass and a starter pack once ids are filled in. **[I]** If coins buy performance, selling coins breaks the no-power rule indirectly.
- It sets `HasStarterPack` from `UserOwnsGamePassAsync`, which is also true during a free trial. Leave trials off for that pass unless permanent items check `Owned`.

## 7. Recommendations

Numbers marked * are our starting points to test, not sourced figures.

1. **Fill in the full questionnaire before adding sales.** Then work towards 100 highly engaged plays in 60 days to leave 16+.
2. **First race under way within 60 seconds***, and first win, reward and unlock preview inside 5 minutes.
3. **Judge results against 10% day 1 and 1.6% day 7** as the large-game median. Aim for 15% and 4%* later, and a session of 10+ minutes.
4. **Four playtime gifts at 5, 10, 20 and 40 minutes***, nothing after 60. Total the day's minutes, not one session's.
5. **Seven-day calendar that pauses on a missed day.** Useful items on days 1-6, an exclusive cosmetic on day 7. Never remove progress.
6. **Show the calendar after the first finished race**, not on joining, and preview tomorrow's reward.
7. **Three daily quests** (easy, medium, hard) finishable in about 15 minutes*, plus one weekly quest. None may need Robux.
8. **First new character or ability by race 3, the second on day 2, a major one around day 7***. All earnable by playing.
9. **Free 10-tier track for 4 weeks, then 1 week off**, with double XP in the last week. Add a paid track only once players finish the free one.
10. **One starter pack at 79 Robux***, cosmetics only, available permanently, first shown after 10+ minutes and never as a full-screen pop-up.
11. **Sell cosmetics directly; no paid random items.** Do not sell coins if coins buy performance.
12. **Fetch every price at run time** with `GetProductInfoAsync` on the client, and run Dynamic Price Check before launch.
13. **No fake timers, false "was" prices or stock limits.** Avoid time-limited sales altogether while European ratings matter.
14. **Reward friend invites through the referral system; a small group-join gift is probably fine. Never reward likes.** Keep social links off in-game screens.
15. **Leave subscriptions, video ads and price tests until later**: ads need 2,000 monthly visitors, price tests about 60,000 sales a month.
