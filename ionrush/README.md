# Ionrush

An original anti-gravity racer prototype, seen from the cockpit: hover craft at 500 to 700 km/h on a floating,
banked neon circuit, with airbrakes and boost chevrons. One of the racing experiments started on 2026-12-04
(it explores the genre's mechanics; names, craft, track and look are its own).

Play: https://guillaumefont.github.io/games/ionrush/ (or open `web/index.html` locally; it needs no server).

## Controls

Kept very simple on purpose: **steer only**, thrust is automatic.

- Keyboard: ← → steer, ↓ (or Space) brake, C camera (cockpit / chase), R restart, Esc pause.
- Touch: hold the left or right half of the screen to steer; both halves brake. CAM button switches the view.
- Gamepad: left stick steers, LT or B brakes.
- Holding a full turn for about a third of a second brings in the airbrake on that side: a tighter line and a
  little drift, with no extra button.
- Amber chevrons on the track give a 1.6 s boost (+50 m/s top speed).

## What makes the speed

FOV that opens with speed and kicks on boost, speed streaks, bright cross seams every 16 m on the track, wall
lights every 12 m and arches every 180 m, camera micro shake, a vignette, engine and wind sound that rise with
speed, and a soft repulsor cushion near the walls so that scraping costs speed without stopping you dead.

## Layout

- `web/index.html`: the whole game (Three.js r128, vendored in `web/vendor/` so the page works offline).
- `tests/smoke.cjs`: headless Chromium check (`node tests/smoke.cjs [screenshot dir]`): the page loads without
  errors, the craft on autopilot finishes 3 laps, rivals finish, boosts are hit.

URL options: `?cam=chase`, `?laps=N`, `?auto` (the craft drives itself), `?touch` (touch layout on desktop).
