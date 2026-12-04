// Headless rules test for Chroma Derby: node tests/sim_test.mjs
import assert from 'node:assert/strict';
import * as S from '../web/sim.js';

let failed = 0;
function test(name, fn) {
  try { fn(); console.log(`ok   ${name}`); } catch (e) { failed++; console.log(`FAIL ${name}\n     ${e.message}`); }
}
const run = (race, secs, input = () => S.NO_INPUT, until = () => false) => {
  for (let t = 0; t < secs && !until(); t += S.DT) S.stepRace(race, input(race));
};
const countdownDone = (r) => { r.countdown = 0; return r; };
// a race with the player alone, placed at s with a speed
function solo(s, vs, u = 0) {
  const r = countdownDone(S.createRace({ seed: 1, rivals: 0 }));
  Object.assign(r.player, { s, vs, u, lastSafeS: s });
  return r;
}
const secS = (r, name) => r.track.sections.find((x) => x.name === name);

test('the track never runs into itself', () => {
  const tr = S.buildTrack();
  for (let i = 0; i < tr.length; i += 4) {
    for (let j = i + 260; j < tr.length; j += 4) {
      const d = S.vec.len3(S.vec.sub(tr.P[i], tr.P[j]));
      assert.ok(d > 75, `track passes ${d.toFixed(1)} from itself at s=${i} and s=${j}`);
    }
  }
});

test('the track frame stays orthonormal', () => {
  const tr = S.buildTrack();
  for (let i = 0; i <= tr.length; i += 7) {
    const { T, N, R } = tr;
    assert.ok(Math.abs(S.vec.dot(T[i], N[i])) < 1e-6 && Math.abs(S.vec.dot(T[i], R[i])) < 1e-6 && Math.abs(S.vec.len3(N[i]) - 1) < 1e-6);
  }
});

test('the track can be driven start to finish without a fall, upside down and through the air', () => {
  const r = S.createRace({ seed: 3, rivals: 0 });
  run(r, 120, S.autopilotInput, () => r.done);
  const p = r.player;
  assert.ok(p.finished, `player stuck at s=${p.s.toFixed(0)} in ${r.track.section(p.s).name}`);
  assert.equal(p.stats.falls, 0);
  assert.ok(p.stats.maxUpsideDown < -0.9, 'never went upside down');
  assert.ok(p.stats.airTime > 1.5, 'never flew');
  assert.ok(p.finishTime > 30 && p.finishTime < 70, `race took ${p.finishTime.toFixed(1)} s`);
});

test('the autopilot finishes a full race against five rivals in the top three', () => {
  for (const seed of [3, 4]) {
    const r = S.createRace({ seed });
    run(r, 120, S.autopilotInput, () => r.done);
    assert.ok(r.player.finished, `seed ${seed}: player stuck at s=${r.player.s.toFixed(0)}`);
    assert.ok(S.places(r).indexOf(r.player) < 3, `seed ${seed}: player finished ${S.places(r).indexOf(r.player) + 1}th`);
  }
});

test('every rival reaches the finish (they can fall, but they get back)', () => {
  for (const seed of [1, 2, 5]) {
    const r = S.createRace({ seed });
    run(r, 150, S.autopilotInput, () => r.cars.every((c) => c.finished));
    for (const c of r.cars) assert.ok(c.finished, `seed ${seed}: ${c.name} stuck at s=${c.s.toFixed(0)}`);
  }
});

test('the race is deterministic', () => {
  const a = S.createRace({ seed: 9 }), b = S.createRace({ seed: 9 });
  run(a, 20, S.autopilotInput); run(b, 20, S.autopilotInput);
  assert.deepEqual(a.cars.map((c) => [c.s, c.u]), b.cars.map((c) => [c.s, c.u]));
});

test('too slow in a loop: the car loses grip and falls, then respawns', () => {
  const r0 = solo(0, 0), loop = secS(r0, 'Big Loop');
  let top = loop.s0;
  while (r0.track.frame(top).N[1] > -0.2) top++;
  const r = solo(top - 15, 35);
  let fell = null;
  run(r, 4, () => ({ steer: 0 }), () => (fell = r.events.find((e) => e.type === 'out')));
  assert.equal(fell?.why, 'grip');
  const fellAt = r.player.s;
  run(r, 2);
  assert.ok(r.player.out === 0 && r.player.s < fellAt, 'did not respawn behind the fall');
  run(r, 6, () => ({ steer: 0 }), () => r.player.s > loop.s1);
  assert.equal(r.player.stats.falls, 1, 'the respawn speed does not carry through the loop');
});

test('fast through a loop: the road holds the car upside down', () => {
  const loop = secS(solo(0, 0), 'Big Loop');
  const r = solo(loop.s0 - 40, 92);
  run(r, 5, () => ({ steer: 0 }), () => r.player.s > loop.s1);
  assert.equal(r.player.stats.falls, 0);
  assert.ok(r.player.stats.maxUpsideDown < -0.95);
  assert.ok(r.player.vs > 70, 'lost too much speed climbing the loop');
});

test('a jump pad carries a fast car over the gap; a slow one falls in', () => {
  const gap = secS(solo(0, 0), 'First gap');
  const fast = solo(gap.s0 - 60, 92);
  run(fast, 4, () => ({ steer: 0 }), () => fast.player.s > gap.s1 + 20);
  assert.equal(fast.player.stats.falls, 0);
  const slow = solo(gap.s0 - 30, 30);
  let fell = null;
  run(slow, 4, () => ({ steer: 0 }), () => (fell = slow.events.find((e) => e.type === 'out')));
  assert.equal(fell?.why, 'gap');
});

test('ACTION: hop on the ground, barrel roll in the air, clean landing earns boost', () => {
  const r = solo(200, 80);
  r.player.boost = 0;
  S.stepRace(r, { action: true });
  assert.ok(r.player.air, 'no hop');
  run(r, 0.1);
  S.stepRace(r, { action: true, steer: 1 });
  run(r, 2, () => S.NO_INPUT, () => !r.player.air);
  assert.equal(r.player.stats.rolls, 1);
  assert.ok(r.player.boost > 0.15);
});

test('ACTION beside a rival is a side-slam that knocks it away and spins it', () => {
  const r = countdownDone(S.createRace({ seed: 1, rivals: 1 }));
  const [riv, p] = [r.cars.find((c) => !c.isPlayer), r.player];
  Object.assign(p, { s: 300, u: -2, vs: 80 });
  Object.assign(riv, { s: 300.5, u: 1.5, vs: 80 });
  riv.ai.aggro = 0;
  S.stepRace(r, { action: true });
  assert.ok(!p.air, 'hopped instead of slamming');
  run(r, 0.4, () => S.NO_INPUT, () => riv.spinT > 0);
  assert.ok(riv.spinT > 0, 'rival not spun');
  assert.ok(riv.ku > 30, 'rival not knocked sideways');
  assert.equal(p.stats.slams, 1);
});

test('slammed hard over the wall top or off the ribbon is a takedown', () => {
  const r = countdownDone(S.createRace({ seed: 1, rivals: 1 }));
  const [riv, p] = [r.cars.find((c) => !c.isPlayer), r.player];
  const rib = secS(r, 'Twisted Ribbon');
  Object.assign(p, { s: rib.s0 + 40, u: 2, vs: 80 });
  Object.assign(riv, { s: rib.s0 + 40.3, u: 5.5, vs: 80 });
  riv.ai.aggro = 0;
  S.stepRace(r, { action: true });
  run(r, 1.5, () => S.NO_INPUT, () => p.stats.takedowns > 0);
  assert.equal(p.stats.takedowns, 1);
  assert.equal(riv.stats.falls, 1);
});

test('fast cars ride the bowl walls; slow cars slide back down', () => {
  const bowl = secS(solo(0, 0), 'Candy Bowl');
  const s = bowl.s0 + 80;
  const fast = solo(s, 110, 17);
  run(fast, 0.6, () => ({ steer: 0 }));
  const slow = solo(s, 30, 17);
  let lowest = 99;
  run(slow, 1.5, () => ({ steer: 0 }), () => { lowest = Math.min(lowest, slow.player.u); return false; });
  assert.ok(fast.player.u > 14, `fast car slid to u=${fast.player.u.toFixed(1)}`);
  assert.ok(lowest < 13, `slow car stayed up at u=${lowest.toFixed(1)}`);
});

test('driving off the wall-less ribbon is a fall', () => {
  const rib = secS(solo(0, 0), 'Twisted Ribbon');
  const r = solo(rib.s0 + 20, 70);
  run(r, 3, () => ({ steer: 1 }), () => r.player.stats.falls > 0);
  assert.equal(r.player.stats.falls, 1);
});

console.log(failed ? `\n${failed} test(s) failed` : '\nall tests passed');
process.exit(failed ? 1 : 0);
