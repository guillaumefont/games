// Every rule and number of the game, without any drawing: tests/rules_test.mjs runs this in Node.

export const COLORS = {
  rose: { name: 'Rose', hex: '#ff7fb6' }, jaune: { name: 'Jaune', hex: '#ffd23e' }, bleu: { name: 'Bleu', hex: '#4fa8ff' },
  menthe: { name: 'Menthe', hex: '#4fdcae' }, lilas: { name: 'Lilas', hex: '#b48cff' },
  rouge: { name: 'Rouge', hex: '#f2414f' }, orange: { name: 'Orange', hex: '#ff9340' },
};

export const BASES = {
  glossy: { name: 'Brillant' }, clear: { name: 'Transparent' }, butter: { name: 'Butter' },
};

// A squishy (spec) is a combination of options:
//   { type: 'pot' | 'dum' | 'mini', fill: { base, color, glitter, beads },
//     skin: { color, clear }, strass: [directions], wax }          (skin, strass, wax: dumplings only)
// An order has the same shape with strass true or false, and fill.color null when the client leaves it to you.
export const STRASS_MIN = 5;

// Every option of this version, in the order the inventory shows them. rush: the rush that gives it (0: from the start).
export const OPTIONS = [
  { id: 'pot', group: 'Formes', name: 'Pot', rush: 0 },
  { id: 'dum', group: 'Formes', name: 'Dumpling', rush: 5, tip: 'Le slime devient une garniture : étale la peau, garnis, plisse.' },
  { id: 'mini', group: 'Formes', name: 'Mini dumpling', rush: 6, tip: 'Un petit dumpling tout rond, avec moins de plis.' },
  { id: 'glossy', group: 'Textures', name: 'Brillant', rush: 0 },
  { id: 'clear', group: 'Textures', name: 'Transparent', rush: 1, tip: 'Une nouvelle base : on voit au travers.' },
  { id: 'butter', group: 'Textures', name: 'Butter', rush: 4, tip: 'Une base à l\'argile souple, douce et mate.' },
  { id: 'glitter', group: 'Ajouts', name: 'Paillettes', rush: 2, tip: 'À saupoudrer dans n\'importe quel slime.' },
  { id: 'beads', group: 'Ajouts', name: 'Billes crunchy', rush: 3, tip: 'Elles craquent sous les doigts.' },
  { id: 'skinclear', group: 'Peau et déco', name: 'Peau translucide', rush: 7, tip: 'Elle laisse voir la garniture.' },
  { id: 'strass', group: 'Peau et déco', name: 'Strass', rush: 8, tip: 'À poser un par un, au moins cinq.' },
  { id: 'wax', group: 'Peau et déco', name: 'Croûte de cire', rush: 9, tip: 'Elle craque la première fois qu\'on presse.' },
  ...Object.entries(COLORS).map(([id, c], i) => ({ id, group: 'Couleurs', name: c.name, color: c.hex, rush: i < 3 ? 0 : i < 5 ? 5 : 10 })),
];
export const GROUPS = ['Formes', 'Textures', 'Ajouts', 'Couleurs', 'Peau et déco'];
export const option = id => OPTIONS.find(o => o.id === id);

// max: how many options an order can combine beside its colour. rich: how often it uses each open one.
// Finishing rush n gives the options marked rush: n.
export const RUSHES = [
  { orders: 3, time: 150, max: 0, rich: 0 }, { orders: 3, time: 135, max: 1, rich: .3 }, { orders: 4, time: 180, max: 2, rich: .4 },
  { orders: 4, time: 170, max: 2, rich: .45 }, { orders: 6, time: 240, max: 3, rich: .55 },
  { orders: 3, time: 210, max: 2, rich: .3 }, { orders: 4, time: 270, max: 3, rich: .35 }, { orders: 4, time: 270, max: 4, rich: .45 },
  { orders: 5, time: 330, max: 5, rich: .5 }, { orders: 6, time: 380, max: 6, rich: .6 },
];
export const CHAPTERS = [{ name: 'Slime', from: 0 }, { name: 'Dumplings', from: 5 }];
export const LATER = ['Boules', 'Mousse lente', 'Mochis et tabas', 'Chefs-d\'œuvre'];

export const newSave = () => ({ v: 1, rush: 0, stars: [], isNew: [], shelf: [], mute: false });
export const isOpen = (save, id) => option(id).rush <= save.rush;
export const wonBy = n => OPTIONS.filter(o => o.rush === n);   // n counted from 1

// How many options a squishy combines, its colours left out.
export function extras(o) {
  return (o.fill.base !== 'glossy') + !!o.fill.glitter + !!o.fill.beads + (o.type !== 'pot') + !!o.skin?.clear + !!(o.strass?.length ?? o.strass) + !!o.wax;
}
const pick = (a, rng) => a[Math.floor(rng() * a.length)];

export function makeOrder(n, rng = Math.random, must = null) {
  const save = { rush: n }, R = RUSHES[n], has = id => isOpen(save, id), cols = Object.keys(COLORS).filter(has);
  const o = { type: 'pot', fill: { base: 'glossy', color: pick(cols, rng), glitter: false, beads: false } };
  const set = {
    clear: () => o.fill.base = 'clear', butter: () => o.fill.base = 'butter', glitter: () => o.fill.glitter = true, beads: () => o.fill.beads = true,
    dum: () => dumpling('dum'), mini: () => dumpling('mini'),
    skinclear: () => { dumpling(o.type); o.skin.clear = true; }, strass: () => { dumpling(o.type); o.strass = true; }, wax: () => { dumpling(o.type); o.wax = true; },
  };
  const dumpling = t => { o.type = t === 'pot' ? 'dum' : t; o.skin ??= { color: null, clear: false }; o.strass ??= false; o.wax ??= false; };
  if (must) set[must]?.();
  // From the dumpling on, most orders are dumplings.
  if (has('dum') && o.type === 'pot' && rng() < .7 && extras(o) < R.max) set[has('mini') && rng() < .35 ? 'mini' : 'dum']();
  const ids = ['clear', 'butter', 'glitter', 'beads', ...(o.type === 'pot' ? [] : ['skinclear', 'strass', 'wax'])].filter(has);
  for (let i = ids.length - 1; i > 0; i--) { const j = Math.floor(rng() * (i + 1)); [ids[i], ids[j]] = [ids[j], ids[i]]; }
  for (const id of ids) if (id !== must && !(id in BASES && o.fill.base !== 'glossy') && extras(o) < R.max && rng() < R.rich) set[id]();
  if (o.type !== 'pot') {
    if (!o.skin.clear) {
      o.skin.color = pick(cols, rng);
      if (n < 7) o.fill.color = null;     // hidden under the skin: the client only starts to care in the later rushes
    }
  }
  return o;
}
export function makeOrders(n, rng = Math.random) {
  const news = n ? wonBy(n).filter(o => !o.color).map(o => o.id) : [], count = RUSHES[n].orders, out = [];
  for (let i = 0; i < count; i++) {
    let o, k = 0;
    // The rush starts with what was just won, and it comes back in about half of the orders.
    do o = makeOrder(n, rng, news.length && (i === 0 || i % 2 === 0) ? pick(news, rng) : null);
    while (++k < 12 && out.length && JSON.stringify(o) === JSON.stringify(out.at(-1)));
    out.push(o);
  }
  return out;
}

// The order once made, for pictures.
export function specOf(o) {
  const fill = { ...o.fill, color: o.fill.color ?? 'rose' };
  return o.type === 'pot' ? { type: 'pot', fill } : { type: o.type, fill, skin: { ...o.skin }, strass: o.strass ? 7 : 0, wax: o.wax };
}
// The options of an order in words, for the order card.
export function words(o) {
  const w = [], low = id => COLORS[id].name.toLowerCase();
  if (o.type !== 'pot') w.push(o.skin.clear ? 'peau translucide' : `peau ${low(o.skin.color)}`);
  w.push(`slime ${BASES[o.fill.base].name.toLowerCase()}${o.fill.color ? ' ' + low(o.fill.color) : ''}`);
  if (o.fill.glitter) w.push('paillettes'); if (o.fill.beads) w.push('billes'); if (o.strass) w.push('strass'); if (o.wax) w.push('croûte de cire');
  return w;
}
export const TYPES = { pot: 'Slime en pot', dum: 'Dumpling', mini: 'Mini dumpling' };

// What is wrong with this squishy for this order: one short sentence each, an empty list when it is right.
export function faults(spec, order) {
  const f = spec.fill, g = order.fill, out = [];
  if (spec.type !== order.type) return [`Il faut : ${TYPES[order.type].toLowerCase()}.`];
  if (f.base !== g.base) out.push(`Il faut du slime ${BASES[g.base].name.toLowerCase()}.`);
  if (g.color && f.color !== g.color) out.push(`Il faut du slime ${COLORS[g.color].name.toLowerCase()}.`);
  if (!!f.glitter !== !!g.glitter) out.push(g.glitter ? 'Il manque les paillettes.' : 'Il y a des paillettes en trop.');
  if (!!f.beads !== !!g.beads) out.push(g.beads ? 'Il manque les billes.' : 'Il y a des billes en trop.');
  if (order.type === 'pot') return out;
  if (!!spec.skin.clear !== !!order.skin.clear) out.push(order.skin.clear ? 'Il faut une peau translucide.' : 'Il faut une peau colorée.');
  else if (!order.skin.clear && spec.skin.color !== order.skin.color) out.push(`Il faut une peau ${COLORS[order.skin.color].name.toLowerCase()}.`);
  const n = spec.strass?.length ?? 0;
  if (order.strass && n < STRASS_MIN) out.push(`Il faut au moins ${STRASS_MIN} strass.`);
  if (!order.strass && n) out.push('Il y a des strass en trop.');
  if (!!spec.wax !== !!order.wax) out.push(order.wax ? 'Il manque la croûte de cire.' : 'Il y a de la cire en trop.');
  return out;
}
export const matches = (spec, order) => !faults(spec, order).length;
// Is this slime the right filling for this order?
export const fillFits = (f, order) => order.type !== 'pot' && matches({ type: order.type, fill: f, skin: order.skin, strass: Array(order.strass ? STRASS_MIN : 0), wax: order.wax }, order);

// Care, 0 to 1. mix: how well kneaded. fill: amount put in, the ring is FILL. pleats: share done cleanly.
export const FILL = { target: .7, good: .09 };
export const fillScore = x => Math.max(0, 1 - Math.max(0, Math.abs(x - FILL.target) - FILL.good) / .3);
export function care(spec) {
  const q = spec.q || {}, mix = Math.min(1, (q.mix ?? 1));
  if (spec.type === 'pot') return .4 + .6 * mix;
  return .2 + .25 * mix + .55 * fillScore(q.fill ?? FILL.target);
}
export const PERFECT = .97;
// One star for finishing, one for care, one for speed.
export const rushStars = (cares, left, total) =>
  1 + (cares.reduce((a, b) => a + b, 0) / cares.length >= .9 ? 1 : 0) + (left / total >= .25 ? 1 : 0);
