// Headless test of the Skid Circuit simulation: node tests/sim_test.mjs
// Checks the track's geometry, the two-button handling, a "human" keyboard driver, and a full AI race.
import {
  TRACKS, buildTrack, makeCar, stepCar, makeRace, stepRace, standings, DEFAULT_TUNING, PHYS_DT,
} from '../web/sim.js';

let failures = 0;
const check = (ok, msg) => { console.log(`${ok ? 'ok  ' : 'FAIL'} ${msg}`); if (!ok) failures++; };

// Deterministic randomness, so a failure can be reproduced.
let seed = 12345;
Math.random = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };

for (const def of TRACKS) {
  const t = buildTrack(def);
  check(t.length > 900 && t.length < 2600, `${def.name}: length ${t.length.toFixed(0)} m`);
  let kmax = 0;
  for (let i = 0; i < t.N; i++) kmax = Math.max(kmax, Math.abs(t.curv[i]));
  check(1 / kmax > 9, // same rule as tests/sim_test.gd (a hairpin, not a wall)
    `${def.name}: tightest radius ${(1 / kmax).toFixed(1)} m`);
  let closest = Infinity;
  const skip = Math.round(120 / t.ds);
  for (let i = 0; i < t.N; i += 2) for (let j = 0; j < t.N; j += 2) {
    const di = Math.min(Math.abs(i - j), t.N - Math.abs(i - j));
    if (di >= skip) closest = Math.min(closest, Math.hypot(t.x[i] - t.x[j], t.y[i] - t.y[j]));
  }
  check(closest > 2 * t.wall + 4, `${def.name}: separate stretches ${closest.toFixed(1)} m apart (walls need ${(2 * t.wall + 4).toFixed(1)})`);
}

const open = buildTrack(TRACKS[0]);
open.half = open.wall = 1e9; // an open car park: all road, no walls
const tun = { ...DEFAULT_TUNING };
const run = (c, secs, fn) => { for (let k = 0; k < secs / PHYS_DT; k++) { fn?.(k * PHYS_DT); stepCar(c, PHYS_DT, tun, open); } };

// It goes by itself
{
  const c = makeCar();
  let t100 = 0;
  run(c, 8, (t) => { if (!t100 && c.s >= 100 / 3.6) t100 = t; });
  check(t100 > 1.5 && t100 < 4.5, `0-100 km/h with no input: ${t100.toFixed(2)} s`);
  check(c.s * 3.6 > 135, `top speed ${(c.s * 3.6).toFixed(0)} km/h`);
}
// A tap is a correction, not a drift
{
  const c = makeCar(); run(c, 6);
  let maxSlip = 0, drifted = false;
  run(c, 1, (t) => { c.in.steer = t < 0.12 ? 1 : 0; maxSlip = Math.max(maxSlip, Math.abs(c.bodySlip)); drifted ||= !!c.drifting; });
  check(maxSlip < 0.15, `short tap: no drift, slip ${(maxSlip * 57.3).toFixed(1)} deg`);
}
// The touch slide is analog: a small slide grips, a deep slide drifts
{
  const c = makeCar(); run(c, 6);
  let small = 0, deep = 0;
  c.in.analog = true;
  run(c, 1, () => { c.in.steer = 0.3; small = Math.max(small, Math.abs(c.bodySlip)); });
  const d = makeCar(); run(d, 6); d.in.analog = true;
  run(d, 1, () => { d.in.steer = -1; deep = Math.max(deep, Math.abs(d.bodySlip)); });
  check(small < 0.12 && deep > 0.35, `slide: small ${(small * 57.3).toFixed(1)} deg, deep ${(deep * 57.3).toFixed(0)} deg`);
}
// Holding drifts, releasing boosts
{
  const c = makeCar(); run(c, 6);
  const v0 = c.s;
  let maxSlip = 0, drifted = false, turned = 0;
  run(c, 1.6, () => { c.in.steer = 1; maxSlip = Math.max(maxSlip, Math.abs(c.bodySlip)); drifted ||= !!c.drifting; turned += c.r * PHYS_DT; });
  check(drifted && maxSlip > 0.35, `holding a turn drifts: slip ${(maxSlip * 57.3).toFixed(0)} deg`);
  check(turned > 2.5, `a held drift turns ${(turned * 57.3).toFixed(0)} deg in 1.6 s (a hairpin)`);
  check(c.s > v0 * 0.75, `drift keeps speed: ${(c.s * 3.6).toFixed(0)} of ${(v0 * 3.6).toFixed(0)} km/h`);
  c.in.steer = 0;
  for (let k = 0; k < 120 && !(c.boost > 0); k++) stepCar(c, PHYS_DT, tun, open);
  check(c.boost > 0.6, `release after a long drift: boost ${c.boost.toFixed(2)} s`);
  let vmax = 0;
  run(c, 1, () => { vmax = Math.max(vmax, c.s); });
  check(vmax > tun.top * 1.1, `boost goes past top speed: ${(vmax * 3.6).toFixed(0)} km/h`);
}

// A "human" on a keyboard: only left / right / nothing, decided every 1/12 s with a 0.15 s
// reaction delay. Simple rule: steer toward the road ahead; keep holding through a drift.
// The game must be drivable by this: few wall hits, and laps close to the AI's.
function humanLaps(tr, laps = 3) {
  const race = makeRace(tr, { rivals: 0, mode: 'trial', laps: 99, playerSlot: 0, tuning: tun });
  const p = race.cars[0];
  const queue = [];
  let hits = 0, decide = 0, key = 0;
  while (race.time < 400 && p.lapTimes.length < laps) {
    if (race.time >= decide) {
      decide = race.time + 1 / 12;
      const N = tr.N;
      const k = (p.idx + Math.round((8 + p.s * 0.45) / tr.ds)) % N;
      const tx = tr.x[k] + tr.nx[k] * tr.lineD[k], ty = tr.y[k] + tr.ny[k] * tr.lineD[k];
      let ang = Math.atan2(ty - p.y, tx - p.x) - p.h;
      while (ang > Math.PI) ang -= 2 * Math.PI; while (ang < -Math.PI) ang += 2 * Math.PI;
      let want = Math.abs(ang) > 0.07 ? Math.sign(ang) : 0;
      if (p.drifting && ang * p.drifting > -0.1) want = p.drifting; // hold it through the corner
      queue.push([race.time + 0.15, want]);
    }
    while (queue.length && queue[0][0] <= race.time) key = queue.shift()[1];
    p.in.steer = key;
    stepRace(race, 1 / 60);
    if (p.hit > 0.2 && !p.inWall) hits++;
    p.inWall = p.hit > 0.05;
    p.hit = 0;
  }
  return { laps: p.lapTimes, hits, finite: Number.isFinite(p.x + p.y) };
}

for (const def of TRACKS) {
  const tr = buildTrack(def);
  const human = humanLaps(tr);
  const race = makeRace(tr, { noPlayer: true, rivals: 5 });
  while (race.time < 400 && race.finishOrder.length < race.cars.length) stepRace(race, 1 / 60);
  standings(race);
  const aiBest = Math.min(...race.cars.flatMap((c) => c.lapTimes));
  const hBest = Math.min(...human.laps);
  check(race.finishOrder.length === race.cars.length, `${def.name}: ${race.finishOrder.length}/${race.cars.length} AI cars finished`);
  check(human.laps.length === 3 && human.finite, `${def.name}: keyboard driver did 3 laps (${human.laps.map((x) => x.toFixed(1)).join(', ')} s)`);
  check(human.hits <= 3, `${def.name}: keyboard driver hit the wall ${human.hits} times in 3 laps`);
  check(hBest < aiBest * 1.12, `${def.name}: keyboard driver best ${hBest.toFixed(2)} s vs AI best ${aiBest.toFixed(2)} s`);
  const spread = race.finishOrder.at(-1).finishTime - race.finishOrder[0].finishTime;
  console.log(`     AI winner ${race.finishOrder[0].name}, field spread ${spread.toFixed(1)} s`);
}

if (failures) { console.log(`\n${failures} check(s) failed`); process.exit(1); }
console.log('\nall checks passed');
