# Notes for coding agents

Skid Circuit is the **top-down** racer of Guillaume's racing-style experiments (started 2026-12-04; sibling
experiments: a near-conventional racer, an anti-grav POV racer, a vintage POV racer). It is a web prototype:
plain ES modules in `web/`, no build step.

- Guillaume's standing rule for these prototypes: **great game feel and very simple controls**. Steering + gas
  must be enough to play well (easy drift, automatic gas on touch). Don't add required buttons.
- `web/sim.js` holds every rule and number and must stay DOM-free: `tests/sim_test.mjs` runs it in Node.
  Run the test after any change to the handling, the tracks or the AI.
- New tracks: add control points to `TRACKS`; the test checks the tightest radius, that separate stretches
  are far enough apart for their tyre walls, and that six AI cars finish a race.
- Handling numbers live in `DEFAULT_TUNING` (also the sliders of the `T` panel, saved in localStorage
  under `skid.tuning`; Reset in the panel clears them).
- CI: `skid-circuit-test.yml` runs the Node test; `skid-circuit-build.yml` publishes `web/` to GitHub Pages
  (`/games/skid-circuit/`, PR previews under `pr/N/`).
