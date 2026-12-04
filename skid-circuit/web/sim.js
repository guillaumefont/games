// Skid Circuit: the simulation (tracks, car physics, AI, laps). No DOM here, so the
// headless test (tests/sim_test.mjs) runs exactly the code the game runs.
// Units: metres, seconds, kilograms, radians. World axes are screen axes (y points down),
// so a positive heading change turns the car clockwise on screen (to its right).

export const G = 9.81;

// ---------------------------------------------------------------------------------------
// Tracks: control points of a closed centreline (metres), driven in point order.
// width: road width. runoff: grass between the kerb and the tyre wall.
export const TRACKS = [
  {
    id: 'harbour', name: 'Harbour Loop', blurb: 'Flowing, fast sweepers', laps: 3,
    width: 15, runoff: 10, grass: '#7fae5b', theme: 'harbour',
    points: [
      [0, 0], [120, -6], [210, 8], [262, 58], [268, 132], [226, 190], [150, 205],
      [96, 248], [50, 318], [-30, 336], [-104, 300], [-130, 226], [-106, 160],
      [-136, 96], [-120, 30], [-70, 4],
    ],
  },
  {
    id: 'pines', name: 'Pine Hairpins', blurb: 'Tight and technical, drift heaven', laps: 3,
    width: 14, runoff: 9, grass: '#6f9e57', theme: 'pines',
    points: [
      [0, 0], [96, 0], [150, 22], [166, 76], [132, 116], [76, 122], [56, 164],
      [92, 210], [168, 212], [222, 180], [262, 214], [256, 286], [190, 318],
      [80, 322], [-10, 300], [-60, 250], [-36, 196], [-82, 150], [-112, 96],
      [-96, 34], [-54, 6],
    ],
  },
  {
    id: 'mile', name: 'Desert Mile', blurb: 'Long straight, heavy braking', laps: 3,
    width: 16, runoff: 12, grass: '#d8c08a', theme: 'desert',
    points: [
      [0, 0], [200, 0], [380, 0], [450, 30], [470, 100], [430, 160], [360, 166],
      [316, 204], [300, 268], [236, 300], [170, 270], [150, 210], [96, 186],
      [30, 214], [-40, 250], [-110, 226], [-140, 150], [-120, 70], [-70, 14],
    ],
  },
];

// Centripetal Catmull-Rom through closed control points, resampled every `ds` metres.
export function buildTrack(def, ds = 2) {
  const P = def.points;
  const n = P.length;
  const dense = [];
  const seg = 48;
  for (let i = 0; i < n; i++) {
    const p0 = P[(i - 1 + n) % n], p1 = P[i], p2 = P[(i + 1) % n], p3 = P[(i + 2) % n];
    const tj = (a, b) => Math.pow(Math.hypot(b[0] - a[0], b[1] - a[1]), 0.5) || 1e-4;
    const t0 = 0, t1 = t0 + tj(p0, p1), t2 = t1 + tj(p1, p2), t3 = t2 + tj(p2, p3);
    for (let k = 0; k < seg; k++) {
      const t = t1 + (t2 - t1) * (k / seg);
      const L = (pa, pb, ta, tb) => [
        ((tb - t) * pa[0] + (t - ta) * pb[0]) / (tb - ta),
        ((tb - t) * pa[1] + (t - ta) * pb[1]) / (tb - ta),
      ];
      const A1 = L(p0, p1, t0, t1), A2 = L(p1, p2, t1, t2), A3 = L(p2, p3, t2, t3);
      const B1 = L(A1, A2, t0, t2), B2 = L(A2, A3, t1, t3);
      dense.push(L(B1, B2, t1, t2));
    }
  }
  // cumulative length, then uniform resample
  const cum = [0];
  for (let i = 1; i <= dense.length; i++) {
    const a = dense[i - 1], b = dense[i % dense.length];
    cum.push(cum[i - 1] + Math.hypot(b[0] - a[0], b[1] - a[1]));
  }
  const length = cum[cum.length - 1];
  const N = Math.round(length / ds);
  const step = length / N;
  const x = new Float64Array(N), y = new Float64Array(N);
  let j = 0;
  for (let i = 0; i < N; i++) {
    const s = i * step;
    while (cum[j + 1] < s) j++;
    const a = dense[j], b = dense[(j + 1) % dense.length];
    const f = (s - cum[j]) / (cum[j + 1] - cum[j] || 1);
    x[i] = a[0] + (b[0] - a[0]) * f;
    y[i] = a[1] + (b[1] - a[1]) * f;
  }
  const tx = new Float64Array(N), ty = new Float64Array(N), nx = new Float64Array(N), ny = new Float64Array(N);
  for (let i = 0; i < N; i++) {
    const a = (i - 1 + N) % N, b = (i + 1) % N;
    const dx = x[b] - x[a], dy = y[b] - y[a], l = Math.hypot(dx, dy);
    tx[i] = dx / l; ty[i] = dy / l;
    nx[i] = -ty[i]; ny[i] = tx[i]; // normal points to the driver's right
  }
  const track = {
    def, N, ds: step, length, x, y, tx, ty, nx, ny,
    width: def.width, half: def.width / 2, runoff: def.runoff,
    wall: def.width / 2 + 1.4 + def.runoff,
  };
  track.curv = curvature(x, y, N, step, 4);
  buildRacingLine(track);
  return track;
}

function curvature(x, y, N, ds, win) {
  const k = new Float64Array(N);
  for (let i = 0; i < N; i++) {
    const a = (i - win + N) % N, b = (i + win) % N;
    const h1 = Math.atan2(y[i] - y[a], x[i] - x[a]);
    const h2 = Math.atan2(y[b] - y[i], x[b] - x[i]);
    let d = h2 - h1;
    while (d > Math.PI) d -= 2 * Math.PI;
    while (d < -Math.PI) d += 2 * Math.PI;
    k[i] = d / (win * ds);
  }
  return k;
}

// Racing line: an elastic band inside the road, relaxed towards low curvature.
function buildRacingLine(t) {
  const { N, x, y, nx, ny } = t;
  const lim = t.half - 2.2;
  const d = new Float64Array(N);
  const span = 7;
  for (let it = 0; it < 600; it++) {
    for (let i = 0; i < N; i++) {
      const a = (i - span + N) % N, b = (i + span) % N;
      const ax = x[a] + nx[a] * d[a], ay = y[a] + ny[a] * d[a];
      const bx = x[b] + nx[b] * d[b], by = y[b] + ny[b] * d[b];
      const mx = (ax + bx) / 2 - x[i], my = (ay + by) / 2 - y[i];
      const target = mx * nx[i] + my * ny[i];
      d[i] = Math.max(-lim, Math.min(lim, d[i] + (target - d[i]) * 0.5));
    }
  }
  // light smoothing of the offsets
  const sm = new Float64Array(N);
  for (let i = 0; i < N; i++) {
    let s = 0;
    for (let k = -3; k <= 3; k++) s += d[(i + k + N) % N];
    sm[i] = s / 7;
  }
  t.lineD = sm;
  t.lx = new Float64Array(N); t.ly = new Float64Array(N);
  for (let i = 0; i < N; i++) { t.lx[i] = x[i] + nx[i] * sm[i]; t.ly[i] = y[i] + ny[i] * sm[i]; }
  t.lineCurv = curvature(t.lx, t.ly, N, t.ds, 5);
}

// Speed the AI aims for at each sample, for a given grip (mu) and braking (m/s^2).
export function speedProfile(t, mu, brake, vmax) {
  const N = t.N;
  const v = new Float64Array(N);
  for (let i = 0; i < N; i++) {
    const k = Math.abs(t.lineCurv[i]);
    v[i] = Math.min(vmax, k > 1e-5 ? Math.sqrt(mu * G / k) : vmax);
  }
  for (let pass = 0; pass < 3; pass++) {
    for (let i = N - 1; i >= 0; i--) {
      const nxt = v[(i + 1) % N];
      v[i] = Math.min(v[i], Math.sqrt(nxt * nxt + 2 * brake * t.ds));
    }
  }
  return v;
}

// Nearest centreline sample to (px, py), searching around `hint`.
export function locate(t, px, py, hint = -1, window = 40) {
  const { N, x, y } = t;
  let best = -1, bd = Infinity;
  const scan = (i) => {
    const dx = px - x[i], dy = py - y[i], d2 = dx * dx + dy * dy;
    if (d2 < bd) { bd = d2; best = i; }
  };
  if (hint >= 0) for (let k = -window; k <= window; k++) scan((hint + k + N) % N);
  if (hint < 0 || bd > 30 * 30) { for (let i = 0; i < N; i++) scan(i); }
  // project onto the segment either side of the best sample for a smooth progress value
  const i = best;
  const off = (px - x[i]) * t.nx[i] + (py - y[i]) * t.ny[i];
  const along = (px - x[i]) * t.tx[i] + (py - y[i]) * t.ty[i];
  return { i, off, along, dist: Math.sqrt(bd) };
}

// ---------------------------------------------------------------------------------------
// Car handling. A bicycle model with saturating tyres, a friction circle at the driven rear
// axle (throttle steals rear grip: power oversteer) and a handbrake that drops rear grip.
export const DEFAULT_TUNING = {
  grip: 1.55,        // asphalt friction coefficient
  rearGrip: 1.12,    // rear grip multiplier (lower: tail happier)
  handbrake: 0.42,   // rear grip while the handbrake is held
  power: 1.0,        // engine force multiplier
  steer: 1.0,        // steering lock multiplier
  powerSlide: 0.55,  // how much throttle eats rear lateral grip
  falloff: 0.16,     // grip lost past the tyre's peak (the drift "breakaway")
  assist: 0.5,       // countersteer help when sliding (0 = none)
  spinGuard: 1,      // damps yaw past ~35 degrees of slide (0 = free to spin)
  driftBoost: 1,     // 1: a drift chain gives a speed boost on exit
  easyDrift: 0.6,    // full lock held at speed loosens the rear by itself (0 = off): drift with no extra button
};

export const CAR = {
  mass: 1150, inertia: 1700, a: 1.2, b: 1.35, // cg to front / rear axle
  length: 4.3, widthM: 1.9,
  engine: 9200, topPower: 520000 / 3.6, // engine force cap (N), power (W)
  drag: 0.42, roll: 12, brake: 15500, reverse: 4200,
  maxSteer: 0.62, peakSlip: 0.16,
};

export function makeCar(opts = {}) {
  return {
    x: 0, y: 0, h: 0, vx: 0, vy: 0, r: 0,
    steer: 0, throttle: 0, brake: 0, handbrake: 0,
    in: { steer: 0, throttle: 0, brake: 0, handbrake: 0 },
    color: opts.color || '#e4572e', name: opts.name || 'Car', ai: opts.ai || null,
    isPlayer: !!opts.isPlayer,
    // tyre state, read by the renderer and the audio
    slipF: 0, slipR: 0, skid: 0, surface: 'road', bodySlip: 0, wheelspin: 0,
    // race state
    idx: 0, off: 0, lap: 0, maxIdxLap: 0, halfway: false, finished: false, finishTime: 0,
    lapStart: 0, lastLap: 0, bestLap: 0, lapTimes: [], place: 0,
    lockT: 0, drift: 0, driftTime: 0, boost: 0, boostPower: 0, hit: 0, stuck: 0, reverseT: 0,
  };
}

const sat = (alpha, peak, falloff) => {
  const x = Math.abs(alpha) / peak;
  const f = x <= 1 ? Math.sin(x * Math.PI / 2) : 1 - falloff * Math.min(1, (x - 1) / 2.5);
  return Math.sign(alpha) * f;
};

// One physics step for one car. `tun` is the tuning, `track` gives the surface.
export function stepCar(c, dt, tun, track) {
  const P = CAR;
  const ch = Math.cos(c.h), sh = Math.sin(c.h);
  let u = c.vx * ch + c.vy * sh;      // forward speed
  let w = -c.vx * sh + c.vy * ch;     // rightward speed
  const speed = Math.hypot(u, w);

  // surface
  const loc = locate(track, c.x, c.y, c.idx, 20);
  c.idx = loc.i; c.off = loc.off;
  const ao = Math.abs(loc.off);
  let mu = tun.grip, extraDrag = 0;
  if (ao <= track.half) c.surface = 'road';
  else if (ao <= track.half + 1.4) { c.surface = 'kerb'; mu *= 0.92; }
  else { c.surface = 'grass'; mu *= 0.55; extraDrag = 2.2; }

  // inputs: steering eases in, and its lock shrinks with speed
  const lock = P.maxSteer * tun.steer / (1 + Math.max(0, u) / 30);
  let target = c.in.steer * lock;
  // countersteer assist: lean the front wheels into the slide
  if (tun.assist > 0 && speed > 4 && u > 0) {
    const beta = Math.atan2(w, Math.abs(u));
    target += beta * tun.assist * (1 - Math.abs(c.in.steer) * 0.5);
  }
  target = Math.max(-P.maxSteer, Math.min(P.maxSteer, target));
  const rate = 4.2;
  c.steer += Math.max(-rate * dt, Math.min(rate * dt, target - c.steer));
  c.throttle = c.in.throttle; c.brake = c.in.brake; c.handbrake = c.in.handbrake;

  const L = P.a + P.b;
  const Nf = P.mass * G * P.b / L, Nr = P.mass * G * P.a / L;
  const d = c.steer;

  // longitudinal: engine at the rear, brakes on both, reverse when stopped and braking
  let Fdrive = 0, Fbrake = 0;
  const boostF = c.boost > 0 ? 5200 * c.boostPower : 0;
  if (c.throttle > 0) {
    const fp = Math.min(P.engine * tun.power, P.topPower * tun.power / Math.max(4, u));
    Fdrive = c.throttle * fp + boostF;
  } else if (boostF) Fdrive = boostF;
  if (c.brake > 0) {
    if (u > 1.0) Fbrake = -c.brake * P.brake;
    else Fdrive = -c.brake * P.reverse;
  }
  if (c.handbrake > 0 && u > 0.5) Fbrake -= 3800 * c.handbrake;

  // front tyre
  const vfx = u, vfy = w + P.a * c.r;
  const cd = Math.cos(d), sd = Math.sin(d);
  const fl = vfx * cd + vfy * sd, flat = -vfx * sd + vfy * cd;
  const alphaF = Math.atan2(flat, Math.max(Math.abs(fl), 1.5));
  let Fyf = -mu * Nf * sat(alphaF, P.peakSlip, tun.falloff);

  // rear tyre (friction circle with the drive force)
  const vry = w - P.b * c.r;
  const alphaR = Math.atan2(vry, Math.max(Math.abs(u), 1.5));
  // easy drift: holding full lock at speed for a moment lets the tail step out
  if (tun.easyDrift > 0 && Math.abs(c.in.steer) > 0.85 && u > 15 && c.surface !== 'grass') c.lockT += dt;
  else c.lockT = Math.max(0, c.lockT - dt * 3);
  const loose = Math.min(1, Math.max(0, (c.lockT - 0.22) / 0.3)) * tun.easyDrift;
  let muR = mu * tun.rearGrip * (c.handbrake > 0 ? tun.handbrake : 1) * (1 - 0.45 * loose);
  const driveUse = Math.min(1, Math.abs(Fdrive) / (mu * Nr));
  const circle = Math.sqrt(Math.max(0.05, 1 - tun.powerSlide * driveUse * driveUse));
  let Fyr = -muR * Nr * circle * sat(alphaR, P.peakSlip, tun.falloff);

  // at low speed, never push harder than what cancels the sideways motion in one step
  const capF = (P.mass * 0.5) * Math.abs(flat) / dt, capR = (P.mass * 0.5) * Math.abs(vry) / dt;
  if (Math.abs(Fyf) > capF) Fyf = Math.sign(Fyf) * capF;
  if (Math.abs(Fyr) > capR) Fyr = Math.sign(Fyr) * capR;

  // body-frame forces
  let Fx = Fdrive + Fbrake * (u > 0 ? 1 : 0) - Fyf * sd;
  let Fy = Fyr + Fyf * cd;
  Fx -= P.drag * u * Math.abs(u) + P.roll * u + extraDrag * P.mass * u * 0.1;
  Fy -= P.drag * w * Math.abs(w) * 2;
  // stopping: brakes hold the car instead of jittering
  if (c.brake > 0 && Math.abs(u) <= 1.0 && Fdrive === 0) Fx -= u * P.mass * 6;

  const torque = P.a * Fyf * cd - P.b * Fyr;
  c.r += torque / P.inertia * dt;
  // spin guard: past ~35 degrees of slide, yaw that would swing the car further is damped,
  // so a drift holds an angle instead of turning into a pirouette
  if (speed > 5 && tun.spinGuard > 0) {
    const beta = Math.atan2(w, Math.abs(u));
    const excess = Math.abs(beta) - 0.6;
    if (excess > 0 && c.r * beta < 0) c.r *= Math.max(0, 1 - Math.min(1, excess * 5) * tun.spinGuard * 14 * dt);
  }
  // yaw damping at very low speed (parking lot wobble)
  if (speed < 3) c.r *= 1 - (3 - speed) / 3 * 0.25;

  const ax = (Fx * ch - Fy * sh) / P.mass, ay = (Fx * sh + Fy * ch) / P.mass;
  c.vx += ax * dt; c.vy += ay * dt;
  c.x += c.vx * dt; c.y += c.vy * dt;
  c.h += c.r * dt;

  // tyre wall
  const wall = track.wall;
  if (ao > wall) {
    const i = loc.i, s = Math.sign(loc.off);
    const nx = track.nx[i] * s, ny = track.ny[i] * s; // outward
    const pen = ao - wall;
    c.x -= nx * pen; c.y -= ny * pen;
    const vn = c.vx * nx + c.vy * ny;
    if (vn > 0) {
      const tx = c.vx - vn * nx, ty = c.vy - vn * ny;
      c.vx = tx * 0.82 - vn * 0.3 * nx; c.vy = ty * 0.82 - vn * 0.3 * ny;
      c.r += (Math.random() - 0.5) * vn * 0.05 + s * 0.02 * vn;
      c.hit = Math.max(c.hit, Math.min(1, vn / 20));
    }
  }

  // state for effects
  c.slipF = alphaF; c.slipR = alphaR;
  c.bodySlip = speed > 3 ? Math.atan2(w, Math.abs(u)) : 0;
  c.wheelspin = c.throttle > 0 ? driveUse * (1 - Math.min(1, Math.max(0, u) / 18)) : 0;
  c.skid = Math.min(1, Math.max(
    (Math.abs(alphaR) - P.peakSlip * 0.75) * 3.5,
    (Math.abs(alphaF) - P.peakSlip) * 2.5,
    c.handbrake > 0 && speed > 5 ? 0.6 : 0,
    c.brake > 0 && u > 18 ? 0.25 : 0,
    c.wheelspin > 0.75 ? (c.wheelspin - 0.75) * 3 : 0,
  ) * Math.min(1, speed / 6));
  if (c.surface === 'grass') c.skid *= 0.4;

  // drift boost: hold a slide, get a kick when the car straightens up
  if (c.boost > 0) c.boost -= dt;
  if (tun.driftBoost) {
    const slide = Math.abs(c.bodySlip);
    if (slide > 0.2 && speed > 12 && c.surface !== 'grass') {
      c.driftTime += dt;
      c.drift = Math.min(1, c.drift + dt * (0.35 + slide * 0.6));
    } else if (slide < 0.1 || speed < 8) {
      if (c.drift > 0.25 && c.driftTime > 0.5) {
        c.boost = 0.4 + c.drift * 0.9;
        c.boostPower = 0.5 + c.drift * 0.5;
      }
      c.drift = 0; c.driftTime = 0;
    }
    if (c.surface === 'grass') { c.drift = Math.max(0, c.drift - dt * 2); }
  }
  return u;
}

export function forwardSpeed(c) {
  return c.vx * Math.cos(c.h) + c.vy * Math.sin(c.h);
}

// ---------------------------------------------------------------------------------------
// AI driver: follows the racing line with a personal offset, brakes to a speed profile.
export function makeAI(track, skill, tun) {
  const mu = tun.grip * 0.78 * (0.86 + 0.14 * skill);
  return {
    skill,
    profile: speedProfile(track, mu, 11 + 3 * skill, 62),
    bias: (Math.random() - 0.5) * 2.5,
    wobble: Math.random() * 10,
    dodge: 0,
  };
}

export function driveAI(c, ai, track, cars, dt, time) {
  const N = track.N;
  const u = forwardSpeed(c);
  const look = 5 + Math.max(0, u) * 0.42;
  const k = (c.idx + Math.round(look / track.ds)) % N;
  // dodge a slower car just ahead
  let want = ai.bias + Math.sin(time * 0.3 + ai.wobble) * 0.8;
  for (const o of cars) {
    if (o === c) continue;
    let di = (o.idx - c.idx + N) % N;
    if (di > N / 2) continue;
    const ahead = di * track.ds;
    if (ahead < 22 && Math.abs(o.off - c.off) < 3.2) {
      const side = o.off > track.lineD[o.idx] ? -1 : 1;
      want += side * 4.2 * (1 - ahead / 22);
    }
  }
  ai.dodge += (want - ai.dodge) * Math.min(1, dt * 2);
  const lim = track.half - 1.6;
  const off = Math.max(-lim, Math.min(lim, track.lineD[k] + ai.dodge));
  const txp = track.x[k] + track.nx[k] * off, typ = track.y[k] + track.ny[k] * off;
  const dx = txp - c.x, dy = typ - c.y;
  let ang = Math.atan2(dy, dx) - c.h;
  while (ang > Math.PI) ang -= 2 * Math.PI;
  while (ang < -Math.PI) ang += 2 * Math.PI;

  // stuck: back out
  if (c.reverseT > 0) {
    c.reverseT -= dt;
    c.in.steer = -Math.sign(ang); c.in.throttle = 0; c.in.brake = 1; c.in.handbrake = 0;
    return;
  }
  if (Math.abs(u) < 1.5 && time > 4) c.stuck += dt; else c.stuck = 0;
  if (c.stuck > 1.6) { c.stuck = 0; c.reverseT = 1.1; }

  c.in.steer = Math.max(-1, Math.min(1, ang * 2.4));
  const kb = (c.idx + Math.round((4 + Math.max(0, u) * 0.15) / track.ds)) % N;
  let vt = ai.profile[kb];
  if (c.surface === 'grass') vt = Math.min(vt, 22);
  if (Math.abs(ang) > 0.9) vt = Math.min(vt, 12);
  if (u < vt - 0.5) { c.in.throttle = Math.abs(c.bodySlip) > 0.3 ? 0.5 : 1; c.in.brake = 0; }
  else if (u > vt + 2.5) { c.in.throttle = 0; c.in.brake = Math.min(1, (u - vt) / 6); }
  else { c.in.throttle = 0.35; c.in.brake = 0; }
  c.in.handbrake = 0;
}

// ---------------------------------------------------------------------------------------
// Car to car contact: each car is two circles (front and back).
export function collideCars(cars) {
  const R = 1.05, off = 1.05;
  for (let i = 0; i < cars.length; i++) {
    for (let j = i + 1; j < cars.length; j++) {
      const A = cars[i], B = cars[j];
      if (Math.abs(A.x - B.x) > 6 || Math.abs(A.y - B.y) > 6) continue;
      for (const sa of [-1, 1]) for (const sb of [-1, 1]) {
        const ax = A.x + Math.cos(A.h) * off * sa, ay = A.y + Math.sin(A.h) * off * sa;
        const bx = B.x + Math.cos(B.h) * off * sb, by = B.y + Math.sin(B.h) * off * sb;
        let dx = bx - ax, dy = by - ay;
        const d = Math.hypot(dx, dy);
        if (d >= 2 * R || d < 1e-6) continue;
        dx /= d; dy /= d;
        const pen = 2 * R - d;
        A.x -= dx * pen / 2; A.y -= dy * pen / 2;
        B.x += dx * pen / 2; B.y += dy * pen / 2;
        const rvx = B.vx - A.vx, rvy = B.vy - A.vy;
        const vn = rvx * dx + rvy * dy;
        if (vn < 0) {
          const jimp = -(1 + 0.35) * vn / 2;
          A.vx -= jimp * dx; A.vy -= jimp * dy;
          B.vx += jimp * dx; B.vy += jimp * dy;
          // a little spin from off-centre hits
          const ca = (ax - A.x) * dy - (ay - A.y) * dx;
          const cb = (bx - B.x) * dy - (by - B.y) * dx;
          A.r -= ca * jimp * 0.06; B.r += cb * jimp * 0.06;
          const hit = Math.min(1, -vn / 14);
          A.hit = Math.max(A.hit, hit); B.hit = Math.max(B.hit, hit);
        }
      }
    }
  }
}

// ---------------------------------------------------------------------------------------
// A race: grid, countdown, laps, standings.
export const ROSTER = [
  { name: 'Vega', color: '#2e86de' }, { name: 'Moss', color: '#20bf6b' },
  { name: 'Ruby', color: '#eb3b5a' }, { name: 'Sol', color: '#f7b731' },
  { name: 'Iris', color: '#8854d0' }, { name: 'Kit', color: '#0fb9b1' },
];

export function makeRace(track, opts = {}) {
  const tun = { ...DEFAULT_TUNING, ...(opts.tuning || {}) };
  const rivals = opts.rivals ?? 5;
  const laps = opts.laps ?? track.def.laps;
  const cars = [];
  const total = rivals + (opts.noPlayer ? 0 : 1);
  const playerSlot = opts.noPlayer ? -1 : Math.min(total - 1, opts.playerSlot ?? Math.floor(total / 2) + 1);
  let ri = 0;
  for (let s = 0; s < total; s++) {
    let car;
    if (s === playerSlot) car = makeCar({ name: 'You', color: opts.playerColor || '#ff6b35', isPlayer: true });
    else {
      const r = ROSTER[ri++ % ROSTER.length];
      car = makeCar({ name: r.name, color: r.color });
      const skill = (opts.skill ?? 0.9) - (s / total) * 0.12 + Math.random() * 0.06;
      car.ai = makeAI(track, Math.max(0.5, Math.min(1, skill)), tun);
    }
    placeOnGrid(track, car, s);
    cars.push(car);
  }
  return {
    track, tun, cars, laps, time: -3.2, // countdown, race starts at 0
    finished: false, finishOrder: [], mode: opts.mode || 'race',
  };
}

export function placeOnGrid(track, car, slot) {
  const N = track.N;
  const back = 8 + slot * 7.5; // metres behind the line
  const i = (N - Math.round(back / track.ds)) % N;
  const side = slot % 2 === 0 ? -3.2 : 3.2;
  car.x = track.x[i] + track.nx[i] * side;
  car.y = track.y[i] + track.ny[i] * side;
  car.h = Math.atan2(track.ty[i], track.tx[i]);
  car.vx = car.vy = car.r = 0;
  car.idx = i; car.lap = 0; car.halfway = false;
}

// Put a car back on the road (the reset key), facing the right way.
export function resetCar(track, car) {
  const i = car.idx;
  car.x = track.x[i] + track.nx[i] * track.lineD[i];
  car.y = track.y[i] + track.ny[i] * track.lineD[i];
  car.h = Math.atan2(track.ty[i], track.tx[i]);
  car.vx = car.vy = car.r = 0; car.steer = 0;
}

export const PHYS_DT = 1 / 240;

// Advance the race by dt (seconds), in physics substeps.
export function stepRace(race, dt) {
  const steps = Math.max(1, Math.round(dt / PHYS_DT));
  const h = dt / steps;
  const { track, cars, tun } = race;
  const events = [];
  for (let s = 0; s < steps; s++) {
    race.time += h;
    const go = race.time >= 0;
    for (const c of cars) {
      if (c.ai) {
        if (c.finished) { // cruise after the flag
          driveAI(c, c.ai, track, cars, h, race.time);
          c.in.throttle *= 0.4;
        } else driveAI(c, c.ai, track, cars, h, race.time);
      }
      if (!go) { c.vx = c.vy = c.r = 0; continue; } // held on the grid
      const prev = c.idx;
      stepCar(c, h, tun, track);
      lapLogic(race, c, prev, events);
    }
    collideCars(cars);
  }
  return events;
}

function lapLogic(race, c, prev, events) {
  const N = race.track.N;
  if (race.time < 0) return;
  if (c.idx > N * 0.4 && c.idx < N * 0.6) c.halfway = true;
  // crossing the line forwards
  if (prev > N * 0.85 && c.idx < N * 0.15) {
    if (c.halfway || c.lap === 0) {
      const now = race.time;
      if (c.lap > 0) {
        const lt = now - c.lapStart;
        c.lastLap = lt; c.lapTimes.push(lt);
        if (!c.bestLap || lt < c.bestLap) c.bestLap = lt;
        events.push({ type: 'lap', car: c, time: lt });
      }
      c.lap++; c.lapStart = now; c.halfway = false;
      if (race.mode === 'race' && c.lap > race.laps && !c.finished) {
        c.finished = true; c.finishTime = now;
        race.finishOrder.push(c);
        events.push({ type: 'finish', car: c, place: race.finishOrder.length });
      }
    }
  } else if (prev < N * 0.15 && c.idx > N * 0.85) {
    // backwards over the line: undo
    if (c.lap > 0) { c.lap--; c.halfway = true; }
  }
}

export function standings(race) {
  const N = race.track.N;
  const score = (c) => c.finished ? 1e9 - race.finishOrder.indexOf(c) : c.lap * N + (c.lap > 0 ? c.idx : c.idx - N);
  const order = [...race.cars].sort((a, b) => score(b) - score(a));
  order.forEach((c, k) => { c.place = k + 1; });
  return order;
}
