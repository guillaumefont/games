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
    a.shape(rect(0, 0, W, H), block)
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


def velodrome(spec):
    """the cycling track: one racing bike, nothing else"""
    a, ink, red, paper = Art(), "#5c2436", "#e2604a", "#f7f3e6"
    a.shape(rect(0, 0, W, H), "#a9d6cd")
    a.shape(disc(24, 60, 17, 14.4), "#bbe0d8")
    bb, seat, head, fork = (22.6, 65.2), (19.4, 54.6), (30.4, 54.4), (31.2, 57.0)
    rear, front, r = (15.2, 64.2), (33.4, 64.2), 6.3
    for cx, cy in (rear, front):
        a.shape(disc(cx, cy, r), "none", ink, .75)
        a.shape(disc(cx, cy, r - .75), "none", paper, .5)
        for k in range(9):
            t = math.pi * k / 9 + .1
            a.shape(f"M{cx - (r - .9) * math.cos(t):.2f},{cy - (r - .9) * math.sin(t):.2f}L{cx + (r - .9) * math.cos(t):.2f},{cy + (r - .9) * math.sin(t):.2f}", "none", paper, .09)
        a.shape(disc(cx, cy, .55), ink)
    line = lambda *p, c=red, w=.95: a.shape(poly(p, False), "none", c, w)
    line(rear, bb, w=.6); line(rear, (20.0, 56.6), w=.6)
    line(fork, (32.1, 60.4), front, c=ink, w=.65)
    line(bb, seat); line(bb, fork); line((20.0, 56.4), (30.7, 55.6)); line(head, fork, w=1.1)
    line(seat, (19.0, 53.0), c=ink, w=.55)
    a.shape("M16.4,52.6Q18.6,51.5 21.6,52.3Q21.8,52.9 20.6,52.95Q18.6,52.9 17.2,53.4Q16.2,53.4 16.4,52.6Z", ink)
    a.shape("M30.4,54.4L30.1,53.2L33.0,52.8Q35.6,53.0 35.3,55.4Q34.9,57.0 33.0,56.8", "none", ink, .7)
    a.shape(disc(*bb, 1.75), "none", ink, .5)
    line((bb[0] - 1.1, bb[1] - 2.5), (bb[0] + 1.1, bb[1] + 2.5), c=ink, w=.45)
    for s in (-1, 1): line((bb[0] + s * 1.1 - .8, bb[1] + s * 2.7), (bb[0] + s * 1.1 + .8, bb[1] + s * 2.7), c=ink, w=.4)
    marks(a, spec, red, red, paper, ink, "#94c7bd")
    return a, tops("#74344a", red, "#8a4259", "#5c2436"), ((.88, .95, .93), (1.45, 1.42, 1.35), (.30, .30, .30), (.58, .55, .52))


def swing(spec):
    """the jazz club: one trumpet, nothing else"""
    a, ink, red, paper = Art(), "#2b3648", "#c4452d", "#fbf1da"
    a.shape(rect(0, 0, W, H), "#ddb268")
    a.shape(disc(24, 61, 17.4, 14.6), "#e7c381")
    cx, cy, t = 24.2, 61.2, math.radians(-14)
    R = lambda pts: [(cx + (x - cx) * math.cos(t) - (y - cy) * math.sin(t), cy + (x - cx) * math.sin(t) + (y - cy) * math.cos(t)) for x, y in pts]
    def rr(x, y, w, h, r, n=10):      # a rounded box as points
        return [(ox + r * math.cos(math.radians(d + 90 * k / n)), oy + r * math.sin(math.radians(d + 90 * k / n)))
                for ox, oy, d in ((x + w - r, y + r, 270), (x + w - r, y + h - r, 0), (x + r, y + h - r, 90), (x + r, y + r, 180)) for k in range(n + 1)]
    a.shape(poly(R(rr(13.6, 59.0, 17.2, 6.4, 3.2))), "none", ink, 1.05)                      # the long loop of tube
    a.shape(poly(R([(8.6, 59.0), (31, 59.0)]), False), "none", ink, 1.05)                      # the lead pipe
    flare = [(x, .52 + 4.5 * max(0, (x - 28.5) / 10.6) ** 2.6) for x in np.linspace(28.5, 39.1, 40)]
    a.shape(poly(R([(x, 59 - h) for x, h in flare] + [(x, 59 + h) for x, h in flare[::-1]])), ink)
    a.shape(poly(R([(39.1 + .55 * math.cos(k / 24 * math.tau), 59 + 5.1 * math.sin(k / 24 * math.tau)) for k in range(24)])), paper)
    a.shape(poly(R([(6.9, 57.9), (7.5, 57.9), (9.4, 58.5), (9.4, 59.5), (7.5, 60.1), (6.9, 60.1)])), paper)      # mouthpiece
    for x in (18.2, 21.2, 24.2):
        a.shape(poly(R([(x + 1.05, 56.4), (x + 1.05, 53.6)]), False), "none", ink, .5)
        a.shape(poly(R(rr(x, 53.0, 2.1, .85, .4))), paper)
        a.shape(poly(R(rr(x, 56.0, 2.1, 11.2, .6))), red)
        a.shape(poly(R(rr(x, 57.3, 2.1, .5, .1))), paper)
    marks(a, spec, red, red, paper, ink, "#cfa052")
    return a, tops("#2b3648", red, "#3d4a60", "#2b3648"), ((1.0, .93, .80), (1.5, 1.42, 1.28), (.36, .31, .24), (.62, .52, .36))


def slalom(spec):
    """the ski slope: one red cable car in front of a mountain, nothing else"""
    a, ink, red, paper, snow = Art(), "#2f4858", "#d8453a", "#fbfaf5", "#eef3f5"
    a.shape(rect(0, 0, W, H), "#cfdde4")
    cx, cy, r = 24, 60.5, 15.6
    a.shape(disc(cx, cy, r), "#b4cbd6")
    ring = lambda x: cy + math.sqrt(max(0, r * r - (x - cx) ** 2))       # the disc's lower edge
    def range_(pts, fill):       # a ridge line, closed along the disc's lower edge
        x0, x1 = pts[0][0], pts[-1][0]
        a.shape(poly(list(pts) + [(x, ring(x)) for x in np.linspace(x1, x0, 60)]), fill)
    edge = lambda y: math.sqrt(r * r - (y - cy) ** 2)
    range_([(cx - edge(63), 63), (13.2, 58.6), (16.4, 61.2), (25.5, 49.6), (30.2, 55.8), (32.0, 54.6), (cx + edge(62), 62)], "#83a7b7")
    a.shape(poly([(25.5, 49.6), (21.2, 55.1), (22.9, 54.6), (23.9, 56.6), (25.4, 54.9), (27.0, 57.0), (28.2, 55.0), (29.6, 55.0)]), paper)
    range_([(cx - edge(69), 69), (17, 66.4), (25, 69.4), (32, 67.0), (cx + edge(68.4), 68.4)], snow)
    for x, y, h in ((12.7, 70.2, 3.6), (15.0, 71.2, 2.8), (33.6, 70.4, 3.8), (35.7, 69.8, 2.7)):       # firs
        for k in range(3): a.shape(poly([(x, y - h + k * h * .24), (x - h * (.17 + .07 * k), y - h * .52 + k * h * .26), (x + h * (.17 + .07 * k), y - h * .52 + k * h * .26)]), ink)
    # the cabin: rounded box, window band, hanger
    def rr(x, y, w, h, r, n=12):
        return [(ox + r * math.cos(math.radians(d + 90 * k / n)), oy + r * math.sin(math.radians(d + 90 * k / n)))
                for ox, oy, d in ((x + w - r, y + r, 270), (x + w - r, y + h - r, 0), (x + r, y + h - r, 90), (x + r, y + r, 180)) for k in range(n + 1)]
    kx, ky = 21.4, 57.2
    a.shape(poly([(kx, ky + .4), (kx, ky - 4.4), (kx + 1.5, ky - 6.2)], False), "none", ink, .6)
    a.shape(poly(rr(kx + .3, ky - 7.0, 2.6, 1.2, .5)), ink)
    a.shape(poly(rr(kx - 4.6, ky, 9.2, 9.0, 2.6)), red)
    a.shape(poly(rr(kx - 3.7, ky + 1.7, 3.4, 3.5, .7)), paper); a.shape(poly(rr(kx + .3, ky + 1.7, 3.4, 3.5, .7)), paper)
    a.shape(poly(rr(kx - 4.6, ky + 6.2, 9.2, .55, .1)), paper)
    marks(a, spec, red, red, paper, ink, "#bccdd6")
    return a, tops("#3d6275", red, "#54798b", "#2f4858"), ((.88, .94, 1.0), (1.45, 1.45, 1.42), (.32, .34, .37), (.62, .66, .70))


def toucan(spec):
    """the jungle: one toucan on a perch, nothing else"""
    a, ink, orange, paper, leaf = Art(), "#24332f", "#e8743b", "#fdf4e6", "#4f8573"
    a.shape(rect(0, 0, W, H), "#e5c8b4")
    a.shape(disc(24, 60.5, 15.8), "#efdacb")
    def frond(x, y, ang, l, w):        # one pointed leaf
        t = math.radians(ang); R = lambda u, v: (x + u * math.cos(t) - v * math.sin(t), y + u * math.sin(t) + v * math.cos(t))
        s = np.linspace(0, 1, 16); b = [w * math.sin(math.pi * k ** .8) for k in s]
        a.shape(poly([R(l * k, v) for k, v in zip(s, b)] + [R(l * k, -v) for k, v in zip(s[::-1], b[::-1])]), leaf)
    for ang, l in ((-162, 7.6), (-128, 6.4), (164, 6.6)): frond(15.6, 70.6, ang, l, 1.15)
    for ang, l in ((-24, 6.8), (12, 6.2)): frond(32.6, 70.4, ang, l, 1.1)
    a.shape("M20.2,66.0L17.4,72.9Q18.8,74.0 20.5,73.0L23.6,67.6Z", ink)                                                # tail
    a.shape("M12.6,70.2Q24,69.2 35.6,70.0L35.6,71.3Q24,70.6 12.6,71.6Z", "#8a5a44")                                  # perch
    a.shape("M20.4,47.2C15.6,48.0 14.8,53.0 15.8,58.0C16.6,64.0 18.6,69.6 23.0,69.8C27.6,69.8 28.6,64.6 28.0,60.0C27.6,57.0 27.0,55.0 26.6,52.4C26.0,48.6 23.6,46.6 20.4,47.2Z", ink)
    a.shape("M25.9,50.6C27.4,55.4 28.0,59.2 25.6,60.6C22.6,62.0 19.8,59.0 20.0,55.2C20.2,52.0 22.6,50.2 25.9,50.6Z", paper)      # bib
    a.shape("M24.2,48.4C29.6,45.6 36.6,47.4 38.2,54.6C38.6,56.6 37.8,58.2 36.6,58.4C35.6,55.6 31.4,54.6 25.6,55.0C24.2,53.0 23.8,50.4 24.2,48.4Z", orange)
    a.shape("M36.2,50.0C37.4,51.4 38.0,53.0 38.2,54.6C38.6,56.6 37.8,58.2 36.6,58.4C36.0,56.8 34.8,55.9 33.4,55.4C34.8,54.0 35.8,52.2 36.2,50.0Z", ink)
    a.shape("M24.6,51.9C28.6,51.0 32.4,51.4 35.2,53.4", "none", "#c9562a", .28)
    a.shape(disc(21.9, 51.4, 1.75), orange); a.shape(disc(21.9, 51.4, 1.05), paper); a.shape(disc(22.0, 51.4, .72), ink)
    a.shape("M17.2,56.4C16.8,61.6 18.2,66.4 21.4,68.0C20.6,63.6 19.6,59.6 17.2,56.4Z", "#3a4d47")                          # wing
    for x in (22.4, 24.6): a.shape(rect(x, 69.4, 1.1, 1.7), orange)
    marks(a, spec, orange, orange, paper, ink, "#d3b19b")
    return a, tops("#2f5d50", orange, "#437565", "#24473d"), ((1.0, .94, .88), (1.48, 1.42, 1.34), (.36, .31, .28), (.66, .54, .47))


def ballon(spec):
    """the evening sky: one hot-air balloon, nothing else"""
    a, ink, red, paper, gold = Art(), "#3a3560", "#d9566a", "#fcf5ea", "#f2b85c"
    a.shape(rect(0, 0, W, H), "#cbc4e0")
    a.shape(disc(24, 60.5, 15.8), "#dad4ea")
    def cloud(x, y, k):
        for dx, dy, r in ((-2.6, .5, 1.5), (-.6, -.5, 2.2), (2.0, .2, 1.8)): a.shape(disc(x + dx * k, y + dy * k, r * k), paper)
        a.shape(rect(x - 4.1 * k, y + .4 * k, 7.9 * k, 1.6 * k), paper); a.shape(disc(x - 4.1 * k, y + 1.2 * k, .8 * k), paper); a.shape(disc(x + 3.8 * k, y + 1.2 * k, .8 * k), paper)
    cloud(33.6, 67.6, .85); cloud(14.4, 54.2, .7)
    # the envelope: a circle that narrows to the skirt, cut into gores
    cx, cy, r, yb = 23.6, 57.0, 9.4, 69.4
    def half(y):
        if y <= cy + 3.6: return math.sqrt(max(0, r * r - (y - cy) ** 2))
        y0 = cy + 3.6; h0 = math.sqrt(r * r - 3.6 ** 2); t = (y - y0) / (yb - y0); s0 = -3.6 / h0 * (yb - y0)
        return (2 * t ** 3 - 3 * t ** 2 + 1) * h0 + (t ** 3 - 2 * t ** 2 + t) * s0 + (-2 * t ** 3 + 3 * t ** 2) * 2.0 + (t ** 3 - t ** 2) * -3.0
    ys = np.linspace(cy - r, yb, 70)
    f = [-1, -.8, -.46, 0, .46, .8, 1]
    for k in range(6):
        col = (red, paper, red, red, paper, red)[k] if k not in (2, 3) else (gold if k == 2 else gold)
        a.shape(poly([(cx + f[k] * half(y), y) for y in ys] + [(cx + f[k + 1] * half(y), y) for y in ys[::-1]]), col)
    a.shape(poly([(cx - 2.0, yb), (cx + 2.0, yb), (cx + 1.6, yb + .9), (cx - 1.6, yb + .9)]), ink)
    for s in (-1, 1): a.shape(f"M{cx + s * 1.5},{yb + .8}L{cx + s * 1.35},{yb + 2.6}", "none", ink, .22)
    a.shape(poly([(cx - 1.75, yb + 2.5), (cx + 1.75, yb + 2.5), (cx + 1.4, yb + 5.0), (cx - 1.4, yb + 5.0)]), "#8a5a5c")
    a.shape(rect(cx - 1.95, yb + 2.3, 3.9, .6), ink)
    marks(a, spec, red, red, paper, ink, "#b3abcf")
    return a, tops("#4b4680", red, "#625c9c", "#3a3560"), ((.95, .93, 1.0), (1.46, 1.42, 1.42), (.34, .32, .38), (.62, .58, .68))


def phare(spec):
    """the harbour: one lighthouse on its rock"""
    a, ink, red, paper = Art(), "#24454f", "#d2483a", "#fdf8ea"
    a.shape(rect(0, 0, W, H), "#efdfa2")
    a.shape(disc(24, 60.5, 15.8), "#f7ecc4")
    cx, y0, y1, w0, w1 = 24.0, 50.6, 68.6, 2.35, 3.6       # the tower: gallery to foot, half widths
    half = lambda y: w0 + (w1 - w0) * ((y - y0) / (y1 - y0)) ** 1.35
    n = 5
    for k in range(n):
        a_, b_ = y0 + (y1 - y0) * k / n, y0 + (y1 - y0) * (k + 1) / n
        ys = np.linspace(a_, b_, 14)
        a.shape(poly([(cx - half(y), y) for y in ys] + [(cx + half(y), y) for y in ys[::-1]]), red if k % 2 == 0 else paper)
    # the gallery, the lantern and its cap
    a.shape(rect(cx - 3.3, y0 - .8, 6.6, .9), ink)
    a.shape(rect(cx - 1.75, y0 - 4.4, 3.5, 3.7), "#ffcf5c")
    for x in (-1.75, -.12, 1.5): a.shape(rect(cx + x, y0 - 4.4, .25, 3.7), ink)
    a.shape(f"M{cx - 2.4},{y0 - 4.3}Q{cx - 1.9},{y0 - 6.9} {cx},{y0 - 7.1}Q{cx + 1.9},{y0 - 6.9} {cx + 2.4},{y0 - 4.3}Z", red)
    a.shape(disc(cx, y0 - 7.4, .45), ink)
    a.shape(f"M{cx - .75},{y1}v-2.2a.75,.75 0 0 1 1.5,0v2.2Z", ink)
    # the rock, and two waves at its foot
    a.shape(poly([(cx - 8.2, 72.2), (cx - 6.6, 69.8), (cx - 4.6, 69.3), (cx - 3.9, 68.4), (cx + 4.1, 68.4), (cx + 5.4, 69.7), (cx + 7.3, 70.2), (cx + 8.6, 72.2)]), ink)
    def wave(y, x0, m, c):
        d = f"M{x0},{y}" + "".join("q1.1,1.5 2.2,0" for _ in range(m)) + f"v1.0" + "".join("q-1.1,1.5 -2.2,0" for _ in range(m)) + "Z"
        a.shape(d, c)
    wave(71.8, cx - 9.9, 9, "#4f93a0")
    # a gull either side of the lantern
    for x, y, k in ((13.9, 55.4, 1.0), (33.6, 52.6, .8)):
        a.shape(f"M{x - 2.1 * k},{y - .5 * k}q{1.2 * k},{-1.2 * k} {2.1 * k},{.5 * k}q{.9 * k},{-1.7 * k} {2.1 * k},{-.5 * k}", "none", ink, .3)
    marks(a, spec, red, red, paper, ink, "#d9c67f")
    return a, tops("#2f6270", red, "#417d8c", "#24454f"), ((1.0, .97, .88), (1.46, 1.42, 1.3), (.38, .38, .32), (.66, .64, .54))


def voltige(spec):
    """the air show: one biplane, head on, banking between two clouds"""
    a, ink, red, paper = Art(), "#27375a", "#c8373c", "#fff6e6"
    a.shape(rect(0, 0, W, H), "#e9ae9f")
    a.shape(disc(24, 57.5, 15.4), "#f2c8ba")
    def cloud(x, y, k):
        a.shape(f"M{x - 5.4 * k},{y}a{1.7 * k},{1.7 * k} 0 0 1 {1.1 * k},{-3.1 * k}a{2.5 * k},{2.5 * k} 0 0 1 {4.3 * k},{-1.5 * k}a{2.0 * k},{2.0 * k} 0 0 1 {3.3 * k},{1.4 * k}a{1.65 * k},{1.65 * k} 0 0 1 {1.5 * k},{3.2 * k}Z", paper)
    cloud(14.6, 69.2, 1.0)
    cloud(35.0, 50.4, .78)
    t = math.radians(-13)
    def at(x, y): return 24 + x * math.cos(t) - y * math.sin(t), 58.6 + x * math.sin(t) + y * math.cos(t)
    def put(pts, c): a.shape(poly([at(x, y) for x, y in pts]), c)
    def oval(x, y, rx, ry, c): put([(x + rx * math.cos(q), y + ry * math.sin(q)) for q in np.linspace(0, 2 * math.pi, 60)[:-1]], c)
    def bar(x0, y0, x1, y1, w, c):
        n = math.hypot(x1 - x0, y1 - y0); u, v = -(y1 - y0) / n * w / 2, (x1 - x0) / n * w / 2
        put([(x0 + u, y0 + v), (x1 + u, y1 + v), (x1 - u, y1 - v), (x0 - u, y0 - v)], c)
    def wing(y, half, h, c, tip):
        q = np.linspace(math.pi / 2, -math.pi / 2, 20)
        end = [(half - h + h * 1.6 * math.cos(g), y + h * -math.sin(g)) for g in q]
        put(end + [(-x, v) for x, v in end[::-1]], c)
        for m in (1, -1): put([(m * (half - 3.2), y - h), (m * (half - 1.9), y - h), (m * (half - 1.9), y + h), (m * (half - 3.2), y + h)], tip)
    # the wheels and their legs, then the lower wing, the struts and the upper wing
    for m in (1, -1):
        bar(m * 1.0, 2.2, m * 2.6, 5.0, .4, ink)
        oval(m * 2.75, 5.1, .5, 1.15, ink)
    bar(-2.6, 5.1, 2.6, 5.1, .25, ink)
    wing(1.7, 9.6, .52, red, paper)
    for m in (1, -1):
        for x in (5.2, 6.6): bar(m * x, -3.6, m * x, 1.5, .3, ink)
        bar(m * 1.2, -3.6, m * 1.7, -1.2, .3, ink)
    wing(-3.9, 11.4, .56, red, paper)
    oval(0, 0, 2.75, 2.75, red)
    oval(0, 0, 2.15, 2.15, ink)
    for k in range(7):
        q = 2 * math.pi * k / 7
        oval(1.35 * math.cos(q), 1.35 * math.sin(q), .42, .42, "#8fa0bd")
    # the propeller
    g = math.radians(58); c_, s_ = math.cos(g), math.sin(g)
    for m in (1, -1):
        put([(m * (r * c_ - w * s_), m * (r * s_ + w * c_)) for r, w in ((0, .22), (1.6, .46), (3.4, .5), (4.4, .22), (4.4, -.12), (3.4, -.32), (1.6, -.3), (0, -.22))], "#ffcf6b")
    oval(0, 0, .72, .72, paper)
    marks(a, spec, red, red, paper, ink, "#d39584")
    return a, tops("#314670", red, "#4a628f", "#27375a"), ((1.0, .95, .9), (1.46, 1.4, 1.32), (.4, .34, .33), (.68, .58, .54))


def aimant(spec):
    """the magnet: one red horseshoe with its poles towards you, like the ramp above it"""
    a, ink, red, paper = Art(), "#33393f", "#d6393a", "#fbfaf2"
    a.shape(rect(0, 0, W, H), "#b9dccb")
    a.shape(disc(24, 58.6, 15.2), "#d3ebdf")
    t = math.radians(14)
    def at(x, y): return 24 + x * math.cos(t) - y * math.sin(t), 57.6 + x * math.sin(t) + y * math.cos(t)
    def put(pts, c): a.shape(poly([at(x, y) for x, y in pts]), c)
    def shoe(ro, ri, foot, c):
        q = np.linspace(math.pi, 2 * math.pi, 60)
        put([(-ro, foot)] + [(ro * math.cos(g), ro * math.sin(g)) for g in q] + [(ro, foot), (ri, foot)]
            + [(ri * math.cos(g), ri * math.sin(g)) for g in q[::-1]] + [(-ri, foot)], c)
    shoe(8.0, 3.7, 8.4, red)
    for m in (1, -1):
        put([(m * 3.7, 5.2), (m * 8.0, 5.2), (m * 8.0, 8.4), (m * 3.7, 8.4)], paper)
        # what it pulls: three short dashes under each pole
        for x, k in ((3.9, .9), (5.85, 1.5), (7.8, .9)):
            put([(m * x - .28, 9.6), (m * x + .28, 9.6), (m * x + .28, 9.6 + k), (m * x - .28, 9.6 + k)], ink)
    # the light along its bow
    q = np.linspace(math.radians(200), math.radians(262), 24)
    put([(6.95 * math.cos(g), 6.95 * math.sin(g)) for g in q] + [(6.35 * math.cos(g), 6.35 * math.sin(g)) for g in q[::-1]], "#ee7a74")
    marks(a, spec, red, red, paper, ink, "#9cc6b2")
    return a, tops("#454c54", red, "#646d76", "#33393f"), ((.98, 1.0, .98), (1.42, 1.46, 1.42), (.33, .38, .36), (.55, .65, .6))


def vague(spec):
    """the surf: one wave about to break, in front of a low sun"""
    a, ink, red, paper = Art(), "#173c49", "#e8602f", "#fff8ea"
    a.shape(rect(0, 0, W, H), "#5cb3b1")
    cx, cy, r = 24, 57.8, 15.2
    a.shape(disc(cx, cy, r), "#f8e6bf")
    a.defs.append(f'<clipPath id="port"><path d="{disc(cx, cy, r)}"/></clipPath>')
    inside = lambda d, c: a.shape(d, c, more='clip-path="url(#port)"')
    inside(disc(33.2, 55.4, 4.3), red)
    # the wave: its back from the left, the lip curling over to the right, the hollow under it, the trough
    inside("M6,64C12,62.5 14,52.6 21.6,49.3C27.4,46.9 32.6,50 32.2,55.6C30.6,52.6 27.2,52.2 25.2,54.4C22.2,57.8 24.6,64.2 31.4,65.2C35.6,65.7 39,64.6 42,63.4V76H6Z", paper)
    inside("M6,66C13,64.2 14.6,54.6 21.8,51C25.8,49.1 29.6,50.3 30.9,52.5C27.6,50.9 24.6,51.6 22.9,54.2C20,58.8 23,66 31,67C35.4,67.4 39,66.6 42,65.2V76H6Z", "#1f6f80")
    # the light running up its face, and the swell in front
    inside("M12.4,68C17,65.6 17,57.6 21.2,54.2C18.8,59.4 20.6,66 26.6,69.2C21.6,69.6 16.4,69.4 12.4,68Z", "#4aa3ab")
    inside("M6,70.4C11,68.6 14.6,68.8 18.6,70.2S27.6,71.6 31.4,70.2S38.6,68.6 42,69.6V76H6Z", ink)
    # spray off the lip
    for x, y, k in ((34.0, 57.6, .55), (32.7, 59.4, .38), (18.0, 48.6, .42), (15.9, 50.6, .3)): a.shape(disc(x, y, k), paper)
    marks(a, spec, red, red, paper, ink, "#48979a")
    return a, tops("#1f4f5e", red, "#35707f", "#173c49"), ((.94, 1.0, 1.0), (1.4, 1.46, 1.46), (.3, .37, .38), (.5, .63, .64))


def cobra(spec):
    """Egypt: one cobra, head on, its hood open in front of the sun"""
    a, ink, gold, paper, teal, deep = Art(), "#3a2340", "#f2b63f", "#fbf0da", "#2fa396", "#1d766f"
    a.shape(rect(0, 0, W, H), "#5b3b62")
    cx = 24
    a.shape(disc(cx, 57.4, 14.8), "#f4d58e")
    # the coils it stands on, back to front
    for y, rx, ry, c in ((66.9, 7.2, 2.3, deep), (69.2, 9.4, 2.6, teal)): a.shape(disc(cx, y, rx, ry), c)
    a.shape(f"M{cx + 5.4},70.9C{cx + 10},70.9 {cx + 12.4},69.2 {cx + 13.6},67.2C{cx + 13.4},70.6 {cx + 10.4},72 {cx + 5.4},71.8Z", teal)
    # hood, belly and the bars across it
    hood = lambda w, t, b: f"M{cx - b},68.6C{cx - b - .4},64.4 {cx - w},60.6 {cx - w},54.2C{cx - w},{t + 3.4} {cx - w * .55},{t} {cx},{t}S{cx + w},{t + 3.4} {cx + w},54.2C{cx + w},60.6 {cx + b + .4},64.4 {cx + b},68.6Z"
    a.shape(hood(7.9, 44.6, 2.7), teal)
    a.shape(hood(6.6, 46.2, 2.1), "#55bdae")
    a.defs.append(f'<clipPath id="belly"><path d="{hood(4.3, 47.0, 1.7)}"/></clipPath>')
    belly = 'clip-path="url(#belly)"'
    a.shape(rect(cx - 5, 46, 10, 23), paper, more=belly)
    for k in range(6):
        y = 55.0 + 2.25 * k
        a.shape(f"M{cx - 5},{y - .5}Q{cx},{y + .9} {cx + 5},{y - .5}V{y + .45}Q{cx},{y + 1.85} {cx - 5},{y + .45}Z", gold, more=belly)
    # the head
    a.shape(f"M{cx},44.9C{cx + 2.3},44.9 {cx + 3.3},46.8 {cx + 3.0},49.0C{cx + 2.7},51.2 {cx + 1.5},53.2 {cx},53.2S{cx - 2.7},51.2 {cx - 3.0},49.0C{cx - 3.3},46.8 {cx - 2.3},44.9 {cx},44.9Z", deep)
    for m in (1, -1):
        a.shape(f"M{cx + m * .75},50.0L{cx + m * 2.5},48.5Q{cx + m * 2.5},50.3 {cx + m * 1.3},50.7Z", gold)
        a.shape(disc(cx + m * 1.72, 49.75, .26, .42), ink)
    a.shape(f"M{cx - .14},53V54.6L{cx - .8},55.6L{cx},55L{cx + .8},55.6L{cx + .14},54.6V53Z", "#d9483b")
    marks(a, spec, gold, gold, paper, "#f6e8d6", "#462c4c")
    return a, tops("#7d5a86", teal, "#4a2f50", "#7d5a86"), ((.9, .8, .92), (1.52, 1.42, 1.4), (.26, .19, .28), (.5, .4, .5))


def corsaire(spec):
    """pirates: one skull under a three-cornered hat, an eye patch, a gold tooth and an earring"""
    a, ink, gold, bone, shade = Art(), "#2a2130", "#eab64f", "#f7ebd6", "#dcc7ab"
    a.shape(rect(0, 0, W, H), "#86303b")
    cx = 24
    a.body.append(f'<g transform="translate({cx},61) scale(.9) translate({-cx},-59)">')
    a.shape(disc(cx + 6.4, 65.6, 1.25), "none", gold, .5)
    # the skull: jaw first, then the cranium over it
    a.shape(f"M{cx - 4.3},63.5V69.4Q{cx - 4.3},71.9 {cx - 1.9},71.9H{cx + 1.9}Q{cx + 4.3},71.9 {cx + 4.3},69.4V63.5Z", shade)
    a.shape(f"M{cx - 7.5},58.6C{cx - 7.5},52.5 {cx - 4},49.6 {cx},49.6S{cx + 7.5},52.5 {cx + 7.5},58.6C{cx + 7.5},61.6 {cx + 7.1},63.6 {cx + 5.6},64.9C{cx + 4.6},65.8 {cx + 4.5},66.4 {cx + 4.3},67.6Q{cx},68.9 {cx - 4.3},67.6C{cx - 4.5},66.4 {cx - 4.6},65.8 {cx - 5.6},64.9C{cx - 7.1},63.6 {cx - 7.5},61.6 {cx - 7.5},58.6Z", bone)
    # eye, patch and its strap, nose
    a.shape(disc(cx + 3.35, 61.2, 1.75, 1.95), ink)
    a.shape(f"M{cx - 7.45},60.6L{cx + 5.6},55.2L{cx + 6.3},56L{cx - 7.2},61.8Z", ink)
    a.shape(f"M{cx - 5.5},59.7Q{cx - 3.4},58.5 {cx - 1.2},58.2Q{cx - .9},63.6 {cx - 3.3},63.8Q{cx - 5.6},63.6 {cx - 5.5},59.7Z", ink)
    a.shape(f"M{cx},62.7C{cx + .5},63.2 {cx + 1.1},64.3 {cx + .9},65Q{cx + .5},65.4 {cx},64.9Q{cx - .5},65.4 {cx - .9},65C{cx - 1.1},64.3 {cx - .5},63.2 {cx},62.7Z", ink)
    # teeth: two rows, one of them gold
    for row, y, h in ((0, 67.0, 1.75), (1, 69.0, 1.5)):
        for k in range(4):
            a.shape(f"M{cx - 3.2 + 1.62 * k},{y}h1.45v{h - .45}q0,.45 -.45,.45h-.55q-.45,0 -.45,-.45Z", gold if (row, k) == (0, 2) else "#fffaf0")
    a.shape(rect(cx - 3.4, 68.72, 6.8, .3), ink)
    # the hat, its gold braid and a coin on the front
    a.shape(f"M{cx - 13.6},51.2C{cx - 10.6},57 {cx - 5},58.4 {cx},58.4S{cx + 10.6},57 {cx + 13.6},51.2C{cx + 11},50.9 {cx + 8.6},49.6 {cx + 7.2},47.2C{cx + 5.6},44.3 {cx + 3.2},42.6 {cx},42.6S{cx - 5.6},44.3 {cx - 7.2},47.2C{cx - 8.6},49.6 {cx - 11},50.9 {cx - 13.6},51.2Z", ink)
    a.shape(f"M{cx - 12.4},52.1C{cx - 9.6},56.2 {cx - 4.8},57.3 {cx},57.3S{cx + 9.6},56.2 {cx + 12.4},52.1", "none", gold, .55)
    a.shape(disc(cx, 50.4, 2.15), gold)
    a.shape(disc(cx, 50.4, 1.55), "#f6d27e")
    a.body.append("</g>")
    marks(a, spec, gold, gold, bone, bone, "#5d1f2a")
    return a, tops("#a9603f", ink, "#4f1b25", "#a9603f"), ((.92, .8, .78), (1.55, 1.42, 1.3), (.3, .18, .18), (.55, .4, .38))


def chevalier(spec):
    """knights: one helmet from the side, visor down, with a red plume"""
    a, ink, gold, red, steel, dark = Art(), "#28323c", "#e6b455", "#d94a3f", "#dfe5e8", "#a9b6bf"
    a.shape(rect(0, 0, W, H), "#56646f")
    a.body.append('<g transform="translate(24.4,59.6) scale(.88) translate(-23.4,-58.6)">')
    # the plume sweeps back from the crown
    a.shape("M26.2,50.8C26.4,45.2 22,42.2 17.4,43.2C11.2,44.6 8,50.6 9,57C9.5,60.6 8.4,63 6.8,64.8C12,65.2 15.2,62 15.6,57.8C15.9,54.4 18.2,52.4 21.4,52Z", red)
    a.shape("M23.6,49.6C22.4,46.4 19.6,45.4 17,46.4C13,47.9 11.2,52 11.7,56.6C13,52 16.4,49.4 23.6,49.6Z", "#ef7a68")
    # the collar, then the dome and the back of the neck
    a.shape("M16.5,66.6C20,68.4 28,68.8 31.8,66.4L34.2,71.4C28.4,74.2 18.8,74 13.6,70.8Z", dark)
    a.shape("M13.9,70.3C19,73.3 28.4,73.6 34,70.9L34.4,71.8C28.4,74.7 18.8,74.5 13.3,71.2Z", gold)
    a.shape("M16.4,66.6C17.6,64 17.4,62.4 17.4,59.6C17.4,53 21.4,49.2 26.2,49.2C30.6,49.2 33.4,52.4 33.6,57L31.6,67.2C27,69 20.4,68.8 16.4,66.6Z", steel)
    a.shape("M16.4,66.6C17.6,64 17.4,62.4 17.4,59.6C17.4,55.6 18.9,52.6 21.2,50.8C20,54 20,62 21.6,68.3C19.7,68 17.9,67.4 16.4,66.6Z", dark)
    # the visor: a beak with one slit to see through and three to breathe
    a.shape("M23.2,55.2C27,53.8 31.4,53.8 34.2,55.2C35.8,57.2 37.6,59.4 38.8,61.8C36.8,64.4 34.2,66.6 31.4,68C28.2,67.6 25.4,66.6 23.4,65C22.4,61.6 22.4,58.2 23.2,55.2Z", "#f6f9fa", ink, .45)
    a.shape("M26.4,58.0C29.6,57.3 33,57.3 35.7,58.1L36.4,59.2C33.2,58.7 29.6,58.8 26.4,59.5Z", ink)
    for k in range(3): a.shape(f"M{28.6 + 2.3 * k},{61.7 - .05 * k}h.0q.5,-.5 1,0v{2.7 - .5 * k}q-.5,.5 -1,0Z", ink)
    a.shape(disc(23.6, 59.2, 1.75), gold)
    a.shape(disc(23.6, 59.2, .75), ink)
    a.body.append("</g>")
    marks(a, spec, gold, gold, "#f6f9fa", "#f1f4f5", "#36424c")
    return a, tops("#8a98a3", ink, "#36424c", "#8a98a3"), ((.82, .88, .95), (1.45, 1.48, 1.52), (.2, .23, .27), (.42, .46, .5))


def manoir(spec):
    """a haunted house: one small ghost in front of the moon"""
    a, ink, orange, white, moon, shade = Art(), "#1f2f2a", "#f08a3c", "#fbfaf2", "#f2dc9b", "#d5e2da"
    a.shape(rect(0, 0, W, H), "#35524a")
    a.shape(disc(29.4, 53.8, 8.9), moon)
    for x, y, r in ((32.6, 49.6, 1.5), (34.6, 55.4, 1.0), (31.4, 59.4, .8)): a.shape(disc(x, y, r), "#e6cb82")
    # the body: a sheet with a waving hem trailing to the left, and two stubby arms
    a.shape("M22.6,47.4C28.4,47.4 31.2,51.6 31.4,57.2C32.6,57.6 34.2,57.2 35.4,56C36.6,55.2 37.4,56.6 36.8,58C35.6,60.4 33.6,61.8 31.5,62.2C31.4,65.2 30.6,67.6 28.8,69.6C27.8,70.8 26.6,70.4 26,69.2C25.2,67.8 24,67.8 23,69.4C21.8,71.4 20.2,71.6 19.2,70.2C18.2,68.8 17,69 15.6,70.4C13.8,72.2 11.4,72.6 9.4,71.6C12.4,70 13.8,66.6 13.9,62.4C11.8,62.4 9.8,61.2 8.8,59.2C8.2,57.8 9.2,56.6 10.4,57.4C11.6,58.2 12.8,58.4 14,58C13.8,51.8 16.8,47.4 22.6,47.4Z", white)
    a.shape("M14,58C13.8,51.8 16.8,47.4 22.6,47.4C19,49.6 17.4,53.6 17.6,59.4C17.8,65 16.2,69.4 9.4,71.6C12.4,70 13.8,66.6 13.9,62.4C11.8,62.4 9.8,61.2 8.8,59.2C8.2,57.8 9.2,56.6 10.4,57.4C11.6,58.2 12.8,58.4 14,58Z", shade)
    # the face
    for x in (22.0, 27.4): a.shape(disc(x, 54.6, 1.15, 1.75), ink)
    for x in (22.4, 27.8): a.shape(disc(x, 53.9, .38, .5), white)
    a.shape(disc(24.9, 59.0, 1.25, 1.65), ink)
    for x in (20.2, 29.3): a.shape(disc(x, 57.6, 1.15, .7), "#f6b98a")
    marks(a, spec, orange, orange, white, "#eef3ea", "#1f332d")
    return a, tops("#5d8071", ink, "#1f332d", "#5d8071"), ((.86, .95, .9), (1.45, 1.52, 1.42), (.18, .25, .22), (.38, .48, .43))


def football(cx, cy, r, turn):
    """a football's dark patches and seams, as seen from the front: (patches, seams)"""
    g = (1 + 5 ** .5) / 2
    ico = [p for a in (1, -1) for b in (g, -g) for p in ((0, a, b), (a, b, 0), (b, 0, a))]
    n = math.hypot(1, g)
    ico = [tuple(c / n for c in p) for p in ico]
    def rot(p):
        x, y, z = p
        for (i, t) in ((0, turn[0]), (1, turn[1]), (2, turn[2])):
            c, s = math.cos(t), math.sin(t)
            if i == 0: y, z = y * c - z * s, y * s + z * c
            elif i == 1: x, z = x * c + z * s, -x * s + z * c
            else: x, y = x * c - y * s, x * s + y * c
        return x, y, z
    ico = [rot(p) for p in ico]
    near = lambda p, q: p is not q and math.dist(p, q) < 1.1
    ball = lambda p, q, t: tuple(c / math.hypot(*w) for w in [[a + (b - a) * t for a, b in zip(p, q)]] for c in w)
    flat = lambda p: (cx + r * p[0], cy + r * p[1])
    def arc(p, q, k=8):
        return [ball(p, q, i / k) for i in range(k + 1)]
    patches, seams = [], []
    for p in ico:
        ring = [ball(p, q, 1 / 3) for q in ico if near(p, q)]
        u = ring[0]
        ex = [a - b * sum(c * d for c, d in zip(u, p)) for a, b in zip(u, p)]
        ey = (p[1] * ex[2] - p[2] * ex[1], p[2] * ex[0] - p[0] * ex[2], p[0] * ex[1] - p[1] * ex[0])
        ring.sort(key=lambda v: math.atan2(sum(a * b for a, b in zip(v, ey)), sum(a * b for a, b in zip(v, ex))))
        edge = [w for a, b in zip(ring, ring[1:] + ring[:1]) for w in arc(a, b)[:-1]]
        if any(w[2] > 0 for w in edge):      # the far part of a patch on the rim lies on the rim
            rim = lambda w: w if w[2] > 0 else (w[0] / math.hypot(w[0], w[1]), w[1] / math.hypot(w[0], w[1]), 0)
            patches.append(poly([flat(rim(w)) for w in edge]))
        for q in ico:
            if near(p, q) and p < q:
                line = [w for w in arc(ball(p, q, 1 / 3), ball(p, q, 2 / 3)) if w[2] > 0]
                if len(line) > 1: seams.append(poly([flat(w) for w in line], False))
    return patches, seams


def stade(spec):
    """football: one ball on a mown pitch"""
    a, ink, white, yellow = Art(), "#22312a", "#fbfbf6", "#ffd23f"
    a.shape(rect(0, 0, W, H), "#5c9a55")
    for k in range(0, 12, 2): a.shape(rect(0, k * 9.2, W, 9.2), "#64a35c")
    cx, cy, r = 24, 57.6, 10.2
    a.shape(disc(cx + .9, cy + 1.5, r), "#4a8346")
    a.shape(disc(cx, cy, r), white)
    a.defs.append(f'<clipPath id="ball"><path d="{disc(cx, cy, r)}"/></clipPath>')
    clip = 'clip-path="url(#ball)"'
    a.shape(f"M{cx - r},{cy - r}h{2 * r}v{2 * r}h{-2 * r}ZM{cx - r * 1.18},{cy - r * .2}a{r},{r} 0 1 0 {2 * r},0a{r},{r} 0 1 0 {-2 * r},0Z", "#dfe6dc", more=clip + ' fill-rule="evenodd"')
    patches, seams = football(cx, cy, r * .985, (.42, .3, .2))
    for d in seams: a.shape(d, "none", ink, .3, more=clip)
    for d in patches: a.shape(d, ink, more=clip)
    marks(a, spec, yellow, yellow, white, white, "#3a6b3a")
    return a, tops("#3f7743", ink, "#3a6b3a", "#3f7743"), ((.82, .93, .98), (1.5, 1.55, 1.45), (.22, .32, .2), (.45, .55, .42))


def escargot(spec):
    """a snail crossing a terracotta tile"""
    a, ink, cream, shell, leaf = Art(), "#4a2c26", "#fbf1de", "#f0c98f", "#8fbf6a"
    a.shape(rect(0, 0, W, H), "#cf7a54")
    put = "translate(1.6 9) scale(.9)"
    snail = "M36.6,65.6C34.6,64.9 33.2,63.4 32.2,61.5L16.4,59.6C14.9,58.6 15.1,55.6 14.9,53.2C14.7,50.7 13.2,49.5 11.6,49.7C9.7,50 9,51.6 9.3,53.6C9.7,56.6 9.6,59.2 10.6,61.8C11.7,64.6 13.8,65.8 16.6,65.8Z"
    a.shape("M36.6,66.3H16.6C13,66.3 11,64.8 10,62C18,64.6 28,65 36.6,66.3Z", "#b9633f", tf=put)
    a.shape(snail, cream, tf=put)
    for d in ("M10.6,50.3C10.2,48.4 9.2,46.9 8,45.8", "M12.4,49.9C12.6,48 13.2,46.4 14.2,45.1"): a.shape(d, "none", cream, .7, tf=put, more='stroke-linecap="round"')
    for x, y in ((7.8, 45.5), (14.4, 44.8)): a.shape(disc(x, y, .75), ink, tf=put)
    a.shape("M9.7,55.2C10.4,55.8 11.2,55.8 11.9,55.3", "none", ink, .3, tf=put, more='stroke-linecap="round"')
    cx, cy, r = 24.4, 54.6, 8.8
    a.shape(disc(cx, cy, r), shell, tf=put)
    pts = []
    for i in range(141):
        t = i / 140
        w = math.radians(100 + 360 * 2.6 * t)
        k = r * (1 - t) ** .85 * .985
        pts.append(f"{cx + k * math.cos(w):.2f},{cy + k * math.sin(w):.2f}")
    a.shape("M" + "L".join(pts), "none", ink, .75, tf=put, more='stroke-linecap="round" stroke-linejoin="round"')
    marks(a, spec, leaf, leaf, cream, cream, "#8a4a33")
    return a, tops("#9c5238", ink, "#8a4a33", "#9c5238"), ((.98, .9, .82), (1.55, 1.48, 1.38), (.42, .26, .18), (.62, .46, .36))


def volcan(spec):
    """a volcano letting off steam"""
    a, ink, cream, lava, rock = Art(), "#3a2a2c", "#f7ead6", "#ff7f45", "#7a5a58"
    a.shape(rect(0, 0, W, H), "#433c42")
    # steam: round puffs that drift to the right
    for x, y, r in ((24.4, 51, 1.7), (26.2, 49.2, 2.2), (29, 48.6, 1.9), (31.2, 49.5, 1.2)): a.shape(disc(x, y, r), cream)
    left = "M9.5,69.5C15,67.4 18.6,61.5 20.9,53.4"
    a.shape(left + "Q24,55 27.1,53.4C29.4,61.5 33,67.4 38.5,69.5Z", rock)
    a.shape("M27.1,53.4C29.4,61.5 33,67.4 38.5,69.5H29.5C27.6,65 26.2,60 25.4,54Z", "#634846")
    # lava: over the lip and down in three tongues
    a.shape("M20.9,53.4Q24,51.6 27.1,53.4C27.5,55 28,56.6 28.6,58.2A1,1 0 0 1 26.8,59C26.3,57.8 25.6,57.7 25.5,59L25.9,64.4A1.25,1.25 0 0 1 23.4,64.6L23,59.6C22.9,58.2 22,58.3 21.7,59.4L21,61.6A.95,.95 0 0 1 19.2,61C19.9,58.6 20.4,56 20.9,53.4Z", lava)
    a.shape("M21.9,53.5Q24,52.5 26.1,53.5Q24,54.5 21.9,53.5Z", "#ffd9a0")
    for x, y, r in ((19.6, 50.4, .6), (17.6, 53, .45)): a.shape(disc(x, y, r), lava)
    marks(a, spec, lava, lava, cream, cream, "#2b262b")
    # the cone on the board is a volcano too: rock, with lava down the sides of its crater
    top, (sx, sy) = tops("#2f292f", ink, "#2b262b", "#2f292f"), spec["scoop"]["p"]
    for b in spec["blocks"]:
        if all(math.dist(p, (sx, sy)) < 13 for p in b["pts"]):
            top.shape(poly([(x, H - y) for x, y in b["pts"]]), rock, rock, .8)
            lip = sorted(b["pts"], key=lambda p: -p[1])[0]
            near = min((p for p in b["pts"] if p[1] > sy - .8), key=lambda p: abs(p[0] - sx))
            top.shape(poly([(near[0], H - near[1] + 2.4), (near[0], H - near[1]), (lip[0], H - lip[1] - .6), (lip[0] + (lip[0] - near[0]) * .9, H - lip[1] + .6), (lip[0] + (lip[0] - near[0]) * .2, H - lip[1] + 2.6)]), lava, lava, .5)
    return a, top, ((.9, .84, .84), (1.55, 1.45, 1.35), (.24, .2, .22), (.5, .42, .42))


def papillon(spec):
    """a butterfly with its wings open"""
    a, ink, cream, yellow, coral = Art(), "#1f2a55", "#fbf4e4", "#ffc53d", "#ff8a5c"
    a.shape(rect(0, 0, W, H), "#4866c0")
    up = "M24,56.4C26,51 31,45.6 36.4,45.4C40.2,45.4 40.6,49.4 39,53C37.2,57 31,59.4 24.4,59Z"
    low = "M24.4,58.6C29,58.8 34,60 35.2,62.8C36.4,66 33.6,69.6 30.4,69C27,68.2 24.8,63.4 24,60.4Z"
    spot = "M27.4,55.2C29.2,51.8 32.4,48.8 35.4,48.4C37.6,48.4 37.4,50.8 36.4,52.8C35,55.2 31.4,56.6 27.4,55.2Z"
    for tf in ("translate(3.6 11) scale(.85)", "translate(44.4 11) scale(-.85 .85)"):
        a.shape(low, coral, tf=tf)
        a.shape(up, yellow, tf=tf)
        a.shape(spot, cream, tf=tf)
        a.shape(disc(31, 64.6, 1.7), cream, tf=tf)
        a.shape("M24.2,53.4C24.6,51 25.8,49.2 27.6,48.4", "none", ink, .45, tf=tf)
        a.shape(disc(27.7, 48.3, .5), ink, tf=tf)
    a.shape("M24,52.6C25.3,52.6 25.6,54 25.2,55.4C25.6,58.6 25,63 24,65.6C23,63 22.4,58.6 22.8,55.4C22.4,54 22.7,52.6 24,52.6Z", ink, tf="translate(3.6 11) scale(.85)")
    marks(a, spec, yellow, yellow, cream, cream, "#2b3f86")
    return a, tops("#30478f", ink, "#2b3f86", "#30478f"), ((.86, .9, 1), (1.5, 1.5, 1.48), (.22, .28, .5), (.42, .5, .72))


def tournesol(spec):
    """a sunflower whose heart is the turning disc, and a bee on its way to it"""
    a, ink, cream, yellow, deep, orange = Art(), "#4a2c1c", "#fbf3dc", "#ffc62e", "#f2a81f", "#f0762b"
    a.shape(rect(0, 0, W, H), "#8b9142")
    (x, y), r = spec["disc"]["c"], spec["disc"]["r"]
    a.shape(disc(x, H - y, r + .9), yellow)
    for n0, inner, outer, w, c in ((.5, r - .5, 13.2, 2.1, deep), (0, r - .5, 11.6, 1.9, yellow)):
        for k in range(15):
            m = inner + (outer - inner) * .55
            a.shape(f"M0,{-inner}C{-w},{-inner - 1} {-w * 1.25},{-m} 0,{-outer}C{w * 1.25},{-m} {w},{-inner - 1} 0,{-inner}Z", c,
                    tf=f"translate({x} {H - y}) rotate({(k + n0) * 24})")
    bee = "translate(22.6 53.2) rotate(24) scale(1.12)"
    for tf in (" rotate(-32)", " rotate(18)"): a.shape("M0,-1.6C-3.6,-4.4 -3.2,-8.8 0,-9C3.2,-8.8 3.6,-4.4 0,-1.6Z", cream, tf=bee + tf)
    a.shape(disc(5.0, .2, 1.75), ink, tf=bee)
    body = disc(0, 0, 5.0, 3.1)
    a.defs.append(f'<clipPath id="bee"><path d="{body}"/></clipPath>')
    a.body.append(f'<g transform="{bee}"><g clip-path="url(#bee)"><path d="{rect(-6, -4, 12, 8)}" fill="{yellow}"/>' + "".join(f'<path d="{rect(q, -4, 1.45, 8)}" fill="{ink}"/>' for q in (-3.7, -.9, 1.9)) + "</g></g>")
    a.shape("M5.9,-1.1C6.4,-2.3 7.2,-2.9 8.1,-3M6.3,-.8C7,-1.5 7.9,-1.8 8.8,-1.6", "none", ink, .32, tf=bee)
    a.shape(disc(5.6, -.2, .36), cream, tf=bee)
    marks(a, spec, yellow, yellow, cream, cream, "#50571f")
    return a, tops("#5c6a2a", ink, "#50571f", "#5c6a2a"), ((.96, .95, .84), (1.5, 1.49, 1.42), (.38, .38, .22), (.66, .66, .42))


def paquebot(spec):
    """an anchor; the ship itself is the block in the middle, its deck painted on top"""
    a, navy, cream, red = Art(), "#26344a", "#fbf6ea", "#d8432f"
    a.shape(rect(0, 0, W, H), "#b3bcc2")
    tf = "translate(24 59.6) rotate(14) scale(.84)"
    a.shape(disc(0, -9.3, 1.75), "none", navy, 1.15, tf=tf)
    a.shape("M-4.3,-6.2H4.3", "none", navy, 1.5, tf=tf)
    a.shape("M-.85,-7.6H.85L1.15,7.6H-1.15Z", navy, tf=tf)
    a.shape("M-8.6,1.6C-8.2,7.4 -4.2,10.2 0,11.4C4.2,10.2 8.2,7.4 8.6,1.6L6.6,3.2C5.8,6.2 3.4,7.9 0,8.4C-3.4,7.9 -5.8,6.2 -6.6,3.2Z", navy, tf=tf)
    for m in (1, -1): a.shape("M8.9,-.9L10.4,4.6L5.4,3.5Z", navy, navy, .5, tf=tf + f" scale({m} 1)")
    marks(a, spec, red, red, cream, navy, "#26344a")
    top = tops("#33445e", navy, "#26344a", "#33445e")
    # the ship from above: a teak deck that follows the hull, a white house on it, two funnels
    deck = [(24, 62.3), (16.0, 69.5), (16.0, 78.0), (20.8, 80.5), (24, 80.9), (28.4, 79.4), (30.9, 75.6), (32.0, 69.5)]
    top.shape(poly([(x, H - y) for x, y in deck]), "#e3c08f", "#e3c08f", .5)
    top.shape(poly([(21.3, H - 79.6), (21.3, H - 73.2), (26.7, H - 73.2), (26.7, H - 79.6)]), cream, cream, 1.6)
    for y in (78.4, 74.6):
        top.shape(disc(24, H - y, 1.35, 1.7), red)
        top.shape(disc(24, H - y, .8, 1.1), navy)
    return a, top, ((.9, .93, .96), (1.5, 1.5, 1.48), (.3, .34, .4), (.6, .64, .68))


def renard(spec):
    """a fox's head; the three slim blocks are fir trees seen in layers, the tallest one has the den at its foot"""
    a, ink, cream, fox, deep = Art(), "#26402f", "#fbf8ee", "#e8743a", "#c9582a"
    a.shape(rect(0, 0, W, H), "#b8c2a0")
    for m in (1, -1):
        tf = f"translate(24 61.7) scale({m * .82} .82)"
        a.shape("M1.2,-5.4L8.6,-12.6L9.6,-1.2Z", fox, fox, .9, tf=tf)                   # ear
        a.shape("M4.0,-5.2L7.7,-9.3L8.2,-3.4Z", ink, ink, .5, tf=tf)
        a.shape("M0,-6.2L6.2,-4.9L9.8,-.6L5.6,5.4L0,9.6Z", fox, fox, .9, tf=tf)          # half a face
        a.shape("M9.9,-.5L5.6,5.5L0,9.7L-.6,9.3L-.6,4.6L0,4.6C2.6,3.9 4.0,.2 9.9,-.5Z", cream, cream, .8, tf=tf)
        a.shape(disc(3.9, -.2, .72, .95), ink, tf=tf)
    a.shape("M22.8,68.5H25.2L24,70.2Z", ink, ink, .8)
    marks(a, spec, fox, fox, cream, ink, "#2f4a3a")
    top = tops("#3f6149", ink, "#2f4a3a", "#3f6149")
    for b in spec["blocks"]:
        xs, ys = [p[0] for p in b["pts"]], [p[1] for p in b["pts"]]
        if not (b["name"].startswith("fir") or b["name"] == "den"):
            continue
        cx, y0, h = (min(xs) + max(xs)) / 2, min(ys), max(ys) - min(ys)
        for k, c in enumerate(("#2f4a3a", "#55805f", "#2f4a3a", "#55805f", "#2f4a3a")):     # five layers of branches
            lo, hw = y0 + h * k / 5 - .3, (max(xs) - min(xs)) * .62 * (1 - k / 6.5)
            top.shape(poly([(cx - hw, H - lo + 1.1), (cx, H - lo - h * .4), (cx + hw, H - lo + 1.1), (cx, H - lo - .7)]), c)
    return a, top, ((.95, .97, .9), (1.5, 1.5, 1.45), (.34, .4, .32), (.62, .68, .52))


def rapide(spec):
    """a steam locomotive head on, sleepers in the tunnel, snow on the mountain"""
    a, ink, cream, red, brass = Art(), "#2c2022", "#f7ead6", "#e8502f", "#f0b350"
    a.shape(rect(0, 0, W, H), "#80594a")
    th = math.radians(87)
    for k in range(9):                                                                  # sleepers
        x, y = 27.1 + math.cos(th) * (1.2 + 1.75 * k), 64.5 + math.sin(th) * (1.2 + 1.75 * k)
        a.shape(rect(-1.5, -.28, 3.0, .56), "#694638", tf=f"translate({x:.2f},{H - y:.2f}) rotate(3)")
    tf = "translate(24 59.3) scale(.84)"
    for x, y, r in ((1.2, -12.7, 1.3), (-.8, -14.0, 1.8), (-3.6, -14.5, 1.5), (-5.8, -14.1, 1.0)): a.shape(disc(x, y, r), cream, tf=tf)
    a.shape("M-1.5,-7.4L-2.0,-10.8H2.0L1.5,-7.4Z", ink, ink, .5, tf=tf)                # chimney
    a.shape(disc(0, -1.2, 7.0), ink, tf=tf)
    a.shape(disc(0, -1.2, 5.6), red, tf=tf)
    a.shape(disc(0, -1.2, 4.7), ink, tf=tf)
    a.shape(disc(0, -1.2, 1.9), brass, tf=tf)                                           # the lamp
    a.shape(disc(0, -1.2, 1.25), cream, tf=tf)
    a.shape("M-8.2,5.0H8.2V7.8H-8.2Z", red, red, .8, tf=tf)                             # buffer beam
    for m in (1, -1):
        a.shape(disc(m * 5.7, 6.4, 1.75), ink, tf=tf)
        a.shape(disc(m * 5.7, 6.4, .95), cream, tf=tf)
    a.shape("M-6.6,9.1H6.6L4.6,12.2H-4.6Z", ink, ink, .6, tf=tf)                        # the plough
    marks(a, spec, red, red, cream, cream, "#4a322b")
    top = tops("#4a322b", ink, "#4a322b", "#563b33")
    for b in spec["blocks"]:                                                            # snow on the two rocks beside the tunnel
        xs, ys = [p[0] for p in b["pts"]], [p[1] for p in b["pts"]]
        if min(xs) < 7 or max(xs) > 34: continue
        x0, x1, y = min(xs) - 1, max(xs) + 1, max(ys) - (4.6 if max(xs) < 27 else 5.4)
        n = max(2, round((x1 - x0) / 2.6)); z = [(x0 + (x1 - x0) * k / n, H - y + (1.0 if k % 2 else -.7)) for k in range(n + 1)]
        top.shape(poly([(x0, 0), *z, (x1, 0)]), cream)
    return a, top, ((.95, .88, .82), (1.55, 1.45, 1.35), (.3, .23, .2), (.6, .47, .4))


def hippodrome(spec):
    """a race horse's head; the floor lane is the track, with the infield in its middle"""
    a, ink, cream, gold = Art(), "#222b49", "#fff6e8", "#ffc53d"
    a.shape(rect(0, 0, W, H), "#dc8a78")
    x0, x1, yc, yb = 16.6, 32.0, 72.4, 63.5                                             # the track's surface
    a.shape(f"M{x0},{H - yb}V{H - yc}A7.7,7.7 0 0 1 {x1},{H - yc}V{H - yb}Z", "#e8a592")
    tf = "translate(24.8 58.4) scale(.95)"
    a.shape("M1.6,-10.2L3.9,-6.9C7.9,-4.6 9.9,1.4 10.2,9.4H-.9C.1,5.6 -.6,3.2 -2.0,1.9C-3.6,2.6 -4.9,3.5 -6.1,5.0C-7.3,6.2 -9.4,5.7 -9.8,3.9C-10.1,2.5 -9.3,1.1 -8.2,-.7C-6.5,-3.7 -4.3,-6.4 -.6,-7.5Z", ink, ink, .6, tf=tf)
    a.shape("M3.3,-7.6C5.4,-8.0 6.6,-6.6 6.7,-5.2C8.5,-5.0 9.4,-3.2 9.1,-1.8C10.8,-1.2 11.3,.8 10.8,2.2C12.3,3.0 12.5,5.2 11.7,6.4C12.7,7.4 12.5,8.8 12.1,9.5H9.2C9.1,2.6 7.3,-3.4 3.0,-6.6Z", cream, tf=tf)          # mane
    a.shape("M-8.9,.4L-5.0,3.9", "none", gold, 1.0, tf=tf)                              # bridle
    a.shape("M-1.2,-7.2L1.6,-1.2L-2.0,1.9", "none", gold, 1.0, tf=tf)
    a.shape("M-6.9,2.2L1.6,-1.2", "none", gold, .9, tf=tf)
    a.shape(disc(-2.9, -3.3, .8), cream, tf=tf)
    a.shape(disc(-8.5, 3.2, .42), cream, tf=tf)
    marks(a, spec, ink, gold, cream, ink, "#2a3557")
    return a, tops("#2a3557", ink, "#2a3557", "#34406a"), ((.92, .87, .85), (1.38, 1.36, 1.34), (.34, .26, .26), (.64, .52, .5))


def piano(spec):
    """a black cat that listens, two notes; the block behind the seven targets is a keyboard"""
    a, ink, cream, amber = Art(), "#211b33", "#fbf6ee", "#ffc04d"
    a.shape(rect(0, 0, W, H), "#8a7cc6")
    tf = "translate(22.6 58.6) scale(.92)"
    a.shape("M4.6,9.2C9.4,9.4 12.0,6.6 11.0,3.4C10.4,1.4 8.0,1.6 8.0,3.4C8.0,4.6 9.2,4.8 9.4,4.0", "none", ink, 1.5, tf=tf)     # tail
    a.shape("M-5.9,9.9C-6.6,4.0 -4.4,-.6 0,-.6C4.4,-.6 6.6,4.0 5.9,9.9Z", ink, ink, .6, tf=tf)
    a.shape("M-5.6,-4.4L-5.2,-11.0L-1.8,-8.6H1.8L5.2,-11.0L5.6,-4.4C5.6,-1.6 3.2,.2 0,.2C-3.2,.2 -5.6,-1.6 -5.6,-4.4Z", ink, ink, .8, tf=tf)
    for m in (1, -1):
        a.shape("M1.1,-4.5C1.6,-5.9 3.6,-6.1 4.3,-5.0C3.8,-3.6 1.9,-3.4 1.1,-4.5Z", amber, tf=tf + f" scale({m} 1)")
        a.shape(disc(m * 2.7, -4.8, .38, .78), ink, tf=tf)
        a.shape("M.2,1.5L2.9,.1V3.1Z", amber, amber, .4, tf=tf + f" scale({m} 1)")           # bow tie
    a.shape("M-.55,-2.5H.55L0,-1.8Z", cream, cream, .3, tf=tf)
    tf = "translate(35.6 53.2) rotate(8)"                                                  # two notes, beamed
    a.shape(disc(-2.1, 3.2, 1.35, 1.0), cream, tf=tf)
    a.shape(disc(2.3, 2.6, 1.35, 1.0), cream, tf=tf)
    a.shape("M-1.3,3.0V-3.2L3.1,-3.8V2.4", "none", cream, .62, tf=tf)
    a.shape("M-1.3,-3.2L3.1,-3.8V-2.5L-1.3,-1.9Z", cream, cream, .3, tf=tf)
    marks(a, spec, amber, amber, cream, ink, "#2a2342")
    top = tops("#2a2342", ink, "#2a2342", "#352c52")
    bk = spec["banks"][0]                                                                  # the keys go on behind the targets
    (cx, cy), (nx, ny), n, w = bk["c"], bk["n"], bk["count"], bk["w"]
    k_ = lambda u, v: (cx - ny * u - nx * v, H - (cy + nx * u - ny * v))
    top.shape(poly([k_(-n * w / 2, 0), k_(n * w / 2, 0), k_(n * w / 2, 3.0), k_(-n * w / 2, 3.0)]), cream)
    sg = 1 if k_(1, 0)[0] > k_(0, 0)[0] else -1                                            # left to right
    for i in range(1, n):
        u = sg * (i - n / 2) * w
        top.shape(poly([k_(u - .05, 0), k_(u + .05, 0), k_(u + .05, 3.0), k_(u - .05, 3.0)]), ink)
        if i != 3:
            top.shape(poly([k_(u - .5, 1.15), k_(u + .5, 1.15), k_(u + .5, 3.1), k_(u - .5, 3.1)]), ink)
    return a, top, ((.88, .87, .95), (1.42, 1.4, 1.42), (.3, .28, .4), (.58, .55, .7))


def bowling(spec):
    """a bowling ball on its way, a pin lying down; the ten pins stand on maple"""
    a, ink, cream, red, maple = Art(), "#1d3349", "#fbf4e4", "#dc3f33", "#f0d3a0"
    a.shape(rect(0, 0, W, H), "#6cc0ba")
    px, py = [p[0] for p in spec["pins"]], [p[1] for p in spec["pins"]]                  # the deck follows the triangle
    a.shape(poly([(min(px) - .4, H - max(py) - .6), (max(px) + .4, H - max(py) - .6), (px[0], H - min(py) + .8)]), maple, maple, 3.4)
    for x, y, r, c in ((11.6, 55.6, 1.5, "#8dd0ca"), (9.4, 58.6, 1.1, "#8dd0ca"), (11.0, 61.9, 1.5, "#8dd0ca")):              # the wind behind it
        a.shape(rect(x - 2.4 * r, y - .45, 4.8 * r * .8, .9), c, c, .5)
    a.shape(disc(21.4, 58.8, 7.6), ink)
    a.shape("M16.0,56.2A6.1,6.1 0 0 1 20.2,52.9", "none", "#47688a", 1.0)
    for x, y, r in ((21.6, 55.4, 1.05), (24.9, 56.2, 1.05), (22.6, 58.9, 1.25)): a.shape(disc(x, y, r), "#6cc0ba")
    tf = "translate(35.0 60.0) rotate(58)"                                               # a pin knocked over
    a.shape("M-1.5,6.6C-3.0,3.4 -2.9,.8 -1.5,-1.8C-.9,-3.0 -1.1,-3.6 -1.3,-4.6C-1.6,-7.4 1.6,-7.4 1.3,-4.6C1.1,-3.6 .9,-3.0 1.5,-1.8C2.9,.8 3.0,3.4 1.5,6.6Z", cream, cream, .5, tf=tf)
    for y, w in ((-3.1, 1.05), (-1.9, 1.5)): a.shape(rect(-w, y, 2 * w, .62), red, tf=tf)
    marks(a, spec, red, red, cream, ink, "#24405a")
    return a, tops("#24405a", ink, "#24405a", "#2f5070"), ((.86, .95, .95), (1.45, 1.45, 1.42), (.26, .38, .4), (.5, .66, .66))


def costaud(spec):
    """a fairground strongman showing his arms, with a big moustache"""
    a, ink, cream, red, skin, gold = Art(), "#221b3a", "#fff3e0", "#e0362f", "#f6c9a4", "#f0b53c"
    a.shape(rect(0, 0, W, H), "#c9507a")
    for s in (1, -1):
        m = lambda d, c, e="none", w=0: a.shape(d, c, e, w, tf="translate(24 0) scale(%d 1)" % s)
        m("M4.2,60.6L9.6,62.6C12.2,63.4 13.6,61.4 13.2,59.2L12.3,53.2", "none", skin, 3.9)                 # the arm, bent up
        m(disc(9.2, 60.0, 2.5), skin)                                                                          # its muscle
        m(disc(12.0, 51.9, 2.2), skin)                                                                         # the fist
        m(rect(10.7, 54.3, 3.6, 1.1), ink)                                                                     # a leather wrist band
    a.shape("M17.6,60.2C19.8,58.4 28.2,58.4 30.4,60.2L30.0,70.2C28,71.4 20,71.4 18.0,70.2Z", cream)        # the striped shirt
    for y in (61.4, 64.2, 67.0): a.shape(rect(18.0, y, 12.0, 1.35), red)
    a.shape(rect(18.0, 69.3, 12.0, 2.3), ink); a.shape(rect(22.6, 69.1, 2.8, 2.7), gold)
    a.shape(rect(21.9, 55.0, 4.2, 5.2), skin)
    for x in (19.6, 28.4): a.shape(disc(x, 52.6, 1.15), skin)
    a.shape(disc(24, 52.2, 4.5), skin)
    for x in (22.2, 25.8): a.shape(disc(x, 51.6, .48), ink)
    for s in (1, -1):                                                                                          # the moustache
        a.shape("M0,53.6C1.5,52.7 2.9,53.4 3.6,54.6C4.5,55.7 6.2,55.0 5.9,53.4C7.4,55.6 5.2,57.9 2.9,57.0C1.5,56.5 .7,55.6 0,55.3Z", ink, tf="translate(24 0) scale(%d 1)" % s)
    marks(a, spec, gold, gold, cream, cream, ink)
    return a, tops("#2b2347", ink, "#2b2347", "#3d3362"), ((.96, .92, .93), (1.45, 1.42, 1.4), (.4, .25, .31), (.66, .5, .55))


def gruyere(spec):
    """a slice of cheese under the four holes, and the mouse that wants it"""
    a, ink, cream, grey, pink, cheese, rind = Art(), "#1f2547", "#fff6e0", "#e6e2ee", "#f4a3ab", "#ffdf7a", "#eeb03c"
    a.shape(rect(0, 0, W, H), "#8c9be0")
    Y = lambda y: H - y
    top = [(16.4, Y(87.6)), (33.8, Y(85.4)), (25.3, Y(66.4))]
    a.shape(poly([(x - .9, y + 2.3) for x, y in top]), rind, rind, 3.0)                                        # the cut side of the slice
    a.shape(poly(top), cheese, cheese, 3.0)
    a.shape(disc(29.8, Y(87.6), 2.1), "#8c9be0")                                                               # a bite
    for x, y, r in ((25.3, 84.8, .75), (25.5, 77.9, 1.0), (30.6, 76.2, .6), (25.2, 69.2, .8), (19.3, 79.4, .65)): a.shape(disc(x, Y(y), r), "#f6c75a")
    a.shape("M31.0,66.4C36.5,68.6 38.6,64.0 35.9,61.6C33.6,59.6 35.0,56.2 38.4,57.2", "none", pink, 1.1)        # its tail
    for s in (1, -1):
        m = lambda d, c, e="none", w=0: a.shape(d, c, e, w, tf="translate(24 0) scale(%d 1)" % s)
        m(disc(6.3, 51.6, 4.3), grey); m(disc(6.5, 51.8, 2.7), pink)                                            # an ear
    a.shape("M15.7,69.6C15.4,64.4 18.6,61.6 24,61.6C29.4,61.6 32.6,64.4 32.3,69.6Z", grey)                     # its back
    a.shape("M24,51.2C29.6,51.2 32.3,54.4 32.0,57.9C31.7,61.5 27.4,65.3 24,65.3C20.6,65.3 16.3,61.5 16.0,57.9C15.7,54.4 18.4,51.2 24,51.2Z", grey, "#cfcadd", .35)
    for s in (1, -1):
        m = lambda d, c, e="none", w=0: a.shape(d, c, e, w, tf="translate(24 0) scale(%d 1)" % s)
        m(disc(3.5, 56.6, .95), ink); m(disc(3.8, 56.2, .3), "#ffffff")
        m("M3.0,61.4L8.6,60.5M3.0,62.2L8.3,62.9", "none", ink, .22)                                              # whiskers
    a.shape(rect(23.05, 62.6, .9, 1.5), "#ffffff"); a.shape(rect(24.05, 62.6, .9, 1.5), "#ffffff")
    a.shape("M22.2,62.6Q23.2,63.2 24,62.4Q24.8,63.2 25.8,62.6", "none", ink, .35)
    a.shape(disc(24, 61.0, 1.15), pink)
    a.shape(poly([(20.6, 68.9), (27.6, 68.9), (26.9, 65.6)]), cheese, cheese, .8)                               # a crumb in its paws
    for x in (21.0, 27.4): a.shape(disc(x, 68.3, 1.15), pink)
    marks(a, spec, "#ffd35c", "#f0762a", cream, cream, ink)
    return a, tops("#2c3566", ink, "#2c3566", "#3c4780"), ((.92, .94, .98), (1.42, 1.42, 1.45), (.32, .35, .48), (.56, .6, .72))


def canard(spec):
    """a foaming bath on faint tiles; the duck that swims on it is a real one"""
    a, ink, cream, orange = Art(), "#1d3b36", "#fff8e6", "#e8682a"
    a.shape(rect(0, 0, W, H), "#b4d088")
    for k in range(0, 52, 6): a.shape(rect(k - .07, 0, .14, H), "#bfd896")
    for k in range(5, 107, 6): a.shape(rect(0, k - .07, W, .14), "#bfd896")
    (x0, y0), (x1, _) = spec["duck"]["a"], spec["duck"]["b"]
    cx, top = (x0 + x1) / 2, H - y0 + 2.6                                                                     # the tub's rim, just below the duck
    g = f"translate({cx} {top})"
    for s in (1, -1): a.shape("M7.6,11.6C10.4,11.8 10.2,15.2 7.8,15.0C6.4,14.8 6.6,13.0 6.4,11.0Z", "#e9b23c", tf=g + f" scale({s} 1)")       # its feet
    a.shape("M-11.0,0C-10.8,8.6 -7.4,13.0 -3,13.0L3,13.0C7.4,13.0 10.8,8.6 11.0,0Z", "#86c5c6", tf=g)
    a.shape("M4.2,13.0C8.0,12.2 10.8,8.0 11.0,0L9.2,0C8.8,7.4 7.2,11.4 4.2,13.0Z", "#70b2b5", tf=g)
    for x, y, r in ((-9.2, -1.0, 1.7), (-6.6, -1.6, 2.1), (-3.5, -1.1, 1.8), (-.6, -1.7, 2.2), (2.6, -1.1, 1.9), (5.6, -1.7, 2.1), (8.6, -1.0, 1.8)): a.shape(disc(x, y, r), "#ffffff", tf=g)
    a.shape(rect(-12.4, -.7, 24.8, 1.7), "#9bd3d2", "#9bd3d2", .7, tf=g)
    a.shape(rect(-12.4, 1.2, 24.8, .35), "#70b2b5", tf=g)
    a.shape("M-8.2,3.4C-7.8,6.4 -6.8,8.6 -5.4,10.0", "none", "#b5e0de", .8, tf=g)
    for x, y, r in ((13.6, 62.5, 1.5), (16.0, 58.9, 1.0), (12.2, 57.8, .8), (14.4, 55.0, 1.2), (15.9, 65.8, .8)):        # bubbles that got away
        a.shape(disc(x, y, r), "#d3e6b2", "#f4fae6", .28); a.shape(disc(x - r * .35, y - r * .35, r * .22), "#ffffff")
    marks(a, spec, orange, orange, cream, ink, "#2f5a52")
    return a, tops("#2f5a52", ink, "#2f5a52", "#3d7067"), ((.95, .97, .9), (1.42, 1.44, 1.38), (.38, .44, .33), (.62, .7, .54))


def moulin(spec):
    """blue on white like an old Dutch tile: the mill under the real sails, and tulips beside it"""
    a, ink, blue, light, white, orange = Art(), "#1f3a74", "#2f58a6", "#a9c0e4", "#f7fafc", "#e8562e"
    a.shape(rect(0, 0, W, H), "#dfe6ec")
    cx, cy = spec["mill"]["c"][0], H - spec["mill"]["c"][1]
    g = f"translate({cx} {cy})"
    a.shape("M-4.6,1.5L4.6,1.5L7.0,24.5L-7.0,24.5Z", light, tf=g)                                              # its tower
    a.shape("M1.6,1.5L4.6,1.5L7.0,24.5L2.6,24.5Z", "#8daad8", tf=g)
    a.shape("M-4.9,1.9C-4.9,-4.6 4.9,-4.6 4.9,1.9Z", "#7f9dd2", tf=g)                                               # its cap
    a.shape(rect(-6.9, 11.0, 13.8, .7), "#7397d0", tf=g)                                                 # the gallery
    for x in (-6.2, -3.7, -1.2, 1.2, 3.7, 6.2): a.shape(rect(x - .15, 9.1, .3, 2.0), "#7397d0", tf=g)
    a.shape(rect(-6.9, 8.9, 13.8, .35), "#7397d0", tf=g)
    a.shape("M-1.6,24.5L-1.6,19.8C-1.6,17.8 1.6,17.8 1.6,19.8L1.6,24.5Z", "#5f83c4", tf=g)                          # door and windows
    for x, y in ((-2.6, 14.8), (2.9, 14.8)): a.shape(rect(x - .7, y - .9, 1.4, 1.8), white, tf=g)
    base = cy + 24.5
    for x, s, c in ((34.9, .8, orange), (38.6, 1.05, "#7f9dd2")):                              # tulips
        t = f"translate({x} {base}) scale({s})"
        a.shape("M0,0L0,-8", "none", "#7f9dd2", .55, tf=t)
        a.shape("M0,0C-3.2,-1.0 -3.4,-4.2 -2.9,-6.0C-1.2,-4.6 -.2,-2.6 0,0Z", light, tf=t); a.shape("M0,0C2.8,-1.0 3.0,-3.4 2.6,-5.0C1.0,-3.8 .2,-2.2 0,0Z", light, tf=t)
        a.shape("M0,-7.6C-2.9,-7.6 -2.9,-10.6 -2.3,-13.0L-1.0,-11.2L0,-13.4L1.0,-11.2L2.3,-13.0C2.9,-10.6 2.9,-7.6 0,-7.6Z", c, tf=t)
    marks(a, spec, orange, orange, white, ink, "#2f58a6")
    return a, tops("#2f58a6", ink, "#2f58a6", "#4470c0"), ((.94, .97, 1.0), (1.36, 1.38, 1.42), (.42, .45, .5), (.68, .72, .8))


def taupe(spec):
    """a kitchen garden in spring: one fat carrot, and the earth round the holes the moles come out of"""
    a, ink, soil, hole, orange, leaf, cream = Art(), "#3b2a24", "#a98560", "#4a352c", "#e2581c", "#6f9a45", "#fffaf0"
    a.shape(rect(0, 0, W, H), "#cbd077")
    import random
    rnd = random.Random(4)
    for x, y in spec["moles"]:
        y = H - y
        for k in range(15):                                                                                    # clods thrown up round the hole
            t = math.tau * k / 15 + rnd.uniform(-.12, .12); r = rnd.uniform(.62, .9)
            a.shape(disc(x + math.cos(t) * 2.45, y + math.sin(t) * 2.45, r), soil if k % 3 else "#bd9a74")
        a.shape(disc(x, y, 2.5), soil); a.shape(disc(x, y, 1.95), hole); a.shape(disc(x, y + .25, 1.6), "#38271f")
    t = "translate(22.5 62.5) rotate(34) scale(.74)"
    for d in ("M0,1C-3.8,-1.6 -6.2,-5.6 -5.4,-9.0C-2.4,-7.6 -.2,-4.0 0,1Z", "M0,1C-2.0,-3.4 -2.0,-8.6 .4,-12.0C2.6,-8.4 2.0,-3.2 0,1Z", "M0,1C3.8,-1.2 6.6,-4.4 6.4,-7.8C3.2,-7.2 .6,-3.4 0,1Z"): a.shape(d, leaf, tf=t)
    a.shape("M-4.6,2.6C-4.4,-.6 4.4,-.6 4.6,2.6C4.6,9.0 2.4,16.6 .4,21.0C.1,21.6 -.3,21.6 -.5,21.0C-2.4,16.6 -4.6,9.0 -4.6,2.6Z", orange, tf=t)
    a.shape("M1.6,.6C3.4,.8 4.5,1.5 4.6,2.6C4.6,9.0 2.4,16.6 .4,21.0C.2,21.5 0,21.6 -.1,21.5C2.2,14.0 3.0,6.0 1.6,.6Z", "#c94a14", tf=t)
    for p in ("M-4.3,5.4C-3.2,5.9 -2.0,5.9 -1.2,5.5", "M3.6,8.6C2.6,9.2 1.6,9.3 .8,9.0", "M-2.9,11.6C-2.1,12.0 -1.3,12.0 -.7,11.7"): a.shape(p, "none", "#f6a070", .42, tf=t)
    marks(a, spec, orange, orange, cream, ink, "#3f6b35")
    return a, tops("#3f6b35", ink, "#3f6b35", "#55864a"), ((.97, .96, .85), (1.42, 1.42, 1.3), (.45, .43, .28), (.72, .7, .5))


def jean(spec):
    """blue denim: the zip in the middle (its slider is real), a brass button, a pocket, orange thread"""
    a, ink, cream, thread, dark, seam, brass = Art(), "#243f5c", "#fbf3e2", "#eda04a", "#426890", "#3c6088", "#dcab48"
    a.shape(rect(0, 0, W, H), "#4d759f")
    for k in range(-107, 52, 2): a.shape(f"M{k},107L{k + 107},0", "none", "#547ca6", .28)                       # twill
    st = lambda d, w=.3: a.shape(d, "none", thread, w, more='stroke-dasharray="1.1 .75"')
    (x, y0), (_, y1) = spec["zip"]["a"], spec["zip"]["b"]
    top, bot = H - y0 - 1.4, H - y1 + 5.0
    a.shape(rect(x - 1.5, top, 3.0, bot - top), seam, seam, .5)                                                # the zip: tape and teeth
    for k in range(int((bot - top) / .62)):
        a.shape(rect(x - (.62 if k % 2 else .1), top + .2 + k * .62, .72, .36), brass)
    a.shape(rect(x - 1.0, bot - .5, 2.0, .7), brass, brass, .2)
    for r in (4.1, 4.9): st(f"M{x + r},{top + 7}L{x + r},{bot - 5}C{x + r},{bot - 1.5} {x + r - 2},{bot + .9 + (r - 4.1)} {x + .4},{bot + 1.3 + (r - 4.1)}")
    g = "translate(12.6 61.5) rotate(5)"                                                                       # a pocket
    a.shape("M-4.9,-5L4.9,-5L4.9,3.6L0,6.8L-4.9,3.6Z", dark, dark, .6, tf=g)
    for d in ("M-4.5,-3.6L4.5,-3.6", "M-4.5,-4.6L-4.5,3.35L0,6.3L4.5,3.35L4.5,-4.6"): a.shape(d, "none", thread, .3, tf=g, more='stroke-dasharray="1.1 .75"')
    for s in (-1, 1): a.shape(disc(4.6 * s, -4.7, .5), "#c9793a", tf=g)                                        # rivets
    marks(a, spec, thread, "#d5641c", cream, cream, "#2f4f73")
    top = tops("#2b4a70", ink, "#2f4f73", "#3c6088")                                                            # the block is a pair of jeans: waistband, fly, seams, hems
    ts = lambda d, w=.3: top.shape(d, "none", thread, w, more='stroke-dasharray="1.1 .75"')
    T = lambda *q: "M" + "L".join(f"{u},{H - v}" for u, v in q)
    ts(T((4.9, 81.6), (13.3, 85.1), (22.2, 81.8))); ts(T((4.7, 80.6), (13.3, 84.1), (22.3, 80.8)))
    ts(T((13.3, 84.1), (13.3, 75.0))); ts(f"M15.1,{H - 83.4}L15.1,{H - 78.6}C15.1,{H - 76.8} 14.6,{H - 76.0} 13.5,{H - 75.6}")
    ts(T((4.1, 65.2), (7.3, 65.2))); ts(T((4.1, 65.9), (7.3, 65.9)))
    top.shape(disc(13.3, H - 86.3, .75), brass)
    for d in (f"M5.0,{H - 77.4}C7.6,{H - 77.0} 9.4,{H - 78.6} 9.7,{H - 82.2}",): ts(d)
    return a, top, ((.9, .94, 1), (1.45, 1.45, 1.42), (.25, .32, .45), (.45, .54, .68))


def sushi(spec):
    """red lacquer with a pale wave pattern, and a piece of salmon sushi that is glad to see you"""
    a, ink, cream, gold, salmon = Art(), "#2c2226", "#fff4e2", "#f0a92e", "#ff8a5c"
    a.shape(rect(0, 0, W, H), "#c4473b")
    for j in range(0, 37):                                                                                     # waves, a shade apart from the lacquer
        for i in range(-1, 9):
            x, y = i * 6 + (3 if j % 2 else 0), j * 3
            for r in (2.7, 1.7, .7): a.shape(f"M{x - r},{y}A{r},{r} 0 0 1 {x + r},{y}", "none", "#bd4136", .3)
    g = "translate(24 62)"
    a.shape("M-10.4,3.6C-10.4,1.4 10.4,1.4 10.4,3.6C10.4,6.6 5.4,7.9 0,7.9C-5.4,7.9 -10.4,6.6 -10.4,3.6Z", "#8f2f29", tf=g)       # its plate
    a.shape("M-10.4,2.6C-10.4,.4 10.4,.4 10.4,2.6C10.4,5.6 5.4,6.9 0,6.9C-5.4,6.9 -10.4,5.6 -10.4,2.6Z", "#f3dfbd", tf=g)
    a.shape("M-6.9,-1.0C-7.4,2.6 -6.0,4.4 -3.4,4.5L3.4,4.5C6.0,4.4 7.4,2.6 6.9,-1.0Z", cream, tf=g)            # rice
    a.shape("M-8.2,.2C-8.6,-4.2 -4.6,-6.6 0,-6.6C4.6,-6.6 8.6,-4.2 8.2,.2C7.8,1.6 6.6,1.0 5.4,.3C2.0,-.7 -2.0,-.7 -5.4,.3C-6.6,1.0 -7.8,1.6 -8.2,.2Z", salmon, tf=g)
    for d in ("M-5.9,-3.9C-5.2,-2.9 -5.0,-1.8 -5.1,-.8", "M-2.5,-5.6C-1.9,-4.2 -1.7,-2.8 -1.8,-1.6", "M1.3,-5.8C1.9,-4.4 2.1,-2.9 2.0,-1.6", "M4.8,-4.7C5.3,-3.6 5.5,-2.4 5.3,-1.1"): a.shape(d, "none", "#ffc2a3", .55, tf=g)
    for s in (-1, 1):
        a.shape(disc(2.3 * s, 1.5, .52), ink, tf=g); a.shape(disc(2.3 * s + .17, 1.32, .16), "#ffffff", tf=g)
        a.shape(disc(3.9 * s, 2.5, .62), "#f9b9a4", tf=g)
    a.shape("M-.8,2.1C-.5,2.9 .5,2.9 .8,2.1", "none", ink, .36, tf=g)
    marks(a, spec, gold, gold, cream, cream, "#2c2226")
    return a, tops("#3a3236", ink, "#2c2226", "#4a4044"), ((1, .95, .9), (1.45, 1.42, 1.38), (.4, .2, .18), (.68, .42, .38))


def araignee(spec):
    """autumn: a web on a caramel floor (its spider is real), and leaves that have come down"""
    a, ink, cream, orange, plum = Art(), "#3b2a3f", "#fff6e6", "#d94f1e", "#4a3350"
    a.shape(rect(0, 0, W, H), "#cf9a62")
    (x, y), r = spec["web"]["c"], spec["web"]["r"]
    y = H - y
    a.shape(disc(x, y, r), "#c38d55")
    at = [math.radians(360 / 11 * k + (6 if k % 2 else -3)) for k in range(11)]
    for t in at: a.shape(f"M{x},{y}L{x + math.cos(t) * r * 1.06:.2f},{y + math.sin(t) * r * 1.06:.2f}", "none", cream, .13)
    for m in (.2, .38, .56, .74, .92):                                                                         # the threads across sag inwards
        for t0, t1 in zip(at, at[1:] + [at[0] + math.tau]):
            p, q, c = [(x + math.cos(t) * r * k, y + math.sin(t) * r * k) for t, k in ((t0, m), (t1, m), ((t0 + t1) / 2, m * .84))]
            a.shape(f"M{p[0]:.2f},{p[1]:.2f}Q{c[0]:.2f},{c[1]:.2f} {q[0]:.2f},{q[1]:.2f}", "none", cream, .13)
    for lx, ly, s, rot, c, v in ((14.2, 57.5, 1.0, 28, orange, "#b43c12"), (33.6, 62.6, 1.2, -42, "#e8902f", "#c87420"), (20.6, 68.0, .85, 100, plum, "#6a4d70"), (38.5, 51.5, .7, -100, orange, "#b43c12")):     # leaves
        t = f"translate({lx} {ly}) rotate({rot}) scale({s})"
        a.shape("M0,-5.4C1.0,-4.4 1.2,-3.6 1.1,-2.9C2.0,-3.5 3.0,-3.5 3.8,-3.1C3.5,-2.1 2.9,-1.3 2.2,-.8C3.1,-.7 3.8,-.1 4.1,.8C2.9,1.5 1.6,1.7 .5,1.5L0,2.2L-.5,1.5C-1.6,1.7 -2.9,1.5 -4.1,.8C-3.8,-.1 -3.1,-.7 -2.2,-.8C-2.9,-1.3 -3.5,-2.1 -3.8,-3.1C-3.0,-3.5 -2.0,-3.5 -1.1,-2.9C-1.2,-3.6 -1.0,-4.4 0,-5.4Z", c, tf=t)
        for d in ("M0,-4.0L0,3.8", "M0,-.2L2.3,-2.2", "M0,-.2L-2.3,-2.2", "M0,1.0L2.7,.5", "M0,1.0L-2.7,.5"): a.shape(d, "none", v, .26, tf=t)
    marks(a, spec, orange, orange, cream, ink, plum)
    return a, tops(plum, ink, plum, "#62476a"), ((.97, .93, .88), (1.42, 1.4, 1.34), (.44, .36, .34), (.7, .6, .52))


def singe(spec):
    """the jungle: big leaves a shade apart from the floor, and a parrot that watches the monkey (a real one)"""
    a, ink, cream, orange, yellow, leaf = Art(), "#143328", "#fff8e4", "#e5622a", "#ffc42e", "#4f9f79"
    a.shape(rect(0, 0, W, H), "#58ab84")
    for x, y, s, r in ((9.5, 74, 1.35, -35), (38.5, 76, 1.3, 32), (9, 50, 1.1, -70), (39.5, 53, 1.05, 62), (24, 30.5, 1.0, 8)):       # split leaves
        t = f"translate({x} {y}) rotate({r}) scale({s})"
        a.shape("M0,7C-5.6,5.6 -7.4,.8 -5.8,-4.2C-4.6,-7.2 -2.0,-8.6 0,-9.6C2.0,-8.6 4.6,-7.2 5.8,-4.2C7.4,.8 5.6,5.6 0,7Z", leaf, tf=t)
        for k in (-1, 1):
            for y0 in (-4.6, -1.4, 1.8): a.shape(f"M{6.9 * k},{y0 - .1}L{2.4 * k},{y0 + 1.5}L{6.9 * k},{y0 + 1.0}Z", "#58ab84", tf=t)
        a.shape("M0,8.6L0,-7.6", "none", "#58ab84", .32, tf=t)
    g = "translate(24 60.5)"                                                                                   # the parrot
    a.shape("M-1.9,4.6L-2.3,10.2L-.7,9.2L.2,11.2L1.1,9.1L2.5,9.9L1.9,4.6Z", "#2b6cb0", tf=g)
    a.shape("M0,-8.6C4.4,-8.6 5.6,-4.6 5.0,.6C4.6,4.6 2.6,7.0 0,7.0C-2.6,7.0 -4.6,4.6 -5.0,.6C-5.6,-4.6 -4.4,-8.6 0,-8.6Z", orange, tf=g)
    for s in (-1, 1):
        a.shape(f"M{4.5 * s},-2.6C{7.4 * s},.4 {6.8 * s},5.4 {3.4 * s},8.0C{2.4 * s},4.6 {2.6 * s},.4 {4.5 * s},-2.6Z", yellow, tf=g)
        a.shape(f"M{4.9 * s},1.6C{6.6 * s},3.6 {5.8 * s},6.4 {3.4 * s},8.0C{3.0 * s},5.6 {3.4 * s},3.2 {4.9 * s},1.6Z", "#2b6cb0", tf=g)
        a.shape(disc(2.0 * s, -4.9, 1.45), cream, tf=g); a.shape(disc(1.8 * s, -4.8, .68), ink, tf=g); a.shape(disc(1.8 * s + .22, -5.05, .2), "#ffffff", tf=g)
    a.shape("M-1.5,-3.9C-1.2,-5.2 1.2,-5.2 1.5,-3.9C1.6,-2.2 .8,-1.0 0,-.1C-.8,-1.0 -1.6,-2.2 -1.5,-3.9Z", yellow, tf=g)
    marks(a, spec, orange, orange, cream, ink, "#1f4a3a")
    return a, tops("#1f4a3a", ink, "#1f4a3a", "#2b5f4b"), ((.95, .98, .92), (1.42, 1.43, 1.36), (.34, .44, .38), (.58, .7, .6))


def castor(spec):
    """a stream in autumn: it runs under the real dam down to the right, with a red canoe on its bank and firs a shade apart"""
    a, ink, cream, red, fir, water = Art(), "#2a2a33", "#fff6e2", "#b02a1f", "#e59a3e", "#8fd0e6"
    a.shape(rect(0, 0, W, H), "#f2a94e")
    for x, y, s in ((7.5, 70.5, .95), (40.5, 47.5, .8), (8.6, 47.5, .7), (31.5, 69.5, 1.05), (37.5, 66.5, .7)):           # firs
        t = f"translate({x} {y}) scale({s})"
        a.shape("M0,-9.5L3.0,-4.6L1.7,-4.6L4.3,-.4L2.6,-.4L5.6,4.4L.8,4.4L.8,6.6L-.8,6.6L-.8,4.4L-5.6,4.4L-2.6,-.4L-4.3,-.4L-1.7,-4.6L-3.0,-4.6Z", fir, tf=t)
    c = [(x, H - y) for x, y in spec["dam"]["stream"]]
    w = spec["dam"]["w"]
    a.shape(blob(18.6, 22.2, 7.0, 4.6, 5, .07), water)                                                               # the pond
    n, left, right = len(c), [], []
    for i, (x, y) in enumerate(c):
        q, o = c[min(i + 1, n - 1)], c[max(i - 1, 0)]
        dx, dy = q[0] - o[0], q[1] - o[1]
        l, k = math.hypot(dx, dy) or 1, w * (1 + .07 * math.sin(i * 1.3)) * max(.1, 1 - (i / (n - 1)) ** 10)
        left.append((x - dy / l * k, y + dx / l * k)); right.append((x + dy / l * k, y - dx / l * k))
    a.shape(poly(left + right[::-1]), water, water, .5)
    for x, y, r in ((18.8, 36.5, 95), (20.6, 43.2, 60), (36.3, 61.6, 52), (33.0, 57.0, 40)):                                  # ripples
        a.shape("M-1.5,0C-.9,-.6 -.5,-.6 0,0C.5,.6 .9,.6 1.5,0", "none", "#d9f1f8", .3, tf=f"translate({x} {y}) rotate({r})")
    t = "translate(16.2 59.2) rotate(-27) scale(1.0)"                                                                   # the canoe, drawn up on the bank
    a.shape("M0,-7.2C2.2,-4.6 2.6,-2.2 2.6,0C2.6,2.2 2.2,4.6 0,7.2C-2.2,4.6 -2.6,2.2 -2.6,0C-2.6,-2.2 -2.2,-4.6 0,-7.2Z", red, tf=t)
    a.shape("M0,-5.7C1.5,-3.8 1.85,-1.9 1.85,0C1.85,1.9 1.5,3.8 0,5.7C-1.5,3.8 -1.85,1.9 -1.85,0C-1.85,-1.9 -1.5,-3.8 0,-5.7Z", "#e9bd7c", tf=t)
    for y, k in ((-3, 1.5), (0, 1.9), (3, 1.5)): a.shape(rect(-k, y - .32, 2 * k, .64), red, tf=t)
    a.shape("M-.22,-4.4L.22,-4.4L.22,2.4C.95,2.9 .95,5.0 0,5.4C-.95,5.0 -.95,2.9 -.22,2.4Z", cream, tf=t + " translate(-4.1 .9) rotate(-9) scale(1)")
    marks(a, spec, red, red, cream, ink, "#2f4a3c")
    return a, tops("#2f4a3c", ink, "#2f4a3c", "#3c5b4b"), ((1.0, .96, .9), (1.45, 1.4, 1.32), (.42, .4, .38), (.68, .64, .58))


def baleine(spec):
    """the open sea: rows of round waves a shade apart, and a paper boat with a red flag in front of the real whale"""
    a, ink, cream, red, wave = Art(), "#1d3655", "#fff8e8", "#c8352b", "#9bc5d3"
    a.shape(rect(0, 0, W, H), "#a8cfdb")
    for j, y in enumerate((20, 33, 46, 59, 72)):                                                                  # waves
        for i in range(-1, 9):
            x = i * 6.5 + (3.25 if j % 2 else 0)
            a.shape(f"M{x},{y}a3.25,3.25 0 0 0 6.5,0a3.25,2.1 0 0 1 -6.5,0Z", wave)
    t = "translate(25 59.5) rotate(-5)"                                                                            # the boat
    a.shape("M-9.5,0L9.5,0L6.2,6.4L-6.2,6.4Z", cream, tf=t)
    a.shape("M0,-9.0L5.6,0L-5.6,0Z", "#ffffff", tf=t)
    a.shape("M0,-9.0L5.6,0L0,0Z", "#e8e2d2", tf=t)
    a.shape("M-9.5,0L0,0L-6.2,6.4Z", "#e8e2d2", tf=t)
    a.shape("M9.5,0L0,0L6.2,6.4Z", "#f1ecdd", tf=t)
    a.shape("M0,-8.4L0,-12.6", "none", ink, .45, tf=t)
    a.shape("M.2,-12.8L4.8,-11.3L.2,-9.8Z", red, tf=t)
    x, y = spec["whale"]["mouth"]                                                                                   # the whale's mouth, between its jaws
    a.shape(f"M{x - 2.7},{H - y - 2}h5.4v6.4c0,2.6 -5.4,2.6 -5.4,0Z", "#7d2336")
    a.shape(f"M{x - 1.5},{H - y - 2}h3v5.6c0,2.2 -3,2.2 -3,0Z", "#e8857a")
    a.shape("M-12,7.2c1.5,-1.7 3,-1.7 4.5,0s3,1.7 4.5,0s3,-1.7 4.5,0s3,1.7 4.5,0s3,-1.7 4.5,0", "none", cream, .7, tf=t)
    marks(a, spec, red, red, cream, ink, "#27476e")
    return a, tops("#27476e", ink, "#27476e", "#34588a"), ((.96, .99, 1.04), (1.4, 1.43, 1.46), (.36, .41, .46), (.6, .66, .72))


def mouton(spec):
    """a summer night: a few stars, the moon (a real block, round the hole) asleep in its nightcap under the hill where the real sheep
    walk, and one more sheep that jumps the fence"""
    a, ink, cream, pink, moon, hill_ = Art(), "#322f66", "#fbf4e4", "#ef7d8e", "#ffd97a", "#67649f"
    a.shape(rect(0, 0, W, H), "#5d5aa6")
    a.shape(blob(21.5, 17.6, 18.5, 9.5, 4, .05), "#6a67b2")                                                        # the meadow
    for x, y in ((11.5, 16), (19.6, 19.3), (29.5, 20.5), (35.5, 18), (20.2, 10.6), (28.8, 9.4)):                                 # tufts of grass
        a.shape(f"M{x - 1.1},{y}C{x - .9},{y - .9} {x - 1},{y - 1.3} {x - 1.4},{y - 1.8}M{x},{y}C{x},{y - 1.1} {x},{y - 1.7} {x + .1},{y - 2.3}M{x + 1.1},{y}C{x + .9},{y - .9} {x + 1.1},{y - 1.3} {x + 1.6},{y - 1.7}", "none", "#8683c8", .34)
    for x, y, s in ((13.2, 45.5, .5), (12, 38.5, .7), (37.0, 52.5, .7), (10.5, 52, .9), (12.8, 31.5, .55), (32.8, 30.2, .6)):   # stars
        a.shape("M0,-1.5Q.2,-.2 1.5,0Q.2,.2 0,1.5Q-.2,.2 -1.5,0Q-.2,-.2 0,-1.5Z", "#b9b6ea", tf=f"translate({x} {y}) scale({s})")
    wood = "#8f8cd0"
    for x in (21.0, 27.0): a.shape(rect(x - .55, 62.4, 1.1, 7.0), wood, wood, .3)                                         # the fence
    for y in (63.9, 66.6): a.shape(rect(18.6, y, 10.8, .95), wood, wood, .3)
    a.shape("M10.6,68.6C12.0,58.0 15.5,53.6 19.4,52.9M29.6,54.5C34.0,57.4 36.6,62.0 37.4,68.6", "none", "#b9b6ea", .36, more='stroke-dasharray=".9 1.1"')
    g = "translate(24.4 55.2) rotate(-8)"                                                                                # the sheep in the air
    for d in ("M-2.2,1.6L-4.4,4.0", "M-1.3,2.0L-2.9,4.5", "M1.6,2.0L3.2,4.3", "M2.5,1.5L4.6,3.5"): a.shape(d, "none", ink, .7, tf=g)
    for x, y, r in ((-2.5, -.2, 2.0), (-.9, -1.3, 2.1), (1.1, -1.4, 2.1), (2.5, -.1, 1.9), (.8, 1.0, 2.0), (-1.2, 1.0, 2.0)): a.shape(disc(x, y, r), cream, tf=g)
    a.shape(disc(4.5, -1.5, 1.5, 1.25), ink, tf=g); a.shape("M3.9,-2.5L2.7,-3.4L4.5,-3.3Z", ink, ink, .3, tf=g)
    a.shape(disc(5.0, -1.8, .26), cream, tf=g)
    for x, y, s in ((33.2, 46.6, .6), (34.5, 44.0, .8), (36.3, 40.9, 1.05)):                                          # zzz
        a.shape("M-1,-1L1,-1L-1,1L1,1", "none", cream, .42, tf=f"translate({x} {y}) rotate(-8) scale({s})")
    marks(a, spec, moon, moon, cream, cream, "#3d3a7c")
    top = tops("#3f6b5a", ink, "#3d3a7c", "#4c7c69")                                                          # the moon: its face, its nightcap
    mo = next(b["pts"] for b in spec["blocks"] if b.get("name") == "moon"); top.shape(poly([(x, H - y) for x, y in mo]), moon)
    g = "translate(23 40.5)"
    top.shape("M-5.9,.2q1.2,1.2 2.4,0", "none", ink, .5, tf=g); top.shape("M3.6,.2q1.2,1.2 2.4,0", "none", ink, .5, tf=g)
    for x in (-5.3, 5.4): top.shape(disc(x, 2.6, .9), "#f6b26b", tf=g)
    top.shape("M-7.4,-3.0C-6.4,-7.4 -2.6,-8.3 .2,-8.1C4.0,-8.0 6.6,-5.8 7.4,-2.8C3.2,-4.5 -3.2,-4.6 -7.4,-3.0Z", pink, tf=g)
    top.shape("M-7.2,-2.9C-3.0,-4.6 3.0,-4.5 7.2,-2.7", "none", cream, 1.1, tf=g)
    return a, top, ((.86, .88, 1), (1.5, 1.49, 1.48), (.25, .25, .48), (.46, .46, .7))


def kangourou(spec):
    """dusk in the outback: the sun goes down behind a red rock with one acacia, grass tufts a shade apart"""
    a, ink, cream, rock, sun, tuft = Art(), "#4a2636", "#fff3e2", "#b4472f", "#ffd06a", "#b97e90"
    a.shape(rect(0, 0, W, H), "#c98f9f")
    for x, y, s in ((13.5, 29.5, 1.0), (33.5, 27.5, .9), (24.5, 40.5, 1.0), (8.5, 52.5, .9), (39.5, 53.5, 1.0), (13.0, 71.5, .9), (36.0, 72.5, 1.0), (40.5, 42.5, .8)):   # tufts
        t = f"translate({x} {y}) scale({s})"
        for r in (-52, -26, 0, 26, 52): a.shape("M-.35,0Q-.2,-2.2 0,-3.2Q.2,-2.2 .35,0Z", tuft, tf=t + f" rotate({r})")
    g = "translate(24 58.5)"                                                                                      # sun, rock, acacia
    a.shape(disc(0, 0, 9.2), sun, tf=g)
    a.shape(disc(0, 0, 6.6), "#ffdf93", tf=g)
    a.shape("M-8.1,4.3C-7.4,2.2 -6.4,1.5 -5.2,1.1C-3.0,.3 2.4,.1 4.6,1.0C6.2,1.6 7.4,2.6 8.1,4.3A9.2,9.2 0 0 1 -8.1,4.3Z", rock, tf=g)
    for x, h_ in ((-4.0, 5.0), (-1.2, 5.6), (1.6, 5.5), (4.5, 4.9)): a.shape(f"M{x},2.2Q{x + .5},{h_ * .7} {x - .1},{h_}", "none", "#9a3a27", .42, tf=g)
    a.shape("M-3.9,1.2C-3.5,-.6 -3.9,-1.6 -4.9,-2.8L-4.4,-3.1C-3.7,-2.3 -3.4,-1.9 -3.2,-1.4C-3.0,-2.0 -2.5,-2.6 -1.8,-3.1L-1.4,-2.8C-2.5,-1.7 -2.8,-.5 -2.9,1.0Z", ink, tf=g)
    a.shape("M-7.4,-2.7C-7.0,-3.9 -5.6,-4.5 -4.4,-4.4C-3.4,-5.1 -1.6,-4.9 -.9,-4.1C.2,-4.0 1.0,-3.4 1.1,-2.7C-.6,-2.3 -5.4,-2.3 -7.4,-2.7Z", ink, tf=g)
    for x, y, s in ((3.6, -4.2, 1.0), (5.6, -2.3, .75)): a.shape("M-1.5,-.5Q-.7,-1.0 0,0Q.7,-1.0 1.5,-.5", "none", ink, .34, tf=f"translate({24 + x} {58.5 + y}) scale({s})")   # two birds
    marks(a, spec, "#a52f26", "#a52f26", cream, ink, "#8f3527")
    return a, tops("#a8432e", ink, "#8f3527", "#bb5238"), ((1, .95, .92), (1.45, 1.4, 1.38), (.44, .3, .36), (.68, .54, .58))


def plongeoir(spec):
    """a 1950s lido: a terrazzo terrace, the pool in front of the real diving board with its three rings, a lifebuoy"""
    a, ink, cream, red, water, deep = Art(), "#173b5e", "#fffaf0", "#d83a34", "#62bfe0", "#4bafd5"
    a.shape(rect(0, 0, W, H), "#eadfca")
    rnd = random.Random(43)
    for i in range(210):                                                                                            # terrazzo chips
        x, y, s, r = rnd.uniform(1, 47), rnd.uniform(6, 92), rnd.uniform(.35, .8), rnd.uniform(0, 360)
        a.shape("M-1,-.4L.2,-.9L1,.1L.3,.8L-.8,.6Z", ("#e3c3ae", "#cfd6cf", "#dcc99e", "#d6cbb9")[i % 4], tf=f"translate({x:.2f} {y:.2f}) rotate({r:.0f}) scale({s:.2f})")
    (ax, ay), (tx, ty) = spec["dive"]["at"], spec["dive"]["tip"]                                                     # the pool
    n_ = math.hypot(tx - ax, ty - ay); ux, uy = (tx - ax) / n_, (ty - ay) / n_
    cx, cy = tx + ux * 14, H - ty - uy * 14
    pool = lambda g: f"M{cx - 5.6 - g},{cy - 9.5}a{5.6 + g},{2.6 + g} 0 0 1 {5.6 + g},{-2.6 - g}a{5.6 + g},{2.6 + g} 0 0 1 {5.6 + g},{2.6 + g}V{cy + 8.5}a{5.6 + g},{2.6 + g} 0 0 1 {-5.6 - g},{2.6 + g}a{5.6 + g},{2.6 + g} 0 0 1 {-5.6 - g},{-2.6 - g}Z"
    a.shape(pool(.75), cream)
    a.shape(pool(0), water)
    for k, r_ in enumerate(spec["dive"]["rings"]):                                                                   # three rings, 6, 8 and 10 points
        x, y = tx + ux * r_, H - ty - uy * r_
        a.shape(disc(x, y, 2.75), (deep, "#ffc94d", red)[k]); a.shape(disc(x, y, 2.05), cream)
        six = "M.45,-1.15C-.5,-.9 -.75,-.1 -.72,.45A.72,.66 0 1 0 -.6,.1"
        eight = "M0,-.05A.56,.54 0 1 1 .01,-.05A.7,.62 0 1 1 0,-.05Z"
        ten = "M-1.1,-.75L-.6,-1.1L-.6,1.15M.65,-1.1C1.35,-1.1 1.35,1.15 .65,1.15C-.05,1.15 -.05,-1.1 .65,-1.1Z"
        a.shape((six, eight, ten)[k], "none", ink, .42, tf=f"translate({x} {y})")
    g = "translate(23.5 59) rotate(-14)"                                                                              # the lifebuoy
    for k in range(8):
        a0, a1 = math.radians(45 * k), math.radians(45 * k + 45.3)
        p = lambda r, t: f"{r * math.cos(t):.3f},{r * math.sin(t):.3f}"
        a.shape(f"M{p(8.6, a0)}A8.6,8.6 0 0 1 {p(8.6, a1)}L{p(4.5, a1)}A4.5,4.5 0 0 0 {p(4.5, a0)}Z", red if k % 2 else cream, tf=g)
    for k in range(4):                                                                                             # its rope
        a0, a1 = math.radians(90 * k + 67), math.radians(90 * k + 23 + 90)
        p = lambda r, t: f"{r * math.cos(t):.3f},{r * math.sin(t):.3f}"
        a.shape(f"M{p(8.5, a0 - .78)}Q{p(11.4, (a0 + a1) / 2 - .78)} {p(8.5, a1 - .78)}", "none", ink, .34, tf=g)
    marks(a, spec, red, red, cream, ink, "#1f5f95")
    return a, tops("#1f5f95", ink, "#1f5f95", "#2b72ad"), ((1, .99, .95), (1.44, 1.43, 1.4), (.4, .42, .48), (.66, .68, .72))


def coucou(spec):
    """a Black Forest clock: a cream face with a wooden rim and a wreath of fir, the real hands turn on it; edelweiss a shade apart"""
    a, ink, cream, red, wood, shade = Art(), "#2c2a2e", "#fbf3e0", "#d4503a", "#8a5a3c", "#427f6d"
    a.shape(rect(0, 0, W, H), "#35705f")
    for x, y, s in ((10.5, 77, .9), (36.5, 74.5, .95), (24, 76.5, .8), (24.3, 33, .9), (15.5, 21.5, .85), (41.5, 55, .8), (40.5, 27.5, .75), (8.5, 44.5, .7)):   # edelweiss
        t = f"translate({x} {y}) scale({s})"
        for r in range(0, 360, 45): a.shape("M0,-.5C1.0,-1.4 .8,-3.0 0,-3.9C-.8,-3.0 -1.0,-1.4 0,-.5Z", shade, tf=t + f" rotate({r + 10})")
        a.shape(disc(0, 0, .85), "#35705f", tf=t); a.shape(disc(0, 0, .55), shade, tf=t)
    x, y, r = spec["clock"]["face"]; y = H - y
    for k in range(24):                                                                                             # the wreath
        t = f"translate({x} {y}) rotate({15 * k}) translate(0 {-(r + .7)})"
        a.shape("M0,1.2C.9,.2 .8,-1.4 0,-2.3C-.8,-1.4 -.9,.2 0,1.2Z", "#1f4c40", tf=t + " rotate(38)")
    a.shape(disc(x, y, r), wood); a.shape(disc(x, y, r - .9), cream)
    for k in range(12):
        t = f"translate({x} {y}) rotate({30 * k}) translate(0 {-(r - 1.75)})"
        if k % 3: a.shape(disc(0, 0, .3), ink, tf=t)
    for s_, dx, dy in ((("M-1.05,-.75L-.5,-1.15L-.5,1.15", "M.15,-.55C.2,-1.35 1.35,-1.35 1.35,-.5C1.35,.1 .5,.6 .1,1.15L1.45,1.15"), 0, -1), (("M-.6,-.9C-.1,-1.4 .7,-1.1 .6,-.55C.55,-.1 .1,-.05 -.1,-.05C.3,-.05 .75,.1 .72,.6C.65,1.3 -.3,1.35 -.68,.8",), 1, 0),
                       (("M.45,-1.15C-.5,-.9 -.75,-.1 -.72,.45A.72,.66 0 1 0 -.6,.1",), 0, 1), (("M-.45,1.15C.5,.9 .75,.1 .72,-.45A.72,.66 0 1 0 .6,-.1",), -1, 0)):
        for q in s_: a.shape(q, "none", ink, .4, tf=f"translate({x + dx * (r - 2.5)} {y + dy * (r - 2.5)})")
    marks(a, spec, "#ffc53d", "#ffc53d", cream, cream, "#24564a")
    return a, tops("#b8432f", ink, "#24564a", "#cb543e"), ((.95, 1, .96), (1.46, 1.47, 1.44), (.26, .38, .36), (.5, .62, .58))


def piquenique(spec):
    """a picnic cloth in two pale blues all over the table, and a slice of watermelon"""
    a, ink, cream, red = Art(), "#33415a", "#fffaf0", "#e0453a"
    a.shape(rect(0, 0, W, H), "#dbe8f4")
    for i in range(0, 9): a.shape(rect(i * 6, 0, 3, H), "#c8dbee")
    for j in range(0, 19):
        a.shape(rect(0, j * 6, W, 3), "#c8dbee")
        for i in range(0, 9): a.shape(rect(i * 6, j * 6, 3, 3), "#b3cce6")
    g = "translate(21.5 54.5) rotate(-16)"                                                                          # the watermelon
    a.shape("M-10.4,-3.2A10.4,10.4 0 0 0 10.4,-3.2Z", "#3f8a45", tf=g)
    a.shape("M-9.3,-3.2A9.3,9.3 0 0 0 9.3,-3.2Z", "#d9efc0", tf=g)
    a.shape("M-8.5,-3.2A8.5,8.5 0 0 0 8.5,-3.2Z", "#ea5148", tf=g)
    for x, y, r in ((-5.2, -1.0, 20), (-1.9, -1.2, 5), (1.8, -1.1, -5), (5.1, -1.0, -20), (-3.4, 1.5, 16), (0, 1.8, 0), (3.4, 1.5, -16), (-1.4, 3.9, 6), (1.7, 3.8, -8)):
        a.shape("M0,-.85C.55,-.1 .5,.6 0,.7C-.5,.6 -.55,-.1 0,-.85Z", ink, tf=g + f" translate({x} {y}) rotate({r})")
    marks(a, spec, red, red, cream, ink, "#9a6233")
    return a, tops("#b07840", ink, "#9a6233", "#c08a50"), ((.98, 1, 1.02), (1.42, 1.43, 1.45), (.42, .44, .5), (.66, .68, .74))


def grenouille(spec):
    """a pond in the evening: apricot water, lily pads and one water lily"""
    a, ink, cream, red = Art(), "#2f5a48", "#fffaf0", "#c8365a"
    def ell(x, y, rx, ry): return f"M{x - rx},{y}a{rx},{ry} 0 1 0 {2 * rx},0a{rx},{ry} 0 1 0 {-2 * rx},0Z"
    a.shape(rect(0, 0, W, H), "#f7cfa4")
    for x, y, r in ((23.5, 53, 30), (23.5, 53, 22.5), (40, 14, 15), (5, 90, 13), (36, 97, 9)):                     # rings on the water, a shade apart
        a.shape(ell(x, y, r, r * .8), "#f9d8b3"); a.shape(ell(x, y, r - 2.2, (r - 2.2) * .8), "#f7cfa4")
    def pad(x, y, r, turn, c, c2):
        g = f"translate({x} {y}) rotate({turn}) scale({r})"
        a.shape("M0,0L.98,-.2A1,1 0 1 0 .98,.2Z", c, tf=g)
        for k in range(1, 8): a.shape(f"M0,0L.78,-.02L.86,0L.78,.02Z", c2, tf=g + f" rotate({k * 45})")
    pad(20.5, 54.5, 7.4, -35, "#6fae6a", "#5d9c5b"); pad(32.0, 54.4, 3.9, 120, "#82bb77", "#6fae6a"); pad(28.6, 62.4, 2.7, 20, "#82bb77", "#6fae6a")
    g = "translate(19.6 53.6) scale(1.12)"                                                                            # the water lily
    for n, r, l, c in ((9, 0, 5.0, "#f291ab"), (8, 20, 3.9, "#f8b3c5"), (6, 0, 2.7, "#fdd9e1")):
        for k in range(n): a.shape(f"M0,0C{l*.3},{-l*.35} {l*.25},{-l*.8} 0,{-l}C{-l*.25},{-l*.8} {-l*.3},{-l*.35} 0,0Z", c, tf=g + f" rotate({r + 360 / n * k})")
    a.shape(ell(0, 0, 1.05, 1.05), "#ffd24a", tf=g)
    marks(a, spec, red, red, cream, ink, "#3f7f4f")
    return a, tops("#5b9a5c", ink, "#3f7f4f", "#70ad6c"), ((1.02, 1, .96), (1.45, 1.42, 1.36), (.48, .42, .36), (.72, .66, .6))


def chat(spec):
    """a living room: oak laid in chevrons, and a ball of red wool"""
    a, ink, cream, red = Art(), "#2b3c4a", "#fffaf0", "#c93a2e"
    tones = ["#edd0a0", "#e9ca98", "#f0d6aa", "#ebcd9d", "#f2d9b0"]
    a.shape(rect(0, 0, W, H), tones[0])
    for c in range(0, 9):
        x0, x1 = c * 6, c * 6 + 6
        for r in range(-3, 42):
            y, d = r * 2.8, 4.2 * (1 if c % 2 else -1)
            a.shape(f"M{x0},{y}L{x1},{y + d}V{y + d + 2.66}L{x0},{y + 2.66}Z", tones[(r * 3 + c * 7 + r * r) % 5])
    g = "translate(22.5 58.5) rotate(-20) scale(.84)"                                                                          # the wool
    a.shape("M6.6,5.2C12,8 14.5,4.5 12.4,2.6C10.8,1.3 9.2,3.4 11,4.6L11.3,4C10.3,3.4 11,2.6 11.9,3.2C13.1,4.2 11.4,6.6 7.2,4.2Z", "#d95a48", tf=g)
    a.shape("M-8,0A8,8 0 1 0 8,0A8,8 0 1 0 -8,0Z", "#d94f3d", tf=g)
    for k in range(5):
        y = -5.2 + k * 2.3; w = (64 - y * y) ** .5 - .5
        a.shape(f"M{-w},{y}Q0,{y - 3.2} {w},{y}L{w - .2},{y + .75}Q0,{y - 2.4} {-w + .2},{y + .75}Z", "#ea7a66", tf=g)
    for k in range(3):
        a.shape(f"M{1.2 + k * 1.9},{-7.3 + k * 1.1}Q{7.4 - k * .2},{-1 + k} {3.4 + k * .9},{6.8 - k * .7}L{2.7 + k * .9},{7.1 - k * .7}Q{6.3 - k * .2},{-1 + k} {.4 + k * 1.9},{-7.5 + k * 1.1}Z", "#c2402f", tf=g)
    marks(a, spec, red, red, cream, ink, "#2c6178")
    return a, tops("#3a7690", ink, "#2c6178", "#4b88a2"), ((1.02, 1, .97), (1.44, 1.42, 1.38), (.46, .43, .4), (.7, .67, .63))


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

BOARDS = {f.__name__: f for f in (ensemble, carrefour, eventail, kiosque, relais, velodrome, swing, slalom, toucan, ballon, phare, voltige, aimant, vague, cobra, corsaire, chevalier, manoir, stade, escargot, volcan, papillon, tournesol, paquebot, renard, rapide, hippodrome, piano, bowling, costaud, gruyere, canard, moulin, taupe, jean, sushi, araignee, singe, castor, baleine, mouton, kangourou, plongeoir, coucou, piquenique, grenouille, chat)}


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
