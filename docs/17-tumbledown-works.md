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

## Rules worth keeping

- **One driving line.** `TrackGen` publishes `Track.DrivingLine`, loops included.
  Bots, positions, progress, props and the autopilot all use it through `RaceLine`.
- **A new kart is a new start line.** `KartController` fires `reset` whenever a kart appears.
- **Seating is confirmed.** `Seat:Sit()` can be ignored; `KartService.seatRider` retries.
- **The server owns races.** `RaceState` records who launched, when, on which event and how
  far they got. Rewards, gadgets, respawns and gates check it, never the client's claim.
  Rig physics still run on the player's machine, so a modified client can fake a fast drive,
  but not skip checkpoints or beat a physically possible time.
- **One course, shared fairly.** Each launch lays out its event afresh. While someone is
  racing (up to 3 minutes), others can join the same event but not change the event or
  course; Cog Rush can't be joined. A group race waits for solo racers, then has the course
  to itself.
- Bots warn 1.3 s before they hit a player, so there is time to raise a Glass Dome.

## Owner to do

Music, engine and wind audio (`GameConfig.sounds`), badge and product ids, publishing.
