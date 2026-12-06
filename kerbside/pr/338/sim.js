/* Kerbside: the race simulation. No rendering, no DOM: the page (index.html) draws it and
   tests/sim_test.js runs it headless in Node.

   Units are metres, seconds, kilograms, radians. The ground is the x/z plane, y is up.
   A heading h points the car along (cos h, sin h); its right-hand side is (-sin h, cos h),
   so a positive steer, yaw rate or lateral offset all mean "to the right". */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.Sim = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  const TAU = Math.PI * 2;
  const G = 9.81;
  const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
  const lerp = (a, b, t) => a + (b - a) * t;
  const wrapAngle = (a) => {
    while (a > Math.PI) a -= TAU;
    while (a < -Math.PI) a += TAU;
    return a;
  };

  // ---------------------------------------------------------------------------------------
  // Track
  // ---------------------------------------------------------------------------------------

  // The circuit, as control points [x, z, height]. Driven in this order. An original layout:
  // a long pit straight, a fast right-hander into a tight hairpin, a run of esses, a long
  // climbing sweeper behind the paddock and a falling double-apex back onto the straight.
  const LAYOUT = [
    [-300, 0, 0], [-60, 0, 0], [200, 0, 1], [330, 24, 2], [392, 110, 3], [370, 205, 5],
    [300, 250, 7], [232, 222, 7], [222, 150, 6], [176, 104, 5], [102, 126, 4], [36, 96, 3],
    [-28, 132, 3], [-50, 238, 6], [-140, 318, 9], [-282, 312, 8], [-372, 222, 5],
    [-406, 96, 2], [-382, 22, 0],
  ];

  const ROAD_HALF = 7.5; // half the tarmac width
  const KERB = 1.4; // kerb band just outside the tarmac (still full grip)
  const WALL = 22; // tyre wall distance from the centreline
  const STEP = 2; // metres between track samples
  const START_S = 230; // where the start/finish line sits along the samples

  // centripetal Catmull-Rom through p1..p2
  function crPoint(p0, p1, p2, p3, t) {
    const d = (a, b) => Math.pow(Math.hypot(b[0] - a[0], b[1] - a[1]) || 1e-6, 0.5);
    const t0 = 0, t1 = t0 + d(p0, p1), t2 = t1 + d(p1, p2), t3 = t2 + d(p2, p3);
    const tt = lerp(t1, t2, t);
    const out = [];
    for (let k = 0; k < 3; k++) {
      const a1 = ((t1 - tt) * p0[k] + (tt - t0) * p1[k]) / (t1 - t0);
      const a2 = ((t2 - tt) * p1[k] + (tt - t1) * p2[k]) / (t2 - t1);
      const a3 = ((t3 - tt) * p2[k] + (tt - t2) * p3[k]) / (t3 - t2);
      const b1 = ((t2 - tt) * a1 + (tt - t0) * a2) / (t2 - t0);
      const b2 = ((t3 - tt) * a2 + (tt - t1) * a3) / (t3 - t1);
      out.push(((t2 - tt) * b1 + (tt - t1) * b2) / (t2 - t1));
    }
    return out;
  }

  function buildTrack(layout) {
    layout = layout || LAYOUT;
    const m = layout.length;
    // dense polyline
    const dense = [];
    for (let i = 0; i < m; i++) {
      const p0 = layout[(i - 1 + m) % m], p1 = layout[i], p2 = layout[(i + 1) % m], p3 = layout[(i + 2) % m];
      for (let j = 0; j < 80; j++) dense.push(crPoint(p0, p1, p2, p3, j / 80));
    }
    const cum = [0];
    for (let i = 1; i <= dense.length; i++) {
      const a = dense[i - 1], b = dense[i % dense.length];
      cum.push(cum[i - 1] + Math.hypot(b[0] - a[0], b[1] - a[1]));
    }
    const total = cum[dense.length];
    const n = Math.round(total / STEP);
    const len = n * STEP;
    const scale = total / len;
    const x = new Float64Array(n), z = new Float64Array(n), y = new Float64Array(n);
    let j = 0;
    for (let i = 0; i < n; i++) {
      const target = i * STEP * scale;
      while (cum[j + 1] < target) j++;
      const a = dense[j], b = dense[(j + 1) % dense.length];
      const t = (target - cum[j]) / (cum[j + 1] - cum[j] || 1);
      x[i] = lerp(a[0], b[0], t);
      z[i] = lerp(a[1], b[1], t);
      y[i] = lerp(a[2], b[2], t);
    }
    // smooth the heights a little more than the plan
    for (let pass = 0; pass < 20; pass++) {
      const c = Float64Array.from(y);
      for (let i = 0; i < n; i++) y[i] = (c[(i - 1 + n) % n] + 2 * c[i] + c[(i + 1) % n]) / 4;
    }
    const tx = new Float64Array(n), tz = new Float64Array(n), nx = new Float64Array(n), nz = new Float64Array(n);
    for (let i = 0; i < n; i++) {
      const a = (i - 1 + n) % n, b = (i + 1) % n;
      const dx = x[b] - x[a], dz = z[b] - z[a], l = Math.hypot(dx, dz);
      tx[i] = dx / l; tz[i] = dz / l;
      nx[i] = -tz[i]; nz[i] = tx[i]; // right-hand side
    }
    const track = { n, len, step: STEP, x, z, y, tx, tz, nx, nz, roadHalf: ROAD_HALF, kerb: KERB, wall: WALL, startS: START_S };
    track.curv = curvatureOf(track, x, z, 3);
    buildRacingLine(track);
    return track;
  }

  // signed curvature (positive = bends right) from points k samples apart
  function curvatureOf(track, px, pz, k) {
    const n = track.n, out = new Float64Array(n);
    for (let i = 0; i < n; i++) {
      const a = (i - k + n) % n, b = (i + k) % n;
      const ax = px[i] - px[a], az = pz[i] - pz[a], bx = px[b] - px[i], bz = pz[b] - pz[i];
      const cross = ax * bz - az * bx; // >0: turning from x toward z, i.e. right
      const la = Math.hypot(ax, az), lb = Math.hypot(bx, bz), lc = Math.hypot(px[b] - px[a], pz[b] - pz[a]);
      out[i] = (2 * cross) / (la * lb * lc || 1);
    }
    return out;
  }

  // A minimum-curvature racing line: lateral offsets relaxed inside the tarmac, then a speed
  // profile along it (corner speeds from grip, a backward pass for braking).
  const AI_GRIP = 1.32;
  const AI_DECEL = 8.5;
  function buildRacingLine(track) {
    const n = track.n, lim = ROAD_HALF - 1.7;
    const off = new Float64Array(n);
    const px = new Float64Array(n), pz = new Float64Array(n);
    const upd = () => {
      for (let i = 0; i < n; i++) { px[i] = track.x[i] + track.nx[i] * off[i]; pz[i] = track.z[i] + track.nz[i] * off[i]; }
    };
    upd();
    for (let it = 0; it < 1500; it++) {
      for (let i = 0; i < n; i++) {
        const i1 = (i - 1 + n) % n, i2 = (i - 2 + n) % n, j1 = (i + 1) % n, j2 = (i + 2) % n;
        const qx = (-px[i2] + 4 * px[i1] + 4 * px[j1] - px[j2]) / 6;
        const qz = (-pz[i2] + 4 * pz[i1] + 4 * pz[j1] - pz[j2]) / 6;
        const d = (qx - px[i]) * track.nx[i] + (qz - pz[i]) * track.nz[i];
        off[i] = clamp(off[i] + d * 0.6, -lim, lim);
        px[i] = track.x[i] + track.nx[i] * off[i];
        pz[i] = track.z[i] + track.nz[i] * off[i];
      }
    }
    upd();
    const k = curvatureOf(track, px, pz, 4);
    const v = new Float64Array(n);
    for (let i = 0; i < n; i++) v[i] = Math.min(90, Math.sqrt((AI_GRIP * G) / Math.max(Math.abs(k[i]), 1e-4)));
    for (let pass = 0; pass < 2; pass++) {
      for (let i = n - 1; i >= 0; i--) {
        const nxt = v[(i + 1) % n];
        v[i] = Math.min(v[i], Math.sqrt(nxt * nxt + 2 * AI_DECEL * STEP));
      }
    }
    track.lineOff = off;
    track.lineX = px;
    track.lineZ = pz;
    track.lineV = v;
  }

  // nearest point of the centreline, searched around a hint index
  function locate(track, px, pz, hint, window) {
    const n = track.n;
    let best = -1, bestD = Infinity;
    if (hint == null || hint < 0) {
      for (let i = 0; i < n; i++) {
        const d = (track.x[i] - px) ** 2 + (track.z[i] - pz) ** 2;
        if (d < bestD) { bestD = d; best = i; }
      }
    } else {
      const w = window || 12;
      for (let o = -w; o <= w; o++) {
        const i = (hint + o + n) % n;
        const d = (track.x[i] - px) ** 2 + (track.z[i] - pz) ** 2;
        if (d < bestD) { bestD = d; best = i; }
      }
    }
    // project on the segment toward the neighbour on our side
    const i = best;
    const along = (px - track.x[i]) * track.tx[i] + (pz - track.z[i]) * track.tz[i];
    const lat = (px - track.x[i]) * track.nx[i] + (pz - track.z[i]) * track.nz[i];
    let s = i * STEP + along;
    s = ((s % track.len) + track.len) % track.len;
    return { i, s, lat };
  }

  function sampleAt(track, s) {
    const n = track.n;
    s = ((s % track.len) + track.len) % track.len;
    const f = s / STEP, i = Math.floor(f) % n, j = (i + 1) % n, t = f - Math.floor(f);
    const tx = lerp(track.tx[i], track.tx[j], t), tz = lerp(track.tz[i], track.tz[j], t), l = Math.hypot(tx, tz);
    return {
      i,
      x: lerp(track.x[i], track.x[j], t),
      z: lerp(track.z[i], track.z[j], t),
      y: lerp(track.y[i], track.y[j], t),
      tx: tx / l, tz: tz / l, nx: -tz / l, nz: tx / l,
    };
  }

  const wrapS = (track, ds) => {
    const L = track.len;
    ds = ((ds % L) + L) % L;
    return ds > L / 2 ? ds - L : ds;
  };

  // ---------------------------------------------------------------------------------------
  // Car
  // ---------------------------------------------------------------------------------------

  const CAR = {
    mass: 1150,
    inertia: 1650,
    a: 1.25, // centre of mass to front axle
    b: 1.35, // centre of mass to rear axle
    grip: 1.55, // tyre friction on tarmac
    rearGrip: 1.3, // rear grip relative to front: the car understeers a little and never snaps round on its own
    stiffF: 82000, // cornering stiffness, N per rad
    stiffR: 94000,
    power: 210000, // W
    traction: 7600, // N, the most the rear tyres put down
    brake: 13500, // N
    drag: 0.46, // N per (m/s)^2 (top speed about 78 m/s)
    roll: 140, // N
    rollV: 10, // N per m/s
    maxSteerLow: 0.56, // wheel angle at walking pace
    maxSteerHigh: 0.085, // wheel angle flat out
    steerRate: 3.2, // rad/s toward the target angle
    reverseSpeed: 11,
    radius: 1.0, // collision circles, two per car
    circleOffset: 1.15,
    gears: [0, 15, 26, 37, 49, 62, 80], // top speed per gear, m/s (for rpm and shift cuts)
  };

  function makeCar(id, opts) {
    return Object.assign({
      id,
      name: 'Car',
      ai: true,
      skill: 1,
      color: 0xcc3333,
      x: 0, z: 0, y: 0, h: 0,
      vx: 0, vz: 0, w: 0,
      steer: 0, throttle: 0, brakeIn: 0, handbrake: false,
      seg: -1, s: 0, lat: 0,
      dist: 0, maxDist: 0, lap: 0, lapStart: 0, lastLap: 0, bestLap: 0, lapTimes: [],
      finished: false, finishTime: 0, place: 0,
      gear: 1, rpm: 0.2, shiftCut: 0,
      slipF: 0, slipR: 0, skid: 0, surface: 'road', offroad: 0, kerb: 0,
      impact: 0, wrongWay: 0, stuck: 0,
      aiOffset: 0, aiRecover: 0, drift: 0,
      speed: 0, vf: 0, vr: 0,
    }, opts || {});
  }

  // steering lock shrinks with speed so the car stays drivable on a keyboard
  function maxSteer(v) {
    return lerp(CAR.maxSteerLow, CAR.maxSteerHigh, clamp(Math.abs(v) / 62, 0, 1) ** 0.75);
  }

  // input: { steer: -1..1, throttle: 0..1, brake: 0..1, handbrake: bool }
  function stepCar(track, car, input, dt) {
    const c = CAR;
    const ch = Math.cos(car.h), sh = Math.sin(car.h);
    let vf = car.vx * ch + car.vz * sh;
    let vr = -car.vx * sh + car.vz * ch;
    const speed = Math.hypot(vf, vr);

    // steering: speed-sensitive lock, eased toward the target, plus a counter-steer assist
    // that follows the slide when the driver isn't steering hard
    const lock = maxSteer(vf);
    const beta = speed > 3 ? Math.atan2(vr, Math.abs(vf)) : 0;
    const assist = car.ai ? 0 : clamp(beta * 0.65 * (1 - 0.6 * Math.abs(input.steer)), -0.35, 0.35);
    const target = clamp(input.steer * lock + assist, -0.6, 0.6);
    const rate = (Math.sign(target - car.steer) !== Math.sign(car.steer) ? 1.6 : 1) * c.steerRate;
    car.steer += clamp(target - car.steer, -rate * dt, rate * dt);
    const steer = car.steer;

    // surface under the car
    const absLat = Math.abs(car.lat);
    const off = absLat > track.roadHalf + KERB;
    car.offroad = off ? Math.min(1, car.offroad + dt * 4) : Math.max(0, car.offroad - dt * 4);
    car.kerb = !off && absLat > track.roadHalf - 0.3 ? 1 : 0;
    car.surface = off ? 'grass' : car.kerb ? 'kerb' : 'road';
    const mu = c.grip * lerp(1, 0.62, car.offroad);

    // gearbox (automatic): only shapes the sound and gives a short torque cut on upshifts
    const gears = c.gears;
    const fwd = Math.max(0, vf);
    if (car.gear < gears.length - 1 && fwd > gears[car.gear] * 0.97) { car.gear++; car.shiftCut = 0.12; }
    else if (car.gear > 1 && fwd < gears[car.gear - 1] * 0.72) car.gear--;
    const lo = car.gear > 1 ? gears[car.gear - 1] * 0.55 : 0;
    car.rpm = clamp((fwd - lo) / (gears[car.gear] - lo), 0, 1) * 0.82 + 0.18;
    if (car.shiftCut > 0) car.shiftCut -= dt;

    // longitudinal forces
    let drive = 0, brakeF = 0;
    const throttle = car.shiftCut > 0 ? input.throttle * 0.25 : input.throttle;
    if (input.brake > 0 && vf < 0.8 && input.throttle < 0.1) {
      // reversing
      drive = vf > -c.reverseSpeed ? -input.brake * 4200 : 0;
    } else {
      drive = throttle * Math.min(c.power / Math.max(fwd, 4), c.traction);
      brakeF = input.brake * c.brake;
    }
    if (input.handbrake) brakeF += 3500;
    const drag = c.drag * vf * Math.abs(vf) + Math.sign(vf) * (c.roll + c.rollV * Math.abs(vf)) * (1 + car.offroad * 3.5);
    let fx = drive - drag;
    if (Math.abs(vf) > 0.3) fx -= Math.sign(vf) * brakeF;
    else if (brakeF > 0 && drive === 0) { vf *= Math.max(0, 1 - dt * 8); }

    // tyres (bicycle model)
    const Nf = c.mass * G * c.b / (c.a + c.b);
    const Nr = c.mass * G * c.a / (c.a + c.b);
    const vlong = Math.max(Math.abs(vf), 2.5);
    const sv = vf >= 0 ? 1 : -1;
    const slipF = Math.atan2(vr + car.w * c.a, vlong) - steer * sv;
    const slipR = Math.atan2(vr - car.w * c.b, vlong);
    const maxF = mu * Nf;
    let maxR = mu * Nr * c.rearGrip;
    // traction and braking use up some of the rear tyres' grip (power oversteer, trail braking)
    const used = clamp(Math.abs(drive) / maxR, 0, 1) * 0.35 + clamp(brakeF / (c.brake * 1.4), 0, 1) * 0.25;
    maxR *= Math.sqrt(Math.max(0.05, 1 - used * used));
    if (input.handbrake) maxR *= 0.32;
    const Ff = clamp(-c.stiffF * slipF, -maxF, maxF);
    const Fr = clamp(-c.stiffR * slipR, -maxR, maxR);
    car.slipF = slipF; car.slipR = slipR;

    const cs = Math.cos(steer), ss = Math.sin(steer);
    fx -= Ff * ss;
    const fy = Fr + Ff * cs;
    const torque = c.a * Ff * cs - c.b * Fr;

    // integrate in world space
    const ax = fx / c.mass, ay = fy / c.mass;
    car.vx += (ax * ch - ay * sh) * dt;
    car.vz += (ax * sh + ay * ch) * dt;
    car.w += (torque / c.inertia) * dt;
    if (car.ai) car.w *= 1 - Math.min(1, dt * 1.5); // AI drivers catch slides early
    // stability assist for the player: past a modest slide it yaws the nose back toward the
    // direction of travel, so full lock on a keyboard never spins the car. The handbrake
    // switches it off for a moment, which is what makes a deliberate drift possible.
    if (input.handbrake) car.drift = 0.7; else if (car.drift > 0) car.drift -= dt;
    if (!car.ai && speed > 6) {
      const ex = Math.abs(beta) - (car.drift > 0 ? 0.55 : 0.1);
      if (ex > 0) car.w += Math.sign(beta) * ex * (car.drift > 0 ? 6 : 20) * dt * Math.min(1, speed / 15);
    }

    // at walking pace the tyre model gets twitchy: blend toward plain rolling
    if (speed < 4) {
      const k = 1 - speed / 4;
      const ch2 = Math.cos(car.h), sh2 = Math.sin(car.h);
      let f2 = car.vx * ch2 + car.vz * sh2, r2 = -car.vx * sh2 + car.vz * ch2;
      r2 *= 1 - Math.min(1, dt * 10 * k);
      car.vx = f2 * ch2 - r2 * sh2; car.vz = f2 * sh2 + r2 * ch2;
      const wKin = (f2 * Math.tan(steer)) / (c.a + c.b);
      car.w = lerp(car.w, wKin, Math.min(1, dt * 12 * k));
    }

    car.h = wrapAngle(car.h + car.w * dt);
    car.x += car.vx * dt;
    car.z += car.vz * dt;

    // where are we now, and the tyre wall
    const loc = locate(track, car.x, car.z, car.seg);
    car.seg = loc.i;
    car.impact = Math.max(0, car.impact - dt * 3);
    const wallIn = track.wall - c.radius * 1.1;
    if (Math.abs(loc.lat) > wallIn) {
      const side = Math.sign(loc.lat);
      const nx = track.nx[loc.i] * side, nz = track.nz[loc.i] * side; // pointing out of the track
      const pen = Math.abs(loc.lat) - wallIn;
      car.x -= nx * pen; car.z -= nz * pen;
      const vn = car.vx * nx + car.vz * nz;
      if (vn > 0) {
        car.vx -= 1.3 * vn * nx; car.vz -= 1.3 * vn * nz;
        const scrub = 1 - Math.min(0.5, vn * 0.025 + 0.01);
        car.vx *= scrub; car.vz *= scrub;
        car.w *= 0.6;
        car.impact = Math.max(car.impact, Math.min(1, vn / 14));
      }
      loc.lat = side * wallIn;
    }
    car.s = loc.s;
    car.lat = loc.lat;
    car.y = sampleAt(track, loc.s).y;

    // book-keeping for the view
    const ch3 = Math.cos(car.h), sh3 = Math.sin(car.h);
    car.vf = car.vx * ch3 + car.vz * sh3;
    car.vr = -car.vx * sh3 + car.vz * ch3;
    car.speed = Math.hypot(car.vx, car.vz);
    const slide = Math.max(Math.abs(Fr) >= maxR * 0.98 ? Math.abs(slipR) : 0, Math.abs(car.vr) > 2.5 ? Math.abs(car.vr) / 10 : 0);
    car.skid = car.speed > 5 && !off ? clamp(slide * 2.5 + (input.handbrake ? 0.4 : 0) + (brakeF > 9000 && Math.abs(vf) > 15 ? 0.3 : 0), 0, 1) : 0;
  }

  // ---------------------------------------------------------------------------------------
  // AI driver
  // ---------------------------------------------------------------------------------------

  function aiInput(race, car, dt) {
    const track = race.track, n = track.n;
    const v = Math.max(0, car.vf);
    const i0 = car.seg < 0 ? locate(track, car.x, car.z).i : car.seg;

    // traffic: look for a car just ahead in our lane and move over
    let wantOff = 0, closing = null;
    for (const o of race.cars) {
      if (o === car) continue;
      const gap = wrapS(track, o.s - car.s);
      if (gap > 0 && gap < 28) {
        const myLat = track.lineOff[i0] + car.aiOffset;
        if (Math.abs(o.lat - myLat) < 2.6) {
          const side = o.lat > 0 ? -1 : 1;
          wantOff = side * 3.4;
          if (!closing || gap < closing.gap) closing = { gap, speed: o.vf };
        }
      }
    }
    car.aiOffset += clamp(wantOff - car.aiOffset, -dt * 2.2, dt * 2.2);

    // pure pursuit toward a point on the racing line ahead
    const look = 7 + v * 0.34;
    const j = (i0 + Math.round(look / STEP)) % n;
    const off = clamp(track.lineOff[j] + car.aiOffset, -ROAD_HALF + 1.4, ROAD_HALF - 1.4);
    const txp = track.x[j] + track.nx[j] * off, tzp = track.z[j] + track.nz[j] * off;
    const dx = txp - car.x, dz = tzp - car.z;
    const ch = Math.cos(car.h), sh = Math.sin(car.h);
    const lf = dx * ch + dz * sh, lr = -dx * sh + dz * ch;
    const alpha = Math.atan2(lr, lf);
    const wheel = Math.atan((2 * (CAR.a + CAR.b) * Math.sin(alpha)) / Math.hypot(dx, dz));
    let steer = clamp(wheel / maxSteer(v), -1, 1);

    // speed from the line's profile, a little ahead to allow for reaction
    const k = (i0 + Math.round((v * 0.25 + 2) / STEP)) % n;
    let targetV = track.lineV[k] * car.skill;
    if (Math.abs(car.aiOffset) > 1) targetV *= 0.97;
    if (closing && closing.gap < 10 && closing.speed < v) targetV = Math.min(targetV, closing.speed + closing.gap * 0.4);
    if (car.offroad > 0.5) targetV = Math.min(targetV, 32);

    let throttle = 0, brake = 0;
    if (v < targetV - 0.5) throttle = 1;
    else if (v > targetV + 1.2) brake = clamp((v - targetV) / 5, 0.2, 1);
    else throttle = 0.35;

    // stuck against something: back out
    if (race.phase === 'race' && !car.finished && car.speed < 1.5 && car.aiRecover <= 0) {
      car.stuck += dt;
      if (car.stuck > 1.6) { car.aiRecover = 1.4; car.stuck = 0; }
    } else car.stuck = 0;
    if (car.aiRecover > 0) {
      car.aiRecover -= dt;
      return { steer: -Math.sign(lr || 1), throttle: 0, brake: 1, handbrake: false };
    }
    return { steer, throttle, brake, handbrake: false };
  }

  // ---------------------------------------------------------------------------------------
  // Car-to-car contact: two circles per car, rigid-body impulses
  // ---------------------------------------------------------------------------------------

  function collide(a, b) {
    if ((a.x - b.x) ** 2 + (a.z - b.z) ** 2 > 36) return;
    const r = CAR.radius, o = CAR.circleOffset;
    for (const ea of [-o, o]) {
      for (const eb of [-o, o]) {
        const ax = a.x + Math.cos(a.h) * ea, az = a.z + Math.sin(a.h) * ea;
        const bx = b.x + Math.cos(b.h) * eb, bz = b.z + Math.sin(b.h) * eb;
        let dx = bx - ax, dz = bz - az;
        const d = Math.hypot(dx, dz);
        if (d >= 2 * r || d < 1e-6) continue;
        dx /= d; dz /= d;
        const pen = 2 * r - d;
        a.x -= dx * pen * 0.5; a.z -= dz * pen * 0.5;
        b.x += dx * pen * 0.5; b.z += dz * pen * 0.5;
        // contact point midway
        const cx = (ax + bx) / 2, cz = (az + bz) / 2;
        const rax = cx - a.x, raz = cz - a.z, rbx = cx - b.x, rbz = cz - b.z;
        const va = [a.vx - a.w * raz, a.vz + a.w * rax];
        const vb = [b.vx - b.w * rbz, b.vz + b.w * rbx];
        const vn = (vb[0] - va[0]) * dx + (vb[1] - va[1]) * dz;
        if (vn >= 0) continue;
        const ra = rax * dz - raz * dx, rb = rbx * dz - rbz * dx;
        const im = 1 / CAR.mass;
        const j = (-(1 + 0.25) * vn) / (2 * im + (ra * ra) / CAR.inertia + (rb * rb) / CAR.inertia);
        a.vx -= j * dx * im; a.vz -= j * dz * im; a.w -= (ra * j) / CAR.inertia;
        b.vx += j * dx * im; b.vz += j * dz * im; b.w += (rb * j) / CAR.inertia;
        const hit = Math.min(1, -vn / 10);
        a.impact = Math.max(a.impact, hit); b.impact = Math.max(b.impact, hit);
      }
    }
  }

  // ---------------------------------------------------------------------------------------
  // Race
  // ---------------------------------------------------------------------------------------

  const RIVALS = [
    { name: 'Ortega', color: 0x2f6fd6, skill: 0.985 },
    { name: 'Lindqvist', color: 0xf2b134, skill: 0.965 },
    { name: 'Achebe', color: 0x2a9d6f, skill: 0.95 },
    { name: 'Moreau', color: 0x8a4fd1, skill: 0.935 },
    { name: 'Tanaka', color: 0xf27a3a, skill: 0.92 },
    { name: 'Kowalski', color: 0x3fb6c9, skill: 0.905 },
    { name: 'Varga', color: 0xe8e3d8, skill: 0.89 },
  ];

  function placeOnGrid(track, car, slot) {
    const s = track.startS - 10 - slot * 8;
    const p = sampleAt(track, s);
    const side = slot % 2 === 0 ? -1 : 1;
    car.x = p.x + p.nx * side * 3; car.z = p.z + p.nz * side * 3; car.y = p.y;
    car.h = Math.atan2(p.tz, p.tx);
    car.vx = car.vz = car.w = car.steer = 0;
    const loc = locate(track, car.x, car.z);
    car.seg = loc.i; car.s = loc.s; car.lat = loc.lat;
    car.dist = wrapS(track, loc.s - track.startS);
    car.maxDist = car.dist;
  }

  // opts: { laps, rivals (0 = time trial), playerSlot, track }
  function createRace(opts) {
    opts = opts || {};
    const track = opts.track || buildTrack();
    const laps = opts.laps || 3;
    const rivals = opts.rivals != null ? opts.rivals : 5;
    const cars = [];
    const slots = rivals + 1;
    const playerSlot = opts.playerSlot != null ? Math.min(opts.playerSlot, slots - 1) : Math.min(slots - 1, 3);
    let r = 0;
    for (let slot = 0; slot < slots; slot++) {
      let car;
      if (slot === playerSlot) car = makeCar(cars.length, { name: 'You', ai: !!opts.autopilot, player: true, color: 0xd8262e, skill: 1 });
      else {
        const def = RIVALS[r++ % RIVALS.length];
        car = makeCar(cars.length, { name: def.name, color: def.color, skill: def.skill * (opts.rivalPace || 1) });
      }
      placeOnGrid(track, car, slot);
      cars.push(car);
    }
    const race = {
      track, cars, laps,
      player: cars.find((c) => c.player),
      timeTrial: rivals === 0,
      phase: 'countdown', // countdown -> race -> done
      countdown: opts.countdown != null ? opts.countdown : 3,
      time: 0, // race clock, from the green light
      clock: 0,
      acc: 0,
      events: [],
      finishOrder: [],
    };
    return race;
  }

  const DT = 1 / 120;

  function step(race, playerInput, frameDt) {
    race.acc = Math.min(race.acc + frameDt, 0.25);
    while (race.acc >= DT) {
      race.acc -= DT;
      tick(race, playerInput || { steer: 0, throttle: 0, brake: 0, handbrake: false });
    }
  }

  function tick(race, playerInput) {
    const track = race.track, dt = DT;
    race.clock += dt;
    if (race.phase === 'countdown') {
      race.countdown -= dt;
      if (race.countdown <= 0) { race.phase = 'race'; race.events.push({ type: 'go' }); }
    } else race.time += dt;

    for (const car of race.cars) {
      let input;
      if (race.phase === 'countdown') input = { steer: 0, throttle: 0, brake: 1, handbrake: false };
      else if (car.finished && !car.player) input = Object.assign(aiInput(race, car, dt), { throttle: 0.4 });
      else if (car.ai) input = aiInput(race, car, dt);
      else if (car.finished) input = { steer: aiInput(race, car, dt).steer, throttle: 0, brake: 0.3, handbrake: false };
      else input = playerInput;
      car.throttle = input.throttle; car.brakeIn = input.brake; car.handbrake = !!input.handbrake;
      const prevS = car.s;
      if (race.phase === 'countdown') {
        // held on the grid: the engine revs with the throttle, the car stays put
        const want = car.ai ? 0.35 + 0.25 * Math.sin(race.clock * 3 + car.id) : (playerInput.throttle || 0);
        car.throttle = want;
        car.rpm += (0.18 + want * 0.75 - car.rpm) * Math.min(1, dt * 6);
        continue;
      }
      stepCar(track, car, input, dt);
      if (race.phase !== 'race') continue;

      // distance along the lap; laps count when the furthest point reaches the next line
      const ds = wrapS(track, car.s - prevS);
      car.dist += ds;
      const along = car.vx * track.tx[car.seg] + car.vz * track.tz[car.seg];
      car.wrongWay = along < -3 ? car.wrongWay + dt : 0;
      if (car.dist > car.maxDist) {
        const before = Math.floor(car.maxDist / track.len);
        car.maxDist = car.dist;
        const after = Math.floor(car.maxDist / track.len);
        if (after > before && !car.finished) lineCrossed(race, car, after);
      }
    }
    for (let i = 0; i < race.cars.length; i++)
      for (let j = i + 1; j < race.cars.length; j++) collide(race.cars[i], race.cars[j]);

    // positions: finished cars by finish order, then by distance covered
    const order = race.cars.slice().sort((a, b) => {
      if (a.finished && b.finished) return a.finishTime - b.finishTime;
      if (a.finished !== b.finished) return a.finished ? -1 : 1;
      return b.dist - a.dist;
    });
    order.forEach((c, i) => { c.place = i + 1; });

    if (race.phase === 'race') {
      const p = race.player;
      const allDone = race.cars.every((c) => c.finished);
      if (p.finished && (allDone || race.time - p.finishTime > 25)) { race.phase = 'done'; race.events.push({ type: 'done' }); }
    }
  }

  // `crossing` counts line crossings from 0: crossing 0 starts lap 1 (the grid is behind the line)
  function lineCrossed(race, car, crossing) {
    const t = race.time;
    if (crossing <= 0) { car.lap = 1; car.lapStart = t; return; }
    const lapTime = t - car.lapStart;
    car.lapTimes.push(lapTime);
    car.lastLap = lapTime;
    const best = !car.bestLap || lapTime < car.bestLap;
    if (best) car.bestLap = lapTime;
    car.lapStart = t;
    race.events.push({ type: 'lap', car: car.id, lap: car.lap, time: lapTime, best });
    if (car.lap >= race.laps) {
      car.finished = true;
      car.finishTime = t;
      race.finishOrder.push(car.id);
      race.events.push({ type: 'finish', car: car.id, place: race.finishOrder.length, time: t });
    } else car.lap++;
  }

  // put a car back on the road where it is, pointing the right way
  function resetCar(race, car) {
    const p = sampleAt(race.track, car.s);
    const lat = clamp(car.lat, -ROAD_HALF + 2, ROAD_HALF - 2);
    car.x = p.x + p.nx * lat; car.z = p.z + p.nz * lat;
    car.h = Math.atan2(p.tz, p.tx);
    car.vx = car.vz = car.w = car.steer = 0;
    car.impact = 0; car.wrongWay = 0;
  }

  return {
    LAYOUT, CAR, DT, ROAD_HALF, KERB, WALL, RIVALS,
    buildTrack, sampleAt, locate, wrapS, createRace, step, tick, stepCar, aiInput, resetCar, maxSteer,
  };
});
