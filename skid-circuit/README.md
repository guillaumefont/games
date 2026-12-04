# Skid Circuit

A top-down racing prototype: an overhead camera, a car that grips until you ask it to slide,
three laps against five rivals. One of the racing-style experiments of this repository (top-down).

**Play:** https://guillaumefont.github.io/games/skid-circuit/ (each pull request: `/games/skid-circuit/pr/N/`)

![Race](docs/race.jpg)

## Controls

Kept as simple as possible:

| | Keyboard | Gamepad | Touch |
| --- | --- | --- | --- |
| Steer | ← → (or A D) | left stick | ◀ ▶ buttons |
| Gas | ↑ (or W) | RT / A | automatic |
| Brake, then reverse | ↓ (or S) | LT / B | BRAKE |
| Handbrake | Space | X / RB | DRIFT |

You never need the handbrake: **holding full lock at speed lets the tail step out by itself** (easy drift),
and holding a slide charges a **drift boost** that fires when the car straightens. Extra keys: `R` puts you back
on the road, `C` switches the camera (Map: north up, Chase: turns with the car), `T` opens the handling panel,
`M` mutes, `Esc` pauses. On touch, a car stuck against the wall is put back after 2.5 s.

## What's in it

- **Modes:** Race (3 laps vs 5 AI rivals, Easy / Fair / Hard) and Time trial (endless laps against your best-lap ghost).
- **Tracks:** Harbour Loop (fast sweepers), Pine Hairpins (tight, for drifting), Desert Mile (long straight, heavy braking).
- **Feel:** a bicycle model with saturating tyres; throttle eats rear grip (power oversteer); a spin guard damps the
  yaw past ~35° so a slide holds an angle; countersteer help; grass halves grip; tyre walls scrub speed.
  Camera looks ahead along your velocity and zooms out with speed; skid marks, smoke, dust, sparks, screen shake.
- **Sound:** a synthesised engine with gears, tyre squeal, impacts, start beeps (Web Audio, no files).
- **Handling panel (`T`):** every handling number as a live slider, saved in the browser. Made for experimenting.

## Code

Plain ES modules, no build step, no dependencies.

| File | What it does |
| --- | --- |
| `web/sim.js` | Tracks (Catmull-Rom centreline, racing line, AI speed profile), car physics, AI, collisions, laps. No DOM. |
| `web/game.js` | Rendering (Canvas 2D), camera, input, sound, HUD, menus, ghost, handling panel. |
| `web/index.html` | Page, styles, screens. |
| `tests/sim_test.mjs` | Headless test: track geometry, handling basics, and a full 6-car AI race on each track. |

Run it locally: `cd skid-circuit/web && python3 -m http.server` then open http://localhost:8000.
Test: `node skid-circuit/tests/sim_test.mjs`.
