# Scrapline

A first-person canyon racer prototype in the spirit of late-90s PC racers: cockpit view, gritty junk-built
machines, a low-resolution flat-shaded 3D look. One of four racing experiments in this repository.

Play: https://guillaumefont.github.io/games/scrapline/ (PR previews under `/games/scrapline/pr/N/`).

- **Controls**: the engine is always on. Steer with the arrows (or A / D), brake with Down or Space (hold to
  reverse). On a phone, on-screen buttons. R puts you back on the track, V changes the pixel size, M mutes, P pauses.
- **Race**: Rustgate Canyon, about 2.9 km, 3 laps against 5 rivals, starting last. Two jumps, a tunnel,
  boost pads (orange chevrons) and a repair lane on the right of the start straight (green crosses).
- **Hull**: hitting walls, rivals or landing hard damages the hull, which lowers top speed and grip.

Everything is generated in code in `web/index.html` (track, scenery, cars, textures, sound) with three.js r128
(`web/three.min.js`, vendored). No build step.

## Test

```
npm install --no-save playwright   # once
node tests/smoke.js [screenshot dir]
```

It loads the page in headless Chromium, runs a full race with the player on autopilot (`?autopilot`), checks every
car finishes with sane lap times, that the player stays on the road and gets airborne on the jumps, renders a
few frames and fails on any page error.

URL options: `?autopilot` (the player drives itself), `?laps=N`, `?res=0..3` (pixel size), `?mute`.
