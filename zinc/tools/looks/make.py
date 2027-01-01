"""Draws the boards' looks (scripts/looks.gd): python3 tools/looks/make.py [board ...], then `godot --headless --path . --import`.

For each board it writes into boards/looks/:
  <id>_floor.png  the playfield's art, over the whole 52 x 107 cm board (LE LAGON's second table is above it, y under 0)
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
UP = 0      # a second table above the arch (spec.surface) makes the map this much higher: its art has y from -UP to 0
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
        return f'<svg xmlns="http://www.w3.org/2000/svg" width="{W * S}" height="{(H + UP) * S}" viewBox="0 {-UP} {W} {H + UP}"><defs>{"".join(self.defs)}</defs>{"".join(self.body)}</svg>'


def marks(a, spec, shot, ring, inner, ink, lane):
    """the few marks every quiet board keeps: chevrons before the ramps, the top lanes, BONUS, the shooter lane"""
    for r in spec.get("ramps", []):
        if r.get("fed") or r["mouth"][0] > 48:
            continue
        w = min(r["half"] * .45, 1.3)
        ends = [(*r["mouth"], *r["dir"])]
        if r.get("far_mouth"):      # a ramp shot from both ends
            (x1, y1), (x0, y0) = r["path"][-1][:2], r["path"][-3][:2]
            n = math.hypot(x0 - x1, y0 - y1)
            ends.append((x1, y1, (x0 - x1) / n, (y0 - y1) / n))
        for mx, my, dx, dy in ends:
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
    a.shape(rect(0, -UP, W, H + UP), block)
    for p in (SLING, mirror(SLING)): a.shape(poly(p), sling, sling, 2.6)
    for p in (CORNER, mirror(CORNER)): a.shape(poly(p), corner, corner_edge, .5)
    return a


# ---------------------------------------------------------------- the boards

def ensemble(spec):
    """a zen garden: raked sand round two stones"""
    a, sand, line = Art(), "#e6d9c1", "#cfbfa2"
    a.shape(rect(0, 0, W, H), sand)
    rake(a, line)
    a.shape(blob(24, 61, 15.4, 13.6, 4, .03), sand)
    for k in range(7): a.shape(blob(24, 61, 15.4 - k * 1.45, 13.6 - k * 1.45, 4, .03), "none", line, .2, .85)
    a.paper(blob(22, 62.6, 4.2, 3.5, 9, .07), "#4b5250", .6)
    a.shape(blob(21.5, 61.9, 2.9, 2.1, 9, .07), "#5f6865", op=.8)
    a.paper(blob(27.4, 66, 1.5, 1.2, 5, .07), "#6d7672", .4)
    a.shape(rect(15, 73.6, 18, 6.8), sand)
    marks(a, spec, "#8a9a6a", "#8a9a6a", "#f1e8d6", "#6b6a55", "#ddcfb5")
    return a, tops("#5d6663", "#7f9160", "#8a9a6a", "#75865a"), ((.92, .90, .85), (1.4, 1.35, 1.25), (.32, .30, .27), (.6, .52, .42))


def rake(a, line, op=.5):
    for i in range(60): a.shape(f"M-1,{i * 1.8 + .6}H{W + 1}", "none", line, .16, op)


def carrefour(spec):
    """the western: mesas at sundown and one cactus"""
    a = Art()
    a.sky([(0, "#f0d3b0"), (1, "#ecc49c")])
    a.shape(disc(31.5, 55, 6.4), "#fbeace")
    a.shape("M-1,63V52.6H5.6L7,56.4H9.4L11,63Z M52,63V54.4H45L43.4,58.6H40L38.6,63Z", "#dfa67d")
    for y, seed, amp, c in ((63, 3, .8, "#dba27a"), (70.6, 8, 1.0, "#d0926a"), (86, 5, 1.3, "#c48259")): a.shape(hill(y, seed, amp), c)
    green = "#4f7a62"
    a.shape(disc(20.6, 71.4, 4.4, .7), "#b87a54")
    a.shape("M20,71.2V54.6", "none", green, 3.3)
    a.shape("M20,66H15.4Q14.4,66 14.4,65V60.6", "none", green, 2.2)
    a.shape("M20,63.6H24.8Q25.8,63.6 25.8,62.6V57.6", "none", green, 2.2)
    for x, y0, y1 in ((19.3, 54.6, 70.4), (20.7, 54.6, 70.4), (14.4, 60.6, 64.4), (25.8, 57.6, 62.2)):
        a.shape(f"M{x},{y0}V{y1}", "none", "#7da187", .16, .9)
    a.shape(disc(20, 52.7, .8), "#d9583c")
    marks(a, spec, "#4f7a62", "#4f7a62", "#f6e6cf", "#6b3f28", "#dcae86")
    return a, tops("#8f4f36", "#4f7a62", "#b06f4b", "#9c5f3e"), ((.95, .90, .84), (1.45, 1.35, 1.2), (.36, .29, .25), (.65, .48, .36))


def eventail(spec):
    """cards: a hand held like a fan (an eventail is a fan) on soft green felt"""
    a, felt, red, ink = Art(), "#6f9c86", "#d1493c", "#2d3b38"
    a.shape(rect(0, 0, W, H), felt)
    a.shape(blob(24, 58, 25, 40, 4, .04), "#77a48e")
    heart = "M0,1.5C-2.5,-.4 -1.9,-2 -.9,-1.9C-.4,-1.85 -.1,-1.5 0,-1.1C.1,-1.5 .4,-1.85 .9,-1.9C1.9,-2 2.5,-.4 0,1.5Z"
    spade = "M0,-1.8C2.4,.1 1.9,1.4 .95,1.35C.55,1.3 .3,1.1 .15,.8L.55,1.9H-.55L-.15,.8C-.3,1.1 -.55,1.3 -.95,1.35C-1.9,1.4 -2.4,.1 0,-1.8Z"
    diamond = "M0,-1.9L1.35,0 0,1.9 -1.35,0Z"
    club = "M-.55,1.9L-.15,.7C-.5,1.3 -1.8,1.3 -1.75,.2C-1.7,-.6 -1,-.8 -.6,-.6C-1.1,-1.2 -.7,-1.9 0,-1.9S1.1,-1.2 .6,-.6C1,-.8 1.7,-.6 1.75,.2C1.8,1.3 .5,1.3 .15,.7L.55,1.9Z"
    for r, sign, c in ((-38, spade, ink), (-19, diamond, red), (0, club, ink), (19, heart, red)):
        r += 9.5
        tf = f"translate(24,75.4) rotate({r})"
        a.paper("M-4.2,-22.4h8.4q.9,0 .9,.9v11.6q0,.9 -.9,.9h-8.4q-.9,0 -.9,-.9v-11.6q0,-.9 .9,-.9Z", "#fbf7ec", .3)
        a.body[-1] = a.body[-1].replace('transform=""', f'transform="{tf}"')
        a.shape(sign, c, tf=tf + " translate(-3.2,-20) scale(.72)")
    a.shape(heart, red, tf=tf + " translate(0,-15.2) scale(1.5)")     # only the top card shows its middle
    marks(a, spec, "#f6efdc", "#f6efdc", "#5c8a74", "#f6efdc", "#5f8d77")
    return a, tops("#3c5f51", "#d1493c", "#4b7563", "#5c8a74"), ((.90, .94, .90), (1.45, 1.42, 1.32), (.28, .34, .31), (.45, .55, .49))


def kiosque(spec):
    """the circus: one seal, one ball, and the ring"""
    a, navy, red = Art(), "#34506a", "#d5533f"
    a.shape(rect(0, 0, W, H), "#f3e8d3")
    a.shape(disc(24, 60, 16.4, 14.6), "#eadbbf")
    a.shape(disc(24, 60, 15.2, 13.4), "#f7eedd")
    # the podium, the seal, the ball
    a.shape("M15.2,72.6L16.6,67.6H31L32.4,72.6Z", red)
    for x in (19.2, 23.8, 28.4): a.shape(poly([(x - .9, 72.6), (x - .75, 67.6), (x + .75, 67.6), (x + .9, 72.6)]), "#f7eedd")
    a.shape(rect(15.8, 66.7, 16, 1.3), "#e8b04a")
    a.shape("M20.4,56.0C20.0,53.6 21.4,51.6 23.6,51.4C25.8,51.2 27.2,52.8 27.0,55C26.8,58.2 30.2,60.2 30.8,64C31.2,65 33,64.6 34.4,63.4C34.6,65.4 33,66.9 30.6,66.8H20.2C17.2,66.8 16.8,64 18.4,61.4C19.6,59.4 20.8,58.2 20.4,56Z", navy)
    a.shape("M20.6,54.2C19.4,53.8 18.4,52.8 18.6,51.9C19.4,51 21.4,51.2 22.6,51.8Z", navy)
    a.shape("M20.6,61.4C18.6,62.8 16.4,65 15.2,66.8C17.8,67 20.6,66 22.4,64Z", "#2a4259")
    a.shape(disc(22.5, 53.6, .42), "#f7eedd")
    a.shape("M19.6,53.6L17.8,54.4M19.8,54.0L18.4,55.2", "none", navy, .13)
    ball = "translate(18.3,48.6)"
    a.shape(disc(0, 0, 3.1), red, tf=ball)
    a.shape("M0,-3.1C2,-1.4 2,1.4 0,3.1C-2,1.4 -2,-1.4 0,-3.1Z", "#f7eedd", tf=ball)
    marks(a, spec, red, red, "#f7eedd", "#34506a", "#e6d6b9")
    return a, tops("#34506a", "#e8b04a", "#d5533f", "#c24533"), ((.95, .92, .87), (1.45, 1.4, 1.3), (.34, .33, .33), (.62, .55, .47))


def relais(spec):
    """space: one ringed planet and a small rocket on its way (a relais is a stop on the road)"""
    a, peach = Art(), "#eda27f"
    a.sky([(0, "#262c52"), (1, "#3d4474")])
    r = random.Random(9)
    for _ in range(46): a.shape(disc(r.uniform(1, 47), r.uniform(4, 100), r.choice((.1, .14, .2))), "#e8e4f4", op=.75)
    tf = "translate(23.4,61) rotate(-18)"
    ring = lambda sweep: f"M-13.4,0A13.4,3.7 0 0 {sweep} 13.4,0"
    a.shape(ring(1), "none", "#f6dcb8", 1.0, tf=tf)
    a.shape(disc(0, 0, 7.6), peach, tf=tf)
    a.shape("M-7.4,-1.9Q0,.2 7.4,-1.9L7.6,.4Q0,2.6 -7.6,.4Z M-6.2,-4.4Q0,-2.9 6.2,-4.4L5.4,-5.4Q0,-4.2 -5.4,-5.4Z", "#e08a69", tf=tf)
    a.shape(ring(0), "none", "#f6dcb8", 1.0, tf=tf)
    tf = "translate(35.6,50.4) rotate(38)"
    a.shape("M0,3.2V7.6", "none", "#f6dcb8", .28, .7, tf, 'stroke-dasharray=".7 .8"')
    a.shape("M-1.0,.9L-2.0,2.8H2.0L1.0,.9Z", peach, tf=tf)
    a.shape("M0,-3.4C1.6,-1.8 1.6,.6 1.0,2.2H-1.0C-1.6,.6 -1.6,-1.8 0,-3.4Z", "#f4f0fa", tf=tf)
    a.shape(disc(0, -.7, .55), "#3d4474", tf=tf)
    marks(a, spec, peach, peach, "#3d4474", "#d9d6ec", "#2b315a")
    return a, tops("#565f98", "#eda27f", "#2f3663", "#4a5288"), ((.72, .75, .92), (1.55, 1.5, 1.55), (.20, .21, .34), (.42, .40, .52))


def train(spec):
    """the toy train: only its steam on the floor, in slow round puffs; the engine itself stands on the island with the kept
    balls in its chimney (Guillaume, 2027-01-01: "2 trains in a board is too much")"""
    a, red, dark = Art(), "#cf4b3a", "#2c565c"
    a.shape(rect(0, 0, W, H), "#d3e3dc")
    for x, y, r, c in ((29.4, 53.2, 1.3, "#dfeae4"), (26.6, 56.2, 2.1, "#e2ece7"), (22.4, 60.0, 3.1, "#e5eeea"), (17.2, 65.2, 4.2, "#e8f1ed")):
        for dx, dy, k in ((0, 0, 1), (-.95, .25, .68), (.9, .3, .62), (.15, -.55, .7)): a.shape(disc(x + dx * r, y + dy * r, r * k, r * k * .92), c)
    marks(a, spec, red, red, "#f4f8f2", dark, "#bfd3cb")
    return a, tops("#386970", "#e6ad45", "#47797e", "#5b8d91"), ((.86, .93, .92), (1.45, 1.4, 1.3), (.24, .32, .32), (.5, .6, .6))


def glacier(spec):
    """the ice-cream maker: sugar sprinkles on the floor; the one cone stands on the block and holds the kept balls"""
    a, choc, rng = Art(), "#5f3b30", np.random.default_rng(5)
    a.shape(rect(0, 0, W, H), "#f3d8d6")
    at = []
    while len(at) < 30:
        u, r = rng.uniform(0, 2 * math.pi), math.sqrt(rng.uniform(0, 1))
        q = (23.6 + 9.6 * r * math.cos(u), 62.4 + 10.5 * r * math.sin(u))
        if not (q[0] > 28 and q[1] < 59) and all(math.hypot(q[0] - x, q[1] - y) > 2.5 for x, y in at): at.append(q)
    for k, (x, y) in enumerate(at):
        a.shape("M-.5,-.19H.5A.19,.19 0 0 1 .5,.19H-.5A.19,.19 0 0 1 -.5,-.19Z", ("#e58aa0", "#a9c78a", "#f4d98e", "#c98f6e", "#fffaf4")[k % 5],
                tf=f"translate({x:.2f},{y:.2f}) rotate({rng.uniform(0, 180):.0f}) scale(1.35)")
    marks(a, spec, "#cf4a68", "#cf4a68", "#fffaf4", choc, "#e2bcb6")
    return a, tops("#7a4f40", "#f0c98a", "#855747", "#a06f5e"), ((.96, .9, .88), (1.45, 1.4, 1.3), (.34, .25, .22), (.64, .52, .5))


def poule(spec):
    """the farmyard: a few daisies on the floor; the one hen sits on the block beside her nest"""
    a, ink = Art(), "#35607a"
    a.shape(rect(0, 0, W, H), "#f4e0a4")
    for x, y, r, t in ((16.6, 57.0, 1.9, 10), (30.2, 60.2, 2.4, 30), (22.4, 65.0, 1.5, 0), (14.2, 68.6, 1.35, 20), (32.6, 69.4, 1.5, 5)):
        for k in range(8):
            a.shape(disc(0, -r * .62, r * .21, r * .4), "#fffaf0", tf=f"translate({x},{y}) rotate({t + 45 * k})")
        a.shape(disc(x, y, r * .3), "#f0b548")
    marks(a, spec, "#d2433a", "#d2433a", "#fffaf0", ink, "#e3cd8c")
    return a, tops("#46748f", "#d9584c", "#5a8ba6", "#73a0b8"), ((.9, .95, .98), (1.45, 1.42, 1.3), (.24, .32, .38), (.6, .58, .46))


def lagon(spec):
    """the lagoon: small fish, tone on tone, under the turquoise water; the one shell sits on the island with the kept balls"""
    a, ink = Art(), "#1f5f6b"
    a.shape(rect(0, 0, W, H), "#86cfd0")
    # the second table is the surface: the same water in the sun, paler toward the palm's islet
    a.shape(rect(0, -UP, W, UP + .1), "#b9e6e0")
    for r, c in ((13.4, "#c6ebe4"), (9.6, "#d4f0e8"), (6.2, "#e6f5ea")):
        a.shape(blob(26, H - 150.5, r, r * .93, 6, .035), c)
    a.shape(rect(0, 0, W, 9.9), "#86cfd0")
    a.shape(disc(26, 26, 26.1), "#86cfd0")
    for x, y, s, t in ((19.5, 69.5, 1.5, -18), (23.6, 72.2, 1.2, -18), (20.4, 74.0, 1.0, -18), (30.4, 63.4, 1.3, 160), (27.6, 65.6, 1.0, 160), (17.4, 62.6, 1.0, -18)):
        a.shape("M-1.3,0C-.7,-.75 .7,-.75 1.25,0C.7,.75 -.7,.75 -1.3,0ZM-1.1,0L-2,-.62C-1.75,-.2 -1.75,.2 -2,.62Z", "#6dbcbf", tf=f"translate({x},{y}) rotate({t}) scale({s})")
    marks(a, spec, "#ee7a5f", "#ee7a5f", "#fffaf0", ink, "#73c0c3")
    return a, tops("#e6dac6", "#ee7a5f", "#f0e7d8", "#fbf6ec"), ((.88, .97, 1.0), (1.45, 1.42, 1.34), (.2, .38, .42), (.5, .68, .68))


def xylo(spec):
    """the xylophone: a few notes, tone on tone, on lavender; the seven bars lie on the right block behind their targets"""
    a, ink = Art(), "#4a3b78"
    a.shape(rect(0, 0, W, H), "#cdc6e4")
    for x, y, s, t in ((20.5, 62.5, 1.5, 8), (28.6, 57.4, 1.2, -10), (19.0, 49.6, 1.0, -6), (31.4, 68.4, 1.0, 10), (26.4, 46.0, .9, 6)):
        a.shape("M-1.15,-1.2C-1.15,-1.8 .3,-2 .55,-1.35L.55,2.1C1.2,1.9 1.75,1.35 1.7,.5C2.3,1.7 1.5,2.5 .9,3.1L.22,3.3L.22,-.65C-.3,-.35 -1.15,-.55 -1.15,-1.2Z", "#b9b0d8", tf=f"translate({x},{y}) rotate({t}) scale({s},{-s})")
    marks(a, spec, "#6a56a3", "#d9776c", "#fffaf2", ink, "#b5abd5")
    return a, tops("#e6ca98", "#6a56a3", "#efd9b0", "#f7e8cb"), ((.95, .94, 1.0), (1.45, 1.4, 1.34), (.36, .32, .42), (.66, .6, .76))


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

BOARDS = {f.__name__: f for f in (ensemble, carrefour, eventail, kiosque, relais, train, glacier, poule, lagon, xylo)}


def main(ids):
    for i in ids: draw(i)


def draw(i):
    global S, UP
    os.makedirs(OUT, exist_ok=True)
    jobs = []
    spec = json.load(open(os.path.join(ZINC, "boards", i + ".json")))
    up = spec.get("surface")
    UP, S = (up["c"][1] + up["r"] - H, 23) if up else (0, 24)      # 23: no side over 4096 px
    floor, top, sky = BOARDS[i](spec)
    for n, a in (("floor", floor), ("tops", top)):
        jobs.append(os.path.join(OUT, f"{i}_{n}.png"))
        open(jobs[-1] + ".svg", "w").write(a.svg())
    studio(os.path.join(OUT, i + "_env.hdr"), *sky)
    with tempfile.NamedTemporaryFile("w", suffix=".js") as js:
        js.write(RENDER)
        js.flush()
        subprocess.run(["node", js.name, os.path.join(ZINC, "fonts", "Inter-Variable.ttf"), str(W * S), str(round((H + UP) * S))] + jobs, check=True)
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
