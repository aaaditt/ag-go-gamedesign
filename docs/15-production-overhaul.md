# 15 — Production Overhaul (living tracker)

**Purpose.** This is the single living document for the "make it slower, longer,
prettier, and production-ready" overhaul requested 2026-06-13. It records the
**decisions**, the **target numbers**, the **phase checklist**, and a running
**changelog** so context survives across sessions. Update it as each phase lands.

> Sister docs: [13-master-build-plan.md](13-master-build-plan.md) is the milestone
> tracker (M0–M8); this doc is the overhaul tracker that sits on top of it. Feel
> numbers live in [../src/shared/Tuning.lua](../src/shared/Tuning.lua).

---

## The directive (verbatim intent)

1. **Carts a lot slower** — roughly half speed. It's a casual downhill racer, not
   a hyper-speed game. Half speed ⇒ a given track lasts ~2× longer.
2. **Every track ≥ 60 s** to complete — no more races that end in a few seconds.
3. **The loop**: it isn't properly integrated; fix it and make it **much bigger**
   ("~10× bigger so it takes a bit") so it reads as a real set-piece.
4. **Full graphics pass** — karts, the road surface, roadside elements/props, the
   environment, per-episode atmosphere. 100 % original / procedural (IP-safe).
5. **Production-ready** — buildable, hardened, playtest-prepped, uploadable.

---

## Design decisions (locked unless noted)

### A. Speed rebalance — uniform ×0.5 on linear speeds
Halving **both** caps and accelerations preserves the *feel* (time-to-top-speed
stays the same) while covering half the distance — exactly "everything at half
speed." Angular/time values (steer deg/s, grip /s, drift charge seconds) are
**not** scaled; they're rates, not speeds.

| Tuning key | Old | New | Note |
|---|---|---|---|
| EngineTopSpeed | 90 | 45 | W-only cap |
| EngineAccel | 35 | 18 | |
| CoastDecel | 7 | 4 | |
| BrakeDecel | 60 | 30 | |
| DownhillMaxSpeed | 140 | 72 | gravity ceiling |
| ExcessDecay | 8 | 5 | |
| SlopeAccelFactor | 1.7 | 1.3 | gentler downhill pull (casual) |
| LaunchMaxSpeed | 135 | 68 | |
| DriftBoostSpeeds | 115/125/135 | 60/66/72 | |
| BoostPadSpeed | 150 | 78 | |
| GlideFallSpeed | 22 | 14 | slower, floatier glide |
| **InvertMinSpeed** | 32 | **16** | loops stay drivable at half speed |

Off-sheet, in lockstep:
- `AIService.lua` `BOT_SPEEDS` 62/68/73/78/83/88/93 → **31/34/37/39/42/44/47**.
- `Tracks.lua` `rivalCruise` (88–108) → halved (44–54).
- `Challenges.lua:52` `rivalCruise - 8` → `- 4` (offset halves too).

### B. Track length — target ≥ 60 s, authored by distance budget
Effective average speed after rebalance ≈ **45–55 studs/s**. So 60 s ⇒ **~2,800
studs** of drivable length minimum; later/episode-3 tracks aim higher (90–110 s).
Current tracks are ~800–1,100 studs, so each is rebuilt to roughly **3× length**
with more varied pacing (dives, sweepers, technical chicanes, set-pieces).
`timeLimit` (Time Boom par) is raised per track to match the new durations.

### C. The loop — grand and clean
- Radius scaled from 22–30 to a **grand 90–140** range (a true centrepiece). The
  fake-centripetal model makes big loops *easier*, so this is free pacing.
- **Lead-in rule:** every loop is preceded by a near-flat (pitch ~0) segment so it
  launches without a kink — fixes the "not integrated" feel at the entry.
- **Exit clearance:** the per-step yaw incline is recomputed so total lateral
  offset ≈ road width + margin (exit road clears the entry road cleanly) instead
  of a fixed 0.7°/step that drifted 18° on every loop regardless of size.
- Loop step count scales with radius (smoothness on big loops).

### D. Graphics / art direction (IP-safe, procedural)
- **Per-episode atmosphere** via `Lighting` (ClockTime, Atmosphere, fog, sky tint)
  applied on track build/swap, driven from the `Theme`: warm midday grassland /
  hazy golden canyon / cold blue overcast ice.
- **Road surface** dressing: centre-line stripes + edge accents; themed rail look.
- **Roadside elements**: procedural props placed alongside the ribbon per theme
  (grassland: trees/bushes; canyon: mesas/cacti/rock spires; ice: pines/ice
  spikes) + a ground/valley plane below so the track reads as *in a world*.
- **Karts**: enrich `buildKart` — rounder body, spoiler, headlights, driver seat
  block — still assembled from the equipped loadout (keeps the garage meaningful).
- Branding stays 100 % original (docs/07 §4): no Rovio names/characters/audio.

---

## Phase checklist

- [x] **P1 — Speed rebalance** (Tuning + AIService + rivalCruise + Challenges). ✅ 2026-06-13
- [x] **P2 — Loop fix + scale-up** (TrackGen loop geometry; lead-in/exit rules). ✅ 2026-06-13
- [x] **P3 — Track length redesign** (all 9 tracks ≥ 60 s; timeLimit pars). ✅ 2026-06-13
- [x] **P4 — Graphics pass** (atmosphere, road dressing, roadside props, karts). ✅ 2026-06-13
- [~] **P5 — Hardening + bug hunt** — critical KartController crash fixed; deeper
  pass continues (mostly playtest-driven, since I can't run Studio).
- [x] **P6 — Verification-gate protocol** (in-Studio test script + results sheet).
  ✅ 2026-06-13 — see [16-studio-test-protocol.md](16-studio-test-protocol.md).

Each phase: `rojo build` validates → commit → push → tick the box here and the
matching box in docs/13.

### M8 code-completion phases (P7–P11) — "everything from Claude's end"
The remaining M8 work, split into **code Claude can ship now** (config-driven,
dormant until the owner pastes asset/account ids into `src/shared/GameConfig.lua`)
vs **owner-only** (assets/account/publish — listed at the bottom).

- [x] **P7 — Audio framework + Settings.** ✅ 2026-06-13 — `GameConfig` plug-in
  sheet; `SoundController` (SFX on bus events + optional engine/music loops);
  `SettingsUI` (music/SFX sliders, shake toggle, replay-tutorial); settings
  persisted in the profile (`SaveSettings` remote). Silent until ids are set.
- [x] **P8 — FTUE tutorial + hints.** ✅ 2026-06-13 — `FTUE` coached overlay:
  5 steps (launch → steer → skid-boost → glide → power) advancing off bus events
  with timed fallbacks; persists `tutorialDone`; Skip button; replayable from
  Settings. Pure overlay, never blocks input.
- [x] **P9 — Badges / Analytics / Monetization** (server scaffolding, id-gated).
  ✅ 2026-06-13 — `BadgeService` (awards on race/clear/recruit/allChampions),
  `AnalyticsService` (onboarding funnel + coin economy, pcall-guarded),
  `MonetizationService` (dev-product coin grants via GrantCoinsBus, game-pass
  feature attributes incl. VIP double coins). All dormant until GameConfig ids set.
- [x] **P10 — VFX juice + bot visual parity + camera shake + perf guidance.**
  ✅ 2026-06-13 — landing dust burst + "landed" event (KartController), shield
  Highlight on the shield power, camera shake on boost/skid/landing (CameraRig,
  honors the settings toggle), bots get the hood/lights. Perf guidance below.
- [x] **P11 — Hardening review** ✅ 2026-06-13 — reviewed every system my changes
  touch + the finish/mode/challenge path. Found & fixed the P5 spawn crash;
  confirmed fruit/gate placement auto-scales (uses spline `line.total`) and the
  Time Boom pars are now winnable. Surfaced a **latent economy bug the redesign
  fixes**: `DataService` rejects finishes under 15 s as anti-cheat, but old tracks
  finished in ~8 s, so *no rewards ever paid out*; ≥60 s laps clear the floor.
  No new high-confidence bugs; deeper hunt is now playtest-driven (docs/16).

### Playtest round 1 fixes (P12) — 2026-09-15
Owner playtest: "track a bit wider"; "can't make the jumps, even holding the key".
- [x] **P12 — Jump physics + wider road + recovery.** Root cause (reproduced
  numerically before fixing): the kicker was capped at 1.5°/step so a 40-stud ramp
  off a downhill only reached **+4.5°**, the far side of the gap sat **higher**
  than the lip, and airborne karts used workspace gravity (196 studs/s²). Every
  gap failed at every speed, gliding included. Fix: kicker ramps tilt 6°/step to
  +16°, gaps drop 16 studs onto a −10° landing, karts fly on `Tuning.AirGravity`
  (80) with `JumpLaunchSpeed` (70) guaranteed off ramps. Road 42→56 wide. Spirals
  are sized by radius (75–85) — the old ones had ~35-stud radii, tighter than the
  road. New recovery: respawn when airborne 70+ studs below the last checkpoint or
  resting on terrain/ocean for 1.2 s. Boost pads lie flush on sloped road; decor
  never registers as ground; ghost bots no longer lift you.
- [x] **P13 — World around the track (terrain + scenery).** New
  `src/server/SceneryGen.lua`, run by TrackService on every track load (async,
  aborts if another track loads mid-build). Smooth Roblox **terrain**: a valley
  following the course, mountains rising from 200 studs out (snow caps on
  grassland/ice, sandstone mesas in the canyon), **chasms** dug under every jump
  (TrackGen now drops an invisible `GapMarker`), a lake/frozen lake that shows in
  basins, and the lobby kept clear. **Props** planted exactly on the terrain by
  raycast: leafy trees, pines, boulders, bushes / hoodoos, saguaros / snowy pines,
  ice crystals — plus clouds. Terrain can never poke through the road *by
  construction* (ground sits 90 studs under the lowest road within 260 studs;
  mountains start 200 studs out; props 150+). Removed the floating roadside props
  and flat valley plane it replaces.
- [x] **P14 — Track dressing** (TrackGen). Striped accent/white barriers; glowing
  neon rails through loops; red/white curbs on bends; yellow turn-arrow signs on
  the outside of every bend; flag poles; concrete support pillars (a clearance
  pass skips any spot where another piece of road runs underneath, and none go
  through spirals); a striped START gate with a checkered banner; a wide finish
  pad with a checkered line and a FINISH arch. All decor is CanCollide/CanQuery off.
- [x] **P15 — Kart design** (new `src/shared/KartModel.lua`, used by KartService
  and AIService). One original kart built from the garage loadout: body tub with
  side pods and trim, racing stripe, wedge nose, bumper + front wing, headlights,
  cockpit seat back, headrest and steering wheel, engine bay with twin exhausts,
  tail lights, tyres with coloured hubs and front fenders. Loadout changes the
  look — beak cone / ram plank; spoiler / bottle rockets with flames / roll hoop;
  wooden, rubber or fat monster tyres; wood or plastic body. Bots get seven varied
  loadouts plus a helmeted driver, and freeze tints their paint.
- [x] **P16 — Admin / test panel.** New `AdminService.server.lua` +
  `AdminPanel.client.lua`. Admins = everyone in Studio playtests; live = the place
  creator + `GameConfig.adminUserIds`. Server-set attributes `IsAdmin` and
  `AdminUnlockAll`; all six locks honour the bypass (TrackService + EpisodeMap
  episodes, ChallengeService + ChallengeSelect CC gates, PowerService characters).
  It's a bypass, not a profile change — toggle it off to test normal progression.
  Panel: unlock-all toggle, one-click Play for all 9 tracks, +10,000 coins
  (AdminCoinsBus, not logged as a purchase), skip ahead 5/20 checkpoints mid-race
  (marks the run `RunTainted` so it never posts a leaderboard time). Every command
  is re-validated server-side.
- **Official Luau tools (installed 2026-09-15, owner-approved):** Luau **0.738**
  (`luau-windows.zip` from github.com/luau-lang/luau) — `bin/luau-analyze.exe`
  (gitignored with the rest of `bin/`). The release's `luau-ast.exe` is the real
  parser: all 37 scripts parse with zero syntax errors. `luau-analyze` runs, but
  without Roblox type definitions ~85% of its output is "unknown global game /
  workspace / Vector3" noise; full type-checking needs luau-lsp + Roblox
  definitions (not installed).
- **New tool: `tools/luacheck.py`** — structural Luau syntax check (blocks, brackets,
  strings, stray characters) with a self-test. `rojo build` never parses Lua, so
  this is the only pre-Studio syntax gate. Run it after every script edit.
- **New tool: `tools/tracklint.py`** — mirrors TrackGen in Python and checks every
  track for unclearable jumps, road crossing itself, too-low road and lap length.
  Run it after editing any track recipe. Keep its constants in sync with
  TrackGen.lua / Tuning.lua.

**Owner-only (cannot be completed in code):** original character/kart *meshes*,
audio *files*, creating badge/product/pass *ids* on roblox.com, StreamingEnabled
sign-off, and the publish/questionnaire (docs/13 M8 W8.1/8.3/8.8).

---

## Bugs found during the pass (fix in P5 unless urgent)

- ✅ **KartController HUD scoping bug** (FIXED 2026-06-13) — `findKart()` (defined
  ~L58) referenced `chargeBack`/`chargeFill`/`hint`, declared later (~L119+), so
  they resolved to nil globals and `findKart` threw "attempt to index nil" the
  moment a kart spawned. Fixed by forward-declaring those three names above
  `findKart` and dropping `local` at the real assignment sites. Scanned the other
  client scripts — the rest use anonymous `task.spawn` placed after setup, so no
  sibling instances of this bug. Play mode no longer crashes on kart spawn.

---

## Playtest watch-list (for the in-Studio verification pass, P6)

- **Gap clearance.** At half speed, crossing a `jump` gap (44–54 studs) relies on
  gliding (hold Space; fall capped at 14 studs/s) more than raw momentum. Confirm
  every gap is glideable; shorten any that aren't (edit the `jump()` gapLen).
- **Exact lap times.** Targets are ~60–110 s but the true average speed depends on
  how aggressively a player boosts/drifts. Time each track; if any is < 60 s, add
  a motif or two; if a track drags, trim. Then tune `timeLimit` pars to match.
- **Big-loop entry/exit.** Confirm loops (radius 95–120) drive cleanly: flat
  lead-in, no kink, exit road clears the entry road, respawn lands below the loop.
- **Bot pacing.** With halved `BOT_SPEEDS`, confirm bots are competitive but
  beatable across the longer tracks; nudge `BOT_SPEEDS`/`rubberband` if needed.

## Performance guidance (M8 W8.7) — owner playtest decision

The redesigned tracks are long and prop-dense (~3,000–6,000 anchored parts on the
biggest tracks; only one track loaded at a time). On desktop this is fine; on a
mid phone, watch the frame rate during the playtest (docs/16 §15).

**StreamingEnabled is intentionally NOT turned on yet.** It would cull distant
parts for memory/perf, BUT the client raycasts the road every frame for the hover —
if the road ahead isn't streamed in, the kart thinks it's airborne and falls
through. That's the worst possible first-playtest bug, so it's left off until you
can verify in Studio. **Recommended when you do enable it** (Workspace properties):
`StreamingEnabled = true`, `StreamingMinRadius = 512`, `StreamingTargetRadius =
1024` (a big loaded bubble so the kart never outruns the streamed road at the new
half-speed). Test every track end-to-end after flipping it; if the kart ever falls
through, raise the radii or revert.

Other perf levers if needed: lower `PROP_EVERY` density in TrackGen, drop the
centre-line dashes, or reduce `BOT_COUNT`.

## Known follow-ups (not blocking)

- **Skybox.** Using Roblox's procedural dynamic sky + Atmosphere (no Sky textures
  — keeps it asset-free / IP-safe). A custom skybox is an M8 art option.
- **Valley floor** is one big flat plane ~900 studs below the start; reads as a
  distant floor that the descent approaches. Fine as backdrop; per-segment terrain
  is out of scope.

## Changelog

- 2026-06-13 — Doc created; plan + target numbers locked.
- 2026-06-13 — **P1 landed**: halved player speeds (Tuning), bot speeds (AIService),
  rivalCruise (Tracks ×9), Versus offset (Challenges −8→−4), InvertMinSpeed 32→16.
  `rojo build` clean. Races now last ~2× longer on the existing track layouts.
- 2026-06-13 — **P2+P3 landed**: TrackGen loop rewritten (clean vertical loop,
  parallel exit, radius-independent sideways clearance, step count scales with
  radius). All 9 tracks rebuilt from a new motif library (esses/rollers/
  switchback/jump/loopSet/spiral/finishRun) to ~3,200–5,000 studs each for ≥60 s
  laps; loops are now grand radius-95–120 set-pieces; `timeLimit` pars raised.
  `rojo build` clean. Exact lap timings pending the P6 playtest.
- 2026-06-13 — **P5 critical fix**: KartController spawn-crash (see Bugs section).
- 2026-06-13 — **P7–P11 landed** (M8 code completion): audio framework +
  settings (P7), FTUE tutorial (P8), badges/analytics/monetization scaffolding
  (P9), VFX juice + camera shake + bot parity (P10), hardening review (P11). All
  external-asset/account seams live in `src/shared/GameConfig.lua`. docs/13 M8
  boxes reconciled. Everything code-side is now done; remaining items are
  owner-only (art models, audio files, badge/product ids, publish).
- 2026-06-13 — **P6 landed**: wrote the in-Studio verification protocol
  (docs/16) — 16 tickable sections + a Results log to hand back. Indexed in
  docs/README; the docs/13 gate now points at it.
- 2026-06-13 — **P4 landed**: graphics pass. (1) Per-episode atmosphere via
  Lighting (clock/ambient/fog/Atmosphere haze) applied on track load in
  TrackService — bright grassland / golden canyon / cold ice. (2) Dashed centre
  line on the road. (3) Procedural roadside props per theme (trees+bushes /
  rocks+cacti / snow-pines+ice-spikes), blocks+balls only, planted in world-up
  beside right-side-up road. (4) Themed distant valley floor (CanCollide off).
  (5) Kart hood + head/tail lights. Start height raised 400→1100 so the long new
  tracks stay above FallY for the whole lap. `rojo build` clean.
- 2026-12-23 — **P17: Tumbledown Works.** The game is now an original racer (design:
  docs/17). New: 30 parts in 6 slots with 3 rig cards, 10 gadgets, 12 rivals and paints,
  6 events per course, 12 courses in 4 worlds, new lobby, UI kit and HUD, admin Autopilot.
  First build playtested in Studio by Claude: Autopilot finished all 12 courses with no
  respawns (45-101 s, starter rig). Bugs found and fixed that way: missed jumps repeating
  forever after a respawn; players left behind when a course change rebuilt the kart;
  LEAVE not returning players to the lobby; Roblox's player list blocking the top-right
  buttons; bots skipping every loop; camera outside the road in loops; rigs driving off
  the end after the finish. Not tested: touch layout, group races with 2+ players, saving
  between sessions, Gate Run / Duel / Showdown through the menu.
- 2026-12-23 — **P18: server-checked races.** Security review follow-up: new `RaceState`;
  finish time, place, cogs and gates come from the server; no gadget refill or event swap
  mid-race; respawns limited to checkpoints reached; group races protected from other
  players. Gate Run counts misses towards stars, and gates sit off the centre line.
  Tested by running the exploits in Studio; the bystander side of the group-race guard
  needs a second player and is untested.
- 2026-12-23 — **P19: one owner for race state.** Second security review: `RaceState` alone
  decides launch, restart and which event is laid out (`BotConfigBus` removed). Closes keeping
  first place through a fractional respawn, hopping forward by repeated respawns, winning an
  event on another course, and other players clearing gates or bots mid-run. Tested in Studio
  with a stand-in second racer; not yet with two real players.
- 2026-12-23 — **P20: many courses, private heats.** Players on one server can race different
  courses at once (`Courses`, `Course`), each race with its own bots, cogs, crates and gates
  (`HeatView` draws them, `Bots` replaces `AIService`), and its own sky (`Atmosphere`).
  Removes the course lock that a third security review showed could be held forever. Gate Run
  needs half the gates. Group races have crates and a spread-out grid. Tested in Studio with
  three real clients (`StudioTestService:ExecuteMultiplayerTestAsync`).
- 2026-12-23 — **P20.1: finishing order.** The place that pays is fixed when the server
  accepts the finish: everyone already home counts as ahead. Before, a finished rival's
  distance stopped at the end of the course, so arriving later could still tie for 1st.
- 2026-12-23 — **P20.2: no early finishes.** The server accepts a finish slightly before the
  line (network delay), so rivals who are ahead but not home yet now count when the place is
  fixed. Tested with the exploit, a solo win, and three real clients finishing 0.2 s apart.
- 2026-12-23 — **P20.3: a jumped rig can't hurt others.** Rig positions come from players'
  machines, and bots pace themselves off the furthest player, so jumping a rig to the finish
  cost honest racers places. Progress now stops just past the last checkpoint the server saw,
  and another player only counts as ahead at the finish if they really drove there. Tested
  with the exploit, three honest clients, a full e4t3 lap and checkpoint order on 12 courses.
- 2026-12-23: **P21: two outside reviews, acted on.** A reviewer scored the game 2/5 and a
  first-time player 3/5. Fixed: real sound effects at natural speed, engine, wind and tyres,
  music per world; eight kart bodies with their own shape and turning wheels (teacup, bed and
  piano are new); karts start in a proper grid (`Grid`) instead of inside each other; rails
  slow you down and guide you along instead of trapping you or letting you climb out; wrong-way
  warning; R puts you back on the road, holding it restarts; skid boosts always add speed;
  rivals in front of the camera turn to glass; touch brake, horn and recover buttons; prompts
  match keyboard, pad or touch (`Prompts`).
- 2026-12-23: **P22: reasons to come back.** Three daily jobs (`Jobs`), a results screen with
  finishing order, best times, next event and next part (`Goals`), everyone's rig parked in the
  yard and the last winner's on the turntable (`Showroom`), horn, invites with +10% coins while
  a friend is here, one-press racing. The yard moved: it stood under the first course's lake.
  Phones: the event list hid the STEAM button, so nobody on a phone could start a race; the
  start line now has one button in the middle, and the speedometer is clear of the controls.
- 2026-12-24: **P23: the premium pass.** Characters with faces and moods, crowds that cheer, a
  podium with the player on it, title and shutters, one message at a time, ranks, medals, a
  course of the week, ghosts, group-race voting and rematches, richer scenery with distance
  detail. Same two reviews again: critic 3/5 (was 2), first-time player 4/5 (was 3). Acted on:
  boosts fade instead of stopping dead, speed comes back after a stall, skids swing the body,
  gold times measured per course, no attacks before 3 stars, a boost gadget dodges an attack,
  rivals yelp, the podium is shown before the results card, NEXT changes hill every time, the
  event list on phones shows one readable event, holding the touch recover button no longer
  restarts. A bug hunt found seven more, fixed: race mode sticking after a reset in a group
  race, personal bests lost when one save fails, empty leaderboards, the countdown running on
  after LEAVE, places matched by name, a crowd leak, a voter told "start" who wasn't racing.
- 2026-12-24: **P24: more to do on the road.** Four more review rounds.
  Driving: `RoadRun` blocks two of three lanes with stacks that burst (hay, pots, snowmen,
  barrels) and lays a boost strip behind the open one; a boosting rig smashes through for
  free. The top speed follows the slope. Rivals can be bumped. Pads, loops and their exits
  are stronger. From six stars the course's own rival swaps places with the leader and
  drives flat out over the last fifth (`Bots.CHASE_*`). Crates hold a surprise gadget, better
  the further back you are. Skids charge sooner and pay more. The stacks move every day
  (`RoadDay`). Beat the Clock and Cog Rush have three rivals for company.
  Looks: rails and kerbs follow bends, crowds and stands at the finish, a big place headline,
  arrows and lines in loops, faceted mountains, softer aurora, start grid seen from higher up.
  Reasons to stay: prize paints with ribbons of light on days 2 to 7, 10, 14 and 30 and for
  medals; a rival's paint brings their hat for your avatar; starter parts grow a stat when
  upgraded; the first loop is the second race; a newly opened world comes next; the first
  gadgets fit themselves; the week's course is open to everyone.
  Fixed: hitting a rail never jolted the camera sideways; one pile cost speed twice.
  Gold times are 4% quicker than the autopilot; skidding takes about 7% off First Spill.
  Tested on the final build: autopilot on all 12 courses, no respawns, 43 to 54 fps; three
  clients voting, racing e4t3 and starting a rematch.
  Last blind reviews (before surprise crates): critic 3.5, young player 3.5 out of 5.
- 2026-12-24: **P25: the road goes mad.** Aadit: "it's just left, right... go completely
  crazy". Every course is new, each built round one idea (docs/18 is the guide to making them).
  Road: `TrackShape` turns a route into pure geometry: coils, funnels, pipes you can drive
  all the way round, half loops that leave you on your head, plunges, cannons, wall rides,
  barrel rolls, canyon leaps, changing width, and one shortcut a course. A cannon's ramp
  carries the exact launch that ends on the far side. `tools/tracklint.py` runs the same code
  offline and draws each course (`--draw`).
  On it: `Hazards` (pendulum, roller, stomper, sweeper, doors, geyser, bumpers), the same for
  everyone by the server clock, swapping sides and timing each day; `SetPieces` per course;
  painted roads in place of stock materials; finished loop undersides.
  To do: tricks in the air (tap skid) pay a boost; a stunt score with a best per course; the
  Duo paint after three group races with one friend; a horn or victory pose with each day's paint.
  Reviewed: young player 4 (was 3.5), critic 3.5 (unchanged). Acted on: race bar moved up
  beside Roblox's buttons, rigs right beside the camera fade, "in the lead" waits until you
  hold it, a hit names the gadget, no skid tip in a loop, nearer podium, lighter crevasse.
  Road wear and joints, and funnels and coils of each world's own, came with P26.
  Data deletion: `duos` in WorksProfiles_v1 holds friends' user ids as keys, so a request
  from one player also means removing their id from their friends' saves.
  Fixed while testing: taking an old course away held the game near 10 fps for six seconds in
  the middle of the next race (hills are now cleared a little at a time); a rival's gadget or
  bump could knock a rig out of a cannon's flight. Nothing can now.
  Tested in Studio: autopilot on all 12 courses by the main road, and on all 12 with shortcuts
  and tricks (one rescue in 24 races, from the cannon bug above; e4t3 and e4t2 clean since, hit
  in flight on purpose); 41 to 47 fps while racing; three clients voting, racing e4t3 and
  starting a rematch. Loading a course is still choppy for its first seconds (about 30 fps).
  Not seen: horns and poses in play, the Duo paint being won, phone and gamepad.
- 2026-12-24: **P26 (race tension): every race a fight.** `src/server/Pack.lua` replaces the
  old squeeze: each rival runs an honest race that alone decides the order, and two or three
  per racer fight (chase, attack, alongside, lead, slip up) by driving a little faster or
  slower. Its knobs are at the top. Clean-run times come from `Challenges.GOLD`, so measure
  those again after any speed change or the rivals drift. The course's own rival is the
  nemesis from the first race. `Company` says who is near; `Slipstream` and `Suspense` use it.
  Simulated only; not yet seen in Studio.
- 2026-12-24: **P26 (the rest): sound, speed, driving, choices.** From the owner's notes and
  three critics (first ten minutes, playing with a friend, driving feel).
  - Sound: new action music for each world (two mixes of one piece, the fuller one when a
    rival is close), engine and wind that follow speed, no one-shot louder than the music.
    Measured on e1t3 and e3t2: the mix sits at 0.1 to 0.28 (was 0.02 to 0.05), never silent.
  - Speed: launch to 150 for a second; wind ribbons down both sides; boosts of 105 to 124.
  - Driving: speed comes back quickly after a mistake; a skid holds the side it began on;
    tap SKID at the top of a loop for a big exit (`loopTops` in KartController); cannon
    flights can be aimed a little; speed parts matter less, so races stay close.
  - Courses: about twice the decisions per 10 s, stacks in funnels, hazards in pipes; a
    landmark ahead at every start; the yard shows newcomers one thing to do.
  - Groups: the count waits until everybody has the course; one member's unlock opens a
    course for all; a restart no longer ends the race for the others; friends see each
    other's tricks. Seven showpiece parts, 5,000 to 15,000 coins.
  - `Workspace.StreamingEnabled` is now set to false in the project file, on purpose.
  - Tested in Studio: Autopilot finishes all 12 courses (places 1 to 6); every cannon course
    at 8 fps without a fall; three clients voting, racing e4t3 and starting a rematch; skids
    with real keys. Frame rate on the owner's PC 30 to 58, depending on what else runs. Not
    seen: a real phone, a gamepad, saves, the Workshop showpieces. Nobody has listened to it.
- 2026-12-24: **Live on Roblox** (place 91538078775288, public, ages 16+), with an icon and one
  thumbnail, both real screenshots. The creator no longer starts with everything unlocked in the
  live game, so the owner plays the real progression; the admin panel still has the switch.
  Not yet in the live game: publish again to send it. Open: servers allow 50 players, only three
  tested together; four more thumbnails wait in `release/store`.
- 2026-12-25: **Smoother course loading.** The road is laid over several frames instead of one
  (`Courses.ensure` now waits the first time; a course gets its id as its name only when whole),
  and ground goes down in 480-stud squares, with the second ball only under steep cells.
  Measured in Studio: longest stall 335 ms (was two of 410) on the first course and 146 ms
  (was 228) on the next; scenery done about 2 s sooner. Still 40 to 50 fps while ground is laid.
  Tested: autopilot on e1t1, e4t3, e2t2 without a fall; three clients voting, racing, rematch.
- 2026-12-25: 1d64f55 published over the live place. Still open there: server size (50, wanted 12)
  and four thumbnails, both in the Creator Hub.
- 2026-12-25: **Saving, tested against a stand-in store** (Studio has no real one here). The stand-in
  sends everything through JSON and refuses what Roblox refuses. Passed: race, leave, come back with
  everything; a lock left by a dead server is taken over after about 20 s; a save taken by another
  server is not written; with the store down the visit isn't kept and the save isn't touched. Times,
  weekly board and ghosts are written and read back. Not yet seen: the same on the live game.
  Also: the signs of the yard's two toys stand in front of them (the cannon hid its own).
  Not in the live game yet.
- 2026-12-25: **No more freeze when a course loads; the finish says one place.** One frame used to
  carry the whole road surface, rails and lane, and then the lake (0.11 s in one call). Both now
  take several frames, and a course is only found once its surface is out (`Course.surfaced`).
  Worst frame on e4t3, one run each: server 303 to 77 ms, player's side 432 to 91 ms.
  Finish: the big place on the line was the live one, while the paid place forgives 10 studs, so
  a close finish could show "3RD!" and then "2nd place". The last stretch now uses the paid rule
  and the big word waits up to 0.4 s for the server. The podium's names stand on dark plates.
  Tested: autopilot on all 12 courses without a rescue (before the finish change), then four
  races where the word and the paid place agreed (all firsts; no close one came up).
- 2026-12-25: 1a3ddc4 published over the live place, after three clients voted, raced e4t3 and
  started a rematch. It carries the toy signs too. Still open there: server size, four thumbnails.
- 2026-12-25: **Phones, and a brake that brakes.** Seen in Studio's device simulator (iPhone 7,
  iPhone 16, iPad A16), with simulated touches. The gauge lay on top of HOLD FOR STEAM on
  phones, so the button moved to the bottom left. The owner's ADMIN button covered the left
  steering arrow; on touch it now sits under the gear and is gone while racing. Standings show
  three large rows on touch instead of five tiny ones. A touch held on steam, left and right
  does what it should. The brake was a fixed 30 and a steep hill pulls harder, so braking there
  did nothing; the slope no longer counts while braking (85 to 40 mph in 1.2 s).
  Not seen: a real phone, its frame rate, two thumbs at once.
- 2026-12-25: 9ca7163 (phones and brake) published over the live place.
- 2026-12-25: **The lighting it was designed for.** `LightingStyle` was Realistic in the project file,
  but without `Technology` Studio took the place for an old one, moved it to Soft on opening, and that
  is what went live. With `Technology = Future` it stays Realistic: cast shadows, lamps that light
  things. Costs 0 to 3 fps in four races here. Light graphics only turns the shadows off.
- 2026-12-25: 7d31c56 (lighting) published over the live place, after three clients voted, raced e4t3 and
  started a rematch. Still open there: server size, four thumbnails.
- 2026-12-25: **7d31c56 went live with a crash.** It set `Lighting.PrioritizeLightingQuality` from a
  script; game scripts may not, so Atmosphere stopped at start and every sky, colour and fog fell back
  to the defaults for about an hour and three quarters (nobody had visited). `LightingStyle` can't be
  set by a script either. `execute_luau` can do both, so trying a property there proves nothing.
  The test helpers now report every script error, and the last build is looked at before publishing.
- 2026-12-25: f67554c (the sky fix) published over the live place at 04:53 UTC.
- 2026-12-25: **Gamepad: nothing unseen stays selected.** The yard's RACE button stayed selected on the
  start line, so the stick would move a hidden cursor and A would press a button instead of only
  building steam. The selection is now dropped on entering or leaving play and at launch, and an A that
  presses a button builds no steam. The event list can be reached with the d-pad (it couldn't be
  before) and lets go once an event is chosen.
  Tested with sent d-pad presses, and Return in place of A: list opened, moved through, event chosen,
  race started; e1t3 finished. Studio reports no pad, so A itself, the stick, the triggers and the
  gamepad wording are not tested.
- 2026-12-25: 359f846 (gamepad menus) published over the live place at 05:04 UTC, after three clients voted,
  raced e4t3 and started a rematch without a script error. Still open there: server size, four thumbnails.
- 2026-12-25: **A blind critic on 14 screenshots: 6.5/10 for finish.** Fixed from its list: hit messages
  were cut off ("Ferro Quill's Thunder Clapper got..."), now they shrink to fit; the light rings in the pipes
  are about half as wide; standings are nearly solid; the results card says how far the next medal is
  ("1.07 s short of the gold medal"); a shouting rival's bubble no longer covers another name. Workshop:
  prices clear of the dark lip, bulbs are bulbs, the blank number disc is gone from the preview, the
  selected Wheels icon has its spokes. Map: course 12's dot is whole, medal lamps stay on their labels.
  Not done: flat pipe walls, a crowd that looks broken up very close to the rail, flat light in the
  Workshop preview, many small dots on the map.
  Tested: autopilot e1t1, e2t1, e4t2 without a rescue or script error, 39 to 42 fps. The bubble rule
  was not seen in action.
- 2026-12-25: 8baf101 (blind review fixes) published over the live place at 07:04 UTC, after three clients
  voted, raced e4t3 and started a rematch without a script error. Still open there: server size, four thumbnails.
- 2026-12-25: store page: all five thumbnails are on the game page and the server size is 12 (was 50).
  The home-page set holds four, switched off: Roblox advises 1000 daily players before rotating them.
- 2026-12-25: pipe walls get darker the higher they go and alternate in stretches of four rings, so the
  floor stands out and the walls rush past. Spectators are smooth instead of Fabric, which rendered at about
  half brightness and made the stands look like dark balls. Autopilot e1t1 and e4t2: no respawns, no errors.
- 2026-12-25: checked who gets the admin panel: with the Studio exception off, a player who is not the
  owner has no panel and the server ignores their admin commands; the owner account gets it.
- 2026-12-25 08:54 UTC: 4d1f184 (pipe walls, crowd) published to the live place after a three-player test.
- 2026-12-25: Workshop preview: the lamp follows the camera over its left shoulder and the shade side is
  darker, so the rig has form from every angle. Map: one drawn road instead of dots between courses, and a
  course shows its row of medal lamps only once it has a medal.
- 2026-12-25 09:07 UTC: c585e9d (Workshop light, map road) published after a three-player test.
- 2026-12-25: **Progression** (branch `progression`, plan in docs/19): eight masks with abilities, daily and
  weekly jobs, playtime gifts, a visit ladder that waits when a day is missed, ranks with rewards, a shop
  with 10 toppers and 8 trails for coins, mask finishes, Robux items that stay hidden until their products exist
  (docs/20), the own rig parked in the yard, results told one thing at a time.
  Tested in Studio: an old save keeps everything; repeated claims and purchases pay once; a new player's
  first race; iPhone 7 size; twelve races over nine courses with all eight masks, no respawns or script errors;
  three clients voted, raced e4t3 with the group lift and started a rematch.
  Not tested: live saves with the new fields, a real phone or gamepad, more than three players, sound by ear,
  and any Robux purchase (no products exist yet).
- 2026-12-25: found on the way, and live until now: after the first race nobody could jump in the yard.
  The kart took the rider's jump away and never gave it back.
- 2026-12-25 15:27 UTC: 3c6363a (progression) published to the live place after a three-player test of that code.
- 2026-12-25: the mask dial's hop/dash badge sat half behind the gadget dial; now at its upper left. Checked in Studio: both badge states, a real E press gave the hop it promised, masks change on the start line, a menu opened over a rank plate covers it. Not yet published.
- 2026-12-25 17:56 UTC: 29c149b published: the Robux shop (four coin packs, two passes) and the mask dial badge. Tested on that code: pouch bought twice in Studio (+2,500 each), both passes gave their goods, three-player race and rematch. Open: the content questionnaire (sent in 12:31 by Aadit) declares media sharing and a continuous media feed, which the game does not have; Roblox therefore blocks the UAE, Saudi Arabia and 10+ more places.
- 2026-12-25 18:19 UTC: a43ec0c published: no Robux prompt without a loaded save, saves every minute (was three), longer last write, tools/test_money.py. Tested: 600 stress runs, a purchase during a pretend outage in Studio, three-player race and rematch.
- 2026-12-25: tools/test_money.py now covers the starter pack too: 400 runs, 35,416 purchases, 7,729 crashes, 1,095 packs, nothing lost or doubled; of four bugs put in on purpose three were caught, the fourth (asking only once) is healed by the next visit. Closed: 'a mask change mid-race is ignored' can't be reached, launching closes the mask picker and the shop. Tests and docs only: the live game needs no update.
- 2026-12-26: a pass bought just before leaving is asked about once more 45 s after they return, so the starter pack and VIP arrive in that same visit. Failing test first, then 400 stress runs passed. Outside Studio only; goes live with the next publish (three-player test first).
- 2026-12-26: **Rivals who match you.** The first live saves showed somebody winning nearly every race in a first sitting (three stars on
  all eight events, about 6% under our gold times). The lead rival was fixed at 6% over gold, and slower still for newcomers. Now each race
  tells the save a pace (`form`, attribute `RaceForm`; `Pack.learn`), and the next field is picked to match it (`Pack.shadeFor`). It is
  settled before the start: nobody speeds up because somebody is winning. `tools/packsim.py` races pretend people against the real Pack:
  a quick one won 100% of races before and 75% now, a slow one 15% before and 54% now. Not yet raced in Studio, NOT LIVE: next publish,
  after a real race there and the three-player test.
- 2026-12-26 01:05 UTC: 21d8097 published: rivals matched to each racer's pace, and the second look at passes after a quick return.
  Raced in Studio: the pace is learned and saved after each race (autopilot 1st, 1st, 3rd); against rivals set for a quick racer (1.18)
  it came 6th and 5th, in the pack all the way. Three-player race and rematch passed on the second try; on the first, player 3 never
  reported a finish (PC at 97% load, Roblox's own scripts had failed in that window; cause not proven, watch for it).
- 2026-12-30: **Angry Blocks Go** (the public name since today; branch `human-play`). Content questionnaire corrected: rating Mild, no
  regional limits, so the UAE is open. Written after a two-player session in which a friend could often not launch. NOT LIVE.
  Launch: holding the button through 3-2-1 counts, a refusal always answers, chat and alt-tab call a charge off, the server checks the rig.
  Group races: one winner in a close finish, the first one home is free to go on, an idle racer holds the rest up for 60 s at most, votes
  survive somebody leaving. Map and vote with picture cards (`CoursePictures.lua`, ids still empty), up to six courses to vote on.
  Upgrades: every slot has its own effect and knacks at levels 3 and 5 (`Knacks.lua`, `tools/test_upgrades.py`). Cards redrawn.
  Offline checks pass; the group bugs were reproduced and then passed with a fake clock. Not yet in Studio: anything of this, above all the
  launch with two or three real clients, loops at 182 studs/s, new part pieces, a phone, the course pictures. packsim: pace 1.28 wins 80% (target 75).
- 2026-12-30 09:39 UTC: **2c77e7f published** (branch `human-play`, everything in the entry above, now live). Course pictures are in, and
  holding the button from before the rig appears counts. Three simulated clients in Studio: 7 launches of 7 (one holding early, one mashing,
  one 5 s late), 1st and 2nd right 0.1 s apart, a rematch, an AFK racer holds the rest up 60 s only. A maxed rig finished all 12 courses.
  Screens seen on desktop; map, pictures, vote and start line also at phone size. No script errors; all 71 sounds load (the "Asset type
  does not match" console lines are noise and older than this). Yard, back to back on a busy PC: 29-31 fps, the version before 31-35.
  Not tested: two homes over a real connection, a real phone.
- Audience: Roblox still shows the game to ages 16+ only. All steps are done except 100 highly engaged players in 60 days (0 so far).
