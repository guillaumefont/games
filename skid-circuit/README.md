# Skid Circuit

A top-down racing prototype with two-button controls: you only turn, the car does the rest. One of the racing-style experiments of this repository (top-down).

**Play:** https://guillaumefont.github.io/games/skid-circuit/ (each pull request: `/games/skid-circuit/pr/N/`)


## How it plays

**The car accelerates by itself. You only turn.**

| | Keyboard | Gamepad | Phone |
| --- | --- | --- | --- |
| Turn | ← → (or A D) | stick or d-pad | put a finger anywhere and slide it left / right |

- On a phone the slide is analog: a small slide nudges, a far slide (into the orange DRIFT ends of the slider) drifts.
- **Tap** to nudge the car. **Hold** and the turn gets tighter the longer you hold; past half a second the
  tail steps out and the car drifts around hairpins.
- Drifting charges a boost; **let go** and it fires as the car straightens (a long drift gives a super boost).
- It forgives: with no input the nose eases along the road, walls slide you along instead of stopping you,
  and a car facing the wrong way is put back automatically. There is no brake and nothing to get stuck on.
- The camera turns with your car, so left is always left on the screen (`C` switches to a fixed map view).

One track (Pine Hairpins), Race (3 laps, 5 rivals) or Time trial (laps against your best-lap ghost).
`T` opens live sliders for the handling numbers, `M` mutes, `Esc` pauses.

v2 (2026-12-05): rebuilt after Guillaume found v1 too hard to control. v1 had a physics car with gas, brake,
reverse and handbrake, three tracks and a north-up camera.

## Code

Plain ES modules, no build step, no dependencies.

| File | What it does |
| --- | --- |
| `web/sim.js` | Track (Catmull-Rom centreline, racing line), arcade car handling, AI, collisions, laps. No DOM. |
| `web/game.js` | Rendering (Canvas 2D), camera, input, sound, HUD, menus, ghost, handling panel. |
| `web/index.html` | Page, styles, screens. |
| `tests/sim_test.mjs` | Headless test: track geometry, handling (tap, hold, drift, boost), a keyboard driver with human reaction time must lap cleanly, and a full AI race. |

Run it locally: `cd skid-circuit/web && python3 -m http.server` then open http://localhost:8000.
Test: `node skid-circuit/tests/sim_test.mjs`.
