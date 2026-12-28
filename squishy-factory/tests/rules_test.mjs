// node tests/rules_test.mjs
import assert from 'node:assert/strict';
import * as R from '../web/rules.js';

let seed = 1; const rng = () => (seed = seed * 16807 % 2147483647) / 2147483647;
const made = o => { const s = R.specOf(o); s.strass = Array(s.strass || 0).fill([0, 0, 1]); return s; };

// Every rush gives at least one option, and an option's rush exists.
R.RUSHES.forEach((_, i) => assert.ok(R.wonBy(i + 1).length, `rush ${i + 1} gives nothing`));
for (const o of R.OPTIONS) assert.ok(o.rush <= R.RUSHES.length && R.GROUPS.includes(o.group));

const mean = [];
R.RUSHES.forEach((rush, n) => {
  let sum = 0, count = 0, top = 0;
  const open = id => R.isOpen({ rush: n }, id), news = n ? R.wonBy(n).filter(o => !o.color).map(o => o.id) : [];
  for (let k = 0; k < 400; k++) {
    const orders = R.makeOrders(n, rng);
    assert.equal(orders.length, rush.orders);
    for (const o of orders) {
      const e = R.extras(o); sum += e; count++; top = Math.max(top, e);
      assert.ok(e <= Math.max(rush.max, 1), `rush ${n + 1}: ${e} options`);
      // Only what is open is ordered.
      const uses = [o.type, o.fill.base, o.fill.color, o.skin?.color, o.fill.glitter && 'glitter', o.fill.beads && 'beads', o.skin?.clear && 'skinclear', o.strass && 'strass', o.wax && 'wax'].filter(Boolean);
      for (const id of uses) assert.ok(open(id), `rush ${n + 1} orders ${id}`);
      // A see-through skin always says which slime goes in; a coloured one always has its colour.
      if (o.type !== 'pot') assert.ok(o.skin.clear ? o.fill.color : o.skin.color);
      const s = made(o);
      assert.deepEqual(R.faults(s, o), []); assert.ok(R.care(s) >= R.PERFECT); assert.ok(R.words(o).length);
      if (o.type !== 'pot') assert.ok(R.fillFits(s.fill, o));
      // Any wrong option is refused, with a reason.
      const wrong = [{ ...s, type: s.type === 'pot' ? 'dum' : 'pot' }, { ...s, fill: { ...s.fill, glitter: !s.fill.glitter } }, { ...s, fill: { ...s.fill, beads: !s.fill.beads } }, { ...s, fill: { ...s.fill, base: s.fill.base === 'butter' ? 'clear' : 'butter' } }];
      if (o.type !== 'pot') wrong.push({ ...s, wax: !s.wax }, { ...s, strass: s.strass.length ? [] : [[0, 0, 1]] }, { ...s, skin: { color: 'rose', clear: !s.skin.clear } });
      for (const w of wrong) assert.ok(R.faults(w, o).length);
    }
    if (news.length) { const s = JSON.stringify(orders[0]); const o = orders[0], id = news[0];
      assert.ok({ clear: o.fill.base === 'clear', butter: o.fill.base === 'butter', glitter: o.fill.glitter, beads: o.fill.beads, dum: o.type === 'dum', mini: o.type === 'mini', skinclear: o.skin?.clear, strass: o.strass, wax: o.wax }[id], `rush ${n + 1} must open with ${id}: ${s}`); }
  }
  mean.push(sum / count); console.log(`rush ${n + 1}: ${(sum / count).toFixed(1)} options per order, up to ${top}`);
});
// Orders get richer inside each chapter, and chapter 2 ends far richer than it starts.
for (const [a, b] of [[0, 4], [5, 9]]) assert.ok(mean[b] > mean[a] + 1);
assert.ok(mean[9] > mean[4]);

assert.equal(R.fillScore(R.FILL.target), 1);
assert.ok(R.fillScore(0) < .1 && R.fillScore(1.2) === 0);
assert.equal(R.rushStars([1, 1], 50, 100), 3);
assert.equal(R.rushStars([.5, .5], 1, 100), 1);
R.RUSHES.forEach((r, i) => assert.ok(r.time / r.orders >= (i < 5 ? 40 : 60), `rush ${i + 1} is too short`));
console.log('rules ok');
