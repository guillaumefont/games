// Headless test of the Skid Circuit simulation: node tests/sim_test.mjs
// Checks every track's geometry, the car's handling basics, and that a full AI race finishes.
import {
  TRACKS, buildTrack, makeCar, stepCar, makeRace, stepRace, standings, DEFAULT_TUNING, forwardSpeed, PHYS_DT,
} from '../web/sim.js';

let failures = 0;
const check = (ok, msg) => { console.log(`${ok ? 'ok  ' : 'FAIL'} ${msg}`); if (!ok) failures++; };

// Deterministic randomness, so a failure can be reproduced.
let seed = 12345;
Math.random = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };

for (const def of TRACKS) {
  const t = buildTrack(def);
  check(t.length > 900 && t.length < 2600, `${def.name}: length ${t.length.toFixed(0)} m`);

  // tightest corner of the centreline must be drivable at the road's width
  let kmax = 0;
  for (let i = 0; i < t.N; i++) kmax = Math.max(kmax, Math.abs(t.curv[i]));
  check(1 / kmax > t.half + 6, `${def.name}: tightest radius ${(1 / kmax).toFixed(1)} m`);

  // parts of the track that are far apart along the road must be far apart on the ground,
  // or their tyre walls would overlap
  let closest = Infinity;
  const skip = Math.round(120 / t.ds);
  for (let i = 0; i < t.N; i += 2) {
    for (let j = 0; j < t.N; j += 2) {
      const di = Math.min(Math.abs(i - j), t.N - Math.abs(i - j));
      if (di < skip) continue;
      closest = Math.min(closest, Math.hypot(t.x[i] - t.x[j], t.y[i] - t.y[j]));
    }
  }
  check(closest > 2 * t.wall + 4, `${def.name}: separate stretches ${closest.toFixed(1)} m apart (walls need ${(2 * t.wall + 4).toFixed(1)})`);

  let inside = true;
  for (let i = 0; i < t.N; i++) if (Math.abs(t.lineD[i]) > t.half) inside = false;
  check(inside, `${def.name}: racing line stays on the road`);
}

// Handling basics on a straight stretch of the first track
{
  const t = buildTrack(TRACKS[2]); // Desert Mile has the long straight
  const tun = { ...DEFAULT_TUNING };
  const c = makeCar();
  c.x = t.x[0]; c.y = t.y[0]; c.h = Math.atan2(t.ty[0], t.tx[0]);
  c.in.throttle = 1;
  let t100 = 0;
  for (let k = 0; k < 240 * 6; k++) {
    stepCar(c, PHYS_DT, tun, t);
    if (!t100 && forwardSpeed(c) >= 100 / 3.6) t100 = k * PHYS_DT;
  }
  check(t100 > 2.5 && t100 < 6, `0-100 km/h in ${t100.toFixed(2)} s`);
  const v = forwardSpeed(c);
  check(v > 30, `speed after 6 s: ${(v * 3.6).toFixed(0)} km/h`);
  // handbrake turn at speed kicks the tail out
  c.in.throttle = 0.6; c.in.steer = 1; c.in.handbrake = 1;
  let maxSlip = 0;
  for (let k = 0; k < 240 * 0.8; k++) { stepCar(c, PHYS_DT, tun, t); maxSlip = Math.max(maxSlip, Math.abs(c.bodySlip)); }
  check(maxSlip > 0.35, `handbrake turn slip angle ${(maxSlip * 180 / Math.PI).toFixed(0)} deg`);
  check(Number.isFinite(c.x + c.y + c.vx + c.vy + c.r), 'car state stays finite');
}

// Without a handbrake, steady cornering grips (the slide is a choice, not a surprise)
{
  const t = buildTrack(TRACKS[0]);
  t.half = t.wall = 1e9; // an open car park: all road, no walls
  const c = makeCar();
  c.vx = 20;
  c.in.steer = 0.35; c.in.throttle = 0.3;
  let maxSlip = 0;
  for (let k = 0; k < 240 * 2; k++) { stepCar(c, PHYS_DT, DEFAULT_TUNING, t); maxSlip = Math.max(maxSlip, Math.abs(c.bodySlip)); }
  check(maxSlip < 0.2, `gentle corner at 72 km/h: slip ${(maxSlip * 180 / Math.PI).toFixed(1)} deg`);
}

// Full races: six AI cars, every one must finish, in a sensible time
for (const def of TRACKS) {
  const t = buildTrack(def);
  const race = makeRace(t, { noPlayer: true, rivals: 6 });
  const dt = 1 / 60;
  let finite = true;
  while (race.time < 600 && race.finishOrder.length < race.cars.length) {
    stepRace(race, dt);
    for (const c of race.cars) if (!Number.isFinite(c.x + c.y + c.vx + c.vy)) finite = false;
    if (!finite) break;
  }
  standings(race);
  check(finite, `${def.name}: race state stays finite`);
  check(race.finishOrder.length === race.cars.length, `${def.name}: ${race.finishOrder.length}/${race.cars.length} cars finished in ${race.time.toFixed(0)} s`);
  const best = Math.min(...race.cars.flatMap((c) => c.lapTimes));
  const avg = t.length / best * 3.6;
  check(avg > 70 && avg < 200, `${def.name}: best AI lap ${best.toFixed(2)} s (avg ${avg.toFixed(0)} km/h)`);
  const spread = race.finishOrder.at(-1).finishTime - race.finishOrder[0].finishTime;
  console.log(`     winner ${race.finishOrder[0].name}, field spread ${spread.toFixed(1)} s`);
}

if (failures) { console.log(`\n${failures} check(s) failed`); process.exit(1); }
console.log('\nall checks passed');
