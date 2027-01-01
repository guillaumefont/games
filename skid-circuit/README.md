# Skidit

A top-down racer you steer with one finger, played with the phone held upright (portrait): the car does the gas, you only turn. One of the racing-style
experiments of this repository (top-down), and the one Guillaume picked to make into a real game.

Named Skidit by Guillaume on 2026-12-05 (the folder, workflows and APK file keep the old `skid-circuit` name).

**Play:** https://guillaumefont.github.io/games/skid-circuit/ (Android APK: `skid-circuit.apk` next to it;
each pull request: `/games/skid-circuit/pr/N/`). The original web prototype stays at `.../prototype/`.

![Portrait](docs/godot-portrait.jpg) ![Race](docs/godot-race.jpg)

## How it plays

| | Keyboard | Gamepad | Phone |
| --- | --- | --- | --- |
| Turn | arrows or A / D | stick or d-pad | turn the on-screen wheel with a finger; it springs back when you let go (Settings: invert) |
| Pause | P / Esc | Start | the II button, or Back |

- **Tap** to nudge. **Hold** and the turn tightens until the tail steps out. On a phone, past the orange
  marks on the wheel the car slides, and how far you turn the wheel is the slide angle you hold.
- **Sliding scores.** Angle and speed fill the running chain; start the next slide before the bar runs out to
  link it (x1 more), up to x8. A wall or a trip off the track puts the multiplier back to x1.
- Asphalt grips, then lets go at once; dirt slides early and builds. Rally cars drive the dirt versions.

Skidit is a drift game only (Guillaume, 2026-12-12; the races, cups and time trial are in git history):

- **Race:** three drifting rivals, two laps. The most points wins, not the first home: once a car finishes,
  every car still out loses 100 points a second.
- **Score Attack:** alone, two laps, bronze / silver / gold scores on each circuit.
- **Daily:** one circuit and one car a day, the same for everyone, with one score to beat. The car is lent.
- **Garage:** buy cars with the credits both modes pay, upgrade Power, Angle and Control, pick a paint.

Five drift tracks, each both ways round and on tarmac or dirt. **Tutorial:** offered on first launch and on
the menu: steer, slide, link two slides, finish the lap.

Some circuits cross over themselves: a bridge on tarmac, a jump on dirt, a frozen
tunnel on ice whose clear roof is very slippery to drive across.

## Code (Godot 4.7, GDScript)

| File | What it does |
| --- | --- |
| `scripts/sim.gd` | All the rules: tracks (Catmull-Rom centreline, racing line), the car (grip limit, held slide angle, drafting, dirt), collisions, laps. No nodes, so tests run it headless. |
| `scripts/drift.gd` | Drift scoring, medal targets, the drifting rivals and the drift race. |
| `scripts/daily.gd` | The daily challenge: the day's circuit, car and score to beat, the days won in a row. |
| `scripts/tracks.gd` | Track control points and themes. |
| `scripts/world.gd` | Drawing: ground meshes, kerbs, dirt, skid marks, cars, particles, the camera. |
| `scripts/scenery.gd` | Barriers, woods and trackside things, per theme. |
| `scripts/hud.gd`, `scripts/game.gd`, `scripts/home.gd` | HUD and screens; the main menu, runs, input. |
| `scripts/tutorial.gd` | The first-run tutorial's steps and their checks. |
| `scripts/sfx.gd`, `scripts/save.gd` | Synthesised engine / tyre sound; saves (settings, garage, drift bests and wins). |
| `scripts/boot.gd` | Self-update (downloads newer game packs), shared with the other Godot games. |
| `web/` | The original web prototype (the reference feel), with `tests/sim_test.mjs`. |

Tests: `godot --headless --path . --script tests/sim_test.gd` (tracks, handling, drafting, dirt),
`tests/drift_test.gd` (scoring, the feel, a thumb and a keyboard drifter on every circuit), `tests/game_test.gd`
(tutorial, menus, garage, Score Attack and a drift race, an old save), `tests/update_test.gd`. Screenshot of a
run: `godot --path . -- --autoplay --track=driftpark --mode=drift_race --shot=/tmp/race.png --shot-at=12`.
Icons: `python3 tools/icon.py`.
