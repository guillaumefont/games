// The squishies themselves: shapes, the soft material that dents under a finger and rises back slowly,
// the bits stuck in or on them, and the wax crust that cracks.
import * as T from './lib/three.module.js';
import { COLORS } from './rules.js';

const { abs, cos, sin, exp, max, min, PI, hypot, random } = Math;
const clamp = (x, a = 0, b = 1) => min(b, max(a, x));
const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
export { clamp, smooth };

// ---- shapes: a point of the surface for each direction ----
const ell = (d, a, b, c, n = 2) => 1 / (abs(d.x / a) ** n + abs(d.y / b) ** n + abs(d.z / c) ** n) ** (1 / n);
export const SHAPES = {
  bowl(d) { const r = ell(d, 1.28, .62, 1.28, 2.4); return [d.x * r, d.y * r * (d.y < 0 ? .7 : 1), d.z * r]; },
  jar(d) { const r = ell(d, .93, .72, .93, 7); const s = hypot(d.x, d.z) || 1, h = ell({ x: s, y: d.y, z: 0 }, .93, .72, 1, 7);
    return [d.x * h, d.y * h, d.z * h, r]; },
  dum(d) {
    const r = ell(d, 1.32, .84, .86);
    let x = d.x * r, y = d.y * r, z = d.z * r;
    const pl = smooth(.05, .75, d.y), end = 1 - .3 * (x / 1.32) ** 2;
    const f = 1 + .045 * cos(x * 15) * pl; z *= f; y *= end;
    const crest = smooth(.2, .85, d.y) * exp(-((z / .2) ** 2)) * smooth(1.32, .85, abs(x));
    y += crest * (.24 + .05 * cos(x * 15)); z += crest * .07 * sin(x * 15);
    return [x, max(y, -.46), z];
  },
  mini(d) {
    const r = ell(d, .98, .8, .98); let x = d.x * r, y = d.y * r, z = d.z * r;
    const a = Math.atan2(z, x), pl = smooth(.05, .8, d.y), f = 1 + .08 * cos(a * 11 + d.y * 4) * pl;
    x *= f; z *= f; y += .2 * smooth(.95, 1, d.y);
    return [x, max(y, -.5), z];
  },
};
export const FLOOR = { bowl: -.44, jar: -.72, dum: -.46, mini: -.5 };
const cache = {};
export function shape(kind, k = 1) {
  const key = kind + k; if (cache[key]) return cache[key];
  const g = new T.SphereGeometry(1, kind == 'dum' ? 150 : 110, 70), p = g.attributes.position, d = new T.Vector3();
  for (let i = 0; i < p.count; i++) { d.fromBufferAttribute(p, i).normalize(); const q = SHAPES[kind](d); p.setXYZ(i, q[0] * k, q[1] * k, q[2] * k); }
  weld(g, kind == 'dum' ? 150 : 110, 70);
  return cache[key] = g;
}
// Normals that do not show the seam of the sphere.
export function weld(g, w) {
  g.computeVertexNormals(); const n = g.attributes.normal, h = n.count / (w + 1), v = new T.Vector3(), u = new T.Vector3();
  for (let j = 0; j < h; j++) { const a = j * (w + 1), b = a + w; v.fromBufferAttribute(n, a).add(u.fromBufferAttribute(n, b)).normalize(); n.setXYZ(a, v.x, v.y, v.z); n.setXYZ(b, v.x, v.y, v.z); }
  n.needsUpdate = true; g.computeBoundingSphere(); return g;
}

// ---- the soft part: up to four fingers, each a dent that comes back slowly ----
const GLSL = `
uniform vec4 uP[4]; uniform vec4 uD[4]; uniform vec3 uSq; uniform float uFl; varying float vDent; varying vec3 vP;
vec3 soft(vec3 p){ vec3 q=p;
 for(int i=0;i<4;i++){ float d=uP[i].w; if(abs(d)<.0005) continue; vec3 v=p-uP[i].xyz, a=uD[i].xyz; float r=uD[i].w, l=length(v)/r;
  float w=exp(-l*l); q+=a*d*w; float ring=exp(-(l-1.35)*(l-1.35)*4.); q+=(v-a*dot(v,a))*ring*d*.28-a*ring*d*.14;
  float c=dot(p,a); q-=a*c*d*.16; q+=(p-a*c)*d*.09; }
 q.y=uFl+(q.y-uFl)*uSq.y; q.xz*=uSq.x; q.x+=(q.y-uFl)*uSq.z; q.y=max(q.y,uFl); return q; }
`;
export class Soft {
  constructor(floor) {
    this.u = { uP: { value: [0, 1, 2, 3].map(() => new T.Vector4(9, 9, 9, 0)) }, uD: { value: [0, 1, 2, 3].map(() => new T.Vector4(0, -1, 0, .4)) }, uSq: { value: new T.Vector3(1, 1, 0) }, uFl: { value: floor } };
    this.f = [0, 1, 2, 3].map(() => ({ held: false, depth: 0, goal: 0 })); this.sq = 1; this.vs = 0; this.ln = 0; this.vl = 0; this.rise = 1.1;
  }
  press(p, n, r = .42, goal = .55) {
    let i = this.f.findIndex(f => !f.held && f.depth < .02); if (i < 0) i = this.f.map((f, k) => [f.held ? 9 : f.depth, k]).sort((a, b) => a[0] - b[0])[0][1];
    this.u.uP.value[i].set(p.x, p.y, p.z, this.f[i].depth); this.u.uD.value[i].set(-n.x, -n.y, -n.z, r);
    Object.assign(this.f[i], { held: true, goal }); return i;
  }
  move(i, p, n) { const a = this.u.uP.value[i], b = this.u.uD.value[i]; this.vl += clamp((p.x - a.x) * .8, -.2, .2); a.x += (p.x - a.x) * .5; a.y += (p.y - a.y) * .5; a.z += (p.z - a.z) * .5; b.x += (-n.x - b.x) * .3; b.y += (-n.y - b.y) * .3; b.z += (-n.z - b.z) * .3; }
  release(i) { if (this.f[i].held) { this.f[i].held = false; this.vs += .6 * this.f[i].depth; } }
  releaseAll() { this.f.forEach((_, i) => this.release(i)); }
  bounce(v = 2) { this.vs -= v; }
  get depth() { return this.f.reduce((a, f) => a + f.depth, 0); }
  update(dt) {
    this.f.forEach((f, i) => { if (f.held) f.depth += (f.goal - f.depth) * (1 - exp(-dt * 11)); else f.depth = max(0, f.depth - dt * (.12 + f.depth * 1.6) / this.rise); this.u.uP.value[i].w = f.depth; });
    const n = max(1, Math.ceil(dt / .012)), h = dt / n;
    for (let k = 0; k < n; k++) { this.vs += (-(this.sq - 1) * 160 - this.vs * 9) * h; this.sq += this.vs * h; this.vl += (-this.ln * 130 - this.vl * 7) * h; this.ln += this.vl * h; }
    this.sq = clamp(this.sq, .55, 1.5); this.ln = clamp(this.ln, -.4, .4);
    this.u.uSq.value.set(1 / Math.sqrt(this.sq), this.sq, this.ln);
  }
  // Makes a material follow the dents. inst: small rigid bits that ride on the surface.
  // slime: colours that swirl together while kneading (sw = {uA,uB,uMix,uTw} uniforms).
  wrap(mat, { inst = false, sw = null } = {}) {
    const u = this.u;
    mat.onBeforeCompile = s => {
      Object.assign(s.uniforms, u, sw || {});
      s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\n' + GLSL);
      if (inst) s.vertexShader = s.vertexShader.replace('#include <project_vertex>', `vec3 ic=instanceMatrix[3].xyz; vP=ic; vDent=0.;
        vec4 mvPosition=vec4((instanceMatrix*vec4(transformed,1.)).xyz+soft(ic)-ic,1.); mvPosition=modelViewMatrix*mvPosition; gl_Position=projectionMatrix*mvPosition;`);
      else {
        s.vertexShader = s.vertexShader.replace('#include <begin_vertex>', `vP=position; vec3 transformed=soft(position); vDent=0.; for(int i=0;i<4;i++){vec3 v=position-uP[i].xyz; float r=uD[i].w; vDent+=uP[i].w*exp(-dot(v,v)/(r*r));}`);
        if (!mat.isMeshDepthMaterial) s.vertexShader = s.vertexShader.replace('#include <beginnormal_vertex>', `vec3 n0=normal, t0=normalize(abs(n0.y)<.9?cross(n0,vec3(0.,1.,0.)):cross(n0,vec3(1.,0.,0.))), b0=cross(n0,t0), s0=soft(position);
          vec3 objectNormal=normalize(cross(soft(position+t0*.02)-s0,soft(position+b0*.02)-s0)+n0*1e-6);`);
      }
      if (inst || mat.isMeshDepthMaterial) return;
      let f = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying float vDent; varying vec3 vP;' + (sw ? 'uniform vec3 uA,uB; uniform float uMix,uTw;' : ''));
      if (sw) f = f.replace('#include <color_fragment>', `float rr=length(vP.xz), an=atan(vP.z,vP.x)+uTw*(1.35-rr);
        float spot=smoothstep(.62,.5,rr+.06*sin(an*5.)), swl=smoothstep(.25,.75,.5+.5*sin(an*3.+rr*5.+vP.y*4.));
        float k=mix(mix(spot,swl,smoothstep(.0,.3,uMix)),1.,smoothstep(.55,1.,uMix)); diffuseColor.rgb*=mix(uA,uB,k);`);
      f = f.replace('#include <opaque_fragment>', `float fr=pow(1.-clamp(abs(dot(normal,normalize(vViewPosition))),0.,1.),2.2);
        outgoingLight+=diffuseColor.rgb*(fr*.45+.05); outgoingLight*=1.-clamp(vDent,0.,1.)*.3; #ifdef GLASSY\n diffuseColor.a=clamp(diffuseColor.a+fr*.5,0.,1.);\n#endif\n#include <opaque_fragment>`);
      s.fragmentShader = f.replace('outgoingLight*=1.-clamp(vDent,0.,1.)*.3; #ifdef', 'outgoingLight*=1.-clamp(vDent,0.,1.)*.3;\n#ifdef');
    };
    mat.customProgramCacheKey = () => 'soft' + inst + !!sw + mat.type;
    return mat;
  }
}

// ---- looks ----
const LOOK = {
  glossy: { roughness: .2, opacity: 1 }, clear: { roughness: .06, opacity: .58 }, butter: { roughness: .85, opacity: 1 },
};
export const rawColor = { glossy: '#fdf6fb', clear: '#dff4f6', butter: '#fff2cf' };
export const mixColor = (base, color) => new T.Color(COLORS[color].hex).lerp(new T.Color('#fff'), base == 'butter' ? .28 : .04);

export function slimeMat(soft, base, sw) {
  const l = LOOK[base], m = new T.MeshStandardMaterial({ color: '#fff', roughness: l.roughness, transparent: l.opacity < 1, opacity: l.opacity, envMapIntensity: base == 'butter' ? .5 : 1.1 });
  if (l.opacity < 1) { m.defines = { ...m.defines, GLASSY: 1 }; m.depthWrite = false; }
  return soft.wrap(m, { sw });
}
export const swirl = (a, b, mix = 1) => ({ uA: { value: new T.Color(a) }, uB: { value: new T.Color(b) }, uMix: { value: mix }, uTw: { value: 0 } });

const beadGeo = new T.SphereGeometry(.062, 10, 8), flakeGeo = new T.CircleGeometry(.042, 6), gemGeo = new T.OctahedronGeometry(.1, 0);
const BEADS = ['#ff5d9e', '#ffd84d', '#57d6ff', '#8f6bff', '#ffffff', '#5fe39a'], FLAKES = ['#ffe27a', '#ffffff', '#ffb3ec', '#a9f0ff'], GEMS = ['#ff4f93', '#ffe45c', '#4ac7ff', '#a274ff', '#48e2a5'];
export function bits(soft, kind, n) {
  const mat = kind == 'beads' ? new T.MeshStandardMaterial({ roughness: .35 }) : kind == 'glitter' ? new T.MeshStandardMaterial({ roughness: .22, metalness: .85, side: 2, emissive: '#fff', emissiveIntensity: .12 }) : new T.MeshStandardMaterial({ roughness: .08, metalness: .25, flatShading: true });
  const m = new T.InstancedMesh(kind == 'beads' ? beadGeo : kind == 'glitter' ? flakeGeo : gemGeo, soft.wrap(mat, { inst: true }), n);
  const pal = kind == 'beads' ? BEADS : kind == 'glitter' ? FLAKES : GEMS; for (let i = 0; i < n; i++) m.setColorAt(i, new T.Color(pal[i % pal.length]));
  m.frustumCulled = false; return m;
}
const M = new T.Matrix4(), Q = new T.Quaternion(), V = new T.Vector3(), S = new T.Vector3(1, 1, 1), Z = new T.Vector3(0, 0, 1), W = new T.Vector3();
// Spreads bits over a surface: t = 0 bunched on top, 1 everywhere.
export function scatter(mesh, kind, t = 1, k = 1, seedList = mesh.userData.seeds) {
  if (!seedList) { seedList = mesh.userData.seeds = Array.from({ length: mesh.count }, () => { const y = 1 - random() * 1.7, a = random() * 6.283; return { y, a, a2: random() * 6.283, r: random(), tilt: random() * 2 - 1, in: .86 + random() * .13 }; }); }
  seedList.forEach((s, i) => {
    const y = s.y * t + (1 - t) * (1 - s.r * .16), h = Math.sqrt(max(0, 1 - y * y)), a = s.a + t * 2; V.set(cos(a) * h, y, sin(a) * h);
    const p = SHAPES[kind](V), q = mesh.geometry == flakeGeo ? .985 : s.in + .05; W.copy(V); W.y *= 1.6; W.normalize();
    W.x += s.tilt * .5; W.z += (s.r - .5) * .8; W.normalize(); Q.setFromUnitVectors(Z, W);
    M.compose(V.set(p[0] * k * q, p[1] * k * q + (mesh.geometry == flakeGeo ? .012 : 0), p[2] * k * q), Q, S); mesh.setMatrixAt(i, M);
  });
  mesh.instanceMatrix.needsUpdate = true;
}

const ink = '#3a0f3d';
function face(soft, kind, g) {
  const add = (geo, mat, dirs, off = 0, rot = 0) => { const m = new T.InstancedMesh(geo, soft.wrap(mat, { inst: true }), dirs.length); m.frustumCulled = false;
    dirs.forEach((d, i) => { V.set(...d).normalize(); const p = SHAPES[kind](V); const n = W.set(p[0] * .6, p[1] * .9 + .1, p[2] * 1.6).normalize(); Q.setFromUnitVectors(Z, n); if (rot) Q.multiply(new T.Quaternion().setFromAxisAngle(Z, rot));
      M.compose(V.set(p[0] + n.x * off, p[1] + n.y * off, p[2] + n.z * off), Q, S); m.setMatrixAt(i, M); }); g.add(m); return m; };
  const s = kind == 'mini' ? 1.15 : 1, y = .02;
  const eye = new T.SphereGeometry(.085 * s, 14, 12); eye.scale(1, 1.2, .55);
  add(eye, new T.MeshStandardMaterial({ color: ink, roughness: .12 }), [[-.33, y, 1], [.33, y, 1]]);
  add(new T.SphereGeometry(.03 * s, 8, 6), new T.MeshBasicMaterial({ color: '#fff' }), [[-.3, y + .07, 1], [.36, y + .07, 1]], .04);
  const ch = new T.SphereGeometry(.09 * s, 12, 8); ch.scale(1.2, .7, .18);
  add(ch, new T.MeshStandardMaterial({ color: '#ff5f8f', roughness: .8, transparent: true, opacity: .65 }), [[-.56, y - .13, 1], [.56, y - .13, 1]]);
  add(new T.TorusGeometry(.075 * s, .02 * s, 8, 14, PI), new T.MeshStandardMaterial({ color: ink, roughness: .4 }), [[0, y - .1, 1]], .01, PI);
}

// ---- a finished squishy ----
export class Squishy {
  constructor(spec) {
    this.spec = spec; this.kind = spec.type == 'pot' ? 'jar' : spec.type; this.soft = new Soft(FLOOR[this.kind]);
    const g = this.group = new T.Group(), s = this.soft, f = spec.fill; this.shards = [];
    const body = (kind, k, mat, cast) => { const m = new T.Mesh(shape(kind, k), mat); if (cast) { m.castShadow = true; m.customDepthMaterial = s.wrap(new T.MeshDepthMaterial({ depthPacking: T.RGBADepthPacking })); } g.add(m); return m; };
    const col = mixColor(f.base, f.color), mix = f.mix ?? 1;
    const stuff = (kind, k) => { for (const [b, n] of [['beads', 80], ['glitter', 150]]) if (f[b]) { const m = bits(s, b, n); scatter(m, kind, 1, k); g.add(m); } };
    if (spec.type == 'pot') {
      this.skin = body('jar', 1, slimeMat(s, f.base, swirl(rawColor[f.base], col, mix)), true); stuff('jar', f.base == 'clear' ? .97 : 1);
      const glass = new T.Mesh(new T.CylinderGeometry(1.04, 1, 1.72, 48, 1, true), new T.MeshStandardMaterial({ color: '#fff', transparent: true, opacity: .16, roughness: .03, side: 2, depthWrite: false })); glass.position.y = .06; glass.renderOrder = 3; g.add(glass);
      const rim = new T.Mesh(new T.TorusGeometry(1.04, .05, 10, 48), new T.MeshStandardMaterial({ color: '#ffe45c', roughness: .3 })); rim.rotation.x = PI / 2; rim.position.y = .92; g.add(rim);
      this.size = 1; this.lift = .8;
    } else {
      const k = this.kind, clear = spec.skin.clear;
      if (clear) { const m = body(k, .87, slimeMat(s, f.base == 'clear' ? 'glossy' : f.base, swirl(rawColor[f.base], col, mix)), false); m.renderOrder = 1; stuff(k, .93); }
      const mat = s.wrap(new T.MeshStandardMaterial({ color: clear ? '#fff' : new T.Color(COLORS[spec.skin.color].hex).lerp(new T.Color('#fff'), .22), roughness: clear ? .1 : .5, transparent: clear, opacity: clear ? .24 : 1, depthWrite: !clear, defines: clear ? { STANDARD: '', GLASSY: 1 } : { STANDARD: '' } }));
      this.skin = body(k, 1, mat, true); this.skin.renderOrder = 2; face(s, k, g);
      this.size = k == 'mini' ? .78 : 1; this.lift = -FLOOR[k] * this.size; g.scale.setScalar(this.size);
      const n = spec.strass; this.gems = [];
      if (typeof n == 'number') { spec.strass = []; const a = [[-.75, .55], [-.45, .8], [-.12, .9], [.2, .88], [.52, .76], [.8, .5], [0, .6]]; for (let i = 0; i < n; i++) this.addGem(new T.Vector3(a[i][0], a[i][1], .75).normalize()); }
      else n.forEach((d, i) => this.addGem(new T.Vector3(...d), true));
      if (spec.wax && !spec.cracked) this.addWax();
    }
  }
  addGem(dir, keep) {
    const p = SHAPES[this.kind](dir.clone().normalize()), i = this.gems.length, m = bits(this.soft, 'gem', 1); m.setColorAt(0, new T.Color(GEMS[i % GEMS.length]));
    const n = W.set(p[0] * .6, p[1] * 1.2 + .15, p[2] * 1.3).normalize(); Q.setFromUnitVectors(Z, n); M.compose(V.set(...p), Q, S.set(1, 1, .6)); S.set(1, 1, 1); m.setMatrixAt(0, M); this.gems.push(m); this.group.add(m); if (!keep) this.spec.strass.push(dir.toArray());
  }
  clearGems() { this.gems.forEach(m => this.group.remove(m)); this.gems = []; this.spec.strass = []; }
  addWax() {
    const src = shape(this.kind, 1).toNonIndexed(), p = src.attributes.position, n = src.attributes.normal, N = 46, seeds = [];
    for (let i = 0; i < N; i++) { const y = 1 - 2 * (i + .5) / N, a = i * 2.39996 + random() * .5, h = Math.sqrt(1 - y * y); seeds.push(new T.Vector3(...SHAPES[this.kind](V.set(cos(a) * h, y, sin(a) * h)))); }
    const buf = seeds.map(() => [[], []]), c = new T.Vector3(), v = new T.Vector3();
    for (let i = 0; i < p.count; i += 3) {
      c.set(0, 0, 0); for (let k = 0; k < 3; k++) c.add(v.fromBufferAttribute(p, i + k)); c.divideScalar(3); const w = .03 * sin(c.x * 9 + c.y * 7);
      let b = 0, bd = 99; seeds.forEach((s, j) => { const d = s.distanceTo(c) + w * (j % 2 ? 1 : -1); if (d < bd) { bd = d; b = j; } });
      for (let k = 0; k < 3; k++) { v.fromBufferAttribute(n, i + k); const o = [p.getX(i + k) + v.x * .055 - seeds[b].x, p.getY(i + k) + v.y * .055 - seeds[b].y, p.getZ(i + k) + v.z * .055 - seeds[b].z]; buf[b][0].push(...o); buf[b][1].push(v.x, v.y, v.z); }
    }
    this.waxMat = new T.MeshStandardMaterial({ color: new T.Color(this.spec.skin.clear ? mixColor(this.spec.fill.base, this.spec.fill.color) : COLORS[this.spec.skin.color].hex).lerp(new T.Color('#fff'), .62), roughness: .22, transparent: true, opacity: .74, side: 2 });
    seeds.forEach((s, i) => { if (!buf[i][0].length) return; const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(buf[i][0], 3)); g.setAttribute('normal', new T.Float32BufferAttribute(buf[i][1], 3));
      const m = new T.Mesh(g, this.waxMat); m.position.copy(s); m.renderOrder = 4; m.userData = { home: s.clone(), v: null, loose: 0 }; this.group.add(m); this.shards.push(m); });
    this.waxOn = true; this.waxN = this.shards.length;
  }
  // Breaks the wax around a point; returns how many pieces came off.
  crack(pt, r) {
    let n = 0; for (const m of this.shards) if (!m.userData.v) { const d = m.userData.home.distanceTo(pt); if (d < r) { const o = m.userData.home.clone().normalize(); m.userData.v = o.multiplyScalar(1.6 + random() * 1.8).add(new T.Vector3(random() - .5, 1.6 + random() * 1.6, random() * .8)); m.userData.w = new T.Vector3(random() - .5, random() - .5, random() - .5).multiplyScalar(14); n++; } else if (d < r + .5 && !m.userData.loose) { m.userData.loose = 1; m.position.multiplyScalar(1.015); m.rotation.set((random() - .5) * .06, (random() - .5) * .06, (random() - .5) * .06); } }
    if (this.waxOn && this.shards.every(m => m.userData.v)) { this.waxOn = false; this.spec.cracked = true; } return n;
  }
  update(dt) {
    this.soft.update(dt);
    if (this.shards.length) this.shards = this.shards.filter(m => { const u = m.userData; if (!u.v) return true; u.v.y -= 9 * dt; m.position.addScaledVector(u.v, dt); m.rotation.x += u.w.x * dt; m.rotation.y += u.w.y * dt; m.rotation.z += u.w.z * dt; if (m.position.y < -4) { this.group.remove(m); m.geometry.dispose(); return false; } return true; });
  }
  dispose() { this.group.removeFromParent(); this.group.traverse(o => { if (o.isInstancedMesh) o.dispose(); if (o.material) o.material.dispose(); }); }
}

// ---- the dumpling skin on the board: a ball, rolled flat, then gathered pleat by pleat ----
const NW = 120, NH = 44;
export class Dough {
  constructor(type, skin) {
    this.type = type; this.roll = 0; this.n = type == 'mini' ? 5 : 8; this.close = new Float32Array(this.n);
    const g = this.geo = new T.SphereGeometry(1, NW, NH), p = g.attributes.position, d = new T.Vector3(); this.dirs = [];
    const R = this.R = type == 'mini' ? 1.35 : 1.8, k = this.k = type == 'mini' ? .78 : 1, fl = FLOOR[type];
    for (let i = 0; i < p.count; i++) { d.fromBufferAttribute(p, i).normalize(); const row = Math.floor(i / (NW + 1)), th = 1 - row / NH, a = i % (NW + 1) / NW * PI * 2, x = -cos(a), z = sin(a), s = SHAPES[type](d);
      this.dirs.push({ th, a: Math.atan2(z, x), ball: [d.x * .72, d.y * .5 + .5, d.z * .72], open: [x * th * R, .03 + .025 * sin(th * 9), z * th * R], shut: [s[0] * k, (s[1] - fl) * k + .02, s[2] * k] }); }
    this.mesh = new T.Mesh(g, new T.MeshStandardMaterial({ roughness: .55, side: 2 })); this.mesh.castShadow = this.mesh.receiveShadow = true; this.setSkin(skin); this.apply();
  }
  setSkin(s) { const m = this.mesh.material; m.color.set(s.clear ? '#eefcff' : COLORS[s.color].hex); if (!s.clear) m.color.lerp(new T.Color('#fff'), .22); m.transparent = s.clear; m.opacity = s.clear ? .55 : 1; m.roughness = s.clear ? .15 : .55; m.needsUpdate = true; }
  angle(i) { return i / this.n * PI * 2 - PI; }
  apply() {
    const p = this.geo.attributes.position, e = smooth(0, 1, this.roll);
    this.dirs.forEach((d, i) => {
      let o = d.open; if (e < 1) o = [0, 1, 2].map(k => d.ball[k] + (d.open[k] - d.ball[k]) * e);
      const f = ((d.a + PI) / (2 * PI) * this.n + this.n) % this.n, a = Math.floor(f), t = f - a, c0 = this.close[a % this.n], c1 = this.close[(a + 1) % this.n], c = smooth(0, 1, c0 + (c1 - c0) * smooth(0, 1, t));
      const u = sin(c * PI) * .45 * d.th; p.setXYZ(i, o[0] + (d.shut[0] - o[0]) * c, o[1] + (d.shut[1] - o[1]) * c + u, o[2] + (d.shut[2] - o[2]) * c);
    });
    p.needsUpdate = true; weld(this.geo, NW);
  }
}
