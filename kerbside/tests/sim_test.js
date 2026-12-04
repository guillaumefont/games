// Headless checks of the race simulation (web/sim.js). Run: node kerbside/tests/sim_test.js
'use strict';
const path = require('path');
const Sim = require(path.join(__dirname, '..', 'web', 'sim.js'));

let failed = 0;
function check(name, ok, detail) {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${detail ? ' (' + detail + ')' : ''}`);
  if (!ok) failed++;
}
const DT = Sim.DT;
const track = Sim.buildTrack();

// --- the circuit ---------------------------------------------------------------------------
check('track is a sensible length', track.len > 1800 && track.len < 3000, `${track.len.toFixed(0)} m`);
let minR = Infinity;
for (let i = 0; i < track.n; i++) minR = Math.min(minR, 1 / Math.abs(track.curv[i]));
check('no corner tighter than 20 m radius', minR > 20, `${minR.toFixed(1)} m`);
let clearance = Infinity;
for (let i = 0; i < track.n; i += 2)
  for (let j = 0; j < track.n; j += 2) {
    if (Math.abs(Sim.wrapS(track, (j - i) * track.step)) < 120) continue;
    clearance = Math.min(clearance, Math.hypot(track.x[i] - track.x[j], track.z[i] - track.z[j]));
  }
check('separate parts of the track never touch', clearance > 2 * Sim.WALL + 10, `${clearance.toFixed(1)} m apart`);

// --- a full race: every AI driver finishes, at a believable pace -----------------------------
{
  const race = Sim.createRace({ laps: 3, rivals: 5, autopilot: true, countdown: 1 });
  while (race.phase !== 'done' && race.time < 400) Sim.tick(race, null);
  check('race ends', race.phase === 'done', `${race.time.toFixed(1)} s`);
  check('every car finishes 3 laps', race.cars.every((c) => c.finished && c.lapTimes.length === 3));
  const laps = race.cars.flatMap((c) => c.lapTimes.slice(1));
  const fast = Math.min(...laps), slow = Math.max(...laps);
  check('flying laps between 45 s and 80 s', fast > 45 && slow < 80, `${fast.toFixed(2)}–${slow.toFixed(2)} s`);
  const places = race.cars.map((c) => c.place).sort();
  check('places are 1..6', places.join() === '1,2,3,4,5,6');
  const first = race.cars.find((c) => c.place === 1);
  check('the winner finished first', race.finishOrder[0] === first.id);
}

// --- keyboard-style driving: full lock never spins the car --------------------------------
{
  const free = Object.assign({}, track, { wall: 1e9, roadHalf: 1e9 });
  for (const v0 of [15, 30, 45, 65]) {
    const race = Sim.createRace({ rivals: 0, countdown: 0, track });
    const c = race.player;
    c.vx = Math.cos(c.h) * v0; c.vz = Math.sin(c.h) * v0;
    let maxSlip = 0, sk = 0;
    for (let i = 0; i < 360; i++) {
      // slam left then right every half second, through the page's keyboard ramp
      const want = i % 120 < 60 ? 1 : -1;
      const rate = Math.sign(want) !== Math.sign(sk) ? 7 : 3.6;
      sk += Math.max(-rate * DT, Math.min(rate * DT, want - sk));
      Sim.stepCar(free, c, { steer: sk, throttle: 1, brake: 0 }, DT);
      maxSlip = Math.max(maxSlip, Math.abs(Math.atan2(c.vr, Math.abs(c.vf))));
    }
    check(`slamming left/right at ${v0} m/s stays under 20° of slide`, maxSlip < 0.35, `${(maxSlip * 57.3).toFixed(1)}°`);
  }
}

// --- the handbrake still lets the tail come round, and the car recovers -------------------
{
  const free = Object.assign({}, track, { wall: 1e9, roadHalf: 1e9 });
  const race = Sim.createRace({ rivals: 0, countdown: 0, track });
  const c = race.player;
  c.vx = Math.cos(c.h) * 28; c.vz = Math.sin(c.h) * 28;
  let peak = 0;
  for (let i = 0; i < 360; i++) {
    Sim.stepCar(free, c, { steer: i < 80 ? 1 : 0, throttle: i > 40 ? 1 : 0, brake: 0, handbrake: i < 50 }, DT);
    peak = Math.max(peak, Math.abs(Math.atan2(c.vr, Math.abs(c.vf))));
  }
  const end = Math.abs(Math.atan2(c.vr, Math.abs(c.vf)));
  check('handbrake flick slides the car past 15°', peak > 0.26, `${(peak * 57.3).toFixed(0)}°`);
  check('and it straightens up by itself', end < 0.05, `${(end * 57.3).toFixed(1)}°`);
}

// --- a keyboard driver (digital steering, on/off pedals) gets round cleanly ---------------
{
  const race = Sim.createRace({ laps: 2, rivals: 0, countdown: 0, track });
  const c = race.player;
  let sk = 0, spins = 0, spinning = false;
  while (race.phase !== 'done' && race.time < 300) {
    const ai = Sim.aiInput(race, c, DT);
    const want = Math.abs(ai.steer) > 0.25 ? Math.sign(ai.steer) : 0;
    const rate = want === 0 || Math.sign(want) !== Math.sign(sk) ? 7 : 3.6; // same ramp as the page
    sk += Math.max(-rate * DT, Math.min(rate * DT, want - sk));
    const braking = ai.brake > 0.3;
    Sim.tick(race, { steer: sk, throttle: braking ? 0 : 1, brake: braking ? 1 : 0, handbrake: false });
    const slip = Math.abs(Math.atan2(c.vr, Math.abs(c.vf)));
    if (slip > 0.6 && c.speed > 5 && !spinning) { spins++; spinning = true; }
    if (slip < 0.2) spinning = false;
  }
  check('keyboard driver finishes 2 laps', c.finished, c.lapTimes.map((t) => t.toFixed(2)).join(', '));
  check('without a single spin', spins === 0, `${spins} spins`);
}

// --- laps can't be farmed by crossing the line backwards and forwards ---------------------
{
  const race = Sim.createRace({ laps: 3, rivals: 0, countdown: 0, track });
  const c = race.player;
  const put = (s) => { const p = Sim.sampleAt(track, s); c.x = p.x; c.z = p.z; c.h = Math.atan2(p.tz, p.tx); c.vx = c.vz = c.w = 0; };
  // creep over the line, back, and over again
  for (const s of [track.startS - 3, track.startS + 3, track.startS - 3, track.startS + 3, track.startS - 3, track.startS + 3]) {
    put(s);
    for (let i = 0; i < 3; i++) Sim.tick(race, { steer: 0, throttle: 0, brake: 0 });
  }
  check('wiggling across the line counts no laps', c.lap === 1 && c.lapTimes.length === 0, `lap ${c.lap}, ${c.lapTimes.length} laps timed`);
}

// --- countdown holds everyone on the grid --------------------------------------------------
{
  const race = Sim.createRace({ laps: 1, rivals: 5, countdown: 2 });
  const before = race.cars.map((c) => [c.x, c.z]);
  for (let i = 0; i < 200; i++) Sim.tick(race, { steer: 1, throttle: 1, brake: 0 });
  const moved = race.cars.some((c, i) => Math.hypot(c.x - before[i][0], c.z - before[i][1]) > 0.01);
  check('nobody moves before the lights go out', race.phase === 'countdown' && !moved);
}

if (failed) { console.log(`\n${failed} check(s) failed`); process.exit(1); }
console.log('\nall checks passed');
