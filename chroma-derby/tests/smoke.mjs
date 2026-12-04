// Browser smoke test: serves web/, opens the game in headless Chromium with the autopilot, checks
// that it runs without errors and draws something, and saves screenshots.
//   node tests/smoke.mjs [out dir]     (needs the playwright package and its Chromium)
import { createServer } from 'node:http';
import { readFile, mkdir } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { extname, join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const { chromium } = createRequire(import.meta.url)('playwright');
const root = join(dirname(fileURLToPath(import.meta.url)), '..', 'web');
const outDir = process.argv[2] || 'smoke-out';
const types = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png' };

const server = createServer(async (req, res) => {
  try {
    const path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    const file = join(root, path.endsWith('/') ? path + 'index.html' : path);
    if (!file.startsWith(root)) throw new Error('outside');
    res.writeHead(200, { 'content-type': types[extname(file)] || 'application/octet-stream' });
    res.end(await readFile(file));
  } catch { res.writeHead(404); res.end(); }
}).listen(0);
const port = server.address().port;

let failed = 0;
const check = (ok, msg) => { console.log(`${ok ? 'ok  ' : 'FAIL'} ${msg}`); if (!ok) failed++; };

await mkdir(outDir, { recursive: true });
const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--no-sandbox'] });
const errors = [];
for (const url of [`/?autoplay`, `/`]) {
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  page.on('pageerror', (e) => errors.push(`${url}: ${e.message}`));
  page.on('console', (m) => { if (m.type() === 'error') errors.push(`${url}: ${m.text()}`); });
  await page.goto(`http://localhost:${port}${url}`);
  await page.waitForFunction(() => window.game?.race?.t > 2, null, { timeout: 60000 });
  const shot = join(outDir, url === '/' ? 'title.png' : 'race.png');
  await page.screenshot({ path: shot });
  const state = await page.evaluate(() => {
    const r = window.game.race, p = r.player;
    const c = document.getElementById('c');
    const g = document.createElement('canvas'); g.width = 64; g.height = 36;
    const x = g.getContext('2d'); x.drawImage(c, 0, 0, 64, 36);
    const px = x.getImageData(0, 0, 64, 36).data;
    const colours = new Set(); for (let i = 0; i < px.length; i += 4) colours.add((px[i] >> 4) * 256 + (px[i + 1] >> 4) * 16 + (px[i + 2] >> 4));
    return { s: p.s, vs: p.vs, colours: colours.size, title: !document.getElementById('title').hidden };
  });
  check(state.s > 50 && state.vs > 20, `${url}: the player's car is racing (s=${state.s.toFixed(0)}, speed ${state.vs.toFixed(0)})`);
  // only the autoplay page keeps its drawing buffer, so only there can the canvas be read back
  if (url !== '/') check(state.colours > 40, `${url}: the scene is drawn (${state.colours} colours in a thumbnail)`);
  if (url === '/') {
    check(state.title, '/: the title card is up while the attract race runs behind it');
    await page.keyboard.press('Space');
    await page.waitForTimeout(300);
    const started = await page.evaluate(() => document.getElementById('title').hidden && window.game.race.countdown > 0);
    check(started, '/: Space starts a race with a countdown');
  }
  console.log(`     screenshot: ${shot}`);
  await page.close();
}
check(errors.length === 0, `no errors in the page${errors.length ? ':\n  ' + errors.join('\n  ') : ''}`);
await browser.close();
server.close();
console.log(failed ? `\n${failed} check(s) failed` : '\nall checks passed');
process.exit(failed ? 1 : 0);
