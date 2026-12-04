# Notes for coding agents

Ionrush is an original anti-gravity racer web prototype (cockpit view, Wipeout-like genre mechanics only: never
that series' names, craft, tracks, music or look). It is a single page, `web/index.html`, with Three.js r128
vendored in `web/vendor/`. Read the root `AGENTS.md` for merge and preview rules.

Guillaume's decisions so far:
- 2026-12-04: great feel first, very simple controls. Steer only; thrust is automatic; the airbrake comes in by
  itself when a full turn is held (`HD.assist`); brake is the only other input.

How it works:
- Physics in track space (`stepPlayer`): `dist` along the centre line, `x` lateral, velocity `(vf, vl)` in the
  track frame, `psi` heading. The frame turns with the track curvature, so a craft that doesn't steer drifts out.
  Handling knobs are in `HD`; rivals (`stepAI`) ride a racing line limited by `AI_ALAT`.
- `window.ionrush` exposes `start`, `simulate(seconds)` and `summary()` for tests. The autopilot (`AP`) must
  keep finishing 3 laps without wall hits; run `node tests/smoke.cjs /tmp/shots` after any track or handling change.
