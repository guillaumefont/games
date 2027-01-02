// The feel of a squishy through the phone's motor. The web can only switch the motor on and off (no strength), so
// softness is made with short pulses: longer and closer together feels firmer, shorter and further apart feels softer.
// Android only: iOS browsers have no vibration. The browser also refuses it until a first touch has ended.
// Patterns stay under 10 entries, the limit in the specification, and a new pattern replaces the one that is playing.
let busy = 0;
function play(p, t = performance.now()) { busy = t + p.reduce((a, b) => a + b, 0); try { return !!navigator.vibrate?.(p); } catch { return false; } }
// The finger sinks in: resistance builds up.
export const sink = () => play([6, 28, 9, 25, 13, 21, 18, 16, 24]);
// The finger slides or pushes around in it: one small grain at a time, unless a pattern is still playing.
export const grain = depth => { const t = performance.now(); return t > busy + 24 && play([Math.round(6 + 10 * Math.min(1, depth))], t); };
// It rises back slowly: pulses that fade away, fewer of them after a light touch.
export const rise = depth => play(depth > .3 ? [16, 34, 12, 46, 9, 62, 7, 84, 5] : [10, 40, 6]);
