# Notes for coding agents

Skid Circuit is the **top-down** racer of Guillaume's racing-style experiments (started 2026-12-04; sibling
experiments: a near-conventional racer, an anti-grav POV racer, a vintage POV racer). It is a web prototype:
plain ES modules in `web/`, no build step.

- Guillaume's standing rule for these prototypes: **great game feel and very simple controls**. v1 (a physics
  car with gas/brake/handbrake) was "borderline unusable"; v2 (2026-12-05) is two buttons: auto-throttle,
  left/right only (on touch: an analog slide, finger anywhere), holding a turn tightens it into a drift, letting go fires a boost. Don't add buttons.
- `tests/sim_test.mjs` drives a lap with a "keyboard human" (left/right/nothing, 0.15 s reaction). It must
  lap with almost no wall hits and near the AI's pace: keep it passing when tuning, it is the controllability check.
- `web/sim.js` holds every rule and number and must stay DOM-free: `tests/sim_test.mjs` runs it in Node.
  Run the test after any change to the handling, the tracks or the AI.
- One track on purpose (Pine Hairpins) until the feel is right. New tracks: add control points to `TRACKS`;
  the test checks radius, wall clearance, the keyboard driver and an AI race on each.
- Handling numbers live in `DEFAULT_TUNING` (also the sliders of the `T` panel, saved in localStorage
  under `skid.tuning2`; Reset in the panel clears them).
- CI: `skid-circuit-test.yml` runs the Node test; `skid-circuit-build.yml` publishes `web/` to GitHub Pages
  (`/games/skid-circuit/`, PR previews under `pr/N/`).
