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

- **Tap** to nudge. **Hold** and the turn tightens; past half a second the tail steps out and the car drifts.
  On a phone, how far you turn the wheel is how hard you turn; past the orange marks it drifts.
- **A drift is your brake.** The tyres have a grip limit: arrive too fast and the car runs wide. Swing it
  into a slide before the corner to scrub speed, then let go: the drift charge fires a boost.
- **Drafting.** Tuck in behind a rival (up to 30 m) and the slipstream pulls you up to a higher top speed.
- **Road dirt.** The rubbered racing line has full grip; off it the road is dusty. Run wide onto the grass
  and you drag dirt back onto the track, where it stays (for you and the rivals) until tyres wear it off.
- Walls slide you along, and a car facing backwards is put back on the road: nothing to get stuck on.

**Tutorial:** offered on first launch (skippable) and always on the menu: six steps on Pine Hairpins (steer, drift, boost, racing line, slipstream behind Vega, a full lap), each waiting until you've done it.

**Championship:** Club Cup (3 races), National Cup (3), Masters Cup (4 reversed tracks). Points 10-8-6-4-2-1;
a podium in a cup opens the next one and its tracks. **Quick race** and **Time trial** (race your saved
best-lap ghost) on every open track. 6 circuits, each also run in reverse.

## Code (Godot 4.7, GDScript)

| File | What it does |
| --- | --- |
| `scripts/sim.gd` | All the rules: tracks (Catmull-Rom centreline, racing line), the car (grip limit, slide, boost, drafting, dirt), AI, collisions, laps. No nodes, so tests run it headless. |
| `scripts/tracks.gd`, `scripts/cups.gd` | Track control points and themes; the championship. |
| `scripts/world.gd` | Drawing: ground meshes, kerbs, dirt, skid marks, cars, particles, the camera. |
| `scripts/hud.gd`, `scripts/game.gd` | HUD and screens; menus, races, input, ghost. |
| `scripts/tutorial.gd` | The first-run tutorial's steps and their checks. |
| `scripts/sfx.gd`, `scripts/save.gd` | Synthesised engine / tyre sound; saves (settings, lap records, ghosts, trophies). |
| `scripts/boot.gd` | Self-update (downloads newer game packs), shared with the other Godot games. |
| `web/` | The original web prototype (the reference feel), with `tests/sim_test.mjs`. |

Tests: `godot --headless --path . --script tests/sim_test.gd` (handling, drafting, dirt, and a keyboard
driver with human reaction time lapping every track near the AI's pace), `tests/game_test.gd` (menus,
quick race, time trial ghost, a full cup), `tests/update_test.gd`. Screenshot of a race:
`godot --path . -- --autoplay --track=pines --shot=/tmp/race.png --shot-at=12`.
Icons: `python3 tools/icon.py`.
