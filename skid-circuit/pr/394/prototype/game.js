// Skid Circuit: rendering, camera, input, sound and screens. The rules live in sim.js.
import {
  TRACKS, buildTrack, makeRace, stepRace, standings, resetCar, forwardSpeed, DEFAULT_TUNING, CAR, locate,
} from './sim.js';

const $ = (id) => document.getElementById(id);
const cv = $('c'), ctx = cv.getContext('2d');
let W = 0, H = 0, DPR = 1;
function resize() {
  DPR = Math.min(2, window.devicePixelRatio || 1);
  W = window.innerWidth; H = window.innerHeight;
  cv.width = Math.round(W * DPR); cv.height = Math.round(H * DPR);
}
window.addEventListener('resize', resize);
resize();

// ---------------------------------------------------------------------------------------
// Settings kept between visits
const store = {
  get(k, d) { try { const v = localStorage.getItem('skid.' + k); return v == null ? d : JSON.parse(v); } catch { return d; } },
  set(k, v) { try { localStorage.setItem('skid.' + k, JSON.stringify(v)); } catch { /* private mode */ } },
};
const tuning = { ...DEFAULT_TUNING, ...store.get('tuning2', {}) };
const ui = {
  track: 0, mode: 'race', cam: store.get('cam2', 'chase'), zoom: store.get('zoom', 1),
};

// ---------------------------------------------------------------------------------------
// Themes: colours of the ground and the scenery
const THEMES = {
  harbour: { grass: '#86b35f', grass2: '#7aa755', road: '#4b5058', prop: ['#3f7d3a', '#4f8f45', '#5d9b4c'], wall: ['#e8e4da', '#d8473a'], sand: '#d9c9a0' },
  pines: { grass: '#73a052', grass2: '#689649', road: '#474b52', prop: ['#2f6a3c', '#3a7a45', '#24583a'], wall: ['#eae6dc', '#2e86de'], sand: '#cdbb8f' },
  desert: { grass: '#dcc38c', grass2: '#d2b87f', road: '#5a5652', prop: ['#a7794e', '#8f6a46', '#b88a5a'], wall: ['#f1ebdf', '#f39c12'], sand: '#e6d3a3' },
};

// ---------------------------------------------------------------------------------------
// The world: track geometry as Path2D in metres, plus scenery
let world = null;
function buildWorld(ti) {
  const def = TRACKS[ti];
  const t = buildTrack(def);
  const th = THEMES[def.theme];
  const edge = (off) => {
    const p = new Path2D();
    for (let i = 0; i <= t.N; i++) {
      const k = i % t.N;
      const x = t.x[k] + t.nx[k] * off, y = t.y[k] + t.ny[k] * off;
      i ? p.lineTo(x, y) : p.moveTo(x, y);
    }
    p.closePath();
    return p;
  };
  const band = (o1, o2) => {
    const p = new Path2D();
    for (let i = 0; i < t.N; i++) {
      const x = t.x[i] + t.nx[i] * o1, y = t.y[i] + t.ny[i] * o1;
      i ? p.lineTo(x, y) : p.moveTo(x, y);
    }
    p.closePath();
    for (let i = t.N - 1; i >= 0; i--) {
      const x = t.x[i] + t.nx[i] * o2, y = t.y[i] + t.ny[i] * o2;
      i === t.N - 1 ? p.moveTo(x, y) : p.lineTo(x, y);
    }
    p.closePath();
    return p;
  };
  // kerbs only where the road bends: outside and inside of real corners
  const kerbs = new Path2D();
  const kerbOn = new Uint8Array(t.N);
  for (let i = 0; i < t.N; i++) {
    let m = 0;
    for (let k = -6; k <= 6; k++) m = Math.max(m, Math.abs(t.curv[(i + k + t.N) % t.N]));
    kerbOn[i] = m > 0.012 ? 1 : 0;
  }
  for (const side of [-1, 1]) {
    let open = false;
    for (let i = 0; i <= t.N; i++) {
      const k = i % t.N;
      const off = side * (t.half + 0.7);
      if (kerbOn[k]) {
        const x = t.x[k] + t.nx[k] * off, y = t.y[k] + t.ny[k] * off;
        open ? kerbs.lineTo(x, y) : kerbs.moveTo(x, y);
        open = true;
      } else open = false;
    }
  }
  let minx = Infinity, miny = Infinity, maxx = -Infinity, maxy = -Infinity;
  for (let i = 0; i < t.N; i++) {
    minx = Math.min(minx, t.x[i]); maxx = Math.max(maxx, t.x[i]);
    miny = Math.min(miny, t.y[i]); maxy = Math.max(maxy, t.y[i]);
  }
  // scenery: trees / rocks beyond the tyre wall, a grandstand by the start
  let seed = 7 + ti * 101;
  const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
  const props = [];
  const pad = 90;
  for (let n = 0; n < 900 && props.length < 340; n++) {
    const x = minx - pad + rnd() * (maxx - minx + 2 * pad), y = miny - pad + rnd() * (maxy - miny + 2 * pad);
    const l = locate(t, x, y);
    if (l.dist < t.wall + 4 + rnd() * 6) continue;
    const r = def.theme === 'desert' ? 0.8 + rnd() * 1.8 : 2 + rnd() * 2.6;
    props.push({ x, y, r, c: th.prop[Math.floor(rnd() * th.prop.length)], k: rnd() });
  }
  // grandstand alongside the start straight, outside the wall on the left
  const gi = Math.round(30 / t.ds);
  const stand = {
    x: t.x[gi] - t.nx[gi] * (t.wall + 9), y: t.y[gi] - t.ny[gi] * (t.wall + 9),
    h: Math.atan2(t.ty[gi], t.tx[gi]), len: 60, dep: 9,
  };
  // the crowd: fixed coloured dots
  const crowd = [];
  for (let i = 0; i < 260; i++) crowd.push([rnd() * stand.len - stand.len / 2, rnd() * (stand.dep - 2) - (stand.dep - 2) / 2, Math.floor(rnd() * 6)]);
  stand.crowd = crowd;

  world = {
    t, def, th, props, stand,
    road: band(-t.half, t.half),
    leftLine: edge(-t.half + 0.45), rightLine: edge(t.half - 0.45),
    kerbs, wallL: edge(-t.wall - 0.5), wallR: edge(t.wall + 0.5),
    runoffL: edge(-t.wall), runoffR: edge(t.wall),
    bounds: { minx, miny, maxx, maxy },
  };
  world.grassPat = makeGrassPattern(th, def.theme);
  return world;
}

function makeGrassPattern(th, theme) {
  const s = 256;
  const c = document.createElement('canvas');
  c.width = c.height = s;
  const g = c.getContext('2d');
  g.fillStyle = th.grass; g.fillRect(0, 0, s, s);
  // mown stripes
  if (theme !== 'desert') {
    g.fillStyle = th.grass2;
    for (let i = 0; i < s; i += 64) g.fillRect(i, 0, 32, s);
  }
  // speckle
  let seed = 3;
  const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
  for (let i = 0; i < 900; i++) {
    g.fillStyle = rnd() < 0.5 ? 'rgba(0,0,0,0.05)' : 'rgba(255,255,255,0.05)';
    const r = 1 + rnd() * 3;
    g.beginPath(); g.arc(rnd() * s, rnd() * s, r, 0, 7); g.fill();
  }
  const p = ctx.createPattern(c, 'repeat');
  p.setTransform(new DOMMatrix().scale(0.25)); // 4 texels per metre
  return p;
}

// ---------------------------------------------------------------------------------------
// Effects: skid marks (ring buffer of segments) and particles
const SKID_MAX = 7000;
const skids = new Float32Array(SKID_MAX * 5);
let skidHead = 0, skidCount = 0;
function addSkid(x1, y1, x2, y2, a) {
  const o = skidHead * 5;
  skids[o] = x1; skids[o + 1] = y1; skids[o + 2] = x2; skids[o + 3] = y2; skids[o + 4] = a;
  skidHead = (skidHead + 1) % SKID_MAX; skidCount = Math.min(SKID_MAX, skidCount + 1);
}
const parts = [];
function puff(x, y, vx, vy, kind, size = 1) {
  if (parts.length > 500) return;
  parts.push({ x, y, vx, vy, kind, t: 0, life: kind === 'spark' ? 0.35 : kind === 'dust' ? 0.9 : 1.3, s: size });
}

// ---------------------------------------------------------------------------------------
// Input: steering only. Keyboard arrows / A D, a gamepad stick or d-pad, or on a phone a
// slide: put a finger down anywhere and slide it left or right. How far you slide is how hard
// you turn; a deep slide drifts. The car accelerates by itself.
const keys = new Set();
const input = { steer: 0, analog: false };
const touch = { active: false, id: null, x0: 0, val: 0 };
window.addEventListener('keydown', (e) => {
  if (['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', ' '].includes(e.key)) e.preventDefault();
  if (e.repeat) return;
  keys.add(e.code);
  audio.unlock();
  onKey(e.code);
});
window.addEventListener('keyup', (e) => keys.delete(e.code));
window.addEventListener('blur', () => { keys.clear(); touch.id = null; touch.val = 0; });

function readInput() {
  const k = (...c) => c.some((x) => keys.has(x));
  const left = k('ArrowLeft', 'KeyA'), right = k('ArrowRight', 'KeyD');
  let analog = null;
  if (touch.id !== null) analog = ui.invert ? -touch.val : touch.val;
  const pads = navigator.getGamepads ? navigator.getGamepads() : [];
  let pl = false, pr = false;
  for (const p of pads) {
    if (!p) continue;
    const ax = p.axes[0] || 0;
    if (Math.abs(ax) > 0.15) analog = ax;
    if (p.buttons[14]?.pressed) pl = true;
    if (p.buttons[15]?.pressed) pr = true;
    if (p.buttons[9]?.pressed && !readInput.start) togglePause();
    readInput.start = !!p.buttons[9]?.pressed;
    if (p.buttons[0]?.pressed && (game.state === 'menu' || game.state === 'results') && !readInput.a) startRace();
    readInput.a = !!p.buttons[0]?.pressed;
  }
  const digital = ((right || pr) ? 1 : 0) - ((left || pl) ? 1 : 0);
  if (digital !== 0 || analog === null) { input.steer = digital; input.analog = false; }
  else { input.steer = Math.max(-1, Math.min(1, analog)); input.analog = true; }
  drawSlider();
}

// The slide: the first finger down steers. Its range is about a thumb's sweep; sliding past the
// end drags the centre along, so the thumb never runs out of room.
const sliderRange = () => Math.max(55, Math.min(120, W * 0.14));
cv.addEventListener('pointerdown', (e) => {
  if (e.pointerType === 'mouse' || touch.id !== null) return;
  if (!touch.active) { touch.active = true; document.body.classList.add('touch'); $('touch').hidden = game.state !== 'race'; }
  touch.id = e.pointerId; touch.x0 = e.clientX; touch.val = 0;
  audio.unlock();
});
cv.addEventListener('pointermove', (e) => {
  if (e.pointerId !== touch.id) return;
  const r = sliderRange();
  let d = (e.clientX - touch.x0) / r;
  if (d > 1) { touch.x0 = e.clientX - r; d = 1; }
  if (d < -1) { touch.x0 = e.clientX + r; d = -1; }
  touch.val = d;
});
for (const ev of ['pointerup', 'pointercancel']) cv.addEventListener(ev, (e) => { if (e.pointerId === touch.id) { touch.id = null; touch.val = 0; } });
window.addEventListener('touchstart', () => {
  if (!touch.active) { touch.active = true; document.body.classList.add('touch'); }
}, { passive: true });

function drawSlider() {
  if (!touch.active) return;
  const v = touch.id !== null ? touch.val : 0; // the knob follows the finger
  $('knob').style.transform = `translateX(${v * 98}px)`;
  $('slider').classList.toggle('on', touch.id !== null);
  $('slider').classList.toggle('deep', Math.abs(v) > 0.6);
}

// ---------------------------------------------------------------------------------------
// Sound: a synthesised engine with gears, tyre squeal, thumps and start beeps
const audio = {
  ctx: null, muted: store.get('muted', false),
  unlock() {
    if (this.ctx) { if (this.ctx.state === 'suspended') this.ctx.resume(); return; }
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    const a = this.ctx = new AC();
    this.master = a.createGain(); this.master.gain.value = this.muted ? 0 : 0.55; this.master.connect(a.destination);
    // engine: saw + square an octave down, through a lowpass that opens with throttle
    this.eng = a.createGain(); this.eng.gain.value = 0;
    this.lp = a.createBiquadFilter(); this.lp.type = 'lowpass'; this.lp.frequency.value = 600; this.lp.Q.value = 3;
    this.o1 = a.createOscillator(); this.o1.type = 'sawtooth';
    this.o2 = a.createOscillator(); this.o2.type = 'square';
    const g2 = a.createGain(); g2.gain.value = 0.5;
    this.o1.connect(this.lp); this.o2.connect(g2); g2.connect(this.lp); this.lp.connect(this.eng); this.eng.connect(this.master);
    this.o1.start(); this.o2.start();
    // rivals: one soft drone for the nearest car
    this.rv = a.createGain(); this.rv.gain.value = 0;
    this.ro = a.createOscillator(); this.ro.type = 'sawtooth';
    const rlp = a.createBiquadFilter(); rlp.type = 'lowpass'; rlp.frequency.value = 500;
    this.ro.connect(rlp); rlp.connect(this.rv); this.rv.connect(this.master); this.ro.start();
    // tyres: looping noise through a band-pass
    const len = a.sampleRate * 2, buf = a.createBuffer(1, len, a.sampleRate), d = buf.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    this.noise = buf;
    const src = a.createBufferSource(); src.buffer = buf; src.loop = true;
    this.bp = a.createBiquadFilter(); this.bp.type = 'bandpass'; this.bp.frequency.value = 900; this.bp.Q.value = 1.4;
    this.sq = a.createGain(); this.sq.gain.value = 0;
    src.connect(this.bp); this.bp.connect(this.sq); this.sq.connect(this.master); src.start();
  },
  toggleMute() {
    this.muted = !this.muted; store.set('muted', this.muted);
    if (this.master) this.master.gain.value = this.muted ? 0 : 0.55;
  },
  update(car, others, running) {
    if (!this.ctx) return;
    const now = this.ctx.currentTime;
    if (!car || !running) { this.eng.gain.setTargetAtTime(0, now, 0.1); this.sq.gain.setTargetAtTime(0, now, 0.05); this.rv.gain.setTargetAtTime(0, now, 0.1); return; }
    const kmh = Math.abs(forwardSpeed(car)) * 3.6;
    const gears = [0, 45, 80, 115, 150, 185, 400];
    let g = 0;
    while (g < gears.length - 2 && kmh > gears[g + 1]) g++;
    let frac = (kmh - gears[g]) / (gears[g + 1] - gears[g]);
    frac = Math.max(frac, car.wheelspin * 0.9, car.throttle > 0 && kmh < 3 ? 0.25 : 0);
    const f = 48 + frac * 105 + g * 7;
    this.o1.frequency.setTargetAtTime(f, now, 0.03);
    this.o2.frequency.setTargetAtTime(f / 2, now, 0.03);
    this.lp.frequency.setTargetAtTime(380 + car.throttle * 1300 + frac * 500, now, 0.05);
    this.eng.gain.setTargetAtTime(0.11 + car.throttle * 0.09, now, 0.05);
    this.sq.gain.setTargetAtTime(car.skid * 0.22, now, 0.04);
    this.bp.frequency.setTargetAtTime(700 + Math.abs(car.slipR) * 1400, now, 0.05);
    let near = null, nd = 1e9;
    for (const o of others) { const d = Math.hypot(o.x - car.x, o.y - car.y); if (d < nd) { nd = d; near = o; } }
    if (near) {
      const v = Math.abs(forwardSpeed(near)) * 3.6;
      this.ro.frequency.setTargetAtTime(55 + (v % 38) * 2.6 + v * 0.15, now, 0.05);
      this.rv.gain.setTargetAtTime(Math.max(0, 1 - nd / 60) * 0.06, now, 0.1);
    }
  },
  thump(power) {
    if (!this.ctx) return;
    const a = this.ctx, src = a.createBufferSource(); src.buffer = this.noise;
    const lp = a.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 260 + power * 500;
    const g = a.createGain(); g.gain.setValueAtTime(0.2 + power * 0.6, a.currentTime); g.gain.exponentialRampToValueAtTime(0.001, a.currentTime + 0.25);
    src.connect(lp); lp.connect(g); g.connect(this.master); src.start(); src.stop(a.currentTime + 0.3);
  },
  beep(freq, dur = 0.16, vol = 0.18) {
    if (!this.ctx) return;
    const a = this.ctx, o = a.createOscillator(), g = a.createGain();
    o.type = 'square'; o.frequency.value = freq;
    g.gain.setValueAtTime(vol, a.currentTime); g.gain.exponentialRampToValueAtTime(0.001, a.currentTime + dur);
    o.connect(g); g.connect(this.master); o.start(); o.stop(a.currentTime + dur + 0.02);
  },
  whoosh() {
    if (!this.ctx) return;
    const a = this.ctx, src = a.createBufferSource(); src.buffer = this.noise;
    const bp = a.createBiquadFilter(); bp.type = 'bandpass'; bp.Q.value = 2;
    bp.frequency.setValueAtTime(400, a.currentTime); bp.frequency.exponentialRampToValueAtTime(2400, a.currentTime + 0.4);
    const g = a.createGain(); g.gain.setValueAtTime(0.25, a.currentTime); g.gain.exponentialRampToValueAtTime(0.001, a.currentTime + 0.5);
    src.connect(bp); bp.connect(g); g.connect(this.master); src.start(); src.stop(a.currentTime + 0.55);
  },
};

// ---------------------------------------------------------------------------------------
// Game state
const game = {
  state: 'menu', race: null, player: null, cam: { x: 0, y: 0, span: 70, rot: 0, shake: 0 },
  banner: { text: '', sub: '', t: 0 }, countdown: 4, ghost: null, rec: null, menuT: 0,
};

function startRace() {
  buildWorld(ui.track);
  const trial = ui.mode === 'trial';
  const race = makeRace(world.t, {
    tuning: tuning, rivals: trial ? 0 : 5, mode: ui.mode,
    laps: trial ? 999 : world.def.laps, playerSlot: trial ? 0 : 3,
  });
  race.tun = tuning; // live: the tuning panel edits it during the race
  game.race = race;
  game.player = race.cars.find((c) => c.isPlayer);
  skidHead = skidCount = 0; parts.length = 0;
  const p = game.player;
  Object.assign(game.cam, { x: p.x + Math.cos(p.h) * 20, y: p.y + Math.sin(p.h) * 20, span: 55, rot: -p.h - Math.PI / 2, shake: 0 });
  game.countdown = 4;
  game.ghost = trial ? store.get('ghost.' + world.def.id, null) : null;
  game.rec = trial ? [] : null;
  game.state = 'race';
  $('menu').hidden = true; $('results').hidden = true; $('pause').hidden = true;
  $('hud').hidden = false; $('touch').hidden = !touch.active;
  $('posbox').hidden = trial; $('board').hidden = trial;
  audio.unlock();
}

function toMenu() {
  game.state = 'menu';
  $('menu').hidden = false; $('hud').hidden = true; $('results').hidden = true; $('pause').hidden = true; $('touch').hidden = true;
  renderMenu();
}

function togglePause() {
  if (game.state === 'race') { game.state = 'pause'; $('pause').hidden = false; }
  else if (game.state === 'pause') { game.state = 'race'; $('pause').hidden = true; }
}

function onKey(code) {
  if (code === 'Escape' || code === 'KeyP') { if (game.state === 'race' || game.state === 'pause') togglePause(); else if (game.state === 'results') toMenu(); }
  if (code === 'KeyR' && game.state === 'race' && game.race.time > 0) { resetCar(world.t, game.player); game.banner = { text: '', sub: '', t: 0 }; }
  if (code === 'KeyC') { ui.cam = ui.cam === 'north' ? 'chase' : 'north'; store.set('cam2', ui.cam); flash(ui.cam === 'north' ? 'Map camera' : 'Chase camera', '', 0.9, true); }
  if (code === 'KeyT') { $('tune').hidden = !$('tune').hidden; }
  if (code === 'KeyM') audio.toggleMute();
  if (code === 'Enter' || code === 'Space') {
    if (game.state === 'menu') { ui.mode = 'race'; startRace(); }
    else if (game.state === 'results') startRace();
  }
}

function flash(text, sub = '', dur = 1.2, small = false) {
  game.banner = { text, sub, t: dur, small };
}

// ---------------------------------------------------------------------------------------
// Simulation tick
const TICK = 1 / 120;
let acc = 0, last = performance.now();

function tick(dt) {
  const race = game.race, p = game.player;
  readInput();
  p.in.steer = p.finished ? 0 : input.steer; p.in.analog = input.analog;

  // countdown beeps
  const before = race.time;
  const events = stepRace(race, dt);
  if (before < 0) {
    for (const s of [-3, -2, -1]) if (before < s && race.time >= s) { audio.beep(440); flash(String(-s), '', 0.8); }
    if (race.time >= 0) { audio.beep(880, 0.4, 0.22); flash('GO', touch.active ? 'slide your finger to turn · slide far to drift' : 'hold ← → to turn · hold longer to drift', 1.6); }
  }
  for (const e of events) {
    if (e.car !== p) continue;
    if (e.type === 'lap') {
      const pb = p.bestLap === e.time && p.lapTimes.length > 1;
      if (game.rec) {
        const old = game.ghost;
        if (!old || e.time < old.time) { game.ghost = { time: e.time, pts: game.rec }; store.set('ghost.' + world.def.id, game.ghost); }
        game.rec = [];
      }
      const best = store.get('best.' + world.def.id, 0);
      if (!best || e.time < best) store.set('best.' + world.def.id, e.time);
      if (race.mode === 'race' && p.lap === race.laps) flash('Final lap', fmt(e.time), 1.6);
      else flash(fmt(e.time), pb ? 'best lap' : (race.mode === 'race' ? `lap ${p.lap} / ${race.laps}` : ''), 1.6, true);
    }
    if (e.type === 'lap' && race.mode === 'trial' && game.rec === null) game.rec = [];
    if (e.type === 'finish') {
      flash(ordinal(e.place), 'finish', 3);
      audio.beep(660, 0.2); setTimeout(() => audio.beep(990, 0.4), 180);
      setTimeout(showResults, 2600);
    }
  }
  // ghost recording: every 4 ticks (30 Hz)
  if (game.rec && p.lap > 0) {
    game.rec.tick = (game.rec.tick || 0) + 1;
    if (game.rec.tick % 4 === 0) game.rec.push([+p.x.toFixed(2), +p.y.toFixed(2), +p.h.toFixed(3)]);
  }

  // effects per car
  for (const c of race.cars) {
    const ch = Math.cos(c.h), sh = Math.sin(c.h);
    const rx = c.x - ch * 1.3, ry = c.y - sh * 1.3;
    const wl = [rx + sh * 0.78, ry - ch * 0.78], wr = [rx - sh * 0.78, ry + ch * 0.78];
    if (c.prevW && c.skid > 0.12 && c.surface !== 'grass') {
      addSkid(c.prevW[0], c.prevW[1], wl[0], wl[1], c.skid);
      addSkid(c.prevW[2], c.prevW[3], wr[0], wr[1], c.skid);
    }
    c.prevW = [wl[0], wl[1], wr[0], wr[1]];
    const spd = Math.hypot(c.vx, c.vy);
    if (c.skid > 0.35 && Math.random() < c.skid * 0.3) puff(Math.random() < 0.5 ? wl[0] : wr[0], Math.random() < 0.5 ? wl[1] : wr[1], c.vx * 0.2, c.vy * 0.2, 'smoke', 0.8 + c.skid);
    if (c.surface === 'grass' && spd > 6 && Math.random() < 0.5) puff(rx, ry, -c.vx * 0.1 + (Math.random() - 0.5) * 3, -c.vy * 0.1 + (Math.random() - 0.5) * 3, 'dust', 1);
    if (c.boost > 0 && Math.random() < 0.6) puff(c.x - ch * 2.3, c.y - sh * 2.3, -ch * 8, -sh * 8, 'flame', 1);
    if (c.hit > 0.15) {
      for (let i = 0; i < 6 * c.hit; i++) puff(c.x + (Math.random() - 0.5) * 3, c.y + (Math.random() - 0.5) * 3, (Math.random() - 0.5) * 14, (Math.random() - 0.5) * 14, 'spark', 1);
      if (c === p) { game.cam.shake = Math.max(game.cam.shake, c.hit); audio.thump(c.hit); }
      else if (Math.hypot(c.x - p.x, c.y - p.y) < 30) audio.thump(c.hit * 0.4);
    }
    c.hit = 0;
    if (c !== p) c.boostFired = false;
    // boost kick: sound + flash once
    if (c === p) {
      if (c.boostFired) { c.boostFired = false; audio.whoosh(); flash(c.boostPower >= 1 ? 'Super boost' : 'Boost', '', 0.6, true); game.cam.kick = c.boostPower; }
    }
  }
  for (let i = parts.length - 1; i >= 0; i--) {
    const q = parts[i];
    q.t += dt; q.x += q.vx * dt; q.y += q.vy * dt; q.vx *= 1 - dt * 2; q.vy *= 1 - dt * 2;
    if (q.t > q.life) parts.splice(i, 1);
  }
}

function showResults() {
  if (game.state !== 'race' && game.state !== 'pause') return;
  game.state = 'results';
  const race = game.race;
  const order = standings(race);
  const p = game.player;
  $('restitle').textContent = p.finished ? `${ordinal(p.place)} place` : 'Finish';
  $('ressub').textContent = `${world.def.name} · ${race.laps} laps`;
  const leader = race.finishOrder[0];
  let html = '<tr><th>#</th><th>Driver</th><th>Time</th><th>Best lap</th></tr>';
  order.forEach((c, i) => {
    const time = c.finished ? (c === leader ? fmt(c.finishTime) : '+' + (c.finishTime - leader.finishTime).toFixed(2)) : 'racing';
    html += `<tr class="${c.isPlayer ? 'me' : ''}"><td>${i + 1}</td><td><span class="sw" style="background:${c.color}"></span>${c.name}</td><td>${time}</td><td>${c.bestLap ? fmt(c.bestLap) : '-'}</td></tr>`;
  });
  $('restable').innerHTML = html;
  $('results').hidden = false; $('touch').hidden = true;
}

const fmt = (t) => {
  if (!t && t !== 0) return '-';
  const m = Math.floor(t / 60), s = t - m * 60;
  return `${m}:${s.toFixed(2).padStart(5, '0')}`;
};
const ordinal = (n) => n + (['th', 'st', 'nd', 'rd'][(n % 100 > 10 && n % 100 < 14) ? 0 : n % 10] || 'th');

// ---------------------------------------------------------------------------------------
// Camera
function updateCamera(dt) {
  const p = game.player, cam = game.cam;
  const spd = Math.hypot(p.vx, p.vy);
  const chase = ui.cam === 'chase';
  // look ahead along the travel, so the corner shows up early
  const la = chase ? Math.min(10 + spd * 0.45, cam.span * 0.28) : Math.min(1, spd / 45) * 0.55 * spd;
  const dir = spd > 3 ? Math.atan2(p.vy, p.vx) : p.h;
  const tx = p.x + Math.cos(dir) * la, ty = p.y + Math.sin(dir) * la;
  const k = 1 - Math.exp(-dt * 6);
  cam.x += (tx - cam.x) * k; cam.y += (ty - cam.y) * k;
  const short = Math.min(W, H) / Math.max(W, H);
  cam.kick = Math.max(0, (cam.kick || 0) - dt * 1.2);
  const span = (34 + spd * 0.7 + cam.kick * 12) * (chase ? 1 : 1.25) * ui.zoom * (0.8 + 0.2 / Math.max(0.5, short));
  cam.span += (span - cam.span) * (1 - Math.exp(-dt * 2));
  // the chase camera turns with the direction of travel (a slide doesn't swing the world),
  // so left on the keys is always left on the screen
  const want = chase ? -dir - Math.PI / 2 : 0;
  let d = want - cam.rot;
  while (d > Math.PI) d -= 2 * Math.PI;
  while (d < -Math.PI) d += 2 * Math.PI;
  cam.rot += d * (1 - Math.exp(-dt * 4));
  cam.shake = Math.max(0, cam.shake - dt * 2.5);
}

// ---------------------------------------------------------------------------------------
// Drawing
function draw(now) {
  const cam = game.cam;
  ctx.setTransform(DPR, 0, 0, DPR, 0, 0);
  const scale = Math.min(W, H) / cam.span;
  ctx.save();
  ctx.translate(W / 2, H / 2);
  if (cam.shake > 0) ctx.translate((Math.random() - 0.5) * cam.shake * 14, (Math.random() - 0.5) * cam.shake * 14);
  ctx.scale(scale, scale);
  ctx.rotate(cam.rot);
  ctx.translate(-cam.x, -cam.y);
  const viewR = Math.hypot(W, H) / scale / 2 + 10;

  const { t, th } = world;
  // ground
  ctx.fillStyle = world.grassPat;
  ctx.fillRect(cam.x - viewR, cam.y - viewR, viewR * 2, viewR * 2);
  // sand run-off strip just inside the walls
  ctx.lineJoin = 'round';
  ctx.strokeStyle = th.sand; ctx.lineWidth = 3.2;
  ctx.stroke(world.runoffL); ctx.stroke(world.runoffR);
  // tyre walls: stacked black tyres with a coloured band, clearly not a kerb
  ctx.lineWidth = 1.5; ctx.strokeStyle = '#1f2125';
  ctx.stroke(world.wallL); ctx.stroke(world.wallR);
  ctx.lineWidth = 1.0; ctx.setLineDash([0.9, 0.25]); ctx.strokeStyle = '#3a3d43';
  ctx.stroke(world.wallL); ctx.stroke(world.wallR); ctx.setLineDash([]);
  ctx.lineWidth = 0.35; ctx.strokeStyle = th.wall[1];
  ctx.stroke(world.wallL); ctx.stroke(world.wallR);
  // road
  ctx.fillStyle = th.road; ctx.fill(world.road, 'evenodd');
  // kerbs
  ctx.lineCap = 'butt';
  ctx.lineWidth = 1.4; ctx.strokeStyle = '#f2f0ea'; ctx.stroke(world.kerbs);
  ctx.setLineDash([1.6, 1.6]); ctx.strokeStyle = '#d63a2f'; ctx.stroke(world.kerbs); ctx.setLineDash([]);
  // edge lines
  ctx.lineWidth = 0.28; ctx.strokeStyle = 'rgba(255,255,255,0.75)';
  ctx.stroke(world.leftLine); ctx.stroke(world.rightLine);
  drawStartLine(t);

  // skid marks
  ctx.lineCap = 'round'; ctx.lineWidth = 0.42;
  for (const band of [0.25, 0.5, 0.75, 1.01]) {
    ctx.beginPath();
    for (let n = 0; n < skidCount; n++) {
      const o = n * 5, a = skids[o + 4];
      if (a >= band || a < band - 0.25) continue;
      const x1 = skids[o];
      if (Math.abs(x1 - cam.x) > viewR || Math.abs(skids[o + 1] - cam.y) > viewR) continue;
      ctx.moveTo(x1, skids[o + 1]); ctx.lineTo(skids[o + 2], skids[o + 3]);
    }
    ctx.strokeStyle = `rgba(28,28,30,${0.12 + band * 0.3})`;
    ctx.stroke();
  }

  drawStand(world.stand);

  // ghost
  if (game.ghost && game.race && game.race.mode === 'trial' && game.player.lap > 0) {
    const i = Math.floor((game.race.time - game.player.lapStart) * 30);
    const g = game.ghost.pts[Math.min(i, game.ghost.pts.length - 1)];
    if (g) { ctx.globalAlpha = 0.38; drawCar({ x: g[0], y: g[1], h: g[2], color: '#ffffff', steer: 0, brake: 0 }, true); ctx.globalAlpha = 1; }
  }

  // cars (shadows first so they never sit on top of another car)
  const cars = game.race ? game.race.cars : [];
  for (const c of cars) drawShadow(c);
  for (const c of cars) drawCar(c);

  // particles
  for (const q of parts) {
    const f = q.t / q.life;
    if (q.kind === 'smoke') { ctx.fillStyle = `rgba(235,235,235,${0.16 * (1 - f) * (1 - f)})`; circle(q.x, q.y, (0.6 + f * 2.2) * q.s); }
    else if (q.kind === 'dust') { ctx.fillStyle = `rgba(150,120,70,${0.4 * (1 - f)})`; circle(q.x, q.y, 0.6 + f * 2.2); }
    else if (q.kind === 'flame') { ctx.fillStyle = `rgba(255,${180 - f * 120},60,${0.8 * (1 - f)})`; circle(q.x, q.y, 0.5 + f * 0.8); }
    else { ctx.fillStyle = `rgba(255,220,120,${1 - f})`; circle(q.x, q.y, 0.18); }
  }

  // scenery on top: tree canopies overhang
  for (const pr of world.props) {
    if (Math.abs(pr.x - cam.x) > viewR || Math.abs(pr.y - cam.y) > viewR) continue;
    ctx.fillStyle = 'rgba(0,0,0,0.18)'; circle(pr.x + pr.r * 0.35, pr.y + pr.r * 0.45, pr.r);
    ctx.fillStyle = pr.c; circle(pr.x, pr.y, pr.r);
    ctx.fillStyle = 'rgba(255,255,255,0.12)'; circle(pr.x - pr.r * 0.3, pr.y - pr.r * 0.3, pr.r * 0.55);
  }
  ctx.restore();
}

function circle(x, y, r) { ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill(); }

function drawStartLine(t) {
  const i = 0, sq = 1;
  ctx.save();
  ctx.translate(t.x[i], t.y[i]);
  ctx.rotate(Math.atan2(t.ty[i], t.tx[i]));
  const n = Math.round(t.width / sq);
  for (let r = 0; r < 2; r++) for (let k = 0; k < n; k++) {
    ctx.fillStyle = (r + k) % 2 ? '#1b1b1e' : '#f4f4f0';
    ctx.fillRect(-r * sq - sq / 2, -t.half + k * sq, sq, sq);
  }
  ctx.restore();
  // grid boxes
  ctx.strokeStyle = 'rgba(255,255,255,0.6)'; ctx.lineWidth = 0.22;
  for (let s = 0; s < 6; s++) {
    const back = 8 + s * 7.5, k = (t.N - Math.round(back / t.ds)) % t.N;
    const side = s % 2 === 0 ? -3.2 : 3.2;
    const x = t.x[k] + t.nx[k] * side, y = t.y[k] + t.ny[k] * side;
    ctx.save(); ctx.translate(x, y); ctx.rotate(Math.atan2(t.ty[k], t.tx[k]));
    ctx.beginPath(); ctx.moveTo(2.8, -1.4); ctx.lineTo(2.8, 1.4); ctx.moveTo(2.8, -1.4); ctx.lineTo(1.6, -1.4); ctx.moveTo(2.8, 1.4); ctx.lineTo(1.6, 1.4); ctx.stroke();
    ctx.restore();
  }
}

const CROWD = ['#e74c3c', '#f1c40f', '#3498db', '#ecf0f1', '#2ecc71', '#9b59b6'];
function drawStand(s) {
  ctx.save();
  ctx.translate(s.x, s.y); ctx.rotate(s.h);
  ctx.fillStyle = 'rgba(0,0,0,0.22)'; ctx.fillRect(-s.len / 2 + 1.2, -s.dep / 2 + 1.6, s.len, s.dep);
  ctx.fillStyle = '#9aa1ab'; ctx.fillRect(-s.len / 2, -s.dep / 2, s.len, s.dep);
  ctx.fillStyle = '#80868f';
  for (let r = 0; r < 4; r++) ctx.fillRect(-s.len / 2, -s.dep / 2 + r * s.dep / 4, s.len, 0.3);
  for (const [x, y, c] of s.crowd) { ctx.fillStyle = CROWD[c]; ctx.fillRect(x - 0.3, y - 0.3, 0.6, 0.6); }
  ctx.fillStyle = '#e9ecef'; ctx.fillRect(-s.len / 2, -s.dep / 2 - 1.2, s.len, 1.2); // roof edge
  ctx.restore();
}

function drawShadow(c) {
  ctx.save();
  ctx.translate(c.x + 0.45, c.y + 0.6); ctx.rotate(c.h);
  ctx.fillStyle = 'rgba(0,0,0,0.28)';
  roundRect(-CAR.length / 2, -CAR.widthM / 2, CAR.length, CAR.widthM, 0.7); ctx.fill();
  ctx.restore();
}

function roundRect(x, y, w, h, r) {
  ctx.beginPath();
  ctx.moveTo(x + r, y); ctx.lineTo(x + w - r, y); ctx.quadraticCurveTo(x + w, y, x + w, y + r);
  ctx.lineTo(x + w, y + h - r); ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  ctx.lineTo(x + r, y + h); ctx.quadraticCurveTo(x, y + h, x, y + h - r);
  ctx.lineTo(x, y + r); ctx.quadraticCurveTo(x, y, x + r, y);
}

function drawCar(c, ghost = false) {
  const L = CAR.length, Wd = CAR.widthM;
  ctx.save();
  ctx.translate(c.x, c.y); ctx.rotate(c.h);
  // wheels
  ctx.fillStyle = '#17181b';
  const wheel = (x, y, a) => { ctx.save(); ctx.translate(x, y); ctx.rotate(a); ctx.fillRect(-0.38, -0.17, 0.76, 0.34); ctx.restore(); };
  wheel(1.25, -0.88, c.steer); wheel(1.25, 0.88, c.steer); wheel(-1.3, -0.9, 0); wheel(-1.3, 0.9, 0);
  // body
  ctx.fillStyle = c.color;
  roundRect(-L / 2, -Wd / 2 + 0.08, L, Wd - 0.16, 0.65); ctx.fill();
  if (!ghost) {
    // side shading for a bit of volume
    ctx.fillStyle = 'rgba(0,0,0,0.16)'; ctx.fillRect(-L / 2 + 0.4, Wd / 2 - 0.42, L - 0.8, 0.3);
    ctx.fillStyle = 'rgba(255,255,255,0.18)'; ctx.fillRect(-L / 2 + 0.4, -Wd / 2 + 0.12, L - 0.8, 0.26);
    // racing stripe
    ctx.fillStyle = 'rgba(255,255,255,0.85)'; ctx.fillRect(-L / 2 + 0.2, -0.16, L - 0.4, 0.32);
    // cockpit glass
    ctx.fillStyle = '#1e2733';
    ctx.beginPath(); ctx.moveTo(0.75, -0.66); ctx.lineTo(0.75, 0.66); ctx.lineTo(-0.55, 0.6); ctx.lineTo(-0.55, -0.6); ctx.closePath(); ctx.fill();
    ctx.fillStyle = 'rgba(160,200,255,0.35)';
    ctx.beginPath(); ctx.moveTo(0.75, -0.66); ctx.lineTo(0.75, -0.1); ctx.lineTo(0.2, -0.62); ctx.closePath(); ctx.fill();
    // lights
    ctx.fillStyle = '#fff6d0'; ctx.fillRect(L / 2 - 0.22, -0.78, 0.18, 0.36); ctx.fillRect(L / 2 - 0.22, 0.42, 0.18, 0.36);
    const braking = !!c.drifting;
    ctx.fillStyle = braking ? '#ff2a2a' : '#7a1d1d';
    ctx.fillRect(-L / 2 + 0.02, -0.8, 0.16, 0.42); ctx.fillRect(-L / 2 + 0.02, 0.38, 0.16, 0.42);
    if (braking) { ctx.fillStyle = 'rgba(255,40,40,0.25)'; circle(-L / 2 - 0.3, -0.6, 0.6); circle(-L / 2 - 0.3, 0.6, 0.6); }
    if (c.isPlayer) { // a small chevron on the roof marks your car
      ctx.fillStyle = '#ffffff';
      ctx.beginPath(); ctx.moveTo(-0.7, -0.38); ctx.lineTo(-1.1, 0); ctx.lineTo(-0.7, 0.38); ctx.lineTo(-0.88, 0); ctx.closePath(); ctx.fill();
    }
  }
  ctx.restore();
}

// ---------------------------------------------------------------------------------------
// HUD
const hudEl = { pos: $('pos'), lap: $('lap'), laptime: $('laptime'), lapsub: $('lapsub'), board: $('board'), speed: $('speed'), rev: $('rev'), drow: $('driftrow'), dbar: $('driftbar'), dlabel: $('driftlabel'), banner: $('banner') };
let boardT = 0;
function updateHUD(dt) {
  const race = game.race, p = game.player;
  const order = standings(race);
  const trial = race.mode === 'trial';
  hudEl.pos.innerHTML = `${p.place}<i>/${race.cars.length}</i>`;
  hudEl.lap.innerHTML = trial ? `${Math.max(1, p.lap)}` : `${Math.min(race.laps, Math.max(1, p.lap))}<i>/${race.laps}</i>`;
  const cur = race.time < 0 ? 0 : (p.finished ? p.finishTime - p.lapStart : race.time - (p.lap > 0 ? p.lapStart : 0));
  hudEl.laptime.textContent = fmt(Math.max(0, p.lap > 0 ? cur : 0));
  const best = store.get('best.' + world.def.id, 0);
  hudEl.lapsub.innerHTML = `last ${fmt(p.lastLap || null)} · best ${fmt(p.bestLap || null)}` + (best ? ` · <span class="pb">record ${fmt(best)}</span>` : '');
  const kmh = Math.abs(forwardSpeed(p)) * 3.6;
  hudEl.speed.innerHTML = `${Math.round(kmh)}<i>KM/H</i>`;
  hudEl.rev.style.width = `${Math.min(100, kmh / 2)}%`;
  hudEl.drow.className = p.boost > 0 ? 'boost' : p.drift > 0.05 ? 'on' : '';
  hudEl.dbar.style.width = `${Math.min(1, p.boost > 0 ? p.boost / p.boostMax : p.drift) * 100}%`;
  hudEl.dlabel.textContent = p.boost > 0 ? 'BOOST' : p.drift >= 1 ? 'SUPER' : p.drift >= 0.45 ? 'BOOST READY' : 'DRIFT';
  boardT -= dt;
  if (!trial && boardT <= 0) {
    boardT = 0.25;
    const lead = order[0];
    hudEl.board.innerHTML = order.map((c) => {
      let gap = '';
      if (c !== lead) {
        const dl = (lead.lap * race.track.N + lead.idx) - (c.lap * race.track.N + c.idx);
        gap = '+' + (dl * race.track.ds / Math.max(15, Math.hypot(c.vx, c.vy))).toFixed(1);
      }
      return `<div class="${c.isPlayer ? 'me' : ''}"><span class="sw" style="background:${c.color}"></span>${c.place}. ${c.name}<span class="gap">${c.finished ? '🏁' : gap}</span></div>`;
    }).join('');
  }
  const b = game.banner;
  if (b.t > 0) {
    b.t -= dt;
    hudEl.banner.innerHTML = `${b.text}${b.sub ? `<small>${b.sub}</small>` : ''}`;
    hudEl.banner.style.fontSize = b.small ? '40px' : '';
    hudEl.banner.classList.add('show');
  } else hudEl.banner.classList.remove('show');
  drawMini();
}

const mini = $('mini'), mctx = mini.getContext('2d');
function drawMini() {
  const r = mini.getBoundingClientRect();
  if (mini.width !== Math.round(r.width * DPR)) { mini.width = Math.round(r.width * DPR); mini.height = Math.round(r.height * DPR); }
  const { t, bounds } = world;
  const w = mini.width, h = mini.height, pad = 10 * DPR;
  const s = Math.min((w - 2 * pad) / (bounds.maxx - bounds.minx), (h - 2 * pad) / (bounds.maxy - bounds.miny));
  const ox = (w - (bounds.maxx - bounds.minx) * s) / 2 - bounds.minx * s, oy = (h - (bounds.maxy - bounds.miny) * s) / 2 - bounds.miny * s;
  mctx.clearRect(0, 0, w, h);
  mctx.lineJoin = 'round';
  mctx.beginPath();
  for (let i = 0; i <= t.N; i += 2) { const k = i % t.N; const x = t.x[k] * s + ox, y = t.y[k] * s + oy; i ? mctx.lineTo(x, y) : mctx.moveTo(x, y); }
  mctx.closePath();
  mctx.strokeStyle = 'rgba(0,0,0,0.45)'; mctx.lineWidth = 7 * DPR; mctx.stroke();
  mctx.strokeStyle = 'rgba(255,255,255,0.9)'; mctx.lineWidth = 3 * DPR; mctx.stroke();
  mctx.fillStyle = '#fff';
  mctx.fillRect(t.x[0] * s + ox - 1.5 * DPR, t.y[0] * s + oy - 4 * DPR, 3 * DPR, 8 * DPR);
  for (const c of game.race.cars) {
    mctx.fillStyle = c.color; mctx.strokeStyle = '#fff'; mctx.lineWidth = 1.5 * DPR;
    mctx.beginPath(); mctx.arc(c.x * s + ox, c.y * s + oy, (c.isPlayer ? 5 : 3.5) * DPR, 0, 7); mctx.fill(); if (c.isPlayer) mctx.stroke();
  }
}

// ---------------------------------------------------------------------------------------
// Menu
function renderMenu() {
  const best = store.get('best.' + TRACKS[ui.track].id, 0);
  $('record').textContent = best ? `Lap record ${fmt(best)}` : '';
  if (!world || world.def !== TRACKS[ui.track]) buildWorld(ui.track);
}
function syncInvert() {
  for (const id of ['invert', 'invert2']) $(id).textContent = `Slide: ${ui.invert ? 'inverted' : 'normal'}`;
}
for (const id of ['invert', 'invert2']) $(id).onclick = () => { ui.invert = !ui.invert; store.set('invert', ui.invert); syncInvert(); };
syncInvert();
$('start').onclick = () => { ui.mode = 'race'; startRace(); };
$('trial').onclick = () => { ui.mode = 'trial'; startRace(); };
$('resume').onclick = togglePause;
$('pausebtn').onclick = togglePause;
$('restart').onclick = startRace;
$('tomenu').onclick = toMenu;
$('again').onclick = startRace;
$('resmenu').onclick = toMenu;

// ---------------------------------------------------------------------------------------
// Tuning panel (T): every handling number, live
const TUNE_UI = [
  ['top', 'Top speed (m/s)', 25, 60, 1], ['accel', 'Acceleration', 0.2, 1.2, 0.02],
  ['grip', 'Turn rate, tap', 0.6, 2, 0.05], ['drift', 'Turn rate, held (drift)', 1.4, 3.5, 0.05],
  ['driftDelay', 'Hold time to full drift (s)', 0.2, 1.2, 0.05], ['slide', 'Slide (lower: wider)', 1, 8, 0.1],
  ['assist', 'Road assist', 0, 1.5, 0.05], ['boost', 'Boost strength', 0, 2.5, 0.05],
];
function renderTune() {
  const el = $('tune');
  el.innerHTML = '<h3>Handling</h3>' + TUNE_UI.map(([k, label, lo, hi, st]) =>
    `<label><span>${label}</span><output id="o_${k}">${tuning[k]}</output><input type="range" min="${lo}" max="${hi}" step="${st}" value="${tuning[k]}" data-k="${k}"></label>`).join('') +
    `<label><span>Camera zoom</span><output id="o_zoom">${ui.zoom}</output><input type="range" min="0.6" max="1.6" step="0.05" value="${ui.zoom}" data-k="zoom"></label>` +
    '<button class="btn ghost" id="tunereset" style="padding:7px 12px;font-size:12px">Reset</button><p>Saved in this browser. <kbd>T</kbd> hides this panel.</p>';
  for (const inp of el.querySelectorAll('input')) {
    inp.oninput = () => {
      const k = inp.dataset.k, v = +inp.value;
      if (k === 'zoom') { ui.zoom = v; store.set('zoom', v); } else { tuning[k] = v; store.set('tuning2', tuning); }
      $('o_' + k).textContent = v;
    };
  }
  $('tunereset').onclick = () => { Object.assign(tuning, DEFAULT_TUNING); ui.zoom = 1; store.set('tuning2', {}); store.set('zoom', 1); renderTune(); };
}
renderTune();
for (const ev of ['keydown', 'keyup']) $('tune').addEventListener(ev, (e) => { if (e.target.tagName === 'INPUT') e.target.blur(); });

// ---------------------------------------------------------------------------------------
// Main loop
function frame(now) {
  let dt = Math.min(0.1, (now - last) / 1000);
  last = now;
  if (game.state === 'race' || game.state === 'results') {
    acc += dt;
    let n = 0;
    while (acc >= TICK && n < 12) { tick(TICK); acc -= TICK; n++; }
    if (n === 12) acc = 0;
    updateCamera(dt);
    updateHUD(dt);
    audio.update(game.player, game.race.cars.filter((c) => c !== game.player), true);
  } else {
    audio.update(null, [], false);
    if (game.state === 'menu') menuFly(dt);
  }
  draw(now);
  requestAnimationFrame(frame);
}

// Attract mode behind the menu: the camera drifts along the racing line
function menuFly(dt) {
  game.menuT += dt;
  const t = world.t;
  const i = Math.floor(game.menuT * 18 / t.ds) % t.N;
  const cam = game.cam;
  cam.x += (t.lx[i] - cam.x) * Math.min(1, dt * 1.5);
  cam.y += (t.ly[i] - cam.y) * Math.min(1, dt * 1.5);
  cam.span = 90; cam.rot = 0;
  game.race = null;
}

renderMenu();
game.cam.x = world.t.x[0]; game.cam.y = world.t.y[0];
// test hook for the headless playtest
window.__skid = { game, ui, tuning, startRace, input, keys };
requestAnimationFrame(frame);
