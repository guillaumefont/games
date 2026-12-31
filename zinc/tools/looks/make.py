"""Draws the boards' looks (scripts/looks.gd): python3 tools/looks/make.py [board ...], then `godot --headless --path . --import`.

For each board it writes into boards/looks/:
  <id>_floor.png  the playfield's art, over the whole 52 x 107 cm board
  <id>_tops.png   the tops of the wood blocks, slings and bottom corners, on the same map
  <id>_env.hdr    a small studio sky: what the ball, rods and varnish mirror
Art is SVG in centimetres, x right and y DOWN from the board's head (y = 107 - table y), rendered by
Playwright's Chromium at 24 px/cm.

Keep them quiet (Guillaume, 2026-12-31, on richer drawings: "too heavy"): a nearly empty floor, one motif in the open
middle (x 8..40, y 44..72), two or three colours, plain blocks and corners. No painted line that could pass for a wall
or a rail. The multiplier lamps sit at y 75.6 and BONUS at 78.6.
"""
import json, math, os, random, subprocess, sys, tempfile
import numpy as np

ZINC = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ZINC, "boards", "looks")
W, H, S = 52, 107, 24
SLING = [(7.63, H - 30.47), (7.95, H - 26.24), (12.92, H - 22.61)]
CORNER = [(0, H - 22.3), (1.4, H - 20.93), (3.1, H - 19.4), (17.2, H - 6.66), (17.2, H - 5.5), (17.2, 109), (-.5, 109)]
mirror = lambda pts: [(48 - x, y) for x, y in pts]


# ---------------------------------------------------------------- drawing

def poly(pts, close=True): return "M" + "L".join(f"{x:.3f},{y:.3f}" for x, y in pts) + ("Z" if close else "")
def disc(x, y, rx, ry=None):
    ry = ry or rx
    return f"M{x - rx},{y}a{rx},{ry} 0 1 0 {2 * rx},0a{rx},{ry} 0 1 0 {-2 * rx},0Z"
def rect(x, y, w, h): return f"M{x},{y}h{w}v{h}h{-w}Z"


def blob(cx, cy, rx, ry, seed, am=.09, n=90):
    """a soft irregular round shape"""
    r = random.Random(seed)
    ph = [(k, r.uniform(0, 6.28), r.uniform(.4, 1) / k ** .6) for k in (2, 3, 4, 5, 7)]
    q = lambda t: 1 + am * sum(w * math.sin(k * t + p) for k, p, w in ph)
    return poly([(cx + rx * q(t) * math.cos(t), cy + ry * q(t) * math.sin(t)) for t in (math.tau * i / n for i in range(n))])


def hill(y, seed, amp):
    r = random.Random(seed)
    ph = [(r.uniform(.07, .24), r.uniform(0, 6), r.uniform(.4, 1)) for _ in range(3)]
    return poly([(-2, H + 3)] + [(x / 2, y + amp * sum(w * math.sin(f * x / 2 + p) for f, p, w in ph)) for x in range(-4, 109)] + [(W + 2, H + 3)])


def ribbon(pts, w0, w1, n=130):
    """a tapered swash along a Catmull-Rom curve"""
    p = [pts[0]] + list(pts) + [pts[-1]]
    m, c = len(p) - 3, []
    for i in range(1, len(p) - 2):
        a, b, d, e = p[i - 1:i + 3]
        for k in range(n // m):
            t = k / (n // m)
            c.append(tuple(.5 * (2 * b[j] + (d[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * d[j] - e[j]) * t * t + (3 * b[j] - a[j] - 3 * d[j] + e[j]) * t ** 3) for j in (0, 1)))
    left, right = [], []
    for i, (x, y) in enumerate(c):
        q, o = c[min(i + 1, len(c) - 1)], c[max(i - 1, 0)]
        dx, dy = q[0] - o[0], q[1] - o[1]
        l, w = math.hypot(dx, dy) or 1, w0 + (w1 - w0) * (i / len(c)) ** .85
        left.append((x - dy / l * w / 2, y + dx / l * w / 2))
        right.append((x + dy / l * w / 2, y - dx / l * w / 2))
    return poly(left + right[::-1])


class Art:
    def __init__(self): self.body, self.defs = [], []
    def shape(self, d, fill, stroke=None, sw=0, op=1, tf="", more=""):
        s = f' stroke="{stroke}" stroke-width="{sw}" stroke-linejoin="round" stroke-linecap="round"' if stroke else ""
        self.body.append(f'<path d="{d}" fill="{fill}" opacity="{op}"{s} transform="{tf}" {more}/>')
    def sky(self, stops):
        """a gradient from the board's head to its foot"""
        st = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
        self.defs.append(f'<linearGradient id="sky" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0" y2="{H}">{st}</linearGradient>')
        self.shape(rect(0, 0, W, H), "url(#sky)")
    def paper(self, d, c, k):
        """a cut piece of paper (or a stone): a soft shadow under it"""
        i = f"s{len(self.defs)}"
        self.defs.append(f'<filter id="{i}" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="{k * .5}" dy="{k * .9}" stdDeviation="{k * .75}" flood-color="#3a1840" flood-opacity=".5"/></filter>')
        self.shape(d, c, more=f'filter="url(#{i})"')
    def svg(self):
        return f'<svg xmlns="http://www.w3.org/2000/svg" width="{W * S}" height="{H * S}" viewBox="0 0 {W} {H}"><defs>{"".join(self.defs)}</defs>{"".join(self.body)}</svg>'


def marks(a, spec, shot, ring, inner, ink, lane):
    """the few marks every quiet board keeps: chevrons before the ramps, the top lanes, BONUS, the shooter lane"""
    for r in spec.get("ramps", []):
        if r.get("fed") or r["mouth"][0] > 48:
            continue
        (mx, my), (dx, dy), w = r["mouth"], r["dir"], r["half"] * .45
        w = min(w, 1.3)
        for t in (-3.5, -2.0):
            a.shape(poly([(0, -.72), (w, .4), (w, 1.08), (0, -.04), (-w, 1.08), (-w, .4)]), shot,
                    tf=f"translate({mx + dx * t:.2f},{H - my - dy * t:.2f}) rotate({math.degrees(math.atan2(dx, dy)):.1f})")
    if "lanes" in spec:
        g = spec["lanes"]["guides"]
        for x0, x1 in zip(g, g[1:]):
            x, y = (x0 + x1) / 2, H - spec["lanes"]["y0"] - 1.4
            a.shape(disc(x, y, min(2.0, (x1 - x0) / 2 - .35)), ring)
            a.shape(disc(x, y, min(1.75, (x1 - x0) / 2 - .6)), inner)
    a.body.append(f'<text x="24" y="78.6" font-family="Inter" font-weight="800" font-size=".95" letter-spacing=".4" text-anchor="middle" fill="{ink}">BONUS</text>')
    a.shape(rect(48, 0, 4, H), lane)


def tops(block, sling, corner, corner_edge):
    a = Art()
    a.shape(rect(0, 0, W, H), block)
    for p in (SLING, mirror(SLING)): a.shape(poly(p), sling, sling, 2.6)
    for p in (CORNER, mirror(CORNER)): a.shape(poly(p), corner, corner_edge, .5)
    return a


# ---------------------------------------------------------------- the boards

def ensemble(spec):
    """a zen garden: raked sand round two stones"""
    a, sand, rake = Art(), "#e6d9c1", "#cfbfa2"
    a.shape(rect(0, 0, W, H), sand)
    for i in range(60): a.shape(f"M-1,{i * 1.8 + .6}H{W + 1}", "none", rake, .16, .5)
    a.shape(blob(24, 61, 15.4, 13.6, 4, .03), sand)
    for k in range(7): a.shape(blob(24, 61, 15.4 - k * 1.45, 13.6 - k * 1.45, 4, .03), "none", rake, .2, .85)
    a.paper(blob(22, 62.6, 4.2, 3.5, 9, .07), "#4b5250", .6)
    a.shape(blob(21.5, 61.9, 2.9, 2.1, 9, .07), "#5f6865", op=.8)
    a.paper(blob(27.4, 66, 1.5, 1.2, 5, .07), "#6d7672", .4)
    a.shape(rect(15, 73.6, 18, 6.8), sand)
    marks(a, spec, "#8a9a6a", "#8a9a6a", "#f1e8d6", "#6b6a55", "#ddcfb5")
    return a, tops("#5d6663", "#7f9160", "#8a9a6a", "#75865a"), ((.92, .90, .85), (1.4, 1.35, 1.25), (.32, .30, .27), (.6, .52, .42))


def carrefour(spec):
    """the deep: an octopus that is only a shadow in the water, with two eyes"""
    a, dark, eye = Art(), "#0f3f60", "#ffd27a"
    a.sky([(0, "#2b8f9c"), (.35, "#17637f"), (.7, "#0e4065"), (1, "#0a2a4b")])
    for s in (1, -1):
        for pts, w in (([(19, 68), (10, 66), (4.6, 71), (6.4, 77.6), (9.6, 75.6)], 3.0), ([(18, 64), (12, 62), (9.6, 57), (12.6, 54.6)], 2.7),
                       ([(20, 70), (13.6, 77), (15.4, 86), (20.6, 87)], 3.1)):
            a.shape(ribbon(pts if s == 1 else mirror(pts), w, .4), dark)
    a.shape(ribbon([(23, 70), (21.4, 80), (22, 90), (26, 94)], 3.0, .4), dark)
    a.shape("M16.2,69.5C14.4,65 17.6,63.4 16.8,59.6C14.6,46.6 33.4,46.6 31.2,59.6C30.4,63.4 33.6,65 31.8,69.5C29,74 19,74 16.2,69.5Z", dark)
    for x in (20, 28):
        a.shape(disc(x, 63.4, 1.5, 1.3), eye)
        a.shape(f"M{x - 1.05},63.5q1.05,-.7 2.1,0q-1.05,.7 -2.1,0Z", "#0a2a4b")
    marks(a, spec, "#ff8a73", "#8fdcd6", "#125574", "#bfeee8", "#0c3655")
    return a, tops("#1b7389", "#ff7d68", "#0d3a5b", "#2b8f9c"), ((.55, .80, .85), (1.6, 1.75, 1.6), (.10, .18, .24), (.3, .45, .5))


def eventail(spec):
    """folded paper: white sheets laid one on the other, and one small red crane"""
    a = Art()
    a.shape(rect(0, 0, W, H), "#efe8dc")
    for i, (rx, ry, c) in enumerate(((30, 54, "#f2ece1"), (24.5, 42, "#f5f0e7"), (19, 30, "#f9f5ee"))): a.shape(blob(24, 56, rx, ry, i + 3, .05), c)
    red = ("#ec5a48", "#d8473a", "#b9352f", "#8c2430")
    a.paper(poly([(-3.8, 1.2), (-5.6, -14.5), (.6, .8), (3.9, 1.6), (12.5, -12.5), (6.4, 1.2), (12.6, -3.4), (4.6, 3.2), (0, 4.8), (-5.6, 2.4), (-10.6, -6.6)]), red[1], .5)
    a.body[-1] = a.body[-1].replace('transform=""', 'transform="translate(24.6,63) scale(.62)"')
    for pts, c in (([(2, -.5), (12.5, -12.5), (6.4, 1.2)], 2), ([(2, -.5), (12.5, -12.5), (-1.5, -3)], 1),            # far wing
                   ([(3.4, .8), (12.6, -3.4), (4.6, 3.2)], 1), ([(3.4, .8), (12.6, -3.4), (5, 0)], 0),                 # tail
                   ([(-3.6, .6), (-10.6, -6.6), (-5.6, 2.4)], 1), ([(-3.6, .6), (-10.6, -6.6), (-2.6, -.4)], 0),
                   ([(-10.6, -6.6), (-13.8, -4.6), (-9.4, -5.2)], 3),                                                  # neck, head
                   ([(-5.6, 2.4), (-1, -3), (0, 4.8)], 0), ([(-1, -3), (4.8, 2.9), (0, 4.8)], 1),                      # body
                   ([(-3.8, 1.2), (-5.6, -14.5), (.6, .8)], 0), ([(.6, .8), (-5.6, -14.5), (3.9, 1.6)], 2)):           # near wing
        a.shape(poly(pts), red[c], tf="translate(24.6,63) scale(.62)")
    marks(a, spec, "#e0a79a", "#e0a79a", "#f6f1e8", "#b06a60", "#f2ece1")
    return a, tops("#fbf8f2", "#ec5a48", "#fbf8f2", "#e9e0d3"), ((.95, .93, .90), (1.4, 1.35, 1.3), (.35, .33, .33), (.6, .55, .5))


def kiosque(spec):
    """dawn: a violet to peach sky and a pale sun"""
    a, ink = Art(), "#6a5f95"
    a.sky([(0, "#8f95c9"), (.3, "#c9a9cf"), (.55, "#f3bdb6"), (.75, "#fbd9bd"), (1, "#fdeed6")])
    a.shape(disc(24, 60, 9.6), "#fff0dc", op=.9)
    for x, y, s in ((15.6, 52.4, 1.5), (18.8, 49.8, 1.0)):
        a.shape(f"M{x - s},{y - .35 * s}q{.6 * s},{-.5 * s} {s},{.4 * s}q{.4 * s},{-.9 * s} {s},{-.4 * s}", "none", ink, .22)
    marks(a, spec, "#ffffff", "#ffffff", "#a59bcb", "#8a6a90", "#b7a3cc")
    return a, tops("#7f7fb8", "#ff9a86", "#f6c9b8", "#ffffff"), ((.88, .85, .95), (1.5, 1.45, 1.4), (.35, .32, .45), (.75, .6, .6))


def relais(spec):
    """misty hills, and one small inn with its light on (a relais is a stop on the road)"""
    a = Art()
    a.sky([(0, "#dfe7de"), (.45, "#eef1e8"), (1, "#eef1e8")])
    for y, seed, amp, c in ((52, 3, 2.2, "#dbe5da"), (62, 8, 2.0, "#c5d5c7"), (71, 5, 1.5, "#adc3b3"), (84, 12, 1.6, "#8fac9c"), (94, 4, 1.4, "#759686")):
        a.shape(hill(y, seed, amp), c)
        if y == 62:      # the inn sits between two hills
            G = "translate(24.5,69.4)"
            a.shape(rect(-2.6, -4.2, 5.2, 7), "#f8f6ec", tf=G)
            a.shape(poly([(-3.4, -4.0), (0, -7.2), (3.4, -4.0)]), "#4d7568", tf=G)
            a.shape(rect(-.75, -2.9, 1.5, 1.7), "#f2b045", tf=G)
    marks(a, spec, "#e39a3b", "#5f8575", "#eef1e8", "#35564b", "#d3dfd3")
    return a, tops("#6f9283", "#e9a94e", "#4d7568", "#8fac9c"), ((.86, .92, .88), (1.45, 1.5, 1.4), (.28, .34, .31), (.5, .58, .5))


# ---------------------------------------------------------------- files

def studio(path, top, box, horizon, floor, w=256, h=128):
    """a sky of the look's colours with three soft boxes, as a flat RGBE file"""
    el, az = 90 - 180 * (np.arange(h) + .5) / h, np.arange(w) / w * 360
    E, U = el[:, None, None], az[None, :, None]
    top, box, horizon, floor = map(np.array, (top, box, horizon, floor))
    def ramp(x, a, b):
        t = np.clip((x - a) / (b - a), 0, 1)
        return t * t * (3 - 2 * t)
    a = horizon + (top - horizon) * ramp(E, 8, 55) + (floor - horizon) * ramp(-E, 5, 50)
    a = np.broadcast_to(a, (h, w, 3)).astype(np.float32)
    for e0, u0, re, ru in ((58, 40, 15, 34), (46, 200, 10, 26), (40, 300, 10, 18)):
        a = a + (box - a) * np.clip(1.6 - np.maximum(abs(E - e0) / re, abs((U - u0 + 180) % 360 - 180) / ru) * 1.3, 0, 1)
    e = np.ceil(np.log2(np.maximum(a.max(2), 1e-6)))
    o = np.zeros((h, w, 4), np.uint8)
    o[..., :3] = np.clip(a * (256 / 2 ** e)[..., None], 0, 255)
    o[..., 3] = e + 128
    open(path, "wb").write(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % (h, w) + o.tobytes())


RENDER = """
const {chromium} = require('playwright'), fs = require('fs');
(async () => {
  const [font, w, h, ...jobs] = process.argv.slice(2), b = await chromium.launch();
  const face = `@font-face{font-family:Inter;font-weight:100 900;src:url(data:font/ttf;base64,${fs.readFileSync(font).toString('base64')})}`;
  for (const j of jobs) {
    const p = await b.newPage({viewport: {width: +w, height: +h}});
    await p.setContent(`<style>${face}body{margin:0}svg{display:block}</style>` + fs.readFileSync(j + '.svg'));
    await p.evaluate(() => document.fonts.ready);
    await p.screenshot({path: j});
    await p.close();
  }
  await b.close();
})();
"""

BOARDS = {f.__name__: f for f in (ensemble, carrefour, eventail, kiosque, relais)}


def main(ids):
    os.makedirs(OUT, exist_ok=True)
    jobs = []
    for i in ids:
        spec = json.load(open(os.path.join(ZINC, "boards", i + ".json")))
        floor, top, sky = BOARDS[i](spec)
        for n, a in (("floor", floor), ("tops", top)):
            jobs.append(os.path.join(OUT, f"{i}_{n}.png"))
            open(jobs[-1] + ".svg", "w").write(a.svg())
        studio(os.path.join(OUT, i + "_env.hdr"), *sky)
    with tempfile.NamedTemporaryFile("w", suffix=".js") as js:
        js.write(RENDER)
        js.flush()
        subprocess.run(["node", js.name, os.path.join(ZINC, "fonts", "Inter-Variable.ttf"), str(W * S), str(H * S)] + jobs, check=True)
    for j in jobs: os.remove(j + ".svg")


def imports():
    """mipmaps on, or the art shimmers when the camera is far (Godot writes these files on the first --import)"""
    for n in os.listdir(OUT):
        if n.endswith(".png.import"):
            p = os.path.join(OUT, n)
            s = open(p).read()
            t = s.replace("mipmaps/generate=false", "mipmaps/generate=true").replace("detect_3d/compress_to=1", "detect_3d/compress_to=0")
            if t != s: open(p, "w").write(t)


if __name__ == "__main__":
    main(sys.argv[1:] or list(BOARDS))
