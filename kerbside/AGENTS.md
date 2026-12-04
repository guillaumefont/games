# Kerbside: notes for agents

- Web prototype only, no Godot project yet. `web/sim.js` is the whole simulation (no DOM, loads in Node and the
  page); `web/index.html` is the view, input, sound and menus. Keep the simulation free of rendering code so the
  headless test keeps covering it.
- Guillaume's brief for these racing prototypes: a great feel and very simple controls. `tests/sim_test.js` checks
  the handling stays friendly (slamming the steering never slides the car past 20°, a keyboard-style driver laps
  without spinning, the handbrake still starts a drift). Retune the car rather than loosen those checks.
- CI: `kerbside-build.yml` publishes `web/` as is to GitHub Pages (`/games/kerbside/` and `/pr/N/`),
  `kerbside-test.yml` runs the Node test. Both are listed in `ci-gate.yml`.
- To look at it headless, serve `web/` and route the cdnjs Three.js URL to a local copy (`npm pack three@0.128.0`) if
  the sandbox can't reach cdnjs. `window.__kerbside` exposes the race for scripted checks.
