// All sounds are made here, nothing is loaded.
let ctx, out, noise, muted = false, musicOn = null, step = 0;
export function wake() {
  if (!ctx) { try { ctx = new (window.AudioContext || window.webkitAudioContext)(); } catch { return; }
    out = ctx.createGain(); out.gain.value = muted ? 0 : .8; out.connect(ctx.destination);
    noise = ctx.createBuffer(1, ctx.sampleRate, ctx.sampleRate); const d = noise.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1; }
  if (ctx.state == 'suspended') ctx.resume();
}
export function mute(m) { muted = m; if (out) out.gain.setTargetAtTime(m ? 0 : .8, ctx.currentTime, .05); }
function tone(f0, f1, dur, vol = .2, type = 'sine', at = 0) {
  if (!ctx) return; const t = ctx.currentTime + at, o = ctx.createOscillator(), g = ctx.createGain(); o.type = type; o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(f1, t + dur);
  g.gain.setValueAtTime(.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + .008); g.gain.exponentialRampToValueAtTime(.0001, t + dur); o.connect(g).connect(out); o.start(t); o.stop(t + dur + .02);
}
function hiss(f, q, dur, vol, at = 0, f1 = f) {
  if (!ctx) return; const t = ctx.currentTime + at, s = ctx.createBufferSource(), b = ctx.createBiquadFilter(), g = ctx.createGain(); s.buffer = noise; b.type = 'bandpass'; b.frequency.setValueAtTime(f, t); b.frequency.exponentialRampToValueAtTime(f1, t + dur); b.Q.value = q;
  g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(.0001, t + dur); s.connect(b).connect(g).connect(out); s.start(t, Math.random() * .8, dur + .02);
}
const r = Math.random;
export const sfx = {
  tap: () => tone(520, 760, .07, .12), plop: () => { tone(300, 90, .16, .3); hiss(700, 2, .1, .12, 0, 300); },
  squish: () => { hiss(420 + r() * 200, 3, .2, .35, 0, 900); tone(150, 85, .15, .18); }, unsquish: () => hiss(800, 3, .3, .13, 0, 350),
  sprinkle: () => { for (let i = 0; i < 9; i++) tone(2200 + r() * 2200, 2000, .04, .05, 'triangle', i * .03); },
  crunch: () => { for (let i = 0; i < 3; i++) hiss(2500 + r() * 2500, 5, .025, .3, r() * .06); }, crack: () => { for (let i = 0; i < 4; i++) hiss(1800 + r() * 3500, 2, .03 + r() * .03, .55, r() * .07); tone(220, 120, .05, .2, 'square'); },
  knead: () => hiss(260 + r() * 240, 4, .12, .22, 0, 520), pleat: i => tone(420 * 1.12 ** i, 520 * 1.12 ** i, .12, .2, 'triangle'),
  gem: () => tone(1500, 2100, .12, .12, 'triangle'), good: () => [523, 659, 784, 1047].forEach((f, i) => tone(f, f, .22, .16, 'triangle', i * .07)),
  no: () => { tone(240, 170, .18, .2, 'triangle'); tone(180, 130, .22, .2, 'triangle', .13); }, tick: () => tone(1100, 1000, .04, .1, 'square'),
  win: () => [523, 659, 784, 1047, 784, 1047, 1319].forEach((f, i) => tone(f, f, .3, .18, 'triangle', i * .11)), lose: () => [440, 392, 330].forEach((f, i) => tone(f, f * .98, .35, .16, 'triangle', i * .2)),
  reveal: () => { for (let i = 0; i < 14; i++) tone(500 * 1.09 ** i, 520 * 1.09 ** i, .16, .09, 'sine', i * .045); [784, 988, 1175, 1568].forEach((f, i) => tone(f, f, .7, .13, 'triangle', .7 + i * .03)); },
};
// A small music box; it speeds up in the last seconds of a rush.
const TUNE = [0, 4, 7, 4, 9, 7, 4, 2, 0, 4, 7, 11, 9, 7, 4, 7], BASS = [0, 0, -3, -3, -7, -7, -5, -5];
export function music(on, fast = false) {
  clearTimeout(musicOn); musicOn = null; if (!on) return;
  const beat = fast ? 150 : 215, go = () => { if (ctx && !muted && !document.hidden) { const n = step % 16, k = Math.floor(step / 16) % 4 == 3 ? 2 : 0; if (n % 2 == 0 || r() < .35) tone(523 * 2 ** ((TUNE[n] + k) / 12), 523 * 2 ** ((TUNE[n] + k) / 12), .28, .035, 'triangle'); if (n % 4 == 0) tone(131 * 2 ** (BASS[Math.floor(step / 4) % 8] / 12), 130, .4, .06); } step++; musicOn = setTimeout(go, beat); }; go();
}
