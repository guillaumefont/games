# Kerbside

**Play the latest `main` build:** [in your browser](https://guillaumefont.github.io/games/kerbside/)

A near-conventional circuit racer prototype: a chase camera behind a sports car, one original circuit,
three laps against five AI rivals (or a solo time trial). The point of the prototype is the feel:
a car that grips and leans, slides a little when pushed, and never spins on its own, with the
simplest controls that still let you drive well.

## Controls

| | Keyboard | Gamepad | Touch |
| --- | --- | --- | --- |
| Steer | ← → (A D) | left stick | ◀ ▶ buttons |
| Throttle | ↑ (W) | RT or A | automatic |
| Brake, then reverse | ↓ (S) | LT | BRAKE |
| Handbrake (optional, for drifts) | Space | B / X | DRIFT |
| Camera (chase, far, hood) | C | Y | menu |
| Back on track | R | Select | |
| Pause | Esc / P | Start | |

## How it drives

- **Car model** (`web/sim.js`): a bicycle model with front and rear tyres, a friction limit per axle,
  power-limited drive, drag, and an automatic 6-speed gearbox that shapes the sound and gives a short
  torque cut on upshifts.
- **Kept friendly on purpose:** the steering lock shrinks with speed, the keyboard steering ramps in,
  the rear tyres grip more than the fronts, a counter-steer assist follows slides, and a stability assist
  yaws the nose back past ~6° of slide. Holding the handbrake turns that assist off for a moment, so a
  flick of Space starts a drift that the car then straightens out of by itself.
- **Surfaces:** tarmac, kerbs (full grip, rumble), grass (less grip, drag, dust), tyre walls (bounce and scrub).
- **AI:** each rival follows a minimum-curvature racing line with a braking-aware speed profile, scaled by
  its skill, moves over to pass a car in its lane, and backs out if it gets stuck.
- **Laps** count from the furthest distance reached, so crossing the line backwards and forwards does nothing.

## Feel touches in the view (`web/index.html`)

Chase camera with lag that leans into slides, FOV that widens with speed, shake on impacts and rumble on
kerbs and grass; body roll and pitch from the car's accelerations; skid marks, tyre smoke and dust;
a synthesised engine (rpm and throttle), tyre squeal, rumble, wind and the nearest rival's engine; start lights.

## Run it

Open `web/index.html` in a browser (it loads Three.js r128 from cdnjs). Headless test of the simulation:

```
node kerbside/tests/sim_test.js
```
