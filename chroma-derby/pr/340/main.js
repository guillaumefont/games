// Chroma Derby: rendering, input, sound and HUD. All the rules are in sim.js.
import * as THREE from 'three';
import {
  DT, W, RW, createRace, stepRace, trackPoint, profile, uMax, places, autopilotInput, slamTarget,
  MAX_SPEED, BOOST_SPEED, mulberry32,
} from './sim.js';

const params = new URLSearchParams(location.search);
const AUTOPLAY = params.has('autoplay');
const SEED = Number(params.get('seed')) || (AUTOPLAY ? 7 : (Date.now() & 0xffff));

// ---------- renderer and scene ----------
const canvas = document.getElementById('c');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, preserveDrawingBuffer: AUTOPLAY });
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 0.92;
const scene = new THREE.Scene();
const FOG = new THREE.Color(0xffc2dc);
scene.fog = new THREE.Fog(FOG, 260, 1500);
const camera = new THREE.PerspectiveCamera(72, 1, 0.5, 4000);

// candy sky: a gradient dome with a sun glow
const sky = new THREE.Mesh(new THREE.SphereGeometry(3000, 32, 16), new THREE.ShaderMaterial({
  side: THREE.BackSide, depthWrite: false, fog: false,
  uniforms: { sunDir: { value: new THREE.Vector3(0.4, 0.35, 0.85).normalize() } },
  vertexShader: 'varying vec3 vDir; void main(){ vDir = normalize(position); vec4 p = modelViewMatrix*vec4(position,1.); gl_Position = projectionMatrix*p; }',
  fragmentShader: `varying vec3 vDir; uniform vec3 sunDir;
    void main(){ float y = vDir.y;
      vec3 low = vec3(1.0, 0.62, 0.80), mid = vec3(1.0, 0.86, 0.72), high = vec3(0.36, 0.86, 1.0), deep = vec3(0.55, 0.45, 1.0);
      vec3 c = y < 0. ? mix(low, deep, clamp(-y*1.6, 0., 1.)) : mix(mid, high, smoothstep(0.0, 0.55, y));
      c = mix(c, low, smoothstep(0.08, -0.05, y) * step(0., y) * .6);
      float sd = max(dot(vDir, sunDir), 0.);
      c += vec3(1.0, 0.95, 0.75) * (pow(sd, 400.) * 1.2 + pow(sd, 12.) * .25);
      gl_FragColor = vec4(c, 1.); }`,
}));
sky.renderOrder = -1;
scene.add(sky);
scene.add(new THREE.HemisphereLight(0xfff0ff, 0x7a5cff, 1.15));
const sun = new THREE.DirectionalLight(0xffffff, 1.9);
sun.position.set(400, 700, 600);
scene.add(sun);

const C = (hex) => new THREE.Color(hex);
const PALETTES = [
  { a: 0xff4fa3, b: 0xfff3f8, w1: 0x2ee6d6, w2: 0xffffff, line: 0xffe14d },
  { a: 0x2ee6d6, b: 0xf0fffd, w1: 0xff4fa3, w2: 0xffe14d, line: 0xff4fa3 },
  { a: 0xffd23f, b: 0xfff9e0, w1: 0x8a5cff, w2: 0xffffff, line: 0x2ee6d6 },
  { a: 0x9d7bff, b: 0xf4efff, w1: 0x9dff3e, w2: 0xff4fa3, line: 0xffe14d },
];
const RAINBOW = [0xff4f6d, 0xff9f2e, 0xffe14d, 0x7dff6a, 0x2ee6d6, 0x5f8bff, 0xb36bff];

let race, track, world, carViews;

// ---------- track mesh ----------
function buildTrackMesh(tr) {
  const group = new THREE.Group();
  const STEP = 2;
  const FLOOR = 14, ARC = 9; // points across the floor / along each wall
  const cols = ARC + FLOOR + ARC + 1;
  const pos = [], col = [], idx = [];
  const tmp = new THREE.Color();
  let rows = 0;
  const rowGap = [];
  for (let s = 0; s <= tr.length; s += STEP, rows++) {
    const f = tr.frame(s);
    const sec = tr.sections[f.sec];
    const pal = PALETTES[f.sec % PALETTES.length];
    const um = uMax(f.theta);
    const ribbon = f.theta < 0.3;
    rowGap.push(tr.isGap(s) || tr.isGap(s + STEP));
    for (let k = 0; k < cols; k++) {
      let u;
      if (k < ARC) u = -um + (um - W) * (k / ARC);
      else if (k < ARC + FLOOR) u = -W + (2 * W) * ((k - ARC) / FLOOR);
      else u = W + (um - W) * ((k - ARC - FLOOR) / ARC);
      const p = profile(u, f.theta);
      const x = f.P[0] + f.R[0] * p.x + f.N[0] * p.y;
      const y = f.P[1] + f.R[1] * p.x + f.N[1] * p.y;
      const z = f.P[2] + f.R[2] * p.x + f.N[2] * p.y;
      pos.push(x, y, z);
      const band = Math.floor(s / 10) % 2;
      const au = Math.abs(u);
      if (ribbon) {
        tmp.setHex(RAINBOW[Math.min(RAINBOW.length - 1, Math.floor(((u + um) / (2 * um)) * RAINBOW.length))]);
        if (band) tmp.lerp(C(0xffffff), 0.25);
      } else if (au <= W) {
        if (au > W - 0.9) tmp.setHex(pal.line);
        else if (au < 0.35 && Math.floor(s / 6) % 2) tmp.setHex(0xffffff);
        else tmp.setHex(band ? pal.a : pal.b);
      } else {
        const ck = (Math.floor(s / 8) + Math.floor((au - W) / 2.2)) % 2;
        tmp.setHex(au > um - 0.8 ? 0xffffff : ck ? pal.w1 : pal.w2);
      }
      if (sec.gap) tmp.setHex(0xffffff);
      col.push(tmp.r, tmp.g, tmp.b);
    }
  }
  for (let r = 0; r < rows - 1; r++) {
    if (rowGap[r]) continue;
    for (let k = 0; k < cols - 1; k++) {
      const a = r * cols + k, b = a + 1, c = a + cols, d = c + 1;
      idx.push(a, c, b, b, c, d);
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  g.setIndex(idx);
  g.computeVertexNormals();
  const m = new THREE.Mesh(g, new THREE.MeshStandardMaterial({ vertexColors: true, side: THREE.DoubleSide, roughness: 0.42, metalness: 0.05 }));
  group.add(m);

  // pads: jump kickers and boost strips, glowing decals that follow the surface
  for (const p of tr.pads) group.add(surfacePatch(tr, p.s0, p.s1, p.u0, p.u1, 0.08, padTexture(p.type)));
  // finish line and start line
  group.add(surfacePatch(tr, tr.finishS - 4, tr.finishS + 4, -W, W, 0.06, checkerTexture()));
  group.add(surfacePatch(tr, 36, 39, -W, W, 0.06, checkerTexture()));
  group.add(arch(tr, tr.finishS, 'FINISH'));
  group.add(arch(tr, 37, 'CHROMA DERBY'));
  // candy posts in the bowl
  const postGeo = new THREE.CylinderGeometry(1, 1, 1, 18, 1);
  const postMat = new THREE.MeshStandardMaterial({ map: stripeTexture(), roughness: 0.3 });
  for (const p of tr.posts) {
    const tp = trackPoint(tr, p.s, p.u, 0);
    const mesh = new THREE.Mesh(postGeo, postMat);
    mesh.scale.set(p.r, 7, p.r);
    orient(mesh, tp, 3.5);
    group.add(mesh);
    const ball = new THREE.Mesh(new THREE.SphereGeometry(p.r * 1.25, 16, 10), new THREE.MeshStandardMaterial({ color: RAINBOW[(p.s | 0) % RAINBOW.length], roughness: 0.25 }));
    orient(ball, tp, 7.5);
    group.add(ball);
  }
  return group;
}

function orient(obj, tp, lift) {
  const x = new THREE.Vector3(...tp.right).negate(), y = new THREE.Vector3(...tp.up), z = new THREE.Vector3(...tp.fwd);
  obj.quaternion.setFromRotationMatrix(new THREE.Matrix4().makeBasis(x, y, z));
  obj.position.set(...tp.pos).addScaledVector(y, lift);
}

function surfacePatch(tr, s0, s1, u0, u1, lift, tex) {
  const rows = Math.max(2, Math.ceil((s1 - s0) / 1.5)), cols = Math.max(2, Math.ceil((u1 - u0) / 1.5));
  const pos = [], uv = [], idx = [];
  for (let r = 0; r <= rows; r++) for (let k = 0; k <= cols; k++) {
    const tp = trackPoint(tr, s0 + (s1 - s0) * (r / rows), u0 + (u1 - u0) * (k / cols), lift);
    pos.push(...tp.pos); uv.push(k / cols, r / rows);
  }
  for (let r = 0; r < rows; r++) for (let k = 0; k < cols; k++) {
    const a = r * (cols + 1) + k, b = a + 1, c = a + cols + 1, d = c + 1;
    idx.push(a, c, b, b, c, d);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(idx);
  tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
  return new THREE.Mesh(g, new THREE.MeshBasicMaterial({ map: tex, side: THREE.DoubleSide, transparent: true, polygonOffset: true, polygonOffsetFactor: -2 }));
}

function canvasTex(w, h, draw) {
  const cv = document.createElement('canvas'); cv.width = w; cv.height = h;
  draw(cv.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(cv); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4;
  return t;
}
function padTexture(type) {
  const jump = type === 'jump';
  return canvasTex(128, 256, (g, w, h) => {
    g.fillStyle = jump ? '#ff7a1f' : '#1b1440'; g.fillRect(0, 0, w, h);
    g.fillStyle = jump ? '#ffe14d' : '#2ee6d6';
    for (let i = 0; i < 3; i++) {
      const y = h - 20 - i * 80;
      g.beginPath(); g.moveTo(10, y); g.lineTo(w / 2, y - 50); g.lineTo(w - 10, y); g.lineTo(w - 10, y - 22); g.lineTo(w / 2, y - 72); g.lineTo(10, y - 22); g.fill();
    }
  });
}
function checkerTexture() {
  return canvasTex(256, 32, (g, w, h) => { for (let x = 0; x < 16; x++) for (let y = 0; y < 2; y++) { g.fillStyle = (x + y) % 2 ? '#1b1440' : '#ffffff'; g.fillRect(x * 16, y * 16, 16, 16); } });
}
function stripeTexture() {
  const t = canvasTex(64, 64, (g, w, h) => {
    g.fillStyle = '#ffffff'; g.fillRect(0, 0, w, h); g.fillStyle = '#ff2e63';
    for (let i = -2; i < 4; i++) { g.beginPath(); g.moveTo(0, i * 24); g.lineTo(w, i * 24 + 24); g.lineTo(w, i * 24 + 36); g.lineTo(0, i * 24 + 12); g.fill(); }
  });
  t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(2, 3);
  return t;
}
function arch(tr, s, text) {
  const tp = trackPoint(tr, s, 0, 0);
  const g = new THREE.Group();
  const mat = new THREE.MeshStandardMaterial({ color: 0xffffff, map: stripeTexture(), roughness: 0.3 });
  const span = W + RW + 2;
  for (const side of [-1, 1]) {
    const leg = new THREE.Mesh(new THREE.CylinderGeometry(0.9, 0.9, 16, 14), mat);
    leg.position.set(side * span, 8, 0); g.add(leg);
  }
  const banner = new THREE.Mesh(new THREE.BoxGeometry(span * 2 + 2, 3.6, 0.8), new THREE.MeshBasicMaterial({
    map: canvasTex(1024, 96, (c, w, h) => {
      const gr = c.createLinearGradient(0, 0, w, 0); gr.addColorStop(0, '#2ee6d6'); gr.addColorStop(0.5, '#ffe14d'); gr.addColorStop(1, '#ff4fa3');
      c.fillStyle = gr; c.fillRect(0, 0, w, h); c.fillStyle = '#1b1440'; c.font = 'italic 800 64px Arial Narrow, Arial, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'middle';
      c.fillText(text, w / 2, h / 2 + 4);
    }),
  }));
  banner.position.set(0, 15, 0);
  banner.rotation.y = Math.PI; // readable from the approaching cars
  g.add(banner);
  orient(g, tp, 0);
  return g;
}

// ---------- scenery: clouds, floating candy, giant rings ----------
function buildScenery(tr) {
  const g = new THREE.Group();
  const rng = mulberry32(99);
  const near = (p, d) => { for (let i = 0; i < tr.length; i += 12) { const q = tr.P[i]; if ((q[0] - p[0]) ** 2 + (q[1] - p[1]) ** 2 + (q[2] - p[2]) ** 2 < d * d) return true; } return false; };
  const cloudMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 1, emissive: 0xffd6ea, emissiveIntensity: 0.35, flatShading: true });
  const ball = new THREE.IcosahedronGeometry(1, 1);
  // bounds of the track
  const min = [1e9, 1e9, 1e9], max = [-1e9, -1e9, -1e9];
  for (const p of tr.P) for (let k = 0; k < 3; k++) { min[k] = Math.min(min[k], p[k]); max[k] = Math.max(max[k], p[k]); }
  const pick = (k, pad) => min[k] - pad + rng() * (max[k] - min[k] + 2 * pad);
  // a sea of clouds below the track
  for (let i = 0; i < 70; i++) {
    const c = new THREE.Group();
    const x = pick(0, 500), z = pick(2, 500), y = min[1] - 90 - rng() * 140;
    for (let j = 0; j < 5; j++) {
      const m = new THREE.Mesh(ball, cloudMat);
      const r = 18 + rng() * 26;
      m.scale.set(r * 1.4, r * 0.8, r);
      m.position.set((rng() - 0.5) * 70, (rng() - 0.3) * 14, (rng() - 0.5) * 50);
      c.add(m);
    }
    c.position.set(x, y, z);
    g.add(c);
  }
  // floating candy: lollipops, rings, gumballs
  const shapes = [
    new THREE.TorusGeometry(14, 4, 12, 36), new THREE.SphereGeometry(12, 20, 14),
    new THREE.TorusKnotGeometry(10, 3, 80, 10), new THREE.OctahedronGeometry(14, 0),
  ];
  for (let i = 0, tries = 0; i < 60 && tries < 600; tries++) {
    const p = [pick(0, 260), pick(1, 120) + 40, pick(2, 260)];
    if (near(p, 70)) continue;
    i++;
    const m = new THREE.Mesh(shapes[i % shapes.length], new THREE.MeshStandardMaterial({ color: RAINBOW[i % RAINBOW.length], roughness: 0.25, metalness: 0.1 }));
    m.position.set(...p);
    m.rotation.set(rng() * 6, rng() * 6, rng() * 6);
    const sc = 0.7 + rng() * 1.6; m.scale.setScalar(sc);
    m.userData.spin = (rng() - 0.5) * 0.6;
    g.add(m);
  }
  // giant hoops the jumps fly through
  for (const p of tr.pads.filter((q) => q.type === 'jump')) {
    const tp = trackPoint(tr, p.s1 + 40, 0, 10);
    const ring = new THREE.Mesh(new THREE.TorusGeometry(24, 1.6, 12, 48), new THREE.MeshBasicMaterial({ color: 0xffe14d }));
    orient(ring, tp, 0);
    g.add(ring);
  }
  return g;
}

// ---------- cars ----------
let GLOW_TEX;
function buildCarMesh(color, accent) {
  GLOW_TEX = GLOW_TEX || dotTexture();
  const root = new THREE.Group();
  const tilt = new THREE.Group(); root.add(tilt);
  const body = new THREE.MeshStandardMaterial({ color, roughness: 0.25, metalness: 0.35 });
  const acc = new THREE.MeshStandardMaterial({ color: accent, roughness: 0.35, metalness: 0.2 });
  const dark = new THREE.MeshStandardMaterial({ color: 0x15102e, roughness: 0.6 });
  const glass = new THREE.MeshStandardMaterial({ color: 0x1b1440, roughness: 0.05, metalness: 0.6, emissive: 0x2e1f6b, emissiveIntensity: 0.4 });
  const box = (w, h, l, mat, x, y, z) => { const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, l), mat); m.position.set(x, y, z); tilt.add(m); return m; };
  box(2.1, 0.55, 3.2, body, 0, 0.75, -0.2);                 // main hull
  const nose = box(1.5, 0.4, 1.8, body, 0, 0.62, 2.0); nose.rotation.x = 0.12; // long nose
  box(0.5, 0.06, 4.6, acc, 0, 1.04, 0.2);                   // racing stripe
  box(0.55, 0.45, 2.4, body, 1.25, 0.6, -0.3);              // side pods
  box(0.55, 0.45, 2.4, body, -1.25, 0.6, -0.3);
  const canopy = new THREE.Mesh(new THREE.SphereGeometry(0.62, 16, 10), glass);
  canopy.scale.set(1, 0.65, 1.7); canopy.position.set(0, 1.12, -0.1); tilt.add(canopy);
  box(2.6, 0.12, 0.7, acc, 0, 1.55, -2.0);                  // rear wing
  box(0.12, 0.6, 0.5, dark, 0.8, 1.25, -2.0); box(0.12, 0.6, 0.5, dark, -0.8, 1.25, -2.0);
  const fin = box(0.1, 0.7, 1.1, acc, 0, 1.35, -1.6); fin.rotation.x = -0.3;
  const wheelGeo = new THREE.CylinderGeometry(0.5, 0.5, 0.5, 16); wheelGeo.rotateZ(Math.PI / 2);
  const rimGeo = new THREE.CylinderGeometry(0.28, 0.28, 0.52, 10); rimGeo.rotateZ(Math.PI / 2);
  const wheels = [];
  for (const [x, z] of [[1.15, 1.35], [-1.15, 1.35], [1.2, -1.45], [-1.2, -1.45]]) {
    const w = new THREE.Group(); w.position.set(x, 0.5, z);
    w.add(new THREE.Mesh(wheelGeo, dark), new THREE.Mesh(rimGeo, acc));
    tilt.add(w); wheels.push(w);
  }
  // tail lights, under-glow and boost flame
  const tail = new THREE.MeshBasicMaterial({ color: 0xff2e63 });
  box(0.5, 0.18, 0.08, tail, 0.6, 0.8, -1.82); box(0.5, 0.18, 0.08, tail, -0.6, 0.8, -1.82);
  const glow = new THREE.Mesh(new THREE.PlaneGeometry(3.4, 5.4), new THREE.MeshBasicMaterial({ color, map: GLOW_TEX, transparent: true, opacity: 0.8, blending: THREE.AdditiveBlending, depthWrite: false }));
  glow.rotation.x = -Math.PI / 2; glow.position.y = 0.08; tilt.add(glow);
  const flame = new THREE.Mesh(new THREE.ConeGeometry(0.45, 2.6, 12, 1, true), new THREE.MeshBasicMaterial({ color: 0x7ffcff, transparent: true, opacity: 0.85, blending: THREE.AdditiveBlending, depthWrite: false }));
  flame.rotation.x = -Math.PI / 2; flame.position.set(0, 0.8, -3.1); tilt.add(flame);
  root.userData = { tilt, wheels, flame };
  return root;
}

// ---------- sparks ----------
function dotTexture() {
  return canvasTex(32, 32, (g, w, h) => {
    const gr = g.createRadialGradient(16, 16, 0, 16, 16, 16);
    gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.4, 'rgba(255,255,255,.8)'); gr.addColorStop(1, 'rgba(255,255,255,0)');
    g.fillStyle = gr; g.fillRect(0, 0, w, h);
  });
}
const SPARKS = 400;
const sparkGeo = new THREE.BufferGeometry();
const sparkPos = new Float32Array(SPARKS * 3), sparkCol = new Float32Array(SPARKS * 3);
const sparkVel = new Float32Array(SPARKS * 3), sparkLife = new Float32Array(SPARKS);
sparkGeo.setAttribute('position', new THREE.BufferAttribute(sparkPos, 3));
sparkGeo.setAttribute('color', new THREE.BufferAttribute(sparkCol, 3));
const sparks = new THREE.Points(sparkGeo, new THREE.PointsMaterial({ size: 0.45, map: dotTexture(), alphaTest: 0.01, vertexColors: true, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false }));
sparks.frustumCulled = false;
scene.add(sparks);
let sparkNext = 0;
const fxRng = mulberry32(5);
function burst(p, n, hex, speed = 18) {
  const c = new THREE.Color(hex);
  for (let i = 0; i < n; i++) {
    const k = sparkNext; sparkNext = (sparkNext + 1) % SPARKS;
    sparkPos.set(p, k * 3);
    sparkVel[k * 3] = (fxRng() - 0.5) * speed; sparkVel[k * 3 + 1] = (fxRng() - 0.2) * speed; sparkVel[k * 3 + 2] = (fxRng() - 0.5) * speed;
    sparkCol[k * 3] = c.r; sparkCol[k * 3 + 1] = c.g; sparkCol[k * 3 + 2] = c.b;
    sparkLife[k] = 0.5 + fxRng() * 0.5;
  }
}
function updateSparks(dt) {
  for (let k = 0; k < SPARKS; k++) {
    if (sparkLife[k] <= 0) { sparkPos[k * 3 + 1] = -1e5; continue; }
    sparkLife[k] -= dt;
    for (let a = 0; a < 3; a++) sparkPos[k * 3 + a] += sparkVel[k * 3 + a] * dt;
    sparkVel[k * 3 + 1] -= 20 * dt;
    const f = Math.max(0, sparkLife[k]) * 1.6;
    sparkCol[k * 3] *= 0.985; sparkCol[k * 3 + 1] *= 0.985; sparkCol[k * 3 + 2] *= 0.985;
    if (f <= 0) sparkPos[k * 3 + 1] = -1e5;
  }
  sparkGeo.attributes.position.needsUpdate = true;
  sparkGeo.attributes.color.needsUpdate = true;
}

// ---------- sound (tiny synth, starts on the first key or tap) ----------
let audio = null;
function initAudio() {
  if (audio) return;
  try {
    const ctx = new AudioContext();
    const master = ctx.createGain(); master.gain.value = 0.35; master.connect(ctx.destination);
    const eng = ctx.createGain(); eng.gain.value = 0; eng.connect(master);
    const filt = ctx.createBiquadFilter(); filt.type = 'lowpass'; filt.frequency.value = 900; filt.connect(eng);
    const o1 = ctx.createOscillator(); o1.type = 'sawtooth'; o1.connect(filt); o1.start();
    const o2 = ctx.createOscillator(); o2.type = 'square'; o2.connect(filt); o2.start();
    audio = { ctx, master, eng, filt, o1, o2 };
  } catch (e) { audio = null; }
}
function blip(type) {
  if (!audio) return;
  const { ctx, master } = audio; const t = ctx.currentTime;
  const g = ctx.createGain(); g.connect(master);
  const o = ctx.createOscillator();
  const env = (a, d, v) => { g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(v, t + a); g.gain.exponentialRampToValueAtTime(0.0001, t + a + d); };
  const sweep = (f0, f1, d) => { o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(f1, t + d); };
  if (type === 'jump' || type === 'launch') { o.type = 'triangle'; sweep(300, 900, 0.25); env(0.01, 0.25, 0.3); }
  else if (type === 'rolls') { o.type = 'square'; sweep(660, 1320, 0.18); env(0.01, 0.3, 0.18); }
  else if (type === 'slam' || type === 'crash' || type === 'bump') { o.type = 'sawtooth'; sweep(160, 40, 0.3); env(0.005, 0.3, type === 'bump' ? 0.12 : 0.4); }
  else if (type === 'takedown') { o.type = 'square'; sweep(440, 1760, 0.5); env(0.01, 0.6, 0.25); }
  else if (type === 'pad') { o.type = 'sine'; sweep(500, 1500, 0.2); env(0.01, 0.25, 0.25); }
  else if (type === 'count') { o.type = 'square'; sweep(520, 520, 0.1); env(0.01, 0.15, 0.2); }
  else if (type === 'go') { o.type = 'square'; sweep(1040, 1040, 0.1); env(0.01, 0.4, 0.25); }
  else if (type === 'out') { o.type = 'triangle'; sweep(700, 80, 1.0); env(0.01, 1.0, 0.25); }
  else return;
  o.connect(g); o.start(t); o.stop(t + 1.2);
}

// ---------- input: steer, ACTION, BOOST (and an optional brake) ----------
const keys = new Set();
let actionQueued = false;
const touch = { l: false, r: false, b: false };
addEventListener('keydown', (e) => {
  if (['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Space'].includes(e.code)) e.preventDefault();
  if (e.repeat) return;
  keys.add(e.code);
  initAudio();
  if (e.code === 'Space' || e.code === 'Enter') {
    if (!titleEl.hidden || !resultsEl.hidden) { startRace(); return; }
    actionQueued = true;
  }
  if (e.code === 'KeyR') startRace();
});
addEventListener('keyup', (e) => keys.delete(e.code));
const isTouch = matchMedia('(pointer: coarse)').matches;
const touchEl = document.getElementById('touch');
function bindBtn(id, on, off) {
  const el = document.getElementById(id);
  el.addEventListener('pointerdown', (e) => { e.preventDefault(); initAudio(); el.classList.add('on'); on(); });
  for (const ev of ['pointerup', 'pointercancel', 'pointerleave']) el.addEventListener(ev, () => { el.classList.remove('on'); off(); });
}
bindBtn('tl', () => { touch.l = true; }, () => { touch.l = false; });
bindBtn('tr', () => { touch.r = true; }, () => { touch.r = false; });
bindBtn('tb', () => { touch.b = true; }, () => { touch.b = false; });
bindBtn('ta', () => { actionQueued = true; }, () => {});
let padActionWas = false;
function readInput() {
  const k = (...c) => c.some((x) => keys.has(x));
  let steer = (k('ArrowRight', 'KeyD') || touch.r ? 1 : 0) - (k('ArrowLeft', 'KeyA') || touch.l ? 1 : 0);
  let boost = k('ArrowUp', 'KeyW', 'ShiftLeft', 'ShiftRight') || touch.b;
  let brake = k('ArrowDown', 'KeyS');
  for (const gp of navigator.getGamepads ? navigator.getGamepads() : []) {
    if (!gp) continue;
    const ax = gp.axes[0] || 0;
    if (Math.abs(ax) > 0.2) steer = ax;
    if (gp.buttons[14]?.pressed) steer = -1;
    if (gp.buttons[15]?.pressed) steer = 1;
    const act = gp.buttons[0]?.pressed;
    if (act && !padActionWas) { if (!titleEl.hidden || !resultsEl.hidden) startRace(); else actionQueued = true; }
    padActionWas = act;
    boost = boost || gp.buttons[1]?.pressed || gp.buttons[7]?.pressed || gp.buttons[5]?.pressed;
    brake = brake || gp.buttons[6]?.pressed;
  }
  const inp = { steer, boost, brake, action: actionQueued };
  actionQueued = false;
  return inp;
}

// ---------- HUD ----------
const $ = (id) => document.getElementById(id);
const titleEl = $('title'), resultsEl = $('results');
const hudEls = ['place', 'timer', 'progress', 'section', 'speedo'].map($);
const ord = (n) => n + (n === 1 ? 'st' : n === 2 ? 'nd' : n === 3 ? 'rd' : 'th');
const fmt = (t) => `${Math.floor(t / 60)}:${(t % 60).toFixed(2).padStart(5, '0')}`;
const hex = (c) => '#' + c.toString(16).padStart(6, '0');
let calloutTimer = 0;
function callout(text, color = '#ffe14d') {
  const el = $('callout');
  el.textContent = text; el.style.color = color;
  el.classList.remove('show'); void el.offsetWidth; el.classList.add('show');
  calloutTimer = 1.1;
}
function buildProgress() {
  const el = $('progress'); el.innerHTML = '';
  for (const c of race.cars) {
    const i = document.createElement('i');
    i.style.background = hex(c.color);
    if (c.isPlayer) i.className = 'me';
    el.appendChild(i);
  }
}

// ---------- race setup ----------
function startRace() {
  if (world) { scene.remove(world); world.traverse((o) => { o.geometry?.dispose?.(); }); }
  if (carViews) for (const v of carViews) scene.remove(v);
  race = createRace({ seed: SEED + (startRace.n = (startRace.n || 0) + 1), countdown: AUTOPLAY ? 0.5 : 3 });
  track = race.track;
  world = new THREE.Group();
  world.add(buildTrackMesh(track), buildScenery(track));
  scene.add(world);
  carViews = race.cars.map((c) => { const m = buildCarMesh(c.color, c.accent); scene.add(m); return m; });
  titleEl.hidden = true; resultsEl.hidden = true;
  for (const el of hudEls) el.hidden = false;
  touchEl.hidden = !isTouch; document.body.classList.toggle('touch', isTouch);
  buildProgress();
  camState.init = false;
  lastCount = -1;
  resultsShown = false;
}

function showResults() {
  resultsShown = true;
  const p = race.player;
  const pl = places(race);
  const n = pl.indexOf(p) + 1;
  $('resTitle').textContent = n === 1 ? '1ST! CHAMPION' : `${ord(n).toUpperCase()} PLACE`;
  $('board').innerHTML = pl.map((c) => `<li class="${c.isPlayer ? 'me' : ''}"><span style="color:${hex(c.color)}">■</span> ${c.name} ${c.finished ? '· ' + fmt(c.finishTime) : ''}</li>`).join('');
  const st = p.stats;
  $('stats').innerHTML = [
    ['Time', fmt(p.finishTime)], ['Barrel rolls', st.rolls], ['Side-slams', st.slams], ['Takedowns', st.takedowns],
    ['Wall riding', st.wallTime.toFixed(1) + ' s'], ['Air time', st.airTime.toFixed(1) + ' s'], ['Falls', st.falls],
  ].map(([a, b]) => `<span>${a}</span><b>${b}</b>`).join('');
  setTimeout(() => { resultsEl.hidden = false; }, 1200);
}

// ---------- camera ----------
const camState = { init: false, pos: new THREE.Vector3(), up: new THREE.Vector3(0, 1, 0), look: new THREE.Vector3(), shake: 0, fov: 72 };
const V = (a) => new THREE.Vector3(a[0], a[1], a[2]);

function updateCamera(dt) {
  const c = race.player;
  let pos, fwd, up;
  if (c.out > 0) {
    pos = V(c.wp); fwd = camState.look.clone().sub(camState.pos).normalize(); up = camState.up.clone();
    camState.look.lerp(pos, 1 - Math.exp(-6 * dt));
    camera.position.copy(camState.pos);
    camera.up.copy(camState.up);
    camera.lookAt(camState.look);
    return;
  }
  const tp = trackPoint(track, c.s, c.u, c.h);
  pos = V(tp.pos); fwd = V(tp.fwd); up = V(tp.up);
  // in the air, keep the camera's up on the road below, not on the spinning car
  const speedK = Math.min(1.2, c.vs / (MAX_SPEED + BOOST_SPEED));
  // the camera rides the track itself a little behind the car, so it stays inside loops and tubes
  const back = trackPoint(track, Math.max(0, c.s - 9 - speedK * 1.5), c.u * 0.85, Math.min(c.h, 6) + 3.2);
  const want = V(back.pos);
  const look = pos.clone().addScaledVector(fwd, 12).addScaledVector(up, 1.4);
  if (!camState.init) { camState.pos.copy(want); camState.up.copy(up); camState.look.copy(look); camState.init = true; }
  // stiff follow: the lag must not grow with speed, or the car shrinks into the distance
  camState.pos.lerp(want, 1 - Math.exp(-28 * dt));
  camState.up.lerp(up, 1 - Math.exp(-6 * dt)).normalize();
  camState.look.lerp(look, 1 - Math.exp(-20 * dt));
  const fov = 66 + speedK * 14 + (c.boosting ? 6 : 0);
  camState.fov += (fov - camState.fov) * (1 - Math.exp(-4 * dt));
  camera.fov = camState.fov; camera.updateProjectionMatrix();
  camera.position.copy(camState.pos);
  if (camState.shake > 0) {
    camState.shake = Math.max(0, camState.shake - dt * 2.5);
    const k = camState.shake * camState.shake * 1.2;
    camera.position.x += (fxRng() - 0.5) * k; camera.position.y += (fxRng() - 0.5) * k; camera.position.z += (fxRng() - 0.5) * k;
  }
  camera.up.copy(camState.up);
  camera.lookAt(camState.look);
}

// ---------- drawing the cars ----------
const _m = new THREE.Matrix4(), _q = new THREE.Quaternion();
function updateCars(dt) {
  race.cars.forEach((c, i) => {
    const view = carViews[i];
    const { tilt, wheels, flame } = view.userData;
    if (c.out > 0) {
      view.position.set(...c.wp);
      tilt.rotation.x += 6 * dt; tilt.rotation.z += 4 * dt;
      return;
    }
    const tp = trackPoint(track, c.s, c.u, c.h);
    const x = V(tp.right).negate(), y = V(tp.up), z = V(tp.fwd);
    _m.makeBasis(x, y, z); _q.setFromRotationMatrix(_m);
    view.quaternion.copy(_q);
    view.position.set(...tp.pos);
    const lean = -(c.vu + c.ku) * 0.006;
    // nose up on take-off, yaw into slams and spin-outs, lean into steering, barrel roll in the air
    tilt.rotation.set(c.air ? -Math.min(0.25, c.vh * 0.012) : 0, c.yaw - (c.vu + c.ku) * 0.004, c.roll + lean);
    for (const w of wheels) w.children.forEach((m) => { m.rotation.x += c.vs * dt * 2; });
    flame.visible = c.boosting || c.padBoostT > 0;
    flame.scale.set(1, 0.7 + fxRng() * 0.6 + (c.boosting ? 0.6 : 0), 1);
    // wall sparks for the player when grinding the wall top
    if (c.isPlayer && Math.abs(c.u) > uMax(tp.frame.theta) - 0.3 && c.vs > 30 && !c.air) burst(tp.pos, 2, 0xffe14d, 10);
  });
}

// ---------- speed lines (2D overlay) ----------
const fx = $('fx'), fxg = fx.getContext('2d');
function drawSpeedLines() {
  const w = fx.width, h = fx.height;
  fxg.clearRect(0, 0, w, h);
  const c = race.player;
  const k = Math.max(0, (c.vs - 80) / 50) + (c.boosting ? 0.5 : 0) + (c.padBoostT > 0 ? 0.3 : 0);
  if (k <= 0 || c.out > 0) return;
  fxg.strokeStyle = `rgba(255,255,255,${Math.min(0.55, k * 0.4)})`;
  fxg.lineWidth = 2 * devicePixelRatio;
  const cx = w / 2, cy = h * 0.45, n = Math.floor(18 + k * 30);
  fxg.beginPath();
  for (let i = 0; i < n; i++) {
    const a = fxRng() * Math.PI * 2, r0 = (0.35 + fxRng() * 0.4) * Math.max(w, h) * 0.5, r1 = r0 + (40 + fxRng() * 120) * devicePixelRatio;
    fxg.moveTo(cx + Math.cos(a) * r0, cy + Math.sin(a) * r0);
    fxg.lineTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1);
  }
  fxg.stroke();
}

// ---------- main loop ----------
let lastCount = -1, resultsShown = false, acc = 0, last = performance.now();
const CALLS = {
  rolls: (e) => [`BARREL ROLL${e.n > 1 ? ' x' + e.n : ''}!`, '#2ee6d6'],
  slam: () => ['SIDE-SLAM!', '#ff4fa3'], takedown: () => ['TAKEDOWN!', '#ffe14d'],
  wallride: () => ['WALL RIDE', '#9dff3e'],
};
function handleEvents() {
  const p = race.player;
  if (!titleEl.hidden) return;
  for (const e of race.events) {
    const c = race.cars[e.car];
    if (e.type === 'slam' || e.type === 'takedown' || (e.type === 'crash' && c.isPlayer) || (e.type === 'bump' && (c.isPlayer || e.other === p.id))) {
      const tp = trackPoint(track, c.s, c.u, c.h + 1);
      burst(tp.pos, e.type === 'bump' ? 8 : 40, e.type === 'takedown' ? 0xffe14d : 0xff4fa3, e.type === 'bump' ? 10 : 26);
      if (c.isPlayer || e.victim === p.id || e.other === p.id) camState.shake = Math.max(camState.shake, e.type === 'bump' ? 0.4 : 1);
    }
    const mine = c.isPlayer || (e.victim === p.id);
    if (!mine && e.type !== 'out') continue;
    if (c.isPlayer && CALLS[e.type]) callout(...CALLS[e.type](e));
    if (e.type === 'slam' && e.victim === p.id && !c.isPlayer) callout(`SLAMMED BY ${c.name.toUpperCase()}`, '#ff8a1f');
    if (e.type === 'out' && c.isPlayer) callout(e.why === 'grip' ? 'LOST GRIP!' : e.why === 'gap' ? 'TOO SHORT!' : 'OFF THE EDGE!', '#ff4f6d');
    if (e.type === 'crash' && c.isPlayer) callout(e.why === 'landing' ? 'BAD LANDING' : 'OOF!', '#ff8a1f');
    if (c.isPlayer || e.victim === p.id) blip(e.type);
  }
}

function updateHud() {
  const p = race.player;
  const pl = places(race);
  const n = pl.indexOf(p) + 1;
  $('place').innerHTML = `${ord(n)}<small> / ${race.cars.length}</small>`;
  $('timer').textContent = fmt(p.finished ? p.finishTime : race.t);
  $('speed').textContent = Math.round(p.vs * 3.6);
  $('boostfill').style.width = `${p.boost * 100}%`;
  $('boostbar').classList.toggle('full', p.boost > 0.95);
  const dots = $('progress').children;
  race.cars.forEach((c, i) => { dots[i].style.left = `${Math.min(100, (c.s / track.finishS) * 100)}%`; });
  $('section').textContent = track.section(p.s).name.toUpperCase();
  const cd = Math.ceil(race.countdown);
  const countEl = $('count');
  if (race.countdown > 0) {
    countEl.hidden = false; countEl.textContent = cd;
    if (cd !== lastCount) { lastCount = cd; blip('count'); }
  } else if (race.t < 0.8 && !AUTOPLAY) { countEl.hidden = false; countEl.textContent = 'GO!'; if (lastCount !== 0) { lastCount = 0; blip('go'); } }
  else countEl.hidden = true;
}

function frame(now) {
  requestAnimationFrame(frame);
  const dt = Math.min(0.1, (now - last) / 1000); last = now;
  resize();
  if (race) {
    acc += dt;
    let steps = 0;
    while (acc >= DT && steps < 12) {
      const inp = AUTOPLAY || !titleEl.hidden ? autopilotInput(race) : readInput();
      stepRace(race, inp);
      handleEvents();
      acc -= DT; steps++;
    }
    if (steps >= 12) acc = 0;
    if (race.done && !resultsShown && !AUTOPLAY) showResults();
    updateCars(dt);
    updateCamera(dt);
    updateHud();
    drawSpeedLines();
    if (audio) {
      const p = race.player, t = audio.ctx.currentTime;
      const f = 55 + p.vs * 1.9 + (p.boosting ? 40 : 0);
      audio.o1.frequency.setTargetAtTime(f, t, 0.05);
      audio.o2.frequency.setTargetAtTime(f * 0.501, t, 0.05);
      audio.filt.frequency.setTargetAtTime(500 + p.vs * 14, t, 0.05);
      audio.eng.gain.setTargetAtTime(p.out > 0 || race.countdown > 0 ? 0.03 : 0.11, t, 0.1);
    }
    for (const o of world.children[1].children) if (o.userData.spin) o.rotation.y += o.userData.spin * dt;
  }
  updateSparks(dt);
  sky.position.copy(camera.position);
  renderer.render(scene, camera);
}

let lastW = 0, lastH = 0;
function resize() {
  const w = innerWidth, h = innerHeight;
  if (w === lastW && h === lastH) return;
  lastW = w; lastH = h;
  renderer.setSize(w, h, false);
  camera.aspect = w / h; camera.updateProjectionMatrix();
  fx.width = w * devicePixelRatio; fx.height = h * devicePixelRatio;
}

$('start').addEventListener('click', () => { initAudio(); startRace(); });
$('again').addEventListener('click', () => { initAudio(); startRace(); });

// title screen: the race runs behind it on autopilot as an attract mode
startRace();
if (!AUTOPLAY) {
  titleEl.hidden = false;
  for (const el of hudEls) el.hidden = true;
  touchEl.hidden = true;
  race.countdown = 0;
}
window.game = { get race() { return race; }, startRace, slamTarget };
requestAnimationFrame(frame);
