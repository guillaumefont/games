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
    id: 'pines', name: 'Pine Hairpins', blurb: 'Tight and technical, drift heaven', laps: 3,
    width: 14, runoff: 9, theme: 'pines',
    points: [
      [0, 0], [96, 0], [150, 22], [166, 76], [132, 116], [76, 122], [56, 164],
      [92, 210], [168, 212], [222, 180], [262, 214], [256, 286], [190, 318],
      [80, 322], [-10, 300], [-60, 250], [-36, 196], [-82, 150], [-112, 96],
      [-96, 34], [-54, 6],
    ],
  },
  {
    id: 'harbour', name: 'Harbour Loop', blurb: 'Flowing, fast sweepers', laps: 3,
    width: 15, runoff: 10, theme: 'harbour',
    points: [
      [0, 0], [120, -6], [210, 8], [262, 58], [268, 132], [226, 190], [150, 205],
      [96, 248], [50, 318], [-30, 336], [-104, 300], [-130, 226], [-106, 160],
      [-136, 96], [-120, 30], [-70, 4],
    ],
  },
  {
    id: 'mile', name: 'Desert Mile', blurb: 'A long straight, then the twisty bit', laps: 3,
    width: 16, runoff: 12, theme: 'desert',
    points: [
      [0, 0], [200, 0], [380, 0], [450, 30], [470, 100], [430, 160], [360, 166],
      [316, 204], [300, 268], [236, 300], [170, 270], [150, 210], [96, 186],
      [30, 214], [-40, 250], [-110, 226], [-140, 150], [-120, 70], [-70, 14],
    ],
  },
  {
    id: 'snow', name: 'Snow Ridge', blurb: 'Switchbacks down the mountain', laps: 3,
    width: 14, runoff: 9, theme: 'snow',
    points: [
      [0, 0], [110, 0], [170, 30], [180, 90], [140, 130], [150, 190], [210, 220],
      [230, 290], [180, 340], [100, 330], [60, 280], [0, 300], [-70, 280],
      [-100, 220], [-60, 170], [-90, 110], [-70, 40],
    ],
  },
  {
    id: 'docks', name: 'Dockside', blurb: 'Fast, with a chicane to thread', laps: 3,
    width: 15, runoff: 10, theme: 'harbour',
    points: [
      [0, 0], [160, 0], [240, 20], [280, 80], [250, 140], [300, 200], [290, 270],
      [220, 300], [150, 270], [100, 300], [30, 310], [-40, 280], [-60, 210],
      [-20, 160], [-70, 110], [-80, 40],
    ],
  },
  {
    id: 'canyon', name: 'Canyon Run', blurb: 'Blind kinks between the rocks', laps: 3,
    width: 15, runoff: 10, theme: 'desert',
    points: [
      [0, 0], [140, -10], [220, 30], [230, 100], [170, 140], [200, 210], [160, 270],
      [80, 260], [40, 200], [-30, 230], [-100, 200], [-110, 120], [-75, 75], [-80, 25],
    ],
  },
];

// A track driven the other way round: same ground, new corners.
export function reversed(def) {
  const p = def.points;
  return { ...def, id: def.id + '-r', name: def.name + ' Reverse', reverse: true, points: [p[0], ...p.slice(1).reverse()] };
}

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
// Car handling: arcade, built for two buttons. The car always accelerates by itself.
//  - Tap left/right: grip steering, small corrections.
//  - Hold left/right: after a moment the car breaks into a drift: it turns much tighter,
//    the tail swings out, and a boost charges up.
//  - Let go: the car straightens and the boost fires (bigger after a longer drift).
// Walls never stop you: they turn you along the road and cost a little speed.
export const DEFAULT_TUNING = {
  top: 42,          // top speed on the road (m/s)
  accel: 0.42,      // how fast it gets there (1/s)
  grip: 1.15,       // turn rate at speed, gripping (rad/s)
  drift: 2.35,      // turn rate while drifting (rad/s)
  driftDelay: 0.5,  // seconds of holding a turn to reach the tightest, sliding turn
  slide: 2.6,       // how fast the direction of travel follows the nose in a drift (lower: wider slide)
  assist: 0.5,      // eases the nose along the road when you don't steer (0 = off)
  boost: 1.3,       // boost strength (multiplies the speed gain)
};

export const CAR = { length: 4.3, widthM: 1.9 };

export function makeCar(opts = {}) {
  return {
    x: 0, y: 0, h: 0, vx: 0, vy: 0, r: 0, va: 0, s: 0,
    steer: 0, throttle: 0, brake: 0, handbrake: 0,
    in: { steer: 0 },
    color: opts.color || '#e4572e', name: opts.name || 'Car', ai: opts.ai || null,
    isPlayer: !!opts.isPlayer, skill: opts.skill ?? 1,
    // effects, read by the renderer and the audio
    slipR: 0, skid: 0, surface: 'road', bodySlip: 0, wheelspin: 0,
    // race state
    idx: 0, off: 0, lap: 0, halfway: false, finished: false, finishTime: 0,
    lapStart: 0, lastLap: 0, bestLap: 0, lapTimes: [], place: 0,
    holdT: 0, holdDir: 0, drifting: 0, drift: 0, driftTime: 0, boost: 0, boostPower: 0, boostMax: 1,
    hit: 0, wrongT: 0, wallT: 0,
  };
}

const wrap = (a) => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };

// Boost tiers from the drift charge: a short drift gives a small kick, a long one a big kick.
export function boostFor(charge) {
  if (charge >= 1) return { t: 1.1, p: 1 };
  if (charge >= 0.45) return { t: 0.7, p: 0.65 };
  return null;
}

export function stepCar(c, dt, tun, track) {
  // collisions may have changed the velocity: read it back
  c.s = Math.hypot(c.vx, c.vy);
  if (c.s > 0.05) c.va = Math.atan2(c.vy, c.vx);

  const loc = locate(track, c.x, c.y, c.idx, 20);
  c.idx = loc.i; c.off = loc.off;
  const ao = Math.abs(loc.off);
  c.surface = ao <= track.half ? 'road' : ao <= track.half + 1.4 ? 'kerb' : 'grass';
  const tangent = Math.atan2(track.ty[loc.i], track.tx[loc.i]);

  const steer = Math.max(-1, Math.min(1, c.in.steer));
  const dir = Math.abs(steer) < 0.06 ? 0 : Math.sign(steer);

  // how long the turn has been held: a tap turns gently, holding turns harder and harder,
  // and past a point the tail steps out (the slide is a result of holding, not a mode)
  if (dir !== 0 && dir === c.holdDir) c.holdT += dt;
  else { c.holdT = dir !== 0 ? dt : 0; c.holdDir = dir; }
  let ramp = dir === 0 ? 0 : Math.min(1, 0.3 + 0.7 * Math.pow(Math.min(1, c.holdT / tun.driftDelay), 1.5));
  // analog input (the touch slider): how far you slide is how hard you turn; a deep slide drifts
  if (c.in.analog) ramp = Math.abs(steer) < 0.06 ? 0 : Math.min(1, 0.3 + 0.7 * Math.pow((Math.abs(steer) - 0.06) / 0.94, 1.3));

  // speed: always accelerating toward a top speed
  let top = tun.top * c.skill;
  if (c.surface === 'grass') top = 17;
  if (c.boost > 0) { top *= 1 + 0.32 * c.boostPower * tun.boost; c.boost -= dt; }
  const rate = c.s < top ? tun.accel * (c.boost > 0 ? 2.2 : 1) : (c.surface === 'grass' ? 2.2 : 0.8);
  c.s += (top - c.s) * Math.min(1, rate * dt);
  if (c.s < top) c.s = Math.min(top, c.s + 2.5 * dt); // a firm push off the line

  // turning: from a gentle grip turn (tap) up to a tight sliding turn (held)
  const speedK = Math.min(1, c.s / 9);
  const wGrip = tun.grip * 1.6 / (1 + c.s / 28);
  const wMax = Math.max(wGrip, tun.drift);
  let w = dir * speedK * (wGrip + (wMax - wGrip) * Math.max(0, (ramp - 0.3) / 0.7)) * ramp;
  // assist: not steering, nose near the road's direction: ease it along the road
  if (dir === 0 && tun.assist > 0 && c.surface !== 'grass') {
    const e = wrap(tangent - c.h);
    if (Math.abs(e) < 0.5) w += Math.max(-0.8, Math.min(0.8, e * 3)) * tun.assist;
  }
  // hard turns scrub speed: tight corners slow you down by themselves
  c.s *= 1 - Math.max(0, ramp - 0.4) * 0.22 * dt * Math.min(1, c.s / 25);
  c.r = w;
  c.h = wrap(c.h + w * dt);

  // direction of travel follows the nose: snappy in a gentle turn, lagging in a hard one
  const follow = 12 - (12 - tun.slide) * Math.max(0, (ramp - 0.5) / 0.5) * Math.min(1, c.s / 20);
  const e = wrap(c.h - c.va);
  c.va = wrap(c.va + e * Math.min(1, follow * dt));
  c.bodySlip = wrap(c.h - c.va);
  const slide = Math.abs(c.bodySlip);
  c.drifting = slide > 0.2 && c.s > 12 ? Math.sign(-c.bodySlip) || 1 : 0;
  c.steer += ((c.drifting ? c.bodySlip * 0.8 : steer * 0.45 * ramp) - c.steer) * Math.min(1, dt * 14);

  // drift boost: charge while sliding, fire when the car straightens
  if (c.drifting && c.surface !== 'grass') { c.driftTime += dt; c.drift = Math.min(1.2, c.drift + dt * 0.8); }
  else if (slide < 0.1 || c.surface === 'grass') {
    const b = c.surface === 'grass' ? null : boostFor(c.drift);
    if (b) { c.boost = b.t; c.boostMax = b.t; c.boostPower = b.p; c.boostFired = true; }
    c.drift = 0; c.driftTime = 0;
  }

  c.vx = Math.cos(c.va) * c.s; c.vy = Math.sin(c.va) * c.s;
  c.x += c.vx * dt; c.y += c.vy * dt;

  // tyre walls: slide along them
  if (ao > track.wall) {
    const i = loc.i, sg = Math.sign(loc.off);
    const nx = track.nx[i] * sg, ny = track.ny[i] * sg;
    c.x -= nx * (ao - track.wall); c.y -= ny * (ao - track.wall);
    const vn = c.vx * nx + c.vy * ny;
    if (vn > 0) {
      const along = Math.cos(c.va - tangent) >= 0 ? tangent : tangent + Math.PI;
      const impact = vn / Math.max(1, c.s);
      c.s *= 1 - 0.45 * impact;
      c.va = along - sg * 0.08 * (Math.cos(c.va - tangent) >= 0 ? 1 : -1);
      c.h = wrap(c.h + wrap(along - c.h) * Math.min(1, 0.5 + impact));
      c.vx = Math.cos(c.va) * c.s; c.vy = Math.sin(c.va) * c.s;
      c.hit = Math.max(c.hit, Math.min(1, vn / 18));
      c.drift = 0;
    }
  }

  // facing the wrong way for a while: turned around automatically
  if (Math.cos(c.h - tangent) < -0.2) c.wrongT += dt; else c.wrongT = 0;

  // effects
  c.slipR = c.bodySlip;
  c.skid = c.surface === 'grass' ? 0 : Math.min(1, Math.max(0, (slide - 0.12) * 3) * Math.min(1, c.s / 10));
  c.throttle = 1;
  c.wheelspin = c.s < 8 ? 1 - c.s / 8 : 0;
  return c.s;
}

export function forwardSpeed(c) {
  return c.vx * Math.cos(c.h) + c.vy * Math.sin(c.h);
}

// ---------------------------------------------------------------------------------------
// AI driver: steers at a point ahead on the racing line, and drifts when the corner needs it.
// It drives through the same two-button-shaped input as the player (analog, but the same rules).
export function makeAI(track, skill) {
  return { skill, bias: (Math.random() - 0.5) * 3, wobble: Math.random() * 10, dodge: 0 };
}

export function driveAI(c, ai, track, cars, dt, time) {
  const N = track.N;
  const look = 6 + c.s * 0.38;
  const k = (c.idx + Math.round(look / track.ds)) % N;
  let want = ai.bias + Math.sin(time * 0.35 + ai.wobble) * 1.0;
  for (const o of cars) {
    if (o === c) continue;
    const di = (o.idx - c.idx + N) % N;
    if (di > N / 2) continue;
    const ahead = di * track.ds;
    if (ahead < 20 && Math.abs(o.off - c.off) < 3.2) want += (o.off > track.lineD[o.idx] ? -1 : 1) * 4 * (1 - ahead / 20);
  }
  ai.dodge += (want - ai.dodge) * Math.min(1, dt * 2);
  const lim = track.half - 1.6;
  const off = Math.max(-lim, Math.min(lim, track.lineD[k] + ai.dodge));
  const tx = track.x[k] + track.nx[k] * off, ty = track.y[k] + track.ny[k] * off;
  const ang = wrap(Math.atan2(ty - c.y, tx - c.x) - c.h);
  // steer like a player would: hold the key while the target is off to the side,
  // deciding a few times a second (so it is beatable, and drives like one of us)
  if (time < (ai.next || 0)) return;
  ai.next = time + 0.12 + (1 - ai.skill) * 0.6;
  c.in.steer = Math.abs(ang) > 0.06 ? Math.sign(ang) : 0;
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
      const skill = (opts.skill ?? 0.9) - (s / total) * 0.04 + Math.random() * 0.02;
      car.skill = Math.max(0.8, Math.min(1, skill));
      car.ai = makeAI(track, car.skill);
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
  car.vx = car.vy = car.r = 0; car.va = car.h; car.s = 0;
  car.idx = i; car.lap = 0; car.halfway = false;
}

// Put a car back on the road (the reset key), facing the right way.
export function resetCar(track, car) {
  const i = car.idx;
  car.x = track.x[i] + track.nx[i] * track.lineD[i];
  car.y = track.y[i] + track.ny[i] * track.lineD[i];
  car.h = Math.atan2(track.ty[i], track.tx[i]);
  car.vx = car.vy = car.r = 0; car.steer = 0; car.va = car.h; car.s = 0;
  car.drifting = 0; car.drift = 0; car.holdT = 0; car.boost = 0; car.wrongT = 0;
}

export const PHYS_DT = 1 / 120;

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
        driveAI(c, c.ai, track, cars, h, race.time);
      }
      if (!go) { c.vx = c.vy = c.r = 0; continue; } // held on the grid
      const prev = c.idx;
      stepCar(c, h, tun, track);
      if (c.wrongT > 1.2) { resetCar(track, c); c.s = 8; c.vx = Math.cos(c.h) * 8; c.vy = Math.sin(c.h) * 8; }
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
