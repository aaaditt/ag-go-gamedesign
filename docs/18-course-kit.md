# 18. The course kit

How a course is made, and the rules that keep it drivable. Three files per course:

| File | What |
|---|---|
| `src/shared/Routes/<id>.lua` | the road: a list of segments, plus the hazards standing on it |
| `src/server/SetPieces/<id>.lua` | what only this course has around and over the road (scenery, no collisions) |
| `src/shared/Tracks.lua` | its name, world, rival, theme (not the shape) |

Check and see a course without Studio:

    python tools/tracklint.py e1t1 --draw <some folder>   # then look at <folder>/e1t1.png

It runs the game's real generator. A course is done when it says OK.

## Driving facts

- The rig is 6 wide, 9 long. It goes about 72 studs/s, 88 on a pad, 64 or more in loops.
  A clean run averages 78, so 1000 studs is about 13 s.
- The road is 56 wide. Steering at speed turns about 60 degrees a second: a 90 degree bend
  needs 130 studs or more to be fun, 90 to be a hairpin.
- Slopes: -5 is calm, -10 normal, -16 fast, -30 a plunge. Total descent must keep the road
  above y = 30 (it starts at 1100). Aim for a lowest point between 450 and 750.
- Yaw > 0 turns LEFT. Pitch < 0 goes down.

## Words (RouteKit)

`run(length, pitch, opts)`, `sweep(length, pitch, yaw, opts)`, `esses(pairs, amp, pitch, opts)`,
`rollers(n)`, `switchback(pitch, dir)`, `jump(gap 40-54)`, `loopSet(radius 90-120)`,
`spiral(turns, radius 75-95, pitch)` (negative turns go right), `finishRun()` (always last).

New ones:
- `opts.width`: 40 (a squeeze) to 80 (a plaza). It eases over about 14 steps of 6 studs.
- `opts.bank`: degrees of lean into the bend. Left out, bends lean up to 13 by themselves.
- `wallRide(length, pitch, yaw, angle 40-72)`: a bend on the wall. Length 260 or more, yaw 80 to 200.
- `barrel(length 400+, pitch, dir)`: the road rolls right over once.
- `leap(gap up to 90, drop up to 56)`: a canyon jump. The bigger the gap the more drop it needs.
- `split(name)` ... `merge(name, { lane = 30-40, pads = { 0.4 } })`: a shortcut runs straight between
  the two while the main road takes the long way: e.g. `run(50) sweep(150, 75) sweep(230, -150)
  sweep(150, 75) run(60)`. The main road must come back to the line it left on, both ends need
  60+ studs of straight 56-wide road, and no loop, jump, wall ride or width change in between.
  Between them the main road is level unless you bank it.
- `place(name)`: names a spot for set pieces and hazards. Split names are places too.

The wild ones (all proven to drive well; the rig sticks to any surface):
- `coil(radius 70-95, turns 2-4)`: loops in a row, like a spring on its side. About 500 studs a turn.
- `overTop(radius 80-110)`: half a loop up, along on your head going BACK the other way, roll upright.
  Ends 2 x radius higher.
- `underNeath(radius 75-100)`: roll onto your head, then half a loop down. Ends 2 x radius lower,
  heading back.
- `upsideDown(hold 100-300, pitch, dir)`: rolls over, a stretch on the ceiling, rolls on round.
- `plunge(depth 100-260)`: straight down and out again, 110 studs/s.
- `funnel(turns 1.5-3, radius 110-150, endRadius 70-85, pitch, bank)`: a plughole, tighter and tighter.
  Each round must sink 40+ studs: pitch -8 or steeper.
- `pipe(length 420+, pitch, yaw)`: the road closes into a tube you can drive all the way round in.
  `halfPipe(length 380+, pitch, yaw)`: the same, open at the top.
- `cannon(gap 150-420, drop 0-260)`: a barrel fires you across. Flight time is gap / 135 seconds.
None of these may stand between a split and its merge. Overlaps in plan are fine if 26+ apart in
height (40 is nicer), and crossing over or through your own road is a thrill: do it on purpose.
`overTop` and `coil` climb: keep the course from running back past z = 200 (the yard is there).

Before a loop, jump, leap, barrel or split put a straight `run` of 60 to 90, or the lean and
width of the last bend carry into it. After a wall ride put a straight run of 90.

## Hazards

In the route file: `hazards = { { kind = "pendulum", at = "mill", along = 40, lane = 0, period = 3 }, ... }`.
Everybody sees them move alike. Touching one costs speed (like a stack), never a respawn; a
boosting rig bursts through or shrugs it off. `along` is studs after the place, `lane` studs
right of the middle, `phase` 0-1, `size` 1 is normal. Set `fork = true` when `at` names a split
and the thing stands on the shortcut (`along` is then measured on the shortcut).

| kind | what it does | fair use |
|---|---|---|
| `pendulum` | a weight swings across the road from a frame overhead | straight road |
| `roller` | a big drum rolls from side to side | straight or gentle bend |
| `stomper` | a block slams down in one lane, lifts, waits; a shadow warns | in rows of 2-3 with phases |
| `sweeper` | an arm turns round a post in the middle | wide road (70+) |
| `doors` | two doors close and open; there is always a gap in the middle or at the sides | straight |
| `geyser` | a jet in one lane: on it you are thrown forward (a prize, not a penalty) | anywhere flat |
| `bumpers` | a cluster of round posts that knock you aside | wide road |

Keep 8 to 14 per course, 250 studs apart or in one deliberate gauntlet. None within 150 studs of
the start, the finish, a gap, a loop, or the ends of a split. They must be readable 1.5 s ahead (120
studs of clear sight). `RoadRun` keeps its daily stacks away from them by itself.

## Set pieces

    return function(ctx)
        local kit = ctx.kit                      -- SceneryKit: decor, pillar, ellipsoid, gable, spinner, smoke, tint, BALL, CYL, UP, WEDGE
        local at = ctx.level("mill", 40)         -- upright frame on the road there: -Z ahead, +X right
        kit.decor(ctx.folder, Vector3.new(8, 60, 8), at * CFrame.new(44, 0, 0), color, Enum.Material.Brick)
        ctx.flush()                              -- after every set piece
    end

- `ctx.at` is the road's own frame (leans and slopes with it), `ctx.level` stands upright. Both are on
  the driving surface. `ctx.half(place, along)` is half the road's width there. `ctx.rng`, `ctx.theme`.
- Nothing here collides, but it must LOOK clear: keep everything at least half + 6 to the side, or
  22 or more above the road. On wall rides, barrels and loops keep 26 clear all round.
- Another stretch of the course may run below or beside: look at the picture tracklint draws.
  Legs may go down 120 studs; the ground is 90 or more below the lowest road nearby.
- Up to 900 parts a course, 250 a set piece. Big plain shapes first, then trim. Neon only as accent.
- Things turn with `kit.spinner(folder, hub, parts, axis, speed)`: no scripts, no welds.
- No `Instance.new("Script")`, no lights beyond 6 PointLights a course, no asset ids.
- Everything original. Nothing from other games, films or brands.

- World positions: go from `ctx.start` (the middle of the start pad), never from bare numbers. Courses
  stand 6,500 studs apart, so a bare number lands on the first one.

## The view from the start line

`src/server/Vistas.lua` puts one huge landmark in view of each start line (60 parts and two turning things
at most, no shadows). `PLACES` says where, from the start pad. SceneryGen keeps hills down in a wedge
ahead of the start. Seen past the gate, there is room from 9 degrees below level to 12 above, and 37 to each side.

## A good course

Mostly wild shapes: 5 to 8 of them a course, all different, the first within 8 seconds of the start and
never more than about 700 studs of plain bends between two. Left-right-left-right is what we are
getting away from. 45 to 90 s in all (3500 to 7000 studs).

One idea you can say in five words, built up in three beats: tease it (see it from afar early on),
use it (drive over, under, through it), top it (the biggest version near the end). Fast, tight,
airy and wild stretches alternate; never the same motif twice running. Something to gasp at every
10 to 12 seconds, and one breather before the biggest moment.
