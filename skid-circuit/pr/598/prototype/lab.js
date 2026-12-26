// Skidit steering lab: one car, one track, and live switches for how you steer (the input)
// and how the car turns (the physics). Made to find a combination that feels right on a phone
// before building it into the game. The car always accelerates by itself.
import { TRACKS, buildTrack, locate, makeCar, stepCar, DEFAULT_TUNING } from './sim.js';

const $ = (id) => document.getElementById(id);
const cv = $('cv');
const ctx = cv.getContext('2d');
const wrap = (a) => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

// ---------------------------------------------------------------------------------------
// Options

const INPUTS = {
  wheel: { name: 'Wheel', help: 'The wheel points where your finger is: straight up is straight ahead. Let go and it springs back.', range: ['Wheel lock (degrees)', 40, 180, 5, 90] },
  slide: { name: 'Slide', help: 'Finger down anywhere, slide left / right. Back to the start point = straight.', range: ['Slide for full lock (px)', 30, 250, 5, 110] },
  zones: { name: 'Left / right halves', help: 'Hold the left or right half of the screen. Like two buttons.', range: ['Ramp-up time (s)', 0, 1, 0.05, 0.25] },
  point: { name: 'Finger position', help: 'Where your finger is across the screen is how much you turn: middle = straight.', range: ['Width for full lock (% of screen)', 20, 100, 5, 70] },
  aim: { name: 'Point where to go', help: 'Touch the road where you want to go; the car steers towards your finger.', range: ['Aim strength', 0.5, 6, 0.1, 2.5] },
  tilt: { name: 'Tilt the phone', help: 'Tilt the phone left / right like a wheel.', range: ['Tilt for full lock (degrees)', 8, 60, 1, 25] },
};

const MODELS = {
  v2: { name: 'v2 arcade (the web one you liked)', help: 'Tap nudges, hold turns tighter into a drift, release boosts. Eases along the road.' },
  direct: { name: 'Direct arcade', help: 'The nose turns at a rate set by your input, the car goes where it points. No sliding at all.' },
  slidey: { name: 'Arcade with slide', help: 'Turns like Direct, but the car lags behind the nose in hard turns; drift then boost on release.' },
  car: { name: 'Car steering, full grip', help: 'Front wheels steer like a real car (turns tighter when slow), never slides.' },
  grip: { name: 'Realistic grip limit', help: 'Car steering with a grip limit: too fast and it runs wide or slides. Like the current game.' },
};

const CAMS = { chase: 'Behind the car (turns with it)', north: 'Map (north up)', soft: 'Behind the car, slow to turn' };

const SLIDERS = [
  ['sens', 'Steering strength', 0.3, 2, 0.05, 1],
  ['smooth', 'Steering smoothing (0 = instant)', 0, 0.5, 0.01, 0.06],
  ['top', 'Top speed (km/h)', 60, 220, 5, 150],
  ['grip', 'Grip (slide / grip models)', 0.4, 2, 0.05, 1],
  ['assist', 'Road assist (eases the nose along the road)', 0, 1, 0.05, 0.3],
  ['zoom', 'Camera zoom', 0.5, 2, 0.05, 1],
];

const KEY = 'skidit.lab1';
const cfg = Object.assign({ input: 'wheel', model: 'v2', cam: 'chase', track: 'harbour', invert: false, ranges: {} },
  JSON.parse(localStorage.getItem(KEY) || '{}'));
for (const [k, , , , , d] of SLIDERS) if (cfg[k] === undefined) cfg[k] = d;
for (const [k, v] of Object.entries(INPUTS)) if (cfg.ranges[k] === undefined) cfg.ranges[k] = v.range[4];
const save = () => localStorage.setItem(KEY, JSON.stringify(cfg));
const bests = JSON.parse(localStorage.getItem(KEY + '.bests') || '{}');
const comboKey = () => `${cfg.track}|${cfg.input}|${cfg.model}`;

// ---------------------------------------------------------------------------------------
// Track and car

let track, car, lap;
const skids = [];

function newTrack() {
  track = buildTrack(TRACKS.find((t) => t.id === cfg.track) || TRACKS[1]);
  track.path = new Path2D();
  for (let i = 0; i <= track.N; i++) {
    const k = i % track.N;
    if (i === 0) track.path.moveTo(track.x[k], track.y[k]); else track.path.lineTo(track.x[k], track.y[k]);
  }
  track.path.closePath();
  reset();
}

function reset() {
  car = makeCar({ isPlayer: true });
  const i = (track.N - Math.round(10 / track.ds)) % track.N;
  car.x = track.x[i]; car.y = track.y[i];
  car.h = car.va = Math.atan2(track.ty[i], track.tx[i]);
  car.idx = i;
  car.steerOut = 0;
  lap = { t: 0, started: false, half: false, hits: 0, last: 0, lastHits: 0, laps: 0, wrong: 0 };
  skids.length = 0;
  cam.x = car.x; cam.y = car.y; cam.r = -car.h - Math.PI / 2;
}

// The shared part of every model except v2: speed, surface, walls. `turn` does the steering.
function stepModel(c, dt, u) {
  const loc = locate(track, c.x, c.y, c.idx, 20);
  c.idx = loc.i; c.off = loc.off;
  const ao = Math.abs(loc.off);
  c.surface = ao <= track.half ? 'road' : ao <= track.half + 1.4 ? 'kerb' : 'grass';
  const tangent = Math.atan2(track.ty[loc.i], track.tx[loc.i]);
  c.s = Math.hypot(c.vx, c.vy);
  if (c.s > 0.5) c.va = Math.atan2(c.vy, c.vx);

  let top = cfg.top / 3.6;
  if (c.surface === 'grass') top = Math.min(top, 17);
  if (c.boost > 0) { top *= 1.25; c.boost -= dt; }
  c.s += (top - c.s) * Math.min(1, (c.s < top ? 0.45 : 2) * dt);
  if (c.s < top) c.s = Math.min(top, c.s + 2.5 * dt);

  const m = cfg.model;
  const sens = cfg.sens;
  const grip = cfg.grip;
  let w = 0;
  if (m === 'direct' || m === 'slidey') {
    // turn rate from the input: quick at low speed, calmer at high speed
    const rate = (m === 'direct' ? 2.6 : 3.0) / (1 + c.s / 35) * Math.min(1, c.s / 6);
    w = u * sens * rate;
    c.h = wrap(c.h + w * dt);
    if (m === 'direct') c.va = c.h;
    else {
      const follow = 9 * grip / (1 + Math.abs(u) * 1.6 * Math.min(1, c.s / 20));
      c.va = wrap(c.va + wrap(c.h - c.va) * Math.min(1, follow * dt));
    }
    c.s *= 1 - Math.abs(u) * 0.12 * dt;
  } else if (m === 'car' || m === 'grip') {
    // bicycle model: front wheel angle, smaller at speed; yaw rate = v / wheelbase * tan(angle)
    const lock = 0.6 * sens / (1 + c.s / 8);
    const delta = u * lock;
    w = c.s / 2.6 * Math.tan(delta);
    if (m === 'car') {
      c.h = wrap(c.h + w * dt);
      c.va = c.h;
    } else {
      // the tyres can bend the path only so much: lateral acceleration <= mu * g
      const wMax = 9.81 * 1.1 * grip / Math.max(3, c.s);
      const slip = wrap(c.h - c.va);
      // the nose turns with the wheels, and swings further when the rear lets go
      c.h = wrap(c.h + (w + slip * 0.6 * Math.min(1, c.s / 20) * (Math.abs(slip) > 0.15 ? 1 : 0)) * dt * 0.98);
      const want = wrap(c.h - c.va);
      const turn = clamp(want * 8, -wMax, wMax);
      c.va = wrap(c.va + turn * dt);
      // sliding costs speed; a big slide self-corrects (counter-steer assist)
      const s2 = Math.abs(wrap(c.h - c.va));
      c.s *= 1 - Math.min(0.9, s2 * 0.9) * dt;
      if (s2 > 0.9) c.h = wrap(c.va + Math.sign(wrap(c.h - c.va)) * 0.9);
    }
  }
  // assist: not steering, near the road's direction: ease the nose along
  if (Math.abs(u) < 0.05 && cfg.assist > 0 && c.surface !== 'grass') {
    const e = wrap(tangent - c.h);
    if (Math.abs(e) < 0.5) { const a = clamp(e * 3, -0.8, 0.8) * cfg.assist * dt; c.h = wrap(c.h + a); if (m === 'direct' || m === 'car') c.va = c.h; }
  }
  // drift charge and boost (slide models)
  const slipNow = Math.abs(wrap(c.h - c.va));
  c.bodySlip = wrap(c.h - c.va);
  if (slipNow > 0.2 && c.s > 12 && c.surface !== 'grass') c.drift = Math.min(1.2, c.drift + dt * 0.8);
  else if (slipNow < 0.1) { if (c.drift >= 0.45) c.boost = c.drift >= 1 ? 1.1 : 0.7; c.drift = 0; }
  c.skid = Math.min(1, Math.max(0, (slipNow - 0.12) * 3) * Math.min(1, c.s / 10));
  c.steer = u * 0.45;

  c.vx = Math.cos(c.va) * c.s; c.vy = Math.sin(c.va) * c.s;
  c.x += c.vx * dt; c.y += c.vy * dt;

  // tyre walls: slide along them
  if (ao > track.wall) {
    const i = loc.i, sg = Math.sign(loc.off);
    const nx = track.nx[i] * sg, ny = track.ny[i] * sg;
    c.x -= nx * (ao - track.wall); c.y -= ny * (ao - track.wall);
    const vn = c.vx * nx + c.vy * ny;
    if (vn > 0) {
      const fwd = Math.cos(c.va - tangent) >= 0;
      const along = fwd ? tangent : tangent + Math.PI;
      const impact = vn / Math.max(1, c.s);
      c.s *= 1 - 0.45 * impact;
      c.va = along - sg * 0.08 * (fwd ? 1 : -1);
      c.h = wrap(c.h + wrap(along - c.h) * Math.min(1, 0.5 + impact));
      c.vx = Math.cos(c.va) * c.s; c.vy = Math.sin(c.va) * c.s;
      c.hit = Math.max(c.hit, Math.min(1, vn / 18));
    }
  }
  if (Math.cos(c.h - tangent) < -0.2) c.wrongT += dt; else c.wrongT = 0;
}

// ---------------------------------------------------------------------------------------
// Input: every scheme gives u in -1..1 (right positive) and whether it is analog.

const keys = new Set();
const touch = { id: null, x0: 0, y0: 0, x: 0, y: 0, last: NaN };
let wheelA = 0;        // wheel angle (rad)
let zoneT = 0;         // how long a zone / key has been held
let tiltG = null;      // device gamma (deg)
let raw = 0;

addEventListener('keydown', (e) => { keys.add(e.code); if (e.code === 'KeyR') reset(); });
addEventListener('keyup', (e) => keys.delete(e.code));
addEventListener('deviceorientation', (e) => {
  if (e.gamma === null) return;
  // in portrait gamma is the left / right tilt; in landscape beta is
  const land = Math.abs(screen.orientation?.angle || 0) === 90;
  tiltG = land ? e.beta * (screen.orientation.angle === 90 ? 1 : -1) : e.gamma;
});

function wheelGeom() {
  const d = clamp(Math.min(W, H) * 0.36, 160, 280);
  return { cx: W / 2, cy: H - d / 2 - 22, r: d / 2 };
}

cv.addEventListener('pointerdown', (e) => {
  if (touch.id !== null || panelOpen) return;
  touch.id = e.pointerId; touch.x0 = touch.x = e.clientX; touch.y0 = touch.y = e.clientY;
  const g = wheelGeom();
  touch.last = Math.hypot(e.clientX - g.cx, e.clientY - g.cy) > g.r * 0.15 ? Math.atan2(e.clientY - g.cy, e.clientX - g.cx) : NaN;
  cv.setPointerCapture(e.pointerId);
  if (cfg.input === 'wheel') wheelTo(e.clientX, e.clientY);
});
// The wheel is positional: it points where the finger is round its centre (straight up =
// straight ahead), so the middle is always the same place.
function wheelTo(x, y) {
  const g = wheelGeom();
  if (Math.hypot(x - g.cx, y - g.cy) < g.r * 0.15) return;
  const lock = cfg.ranges.wheel * Math.PI / 180;
  wheelA = clamp(wrap(Math.atan2(y - g.cy, x - g.cx) + Math.PI / 2), -lock, lock);
}
cv.addEventListener('pointermove', (e) => {
  if (e.pointerId !== touch.id) return;
  touch.x = e.clientX; touch.y = e.clientY;
  if (cfg.input === 'wheel') wheelTo(e.clientX, e.clientY);
});
const up = (e) => { if (e.pointerId === touch.id) touch.id = null; };
cv.addEventListener('pointerup', up);
cv.addEventListener('pointercancel', up);

function readInput(dt) {
  const kl = keys.has('ArrowLeft') || keys.has('KeyA'), kr = keys.has('ArrowRight') || keys.has('KeyD');
  const kd = (kr ? 1 : 0) - (kl ? 1 : 0);
  let u = 0, analog = true;
  const R = cfg.ranges[cfg.input];
  const on = touch.id !== null;
  switch (cfg.input) {
    case 'wheel': {
      if (!on) wheelA *= Math.exp(-dt * 14);
      u = wheelA / (cfg.ranges.wheel * Math.PI / 180);
      break;
    }
    case 'slide':
      if (on) { let d = touch.x - touch.x0; if (Math.abs(d) > R) { touch.x0 = touch.x - Math.sign(d) * R; d = Math.sign(d) * R; } u = d / R; }
      break;
    case 'zones':
      analog = false;
      if (on) u = touch.x < W / 2 ? -1 : 1;
      break;
    case 'point':
      if (on) u = clamp((touch.x - W / 2) / (W / 2 * R / 100), -1, 1);
      break;
    case 'aim':
      if (on) {
        const p = screenToWorld(touch.x, touch.y);
        const want = Math.atan2(p.y - car.y, p.x - car.x);
        u = clamp(wrap(want - car.h) * R / 3, -1, 1);
      }
      break;
    case 'tilt':
      if (tiltG !== null) u = clamp(tiltG / R, -1, 1);
      break;
  }
  if (cfg.invert && cfg.input !== 'aim') u = -u;
  if (kd !== 0) { u = kd; analog = false; }
  // digital input ramps up over the ramp time (zones setting) so a tap is a nudge
  if (!analog) {
    zoneT = u !== 0 && Math.sign(u) === Math.sign(raw || u) ? zoneT + dt : 0;
    const ramp = cfg.input === 'zones' ? cfg.ranges.zones : 0.25;
    if (cfg.model !== 'v2' && ramp > 0) u *= Math.min(1, 0.35 + 0.65 * zoneT / ramp);
  }
  raw = u;
  // smoothing
  const k = cfg.smooth > 0 ? Math.min(1, dt / cfg.smooth) : 1;
  car.steerOut += (u - car.steerOut) * k;
  return { u: car.steerOut, analog };
}

// ---------------------------------------------------------------------------------------
// Camera and drawing

let W = 0, H = 0, DPR = 1;
const cam = { x: 0, y: 0, r: 0, z: 10 };
function resize() {
  DPR = Math.min(2, devicePixelRatio || 1);
  W = innerWidth; H = innerHeight;
  cv.width = W * DPR; cv.height = H * DPR;
  cv.style.width = W + 'px'; cv.style.height = H + 'px';
}
addEventListener('resize', resize);

function camAnchor() { return { ax: W / 2, ay: cfg.cam === 'north' ? H / 2 : H * 0.66 }; }
function screenToWorld(sx, sy) {
  const { ax, ay } = camAnchor();
  const dx = (sx - ax) / cam.z, dy = (sy - ay) / cam.z;
  const c = Math.cos(-cam.r), s = Math.sin(-cam.r);
  return { x: cam.x + dx * c - dy * s, y: cam.y + dx * s + dy * c };
}

function updateCam(dt) {
  const span = (40 + car.s * 0.75) / cfg.zoom;
  cam.z += (Math.min(W, H) / span - cam.z) * Math.min(1, dt * 2);
  const dir = car.s > 3 ? Math.atan2(car.vy, car.vx) : car.h;
  const la = cfg.cam === 'north' ? car.s * 0.3 : 0;
  cam.x += (car.x + Math.cos(dir) * la - cam.x) * Math.min(1, dt * 8);
  cam.y += (car.y + Math.sin(dir) * la - cam.y) * Math.min(1, dt * 8);
  const want = cfg.cam === 'north' ? 0 : -dir - Math.PI / 2;
  cam.r += wrap(want - cam.r) * Math.min(1, dt * (cfg.cam === 'soft' ? 1.5 : 5));
}

function draw() {
  ctx.setTransform(DPR, 0, 0, DPR, 0, 0);
  ctx.fillStyle = '#7aa755';
  ctx.fillRect(0, 0, W, H);
  const { ax, ay } = camAnchor();
  ctx.save();
  ctx.translate(ax, ay);
  ctx.scale(cam.z, cam.z);
  ctx.rotate(cam.r);
  ctx.translate(-cam.x, -cam.y);
  ctx.lineJoin = 'round';
  // grass stripes for a sense of speed
  ctx.strokeStyle = 'rgba(0,0,0,0.05)'; ctx.lineWidth = 8;
  const g0 = Math.floor((cam.x - 300) / 32) * 32;
  for (let gx = g0; gx < cam.x + 300; gx += 32) { ctx.beginPath(); ctx.moveTo(gx, cam.y - 300); ctx.lineTo(gx, cam.y + 300); ctx.stroke(); }
  const t = track;
  ctx.strokeStyle = '#d9c9a0'; ctx.lineWidth = t.wall * 2; ctx.stroke(t.path);
  ctx.strokeStyle = '#86b35f'; ctx.lineWidth = (t.wall - 1.6) * 2; ctx.stroke(t.path);
  ctx.strokeStyle = '#c33'; ctx.lineWidth = (t.half + 1.4) * 2; ctx.stroke(t.path);
  ctx.setLineDash([3, 3]); ctx.strokeStyle = '#eee'; ctx.stroke(t.path); ctx.setLineDash([]);
  ctx.strokeStyle = '#4b5058'; ctx.lineWidth = t.width; ctx.stroke(t.path);
  ctx.strokeStyle = 'rgba(255,255,255,0.6)'; ctx.lineWidth = 0.25;
  ctx.save(); ctx.lineWidth = t.width - 1.0; ctx.strokeStyle = 'rgba(255,255,255,0.5)'; ctx.stroke(t.path);
  ctx.lineWidth = t.width - 1.4; ctx.strokeStyle = '#4b5058'; ctx.stroke(t.path); ctx.restore();
  // start line
  const i0 = 0;
  ctx.strokeStyle = '#fff'; ctx.lineWidth = 1.2;
  ctx.beginPath();
  ctx.moveTo(t.x[i0] - t.nx[i0] * t.half, t.y[i0] - t.ny[i0] * t.half);
  ctx.lineTo(t.x[i0] + t.nx[i0] * t.half, t.y[i0] + t.ny[i0] * t.half);
  ctx.stroke();
  // skids
  ctx.strokeStyle = 'rgba(20,20,22,0.35)'; ctx.lineWidth = 0.35;
  ctx.beginPath();
  for (const s of skids) { ctx.moveTo(s[0], s[1]); ctx.lineTo(s[2], s[3]); }
  ctx.stroke();
  // car
  ctx.save();
  ctx.translate(car.x, car.y); ctx.rotate(car.h);
  ctx.fillStyle = '#111';
  for (const [wx, wy, st] of [[1.3, -0.95, 1], [1.3, 0.95, 1], [-1.3, -0.95, 0], [-1.3, 0.95, 0]]) {
    ctx.save(); ctx.translate(wx, wy); if (st) ctx.rotate(car.steer || 0); ctx.fillRect(-0.4, -0.2, 0.8, 0.4); ctx.restore();
  }
  ctx.fillStyle = '#ff6b35'; ctx.beginPath(); ctx.roundRect(-2.15, -0.95, 4.3, 1.9, 0.6); ctx.fill();
  ctx.fillStyle = '#1c2028'; ctx.fillRect(0.1, -0.7, 0.9, 1.4); ctx.fillRect(-1.5, -0.65, 0.6, 1.3);
  ctx.fillStyle = '#fff'; ctx.fillRect(-2.1, -0.15, 4.2, 0.3);
  ctx.restore();
  ctx.restore();
  drawInputOverlay();
}

function drawInputOverlay() {
  const on = touch.id !== null;
  ctx.save();
  if (cfg.input === 'wheel') {
    const g = wheelGeom();
    const lock = cfg.ranges.wheel * Math.PI / 180;
    ctx.globalAlpha = on ? 1 : 0.75;
    ctx.lineWidth = 5; ctx.strokeStyle = 'rgba(255,107,53,0.8)';
    for (const sg of [-1, 1]) { ctx.beginPath(); ctx.arc(g.cx, g.cy, g.r + 4, -Math.PI / 2 + sg * lock * 0.6, -Math.PI / 2 + sg * lock, sg < 0); ctx.stroke(); }
    ctx.fillStyle = 'rgba(22,24,29,0.35)'; ctx.beginPath(); ctx.arc(g.cx, g.cy, g.r, 0, 7); ctx.fill();
    ctx.lineWidth = g.r * 0.16; ctx.strokeStyle = 'rgba(30,32,38,0.9)'; ctx.beginPath(); ctx.arc(g.cx, g.cy, g.r - g.r * 0.08, 0, 7); ctx.stroke();
    ctx.translate(g.cx, g.cy); ctx.rotate(wheelA);
    ctx.strokeStyle = 'rgba(220,222,228,0.85)'; ctx.lineWidth = g.r * 0.09; ctx.lineCap = 'round';
    for (const a of [Math.PI / 2, Math.PI + 0.35, -0.35]) { ctx.beginPath(); ctx.moveTo(Math.cos(a) * g.r * 0.2, Math.sin(a) * g.r * 0.2); ctx.lineTo(Math.cos(a) * g.r * 0.84, Math.sin(a) * g.r * 0.84); ctx.stroke(); }
    ctx.fillStyle = Math.abs(wheelA) > lock * 0.6 ? '#ff6b35' : '#fff';
    ctx.fillRect(-5, -g.r, 10, g.r * 0.18);
  } else if (on && cfg.input === 'slide') {
    const R = cfg.ranges.slide;
    ctx.fillStyle = 'rgba(22,24,29,0.4)'; ctx.fillRect(touch.x0 - R, touch.y0 - 16, 2 * R, 32);
    ctx.fillStyle = '#fff'; ctx.fillRect(clamp(touch.x, touch.x0 - R, touch.x0 + R) - 14, touch.y0 - 22, 28, 44);
  } else if (cfg.input === 'zones') {
    ctx.fillStyle = 'rgba(255,255,255,0.08)';
    if (on) ctx.fillRect(touch.x < W / 2 ? 0 : W / 2, H * 0.5, W / 2, H * 0.5);
    ctx.font = 'bold 44px system-ui'; ctx.fillStyle = 'rgba(255,255,255,0.5)'; ctx.textAlign = 'center';
    ctx.fillText('◀', W * 0.2, H - 60); ctx.fillText('▶', W * 0.8, H - 60);
  } else if (cfg.input === 'point') {
    const R = cfg.ranges.point / 100 * W / 2;
    ctx.fillStyle = 'rgba(22,24,29,0.35)'; ctx.fillRect(W / 2 - R, H - 56, 2 * R, 24);
    ctx.fillStyle = '#fff'; ctx.fillRect(W / 2 - 1, H - 62, 2, 36);
    if (on) { ctx.fillStyle = '#ff6b35'; ctx.fillRect(clamp(touch.x, W / 2 - R, W / 2 + R) - 10, H - 66, 20, 44); }
  } else if (cfg.input === 'aim' && on) {
    ctx.strokeStyle = '#fff'; ctx.lineWidth = 3; ctx.beginPath(); ctx.arc(touch.x, touch.y, 22, 0, 7); ctx.stroke();
  } else if (cfg.input === 'tilt') {
    ctx.translate(W / 2, H - 60); ctx.rotate((tiltG || 0) * Math.PI / 180);
    ctx.fillStyle = 'rgba(255,255,255,0.6)'; ctx.fillRect(-60, -3, 120, 6);
    if (tiltG === null) { ctx.rotate(0); ctx.font = '14px system-ui'; ctx.textAlign = 'center'; ctx.fillText('no tilt sensor: tap Setup > Enable tilt', 0, -14); }
  }
  ctx.restore();
}

// ---------------------------------------------------------------------------------------
// Laps

function lapLogic(prev, dt) {
  const N = track.N;
  if (lap.started) lap.t += dt;
  if (car.idx > N * 0.4 && car.idx < N * 0.6) lap.half = true;
  if (prev > N * 0.85 && car.idx < N * 0.15) {
    if (lap.started && lap.half) {
      lap.last = lap.t; lap.lastHits = lap.hits; lap.laps++;
      const k = comboKey();
      if (!bests[k] || lap.t < bests[k].t) { bests[k] = { t: lap.t, hits: lap.hits }; localStorage.setItem(KEY + '.bests', JSON.stringify(bests)); }
    }
    lap.started = true; lap.half = false; lap.t = 0; lap.hits = 0;
  }
  if (car.hit > 0.15 && !lap.hitLatch) { lap.hits++; lap.hitLatch = true; }
  if (car.hit < 0.05) lap.hitLatch = false;
  car.hit = Math.max(0, car.hit - dt * 3);
}

const fmt = (t) => t > 0 ? `${Math.floor(t / 60)}:${(t % 60).toFixed(2).padStart(5, '0')}` : '-';

// ---------------------------------------------------------------------------------------
// Setup panel

let panelOpen = false;
function buildPanel() {
  const p = $('panel');
  const opt = (obj, cur, label = (v) => v.name || v) => Object.entries(obj).map(([k, v]) => `<option value="${k}" ${k === cur ? 'selected' : ''}>${label(v)}</option>`).join('');
  const r = INPUTS[cfg.input].range;
  p.innerHTML = `
    <div class="row"><b>Setup</b><button id="close">Drive ▶</button></div>
    <label>How you steer<select id="s_input">${opt(INPUTS, cfg.input)}</select></label>
    <p class="help">${INPUTS[cfg.input].help}</p>
    <label>How the car turns<select id="s_model">${opt(MODELS, cfg.model)}</select></label>
    <p class="help">${MODELS[cfg.model].help}</p>
    <label>Camera<select id="s_cam">${opt(CAMS, cfg.cam, (v) => v)}</select></label>
    <label>Track<select id="s_track">${TRACKS.map((t) => `<option value="${t.id}" ${t.id === cfg.track ? 'selected' : ''}>${t.name}</option>`).join('')}</select></label>
    <label class="sl"><span>${r[0]}</span><output id="o_range">${cfg.ranges[cfg.input]}</output><input id="s_range" type="range" min="${r[1]}" max="${r[2]}" step="${r[3]}" value="${cfg.ranges[cfg.input]}"></label>
    ${SLIDERS.map(([k, n, lo, hi, st]) => `<label class="sl"><span>${n}</span><output id="o_${k}">${cfg[k]}</output><input data-k="${k}" type="range" min="${lo}" max="${hi}" step="${st}" value="${cfg[k]}"></label>`).join('')}
    <label class="ck"><input id="s_invert" type="checkbox" ${cfg.invert ? 'checked' : ''}> Invert left / right</label>
    <div class="row"><button id="tilt">Enable tilt</button><button id="defaults">Reset sliders</button><button id="restart">Restart</button></div>
    <p class="help">Best lap per combination (this track):</p>
    <table>${Object.entries(bests).filter(([k]) => k.startsWith(cfg.track + '|')).sort((a, b) => a[1].t - b[1].t)
      .map(([k, v]) => { const [, i, m] = k.split('|'); return `<tr><td>${INPUTS[i]?.name}</td><td>${MODELS[m]?.name.split(' (')[0]}</td><td>${fmt(v.t)}</td><td>${v.hits} hits</td></tr>`; }).join('') || '<tr><td>none yet: drive a full lap</td></tr>'}</table>`;
  $('close').onclick = () => togglePanel(false);
  $('s_input').onchange = (e) => { cfg.input = e.target.value; save(); buildPanel(); };
  $('s_model').onchange = (e) => { cfg.model = e.target.value; save(); buildPanel(); };
  $('s_cam').onchange = (e) => { cfg.cam = e.target.value; save(); };
  $('s_track').onchange = (e) => { cfg.track = e.target.value; save(); newTrack(); buildPanel(); };
  $('s_range').oninput = (e) => { cfg.ranges[cfg.input] = +e.target.value; $('o_range').textContent = e.target.value; save(); };
  $('s_invert').onchange = (e) => { cfg.invert = e.target.checked; save(); };
  for (const el of p.querySelectorAll('input[data-k]')) el.oninput = () => { cfg[el.dataset.k] = +el.value; $('o_' + el.dataset.k).textContent = el.value; save(); };
  $('defaults').onclick = () => { for (const [k, , , , , d] of SLIDERS) cfg[k] = d; for (const [k, v] of Object.entries(INPUTS)) cfg.ranges[k] = v.range[4]; save(); buildPanel(); };
  $('restart').onclick = () => { reset(); togglePanel(false); };
  $('tilt').onclick = async () => {
    try { if (typeof DeviceOrientationEvent?.requestPermission === 'function') await DeviceOrientationEvent.requestPermission(); } catch (e) { /* refused */ }
    cfg.input = 'tilt'; save(); buildPanel();
  };
}
function togglePanel(open) {
  panelOpen = open;
  $('panel').hidden = !open;
  if (open) buildPanel();
  touch.id = null;
}
$('setup').onclick = () => togglePanel(!panelOpen);

// ---------------------------------------------------------------------------------------
// Loop

let last = performance.now();
function frame(now) {
  const dt = Math.min(0.05, (now - last) / 1000);
  last = now;
  if (!panelOpen) {
    const inp = readInput(dt);
    const steps = Math.max(1, Math.round(dt * 120));
    const h = dt / steps;
    for (let k = 0; k < steps; k++) {
      const prev = car.idx;
      if (cfg.model === 'v2') {
        car.in.steer = inp.u; car.in.analog = inp.analog;
        const tun = { ...DEFAULT_TUNING, top: cfg.top / 3.6, grip: DEFAULT_TUNING.grip * cfg.sens, drift: DEFAULT_TUNING.drift * cfg.sens, slide: DEFAULT_TUNING.slide * cfg.grip, assist: cfg.assist };
        stepCar(car, h, tun, track);
      } else stepModel(car, h, inp.u);
      if (car.wrongT > 1.5) { const i = car.idx; car.x = track.x[i]; car.y = track.y[i]; car.h = car.va = Math.atan2(track.ty[i], track.tx[i]); car.vx = car.vy = 0; car.s = 0; car.wrongT = 0; }
      lapLogic(prev, h);
    }
    if (car.skid > 0.15) {
      const c = Math.cos(car.h), s = Math.sin(car.h);
      for (const sd of [-0.8, 0.8]) {
        const x = car.x - c * 1.3 - s * sd, y = car.y - s * 1.3 + c * sd;
        const key = sd < 0 ? 'pl' : 'pr';
        if (car[key]) skids.push([car[key][0], car[key][1], x, y]);
        car[key] = [x, y];
      }
      if (skids.length > 3000) skids.splice(0, 400);
    } else { car.pl = car.pr = null; }
    updateCam(dt);
  }
  draw();
  const b = bests[comboKey()];
  $('hud').innerHTML = `<b>${fmt(lap.t)}</b> <span>last ${fmt(lap.last)}${lap.last ? ` (${lap.lastHits} hits)` : ''} · best ${b ? fmt(b.t) : '-'}</span><br>
    <span>${Math.round(car.s * 3.6)} km/h · ${INPUTS[cfg.input].name} · ${MODELS[cfg.model].name.split(' (')[0]}${car.boost > 0 ? ' · BOOST' : ''}</span>`;
  requestAnimationFrame(frame);
}

resize();
newTrack();
if (!localStorage.getItem(KEY)) togglePanel(true);
requestAnimationFrame(frame);
// for tests: from the start line at speed, hold steer u for `sec` seconds; returns the turn
function probe(u, sec, speed = 25) {
  reset();
  car.vx = Math.cos(car.h) * speed; car.vy = Math.sin(car.h) * speed; car.s = speed;
  const h0 = car.h; let turned = 0, prevH = car.h;
  for (let k = 0; k < sec * 120; k++) {
    if (cfg.model === 'v2') { car.in.steer = u; car.in.analog = true; stepCar(car, 1 / 120, { ...DEFAULT_TUNING, top: cfg.top / 3.6, assist: 0 }, track); }
    else stepModel(car, 1 / 120, u);
    turned += wrap(car.h - prevH); prevH = car.h;
  }
  const r = { turnedDeg: Math.round(turned * 180 / Math.PI), kmh: Math.round(car.s * 3.6), slipDeg: Math.round(Math.abs(wrap(car.h - car.va)) * 180 / Math.PI) };
  reset();
  return r;
}
window.__lab = { cfg, get car() { return car; }, get lap() { return lap; }, touch, reset, probe };
