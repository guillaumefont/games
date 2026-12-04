// Headless check of the Scrapline web prototype: the page loads without errors, the track is sane,
// a full race runs (every rival and the autopiloted player finish), the player car is fast and
// stays on the road, and a few frames render. Usage: node tests/smoke.js [screenshot dir]
const { chromium } = require('playwright');
const path = require('node:path');
const fs = require('node:fs');

(async () => {
const here = __dirname;
const page_url = 'file://' + path.resolve(here, '../web/index.html');
const shots = process.argv[2];
const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
const page = await browser.newPage({ viewport: { width: 960, height: 540 } });
const errors = [];
page.on('pageerror', e => errors.push(String(e)));
page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
let failed = 0;
const check = (ok, what) => { console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`); if (!ok) failed++; };

await page.goto(page_url + '?test&mute&autopilot');
await page.waitForFunction(() => window.SCRAP);
await page.waitForTimeout(500);
if (shots) { fs.mkdirSync(shots, { recursive: true }); await page.screenshot({ path: path.join(shots, 'title.png') }); }

const track = await page.evaluate(() => ({ L: SCRAP.T.L, jumps: SCRAP.T.jumps.length, tunnel: SCRAP.T.tunnel }));
console.log('track', JSON.stringify(track));
check(track.L > 2000 && track.L < 4000, 'track length is between 2 and 4 km');
check(track.jumps === 2, 'track has two jumps');

// a full race on autopilot
const r = await page.evaluate(() => {
  SCRAP.start();
  let maxV = 0, offRoad = 0, airTime = 0, minHull = 100, nan = false;
  for (let t = 0; t < 260 && !SCRAP.cars.every(c => c.finished); t += 0.5) {
    SCRAP.simulate(0.5);
    const p = SCRAP.player; maxV = Math.max(maxV, p.v); if (Math.abs(p.d) > 9) offRoad++; if (p.air) airTime += 0.5; minHull = Math.min(minHull, p.hull);
    if (SCRAP.cars.some(c => !isFinite(c.s + c.d + c.v + c.y))) nan = true;
  }
  return { maxV, offRoad, airTime, minHull, nan, time: SCRAP.raceTime, cars: SCRAP.cars.map(c => ({ n: c.name, f: c.finished, t: c.finishTime, laps: c.laps })) };
});
console.log('player min hull', r.minHull.toFixed(0), 'air', r.airTime);
console.log(JSON.stringify(r.cars.map(c => [c.n, c.f, c.t.toFixed(1), c.laps.map(l => l.toFixed(1)).join(' ')])));
check(!r.nan, 'no NaN in the car states');
check(r.cars.every(c => c.f), 'every car finishes the 3 laps');
check(r.maxV * 3.6 > 230, `player tops 230 km/h (${(r.maxV * 3.6).toFixed(0)})`);
check(r.offRoad === 0, 'player never leaves the road');
check(r.airTime > 0, 'the jumps send the player airborne');
const pl = r.cars.find(c => c.n === 'YOU');
check(pl.laps.length === 3 && Math.min(...pl.laps) > 25 && Math.max(...pl.laps) < 80, 'player lap times are sane');

// render a few frames at different places on the track
await page.evaluate(() => { SCRAP.start(); SCRAP.simulate(4.5); });
await page.waitForTimeout(400);
if (shots) await page.screenshot({ path: path.join(shots, 'start.png') });
for (const [name, secs] of [['canyon', 6], ['tunnel', 0], ['pack', 14]]) {
  await page.evaluate(([name, secs]) => {
    if (name === 'tunnel') { const [a] = SCRAP.T.tunnel; while (Math.abs(SCRAP.player.s - (a + 60)) > 20) SCRAP.simulate(0.05); }
    else SCRAP.simulate(secs);
  }, [name, secs]);
  await page.waitForTimeout(300);
  if (shots) await page.screenshot({ path: path.join(shots, name + '.png') });
}
check(errors.length === 0, 'no page errors' + (errors.length ? ': ' + errors.join(' | ') : ''));
await browser.close();
if (failed) { console.log(`${failed} check(s) failed`); process.exit(1); }
console.log('all checks passed');
})().catch(e => { console.error(e); process.exit(1); });
