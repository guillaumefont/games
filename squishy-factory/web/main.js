import * as T from './lib/three.module.js';
import * as R from './rules.js';
import { Soft, Squishy, Dough, shape, slimeMat, swirl, mixColor, rawColor, bits, scatter, clamp, smooth } from './soft.js';
import { sfx, wake, mute, music } from './audio.js';
import { sink, grain, rise } from './haptics.js';

const $ = (s, e = document) => e.querySelector(s), ui = $('#ui'), canvas = $('#c'), KEY = 'squishy-factory';
const { sin, cos, PI, random, max, min } = Math;

// ---- save ----
let save = R.newSave();
try { const s = JSON.parse(localStorage.getItem(KEY)); if (s?.v === 1) save = { ...save, ...s }; } catch {}
const store = () => { try { localStorage.setItem(KEY, JSON.stringify(save)); } catch {} };
mute(save.mute);

// ---- 3D stage ----
const gl = new T.WebGLRenderer({ canvas, antialias: true, alpha: true, powerPreference: 'high-performance' });
gl.setPixelRatio(min(devicePixelRatio, 2)); gl.shadowMap.enabled = true; gl.shadowMap.type = T.PCFShadowMap; gl.toneMapping = T.NeutralToneMapping; gl.toneMappingExposure = 1.02;
const scene = new T.Scene(), cam = new T.PerspectiveCamera(30, 1, .5, 60); scene.background = new T.Color('#ff9bca');
const mat = (c, r = .6, o = {}) => new T.MeshStandardMaterial({ color: c, roughness: r, ...o });
const add = (geo, m, x, y, z, to = scene) => { const o = new T.Mesh(geo, m); o.position.set(x, y, z); to.add(o); return o; };
{ // soft studio light for the reflections
  const s = new T.Scene(), g = new T.BoxGeometry(1, 1, 1), box = (c, i, x, y, z, a, b, d) => { const m = new T.Mesh(g, new T.MeshBasicMaterial({ color: new T.Color(c).multiplyScalar(i) })); m.position.set(x, y, z); m.scale.set(a, b, d); s.add(m); };
  s.background = new T.Color('#d9bfd6'); box('#fff', 5, -3, 6, 2, 4, .2, 3); box('#fff', 3, 5, 4, 4, .2, 3, 2); box('#ffe0f0', 1.3, 0, 2, -7, 12, 5, .2); box('#c4a8ff', .6, 0, -4, 0, 14, .2, 14);
  const p = new T.PMREMGenerator(gl); scene.environment = p.fromScene(s, .03).texture; scene.environmentIntensity = .62;
}
scene.add(new T.HemisphereLight('#fff6fb', '#c79cf0', 1.15));
const sun = new T.DirectionalLight('#fff4e6', 2.1); sun.position.set(-3, 7, 4); sun.castShadow = true; sun.shadow.mapSize.set(1024, 1024); sun.shadow.radius = 5; sun.shadow.bias = -.0012; sun.shadow.normalBias = .07;
Object.assign(sun.shadow.camera, { left: -4, right: 4, top: 4, bottom: -4, near: 1, far: 16 }); scene.add(sun, sun.target);

// ---- the workshop: one long counter with three places ----
const X = { bowl: 0, table: 9, press: 18 };
{
  const c = add(new T.BoxGeometry(60, 1, 11), mat('#a98af0', .55), 9, -.5, 1.5); c.receiveShadow = true;
  add(new T.BoxGeometry(60, .22, .3), mat('#ffe45c', .4), 9, -.1, 7.1);
  const t = document.createElement('canvas'); t.width = t.height = 128; const k = t.getContext('2d'); k.fillStyle = '#ffa6d0'; k.fillRect(0, 0, 128, 128); k.fillStyle = '#ff93c6'; k.beginPath(); k.roundRect(4, 4, 120, 120, 14); k.fill(); k.fillStyle = '#ffa3d0'; k.beginPath(); k.roundRect(10, 9, 108, 40, 12); k.fill();
  const tx = new T.CanvasTexture(t); tx.colorSpace = T.SRGBColorSpace; tx.wrapS = tx.wrapT = T.RepeatWrapping; tx.repeat.set(60, 12); tx.anisotropy = 4;
  add(new T.PlaneGeometry(60, 12), new T.MeshStandardMaterial({ map: tx, roughness: .5 }), 9, 4.4, -4.2);
  // shelves of slime jars
  const J = 66, jar = new T.InstancedMesh(new T.CylinderGeometry(.3, .28, .62, 20), mat('#fff', .15), J), lid = new T.InstancedMesh(new T.CylinderGeometry(.32, .32, .14, 20), mat('#fff', .4), J), M = new T.Matrix4(), cols = Object.values(R.COLORS).map(c => c.hex);
  for (let i = 0; i < J; i++) { const x = -5 + (i % 33) * .86 + (random() - .5) * .1, y = i < 33 ? 2.5 : 4.25; jar.setMatrixAt(i, M.makeTranslation(x, y + .36, -3.7)); lid.setMatrixAt(i, M.makeTranslation(x, y + .73, -3.7)); jar.setColorAt(i, new T.Color(cols[(i * 5 + (i >> 3)) % 7])); lid.setColorAt(i, new T.Color(i % 2 ? '#fff' : '#ffe45c')); }
  scene.add(jar, lid); for (const y of [2.5, 4.25]) add(new T.BoxGeometry(60, .12, .9), mat('#fff', .5), 9, y, -3.75);
  // bowl
  const pts = [[0, .1], [.7, .1], [1.15, .28], [1.5, .72], [1.62, 1.12], [1.7, 1.16], [1.66, 1.04], [1.5, .55], [1.1, .12], [.75, .0], [0, 0]].map(p => new T.Vector2(...p));
  const b = add(new T.LatheGeometry(new T.SplineCurve(pts).getPoints(50), 64), mat('#fff', .25, { side: 2 }), X.bowl, 0, 0); b.castShadow = b.receiveShadow = true;
  // rolling board
  const d = add(new T.CylinderGeometry(2.15, 2.15, .12, 64), mat('#ffe3b8', .7), X.table, .06, 0); d.receiveShadow = d.castShadow = true;
  // pedestal
  const e = add(new T.CylinderGeometry(1.7, 1.85, .3, 64), mat('#fff', .35), X.press, .15, 0); e.receiveShadow = e.castShadow = true; add(new T.TorusGeometry(1.72, .06, 12, 64), mat('#ffe45c', .35), X.press, .28, 0).rotation.x = PI / 2;
}

// ---- customers: round wooden-peg people ----
const FOLK = [['#12bdb5', '#7a3b1f', '#ffd9b8', 'bun'], ['#ffe45c', '#2a1720', '#c98a5e', 'curls'], ['#ef4d7f', '#f0b040', '#ffe2c8', 'bob'], ['#4f8dff', '#3a1f16', '#8d5a3b', 'cap'], ['#8d6bf0', '#d8562f', '#ffd3b5', 'tails'], ['#ff9d2e', '#e9e3ee', '#f4c7a2', 'bun']];
function person(i) {
  const [cl, hr, sk, st] = FOLK[i % FOLK.length], g = new T.Group(), hair = mat(hr, .7), skin = mat(sk, .6), S = (r, m, x, y, z, a = 1, b = 1, c = 1) => { const o = add(new T.SphereGeometry(r, 28, 20), m, x, y, z, g); o.scale.set(a, b, c); return o; };
  add(new T.CapsuleGeometry(.62, .9, 8, 28), mat(cl, .6), 0, .2, 0, g); S(.66, skin, 0, 1.62, 0); S(.7, hair, 0, 1.74, -.1, 1, .95, .95).rotation.x = -.3;
  if (st == 'bun') S(.3, hair, 0, 2.55, -.1); if (st == 'curls') for (let k = 0; k < 9; k++) S(.24, hair, cos(k * .7) * .62, 1.95 + sin(k * .7) * .35, -.12); if (st == 'bob') { S(.3, hair, -.6, 1.45, -.08, .7, 1.4, 1); S(.3, hair, .6, 1.45, -.08, .7, 1.4, 1); } if (st == 'tails') { S(.27, hair, -.82, 1.75, -.1); S(.27, hair, .82, 1.75, -.1); }
  if (st == 'cap') { S(.71, mat('#ef4d7f', .6), 0, 1.86, -.06, 1.02, .85, 1.02); add(new T.CylinderGeometry(.5, .5, .06, 28), mat('#ef4d7f', .6), 0, 1.98, .45, g).rotation.x = .2; }
  const ink = mat('#3a0f3d', .2); g.userData.eyes = [S(.075, ink, -.22, 1.6, .62, 1, 1.3, .6), S(.075, ink, .22, 1.6, .62, 1, 1.3, .6)]; const ch = mat('#ff7f9c', .8, { transparent: true, opacity: .6 }); S(.1, ch, -.36, 1.44, .55, 1.2, .7, .4); S(.1, ch, .36, 1.44, .55, 1.2, .7, .4);
  const mo = add(new T.TorusGeometry(.1, .024, 8, 16, PI), ink, 0, 1.46, .63, g); mo.rotation.z = PI; g.position.set(X.press, 1.15, -2.1); g.scale.setScalar(1.15); return g;
}
let client = null;
function setClient(i) { if (client) scene.remove(client); client = i == null ? null : person(i); if (client) scene.add(client); }

// ---- camera: keeps the place in the part of the screen the panels leave free ----
const VIEWS = { bowl: { p: [0, 5.6, 4.4], l: [0, .45, 0], w: 3.9, h: 3.4 }, table: { p: [0, 6.6, 3.5], l: [0, .1, 0], w: 4.5, h: 4.3 }, deco: { p: [0, 3, 6.2], l: [0, .65, 0], w: 3.5, h: 2.9 }, press: { p: [0, 2.6, 6.8], l: [0, 1.45, 0], w: 4, h: 4.1 }, home: { p: [0, 1.9, 7], l: [0, 1, 0], w: 3.9, h: 3 } };
const eye = new T.Vector3(18, 2, 7), look = new T.Vector3(18, 1, 0), v1 = new T.Vector3(), v2 = new T.Vector3(); let scale = 100, cy = 300, W = 1, H = 1, jump = true;
function frameCam(dt) {
  const v = VIEWS[G.view == 'table' && G.table?.sq ? 'deco' : G.view], x = X[G.view] ?? X.press, k = jump ? 1 : 1 - Math.exp(-dt * 7);
  const top = $('.top')?.getBoundingClientRect().bottom ?? $('.home')?.getBoundingClientRect().bottom ?? 0, bot = $('.dock, .menu')?.getBoundingClientRect().top ?? H, free = max(120, bot - top);
  eye.lerp(v1.set(x + v.p[0], v.p[1], v.p[2]), k); look.lerp(v2.set(x + v.l[0], v.l[1], v.l[2]), k); const s = min(W / v.w, free / v.h, 230); scale += (s - scale) * k; cy += ((top + bot) / 2 - cy) * k; jump = false;
  cam.position.copy(eye); cam.lookAt(look); cam.aspect = W / H; cam.fov = 2 * Math.atan(H / scale / 2 / eye.distanceTo(look)) * 180 / PI; cam.setViewOffset(W, H, 0, H / 2 - cy, W, H); cam.updateMatrixWorld();
  sun.position.set(look.x - 3, 7, 4); sun.target.position.set(look.x, 0, 0);
}
const resize = () => { W = innerWidth; H = innerHeight; gl.setSize(W, H, false); jump = true; }; addEventListener('resize', resize);

// ---- pictures of squishies for the cards ----
let redo = false; const pics = {}, studio = new T.Scene(), pcam = new T.PerspectiveCamera(24, 1, .5, 30); studio.environment = scene.environment; studio.environmentIntensity = .75; studio.add(new T.HemisphereLight('#fff', '#d9b8f5', 1.5)); { const l = new T.DirectionalLight('#fff', 1.9); l.position.set(-3, 5, 5); studio.add(l); }
function pic(spec) {
  const key = JSON.stringify(spec); if (pics[key]) return pics[key];
  const s = new Squishy(JSON.parse(key)), px = 150, r = gl.getPixelRatio(), out = document.createElement('canvas'); out.width = out.height = Math.round(px * r); s.update(0); s.group.rotation.y = -.22; studio.add(s.group);
  pcam.position.set(0, 1.9, 6.9); pcam.lookAt(0, .02, 0); const a = gl.shadowMap.enabled; gl.setClearColor(0, 0); gl.setScissorTest(true); gl.setViewport(0, 0, px, px); gl.setScissor(0, 0, px, px); gl.clear(); gl.render(studio, pcam);
  out.getContext('2d').drawImage(canvas, 0, canvas.height - out.height, out.width, out.height, 0, 0, out.width, out.height); gl.setScissorTest(false); gl.setViewport(0, 0, W, H); gl.shadowMap.enabled = a; s.dispose();
  if (!redo) { redo = true; queueMicrotask(() => { redo = false; gl.render(scene, cam); }); }   // the picture was drawn on the visible canvas
  return pics[key] = out.toDataURL();
}
const plain = (o = {}, f = {}) => ({ type: 'pot', fill: { base: 'glossy', color: 'rose', glitter: false, beads: false, ...f }, ...o }), skin = (color, clear = false) => ({ skin: { color, clear }, strass: 0, wax: false });
const OPTPIC = { pot: () => plain(), glossy: () => plain({}, { color: 'bleu' }), clear: () => plain({}, { base: 'clear', color: 'bleu' }), butter: () => plain({}, { base: 'butter', color: 'jaune' }), glitter: () => plain({}, { base: 'clear', glitter: true, color: 'rose' }), beads: () => plain({}, { beads: true, color: 'jaune' }),
  dum: () => plain({ type: 'dum', ...skin('rose') }), mini: () => plain({ type: 'mini', ...skin('jaune') }), skinclear: () => plain({ type: 'dum', ...skin(null, true) }, { base: 'clear', glitter: true, color: 'bleu' }), strass: () => plain({ type: 'dum', ...skin('bleu'), strass: 7 }), wax: () => plain({ type: 'dum', ...skin('rose'), wax: true }) };
const optImg = (o, cls = '') => o.color ? `<span class="dot" style="background:${o.color}"></span>` : `<img class="${cls}" alt="" src="${pic(OPTPIC[o.id]())}">`;

// ---- state ----
let G = { mode: 'home', view: 'home' }, pet = null;
const has = id => G.mode == 'casual' || R.isOpen(save, id), cols = () => Object.keys(R.COLORS).filter(has);
const I = { back: '<path d="M15 5l-7 7 7 7"/>', pause: '<path d="M8 5v14M16 5v14"/>', on: '<path d="M4 10v4h4l5 4V6L8 10zM17 9q2 3 0 6"/>', off: '<path d="M4 10v4h4l5 4V6L8 10zM17 9l5 6M22 9l-5 6"/>' }, ic = (n, id, label) => `<button class="ic" id="${id}" aria-label="${label}"><svg viewBox="0 0 24 24">${I[n]}</svg></button>`;
const stars = (n, c = '') => `<span class="stars ${c}">${[1, 2, 3].map(i => `<i class="${i <= n ? 'on' : ''}"></i>`).join('')}</span>`, mmss = t => `${Math.floor(t / 60)}:${String(Math.floor(t % 60)).padStart(2, '0')}`;
let toastT; function toast(t, good, ms = 1700) { const e = $('#toast'); e.textContent = t; e.className = 'show' + (good ? ' good' : ''); clearTimeout(toastT); toastT = setTimeout(() => e.className = good ? 'good' : '', ms); }
const on = (sel, f) => ui.querySelectorAll(sel).forEach(e => e.onclick = ev => { wake(); f(e, ev); });
function setPet(s, view = 'press') { pet?.dispose(); pet = s; if (s) { s.group.position.set(X.press, .32 + s.lift, 0); scene.add(s.group); s.soft.bounce(2.5); } }
function confetti() { for (let i = 0; i < 46; i++) { const e = document.createElement('i'); e.className = 'conf'; e.style.cssText = `left:${random() * 100}%;background:${['#ff5d9e', '#ffe45c', '#12bdb5', '#8d6bf0', '#fff'][i % 5]};animation-delay:${random() * .6}s`; ui.append(e); setTimeout(() => e.remove(), 3400); } }

// ---- home, map, inventory, shelf ----
function clean() { G.bowl?.clear(); G.table?.clear(); setClient(null); music(false); }
function home() {
  clean(); G = { mode: 'home', view: 'home' };
  const mine = has('dum'); setPet(new Squishy(mine ? { ...plain({ type: 'dum', ...skin('rose') }), strass: 0 } : plain({}, { color: 'rose' }))); jump = true;
  ui.innerHTML = `<div class="home"><h1>Squishy<br>Factory</h1><p>Appuie dessus, il adore ça.</p></div><div class="gap"></div><div class="menu"><button class="btn" id="go">${save.rush ? `Rush ${min(save.rush + 1, 10)}` : 'Commencer'}</button><div class="row"><button class="btn w" id="cas">Mode casual</button><button class="btn w" id="inv">Inventaire${save.isNew.length ? ' •' : ''}</button>${ic(save.mute ? 'off' : 'on', 'snd', 'Son')}</div></div>`;
  on('#go', () => { sfx.tap(); map(); }); on('#cas', () => { sfx.tap(); casual(); }); on('#inv', () => { sfx.tap(); inventory(); }); on('#snd', () => { save.mute = !save.mute; mute(save.mute); store(); home(); });
}
function map() {
  clean(); G = { mode: 'home', view: 'home' };
  ui.innerHTML = `<div class="page"><div class="head">${ic('back', 'bk', 'Retour')}<h2>Les rushs</h2></div>${R.CHAPTERS.map((c, k) => `<div class="chap c${k}"><h3>Chapitre ${k + 1} : ${c.name}</h3><div class="nodes">${[0, 1, 2, 3, 4].map(j => { const n = c.from + j, st = n > save.rush ? 'lock' : n == save.rush ? 'now' : ''; return `<button class="node ${st} ${j == 4 ? 'big' : ''}" data-n="${n}" ${st == 'lock' ? 'disabled' : ''} aria-label="Rush ${n + 1}">${n + 1}${st == 'lock' ? '<small>bloqué</small>' : st == 'now' ? '<small>à toi !</small>' : stars(save.stars[n] || 0)}</button>`; }).join('')}</div></div>`).join('')}<div class="chap later"><h3>À venir</h3>${R.LATER.map((n, i) => `<span>Chapitre ${i + 3} : ${n}</span>`).join('')}</div></div>`;
  on('#bk', home); on('.node', e => { sfx.tap(); brief(+e.dataset.n); });
}
function brief(n) {
  const r = R.RUSHES[n], w = n ? R.wonBy(n).filter(o => !o.color) : [];
  ui.insertAdjacentHTML('beforeend', `<div class="sheet"><div class="box"><h2>${n % 5 == 4 ? 'Grand rush' : 'Rush'} ${n + 1}</h2>${w.length ? `<p>Les clients veulent essayer :</p><img class="big" alt="" src="${pic(OPTPIC[w[0].id]())}"><h3>${w[0].name}</h3>` : `<img class="big" alt="" src="${pic(plain())}"><p>Du slime brillant, tout simple.</p>`}<div class="facts"><div><b>${r.orders}</b>commandes</div><div><b>${mmss(r.time)}</b>pour les faire</div></div><button class="btn" id="st">C'est parti</button><button class="btn w" id="no">Retour</button></div></div>`);
  on('#no', map); on('#st', () => rush(n));
}
function inventory() {
  clean(); G = { mode: 'home', view: 'home' }; const got = R.OPTIONS.filter(o => has(o.id)).length;
  ui.innerHTML = `<div class="page"><div class="head">${ic('back', 'bk', 'Retour')}<h2>Inventaire</h2><span class="tag">${got} sur ${R.OPTIONS.length}</span></div>${R.GROUPS.map(g => `<h3>${g}</h3><div class="grid">${R.OPTIONS.filter(o => o.group == g).map(o => { const ok = has(o.id); return `<div class="card ${ok ? '' : 'lock'}">${save.isNew.includes(o.id) ? '<span class="new">nouveau</span>' : ''}${optImg(o)}${ok ? o.name : `Rush ${o.rush}`}</div>`; }).join('')}</div>`).join('')}<p>D'autres options arrivent avec les prochains chapitres.</p></div>`;
  save.isNew = []; store(); on('#bk', home);
}
function shelf() {
  ui.insertAdjacentHTML('beforeend', `<div class="page"><div class="head">${ic('back', 'bs', 'Retour')}<h2>Mon étagère</h2></div>${save.shelf.length ? `<div class="grid">${save.shelf.map((s, i) => `<button class="card" data-i="${i}"><img alt="Squishy ${i + 1}" src="${pic(s)}"></button>`).join('')}</div>` : '<p>Elle est vide. Fabrique un squishy et garde-le ici.</p>'}</div>`);
  on('#bs', () => { $('.page').remove(); }); on('.page .card', e => { const s = JSON.parse(JSON.stringify(save.shelf[+e.dataset.i])); $('.page').remove(); toPress(new Squishy(s), true); });
}

// ---- the bowl: base, colour, bits, then knead ----
class Bowl {
  constructor() { this.g = new T.Group(); this.g.position.set(X.bowl, .66, 0); scene.add(this.g); this.soft = new Soft(-.44); this.soft.rise = .5; this.f = { base: null, color: null, glitter: false, beads: false }; this.mix = 0; this.grow = 0; this.bits = {}; }
  build() {
    if (this.mesh) { this.g.remove(this.mesh); this.mesh.material.dispose(); }
    const f = this.f; if (!f.base) { this.mesh = null; return; } this.sw = swirl(rawColor[f.base], f.color ? mixColor(f.base, f.color) : rawColor[f.base], this.mix); this.mesh = new T.Mesh(shape('bowl'), slimeMat(this.soft, f.base, this.sw)); this.mesh.receiveShadow = f.base != 'clear'; this.g.add(this.mesh);
  }
  base(b) { if (!this.f.base) this.grow = 0; this.f.base = b; this.mix = min(this.mix, .3); this.build(); this.soft.bounce(2); sfx.plop(); }
  color(c) { this.f.color = c; this.mix = min(this.mix, .15); this.build(); this.soft.bounce(1.6); sfx.plop(); }
  bit(k) { if (this.bits[k]) { this.g.remove(this.bits[k]); delete this.bits[k]; this.f[k] = false; sfx.tap(); return; } const m = this.bits[k] = bits(this.soft, k, k == 'beads' ? 80 : 150); this.f[k] = true; this.g.add(m); this.mix = min(this.mix, .3); this.drop = .5; this.spread(); sfx.sprinkle(); }
  spread() { for (const k in this.bits) scatter(this.bits[k], 'bowl', smooth(.1, 1, this.mix)); }
  get ready() { return this.f.base && this.f.color; }
  knead(d) { if (!this.ready) return; const was = this.mix; this.mix = min(1, this.mix + d); this.sw.uTw.value += d * 5; this.sw.uMix.value = this.mix; this.spread(); if (was < 1 && this.mix == 1) { sfx.good(); toast('Bien malaxé !', true, 800); dock(); } else gauge(); }
  update(dt) { this.grow = min(1, this.grow + dt * 3.5); this.soft.update(dt); this.g.scale.setScalar(this.f.base ? .2 + .8 * smooth(0, 1, this.grow) : 1); if (this.drop > 0) { this.drop -= dt; for (const k in this.bits) this.bits[k].position.y = max(0, this.drop) ** 2 * 6; } if (this.sw) this.sw.uMix.value = this.mix; }
  take() { return { ...this.f, q: this.mix }; }
  clear() { scene.remove(this.g); }
}

// ---- the board: skin, roll, fill, pleat, decorate ----
class Table {
  constructor() { this.g = new T.Group(); this.g.position.set(X.table, .12, 0); scene.add(this.g); this.stage = 'skin'; this.type = 'dum'; this.amount = 0; this.tool = null; this.dots = []; }
  setSkin(color, clear) { this.skin = { color, clear }; if (!this.dough) { this.dough = new Dough(this.type, this.skin); this.g.add(this.dough.mesh); this.stage = 'roll'; } else this.dough.setSkin(this.skin); sfx.plop(); }
  setType(t) { if (t == this.type) return; this.type = t; sfx.tap(); if (this.dough) { const r = this.dough.roll; this.g.remove(this.dough.mesh); this.dough = new Dough(t, this.skin); this.dough.roll = r; this.dough.apply(); this.g.add(this.dough.mesh); } }
  rolling(d) { const D = this.dough; if (D.roll >= 1) return; D.roll = min(1, D.roll + d); D.apply(); if (D.roll == 1) { this.stage = 'fill'; sfx.good(); dock(); } else gauge(); }
  setFill(i) {
    const f = this.fill = G.stock[i]; this.fi = i; if (this.blob) this.g.remove(this.blob); this.soft = new Soft(-.44); const b = this.blob = new T.Group(); b.add(new T.Mesh(shape('bowl'), slimeMat(this.soft, f.base, swirl(rawColor[f.base], mixColor(f.base, f.color), f.q))));
    for (const [k, n] of [['beads', 80], ['glitter', 150]]) if (f[k]) { const m = bits(this.soft, k, n); scatter(m, 'bowl'); b.add(m); } this.g.add(b); this.size();
  }
  size() { const s = (this.type == 'mini' ? .55 : .8) * Math.cbrt(this.amount / R.FILL.target); this.blob.visible = this.amount > .01; this.blob.scale.setScalar(max(.01, s)); this.blob.position.y = .05 + .44 * s; }
  pour(dt) { if (!this.fill) return; this.amount = min(1.1, this.amount + dt * .42); this.size(); this.soft.vs += random() * .2; gauge(); }
  startFold() { this.stage = 'fold'; const D = this.dough; for (let i = 0; i < D.n; i++) { const a = D.angle(i), d = add(new T.SphereGeometry(.13, 20, 14), mat('#ef4d7f', .3), cos(a) * D.R * 1.02, .16, sin(a) * D.R * 1.02, this.g); d.userData.i = i; this.dots.push(d); } this.done = 0; this.want = new Float32Array(D.n); }
  foldAt(p) { for (const d of this.dots) if (d.visible && Math.hypot(p.x - X.table - d.position.x, p.z - d.position.z) < .42) { d.visible = false; this.want[d.userData.i] = 1; sfx.pleat(this.done++); navigator.vibrate?.(12); gauge(); } }
  finish() {
    const { q, portions, ...fill } = this.fill; this.sq = new Squishy({ type: this.type, fill: { ...fill, mix: q }, skin: this.skin, strass: [], wax: false, q: { mix: q, fill: this.amount } });
    if (G.mode == 'rush' && --this.fill.portions <= 0) G.stock.splice(G.stock.indexOf(this.fill), 1);
    this.g.remove(this.dough.mesh, this.blob, ...this.dots); this.sq.group.position.set(X.table, .12 + this.sq.lift, 0); scene.add(this.sq.group); this.sq.soft.bounce(3.5); this.stage = 'deco'; if (has('strass')) this.tool = 'strass'; sfx.good(); toast('Joli dumpling !', true, 800); dock();
  }
  update(dt) {
    this.soft?.update(dt); this.sq?.update(dt); if (this.stage == 'fold') { let mv = false, all = true; const D = this.dough; this.want.forEach((w, i) => { if (D.close[i] < w) { D.close[i] = min(1, D.close[i] + dt * 4.5); mv = true; } if (D.close[i] < 1) all = false; }); if (mv) { D.apply(); const c = D.close.reduce((a, b) => a + b) / D.n; const s = (this.type == 'mini' ? .55 : .8) * Math.cbrt(this.amount / R.FILL.target); this.blob.scale.set(s * (1 - c * .25), s * (1 - c * .2), s * (1 - c * .35)); } this.dots.forEach((d, i) => d.scale.setScalar(1 + .18 * sin(now * 7 - i * .8))); if (all) this.finish(); }
  }
  clear() { scene.remove(this.g); if (this.sq && this.sq != pet) this.sq.dispose(); }
}

// ---- playing ----
function begin(mode, n) { clean(); setPet(null); G = { mode, n, view: 'bowl', stock: [], bowl: new Bowl(), table: mode == 'casual' || has('dum') ? new Table() : null, sel: 0, folk: Math.floor(random() * 6) }; jump = true; music(true); }
function rush(n) {
  begin('rush', n); const all = R.makeOrders(n), r = R.RUSHES[n];
  Object.assign(G, { total: r.time, left: r.time, count: all.length, done: 0, cares: [], queue: all, active: [], paused: false }); while (G.active.length < 3 && G.queue.length) G.active.push(G.queue.shift()); draw();
}
function casual() { begin('casual'); draw(); }
const order = () => G.active?.[min(G.sel, G.active.length - 1)];

// What to touch next for the chosen order: shown by a pulse while an option is still new to the player.
function hint() {
  if (G.mode != 'rush') return null; const o = order(); if (!o) return null; const b = G.bowl.f, g = o.fill, t = G.table;
  const slime = () => b.base != g.base ? `[data-b=${g.base}]` : !b.color || g.color && b.color != g.color ? `[data-c=${g.color ?? 'rose'}]` : !b.glitter != !g.glitter ? '[data-k=glitter]' : !b.beads != !g.beads ? '[data-k=beads]' : G.bowl.mix < 1 ? null : o.type == 'pot' ? '#pot' : '#res';
  if (o.type == 'pot') return G.view == 'bowl' ? slime() : '#t-bowl';
  if (t.stage == 'deco') return G.view != 'table' ? '#t-table' : o.wax && !t.sq.spec.wax && (!o.strass || t.sq.spec.strass.length >= 5) ? '#wax' : R.matches(t.sq.spec, o) ? '#serve' : null;
  const s = G.stock.findIndex(f => R.fillFits(f, o)); if (s < 0) return G.view == 'bowl' ? slime() : '#t-bowl'; if (G.view == 'bowl') return '#t-table';
  if (t.stage == 'skin') return t.type != o.type ? `[data-t=${o.type}]` : o.skin.clear ? '[data-s=clear]' : `[data-s=${o.skin.color}]`; if (t.stage == 'fill') return t.fill != G.stock[s] && t.amount < .02 ? `[data-f="${s}"]` : t.amount > R.FILL.target - R.FILL.good ? '#fold' : '#pour'; return null;
}
function spot() { ui.querySelectorAll('.hint').forEach(e => e.classList.remove('hint')); const h = G.n < 10 && hint(); if (h) $(h, ui)?.classList.add('hint'); }

function draw() {
  const casual = G.mode == 'casual';
  ui.innerHTML = `<div class="top"><div class="bar">${ic(casual ? 'back' : 'pause', 'pz', casual ? 'Retour' : 'Pause')}${casual ? '<div class="time"><span style="justify-content:center">Mode casual</span></div><button class="btn y" id="shf" style="min-height:40px;padding:6px 14px;font-size:16px">Étagère</button>' : '<div class="time"><i></i><span><b id="tl"></b><b id="ct"></b></span></div>'}</div>${casual ? '' : '<div class="orders"></div>'}</div><div class="gap"></div><div class="dock"></div>`;
  on('#pz', () => casual ? home() : pause(true)); on('#shf', () => { sfx.tap(); shelf(); }); orders(); dock(); clock();
}
function orders() {
  const e = $('.orders'); if (!e) return; G.sel = min(G.sel, G.active.length - 1);
  e.innerHTML = G.active.map((o, i) => `<button class="ord ${i == G.sel ? 'sel' : ''}" data-i="${i}"><img alt="" src="${pic(R.specOf(o))}"><b>${R.TYPES[o.type]}</b>${i == G.sel || G.active.length < 2 ? '' : ''}</button>`).join('');
  on('.ord', x => { G.sel = +x.dataset.i; sfx.tap(); orders(); dock(); });
}
const dot = c => `<span class="dot" style="background:${R.COLORS[c].hex}"></span>`;
function wishes() { const o = order(); return o ? `<div class="r" style="gap:5px">${R.words(o).map(w => `<span class="tag">${w}</span>`).join('')}</div>` : ''; }
function dock() {
  const d = $('.dock'); if (!d) return; const t = G.table, b = G.bowl; let h = G.view == 'press' ? '' : wishes();
  if (t && G.view != 'press') h += `<div class="tabs"><button id="t-bowl" class="${G.view == 'bowl' ? 'on' : ''}">Slime</button><button id="t-table" class="${G.view == 'table' ? 'on' : ''}">Dumpling</button></div>`;
  if (G.view == 'bowl') {
    const say = !b.f.base ? 'Verse une base' : !b.f.color ? 'Ajoute une couleur' : b.mix < 1 ? 'Malaxe le slime avec le doigt' : 'Le slime est prêt';
    h += `${b.ready ? `<div class="gauge"><i></i><span>${say}</span></div>` : `<div class="say">${say}</div>`}<div class="r">${Object.keys(R.BASES).filter(has).map(k => `<button class="opt ${b.f.base == k ? 'on' : ''}" data-b="${k}">${R.BASES[k].name}</button>`).join('')}${['glitter', 'beads'].filter(has).map(k => `<button class="opt ${b.f[k] ? 'on' : ''}" data-k="${k}" ${b.f.base ? '' : 'disabled style="opacity:.4"'}>${k == 'beads' ? 'Billes' : 'Paillettes'}</button>`).join('')}</div>
      <div class="r">${cols().map(c => `<button class="opt c ${b.f.color == c ? 'on' : ''}" data-c="${c}" aria-label="${R.COLORS[c].name}" ${b.f.base ? '' : 'style="opacity:.4"'}>${dot(c)}</button>`).join('')}</div>
      <div class="r act"><button class="btn w" id="emp" style="background:var(--soft);flex:.7" ${b.f.base ? '' : 'disabled'}>Vider</button><button class="btn" id="pot" ${b.mix >= .5 ? '' : 'disabled'}>Mettre en pot</button>${t ? `<button class="btn y" id="res" ${b.mix >= .5 ? '' : 'disabled'}>Réserve</button>` : ''}</div>`;
  } else if (G.view == 'table') {
    if (t.stage == 'skin' || t.stage == 'roll') h += `${t.stage == 'skin' ? '<div class="say">Choisis la peau</div>' : '<div class="gauge"><i></i><span>Frotte la pâte pour l\'étaler</span></div>'}${has('mini') ? `<div class="r">${['dum', 'mini'].map(k => `<button class="opt ${t.type == k ? 'on' : ''}" data-t="${k}">${R.TYPES[k]}</button>`).join('')}</div>` : ''}<div class="r">${cols().map(c => `<button class="opt c ${t.skin && !t.skin.clear && t.skin.color == c ? 'on' : ''}" data-s="${c}" aria-label="Peau ${R.COLORS[c].name}">${dot(c)}</button>`).join('')}${has('skinclear') ? `<button class="opt ${t.skin?.clear ? 'on' : ''}" data-s="clear">Translucide</button>` : ''}</div>`;
    if (t.stage == 'fill') h += `<div class="say">${!G.stock.length ? 'La réserve est vide' : !t.fill ? 'Choisis une garniture de la réserve' : 'Appuie longtemps, arrête-toi dans le jaune'}</div>${G.stock.length ? `<div class="r">${G.stock.map((f, i) => `<button class="opt ${t.fill == f ? 'on' : ''}" data-f="${i}" ${t.amount > .02 && t.fill != f ? 'disabled style="opacity:.35"' : ''}>${dot(f.color)}${R.BASES[f.base].name}${f.glitter ? ' + paillettes' : ''}${f.beads ? ' + billes' : ''}${G.mode == 'rush' ? `<span class="n">${f.portions}</span>` : ''}</button>`).join('')}</div><div class="gauge"><u style="left:${(R.FILL.target - R.FILL.good) / 1.1 * 100}%;width:${R.FILL.good * 2 / 1.1 * 100}%"></u><i></i></div><div class="r act"><button class="btn y" id="pour" ${t.fill ? '' : 'disabled'}>Garnir</button><button class="btn" id="fold" ${t.amount > .25 ? '' : 'disabled'}>Plisser</button></div>` : '<div class="r act"><button class="btn" id="mk">Fabriquer du slime</button></div>'}`;
    if (t.stage == 'fold') h += '<div class="gauge"><i></i><span>Passe le doigt sur tous les points roses</span></div>';
    if (t.stage == 'deco') h += `<div class="say">${t.tool == 'strass' ? `Touche le dumpling pour coller des strass (${t.sq.spec.strass.length})` : 'Et voilà !'}</div>${has('strass') || has('wax') ? `<div class="r">${has('strass') ? `<button class="opt ${t.tool == 'strass' ? 'on' : ''}" id="str">Strass</button>${t.sq.spec.strass.length ? '<button class="opt" id="nostr">Tout enlever</button>' : ''}` : ''}${has('wax') ? `<button class="opt ${t.sq.spec.wax ? 'on' : ''}" id="wax">Croûte de cire</button>` : ''}</div>` : ''}<div class="r act"><button class="btn w" id="bin" style="background:var(--soft);flex:.6">Jeter</button><button class="btn" id="serve">${G.mode == 'rush' ? 'Servir' : 'Terminé'}</button></div>`;
  } else {
    h += `<div class="say">${G.mode == 'rush' ? pet?.waxOn ? 'Appuie fort pour craquer la cire !' : 'Presse-le bien pour le client !' : 'Presse autant que tu veux'}</div>${G.mode == 'rush' ? '' : `<div class="r act"><button class="btn w" id="again" style="background:var(--soft)">En faire un autre</button>${G.old ? '<button class="btn w" id="drop" style="background:var(--soft);flex:.7">Retirer</button>' : `<button class="btn" id="keep">Garder</button>`}</div>`}`;
  }
  d.innerHTML = h; gauge();
  on('[data-b]', e => { b.base(e.dataset.b); dock(); }); on('[data-c]', e => { if (!b.f.base) return toast('D\'abord une base'); b.color(e.dataset.c); dock(); }); on('[data-k]', e => { b.bit(e.dataset.k); dock(); });
  on('#emp', () => { newBowl(); sfx.tap(); dock(); }); on('#pot', potIt); on('#res', () => { if (G.stock.length > 5) return toast('La réserve est pleine'); G.stock.push({ ...b.take(), portions: 2 }); newBowl(); sfx.plop(); toast(G.mode == 'rush' ? 'En réserve : 2 portions' : 'En réserve'); if (t.stage == 'fill' || t.stage == 'skin') go('table'); else dock(); });
  on('#t-bowl', () => { sfx.tap(); go('bowl'); }); on('#t-table', () => { sfx.tap(); go('table'); }); on('#mk', () => go('bowl'));
  on('[data-t]', e => { t.setType(e.dataset.t); dock(); }); on('[data-s]', e => { const c = e.dataset.s; t.setSkin(c == 'clear' ? null : c, c == 'clear'); dock(); }); on('[data-f]', e => { sfx.tap(); t.setFill(+e.dataset.f); dock(); });
  const p = $('#pour'); if (p) { p.onpointerdown = e => { wake(); try { p.setPointerCapture(e.pointerId); } catch {} G.pouring = true; }; p.onpointerup = p.onpointercancel = () => { if (G.pouring) { G.pouring = false; dock(); } }; p.oncontextmenu = e => e.preventDefault(); }
  on('#fold', () => { G.pouring = false; t.startFold(); sfx.tap(); dock(); }); on('#str', () => { t.tool = t.tool ? null : 'strass'; sfx.tap(); dock(); }); on('#nostr', () => { t.sq.clearGems(); sfx.tap(); dock(); });
  on('#wax', () => { const s = t.sq; if (s.spec.wax) { s.shards.forEach(m => s.group.remove(m)); s.shards = []; s.waxOn = false; s.spec.wax = false; sfx.tap(); } else { s.spec.wax = true; s.spec.cracked = false; s.addWax(); s.soft.bounce(1.5); sfx.plop(); t.tool = null; } dock(); });
  on('#bin', () => { newTable(); sfx.plop(); dock(); }); on('#serve', () => serve(t.sq)); on('#again', () => { sfx.tap(); if (pet) setPet(null); G.old = null; go('bowl'); }); on('#keep', keep); on('#drop', () => { save.shelf.splice(save.shelf.findIndex(s => JSON.stringify(s) == G.old), 1); store(); setPet(null); G.old = null; go('bowl'); shelf(); });
  spot();
}
function gauge() { const g = $('.gauge i'); if (g) { const t = G.table, v = G.view == 'bowl' ? G.bowl.mix : t.stage == 'roll' ? t.dough.roll : t.stage == 'fill' ? t.amount / 1.1 : t.stage == 'fold' ? t.done / t.dough.n : 0; g.style.transform = `scaleX(${v})`; } }
const go = v => { G.view = v; dock(); };
function newBowl() { G.bowl.clear(); G.bowl = new Bowl(); }
function newTable() { G.table.clear(); G.table = new Table(); }
function potIt() { const { q, ...f } = G.bowl.take(), sq = new Squishy({ type: 'pot', fill: { ...f, mix: q }, q: { mix: q } }); if (!serve(sq)) sq.dispose(); }
function serve(sq) {
  if (G.mode == 'rush') {
    const all = G.active.map((o, i) => [R.faults(sq.spec, o), i]), sel = all[G.sel], hit = !sel[0].length ? sel : all.find(a => !a[0].length);
    if (!hit) { sfx.no(); toast(sel[0][0], false, 2200); return false; } G.sel = hit[1]; orders();
  }
  if (sq.spec.type == 'pot') newBowl(); else { scene.remove(sq.group); G.table.sq = null; newTable(); }
  toPress(sq); return true;
}
function toPress(sq, old) { setPet(sq); G.old = old ? JSON.stringify(sq.spec) : null; G.pressed = 0; if (G.mode == 'rush') setClient(G.folk + G.done); go('press'); sfx.plop(); }
function keep() { const s = pet.spec; delete s.cracked; if (save.shelf.length >= 24) save.shelf.shift(); save.shelf.push(JSON.parse(JSON.stringify(s))); store(); sfx.good(); toast('Sur l\'étagère !', true, 900); G.old = JSON.stringify(s); dock(); }
function delivered() {
  if (G.leaving) return; G.leaving = true; const c = R.care(pet.spec), s = G; G.cares.push(c); G.done++; $('.ord.sel')?.classList.add('ok'); sfx.good(); toast(c >= R.PERFECT ? 'Parfait !' : c >= .75 ? 'Super !' : 'Merci !', true, 1000); s.joy = 1; clock();
  setTimeout(() => { if (G != s) return; G.leaving = false; G.active.splice(G.sel, 1); if (G.queue.length) G.active.push(G.queue.shift()); G.sel = 0; setPet(null); setClient(null); if (!G.active.length) return win(); orders(); const o = order(), t = G.table; go(o.type != 'pot' && t && (t.stage == 'deco' || G.stock.some(f => R.fillFits(f, o))) ? 'table' : 'bowl'); }, 1150);
}
function clock() { const e = $('#tl'); if (!e) return; const s = mmss(max(0, Math.ceil(G.left))); if (e.textContent != s) { e.textContent = s; if (G.left < 10 && G.left > 0) sfx.tick(); } $('#ct').textContent = `${G.done} / ${G.count}`; $('.time i').style.transform = `scaleX(${max(0, G.left / G.total)})`; if (G.left < 20 && !G.hot) { G.hot = true; $('.time').classList.add('hot'); music(true, true); } }
function pause(on1) { if (G.mode != 'rush' || G.over || G.paused == on1) return; G.paused = on1; if (!on1) { $('.sheet')?.remove(); music(true, G.hot); return; } music(false); ui.insertAdjacentHTML('beforeend', '<div class="sheet"><div class="box"><h2>Pause</h2><button class="btn" id="re">Reprendre</button><button class="btn w" id="rs">Recommencer</button><button class="btn w" id="qt">Quitter le rush</button></div></div>'); on('#re', () => pause(false)); on('#rs', () => rush(G.n)); on('#qt', map); }
function win() {
  G.over = true; orders(); music(false); const n = G.n, st = R.rushStars(G.cares, G.left, G.total), first = n == save.rush; save.stars[n] = max(save.stars[n] || 0, st); const news = first ? R.wonBy(n + 1) : []; if (first) { save.rush = n + 1; save.isNew.push(...news.map(o => o.id)); } store(); sfx.win(); confetti();
  const care = Math.round(G.cares.reduce((a, b) => a + b) / G.cares.length * 100);
  ui.insertAdjacentHTML('beforeend', `<div class="sheet"><div class="box"><h2>Rush ${n + 1} réussi !</h2>${stars(st, 'xl')}<div class="facts"><div><b>${care} %</b>de soin</div><div><b>${mmss(G.left)}</b>de reste</div></div>${st < 3 ? `<p>${care < 90 ? 'Une étoile de plus avec 90 % de soin.' : 'Une étoile de plus en gardant un quart du temps.'}</p>` : ''}<button class="btn" id="nx">${news.length ? 'Voir ce que tu gagnes' : 'Continuer'}</button><button class="btn w" id="rs">Rejouer</button></div></div>`);
  on('#nx', () => news.length ? reveal(news, n) : map()); on('#rs', () => rush(n));
}
function reveal(news, n) {
  $('.sheet')?.remove(); const o = news.find(x => !x.color), c = news.filter(x => x.color); sfx.reveal(); confetti();
  ui.insertAdjacentHTML('beforeend', `<div class="sheet"><div class="box reveal"><p>${o ? 'Nouvelle option' : 'Nouvelles couleurs'}</p>${o ? `<img class="big" alt="" src="${pic(OPTPIC[o.id]())}"><h2>${o.name}</h2><p>${o.tip}</p>` : ''}${c.length ? `<div class="r">${c.map(x => optImg(x)).join('')}</div><p>${o ? 'Et deux couleurs : ' : ''}${c.map(x => x.name.toLowerCase()).join(' et ')}</p>` : ''}${n + 1 < R.RUSHES.length ? '<button class="btn" id="nx">Rush suivant</button>' : '<p>Bravo, tu as fini les deux premiers chapitres !</p>'}<button class="btn w" id="cs">Essayer en casual</button><button class="btn w" id="mp">Retour aux rushs</button></div></div>`);
  on('#nx', () => { map(); brief(n + 1); }); on('#cs', casual); on('#mp', map);
}
function lose() { G.over = true; music(false); sfx.lose(); ui.insertAdjacentHTML('beforeend', `<div class="sheet"><div class="box"><h2>Temps écoulé</h2><p>${G.done} commande${G.done > 1 ? 's' : ''} sur ${G.count}. Tu y étais presque !</p><button class="btn" id="rs">Réessayer</button><button class="btn w" id="mp">Retour aux rushs</button></div></div>`); on('#rs', () => rush(G.n)); on('#mp', map); }

// ---- fingers ----
const ray = new T.Raycaster(), ndc = new T.Vector2(), plane = new T.Plane(new T.Vector3(0, 1, 0), -.2), ptr = new Map(), hitV = new T.Vector3();
const aim = e => { ndc.set(e.clientX / W * 2 - 1, 1 - e.clientY / H * 2); ray.setFromCamera(ndc, cam); };
function touch(mesh) { const h = mesh && ray.intersectObject(mesh, false)[0]; if (!h) return null; return { p: mesh.parent.worldToLocal(h.point.clone()), n: h.face.normal.clone() }; }
canvas.addEventListener('pointerdown', e => {
  wake(); aim(e); try { canvas.setPointerCapture(e.pointerId); } catch {} const P = { x: e.clientX, y: e.clientY, d: 0 }; ptr.set(e.pointerId, P); if (G.paused || G.over) return;
  if (G.view == 'bowl' && G.bowl?.mesh) { const h = touch(G.bowl.mesh); if (h) { P.soft = G.bowl.soft; P.mesh = G.bowl.mesh; P.i = P.soft.press(h.p, h.n, .4, .34); sfx.knead(); } }
  else if (G.view == 'table') { const t = G.table; if (t.stage == 'fold') foldRay(t); else if (t.stage == 'deco') { const h = touch(t.sq.skin); if (h) { if (t.tool == 'strass' && t.sq.spec.strass.length < 30) { t.sq.addGem(dirOf(h.p, t.sq)); sfx.gem(); t.sq.soft.bounce(.7); dock(); } else grab(P, t.sq, h); } } }
  else if (pet && (G.view == 'press' || G.view == 'home')) { const h = touch(pet.skin); if (h) grab(P, pet, h); else P.spin = pet; }
});
const dirOf = (p, sq) => { const d = p.clone(), q = shape(sq.kind).attributes.position, v = new T.Vector3(); let b = 0, bd = 9; for (let i = 0; i < q.count; i++) { const x = v.fromBufferAttribute(q, i).distanceToSquared(p); if (x < bd) { bd = x; b = i; } } const w = shape(sq.kind).parameters.widthSegments + 1, a = b % w / (w - 1) * PI * 2, th = Math.floor(b / w) / shape(sq.kind).parameters.heightSegments * PI; return d.set(-cos(a) * sin(th), cos(th), sin(a) * sin(th)); };
function foldRay(t) { if (ray.ray.intersectPlane(plane, hitV)) t.foldAt(hitV); }
function grab(P, sq, h) {
  P.sq = sq; if (sq.waxOn) { P.wax = h.p; P.r = .25; crackAt(P, 0); return; } P.soft = sq.soft; P.mesh = sq.skin; P.i = sq.soft.press(h.p, h.n, .5, .62); P.t = now; sfx.squish(); if (sq.spec.fill.beads) sfx.crunch(); if (G.view == 'home') sink(); else navigator.vibrate?.(8);
}
function crackAt(P, dt) { P.r += dt * 1.5; if (P.sq.crack(P.wax, P.r)) { sfx.crack(); navigator.vibrate?.(15); P.sq.soft.bounce(.5); } if (!P.sq.waxOn) { P.wax = null; if (G.view == 'press') dock(); } }
canvas.addEventListener('pointermove', e => {
  const P = ptr.get(e.pointerId); if (!P || G.paused || G.over) return; const dx = e.clientX - P.x, dy = e.clientY - P.y, d = Math.hypot(dx, dy); P.x = e.clientX; P.y = e.clientY; aim(e);
  if (P.wax) { const h = touch(P.sq.skin); if (h) P.wax = h.p; return; }
  if (P.soft) { const h = touch(P.mesh); if (h) P.soft.move(P.i, h.p, h.n); if (G.view == 'home' && (P.g = (P.g || 0) + d) > 16) { P.g = 0; grain(P.soft.f[P.i].depth); } if (G.view == 'bowl' && P.soft == G.bowl.soft) { G.bowl.knead(d / scale / 11); P.d += d; if (P.d > 60) { P.d = 0; sfx.knead(); if (G.bowl.f.beads) sfx.crunch(); } } else if ((P.d += d) > 70) { P.d = 0; if (P.sq?.spec.fill.beads) sfx.crunch(); } }
  else if (G.view == 'table' && G.table.stage == 'roll') { G.table.rolling(d / scale / 9); if ((P.d += d) > 70) { P.d = 0; sfx.knead(); } }
  else if (G.view == 'table' && G.table.stage == 'fold') foldRay(G.table);
  else if (P.spin?.group) P.spin.spin = (P.spin.spin || 0) + dx * .012;
});
const up = e => { const P = ptr.get(e.pointerId); ptr.delete(e.pointerId); if (!P?.soft) return; const dep = P.soft.f[P.i].depth; P.soft.release(P.i); if (P.sq) sfx.unsquish(); if (G.view == 'home') rise(dep); if (G.mode == 'rush' && G.view == 'press' && P.sq == pet && pet && !pet.waxOn && dep > .15) delivered(); };
canvas.addEventListener('pointerup', up); canvas.addEventListener('pointercancel', up); document.addEventListener('contextmenu', e => e.preventDefault()); document.addEventListener('visibilitychange', () => { if (document.hidden && G.mode == 'rush') pause(true); });

// ---- loop ----
let now = 0, last = 0;
export function tick(dt) {
  now += dt; if (!G.paused && !G.over) {
    if (G.mode == 'rush' && !G.leaving) { G.left -= dt; clock(); if (G.left <= 0) lose(); }
    if (G.pouring && G.table?.stage == 'fill') { G.table.pour(dt); if ((G.gl = (G.gl || 0) + dt) > .16) { G.gl = 0; sfx.knead(); } if (G.table.amount > R.FILL.target - R.FILL.good && $('#fold')?.disabled) $('#fold').disabled = false; }
    for (const P of ptr.values()) if (P.wax && P.sq.waxOn) crackAt(P, dt);
    G.bowl?.update(dt); G.table?.update(dt);
  }
  if (pet) { pet.update(dt); pet.group.rotation.y += ((pet.spin || 0) - pet.group.rotation.y) * min(1, dt * 10); if (G.view == 'home' && !ptr.size && now % 4 < dt) pet.soft.bounce(1.3); }
  if (client) { const j = G.joy > 0; if (j) G.joy -= dt; client.position.y = 1.15 + (j ? Math.abs(sin(now * 11)) * .5 : sin(now * 2) * .03); client.rotation.z = j ? sin(now * 11) * .09 : 0; client.userData.eyes.forEach(e => e.scale.y = j ? .35 : now % 3.4 < .12 ? .15 : 1.3); }
  if ($('.page')) return;   // hidden behind a full page
  frameCam(dt); gl.render(scene, cam);
}
function loop(t) { const dt = min(.05, (t - last) / 1000 || 0); last = t; if (!window.__still) tick(dt); requestAnimationFrame(loop); }
resize(); home(); requestAnimationFrame(loop);
// For tests: drives the real game.
window.__squishy = { get G() { return G; }, get save() { return save; }, set save(s) { save = { ...R.newSave(), ...s }; home(); }, get pet() { return pet; }, tick, rush, casual, map, inventory, home, X, cam, R, T };
