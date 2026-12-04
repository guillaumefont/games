# Chroma Derby

A web prototype of a stunt-physics racer: candy-coloured tracks that loop, twist and corkscrew,
cars that jump, barrel roll and side-slam each other, and walls you can ride. The physics are
deliberately unconventional (see the top of [`web/sim.js`](web/sim.js)):

- **Magnetic grip that needs speed.** The road holds your wheels through loops, twisted ribbons and
  tube ceilings, but upside down below ~150 km/h you let go and fall into the sky.
- **Gravity along the road.** Climbs (loops!) bleed speed, dives add it.
- **Walls you ride.** The road's edges curl up into walls (in the Candy Bowl, almost over your head).
  Fast cars stick to them; slow cars slide back to the floor. The twisted ribbons have no walls: the
  edge is a cliff.
- **Jumps follow the road.** In the air, the pull is back toward the road, not world down.
- **Car-fu.** One ACTION button does the right stunt: hop, side-slam a rival beside you, or barrel
  roll in the air (a spinning car is a weapon). Knock a rival over a wall or off the ribbon for a
  takedown. Clean rolls, slams, takedowns and wall rides fill the boost bar.

Characters, cars, names and art are original.

## Play

- Main build: https://guillaumefont.github.io/games/chroma-derby/
- Pull request N: `https://guillaumefont.github.io/games/chroma-derby/pr/N/`
- Add `?autoplay` to watch the autopilot race.
- Locally: serve `web/` with any static server (`python3 -m http.server -d web`) and open it; ES
  modules don't load from `file://`.

Controls: **← →** steer (the car accelerates by itself), **Space** action, **↑ / Shift** boost,
**↓** brake, **R** restart. Touch buttons on phones; gamepads work too (stick, A = action, B/RT = boost).

## Files

- `web/sim.js`: every rule (track geometry, car physics, collisions, rivals' driving). Pure and
  deterministic: no DOM, fixed 120 Hz step, seeded random.
- `web/main.js`: three.js rendering, camera, input, sound and HUD.
- `web/vendor/`: three.js r181 (MIT), vendored so the prototype is self-contained.
- `tests/sim_test.mjs`: rules tests (`node tests/sim_test.mjs`).
- `tests/smoke.mjs`: opens the game in headless Chromium (needs the `playwright` package).
