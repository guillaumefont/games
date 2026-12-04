# Notes for agents

Scrapline is a web prototype (one HTML page, three.js r128) of a first-person cockpit racer in the spirit of
late-90s PC racers. Keep names, art and tracks original.

- Guillaume's standing direction for every prototype: a great game feel first, and very simple controls. The
  engine is always on; the player only steers and brakes.
- The physics runs in track coordinates (distance `s` along the centre line, lateral offset `d`, heading `psi`
  relative to the track) at a fixed 120 Hz. AI cars follow a precomputed racing line and speed profile.
- `window.SCRAP` exposes hooks for `tests/smoke.js` (`start()`, `simulate(seconds)`, state getters).
- CI: `scrapline-build.yml` publishes `web/` to Pages (PR previews under `scrapline/pr/N/`, no APK),
  `scrapline-test.yml` runs the headless test. Both are waited for by the CI gate.
- Add a **Try it** section to the PR body: `https://guillaumefont.github.io/games/scrapline/pr/<N>/`.
