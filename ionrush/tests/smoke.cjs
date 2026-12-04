// Headless check of the Ionrush web prototype: the page loads without errors, the track and
// crafts render, and the player's craft on autopilot finishes the race (so the track is drivable).
// Usage: node tests/smoke.cjs [out-dir-for-screenshots]
const path = require('path');
const { chromium } = require('playwright');
(async () => {
  const out = process.argv[2];
  const url = 'file://' + path.resolve(__dirname, '../web/index.html');
  const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  const errors = [];
  page.on('pageerror', e => errors.push(String(e)));
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  await page.goto(url + '?test');
  await page.waitForFunction(() => window.ionrush, null, { timeout: 20000 });
  if (out) await page.screenshot({ path: path.join(out, 'title.png') });
  await page.evaluate(() => window.ionrush.start({ auto: true }));
  await page.waitForTimeout(6000);
  if (out) await page.screenshot({ path: path.join(out, 'cockpit.png') });
  const sum = await page.evaluate(() => window.ionrush.simulate(400));
  console.log(JSON.stringify(sum));
  const fail = [];
  if (errors.length) fail.push('page errors: ' + errors.join(' | '));
  if (sum.laps < 3 || !sum.finishT) fail.push('autopilot did not finish 3 laps');
  if (sum.topKmh < 480) fail.push('top speed too low: ' + sum.topKmh);
  if (sum.pads < 3) fail.push('speed pads never hit');
  if (sum.aiFinished < 5) fail.push('rivals did not finish: ' + sum.aiFinished);
  await browser.close();
  if (fail.length) { console.error('FAIL\n' + fail.join('\n')); process.exit(1); }
  console.log('OK');
})().catch(e => { console.error(e); process.exit(1); });
