# Tumbledown Works

A Roblox downhill racer about an inventors' league that races homemade rigs. You bolt
a rig together from parts, let off the steam launcher, and fall down a mountain faster
than the other inventors would like. Built with [Rojo](https://rojo.space)
(binary in `bin/`, not committed).

Everything in it is original: name, characters, courses, look. The game design is in
[docs/17](docs/17-tumbledown-works.md); build history is in [docs/15](docs/15-production-overhaul.md).

## What's in it

- **12 courses in 4 worlds**: Windmill Vale, Kiln Canyon, Lantern Glacier, Stormglass Reef.
  Each is built on one wild idea (fall down three chimneys, get swallowed by a giant fish) out of
  coils, funnels, pipes, flips, plunges, cannons and shortcuts, with moving hazards on the road.
  The map draws each course's real shape. How they are made: [docs/18](docs/18-course-kit.md).
- **Rigs**: 33 parts over 6 slots (frame, engine, wheels, nose, wing, block). Any mix fits,
  and every part trades one thing for another. Three rig cards to save different builds.
- **10 gadgets**, unlocked with stars; crates on the course refill them.
- **6 events per course**: Grand Race, Beat the Clock, Cog Rush, Gate Run, Duel, Showdown.
- **12 rivals**, each with a paint you win by beating them.
- **Ranks, medals, daily jobs, a course of the week and a ghost of your best run.**
- **Group races**: vote for a course at the gate, race, rematch.
- **A yard** where everyone's rig is on show, crowds along the courses, a podium at the end.

## Controls

| | Keyboard | Gamepad |
|---|---|---|
| Launch (release in the green) / glide in the air | Space | A |
| Steer | A / D | Left stick |
| Engine / brake | W / S | R2 / L2 |
| Skid (hold, release for a boost) | Left Shift | R1 |
| Gadget | Q | X |
| Back on the road (hold: restart) | R | Y |
| Horn | H | L1 |

Touch has on-screen buttons.

## Running it

1. `bin\rojo.exe plugin install` once, then `bin\rojo.exe serve` from this folder.
2. In Studio, open a place without a baseplate: Plugins → Rojo → Connect, then press Play.

Or build a place file: `bin\rojo.exe build default.project.json -o game.rbxl`.

## Checks

```
python tools/tracklint.py     jumps clear, roads don't collide, shortcuts, hazards, course length
python tools/luacheck.py      block structure
python tools/globalcheck.py   names used before they are declared
```

In Studio everyone is an admin: the ADMIN panel can load any course, unlock everything,
and switch on **Autopilot**, which drives a full lap by itself.

## Layout

```
src/shared/   Tuning (every feel number), Tracks, Routes (the courses), TrackShape, KartParts, KartModel, Gadgets,
              Rivals, Challenges, RaceLine (the line bots and positions use), UIKit
src/server/   TrackGen, SceneryGen, LobbyGen, KartService, RaceState, Courses, Bots, DataService...
src/client/   KartController (driving), CameraRig, RaceFlow, GarageUI (Workshop)...
```
