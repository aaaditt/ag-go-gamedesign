# 19. Progression plan: masks, coming back, a shop, a simpler yard

Status: plan, reviewed once; section 0 holds the corrections (2026-12-25). It is written so that six engineers can build at the
same time. Each file has exactly one owner (section 11). If you need a change in a file you do not
own, use the contract here or ask the coordinator; do not edit it.

What each figure rests on:
- **Table sums** (part costs, XP, rank coins) were added up by script from `src/shared` today.
- **Pace** (22 events an hour, 330 coins and 150 XP an event) is an **estimate**, not measured. WP1
  adds the analytics that will replace it.
- **Player habits and selling rules** come from [research-retention-2026-12.md](research-retention-2026-12.md). Section 17
  lists where this plan and the research differ, and why.
- **Roblox API facts** marked "docs" were read on create.roblox.com today. Those marked "check" were not
  confirmed and must be tried in Studio before relying on them.

---

## 0. Changes after review (these win over everything below)

A critic checked this plan against the code on 2026-12-25. Where this section and a later one disagree, **this
one is right**. The shared tables in `src/shared/{Masks,Rewards,Shop}.lua` are already corrected and are the truth; the
copies printed below are the first draft.

1. **Profile field name.** `finishes` already exists as a *number* (events finished). The bought mask finishes are saved as
   **`finishesOwned = {}`**. `finishes` stays a number. WP1 test: an old save with `finishes = 57` loads as 57, and a finish pays.
2. **Hop and Float follow the road.** While a flight started by a mask lasts, `KartController` bends the heading along the road and
   clamps the sideways position to the road's half width less 3 studs; steering still moves the rig within that. WP2 test: 50 presses at
   random places on each course, at most 2% rescues.
3. **Look ahead.** (As built: `MaskFlight.mayFly` tries three heights, `Masks.RISES`, and only then dashes; the dial shows beforehand which it will be. There is no fixed 300 studs.) If a loop, pipe, barrel, jump ramp, gap or cannon lies within `Masks.LOOK_AHEAD` (300 studs) ahead, or the rig is on one, Hop and Float
   become `Masks.INSTEAD` (a dash). Needs a lookup for ramps and gaps; build it once per course.
4. **Bullfrog is the first mask** (rank 3 or three finishes); The Hare comes at 12 stars. **Old Ram** bursts stacks: each adds 0.4 s of charge, up to 2 s, with a loud, visible burst.
   Wherever a text below says "The Hare" for the first mask, it is Bullfrog.
5. **A flight started by a mask gives no Nerve**, and its landing boost is at most stage 1.
6. **Timing.** `State.maskOk` needs `Masks.FIRST_USE` (5 s) since launch, not 0.5. The server accepts from 4 s, and 9 s after the last use (`SERVER_SLACK`).
7. **The RACE sign starts what it names.** WP4: `SelectTrack`, then `SetChallenge`, then `EnterPlay`, in the way NEXT does it. Read the server handlers first. Test: the event started equals the one named.
8. **`StarterOwned`** (boolean attribute, WP1) says whether the starter pack was granted. WP6 (`GarageUI`) shows a paint with `pack` only when it is true.
9. **Owners of files that had none.** WP2: `client/SoundController.client.lua`, `client/IntroCourse.client.lua`, `server/MultiplayerService.server.lua`, `client/DriveFx.client.lua`. WP6: `server/LobbyGen.server.lua` (or whatever builds the group race sign).
   `SoundController` must play `maskFull`, `maskUse`, `giftClaim`; menus other than the three it knows must get the same open sound and end the flyover.
10. **What coins buy, said in full.** Events also ask for a rig rating (up to 315). A maxed starter rig rates 230, the 34,200-coin rig 461, so coins also bring entry to late events sooner, once their world is open by stars.
11. **The lift in group races closes half the gap**, not all but 0.2: `top = own + (best - own) / 2`. `MultiplayerService` (WP2) works it out at the start of the heat and sets the player attribute `LiftTop` (0 when none; cleared on leaving the race);
    `KartController` uses it, and `DataService` (WP1) gives a lifted run no best time, medal or board entry, only the normal pay. With this, two starters 0.7 apart in the stat drive 0.35 apart: about 13% in top speed, not 7%.
12. **Thistledown's other way in is rank 20**, so day 2 still brings something to an eager first-day player.
13. **The dock grows one step at a time.** After finish 1: COURSES, WORKSHOP. KIT when the player has a mask or a second gadget. REWARDS from finish 3, or earlier if a gift is ready. SHOP from finish 5. One new thing per race.
14. **Gadget name plate** moves to the left of the gadget button, so the Nerve dial has its place.
15. The job `courses` ("two different courses") is only drawn for players who have played a second course.
16. **After a pass is bought**, `UserOwnsGamePassAsync` may keep answering "no" for a while. After a prompt that ended in a purchase, ask again every 5 s for a minute, also when the answer is "no".
17. The server cannot check Nerve, so the "use your mask" job can be faked. Accepted: it is 150 coins a day. `MaskRace` is only logged for finished runs.

`src/shared/MaskIcons.lua` exists as a placeholder with the final interface. WP3 replaces its inside.

---

**Toppers and trails (added 2026-12-25).** The shop sells 8 toppers and 8 trails for coins (400 to 12,000), looks only. Two more toppers are never sold: Toy Rocket at rank 14, Golden Foreman with the first week bonus ever. List and prices: `Extras.lua`; models: `TopperModel.lua`; trails: `TrailFx`. Saved as `extrasOwned`, `trail`, `topper`; remotes `BuyExtra(id)` and `SelectExtra(kind, id or "")`; attributes `ExtrasJson`, `TrailId`, `TopperId`. A new frame, wing, engine or block has to pass `python tools/test_toppers.py`: nothing may reach the box a topper stands in.

## 1. What exists, what changes

| Exists today | What happens to it |
|---|---|
| Ranks 1-50 with coins and titles | Kept. Gains a visible road of everything ahead, with masks and mask finishes on it |
| Three daily jobs, paid automatically | Kept. Fixed for the day per player; never asks for something they cannot do |
| Coins and prize paints by days visited (never a streak) | Kept. Gains a calendar, and pays at midnight for somebody already online |
| 10 gadgets by stars, crates refill them | Unchanged |
| 12 rivals, their paints and hats | Kept. Each now wears a mask too |
| Medals, milestones, weekly course ×2 | Unchanged. Weekly goals are added next to it |
| NEXT button after a race | Kept. The yard's RACE sign uses the same rule |
| Purchase handler, all ids 0; starter pass grants nothing | Handler kept; starter pack really grants; a shop is added |

New: **8 masks, weekly goals, playtime gifts, calendar, rank road, shop, mask finishes.**

Rules every package keeps:
1. Missing a day never takes anything away. Anything earned and not collected is paid later.
2. **Masks and gadgets are never sold**, for Robux or coins. Coins are sold and coins buy rig parts, so a payer gets a
   better rig *sooner*. Everything that costs coins can be earned by racing. Section 6.1 says how big that head start is.
3. No random item may be bought, **with Robux or with coins**: because coins are sold, Roblox counts a random item bought with
   coins as a paid random item. (Crates on the road stay: nobody pays for them.) No countdowns, limited stock, struck-out prices or "best value" badges.
4. No shop or reward window opens by itself. Nothing about the shop shows during a race or on the results card.
5. One message at a time, through `Director` in a race and the existing toast in the yard.
6. No reward for liking or favouriting the game, and no social links or handles in it.
7. A dot means "tap here and you will receive something". Nothing else gets a dot.

---

## 2. Player journey

Paces assume 22 events an hour. "Visit n" is the nth day played, in a row or not.

| When | What happens | Concrete rewards |
|---|---|---|
| **Minute 1** | Lands in the yard; the lit path leads to RACE. Dock is hidden, as now. Launches | 300 starting coins, First Spill open, Kick Valve gadget |
| **Minute 3-6** | First or second finish reaches rank 3 (a first win gives about 260 XP; 230 are needed). RankUp plate: "Your first mask: THE HARE. Press E." Race 3 brings it at the latest (see 3.3). It is put on for them, and the meter starts more than half full in the next race | About 500-700 coins from a first win, rank 2 and 3 coins (140 + 160), **mask 1 Hare** |
| **Minute 10** | 3-4 events done. Yard now shows the full dock. The 5 and 10 minute gifts are ready. The calendar is there to be seen since the first finish | Gifts 75 + 125, job "Finish 3 events" 150, second gadget at 3 stars, a first part (cheapest upgrades cost 150) |
| **Minute 60** | About 22 events, rank 12 | About 12,000 coins in total, **Bullfrog** (12 stars), **Old Ram** (rank 12), Kiln Canyon open, 4-5 gadgets, all four gifts (650), 2-3 jobs |
| **Day 2** | Welcome 150 coins, **the Thistledown mask**, Sherbet paint with its horn; three new jobs; calendar shows day 3's paint | Rank 12-17, about 13-23k coins in total by the end of a 30-60 minute day |
| **Day 7** | 7th visit: **the Steam Kettle mask**, Borealis paint and pose, bonus 250. Week card nearly done | Rank 22-30, **Gecko** (30 stars, Lantern Glacier), **Lodestone** (beat Dunstan), weekly goals up to 2,500 |
| **Day 30** | Eclipse paint and horn, Frost finish (visit 21) | 30 minutes a day: rank 41, 176k of 287k coins. 60 minutes a day: rank 50, everything bought around day 28. **Twin Spark** (beat The Foundress), Obsidian finish (rank 30) |

A player who skips a week finds: the same calendar place, the unpaid gifts paid, new jobs, a new week card.

---

## 3. Masks

### 3.1 How they differ from gadgets

| | Gadget (exists) | Mask (new) |
|---|---|---|
| What it is | A thing you carry | Who you are: worn on the face, seen by everybody |
| Fuel | Charges. Crates on the road refill it | **Nerve**, a meter filled by driving well |
| Used on | Mostly other racers, or a shield | Only your own movement. It never touches a rival |
| Changes mid-race | Yes, crates swap it | No |
| Unlocked by | Stars | Ranks, worlds, rivals and days played |
| Button | Q / X / big dial | **E / B / MASK button** |

The two never share fuel, and crates give no Nerve.

### 3.2 Nerve

Full at 100. Starts at **50** at each launch or restart, is kept through a rescue, goes to 0 on use, and
does not fill while an ability is running.

| Source (existing `ClientBus` event) | Nerve |
|---|---|
| Time, while rolling | 0.8 a second |
| `skidBoost` stage 1 / 2 / 3 | 7 / 13 / 20 |
| `trickLanded` count n | 10 × n, at most 30 |
| Air of 1.3 s or more, no trick (measure from `State.grounded`; not in a cannon flight) | 10 |
| `nearMiss` | 8, at most once a second |
| `loopPerfect` | 15 |
| `loopDone` | 5 |

Expected in a 75 s race: 50 + 60 + 60 to 150 = one or two uses for a beginner, two or three for a good driver.
Crashing takes nothing away.

### 3.3 The eight

All speeds are caps passed through the existing `scaled()`. The highest existing gadget cap is 134 and a
stage 3 skid is 120, so no mask is the fastest thing in the game. "Worth" is a rough estimate of the time
gained on open road; the aim is that all sit between 0.6 and 1.2 s and differ in *where* they are good.

| # | Mask | Unlock | Ability | Numbers | Worth | Passive |
|---|---|---|---|---|---|---|
| 1 | **The Hare** | Rank 3 | DASH: a burst of speed | cap 116 for 1.7 s | 0.7 s anywhere | Nerve starts at 60 |
| 2 | **Bullfrog** | 12 stars (Kiln Canyon) | BIG HOP: jump, over hazards and rivals | up 66 studs/s: about 27 studs high, 1.65 s on the flat; cap 100 while up | 0.6 s, plus a trick | Tricks give 13 Nerve, not 10 (max 39) |
| 3 | **Thistledown** | 2nd day played, or rank 14 | FLOAT: lifts off and drifts down | up 46, falls at most 9 studs/s, 3.0 s, steers at 100% in the air, cap 96 | 0.8 s on courses with corners to cut | Normal glide falls 15% slower |
| 4 | **Old Ram** | Rank 12 | CHARGE: nothing on the road slows you | 3.5 s, cap 102; `smash` is free, `bump` does not shove or slow | 0.8 s in a pack | none |
| 5 | **Gecko** | 30 stars (Lantern Glacier) | GRIP: sticks and turns | 5.0 s, steering × 1.3, ice acts as road, no minimum speed on walls | 0.9 s on ice | none |
| 6 | **Steam Kettle** | 7th day played, or rank 28 | FULL BOIL: skids charge twice as fast | 6.0 s | 1.0 s if you skid | Stage 1 skids give 10 Nerve, not 7 |
| 7 | **Lodestone** | Beat Dunstan | PULL: drawn towards the racer ahead | 4.0 s; cap 112 while a racer is 20-250 studs ahead; else cap 98 | 1.0 s when behind, 0.4 s in front | none |
| 8 | **Twin Spark** | Beat The Foundress | TWO DASHES: the second within 6 s | cap 106 for 1.1 s, twice | 0.9 s if both are placed well | none |

**Pacing.** One mask by race 3 (Hare: rank 3, or simply three finished events, whichever is first), one on day 2 and one on
day 7. Those two are tied to days *played*, so they wait for anybody who skips days; the rank beside them is for people who
play a lot in few days. All eight are earned by playing and none is for sale.

Old Ram does not block gadget hits; the Dome gadget does that. Lodestone does not slow the racer ahead.

### 3.4 Where an ability meets the course

`KartController` publishes `State.maskOk` every step. It is true only when: phase is `rolling`, not
`raceOver`, not `respawning`, `os.clock() >= flyingUntil` (no cannon flight), `os.clock() >= frozenUntil`, and
0.5 s have passed since launch. If it is false when the button is pressed, **no Nerve is spent** and the
button shakes.

| Situation | Rule |
|---|---|
| Loop, pipe, barrel, wall ride (`inLoop` or `State.normal.Y < 0.7`) | Hop and Float become a dash: cap 100 for 1.0 s. The button always does something, and nobody is thrown off a ceiling |
| Already in the air | Hop: allowed, sets `airVy = max(airVy, 0) + 40` once. Float: allowed, no lift, only the slow fall |
| Reaching a cannon while up | The cannon wins: `fire()` clears the ability |
| Frozen by a rival during an ability | Ability ends, Nerve is not returned |
| Rescue (fall or R) | Ability ends, Nerve kept |
| Restart | Nerve back to its start value |
| Finish line | Ability ends |
| A stronger boost is burning | `boostCap = max(both)`, as `powerBoost` does now |

**The hop needs care.** The ground ray reaches 7.5 studs and the hover servo pulls the rig back down.
Set `hopUntil = os.clock() + 0.25`, and after `groundSample()` treat `grounded` as false while
`os.clock() < hopUntil`. The takeoff branch would then overwrite `airVy`, so it must use
`airVy = math.max(surfFwd.Y * speed, 0) + hopUp` when a hop started this step. On a jump ramp
(`lastOnKicker`) the ramp's own launch wins and the hop is not spent: treat a ramp under the wheels as `maskOk = false`.

### 3.5 Records, medals, fairness

- Runs with a mask **count** for best times, medals, boards and ghosts, as gadget runs do. Masks are free and
  open to everybody; a second set of boards would split a small player base.
- Medal times do not change. Boards will drift faster by about 1-3 s; say so in the update note.
- `RaceState` is unchanged. Its limits (135 studs/s average, `couldDrive`, checkpoint order) sit above every cap here.
- Admin-skipped runs stay excluded (`RunTainted`).

### 3.6 Server checks

The rig is driven on the player's machine, so the ability starts there at once. The server decides who may
*own and show* a mask, and limits the rate.

`UseMask` is accepted only if: `RaceState.isRacing(player)`; the published `MaskId` is a real mask; at least 5 s since
launch; at least **10 s** since the last accepted use (Twin Spark's second dash is not sent). A refused call
is dropped without a message. An honest player cannot meet the 10 s limit often: 100 Nerve in 10 s needs near-perfect
play. The client holds the button for those 10 s too, so the two never disagree.

What this does not stop: a modified client can already set its own speed. `RaceState`'s limits remain the
protection for records.

### 3.7 Rivals

- Every rival has a mask (table in 3.9) and wears it always, in races, the yard and the podium.
- In a race a rival uses it only by setting the existing `boostUntil`/`burst` in `Pack` for the ability's length,
  at most 1.7 s. `Pack.EFFORT` still clamps the pace, so finish order and difficulty stay as tuned.
- First use 12-20 s after the launch, then every 22-34 s, never within 2 s of an attack by the same rival.
- Not in `peaceful` events, and not for players under 3 stars (`PEACE`).
- Mood bit **64** in `BotState` means "mask on". The client draws the glow and, for Frog and Thistledown rivals, a
  small visual lift of 6 studs. Bots stay on their line on the server.
- No warning is needed: a mask never hits anybody.

### 3.8 Look

- Half masks, brow to cheekbone, so the mouth that `RigMotion` moves stays visible. Riveted sheet
  metal, leather and lacquered wood, clearly made in a workshop. **No birds, no feathers or beaks, no masks
  that resemble any existing game's characters.**
- Built from at most 14 parts by `MaskModel.build(k, mask, finish)` using `RigKit`, measured from the head's centre as
  hats are (head 2.1 wide, looking along -Z, face at about z = -1.05). They replace the `face` piece (goggles, glasses,
  monocle) and fit under every hat.
- On players: a Model named `Mask` welded to the avatar's Head, exactly as `wearHat()` does with `TrophyHat`; stays on in
  the yard. Parts are massless, no collision, no query, no touch. No shadow on Light graphics.
- Using it: eyes light in the mask's colour, plus one effect each (dash streaks, a ring of dust under a hop,
  drifting seeds, sparks at the horns, green tread marks, steam, field lines, two sparks). Effects off or halved
  when `Quality.fancy()` is false.
- **Finishes** recolour the metal only. They are the cosmetic the shop and long goals use.

### 3.9 Data: `src/shared/Masks.lua` (paste as is)

```lua
--!strict
-- Masks: who a racer is. One ability each, paid for with Nerve, which good driving fills
-- (docs/19). A mask only ever moves its own wearer. Owned masks are worked out from what the
-- save already holds (rank, stars, days, rivals beaten), so nothing about ownership is saved.

export type Move = {
	kind: string, -- dash, hop, float, charge, grip, boil, pull, twin
	seconds: number,
	cap: number?, -- top speed for a starter rig; KartController scales it
	up: number?, -- studs a second, upwards
	fall: number?, -- fastest fall while floating
	steer: number?, -- times the usual steering
	skid: number?, -- times the usual skid charge
	idleCap: number?, -- pull: with nobody in reach
	again: number?, -- twin: seconds in which the second dash may be used
}
export type MaskDef = {
	id: string,
	name: string,
	ability: string,
	blurb: string,
	passive: string?,
	color: Color3, -- its glow
	base: Color3, -- its leather, wood or lacquer
	rank: number?, -- unlocked by any one of these five
	finishes: number?, -- events finished
	days: number?, -- days played, in a row or not
	stars: number?,
	rival: string?,
	move: Move,
	start: number?, -- Nerve at the launch, if not NERVE.start
	trick: number?, -- Nerve a trick, if not NERVE.trick
	skid1: number?, -- Nerve for a stage 1 skid, if not NERVE.skid[1]
	glide: number?, -- times the usual glide fall speed
}
export type Finish = {
	id: string,
	name: string,
	color: Color3,
	free: boolean?,
	coins: number?,
	rank: number?,
	days: number?,
	pack: string?, -- "starter" or "vip": comes with that pass
}

local rgb = Color3.fromRGB
local Masks = {}

Masks.NERVE = {
	full = 100,
	start = 50,
	perSecond = 0.8,
	skid = { 7, 13, 20 },
	trick = 10,
	trickMost = 3, -- tricks counted in one flight
	air = 10,
	airTime = 1.3,
	nearMiss = 8,
	nearMissGap = 1,
	loopPerfect = 15,
	loopDone = 5,
}
Masks.FIRST_USE = 5 -- seconds after the launch
Masks.COOLDOWN = 10 -- seconds between uses; the server holds to it too
Masks.INSTEAD = { kind = "dash", seconds = 1, cap = 100 } :: Move -- a hop or float in a loop or pipe
Masks.AIR_HOP = 40 -- a hop that starts in the air

Masks.list = {
	{
		id = "hare", name = "The Hare", ability = "Dash", blurb = "A burst of speed, anywhere.",
		passive = "Starts each race with a little more Nerve.",
		color = rgb(255, 196, 84), base = rgb(146, 92, 58), rank = 3, finishes = 3, start = 60,
		move = { kind = "dash", seconds = 1.7, cap = 116 },
	},
	{
		id = "bullfrog", name = "Bullfrog", ability = "Big Hop", blurb = "Jump right over trouble. Room for a trick, too!",
		passive = "Tricks give more Nerve.",
		color = rgb(140, 232, 110), base = rgb(56, 104, 66), stars = 12, trick = 13,
		move = { kind = "hop", seconds = 1.6, cap = 100, up = 66 },
	},
	{
		id = "thistle", name = "Thistledown", ability = "Float", blurb = "Lift off and drift across the corner.",
		passive = "Glides a little longer.",
		color = rgb(214, 170, 255), base = rgb(96, 74, 122), days = 2, rank = 14, glide = 0.85,
		move = { kind = "float", seconds = 3, cap = 96, up = 46, fall = 9 },
	},
	{
		id = "ram", name = "Old Ram", ability = "Charge", blurb = "Stacks and shoves can't slow you down.",
		color = rgb(255, 122, 84), base = rgb(88, 66, 58), rank = 12,
		move = { kind = "charge", seconds = 3.5, cap = 102 },
	},
	{
		id = "gecko", name = "Gecko", ability = "Grip", blurb = "Sharp turns, even on ice and walls.",
		color = rgb(96, 236, 200), base = rgb(38, 94, 100), stars = 30,
		move = { kind = "grip", seconds = 5, steer = 1.3 },
	},
	{
		id = "kettle", name = "Steam Kettle", ability = "Full Boil", blurb = "Skids charge twice as fast.",
		passive = "Small skids give more Nerve.",
		color = rgb(255, 236, 200), base = rgb(172, 88, 48), days = 7, rank = 28, skid1 = 10,
		move = { kind = "boil", seconds = 6, skid = 2 },
	},
	{
		id = "lodestone", name = "Lodestone", ability = "Pull", blurb = "Drawn along behind the racer ahead.",
		color = rgb(110, 176, 255), base = rgb(58, 62, 84), rival = "dunstan",
		move = { kind = "pull", seconds = 4, cap = 112, idleCap = 98 },
	},
	{
		id = "twin", name = "Twin Spark", ability = "Two Dashes", blurb = "Dash, then dash again when you choose.",
		color = rgb(255, 244, 150), base = rgb(120, 34, 52), rival = "wren",
		move = { kind = "twin", seconds = 1.1, cap = 106, again = 6 },
	},
} :: { MaskDef }

Masks.byId = {} :: { [string]: MaskDef }
for _, m in Masks.list do
	Masks.byId[m.id] = m
end

-- what each rival wears
Masks.OF_RIVAL = {
	odette = "bullfrog", bram = "hare", junia = "kettle",
	corvin = "ram", sabela = "gecko", dunstan = "lodestone",
	ingrid = "thistle", tobias = "ram", maren = "gecko",
	calla = "thistle", ferro = "hare", wren = "twin",
} :: { [string]: string }

Masks.FINISHES = {
	{ id = "plain", name = "Tin", color = rgb(186, 192, 198), free = true },
	{ id = "brass", name = "Brass", color = rgb(226, 172, 78), rank = 10 },
	{ id = "obsidian", name = "Obsidian", color = rgb(40, 36, 52), rank = 30 },
	{ id = "founders", name = "Founders' Gold", color = rgb(255, 214, 96), rank = 50 },
	{ id = "frost", name = "Frost", color = rgb(196, 236, 255), days = 21 },
	{ id = "aurora", name = "Aurora", color = rgb(116, 240, 196), days = 45 },
	{ id = "ivory", name = "Ivory", color = rgb(246, 236, 214), coins = 3000 },
	{ id = "cobalt", name = "Cobalt", color = rgb(56, 104, 214), coins = 8000 },
	{ id = "lacquer", name = "Red Lacquer", color = rgb(196, 40, 48), coins = 15000 },
	{ id = "copper", name = "Bright Copper", color = rgb(236, 136, 86), pack = "starter" },
	{ id = "rosegold", name = "Rose Gold", color = rgb(244, 172, 164), pack = "vip" },
} :: { Finish }

Masks.finishById = {} :: { [string]: Finish }
for _, f in Masks.FINISHES do
	Masks.finishById[f.id] = f
end

export type Record = { rank: number, stars: number, finishes: number, days: number, beaten: { [string]: boolean } }

function Masks.unlocked(m: MaskDef, r: Record): boolean
	return (m.rank ~= nil and r.rank >= m.rank)
		or (m.stars ~= nil and r.stars >= m.stars)
		or (m.finishes ~= nil and r.finishes >= m.finishes)
		or (m.days ~= nil and r.days >= m.days)
		or (m.rival ~= nil and r.beaten[m.rival] == true)
end

-- `bought` holds the ids paid for with coins and the starter pack's
function Masks.finishOwned(f: Finish, rank: number, days: number, bought: { [string]: boolean }, vip: boolean): boolean
	return f.free == true
		or (f.rank ~= nil and rank >= f.rank)
		or (f.days ~= nil and days >= f.days)
		or bought[f.id] == true
		or (f.pack == "vip" and vip)
end

return Masks
```

---

## 4. Coming back

### 4.1 Daily jobs (improved)

- Same three rows, paid automatically when done (as now). Up to 850 coins a day.
- The day's three are chosen **once** per player and saved (`jobs.ids`), so a rank gained at noon cannot swap one.
- One easy (always "Finish 3 events"), one medium, one hard, together about 15 minutes. Medium: `gadgets`, `clock`, `courses`,
  `stars`, `mask`. Hard: `podium`, `win`, `cogs`, `gates`. Give each `POOL` entry a `level = 2` or `3`.
- `Jobs.forDay(day, hasMask)` picks one of each level with `Random.new(day)`; `mask` is skipped for a player without one. All others can be
  done on the first course with a starter rig. None needs Robux.
- New job in the pool: `mask`, "Use your mask 5 times", goal 5, 150 coins.
- Players with no finished race see no jobs, as now.

### 4.2 Weekly goals

Same for everybody, new on Monday 00:00 UTC with the weekly course. Paid automatically. **Any three of the five
earn the bonus**, so a bad fit never blocks it. Total 5 × 300 + 1,000 = 2,500.

### 4.3 Playtime gifts

Four gifts a day at 5, 10, 20 and 40 active minutes: 75, 125, 175, 275 = 650 coins.
The player collects them with a tap in REWARDS. Uncollected ones that were ready are **paid automatically** at the day
change or on the next visit, and the welcome message says so.

An active minute is one in which the server saw a launch, a finish, or the character or rig move 20 studs. Minutes are
saved per day, so leaving and rejoining neither loses nor repeats them. Nothing is given after 40 minutes, so nobody is paid to sit there.

### 4.4 Calendar

A card of **seven days that pauses**: visit n is the nth day *played*, so a missed day only means the next one waits. After seven,
the next card begins. Visit n pays 100 + 25 × min(n, 7) (exists), plus 250 on every 7th (new), plus that visit's prize paint (exists),
mask (2 and 7) or finish (21, 45). Day 7 is the big one: a mask, Borealis paint, a victory pose and 525 coins.

Paid automatically: at load, and now also at midnight for somebody online, but never in the middle of a race (it waits for the finish).

**First seen after the first finished race, never on joining.** On visit 1 the coins are paid at load without a word, and the
message ("Day 1: +125. Tomorrow: Thistledown, a new mask!") comes with the first results. From visit 2 the short toast after joining stays as it is
today; the calendar itself never opens by itself.

### 4.5 Rank road

One horizontal road, rank 1 to 50, built by `Rewards.road()`: coins at each rank, a title, mask or finish where there is
one. Masks that come from worlds and rivals are shown in the mask screen instead, with their condition.

### 4.6 Data: `src/shared/Rewards.lua` (paste as is)

```lua
--!strict
-- What there is to come back for: gifts for time played, the week's goals, the calendar and
-- the rank road (docs/19). Only rules live here; DataService counts and pays. Missing a day
-- costs nothing.

local Shared = script.Parent
local Masks = require(Shared:WaitForChild("Masks"))
local Ranks = require(Shared:WaitForChild("Ranks"))
local Rivals = require(Shared:WaitForChild("Rivals"))

export type Gift = { minutes: number, coins: number }
export type Goal = { id: string, text: string, kind: string, goal: number, coins: number }
export type Day = { day: number, coins: number, paint: string?, finish: string?, mask: string? }
export type Step = { rank: number, coins: number, title: string?, mask: string?, finish: string? }

local Rewards = {}

Rewards.GIFTS = {
	{ minutes = 5, coins = 75 },
	{ minutes = 10, coins = 125 },
	{ minutes = 20, coins = 175 },
	{ minutes = 40, coins = 275 },
} :: { Gift }

-- `kind` is what DataService.workOn counts for the jobs
Rewards.WEEK = {
	{ id = "finish", text = "Finish 15 events", kind = "finish", goal = 15, coins = 300 },
	{ id = "stars", text = "Earn 15 stars", kind = "stars", goal = 15, coins = 300 },
	{ id = "podium", text = "Reach the podium 6 times", kind = "podium", goal = 6, coins = 300 },
	{ id = "weekly", text = "Finish on the course of the week 3 times", kind = "weekly", goal = 3, coins = 300 },
	{ id = "days", text = "Play on 3 days", kind = "days", goal = 3, coins = 300 },
} :: { Goal }
Rewards.WEEK_NEED = 3 -- any three bring the bonus
Rewards.WEEK_BONUS = 1000

Rewards.SEVENTH = 250 -- extra on every 7th visit

-- the week a day (Jobs.today()) is in; turns over on Monday, like WeeklyService
function Rewards.weekOf(day: number): number
	return math.floor((day - 4) / 7)
end

function Rewards.visit(n: number): Day
	local out: Day = { day = n, coins = 100 + 25 * math.min(n, 7) + (n % 7 == 0 and Rewards.SEVENTH or 0) }
	for _, p in Rivals.PRIZE_PAINTS do
		if p.days == n then
			out.paint = p.id
		end
	end
	for _, f in Masks.FINISHES do
		if f.days == n then
			out.finish = f.id
		end
	end
	for _, m in Masks.list do
		if m.days == n then
			out.mask = m.id
		end
	end
	return out
end

function Rewards.road(): { Step }
	local steps: { Step } = {}
	for rank = 2, Ranks.MAX do
		local title = Ranks.title(rank)
		local step: Step = { rank = rank, coins = Ranks.reward(rank), title = title ~= Ranks.title(rank - 1) and title or nil }
		for _, m in Masks.list do
			if m.rank == rank then
				step.mask = m.id
			end
		end
		for _, f in Masks.FINISHES do
			if f.rank == rank then
				step.finish = f.id
			end
		end
		table.insert(steps, step)
	end
	return steps
end

-- coins of the gifts that are ready and not collected; `taken` is how many were
function Rewards.giftsReady(minutes: number, taken: number): (number, number)
	local n, coins = 0, 0
	for i, g in Rewards.GIFTS do
		if i > taken and minutes >= g.minutes then
			n += 1
			coins += g.coins
		end
	end
	return n, coins
end

return Rewards
```

`Ranks.MAX`, `Ranks.title` and `Ranks.reward` exist. Gifts are collected in order, so one number (`taken`) is enough.

---

## 5. Shop

One screen, four rows. Opened only by the player (dock button or the COINS plate in the wallet).

| Row | Contents | Paid with |
|---|---|---|
| Starter pack | Cosmetics only: the Bright Copper mask finish and the Copperline rig paint with its ribbon of light. Always available | Robux (pass) |
| VIP pass | × 1.5 coins from events for good, the Rose Gold finish | Robux (pass) |
| Coins | 4 packs | Robux (products) |
| Mask finishes | Ivory 3,000, Cobalt 8,000, Red Lacquer 15,000 | Coins |

**Suggested prices** (the owner sets the real ones on Roblox):

| Item | Contents | Suggested Robux | Play time it equals, at about 7,300 coins an hour |
|---|---|---|---|
| Pouch | 2,500 coins | 49 | 20 minutes |
| Crate | 7,000 coins | 119 | 1 hour |
| Cart | 16,000 coins | 249 | 2.2 hours |
| Vault | 40,000 coins | 549 | 5.5 hours |
| Starter pack | finish + paint | 79 | |
| VIP | × 1.5 event coins + finish | 299 | |

**VIP is × 1.5, not × 2.** `Config.vipCoinMultiplier` is 2 today; nobody owns the pass because its id is 0. An hour a
day buys everything in about 28 days without VIP, 21 at × 1.5 and 17 at × 2 (estimate). It applies to event coins only (as now), never to gifts, jobs or ranks.

**Copperline paint**: add to `Rivals.PRIZE_PAINTS` (Step 0) `{ id = "copperline", name = "Copperline", pack = "starter", color = rgb(196, 104, 62), ribbon = { rgb(255, 206, 150), rgb(236, 110, 60) } }`,
and `pack: string?` to its type. `prizeWon` stays false for it; `paintOwned` adds `p.grants.starter == true`. The Workshop shows the
paint only if owned (an unowned one would be an advert there).

**Behaviour**
- Prices are read on the client with `MarketplaceService:GetProductInfoAsync(id, Enum.InfoType.Product or .GamePass)` in a
  `pcall`, because Roblox may show each player a different price (docs). Never write a price in code. Until it arrives the
  button shows "..." and cannot be pressed; if it fails, or `IsForSale` is false, the item says "Not available right now".
- Id 0: the item is **hidden**. If a whole Robux row is hidden, so is its heading. With all ids 0 the shop shows the finishes and
  one plain line: "More is coming to the shop later." No dead buttons.
- Both a rig paint and a mask finish are put on at once after buying the starter pack, so the buyer sees what they got.
- An owned pass shows "Yours. Thank you!" and no price.
- Coin finishes: the button says the price. With too few coins it is grey and says "2,140 more coins". It does **not**
  offer coin packs at that moment.
- After a purchase: a toast, and the coins fly into the wallet. No second offer.
- The client opens the Roblox prompt (`PromptProductPurchase`, `PromptGamePassPurchase`). The server grants.

**Granting**
- Leave free trials **off** for the starter pass (they are off by default).
- `MonetizationService` stays the only owner of `ProcessReceipt`. (`BindReceiptHandler` now exists beside it (docs); no reason to move.)
- The pass page says a free trial also fires `PromptGamePassPurchaseFinished` with `true`, and permanent goods must only be given
  when `MarketplaceService:GetPassOwnershipAsync(player, passId).Owned` is true (docs). The engine reference page I read does not
  list that method: **check** it in Studio. If it is missing, use `UserOwnsGamePassAsync` and leave trials off for the starter pass.
- VIP is applied while owned and never saved, so `UserOwnsGamePassAsync` is right there.
- Pass checks run at join and are retried 5 times (2, 4, 8, 16, 32 s). Today one failed call loses VIP for the visit.

### 5.1 Data: `src/shared/Shop.lua` (paste as is)

```lua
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
```

In `GameConfig` (WP1): add `products = { pouch = 0, crate = 0, cart = 0, vault = 0 }`, set `vipCoinMultiplier = 1.5`, keep
`gamepasses` and `productCoins`. `MonetizationService` builds "product id → coins" from `Shop.COINS` and `Config.products`,
skipping 0, then adds anything in `productCoins`. Nothing in the shop is random, for Robux or for coins.

---

## 6. Economy check

**What there is to buy** (added up from `KartParts.lua` by script):

| Sink | Coins |
|---|---|
| 33 ordinary parts (6 are free) | 28,000 |
| 7 showpieces | 65,000 |
| Upgrades, ordinary parts, levels 1 to 5 | 119,496 |
| Upgrades, showpieces | 49,000 |
| Mask finishes (new) | 26,000 |
| **Total** | **287,496** |

A player who only wants the best ordinary rig needs far less: 9,600 for the best part in each slot and 33,000 to max them.

**What comes in**

| Source | Coins |
|---|---|
| Events | about 330 each, so about 7,300 an hour (estimate) |
| Jobs | up to 850 a day |
| Gifts (new) | up to 650 a day |
| Visit | 125-275 a day, +250 every 7th |
| Week (new) | up to 2,500 |
| Ranks, once | 32,880 in all |
| Medal milestones, once | 13,500 in all (not in the table below) |

**Result** (simple simulation; players on 15 and 30 minutes complete 35% and 70% of the jobs, 25% and 60% of the week):

| Play a day | Day 1 | Day 2 | Day 7 | Day 14 | Day 30 | Owns everything |
|---|---|---|---|---|---|---|
| 15 min | 3.6k, rank 6 | 6.6k, r8 | 24k, r16 | 46k, r22 | 95k, r31 | after day 90 |
| 30 min | 6.4k, r8 | 13k, r12 | 44k, r22 | 85k, r30 | 176k, r41 | day 50 |
| 60 min | 12k, r12 | 23k, r17 | 80k, r30 | 154k, r40 | 315k, r50 | day 28 |
| 120 min | 22k, r17 | 42k, r24 | 139k, r40 | 266k, r50 | 533k, r50 | day 16 |

Reading it:
- **No stall early.** The first hour brings about 12,000 coins, more than the best ordinary part in every slot costs.
- **New extras are small.** For the 60-minute player, gifts and week goals are about 1,000 of 10,000 coins a day. Playing pays; waiting does not.
- **It runs dry** for the 1-2 hour player between day 16 and 28. After that only medals, boards, ghosts and the 45-visit
  finish remain. This plan does not solve that; new courses or a season would.
- Do not raise prices for live players. If analytics show more than 10,000 coins an hour, lower the gifts first.

### 6.1 What paying buys in a race

The owner wants Robux to help with better gear, so coin packs stay. What follows is worked out from `KartParts` and
`Tuning`; the seconds are upper bounds, not measurements.

| Rig | Coins | Top-speed stat | Speed ceiling |
|---|---|---|---|
| Starter, level 1 | 0 | 1.00 | 80 studs/s |
| Starter, all level 5 | 9,000 | 1.32 | 92 |
| Fastest ordinary parts, level 1 | 7,200 | 1.63 | 103 |
| The same, all level 5 | 34,200 | 1.70 (the limit) | 105 |

- **A payer only gets there sooner.** 34,200 coins is about 5 hours of racing, less with jobs, ranks and gifts. One Vault (40,000) buys it on
  day 1. After that the payer has nothing a free player cannot have. Showpieces are looks: at full level the best one is no faster.
- **How large it can get.** The best rig's ceiling is 31% above a brand-new one: at most about 18 s on a 75 s run, if the whole course
  were driven at the ceiling. That is large, and it is the same gap that exists today between an old and a new player.
- **What already bounds it.** Every stat is clamped at 1.7. Worlds open by stars, not coins. Rivals match 60% of a better rig (`Pack.RIG_SHARE`).
  Masks and gadgets are not for sale. Boards: anybody with 5 hours of play has the same rig as a payer.
- **New bound, against real people.** Nothing evens out a group race today. New rule (WP2, in `KartController`): in a group race, a rig drives with
  `top = math.max(own, best in the group - 0.2)`. The gap in ceiling is then at most 7 studs/s, or 7%: about 5 s in 75. Being fastest still helps;
  driving well, gadgets and masks decide. `StatTopSpeed` of every player is already visible to all, so no server change is needed. Read it once at the launch,
  for players with `InGroupRace` and the same `HeatId`, and use it in `ceiling()` and for `statTop`. Say on the group race sign: "Slower rigs get a lift."
- A lifted run is still slower than the best rig can do, so it may count for records.

---

## 7. Saved profile

New fields in `defaultProfile()` (`DataService`, WP1):

```lua
mask = "", -- "" until the first one is unlocked
finish = "plain",
finishes = {}, -- { [id] = true }: bought with coins or from the starter pack
play = { day = 0, minutes = 0, taken = 0 }, -- gifts
week = { id = 0, have = {}, bonus = false },
grants = {}, -- { starter = true }: one-time packs already given
```
and `jobs` gains `ids = {}`.

**Existing saves**
- `profileFrom` keeps defaults for missing top-level fields, so all six new ones are safe without a migration.
- Nested tables are **not** merged. After loading: `profile.jobs.ids = profile.jobs.ids or {}`; for `play` and `week`, replace the whole
  table with the default if any key is missing or has the wrong type.
- `mask` not in `Masks.byId` or no longer unlocked → `""`. `finish` unknown or not owned → `"plain"`. For the Rose Gold
  finish, check ownership **after** the pass check, not at load: keep it saved, publish "plain" until VIP is known.
- If `mask == ""` and any mask is unlocked, put on the first unlocked one. Veterans may unlock several at once: one toast,
  "4 masks are waiting for you. Press E in a race!", not four plates.
- Days and finishes already saved (`dailyStreak`, `finishes`) count, so a regular gets the day 2 and day 7 masks at once.
- Do not back-pay gifts or weeks. Rank coins were already paid.
- `jobs.ids` empty while `jobs.day` is today (the day of the update): fill it from the old rule once, so nobody's progress is lost.
- **Rolling back is safe**: the old server keeps unknown fields, so masks and finishes survive a round trip.
- Store name and key stay `WorksProfiles_v1`, `p_<UserId>`. Never rename.
- Size: under 400 extra bytes a player.

---

## 8. Remotes, events and attributes

### 8.1 Remotes (in `ReplicatedStorage.Remotes`)

| Name | Way | Payload | Made by | Server checks |
|---|---|---|---|---|
| `SelectMask` | C→S | `id: string` | WP1 | string, real mask, unlocked (or `AdminUnlockAll`), not racing |
| `SelectFinish` | C→S | `id: string` | WP1 | string, real finish, owned, not racing |
| `BuyFinish` | C→S | `id: string` | WP1 | string, has `coins`, not owned, enough coins; then takes coins, owns, selects |
| `ClaimGift` | C→S | none | WP1 | profile loaded; pays every ready gift at once; at most one call a second |
| `UseMask` | C→S | none | WP2 | section 3.6 |
| `MaskFx` | S→C | `{ by = "p<UserId>", mask = id, seconds = n }` to every heat member, sender included | WP2 | |
| `RewardFx` (exists) | S→C | new fields below | WP1 | |

`RewardFx` additions, all optional. On a finish or a visit: `masks: { string }` (newly unlocked ids; a mask can arrive without a rank-up), `maskFitted: boolean`, `week: { string }` (news lines).
Not a finish: `gifts: number` (coins paid for gifts), `daily`, `tomorrow` (exist), `finishId: string` (a finish received).

### 8.2 Server-side events (in `ServerStorage`)

| Name | Payload | Made by | Used by |
|---|---|---|---|
| `GrantPurchase` (exists, extended) | `Invoke(player, grant, receiptId) → boolean`; `grant` is a number of coins (as now) **or** `{ coins: number?, finish: string?, paint: string?, once: string? }` (`finish` and `paint` are put on) | WP1 | WP5 |
| `MaskJobBus` (BindableEvent) | `(player)` for each accepted use | WP1 | WP2 fires |
| `MaskWornBus` (BindableEvent) | `(player)` when mask or finish changes | WP1 | WP3 redraws |
| `EconomyBus` (BindableEvent) | `(player, flow: "source" or "sink", amount, why: string, sku: string)` | WP1 | WP5 logs |
| `MilestoneBus` (exists) | new kinds: `"mask"` (id), `"gift"` (n), `"week"` (goals done), `"finishBought"` (id) | WP1 | WP5 logs |

With `once`: if `p.grants[once]` is already true, return true and give nothing. Otherwise grant, set it, and answer only after the save, as now.
Scripts that use a bus made elsewhere call `WaitForChild`.

### 8.3 Player attributes (all written by WP1)

| Name | Type | Meaning |
|---|---|---|
| `MaskId` | string | worn mask, `""` for none |
| `MaskFinish` | string | finish shown |
| `MasksJson` | JSON `{ [id]: true }` | unlocked |
| `FinishesJson` | JSON `{ [id]: true }` | owned |
| `PlayMinutes` | number | active minutes today |
| `GiftsTaken` | number | 0-4 |
| `GiftsReady` | number | ready to collect: **the only thing that lights a dot** |
| `WeekJson` | JSON `{ bonus: boolean, rows: { { text, goal, coins, have } } }` | |

`JobsJson` keeps its row shape (`LobbyLife` and `JobsUI` read it). `VIPDoubleCoins` and `HasStarterPack` keep their names and owner (WP5).

### 8.4 Client events (`ClientBus`)

| Event | Payload | Fired by | Heard by |
|---|---|---|---|
| `openRewards` | `tab: "today" / "week" / "road"?` | WP6 dock | WP4 |
| `openShop` | none | WP6 dock and wallet | WP5 |
| `openGadgets` (exists) | none | dock, KIT tabs | WP2 `GadgetController` |
| `openMasks` | none | KIT tabs, RankUp plate | WP2 `MaskPicker` |
| `maskDown` | none | WP2 `TouchHUD` | WP2 `MaskController` |
| `maskMove` | `move: Masks.Move` | WP2 `MaskController` | WP2 `KartController` |
| `maskEnd` | none | WP2 `KartController` | WP2, WP3 |
| `maskUsed` | `id: string` | WP2 `MaskController` | WP3 `MaskFx` (own rig, at once) |

`ClientBus.fire` starts handlers separately and returns nothing, so `MaskController` reads `State.maskOk` **before** it spends Nerve.
`DriveState` gains `maskOk = false`, `mask = ""` (kind of the running ability, "" for none) and `nerve = 0` (0-1).

---

## 9. Screens

All use `UIKit`: authored at 1280 × 720, no text under 21 px on touch, one menu open at a time via `K.open`/`K.close`, B or
the X closes, first control selected for gamepads, every target at least 44 px after scaling on an 667 × 375 phone.

### 9.1 Yard

```
[Rank 12 Tinkerer ▓▓▓░░]  [● 4,210 coins]                                   [gear]
[map    COURSES ]
[wrench WORKSHOP]
[bolt   KIT     ]
[gift   REWARDS ●]
[cart   SHOP    ]
[people RACE A FRIEND / INVITE]

                    ┌──────────────────────────────┐
                    │  RACE: Millrace Coil, Gates  │
                    │  12 stars opens Kiln Canyon  │
                    └──────────────────────────────┘
```

- **One next action**: the big RACE sign, naming the event from `Goals.nextEvent`, with one line from `Goals.line`. Nothing else on screen is coral.
- Removed from the yard: the jobs tickets on the right (now in REWARDS), the star and rig numbers in the wallet (they are in COURSES and WORKSHOP).
- GADGETS becomes **KIT**: gadgets and masks in one place, with two tabs.
- Dots: only REWARDS, only while `GiftsReady > 0`. The old "something new" dots go. New things are announced once by the RankUp plate or results card.
- Newcomers (no finished race): only the RACE sign and the lit path, as now. After the first finish: COURSES, WORKSHOP, KIT, REWARDS (which holds the calendar, seen now for the first time). SHOP appears after the **fourth** finish, about 10 minutes in, without any announcement.
- At the start line (`inPlay`) the dock shows COURSES, KIT and LEAVE as pictures; REWARDS and SHOP are hidden. While racing, none.

### 9.2 REWARDS (`RewardsUI`, panel 1040 × 600)

```
[ TODAY ] [ WEEK ] [ RANK ROAD ]                                       [X]
 Time played today: 14 min
 (5m ✓75)  (10m 125)  (20m 175)  (40m 275)                [ COLLECT 125 ]
 Jobs                                     
   Finish 3 events      ▓▓░ 2/3   150
   Earn 4 stars         ▓▓▓ done  200 ✓
   Win a Grand Race     ░░░ 0/1   200       All three: +300
 Calendar   visit 9.  "Miss a day and it waits for you."
   [8 ✓][9 ✓][10 Ember][11][12][13][14 Royal +250]   < >
```

- COLLECT is the only button in the tab, shown only when something is ready; it collects all ready gifts.
- Calendar shows the current seven visits; arrows look ahead to visit 45. Paints and finishes show as colour swatches, masks as their picture.
- WEEK: five rows, a bar "3 of 5 for +1,000", and "New goals on Monday". No ticking clock.
- RANK ROAD: scrolls sideways, opens at the player's rank, big posts at masks, titles and finishes, past ones ticked. Bumpers L1/R1 change tabs, stick scrolls.
- Phone: same layout; the calendar row scrolls.

### 9.3 KIT: masks tab (`MaskPicker`, same frame as the gadget shelf)

Eight cards, 4 × 2: the mask drawn by `MaskIcons`, name, ability. Selecting one shows a large picture, blurb, passive, how to fill Nerve in one line, and
**WEAR**. Locked ones show the mask dark with its condition: "Rank 12", "12 stars", "Play on 2 days", "Beat Dunstan". Below: a row of finishes; those for sale say their price
and buy on a second press of the same button ("Buy for 3,000?"). Tabs `GADGET` / `MASK` at the top of both screens; each closes itself and fires the other's open event.

### 9.4 Race HUD

- Keyboard and gamepad: a round Nerve dial, 84 px, above the gadget button (`AnchorPoint (1,1)`, `UDim2.new(1, -42, 1, -256)` in the same scaled frame as the
  gadget button), with the mask's picture, a ring that fills, and the key (`E` / `B`).
- Touch: the dial **is** the button. It goes in `TouchHUD`'s high row at x = 0.73, clear of the gadget dial, size as the thumb buttons.
- Full: the ring glows and gives one soft sound. Not full: pressing shakes it. No text messages, except the first time.
- **First time**, in the first race with a mask: one FTUE line when Nerve is first full: "Your mask is ready! Press E." Then `maskKnown` is saved and it never returns.
- Bindings are a new `InputContext` with one `InputAction` (`E`, `ButtonB`), enabled only while racing. This is Roblox's
  recommended way for new actions. Do not convert the old inputs in this update. `ButtonB` stays "back" in menus: disable the context while `K.menuOpen()`.

### 9.5 Results card

At most **two** news lines, in this order: new mask, new world, new paint, new gadget, medal, week goal, job. The rest is dropped (it shows in REWARDS).
NEXT stays the selected button. No shop, no gift reminder.

### 9.6 SHOP (`ShopUI`, panel 1040 × 600)

Rows as in section 5, each item a card with picture, plain text and a button with its price. No timers, no ribbons, no highlighted "best" card. A line at the bottom:
"Everything that makes a rig faster can be earned by racing."

---

## 10. Analytics

Server only; nothing is sent from Studio (docs). Limits (docs): 120 + 20 × concurrent players requests a minute for the whole game, 100 custom event names, 3 custom
fields an event, 10 currencies, 10 funnels, 100 steps. So nothing is logged per mask use; it is added up per race. Wrap every call in `pcall`.

| Event | Call | Value | Fields |
|---|---|---|---|
| Onboarding funnel (exists) | `LogOnboardingFunnelStepEvent` | steps 1-5 unchanged. Add 6 "First mask", 7 "First mask used", 8 "Second day" | |
| Coins in | `LogEconomyEvent` Source | amount; one per finish, sku = event mode | `Gameplay`, `TimedReward`, `IAP` |
| Coins out | `LogEconomyEvent` Sink | amount; sku = part, upgrade or finish id | `Shop` |
| `MaskUnlocked` | `LogCustomEvent` | rank then | mask id |
| `MaskRace` | same, at finish or leave | uses in that race | mask id, mode, course |
| `RaceEnd` | same | seconds | mode, course, "finish" / "fail" |
| `GiftClaimed` | same | gift number | |
| `WeekGoals` | same, on each goal | goals done | |
| `ShopOpened` | same, once a visit | finishes so far | |
| `VisitLength` | same, on leaving | active minutes | visit bucket: 1, 2, 3-7, 8+ |

Do not add funnel steps between old ones: numbers 1-5 have history. The docs page shows `LogCustomEvent(player, name, value)`; the exact form of the
custom-fields argument was not shown there: **check** the engine reference first. `ShopOpened` needs a small remote `ShopSeen` (C→S, no payload, once a visit), made by WP5.

**Measures to hold it against** (from the research; median of large Roblox games): 10.3% come back on day 1, 1.6% on day 7, a session lasts 9.8 minutes.
A small game may be lower. First aim for those, later 15% and 4%.

**What to look at after a week**: share reaching a first mask (aim 60% of first finishers), second-day return against the week before, uses per race
for each mask (0.5 or less means unclear, above 3 means the meter is too fast), coins per hour against 7,300.

---

## 11. Work packages

Paths are under `src/`. **New** files are marked +. No file appears twice.

### Step 0: contracts (coordinator, before anybody starts, about 5 new or small edits)
- + `shared/Masks.lua`, + `shared/Rewards.lua`, + `shared/Shop.lua`: paste from this document. Afterwards frozen: WP1 is their owner for corrections.
- `shared/DriveState.lua`: the three new fields (then WP2's).
- `shared/UIKit.lua`: icons `gift`, `cart`, `mask`, `calendar` in the style of the existing ones, and `K.menuOpen(): boolean` (then WP6's).
- `shared/Rivals.lua`: the Copperline paint and the `pack` field (then WP3's).
- `shared/GameConfig.lua`: `products`, `vipCoinMultiplier = 1.5`, sounds `maskFull`, `maskUse`, `giftClaim` reusing existing licensed ids (then WP1's).

### WP1: Save, rewards and economy (server core)
Owns: `server/DataService.server.lua`, `shared/GameConfig.lua`, `shared/Jobs.lua`, `shared/Ranks.lua`, `shared/Masks.lua`, `shared/Rewards.lua`, `shared/Shop.lua`,
`server/AdminService.server.lua`, `client/AdminPanel.client.lua`, + `server/PlayClock.server.lua`, + `tools/test_rewards.py`.

Does: section 7; the remotes and buses marked WP1; publishing; jobs, weeks, gifts, calendar at midnight; auto-fit of the first mask; `maskKnown` in `ALLOWED_SETTINGS`;
`EconomyBus` calls at each coin change (finish, job, week, gift, visit, rank, part, upgrade, finish bought).
`PlayClock` decides which minutes were active and calls DataService through a BindableEvent `PlayMinuteBus(player)`.
For tests: in Studio only, `Jobs.today()` adds `workspace:GetAttribute("TestDayOffset")`, and the admin panel gets "next day", "+10 minutes", "+5 ranks".
Take care with paying twice: raise `taken`, `week.have`, `grants` **in the same step** as the coins, with no yield between.

### WP2: Mask driving, controls and picker
Owns: `client/KartController.client.lua`, `shared/InputState.lua`, `shared/DriveState.lua`, `shared/Tuning.lua`, `client/TouchHUD.client.lua`, `client/GadgetController.client.lua`,
`client/DriveHud.lua`, `client/Slipstream.client.lua`, `client/FTUE.client.lua`, `shared/Prompts.lua`, + `server/MaskService.server.lua`, + `client/MaskController.client.lua`, + `client/MaskPicker.client.lua`.

Does: sections 3.2-3.6, 6.1 (group races), 9.3, 9.4. Every ability passes through one place in `KartController`: a `mask` record `{ move, untilAt }`, cleared by `endMask()`, called from
`resetToStart`, `fallRespawn`, `fire`, `playerFrozen` and `finished`. Do not reuse `draft` for Lodestone (`Slipstream` writes it); find the racer ahead in `Company.near` in `MaskController`: it lists
every racer with its `gap`, however far. Also the lift for slower rigs in group races (6.1).
In `GadgetController`, only the shelf gets the two tabs; the gadget rules do not change.

### WP3: Mask looks, effects and rivals
Owns: `shared/DriverModel.lua`, `shared/Rivals.lua`, `shared/KartModel.lua`, `server/KartService.server.lua`, `server/Bots.lua`, `server/Pack.lua`, `server/Showroom.server.lua`,
`client/HeatView.client.lua`, `client/Podium.client.lua`, `client/RigMotion.client.lua`, `client/GadgetFx.client.lua`, + `shared/MaskModel.lua`, + `shared/MaskIcons.lua`, + `client/MaskFx.client.lua`.

Does: sections 3.7 and 3.8. Interfaces others use:
`MaskModel.build(kit, maskId, finishId)`; `MaskIcons.draw(parent, maskId, size: UDim2, pos: UDim2, finishId: string?, dark: boolean?): Frame` (flat UI shapes like `GadgetIcons`).
**Publish `MaskIcons` with plain placeholder shapes on the first day**, because WP2, WP4 and WP5 draw with it.

### WP4: Rewards screen and rank plate
Owns: + `client/RewardsUI.client.lua`, `client/RankUp.client.lua`, `client/JobsUI.client.lua`, `client/LobbyLife.client.lua`, `server/WeeklyService.server.lua`.

Does: section 9.2; RankUp shows a new mask ("Your first mask", or "New mask", with its picture and key; one plate however many). `JobsUI` loses the ticket column and keeps the
RACE sign and goal line. Reads attributes only; fires `ClaimGift`. `WeeklyService` changes only if its week number differs from `Rewards.weekOf`: test that they agree.

### WP5: Shop, purchases and analytics
Owns: + `client/ShopUI.client.lua`, `server/MonetizationService.server.lua`, `server/AnalyticsService.server.lua`, `server/BadgeService.server.lua`.

Does: sections 5, 9.6 and 10. Starter pack: on confirmed ownership, `GrantPurchase:Invoke(player, { finish = "copper", paint = "copperline", once = "starter" }, "pass_starter")`, at join too, until it returns true.
`BadgeService` only gains handling for later mask badges if ids are not 0; it may stay untouched.

### WP6: Yard, dock and results
Owns: `shared/UIKit.lua`, `shared/HudKit.lua`, `shared/Goals.lua`, `shared/Newcomer.lua`, `client/LobbyController.client.lua`, `client/YardFirst.client.lua`, `client/RaceHudResults.client.lua`,
`client/RaceHud.client.lua`, `client/SettingsUI.client.lua`, `client/GarageUI.client.lua`, `client/CourseMap.client.lua`, `server/LobbyService.server.lua`, `server/LobbyFair.lua`.

Does: sections 9.1 and 9.5; stars and rig rating shown at the top of COURSES and WORKSHOP; the yard's GADGETS board renamed KIT (keep the part name `GadgetStand`); toasts for gifts and finishes in `RaceHudResults`.

**Everything else** (tracks, scenery, sounds, camera, weather, `RaceState`, `MultiplayerService`, `GadgetService`, `Challenges`, `KartParts`, `Gadgets`) is not touched by anybody.

---

## 12. Order of integration

Each engineer works in their own git worktree. Only the coordinator uses Studio, and merges in this order, running the acceptance tests of a package after merging it:

1. **Step 0**, then all six start.
2. **WP1**: attributes and remotes appear; nothing visible changes. Test with an old save here, before anything else.
3. **WP3**: rivals and avatars wear masks; still no abilities.
4. **WP2**: abilities work.
5. **WP4**, 6. **WP6** (in this order: the dock must not point at a screen that is not there), 7. **WP5** last, with ids 0.
8. Full pass (12.1), publish, watch analytics for a day. Then the owner creates products; ids go in as a separate small update.

If time is short, steps 1-4 are a complete update by themselves ("Masks"); 5-7 are a second one. Until WP6 lands, WP2 keeps the dock's GADGETS button opening the shelf, whose MASK tab works.

### Before every merge
`python tools/luacheck.py`, `python tools/globalcheck.py` (both clean on all 165 files today), `python tools/test_rewards.py` once it exists, and `bin/rojo.exe build -o` to a temporary file, not over `place.rbxl`.

### 12.1 Full pass
New account from the first second to rank 5; an old save; keyboard, gamepad and a 667 × 375 phone in the device simulator; Light and Fancy graphics; two players in one group race seeing each other's masks; output free of errors.

---

## 13. Acceptance tests

**WP1**
1. A copy of an old save (no new fields) loads: coins, parts, stars, times equal before and after; `mask` is set for every player with rank ≥ 3, 3 finishes, 12 stars or 2 days.
2. Saves with `play = {}`, `week = 5`, `jobs` without `ids`, `mask = "nonsense"` all load.
3. Admin "+10 minutes" then `ClaimGift` 20 times in a second: coins rise by exactly 200. Then "+10 minutes" and "next day": the unclaimed 175 is paid, once.
4. "Next day" during a race: the visit is paid after the finish. Visits 7 and 14 pay 525.
5. Three week goals: bonus once. Five: still once.
6. `BuyFinish` with too few coins, an unknown id, a number, an owned finish: nothing changes, no error.
7. `GrantPurchase` twice with the same receipt, and the starter grant with two receipts: one grant each. With a number as before: still works.
8. `test_rewards.py` (runs the pure tables with `bin/luau.exe`): every rival and mask id exists, `weekOf` turns over on a Monday, `road()` has 49 steps, gift sums are 650, week 2,500.

**WP2**
1. Each ability on First Spill, Clay Chute and The Long Dark: no fall through the road, no stuck rig, run accepted by the server.
2. Hop and Float pressed inside a loop, pipe, barrel, wall ride, cannon flight, on a ramp, frozen, after the line, at the start: as in table 3.4. Refusals cost no Nerve.
3. A hop at 30 and at 120 studs/s rises between 20 and 32 studs above the point of takeoff on a flat piece.
4. Median of five runs with each mask is 0.3-3 s faster than with none, and no mask leads another by more than 1.5 s on all three courses. Otherwise change numbers in `Masks.lua` (ask WP1).
5. `UseMask` fired 100 times in a second from the console: one `MaskFx`.
6. Pressing B in a menu goes back and does not use the mask. On a 667 × 375 phone the MASK button overlaps neither the gadget dial nor SKID/GLIDE.
7. Group race, a level 1 starter rig against a maxed one, both on Autopilot: at most 6 s apart in 75. Alone, the starter rig is as slow as before.
8. Skids, tricks, pads, loops and cannons without a mask feel and measure as before (compare one `Autopilot` run before and after: time within 0.5 s).

**WP3**
1. All 8 masks × 3 finishes on a player and on a rival, with every hat: mouth visible, nothing poking through.
2. Blocky, tall and small avatars: the mask sits on the eyes. Changing it in the yard updates within 1 s for others.
3. 20 races on one event: rivals' mean finish time within 1% of before.
4. Frame time in a full grid within 0.5 ms of before on Light graphics.

**WP4**
1. Every row equals its attribute; COLLECT disappears after collecting; the dot goes with it.
2. All reachable with a gamepad only; tabs with L1/R1; B closes.
3. A new week and day arriving while the screen is open redraw it.
4. Rank 3 or the third finish reached, with or without a rank-up: one plate naming The Hare and the right key for the device in hand.

**WP5**
1. All ids 0: shop opens, no Robux item visible, no error, no call to Marketplace.
2. Test ids: price appears; a purchase in Studio's test mode grants once; leaving before the grant and rejoining grants it.
3. Product info failing (force it): "Not available right now", the rest of the shop works.
4. Coins in and out logged once per change in a published test place.

**WP6**
1. New player: only the RACE sign. After finish 1: four buttons. After finish 4: SHOP.
2. No dot with `GiftsReady = 0`; one with 1.
3. A race that brings a mask, world, gadget, job and medal shows two lines, mask first.
4. Walking into every yard portal and board still opens the right screen.

---

## 14. Risks

| Risk | What we do |
|---|---|
| **A mistake in `DataService` damages live saves** | WP1 merges first and alone; tests 1-2 on a copied save; no renames; old servers keep new fields |
| **Hop or Float breaks courses** (a coil's lower turn, a shortcut nobody planned) | `couldDrive` and checkpoint order still judge every run. Switch a mask off by removing it from `Masks.list`; `profileFrom` then falls back to none |
| `KartController` is large and delicate | One owner, one entry point, the Autopilot comparison |
| Two buttons are too much for new players | The mask arrives after the first finish, is worn automatically, is optional, and is explained once |
| Phone screen too full | High row only, checked at 667 × 375; the dial replaces a separate meter |
| Masks make boards unfair to old times | Accepted and announced; old times stay |
| Players call it pay-to-win | It is the most common complaint in the genre (research, section 4). Everything is earnable, masks and gadgets are never sold, group races cap the gap at 7%, no pop-ups. If reviews still say so, stop selling the Vault first |
| Pace estimate is wrong | Analytics from day one; gifts and week goals are the first numbers to change |
| Players leave the game running for gifts | Active minutes only, nothing after 40, small amounts |

---

## 15. Left out on purpose

- **Mask levels or upgrades.** Eight different tools stay fair; levels would make old accounts faster still.
- **Mask abilities that hit others.** That is what gadgets are for.
- **A cog magnet.** Cog collection is checked near the rig and would need changes in `ChallengeService`.
- **Paid season pass, limited-time items, trading, gifting, spin wheels, loot boxes.** Against the rules in section 1 or too big for now.
- **Subscriptions, video ads and price tests.** Far too few players for them to matter; decided with the coordinator.
- **Rewards for likes or favourites.** Not allowed, or unclear, and a game cannot see a like. Group-join and referral gifts: possible later.
- **A 10-tier monthly track.** The rank road and weekly goals do that job without anything expiring.
- **Converting all controls to the Input Action System, Server Authority, new audio API.** Useful, separate jobs.
- **More gear and new courses.** The hour-a-day player runs out around day 28; new courses are the right answer and a plan of their own.
- **Leaderboards per mask.** Too few players.

## 16. Decisions only the owner can make

1. Create the 4 coin products and 2 passes on Roblox and set their prices (suggestions in section 5). Until then the shop shows only finishes.
2. **Fill in or resubmit the Content Ratings Questionnaire** before sales go live, and whenever an answer changes: digital purchases, and
   rewards for coming back. The European rating may rise to 7 for the latter. The research also finds that a game without the full
   questionnaire is shown to ages 16+ only, which limits growth more than any reward system (its section 5).
3. VIP at × 1.5 coins (this plan) or × 2 (the current setting).
4. Accept the size of the head start in 6.1, and the lift for slower rigs in group races.
5. Badge ids are all still 0; creating badges is optional.

---

## 17. Where the research and this plan differ

| Research says | This plan | Why |
|---|---|---|
| Do not sell coins if coins buy performance | Sells coin packs | The owner wants it. Limits and honest numbers in 6.1; group races get a cap |
| Starter pack at 79 Robux, cosmetics only | Follows it: the 3,000 coins of an earlier draft are gone | A first purchase should be visible and give no advantage |
| One weekly quest | Five goals, any three give the bonus | Nobody is stuck with one they dislike. Three are met by normal play |
| Exclusive cosmetic on day 7 | Follows it, and adds a mask | Masks at day 2 and day 7 are the strongest reasons to return |
| 10-tier track, 4 weeks on, 1 off, double XP | Left out | It expires, which breaks rule 1, and needs new content every month |
| Gifts at 5, 10, 20, 40 minutes; day total | Follows it | |
| Calendar after the first race, pauses on missed days | Follows it | Existing toast for returning players kept |
| Login bonuses may teach "collect and leave" (no data given) | Kept, small | A visit pays less than one good race; most rewards come from racing |
| Fun in 5 minutes, unlock by race 3, day 2, about day 7 | Follows it | |
| Fetch prices live | Follows it | |
| Subscriptions, ads, price tests later | Follows it | |
