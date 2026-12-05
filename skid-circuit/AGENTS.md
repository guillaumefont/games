# Notes for coding agents

Skid Circuit is the **top-down** racer of Guillaume's racing-style experiments (started 2026-12-04). On
2026-12-05 Guillaume said "make it a real game" and chose to port it to **Godot 4.7** (web + Android like his
other games); the web prototype in `web/` stays as the reference feel. Then: "Make it challenging. Realistic
physics, drafting, road dirt".

- Standing rule: **great game feel and very simple controls**. Steering only (auto throttle): keys, gamepad, or
  on touch an analog slide with the finger anywhere (an invert option). Don't add buttons.
- `scripts/sim.gd` holds every rule and number (`TUNING`) and must stay node-free for the headless tests.
- `tests/sim_test.gd` drives every track with a "keyboard human" (left/right/nothing, 0.15 s reaction, aims
  with the nose, brakes by drifting). It must finish with at most 4 wall hits and a best lap within 15% of the
  AI: this is the controllability check, keep it passing when tuning the handling, tracks or AI.
- Track rules (checked): tightest radius over 9 m, separate stretches further apart than the walls need.
- Cups and their AI skill live in `scripts/cups.gd`; saves in `user://save.cfg` (`scripts/save.gd`).
- `scripts/boot.gd` is the shared self-update (settings section `[skid_circuit]`, stamped by CI).
- CI: `skid-circuit-test.yml` (Node prototype test + Godot tests); `skid-circuit-build.yml` exports Web +
  Android, publishes `web/` under `prototype/`, and comments the preview links on PRs.
