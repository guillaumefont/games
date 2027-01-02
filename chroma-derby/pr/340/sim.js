// Chroma Derby: the rules. Pure and deterministic (no DOM, no Math.random, fixed DT), so the
// same code runs in the browser and in the node tests.
//
// The unconventional physics, in one place:
// - Every car lives in TRACK SPACE: s (distance along the track), u (arc length across the
//   road's cross-section, walls included) and h (height above the surface). The road is a ribbon
//   swept along a 3D path that loops, twists and corkscrews; "down" for a car is always the road.
// - Grip is magnetic, but it needs speed: upside down (in a loop, a twist, a tube's ceiling) a
//   car slower than GRIP_MIN_SPEED lets go and falls into the sky.
// - World gravity still acts ALONG the road: climbing a loop bleeds speed, dives add it.
// - The road's edges curl up into walls you can ride if you are fast; slow cars slide back down.
//   Where the road has no walls (the twisted ribbon), its edge is a cliff.
// - In the air, the pull is back toward the road (not world down), so jumps follow the road.
// - Car-fu: a side-slam (dash sideways) or an aerial barrel roll that touches a rival knocks it
//   flying and spins it out; knocked over a wall or off an edge, it is a takedown.

export const DT = 1 / 120;

// cross-section: a flat floor of half width W, then walls curling up with radius RW
export const W = 11;
export const RW = 7;
export const HALF_PI = Math.PI / 2;

export const MAX_SPEED = 92;       // units/s on the flat (1 unit = 1 m, so x3.6 for km/h)
export const BOOST_SPEED = 34;     // extra top speed while boosting
const ACCEL = 55;
const COAST_DRAG = 12;
const BRAKE = 70;
const ROAD_GRAVITY = 32;           // world gravity projected on the road's direction
const AIR_PULL = 45;               // the road pulls airborne cars back to it
export const GRIP_MIN_SPEED = 42;  // below this, upside-down cars fall off
const WALL_SLIDE = 60;             // how hard walls push slow cars back to the floor
const EDGE_LAUNCH = 48;            // lateral speed that throws a car over the wall top
const JUMP_V = 16;
const ROLL_TIME = 0.45;            // seconds per aerial barrel roll
const SLAM_KICK = 38;
const HIT_KICK = 44;
const OUT_TIME = 1.6;              // seconds falling before a respawn
export const CAR_LEN = 4.6;
export const CAR_WID = 2.3;

// ---------- tiny vector helpers (arrays [x, y, z]) ----------
const v3 = (x = 0, y = 0, z = 0) => [x, y, z];
const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const scale = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const len3 = (a) => Math.hypot(a[0], a[1], a[2]);
const norm = (a) => { const l = len3(a) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };
const lerp3 = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
const clamp = (x, a, b) => (x < a ? a : x > b ? b : x);
export const vec = { v3, add, sub, scale, dot, cross, len3, norm, lerp3 };

export function mulberry32(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// ---------- the track ----------
const deg = Math.PI / 180;
const LOW = HALF_PI;        // ordinary walls: a quarter circle, vertical at the top
const BOWL = 0.95 * Math.PI; // walls that curl over your head
const TUBE = 0.97 * Math.PI; // almost a closed tube

// A list of sections, driven like a turtle: each one turns (yaw, + = right), pitches (+ = up) and
// rolls (+ = bank right) by a total angle spread smoothly over its length. `shift` slides the rest
// of the track sideways during the section so a loop doesn't run into itself.
export const TRACK_DEF = [
  { name: 'Start', len: 170, wall: LOW },
  { name: 'Sugar Sweep', len: 240, yaw: 90, roll: 24, wall: LOW, pads: [{ at: 0.55, type: 'boost', u0: -4, u1: 4 }] },
  { name: 'Kicker', len: 130, wall: LOW, pads: [{ at: 0.86, type: 'jump', len: 14 }] },
  { name: 'First gap', len: 52, gap: true, wall: LOW },
  { name: 'Landing', len: 110, wall: LOW },
  { name: 'Big Loop', len: 230, pitch: 360, shift: 58, wall: LOW },
  { name: 'Runout', len: 90, wall: LOW, pads: [{ at: 0.3, type: 'boost', u0: -9, u1: -3 }, { at: 0.3, type: 'boost', u0: 3, u1: 9 }] },
  { name: 'Walls fold away', len: 70, wall: 0 },
  { name: 'Twisted Ribbon', len: 290, roll: 360, wall: 0, aiHalfWidth: 6 },
  { name: 'Walls return', len: 70, wall: LOW },
  { name: 'Candy Bowl', len: 330, yaw: -150, wall: BOWL, posts: true, aiLanes: [-15, 15] },
  { name: 'Corkscrew Tube', len: 300, yaw: 60, roll: -360, wall: TUBE },
  { name: 'Rainbow Esses', len: 260, yaw: 75, roll: 32, wall: LOW, pads: [{ at: 0.5, type: 'boost', u0: 2, u1: 9 }] },
  { name: 'Rainbow Esses', len: 260, yaw: -75, roll: -32, wall: LOW, pads: [{ at: 0.5, type: 'boost', u0: -9, u1: -2 }] },
  { name: 'Dive', len: 90, pitch: -22, wall: LOW, pads: [{ at: 0.7, type: 'boost', u0: -6, u1: 6 }] },
  { name: 'Ramp', len: 100, pitch: 36, wall: LOW, pads: [{ at: 0.86, type: 'jump', len: 14 }] },
  { name: 'Sky gap', len: 62, gap: true, pitch: -14, wall: LOW },
  { name: 'Touchdown', len: 120, wall: LOW },
  { name: 'Walls fold away', len: 60, wall: 0 },
  { name: 'Ribbon Rapids', len: 250, roll: -360, yaw: 30, wall: 0, aiHalfWidth: 6 },
  { name: 'Walls return', len: 100, wall: LOW, pads: [{ at: 0.6, type: 'boost', u0: -9, u1: 9 }] },
  { name: 'Helix Loop', len: 250, pitch: 360, shift: -58, wall: LOW },
  { name: 'Home straight', len: 260, wall: LOW, pads: [{ at: 0.25, type: 'boost', u0: -4, u1: 4 }, { at: 0.55, type: 'boost', u0: -9, u1: -3 }, { at: 0.55, type: 'boost', u0: 3, u1: 9 }] },
];
export const FINISH_BACK = 70; // the finish line is this far before the end of the track

export function buildTrack(def = TRACK_DEF) {
  const n = Math.round(def.reduce((a, d) => a + d.len, 0));
  const P = [], T = [], N = [], R = [], theta = new Float32Array(n + 1), kappa = new Float32Array(n + 1);
  const gap = new Uint8Array(n + 1), sec = new Uint16Array(n + 1);
  let p = v3(0, 0, 0), t = v3(0, 0, 1), up = v3(0, 1, 0), r = cross(t, up); // r = right
  let offset = v3();
  let th = def[0].wall ?? LOW;
  const pads = [], posts = [], sections = [];
  let i = 0, s0 = 0;
  const push = () => {
    P[i] = add(p, offset); T[i] = t; N[i] = up; R[i] = r; theta[i] = th;
  };
  push();
  def.forEach((d, k) => {
    const L = Math.round(d.len);
    const th0 = th, th1 = d.wall ?? LOW, thLen = Math.min(60, L * 0.4);
    const shiftDir = r;
    sections.push({ ...d, s0, s1: s0 + L, index: k });
    for (let j = 0; j < L; j++) {
      const f = (j + 0.5) / L;
      const w = 1 - Math.cos(2 * Math.PI * f); // smooth rate, mean 1
      const yaw = ((d.yaw || 0) * deg / L) * w;
      const pitch = ((d.pitch || 0) * deg / L) * w;
      const roll = ((d.roll || 0) * deg / L) * w;
      if (d.shift) {
        const sm = (x) => x * x * (3 - 2 * x);
        offset = add(offset, scale(shiftDir, d.shift * (sm((j + 1) / L) - sm(j / L))));
      }
      p = add(p, t); // advance one unit along the current tangent
      // yaw about up (turn right toward r), pitch about r (nose toward up), roll about t
      if (yaw) { const c = Math.cos(yaw), sn = Math.sin(yaw); [t, r] = [add(scale(t, c), scale(r, sn)), sub(scale(r, c), scale(t, sn))]; }
      if (pitch) { const c = Math.cos(pitch), sn = Math.sin(pitch); [t, up] = [add(scale(t, c), scale(up, sn)), sub(scale(up, c), scale(t, sn))]; }
      if (roll) { const c = Math.cos(roll), sn = Math.sin(roll); [up, r] = [add(scale(up, c), scale(r, sn)), sub(scale(r, c), scale(up, sn))]; }
      // keep the frame orthonormal
      t = norm(t); r = norm(cross(t, up)); up = norm(cross(r, t));
      i++;
      th = j + 1 >= thLen ? th1 : th0 + (th1 - th0) * ((j + 1) / thLen);
      push();
      kappa[i] = yaw;
      sec[i] = k;
      if (d.gap) gap[i] = 1;
    }
    sec[s0] = sec[s0] || k;
    for (const pd of d.pads || []) {
      const len = pd.len || 10, sA = s0 + pd.at * L;
      pads.push({ type: pd.type, s0: sA, s1: sA + len, u0: pd.u0 ?? -W, u1: pd.u1 ?? W });
    }
    if (d.posts) {
      // candy posts across the floor: the way through is up the walls
      for (let ps = s0 + 50, m = 0; ps < s0 + L - 40; ps += 34, m++) {
        const lanes = m % 2 ? [-5.5, 5.5] : [0, -9, 9];
        for (const u of lanes) posts.push({ s: ps, u, r: 2.2 });
      }
    }
    s0 += L;
  });
  gap[0] = 0;
  const finishS = n - FINISH_BACK;
  const track = {
    length: n, P, T, N, R, theta, kappa, gap, sec, sections, pads, posts, finishS,
    frame(s) {
      s = clamp(s, 0, n - 1e-6);
      const a = Math.floor(s), b = Math.min(a + 1, n), f = s - a;
      return {
        P: lerp3(P[a], P[b], f), T: norm(lerp3(T[a], T[b], f)), N: norm(lerp3(N[a], N[b], f)),
        R: norm(lerp3(R[a], R[b], f)), theta: theta[a] + (theta[b] - theta[a]) * f,
        kappa: kappa[b], gap: gap[b] === 1, sec: sec[b],
      };
    },
    section(s) { return sections[sec[clamp(Math.floor(s), 0, n)]]; },
    isGap(s) { return gap[clamp(Math.round(s), 0, n)] === 1; },
  };
  return track;
}

// Where a point of the cross-section is: lateral u (arc length) -> local (x, y) and its normal.
export function profile(u, thetaMax) {
  const au = Math.abs(u), sg = u < 0 ? -1 : 1;
  if (au <= W) return { x: u, y: 0, nx: 0, ny: 1, a: 0, sg };
  const a = Math.min((au - W) / RW, Math.max(thetaMax, 0));
  return { x: sg * (W + RW * Math.sin(a)), y: RW * (1 - Math.cos(a)), nx: -sg * Math.sin(a), ny: Math.cos(a), a, sg };
}
export const uMax = (thetaMax) => W + RW * Math.max(thetaMax, 0);

// world point of track coordinates (s, u, h)
export function trackPoint(track, s, u, h = 0) {
  const f = track.frame(s);
  const p = profile(u, f.theta);
  const up = add(scale(f.R, p.nx), scale(f.N, p.ny));
  const pos = add(add(add(f.P, scale(f.R, p.x)), scale(f.N, p.y)), scale(up, h));
  const lat = add(scale(f.R, Math.cos(p.a)), scale(f.N, p.sg * Math.sin(p.a)));
  return { pos, up, fwd: f.T, right: lat, frame: f, prof: p };
}

// ---------- cars ----------
export const RIVALS = [
  { name: 'Volt Viper', color: 0x2ee6d6, accent: 0x1b1f3b, skill: 0.97, aggro: 0.7 },
  { name: 'Bubblegum Bolt', color: 0xff5fa2, accent: 0xfff3b0, skill: 0.955, aggro: 0.25 },
  { name: 'Tangerine Tank', color: 0xff8a1f, accent: 0x2b2b2b, skill: 0.94, aggro: 0.95 },
  { name: 'Grape Comet', color: 0x8a5cff, accent: 0xd8ff3e, skill: 0.95, aggro: 0.45 },
  { name: 'Lime Lancer', color: 0x9dff3e, accent: 0x262a8a, skill: 0.935, aggro: 0.6 },
];
export const PLAYER_LOOK = { name: 'You', color: 0xffffff, accent: 0xff2e63 };

function newCar(id, look, s, u, isPlayer) {
  return {
    id, name: look.name, color: look.color, accent: look.accent, isPlayer,
    s, u, h: 0, vs: 0, vu: 0, ku: 0, vh: 0, air: false,
    roll: 0, rollQueue: 0, rollDir: 1, rollsThisJump: 0, airTime: 0,
    yaw: 0, spinT: 0, slamT: 0, slamDir: 0, slamCd: 0,
    boost: 0.25, boosting: false, padBoostT: 0,
    out: 0, wp: null, wv: null, lastSafeS: s, invuln: 0,
    hitBy: -1, hitT: 0, wallT: 0,
    finished: false, finishTime: 0,
    stats: { falls: 0, takedowns: 0, rolls: 0, slams: 0, maxUpsideDown: 0, airTime: 0, wallTime: 0 },
    ai: isPlayer ? null : { lane: u, laneT: 0, side: u < 0 ? -1 : 1, skill: look.skill, aggro: look.aggro, slamWait: 1 },
  };
}

export function createRace({ seed = 1, rivals = RIVALS.length, countdown = 3 } = {}) {
  const track = buildTrack();
  const cars = [];
  const grid = [[30, -6], [30, 0], [30, 6], [20, -6], [20, 0], [20, 6]];
  const looks = RIVALS.slice(0, rivals);
  // the player starts mid-pack in the back row
  const order = [...looks.slice(0, 3), null, ...looks.slice(3)];
  order.slice(0, rivals + 1).forEach((look, k) => {
    const [s, u] = grid[k];
    cars.push(newCar(k, look || PLAYER_LOOK, s, u, !look));
  });
  return { track, cars, player: cars.find((c) => c.isPlayer), t: 0, countdown, events: [], rng: mulberry32(seed), done: false };
}

// The player has very few controls: steer, one ACTION button and BOOST (the car accelerates by
// itself; brake is optional). ACTION does the right stunt for the moment:
//   in the air          -> a barrel roll (toward the way you steer)
//   a rival beside you  -> a side-slam into it
//   otherwise           -> a hop
export const NO_INPUT = { steer: 0, brake: false, action: false, boost: false };

export function slamTarget(race, c) {
  let best = null, bd = 1e9;
  for (const o of race.cars) {
    if (o === c || o.out > 0 || Math.abs(o.h - c.h) > 2) continue;
    const ds = o.s - c.s, du = o.u - c.u;
    if (Math.abs(ds) < 5 && Math.abs(du) > 0.8 && Math.abs(du) < 7 && Math.abs(du) < bd) { best = o; bd = Math.abs(du); }
  }
  return best;
}

export function playerToCarInput(race, c, p) {
  const inp = { throttle: !p.brake, brake: !!p.brake, steer: p.steer || 0, jump: false, slam: 0, boost: !!p.boost };
  if (p.action) {
    if (c.air) inp.slam = (p.steer || 0) < -0.2 ? -1 : (p.steer || 0) > 0.2 ? 1 : (c.rollQueue > 0 ? c.rollDir : 1);
    else {
      const t = slamTarget(race, c);
      if (t && c.slamCd <= 0) inp.slam = t.u > c.u ? 1 : -1;
      else inp.jump = true;
    }
  }
  return inp;
}

export function stepRace(race, playerInput = NO_INPUT) {
  race.events.length = 0;
  if (race.countdown > 0) { race.countdown = Math.max(0, race.countdown - DT); return; }
  race.t += DT;
  for (const c of race.cars) {
    const inp = c.isPlayer ? (c.finished ? coastInput(race, c) : playerToCarInput(race, c, playerInput)) : aiInput(race, c);
    stepCar(race, c, inp);
  }
  collide(race);
  if (race.player.finished) race.done = true;
}

function coastInput(race, c) {
  const i = aiInput(race, c, true);
  i.throttle = c.vs < 40; i.boost = false; i.slam = 0;
  return i;
}

function emit(race, type, car, extra = {}) { race.events.push({ type, car: car.id, ...extra }); }

function goOut(race, c, why) {
  const tp = trackPoint(race.track, c.s, c.u, c.h);
  c.wp = tp.pos;
  c.wv = add(add(scale(tp.fwd, c.vs), scale(tp.right, c.vu + c.ku)), scale(tp.up, c.vh));
  c.out = OUT_TIME;
  c.stats.falls++;
  emit(race, 'out', c, { why });
  if (c.hitT > 0 && c.hitBy >= 0) {
    const att = race.cars[c.hitBy];
    att.stats.takedowns++;
    att.boost = Math.min(1, att.boost + 0.3);
    emit(race, 'takedown', att, { victim: c.id });
  }
}

function respawn(race, c) {
  let s = Math.max(5, c.lastSafeS - 60);
  while (s > 5 && race.track.isGap(s)) s -= 5;
  // back at full speed with a little kick, so the next loop or gap can be made
  Object.assign(c, { s, u: 0, h: 0, vs: MAX_SPEED, padBoostT: 1.5, vu: 0, ku: 0, vh: 0, air: false, roll: 0, rollQueue: 0, yaw: 0, spinT: 0, slamT: 0, out: 0, invuln: 2, hitBy: -1, hitT: 0 });
  emit(race, 'respawn', c);
}

export function stepCar(race, c, inp) {
  const tr = race.track;
  c.invuln = Math.max(0, c.invuln - DT);
  c.hitT = Math.max(0, c.hitT - DT);
  c.slamT = Math.max(0, c.slamT - DT);
  c.slamCd = Math.max(0, c.slamCd - DT);
  c.padBoostT = Math.max(0, c.padBoostT - DT);

  if (c.out > 0) {
    c.wv = add(c.wv, [0, -30 * DT, 0]);
    c.wp = add(c.wp, scale(c.wv, DT));
    c.out -= DT;
    if (c.out <= 0) respawn(race, c);
    return;
  }

  const f = tr.frame(c.s);
  const prof = profile(c.u, f.theta);
  const upW = add(scale(f.R, prof.nx), scale(f.N, prof.ny)); // the surface normal in the world
  const spun = c.spinT > 0;

  // ---- speed along the road ----
  const top = MAX_SPEED * (c.ai ? c.ai.skillNow ?? c.ai.skill : 1) + (c.boosting ? BOOST_SPEED : 0) + (c.padBoostT > 0 ? 20 : 0);
  c.boosting = !!inp.boost && c.boost > 0 && !spun;
  if (c.boosting) { c.boost = Math.max(0, c.boost - 0.33 * DT); c.vs += 28 * DT; }
  if (spun) {
    c.vs *= 1 - 0.7 * DT;
  } else if (inp.brake) {
    c.vs -= BRAKE * DT;
  } else if (inp.throttle) {
    if (c.vs < top) c.vs += ACCEL * (1 - c.vs / top) * DT + (c.vs < 10 ? 10 * DT : 0);
  } else {
    c.vs -= COAST_DRAG * DT;
  }
  if (c.vs > top) c.vs -= (c.vs - top) * 0.6 * DT;
  if (!c.air) c.vs -= ROAD_GRAVITY * f.T[1] * DT;
  c.vs = Math.max(0, c.vs);

  // ---- across the road ----
  const steer = clamp(inp.steer || 0, -1, 1) * (spun ? 0.5 : 1); // half grip while spinning: counter-steer!
  if (!c.air) {
    const latMax = 26 + c.vs * 0.1;
    c.vu += (steer * latMax - c.vu) * Math.min(1, 7 * DT);
    // corners throw you outward (less so where the road is banked into the turn)
    c.ku -= f.kappa * c.vs * c.vs * 0.28 * DT * Math.max(0, f.N[1]);
    if (prof.a > 0) {
      // walls: magnetic, but slow cars slide back down
      const slip = clamp(1 - (c.vs - 45) / 45, 0.12, 1);
      c.ku -= prof.sg * WALL_SLIDE * Math.sin(Math.min(prof.a, HALF_PI)) * slip * DT;
      if (prof.a > 0.5) { c.wallT += DT; c.stats.wallTime += DT; c.boost = Math.min(1, c.boost + 0.06 * DT); }
    } else c.wallT = 0;
    if (c.wallT > 0.8 && c.wallT - DT <= 0.8) emit(race, 'wallride', c);
  } else {
    c.vu *= 1 - 0.5 * DT;
  }
  c.ku *= Math.exp(-2.6 * DT);

  // ---- slams and jumps ----
  if (inp.slam && !spun) {
    if (c.air) {
      // barrel roll: a spinning car in the air is a weapon
      if (c.rollQueue < 2 * Math.PI * 2) {
        if (c.rollQueue <= 0) c.rollDir = inp.slam;
        c.rollQueue += 2 * Math.PI;
      }
    } else if (c.slamCd <= 0) {
      c.ku += inp.slam * SLAM_KICK;
      c.slamT = 0.32; c.slamDir = inp.slam; c.slamCd = 0.9;
      emit(race, 'slamstart', c);
    }
  }
  if (inp.jump && !c.air && !spun) { c.air = true; c.vh = JUMP_V; c.rollsThisJump = 0; c.airTime = 0; emit(race, 'jump', c); }

  // pads
  if (!c.air) {
    for (const p of tr.pads) {
      if (c.s >= p.s0 && c.s <= p.s1 && c.u >= p.u0 - 1 && c.u <= p.u1 + 1) {
        if (p.type === 'jump') { c.air = true; c.vh = 19 + c.vs * 0.07; c.rollsThisJump = 0; c.airTime = 0; emit(race, 'launch', c); }
        else if (c.padBoostT <= 0.5) { c.vs = Math.min(c.vs + 22, MAX_SPEED + BOOST_SPEED + 20); c.padBoostT = 1.2; emit(race, 'pad', c); }
      }
    }
  }

  // ---- integrate ----
  c.s += c.vs * DT;
  c.u += (c.vu + c.ku) * DT;

  if (c.air) {
    c.airTime += DT; c.stats.airTime += DT;
    c.h += c.vh * DT;
    c.vh -= AIR_PULL * DT;
    if (c.rollQueue > 0) {
      const d = Math.min(c.rollQueue, (2 * Math.PI / ROLL_TIME) * DT);
      const before = Math.floor(Math.abs(c.roll) / (2 * Math.PI) + 1e-6);
      c.roll += c.rollDir * d; c.rollQueue -= d;
      if (Math.floor(Math.abs(c.roll) / (2 * Math.PI) + 1e-6) > before) c.rollsThisJump++;
    }
    if (c.h <= 0) land(race, c);
  } else if (tr.isGap(c.s)) {
    goOut(race, c, 'gap');
    return;
  }

  // ---- the edges ----
  const f2 = tr.frame(c.s);
  const um = uMax(f2.theta);
  if (Math.abs(c.u) > um) {
    const lat = c.vu + c.ku;
    if (f2.theta < 0.3 && !c.air) { goOut(race, c, 'edge'); return; }
    if (!c.air && Math.abs(lat) > EDGE_LAUNCH && c.invuln <= 0) { goOut(race, c, 'over'); return; }
    if (!c.air || f2.theta >= 0.3) {
      c.u = Math.sign(c.u) * um;
      c.ku = -lat * 0.35; c.vu = 0;
    } else if (Math.abs(c.u) > um + 3) { goOut(race, c, 'edge'); return; }
  }

  // ---- grip: upside down needs speed ----
  const prof2 = profile(c.u, f2.theta);
  const upY = f2.R[1] * prof2.nx + f2.N[1] * prof2.ny;
  if (!c.air && upY < -0.25 && c.vs < GRIP_MIN_SPEED) { goOut(race, c, 'grip'); return; }
  // stalled on a steep climb (or a wall): nothing holds a stopped car
  if (!c.air && !c.finished && upY < 0.4 && c.vs < 6) { goOut(race, c, 'grip'); return; }
  if (!c.air && upY < c.stats.maxUpsideDown) c.stats.maxUpsideDown = upY;

  // posts
  for (const p of tr.posts) {
    if (Math.abs(p.s - c.s) < p.r + CAR_LEN / 2 && Math.abs(p.u - c.u) < p.r + CAR_WID / 2 && c.h < 3 && c.spinT <= 0 && c.invuln <= 0) {
      c.spinT = 0.8; c.vs *= 0.5; c.ku += (c.u >= p.u ? 1 : -1) * 18;
      emit(race, 'crash', c, { why: 'post' });
    }
  }

  if (c.spinT > 0) { c.spinT -= DT; c.yaw += 13 * DT; if (c.spinT <= 0) c.yaw = 0; }
  else c.yaw += (c.slamT > 0 ? -c.slamDir * 0.35 - c.yaw : -c.yaw) * Math.min(1, 10 * DT);

  if (!c.air && !c.out && c.spinT <= 0 && !tr.isGap(c.s + 5)) c.lastSafeS = c.s;

  if (!c.finished && c.s >= tr.finishS) {
    c.finished = true; c.finishTime = race.t;
    emit(race, 'finish', c);
  }
  if (c.s >= tr.length - 4) { c.s = tr.length - 4; c.vs = 0; }
}

function land(race, c) {
  c.h = 0; c.vh = 0; c.air = false;
  if (race.track.isGap(c.s)) { goOut(race, c, 'gap'); return; }
  const left = c.rollQueue;
  c.rollQueue = 0;
  const off = Math.abs(c.roll % (2 * Math.PI));
  const misaligned = Math.min(off, 2 * Math.PI - off) > 0.9 || left > 0.9;
  if (misaligned) {
    c.spinT = 1.0; c.vs *= 0.55;
    emit(race, 'crash', c, { why: 'landing' });
  } else if (c.rollsThisJump > 0) {
    c.stats.rolls += c.rollsThisJump;
    c.boost = Math.min(1, c.boost + 0.18 * c.rollsThisJump);
    emit(race, 'rolls', c, { n: c.rollsThisJump });
  } else if (c.airTime > 0.6) {
    c.boost = Math.min(1, c.boost + 0.06);
  }
  c.roll = 0;
  c.rollsThisJump = 0;
}

// ---------- car vs car ----------
function rolling(c) { return c.air && c.rollQueue > 0; }

function hit(race, att, vic, dir) {
  if (vic.invuln > 0 || vic.out > 0) return;
  vic.ku += dir * HIT_KICK; vic.vu = 0;
  vic.spinT = 0.9; vic.vs *= 0.8;
  vic.hitBy = att.id; vic.hitT = 2.5;
  att.ku = -dir * 6; att.slamT = 0;
  att.boost = Math.min(1, att.boost + 0.15);
  att.stats.slams++;
  emit(race, 'slam', att, { victim: vic.id });
}

function collide(race) {
  const cs = race.cars;
  for (let i = 0; i < cs.length; i++) {
    const a = cs[i];
    if (a.out > 0) continue;
    for (let j = i + 1; j < cs.length; j++) {
      const b = cs[j];
      if (b.out > 0 || Math.abs(a.h - b.h) > 2.5) continue;
      const ds = b.s - a.s, du = b.u - a.u;
      const nx = ds / CAR_LEN, ny = du / CAR_WID;
      if (nx * nx + ny * ny >= 1) continue;
      if (Math.abs(nx) > Math.abs(ny)) {
        // nose to tail: push apart, the rear car gives speed to the front one (bump drafting)
        const [front, back] = ds > 0 ? [b, a] : [a, b];
        const over = CAR_LEN * (1 - Math.abs(nx));
        front.s += over / 2; back.s -= over / 2;
        if (rolling(back) && !rolling(front)) hit(race, back, front, front.u >= back.u ? 1 : -1);
        if (back.vs > front.vs) { const dv = back.vs - front.vs; back.vs -= dv * 0.6; front.vs += dv * 0.45; }
      } else {
        const sg = du >= 0 ? 1 : -1; // b is on a's right when sg = 1
        const over = CAR_WID * (1 - Math.abs(ny));
        a.u -= sg * over / 2; b.u += sg * over / 2;
        const atkA = (a.slamT > 0 && a.slamDir === sg) || rolling(a);
        const atkB = (b.slamT > 0 && b.slamDir === -sg) || rolling(b);
        if (atkA && !atkB) hit(race, a, b, sg);
        else if (atkB && !atkA) hit(race, b, a, -sg);
        else {
          const rel = (a.ku + a.vu) - (b.ku + b.vu);
          const push = Math.max(0, rel * sg) * 0.5 + 6;
          a.ku -= sg * push; b.ku += sg * push;
          emit(race, 'bump', a, { other: b.id });
        }
      }
    }
  }
}

// ---------- drivers ----------
export function aiInput(race, c, autopilot = false) {
  const tr = race.track, rng = race.rng, ai = c.ai || (c.ai = { lane: 0, laneT: 0, side: 1, skill: 1, aggro: 0, slamWait: 1, auto: true });
  const inp = { throttle: true, brake: false, steer: 0, jump: false, slam: 0, boost: false };
  ai.laneT -= DT; ai.slamWait -= DT;
  if (ai.laneT <= 0) { ai.lane = (rng() * 2 - 1) * 7; ai.laneT = 2 + rng() * 3; if (rng() < 0.3) ai.side = -ai.side; }
  // rubber band: rivals far behind the player push a little harder, far ahead ease off
  if (!c.isPlayer) {
    const gap = race.player.s - c.s;
    ai.skillNow = ai.skill + clamp(gap / 600, -0.06, 0.025);
  }
  let lane = ai.lane;
  const ahead = tr.section(c.s + 25);
  if (ahead.aiLanes) lane = ahead.aiLanes[ai.side < 0 ? 0 : ahead.aiLanes.length - 1];
  const hw = Math.min(tr.section(c.s).aiHalfWidth ?? 99, ahead.aiHalfWidth ?? 99);
  lane = clamp(lane, -hw, hw);
  // dodge posts
  for (const p of tr.posts) {
    if (p.s > c.s && p.s < c.s + 45 && Math.abs(p.u - lane) < p.r + 2.6) lane = p.u + (lane >= p.u ? 1 : -1) * (p.r + 4);
  }
  // look for a rival to slam, or someone to steer around
  let target = null;
  for (const o of race.cars) {
    if (o === c || o.out > 0) continue;
    const ds = o.s - c.s, du = o.u - c.u;
    if (Math.abs(ds) < 3.2 && Math.abs(du) < 5 && Math.abs(du) > 1.2) target = o;
    else if (ds > 3 && ds < 18 && Math.abs(du) < 2.6 && o.vs < c.vs - 2) lane = o.u + (du > 0 ? -4 : 4);
  }
  const edge = uMax(tr.frame(c.s + 15).theta) - 2;
  lane = clamp(lane, -edge, edge);
  inp.steer = clamp((lane - c.u) / 4, -1, 1);
  if (target && ai.slamWait <= 0 && !c.air && target.invuln <= 0) {
    ai.slamWait = 1.6;
    if (rng() < (autopilot ? 0.8 : ai.aggro * 0.7)) inp.slam = target.u > c.u ? 1 : -1;
  }
  // grip safety: before a loop, make sure there is speed
  const f = tr.frame(c.s + 30);
  inp.boost = c.boost > 0.35 && (f.T[1] > 0.3 || (c.boost > 0.8 && rng() < 0.02) || c.boosting && c.boost > 0.1);
  if (c.air && c.h > 4 && c.vh > 0 && c.rollQueue <= 0 && !autopilot && rng() < 0.02) inp.slam = rng() < 0.5 ? -1 : 1;
  if (c.air && autopilot && c.vh > 6 && c.rollQueue <= 0 && c.rollsThisJump === 0) inp.slam = 1;
  return inp;
}

export function places(race) {
  return [...race.cars].sort((a, b) => {
    if (a.finished && b.finished) return a.finishTime - b.finishTime;
    if (a.finished !== b.finished) return a.finished ? -1 : 1;
    return b.s - a.s;
  });
}

// The player's car driven by the rivals' brain (attract mode and tests), as player-style input.
export function autopilotInput(race, c = race.player) {
  const i = aiInput(race, c, true);
  return { steer: i.steer, brake: false, action: i.slam !== 0, boost: i.boost };
}
