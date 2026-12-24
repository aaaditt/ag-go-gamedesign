# 17 — Tumbledown Works (current design)

This replaces the "recreate Angry Birds Go!" goal of docs 01–10. Those stay as genre
research; where they disagree with this page, this page wins. Nothing from that game
(characters, courses, names, art, audio) is used.

## The idea

Inventors race rigs built from whatever was in the shed. The joy is in the building:
a bathtub on tractor wheels with a kite on it should work, and drive like it looks.

## Loop

Race → coins and stars → parts, upgrades, gadgets, new worlds → a different rig → race.

- **Stars** (0–3 per event) open worlds (0 / 12 / 30 / 54) and gadgets (0 to 90).
- **Coins** buy and upgrade parts.
- **Rig rating** opens the harder events.
- **Showdowns** open after enough wins on a course; two wins earn that rival's paint.

## Rigs

Six slots, five parts each. Six stats: top speed, pull, steering, skid charge, air time,
toughness. Upgrades grow a part's strengths and never its weaknesses, so the choice
between parts still matters at max level. Stats act on the real driving model
(`KartController`): top speed also raises the downhill ceiling, toughness shortens stalls.

## Courses

Every course is one idea you can say in a line (`hook` in `Tracks`), made of wild shapes: coils,
funnels, pipes, flips, plunges, cannons and a shortcut. [docs/18](18-course-kit.md) is the kit.

- The map, the group vote and the course intro sell that idea. `CourseSketch` reads the
  badges and the drawing from the route itself, so a changed route needs no new menu work;
  only the hook is written by hand. Keep it true and under 62 letters.
- `CoursePreview` (client) shows them: about 80 thin frames, worked out once per course.

## Rules worth keeping

- **One driving line.** `TrackGen` publishes `Track.DrivingLine`, loops included.
  Bots, positions, progress, props and the autopilot all use it through `RaceLine`.
- **A new kart is a new start line.** `KartController` fires `reset` whenever a kart appears.
- **Seating is confirmed.** `Seat:Sit()` can be ignored; `KartService.seatRider` retries.
- **The server owns races.** `RaceState` records who launched, when, on which event and how
  far they got. Rewards, gadgets, respawns and gates check it, never the client's claim.
  Rig physics still run on the player's machine, so a modified client can fake a fast drive,
  but not skip checkpoints or beat a physically possible time.
- **Everyone races what they like.** `Courses` loads courses side by side on a 6,500-stud
  grid when someone picks them and removes them a minute after the last racer leaves.
  Players on the same course share the road, not the race.
- **A heat is one race**: a solo player, or a group. Bots, cogs, crates and gates belong to
  the heat. The server only keeps positions (`Bots`, `ChallengeService`) and sends them to
  that heat's racers; `HeatView` draws them. Racers in other heats appear as ghosts, and
  rigs never collide.
- **The sky is local.** `Atmosphere` sets light, fog and ground colours per player.
- Use `Course.of(player)` / `player.CourseId`; there is no `workspace.Track` any more. A
  hand-edited `Track` saved in the place still replaces the generated one for its course.
- **A Gate Run needs at least half the gates**, or it doesn't count.
- **The yard is the shop window.** `Showroom` parks everyone's rig there and puts the last
  Grand Race winner's on the turntable, so building a good-looking rig is worth it.
- **Daily jobs never punish.** Missing a day loses nothing; `Jobs` picks the same three for all.
- Bots warn 1.3 s before they hit a player, so there is time to raise a Glass Dome.

## How it is presented

- **One message at a time.** Everything a race wants to say goes through `Director`
  (danger, then countdown, place changes, tips, news). Don't draw your own banner.
- **`CameraHeld`** (LocalPlayer attribute): whoever flies the camera sets it, `CameraRig` rests,
  and it must always be cleared again. Used by the yard flight, course intros and the podium.
- **`Covered`** is "closing" then "shut" while the shutters hide a change of place; the sky and
  the course are swapped behind them. Ask for a trip with `Bus.fire("travel", ...)`.
- **`Mood`** on any rig model makes its driver act (the list is in `RigMotion`).
- **Rivals are moved in one call.** `HeatView` moves a rival's chassis only; `RigMotion` places
  every other piece with one `BulkMoveTo`. Pivoting each rig cost 9 ms a frame.
- **Decoration is packed in chunks** (`LodChunks`) that each player's `Lod` hides when far away.
  Things looked up by name in the yard must be listed in `NAMED` in `LobbyGen`.
- **Light graphics** (`Quality.fancy()` false, the phone default): no shadows, fewer spectators,
  simpler rigs. Check new effects in both.

## Coming back

- **Ranks** (`Ranks`) from XP, **medals** per event (`def.par`; the times are estimates), a
  **course of the week** that pays double (`WeeklyService`; its world still has to be open), and
  a **ghost** of your best run (`GhostService`).
- `Goals.topReward` shows what an event can pay: keep it in step with `DataService`.
- Rivals pace themselves around the leading player (`PACE` in `Bots`); stalling a rival that
  is winding up an attack cancels it.
- **Group races** are voted on at the gate and offer a rematch (`MultiplayerService`).

## Owner to do

Listen to the audio (`GameConfig.sounds`, `loops`, `music`): it was picked by description
and checked to load, but nobody has judged how it sounds. Badge and product ids, publishing.
