# Notes for agents

Chroma Derby is an original stunt-physics racer (inspired by the feel of over-the-top anime/film racing:
loops, car-fu, wall rides; keep every name, car and look original). Started 2026-12-04 as one of five racing
experiments. It is a **web prototype only** (no Godot project, no APK yet).

- Guillaume wants **great feel and very simple controls** above all. Keep the input to steer + one ACTION button
  (context: hop / side-slam / barrel roll) + BOOST, auto-accelerate. Don't add buttons without asking.
- Rules live in `web/sim.js` and must stay deterministic (advance with `stepRace`, randomness from `race.rng`).
  Looks-only randomness (sparks, shake) lives in `main.js`.
- Tuning constants are at the top of `sim.js`. After changing the track or physics, run `node tests/sim_test.mjs`:
  it checks the track never runs into itself, that the autopilot can drive it clean, and each stunt rule.
- CI: `chroma-derby-build.yml` publishes `web/` as is (no build step) and comments the preview link;
  `chroma-derby-test.yml` runs the rules test and the headless-browser smoke test. Both feed **CI gate**.
- PR previews: `https://guillaumefont.github.io/games/chroma-derby/pr/<N>/` (add `?autoplay` for a demo).
