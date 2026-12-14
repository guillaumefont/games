"""Skidit's cars drawn directly as top-down 2D illustrations (SVG), rendered to the game's sprites.

Guillaume, 2026-12-06: after the 3D attempts, "Ok draw the top down 2d version". The game only ever
sees the cars from above, so each car is drawn from above with real proportions, glass, panels, vents,
wings and lights where real cars have them, inspired by the most exciting real cars (original designs,
no badges).

    python3 tools/cars/draw_cars.py [car ...]           (from the skid-circuit folder; uses Playwright)

Writes, in `cars/`: <id>.png (paint drawn in grey, nose to the right) and <id>_mask.png (white where
the paint is, for the car_paint shader), 1200x600 px, 240 px per metre (sharp when the garage shows a car large).
`--preview DIR` also writes a large orange version of each car to DIR, to look at.
Drawing units are metres: x forward (nose at +2.15), y to the side, car centre at 0, 0.
"""
import math
import os
import re
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "cars")
W_PX, H_PX, PX_PER_M = 1200, 600, 240


# ---------------------------------------------------------------------------------------------
# Path helpers


def smooth_closed(pts, tension=1.0):
    """A closed smooth path through pts (Catmull-Rom turned into cubic Beziers)."""
    n = len(pts)
    d = f"M{pts[0][0]:.4f},{pts[0][1]:.4f}"
    for i in range(n):
        p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6 * tension, p1[1] + (p2[1] - p0[1]) / 6 * tension)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6 * tension, p2[1] - (p3[1] - p1[1]) / 6 * tension)
        d += f" C{c1[0]:.4f},{c1[1]:.4f} {c2[0]:.4f},{c2[1]:.4f} {p2[0]:.4f},{p2[1]:.4f}"
    return d + " Z"


def sym(half):
    """Half outline [(x, y>=0)] from the nose back to the tail -> closed symmetric loop."""
    return [(x, -y) for x, y in half] + [(x, y) for x, y in reversed(half)]


def poly(pts):
    return "M" + " L".join(f"{x:.4f},{y:.4f}" for x, y in pts) + " Z"


# Detail is added in layers so each can be checked against the photo before the next goes on:
# 0 outline, 1 cabin and glass, 2 big panel shapes, 3 lights, vents, mirrors, wing, 4 shading.
LAYERS = ("outline", "cabin and glass", "panel shapes", "lights, vents, mirrors, wing", "shading")
DETAIL = len(LAYERS) - 1


class Car:
    """Collects SVG elements tagged by kind: 'paint' (white in the mask), 'shade' (drawn over paint,
    left out of the mask), 'part' (anything else: black in the mask)."""

    def __init__(self, stripes=()):
        self.defs = []
        self.items = []
        self.stripes = stripes  # racing stripes: [(y0, y1)], not tinted
        self.stripe_color = "#f2f2f0"
        self.layer = 0  # detail layer of what is added next (see LAYERS); 0 = the outline

    def at(self, layer):
        self.layer = layer

    def stripes_over(self, d):
        """Racing stripes along the car, clipped to the panel d (they follow the body's shading)."""
        if not self.stripes:
            return
        cid = f"sclip{len(self.defs)}"
        self.defs.append(f'<clipPath id="{cid}"><path d="{d}"/></clipPath>')
        for y0, y1 in self.stripes:
            self.add("part", f'<rect x="-3" y="{y0}" width="6" height="{y1 - y0}" fill="{self.stripe_color}" opacity="0.92" clip-path="url(#{cid})"/>')

    def add(self, kind, svg):
        self.items.append((kind, svg, self.layer))

    def paint(self, d, fill="url(#paint)", extra=""):
        self.add("paint", f'<path d="{d}" fill="{fill}" {extra}/>')

    def shade(self, d, fill, extra=""):
        self.add("shade", f'<path d="{d}" fill="{fill}" {extra}/>')

    def part(self, d, fill, extra=""):
        self.add("part", f'<path d="{d}" fill="{fill}" {extra}/>')

    def line(self, d, color="#1a1a1c", w=0.012, kind="shade", extra=""):
        self.add(kind, f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" {extra}/>')

    def svg(self, mode="color", scale=1.0, bg=None):
        w, h = int(W_PX * scale), int(H_PX * scale)
        out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="-2.5 -1.25 5 2.5">']
        out.append("<defs>" + COMMON_DEFS.replace("FRONTDEFS_SLOT", FRONT_DEFS) + "".join(self.defs) + "</defs>")
        if bg:
            out.append(f'<rect x="-2.5" y="-1.25" width="5" height="2.5" fill="{bg}"/>')
        for kind, s, layer in self.items:
            if layer > DETAIL:
                continue
            if mode == "color":
                out.append(s)
            elif mode == "clean":
                c = _clean(s) if kind == "shade" else s  # parts stay: the paint mask leaves them out
                if c:
                    out.append(c)
            elif mode in ("flat", "flat_clean"):
                # the bare drawing for tools/cars/bake.py: painted shading gradients and fake
                # highlights go (the bake lights the car for real); dark lines and faces stay.
                # flat_clean also drops the hairline edges, for the showroom (see _clean)
                if kind != "shade" or _is_detail(s):
                    c = _clean(s) if (mode == "flat_clean" and kind == "shade") else s
                    if c:
                        out.append(c.replace("url(#paint)", "#bdbdbd"))
            elif mode == "glass":
                if kind != "shade":
                    out.append(_fill_all(s, "#ffffff" if re.search(r'fill="url\(#h?(glass|sky)', s) else "#000000"))
            elif kind == "paint":
                out.append(_fill_all(s, "#ffffff"))
            elif kind == "part":
                out.append(_fill_all(s, "#000000"))
        out.append("</svg>")
        return "\n".join(out)


def _clean(s):
    """The showroom version of an element (Guillaume, 2026-12-08: the car's "fine dark line" contour
    clashed with the clean menu page). Hairline dark strokes go, and the dark roll-off along the body's
    edge is much lighter, so the edge reads as a soft curve, not a drawn line. Only big menu views use it."""
    if 'fill="none"' in s and 'stroke="#000"' in s and "filter=" not in s and re.search(r'stroke-width="0\.0[0-2]\d*"', s):
        return None
    if 'fill="none"' in s and 'stroke="#000"' in s and "soft2" in s:
        return re.sub(r'stroke-opacity="([0-9.]+)"', lambda m: f'stroke-opacity="{float(m.group(1)) * 0.35:.3f}"', s)
    return s


def _is_detail(s):
    """A shade element that is drawn detail (a shut line, a dark face or lip), not painted lighting."""
    if 'fill="url(' in s:
        return False
    m = re.search(r'(?:fill|stroke)="(#[0-9a-fA-F]+)"', s.replace('fill="none"', ""))
    if not m:
        return False
    col = m.group(1).lstrip("#")
    if len(col) == 3:
        col = "".join(ch * 2 for ch in col)
    return int(col[:2], 16) < 0x60  # dark: a line or a face; light: a fake highlight


def _fill_all(s, col):
    import re
    s = re.sub(r'fill="(?!none)[^"]*"', f'fill="{col}"', s)
    s = re.sub(r'stroke="(?!none)[^"]*"', f'stroke="{col}"', s)
    s = re.sub(r'opacity="[^"]*"', "", s)
    s = re.sub(r'filter="[^"]*"', "", s)
    return s


# Shared gradients. Paint is grey around 0.75 brightness (the shader's reference) so it tints well.
COMMON_DEFS = """
<linearGradient id="paint" x1="0" y1="-1" x2="0" y2="1" gradientUnits="userSpaceOnUse">
  <stop offset="0" stop-color="#7a7a7a"/><stop offset="0.1" stop-color="#a9a9a9"/>
  <stop offset="0.3" stop-color="#c4c4c4"/><stop offset="0.5" stop-color="#c0c0c0"/>
  <stop offset="0.72" stop-color="#b8b8b8"/><stop offset="0.9" stop-color="#9c9c9c"/>
  <stop offset="1" stop-color="#6c6c6c"/>
</linearGradient>
<linearGradient id="glass" x1="0" y1="-0.7" x2="0" y2="0.7" gradientUnits="userSpaceOnUse">
  <stop offset="0" stop-color="#0d1216"/><stop offset="0.35" stop-color="#243038"/>
  <stop offset="0.55" stop-color="#1b252c"/><stop offset="1" stop-color="#0b0f12"/>
</linearGradient>
<linearGradient id="glass_x" x1="1" y1="0" x2="0" y2="0" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#0e1418"/><stop offset="0.5" stop-color="#2a3943"/><stop offset="1" stop-color="#121a1f"/>
</linearGradient>
<linearGradient id="carbon" x1="0" y1="0" x2="1" y2="0" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#101012"/><stop offset="0.35" stop-color="#2a2b2e"/><stop offset="0.6" stop-color="#18181a"/>
  <stop offset="1" stop-color="#0a0a0b"/>
</linearGradient>
<linearGradient id="tyre" x1="0" y1="0" x2="0" y2="1" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#0c0c0d"/><stop offset="0.5" stop-color="#26262a"/><stop offset="1" stop-color="#0c0c0d"/>
</linearGradient>
<radialGradient id="lens" cx="0.45" cy="0.4" r="0.6">
  <stop offset="0" stop-color="#ffffff"/><stop offset="0.35" stop-color="#dfe8ee"/><stop offset="0.75" stop-color="#8d9aa3"/>
  <stop offset="1" stop-color="#3a4248"/>
</radialGradient>
<linearGradient id="tail" x1="0" y1="0" x2="1" y2="0" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#5a0505"/><stop offset="0.5" stop-color="#e0201a"/><stop offset="1" stop-color="#ff6a50"/>
</linearGradient>
<radialGradient id="bulge" cx="0.5" cy="0.5" r="0.5">
  <stop offset="0" stop-color="#ffffff" stop-opacity="0.38"/><stop offset="0.6" stop-color="#ffffff" stop-opacity="0.12"/>
  <stop offset="1" stop-color="#ffffff" stop-opacity="0"/>
</radialGradient>
<radialGradient id="dip" cx="0.5" cy="0.5" r="0.5">
  <stop offset="0" stop-color="#000000" stop-opacity="0.16"/><stop offset="1" stop-color="#000000" stop-opacity="0"/>
</radialGradient>
<linearGradient id="sheen" x1="0" y1="0" x2="0" y2="1" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#ffffff" stop-opacity="0"/><stop offset="0.5" stop-color="#ffffff" stop-opacity="0.5"/>
  <stop offset="1" stop-color="#ffffff" stop-opacity="0"/>
</linearGradient>
<linearGradient id="chrome" x1="0" y1="0" x2="1" y2="0" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#5b6066"/><stop offset="0.4" stop-color="#f4f6f8"/><stop offset="0.7" stop-color="#9ea4aa"/><stop offset="1" stop-color="#3d4146"/>
</linearGradient>
FRONTDEFS_SLOT<linearGradient id="sheen_d" x1="0" y1="0" x2="1" y2="1" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#ffffff" stop-opacity="0"/><stop offset="0.45" stop-color="#e6f0f6" stop-opacity="0.35"/>
  <stop offset="1" stop-color="#ffffff" stop-opacity="0"/>
</linearGradient>
<filter id="soft" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="0.02"/></filter>
<filter id="soft2" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="0.05"/></filter>
"""


def tyre(c, x, y, r, w):
    c.part(poly([(x - r, y - w / 2), (x + r, y - w / 2), (x + r, y + w / 2), (x - r, y + w / 2)]), "url(#tyre)",
           f'rx="0.05"')
    # tread blocks
    for k in range(-6, 7):
        xx = x + k * r / 6.5
        c.line(f"M{xx:.3f},{y - w / 2 + 0.02:.3f} L{xx:.3f},{y + w / 2 - 0.02:.3f}", "#050506", 0.012, kind="part")


def ellipse(cx, cy, rx, ry):
    return (f"M{cx - rx:.4f},{cy:.4f} A{rx:.4f},{ry:.4f} 0 1,0 {cx + rx:.4f},{cy:.4f} "
            f"A{rx:.4f},{ry:.4f} 0 1,0 {cx - rx:.4f},{cy:.4f} Z")


# ---------------------------------------------------------------------------------------------
# Front ends (Guillaume, 2026-12-08: "most of the cars look ugly at the front in the garage"). Seen
# from straight above, a real nose is not a flat lid cut out with scissors: the bumper face slopes
# down, so it shows as a darker band along the leading edge with the intakes in it; the lamps are
# set into the body and follow its corners; the bonnet is a separate panel with shut lines; the
# wings (fenders) crest above it and catch the light. These helpers build that from the outline.


def catmull_pts(pts, tension=1.0, steps=12):
    """The points of smooth_closed(pts, tension), sampled (so parts can follow a drawn outline)."""
    n = len(pts)
    out = []
    for i in range(n):
        p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6 * tension, p1[1] + (p2[1] - p0[1]) / 6 * tension)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6 * tension, p2[1] - (p3[1] - p1[1]) / 6 * tension)
        for k in range(steps):
            t = k / steps
            a, b, cc, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
            out.append((a * p1[0] + b * c1[0] + cc * c2[0] + d * p2[0], a * p1[1] + b * c1[1] + cc * c2[1] + d * p2[1]))
    return out


def nose_run(loop, x0):
    """The outline's front arc, x >= x0, ordered from the -y side to the +y side."""
    run = [p for p in loop if p[0] >= x0]
    left = sorted([p for p in run if p[1] < 0], key=lambda p: p[0])
    right = sorted([p for p in run if p[1] >= 0], key=lambda p: -p[0])
    run = left + right
    # a traced outline wobbles a little: average it so strips laid along it run smooth
    k = 3
    return [(sum(q[0] for q in run[max(0, i - k):i + k + 1]) / len(run[max(0, i - k):i + k + 1]),
             sum(q[1] for q in run[max(0, i - k):i + k + 1]) / len(run[max(0, i - k):i + k + 1])) for i in range(len(run))]


def inset(run, d, y_shrink=0.0):
    """run moved d inward (perpendicular to the outline, towards the car), smoothed a little."""
    out = []
    n = len(run)
    for i, (x, y) in enumerate(run):
        a, b = run[max(0, i - 2)], run[min(n - 1, i + 2)]
        tx, ty = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = ty / ln, -tx / ln  # left-hand normal: inward for a run going -y -> +y round the nose
        if nx * x + ny * y > 0:
            nx, ny = -nx, -ny
        out.append((x + nx * d, y + ny * d))
    return out


def band(run, d0, d1, ylo=-9.0, yhi=9.0, x_min=-9.0, trim=0):
    """Closed path between the outline moved in by d0 and by d1, only where ylo <= y <= yhi on the
    outline and x >= x_min (a strip that follows the body: a bumper face, an intake, a lamp)."""
    keep = [i for i, p in enumerate(run) if ylo <= p[1] <= yhi and p[0] >= x_min]
    if len(keep) < 2:
        return ""
    sub = run[keep[0] + trim:keep[-1] + 1 - trim]
    if len(sub) < 2:
        return ""
    outer, inner = inset(sub, d0), inset(sub, d1)
    pts = outer + list(reversed(inner))
    return "M" + " L".join(f"{x:.4f},{y:.4f}" for x, y in pts) + " Z"


def path_of(pts):
    return "M" + " L".join(f"{x:.4f},{y:.4f}" for x, y in pts)


FRONT_DEFS = """
<linearGradient id="face" x1="0" y1="0" x2="1" y2="0" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.38"/>
</linearGradient>
<pattern id="mesh" width="0.03" height="0.03" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
  <rect width="0.03" height="0.03" fill="#0b0c0e"/><rect width="0.017" height="0.017" fill="#1d1f23"/>
</pattern>
<linearGradient id="lamp" x1="0" y1="0" x2="1" y2="0" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#2b3238"/><stop offset="0.45" stop-color="#8e9aa3"/><stop offset="0.8" stop-color="#d8e0e6"/>
  <stop offset="1" stop-color="#6d7880"/>
</linearGradient>
<linearGradient id="lamp_smoke" x1="0" y1="0" x2="1" y2="1" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#20272d"/><stop offset="0.5" stop-color="#5d6870"/><stop offset="0.85" stop-color="#a7b1b8"/>
  <stop offset="1" stop-color="#3a434a"/>
</linearGradient>
"""


def front_face(c, run, depth, clip, op=1.0):
    """The bumper face sloping away under the nose: a band along the leading edge that darkens
    outward, with a thin highlight where the top surface rolls over into it."""
    d = band(run, -0.02, depth)
    c.shade(d, "#000", f'opacity="{0.22 * op:.3f}" filter="url(#soft)" {clip}')
    c.shade(band(run, -0.02, depth * 0.45), "#000", f'opacity="{0.18 * op:.3f}" filter="url(#soft)" {clip}')
    c.line(path_of(inset(run, depth * 1.05)), "#ffffff", 0.018, extra=f'stroke-opacity="{0.28 * op:.3f}" filter="url(#soft)" {clip}')


def sub_run(run, ylo, yhi, x_min=-9.0):
    return [p for p in run if ylo <= p[1] <= yhi and p[0] >= x_min]


def lamp(c, run, d0, d1, ylo, yhi, x_min=-9.0, led=True):
    """A headlight set into the body corner, following the outline: dark housing, a clear cover over
    a silver reflector, a daytime LED line along it and a glint on the glass."""
    c.part(band(run, d0, d1, ylo, yhi, x_min), "#0f1114", 'stroke="#0a0b0c" stroke-width="0.008" stroke-linejoin="round"')
    c.part(band(run, d0 + 0.012, d1 - 0.012, ylo, yhi, x_min, trim=1), "url(#lamp_smoke)")
    sub = sub_run(run, ylo, yhi, x_min)[1:-1]
    if led and len(sub) > 2:
        c.line(path_of(inset(sub[1:-1], d0 + (d1 - d0) * 0.55)), "#ffffff", 0.014, kind="part")
    if len(sub) > 2:
        c.line(path_of(inset(sub, d0 + 0.02)), "#ffffff", 0.007, kind="part", extra='stroke-opacity="0.35"')


def shut_line(c, pts, op=0.5):
    """A panel gap: a dark hairline with a faint lit edge beside it."""
    c.line(path_of(pts), "#000", 0.011, extra=f'stroke-opacity="{op}"')


def intake(c, run, d0, d1, ylo, yhi, mesh=True):
    """A grille or intake opening that follows the nose, with a mesh and a dark inner lip."""
    d = band(run, d0, d1, ylo, yhi)
    if not d:
        return
    c.part(d, "url(#mesh)" if mesh else "#0b0c0e", 'stroke="#060607" stroke-width="0.012" stroke-linejoin="round"')
    c.shade(band(run, d0, d0 + (d1 - d0) * 0.35, ylo, yhi), "#000", 'opacity="0.45"')


# ---------------------------------------------------------------------------------------------
# Cars


def traced(cid):
    """The body outline traced from the car's reference photo by trace.py (metres, nose +x)."""
    import json
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "traced", cid + ".json")) as f:
        return json.load(f)


def outline(cid):
    pts = smooth_loop([tuple(p) for p in traced(cid)["body"]])
    return "M" + " L".join(f"{x:.4f},{y:.4f}" for x, y in pts) + " Z"


def smooth_loop(pts, k=4):
    """A traced outline averaged over its neighbours: the photo's small lumps go, the shape stays."""
    n = len(pts)
    return [(sum(pts[(i + d) % n][0] for d in range(-k, k + 1)) / (2 * k + 1),
             sum(pts[(i + d) % n][1] for d in range(-k, k + 1)) / (2 * k + 1)) for i in range(n)]


def coupe():
    """Rear-engined track coupe, traced from Guillaume's reference photo (a white GT3 RS-type car from
    straight above, 2026-12-06): the outline is the photo's, and every part sits where the photo has
    it, measured on a 10 cm grid. Light from above: bright down the middle, dark at the edges."""
    c = Car()
    body = outline("dart")
    c.paint(body)
    c.defs.append(f'<clipPath id="bodyclip"><path d="{body}"/></clipPath>')
    clip = 'clip-path="url(#bodyclip)"'
    c.shade(body, "none", 'stroke="#000" stroke-opacity="0.6" stroke-width="0.012"')
    c.at(4)
    c.add("shade", f'<g {clip}><path d="{body}" fill="none" stroke="#000" stroke-opacity="0.55" stroke-width="0.3" filter="url(#soft2)"/></g>')
    c.add("shade", f'<g {clip}><path d="{body}" fill="none" stroke="#000" stroke-opacity="0.35" stroke-width="0.08" filter="url(#soft)"/></g>')
    for sg in (-1, 1):
        c.shade(ellipse(1.3, sg * 0.66, 0.6, 0.16), "url(#bulge)", f'opacity="0.78" {clip}')
        c.shade(ellipse(-1.3, sg * 0.76, 0.6, 0.14), "url(#bulge)", f'opacity="0.83" {clip}')
    c.shade(ellipse(-0.5, 0, 0.6, 0.4), "url(#bulge)", f'opacity="0.78" {clip}')
    c.at(2)
    # two big outlets in the bonnet
    for sg in (-1, 1):
        o = smooth_closed([(1.98, sg * 0.15), (1.98, sg * 0.45), (1.5, sg * 0.48), (1.47, sg * 0.18)], 0.2)
        c.part(o, "#0a0a0b")
        for k in range(3):
            x = 1.86 - k * 0.13
            c.line(f"M{x:.3f},{sg * 0.18:.3f} L{x - 0.01:.3f},{sg * 0.45:.3f}", "#2b2c2f", 0.018, kind="part")
        c.shade(poly([(1.47, sg * 0.18), (1.5, sg * 0.48), (1.54, sg * 0.48), (1.51, sg * 0.18)]), "#ffffff", 'opacity="0.25"')
    c.at(2)
    # the front lid: a separate panel between the wings, its shut line running round the nose
    run = nose_run([tuple(p) for p in traced("dart")["body"]], 1.55)
    lid_front = [p for p in inset(run, 0.17) if abs(p[1]) < 0.57]
    c.line(path_of([(0.97, -0.55), (1.6, -0.575)] + lid_front + [(1.6, 0.575), (0.97, 0.55)]), "#000", 0.011, extra='stroke-opacity="0.55"')
    c.line(path_of([(0.97, -0.535), (1.6, -0.56)] + inset(lid_front, 0.0) + [(1.6, 0.56), (0.97, 0.535)]), "#fff", 0.008,
           extra='stroke-opacity="0.22"')
    c.at(3)
    # the bumper face under the nose: a big centre intake, a side intake under each lamp, a thin lip
    front_face(c, run, 0.13, clip)
    intake(c, run, 0.03, 0.12, -0.3, 0.3)
    for sg in (-1, 1):
        intake(c, run, 0.03, 0.1, *sorted((sg * 0.4, sg * 0.66)))
    c.part(band(run, -0.005, 0.02, -0.72, 0.72), "#121315")
    # oval lamps set into the top of each wing, leaning in with it: a projector and the four-point
    # daytime lights inside a clear cover (they were round white discs that read as cartoon eyes)
    for sg in (-1, 1):
        g = [f'<g transform="translate(1.77,{sg * 0.735}) rotate({-sg * 14})">']
        g.append(f'<path d="{ellipse(0, 0, 0.21, 0.125)}" fill="#141619"/>')
        g.append(f'<path d="{ellipse(0, 0, 0.192, 0.108)}" fill="url(#lamp)"/>')
        g.append(f'<path d="{ellipse(0.0, 0, 0.12, 0.068)}" fill="#c9d2d9" opacity="0.7"/>')
        for dx, dy in ((0.05, -0.035), (0.05, 0.035), (-0.05, -0.035), (-0.05, 0.035)):
            g.append(f'<path d="M{dx + 0.022:.3f},{dy:.3f} L{dx - 0.022:.3f},{dy:.3f}" stroke="#ffffff" stroke-width="0.016" stroke-linecap="round"/>')
        g.append(f'<path d="M-0.15,{-sg * 0.07:.3f} Q0,{-sg * 0.105:.3f} 0.15,{-sg * 0.07:.3f}" fill="none" stroke="#ffffff" stroke-opacity="0.45" stroke-width="0.012" stroke-linecap="round"/>')
        g.append("</g>")
        c.add("part", "".join(g))
        # louvres on top of the wing behind the lamp
        louvres(c, 1.36, 1.56, sg * 0.82, sg * 0.9, 5)
    c.at(1)
    # cabin: windscreen with a curved front edge, side glass strips, roof, dark rear deck
    for sg in (-1, 1):
        c.part(smooth_closed([(0.5, sg * 0.84), (0.1, sg * 0.78), (-0.6, sg * 0.73), (-1.4, sg * 0.66), (-1.3, sg * 0.6),
                              (-0.6, sg * 0.61), (0.05, sg * 0.62)], 0.5), "url(#glass_x)")
        c.line(f"M0.3,{sg * 0.83:.3f} Q-0.5,{sg * 0.82:.3f} -1.25,{sg * 0.72:.3f}", "#000", 0.025, kind="part", extra='stroke-opacity="0.6"')
    ws = smooth_closed([(0.98, 0.0), (0.92, 0.45), (0.78, 0.68), (0.5, 0.84), (0.0, 0.66), (-0.02, 0.0), (0.0, -0.66),
                        (0.5, -0.84), (0.78, -0.68), (0.92, -0.45)], 0.9)
    c.part(ws, "url(#glass)")
    c.shade(ws, "none", 'stroke="#000" stroke-opacity="0.6" stroke-width="0.01"')
    c.at(4)
    glass_highlight(c, [(0.9, -0.4), (0.95, -0.05), (0.55, 0.05), (0.2, -0.1), (0.2, -0.45)], 0.1)
    c.at(1)
    roof = smooth_closed([(0.0, -0.6), (-0.02, 0), (0.0, 0.6), (-1.02, 0.58), (-1.05, 0), (-1.02, -0.58)], 0.7)
    c.paint(roof)
    c.at(4)
    c.shade(ellipse(-0.5, 0, 0.55, 0.32), "url(#bulge)", f'opacity="0.73"')
    c.at(1)
    for sg in (-1, 1):
        pass
    c.shade(roof, "none", 'stroke="#000" stroke-opacity="0.45" stroke-width="0.015"')
    c.at(2)
    deck = smooth_closed([(-1.05, -0.48), (-1.08, 0), (-1.05, 0.48), (-1.93, 0.46), (-1.95, 0), (-1.93, -0.46)], 0.3)
    c.part(deck, "#0d0f11")
    for k in range(9):
        x = -1.45 - k * 0.055
        c.line(f"M{x:.3f},-0.42 L{x:.3f},0.42", "#26292c", 0.02, kind="part")
    c.shade(deck, "url(#glass)", 'opacity="0.5"')
    c.at(4)
    glass_highlight(c, [(-1.1, -0.4), (-1.12, -0.1), (-1.4, -0.1), (-1.4, -0.4)], 0.08)
    c.at(3)
    for sg in (-1, 1):
        c.part(smooth_closed([(-0.85, sg * 0.86), (-1.0, sg * 0.88), (-1.02, sg * 0.83), (-0.88, sg * 0.82)], 0.4), "#0a0a0b")
    # mirrors level with the windscreen corners, pointing back and out
    for sg in (-1, 1):
        m = smooth_closed([(0.42, sg * 0.86), (0.36, sg * 0.92), (0.22, sg * 1.08), (0.12, sg * 1.06), (0.26, sg * 0.88)], 0.6)
        c.paint(m)
        c.shade(m, "none", 'stroke="#000" stroke-opacity="0.45" stroke-width="0.012"')
    # tail light line and the huge wing hanging past the tail, endplates and mounts
    c.part(smooth_closed([(-1.95, -0.8), (-2.02, 0), (-1.95, 0.8), (-1.98, 0.8), (-2.05, 0), (-1.98, -0.8)], 0.5), "#e3261d")
    w = smooth_closed([(-2.02, -0.93), (-2.0, 0), (-2.02, 0.93), (-2.2, 0.93), (-2.21, 0), (-2.2, -0.93)], 0.3)
    c.paint(w)
    c.shade(poly([(-2.01, -0.9), (-2.05, -0.9), (-2.05, 0.9), (-2.01, 0.9)]), "#ffffff", 'opacity="0.3"')
    for y in (-0.45, -0.2, 0.2, 0.45):
        c.part(poly([(-2.0, y - 0.015), (-2.22, y - 0.015), (-2.22, y + 0.015), (-2.0, y + 0.015)]), "#111113")
    c.shade(w, "none", 'stroke="#000" stroke-opacity="0.5" stroke-width="0.012"')
    for sg in (-1, 1):
        c.part(poly([(-1.95, sg * 0.93), (-2.25, sg * 0.93), (-2.25, sg * 0.98), (-1.95, sg * 0.98)]), "#0b0b0c")
    return c


# ---------------------------------------------------------------------------------------------
# Shared parts


def body_shading(c, body, bulges=(), dips=(), streaks=(), edge=0.16):
    """Clip shading to the body: dark roll-off at the edges, highlights where panels bulge up, soft
    dark where they dip, white sky streaks."""
    cid = f"clip{len(c.defs)}"
    c.defs.append(f'<clipPath id="{cid}"><path d="{body}"/></clipPath>')
    clip = f'clip-path="url(#{cid})"'
    c.add("shade", f'<g {clip}><path d="{body}" fill="none" stroke="#000" stroke-opacity="0.45" stroke-width="{edge}" filter="url(#soft2)"/></g>')
    for x, y, rx, ry, op in bulges:
        c.shade(ellipse(x, y, rx, ry), "url(#bulge)", f'opacity="{min(1.0, op * 2.6):.2f}" {clip}')
    # dips and sky streaks used to be blurred blobs: at garage size they read as stains (2026-12-08)
    c.shade(body, "none", 'stroke="#000" stroke-opacity="0.5" stroke-width="0.012"')
    return clip


def wing(c, x_front, x_back, half, plate=0.04, paint=False, flap=True):
    """A rear (or front) wing seen from above: airfoil with a bright leading edge, a flap line, endplates."""
    d = smooth_closed([(x_front, -half), (x_front + 0.015, 0), (x_front, half), (x_back, half), (x_back - 0.01, 0), (x_back, -half)], 0.3)
    if paint:
        c.paint(d)
    else:
        c.part(d, "url(#carbon)")
    c.shade(poly([(x_front - 0.005, -half + 0.02), (x_front - 0.04, -half + 0.02), (x_front - 0.04, half - 0.02), (x_front - 0.005, half - 0.02)]),
            "#ffffff", 'opacity="0.22"')
    if flap:
        xm = x_back + (x_front - x_back) * 0.35
        c.line(f"M{xm:.3f},{-half + 0.02:.3f} L{xm:.3f},{half - 0.02:.3f}", "#3a3b3f", 0.008, kind="part")
    for s in (-1, 1):
        c.part(poly([(x_front + 0.06, s * half), (x_back - 0.06, s * half), (x_back - 0.06, s * (half + plate)),
                     (x_front + 0.06, s * (half + plate))]), "#0b0b0c")


def mirror(c, x, y, size=1.0):
    """Body-coloured mirror caps sitting on the doors (no black stalks: they read as stray ticks)."""
    for s in (-1, 1):
        m = smooth_closed([(x + 0.06 * size, s * (y - 0.03)), (x + 0.02 * size, s * (y + 0.1 * size)), (x - 0.1 * size, s * (y + 0.1 * size)),
                           (x - 0.1 * size, s * (y - 0.03))], 0.8)
        c.paint(m)
        c.shade(m, "none", 'stroke="#000" stroke-opacity="0.4" stroke-width="0.012"')


def louvres(c, x0, x1, y0, y1, n, slot="#0e0e10", vertical=True):
    """A dark grille with n paint-coloured slats."""
    c.part(smooth_closed([(x0, y0), (x0, y1), (x1, y1), (x1, y0)], 0.25), slot)
    for k in range(n):
        if vertical:
            x = x0 + (x1 - x0) * (k + 0.5) / n
            c.line(f"M{x:.3f},{y0 + 0.02 * (1 if y1 > y0 else -1):.3f} L{x:.3f},{y1 - 0.02 * (1 if y1 > y0 else -1):.3f}", "#6f6f6f",
                   min(0.022, abs(x1 - x0) / n * 0.45), kind="paint")


def glass_highlight(c, pts, op=0.1):
    c.add("shade", f'<path d="{smooth_closed(pts)}" fill="url(#sheen_d)" opacity="{min(1.0, op * 3):.2f}"/>')


def wheels(c, front, rear, fw=(0.33, 0.25), rw=(0.35, 0.3), fy=0.8, ry=0.82):
    for s in (-1, 1):
        tyre(c, front, s * fy, *fw)
        tyre(c, rear, s * ry, *rw)


def rim_top(c, x, y, r, w):
    """An exposed wheel seen from above (open-wheel cars): tyre with the rim face showing on the outside."""
    tyre(c, x, y, r, w)
    s = 1 if y > 0 else -1
    c.part(poly([(x - r * 0.72, y + s * w / 2), (x + r * 0.72, y + s * w / 2), (x + r * 0.72, y + s * (w / 2 + 0.025)),
                 (x - r * 0.72, y + s * (w / 2 + 0.025))]), "#9aa0a6")


# ---------------------------------------------------------------------------------------------
# More cars


def wedge():
    """Mid-engined wedge supercar, traced from Guillaume's second reference photo (an orange V12-type
    car from straight above, 2026-12-06): outline from the photo, parts measured on a 10 cm grid. Sharp
    nose with slim corner lamps, a huge windscreen curving round at the front, a short roof with two
    grooves, long dark side glass, black mirrors, a hexagon engine bay under slats with angular intakes
    either side, slits on the haunches, vertical vents at the tail corners."""
    c = Car()
    body = outline("wedge")
    c.paint(body)
    c.defs.append(f'<clipPath id="wclip"><path d="{body}"/></clipPath>')
    clip = 'clip-path="url(#wclip)"'
    c.shade(body, "none", 'stroke="#000" stroke-opacity="0.6" stroke-width="0.012"')
    c.at(4)
    c.add("shade", f'<g {clip}><path d="{body}" fill="none" stroke="#000" stroke-opacity="0.5" stroke-width="0.22" filter="url(#soft2)"/></g>')
    c.shade(ellipse(-0.1, 0, 1.4, 0.4), "url(#bulge)", f'opacity="0.36" {clip}')
    for sg in (-1, 1):
        c.shade(ellipse(1.9, sg * 0.55, 0.4, 0.2), "url(#bulge)", f'opacity="0.47" {clip}')
        c.shade(ellipse(-1.3, sg * 0.75, 0.7, 0.12), "url(#bulge)", f'opacity="0.57" {clip}')
    c.at(2)
    # nose creases and slim lamps in the front corners
    for sg in (-1, 1):
        c.at(2)
        for a, b, col, op in (((2.2, sg * 0.3), (1.65, sg * 0.42), "#000", 0.4), ((2.2, sg * 0.32), (1.65, sg * 0.44), "#fff", 0.3),
                              ((2.05, sg * 0.66), (1.45, sg * 0.82), "#000", 0.35)):
            c.line(f"M{a[0]},{a[1]} L{b[0]},{b[1]}", col, 0.012, extra=f'stroke-opacity="{op}"')
    # lamps swept along the front corners, a sloped bumper face with a slim intake and a black lip
    c.at(3)
    run = nose_run([tuple(p) for p in traced("wedge")["body"]], 1.6)
    front_face(c, run, 0.11, clip)
    intake(c, run, 0.025, 0.075, -0.36, 0.36)
    c.part(band(run, -0.005, 0.018, -0.62, 0.62), "#121315")
    for sg in (-1, 1):
        lamp(c, run, 0.03, 0.17, *sorted((sg * 0.5, sg * 0.84)))
    c.at(1)
    # huge windscreen, cowl strip, long side glass, roof with two grooves
    ws = smooth_closed([(0.47, -0.62), (0.95, -0.74), (1.2, -0.77), (1.45, -0.6), (1.58, -0.34), (1.62, 0), (1.58, 0.34),
                        (1.45, 0.6), (1.2, 0.77), (0.95, 0.74), (0.47, 0.62)], 0.6)
    c.part(ws, "url(#glass)")
    c.shade(ws, "none", 'stroke="#000" stroke-opacity="0.6" stroke-width="0.01"')
    c.at(4)
    glass_highlight(c, [(1.45, -0.45), (1.55, -0.1), (1.1, 0.0), (0.6, -0.15), (0.6, -0.5)], 0.12)
    c.at(1)
    c.line("M1.56,-0.38 Q1.66,0 1.56,0.38", "#0b0b0c", 0.04, kind="part")
    for sg in (-1, 1):
        c.part(smooth_closed([(0.75, sg * 0.75), (0.2, sg * 0.73), (-0.55, sg * 0.66), (-0.5, sg * 0.6), (0.2, sg * 0.64), (0.6, sg * 0.67)], 0.5),
               "url(#glass_x)")
    roof = smooth_closed([(0.47, -0.6), (0.45, 0), (0.47, 0.6), (-0.7, 0.45), (-0.72, 0), (-0.7, -0.45)], 0.5)
    c.shade(roof, "#ffffff", 'opacity="0.08"')
    for sg in (-1, 1):
        c.line(f"M0.45,{sg * 0.3:.3f} L-0.7,{sg * 0.3:.3f}", "#000", 0.015, extra='stroke-opacity="0.3"')
        c.line(f"M0.45,{sg * 0.315:.3f} L-0.7,{sg * 0.315:.3f}", "#fff", 0.01, extra='stroke-opacity="0.25"')
    c.at(3)
    # black mirrors on stalks
    for sg in (-1, 1):
        c.part(smooth_closed([(0.85, sg * 0.86), (0.78, sg * 0.98), (0.6, sg * 1.1), (0.5, sg * 1.06), (0.66, sg * 0.88)], 0.6), "#121214")
    # hexagon engine bay under slats, intakes beside it, slits on the haunches, vents at the tail corners
    c.at(2)
    bay = poly([(-0.69, -0.46), (-0.69, 0.46), (-1.4, 0.44), (-1.93, 0.24), (-1.93, -0.24), (-1.4, -0.44)])
    c.part(bay, "#0b0b0d")
    for sg in (-1, 1):
        c.at(2)
        for k in range(6):
            x = -0.8 - k * 0.12
            c.line(f"M{x:.3f},{sg * 0.42:.3f} L{x - 0.08:.3f},{sg * 0.3:.3f}", "#3a3d42", 0.03, kind="part")
        c.at(3)
        c.part(poly([(-1.25, sg * 0.52), (-1.52, sg * 0.66), (-1.5, sg * 0.56)]), "#0b0b0c")
        c.part(smooth_closed([(-0.38, sg * 0.82), (-0.88, sg * 0.9), (-0.9, sg * 0.86), (-0.4, sg * 0.78)], 0.3), "#0b0b0c")
        c.part(poly([(-1.9, sg * 0.42), (-2.0, sg * 0.45), (-2.02, sg * 0.72), (-1.93, sg * 0.7)]), "#0b0b0c")
    c.at(2)
    for k in range(4):
        x = -1.45 - k * 0.12
        c.part(poly([(x, -0.12), (x - 0.06, -0.12), (x - 0.06, 0.12), (x, 0.12)]), "#3a3d42")
    c.line("M-0.78,-0.06 L-1.3,-0.06 M-0.78,0.08 L-1.3,0.08", "#55585e", 0.02, kind="part")
    c.shade(bay, "url(#glass)", 'opacity="0.35"')
    c.at(3)
    # tail: thin light line, centre notch and exhausts
    c.part(smooth_closed([(-2.22, -0.7), (-2.28, 0), (-2.22, 0.7), (-2.25, 0.7), (-2.31, 0), (-2.25, -0.7)], 0.5), "#e3261d")
    c.part(poly([(-2.25, -0.08), (-2.34, -0.06), (-2.34, 0.06), (-2.25, 0.08)]), "#1a1a1c")
    return c


def formula():
    """Open-wheel single-seater, in the spirit of a modern F1 car: needle nose, multi-element front wing,
    sidepods with intakes, halo over the cockpit, airbox, shark-fin engine cover, rear wing."""
    c = Car()
    for s in (-1, 1):
        # suspension arms (drawn first, under everything)
        for a, b in (((1.35, s * 0.6), (1.1, s * 0.15)), ((1.35, s * 0.6), (1.55, s * 0.12)), ((-1.32, s * 0.55), (-1.0, s * 0.25)),
                     ((-1.32, s * 0.55), (-1.6, s * 0.2))):
            c.line(f"M{a[0]},{a[1]} L{b[0]},{b[1]}", "#151517", 0.035, kind="part")
        rim_top(c, 1.35, s * 0.74, 0.33, 0.32)
        rim_top(c, -1.32, s * 0.72, 0.36, 0.42)
    # front wing: three elements, endplates
    for k, (x0, x1) in enumerate(((2.22, 2.12), (2.1, 2.02), (2.0, 1.94))):
        d = smooth_closed([(x0, -0.95), (x0 + 0.02, 0), (x0, 0.95), (x1, 0.95), (x1, -0.95)], 0.3)
        c.paint(d) if k == 0 else c.part(d, "url(#carbon)")
    for s in (-1, 1):
        c.part(poly([(2.24, s * 0.95), (1.9, s * 0.95), (1.9, s * 0.99), (2.24, s * 0.99)]), "#0b0b0c")
    # sidepods, floor, engine cover
    c.part(smooth_closed([(0.75, -0.62), (0.8, 0), (0.75, 0.62), (-1.15, 0.6), (-1.25, 0), (-1.15, -0.6)], 0.5), "url(#carbon)")
    pods = smooth_closed([(0.62, -0.55), (0.66, -0.2), (0.4, -0.18), (0.4, 0.18), (0.66, 0.2), (0.62, 0.55), (-0.2, 0.56), (-0.9, 0.38),
                          (-1.5, 0.16), (-1.72, 0.08), (-1.72, -0.08), (-1.5, -0.16), (-0.9, -0.38), (-0.2, -0.56)], 0.6)
    c.paint(pods)
    nose = smooth_closed([(2.18, -0.06), (2.22, 0), (2.18, 0.06), (1.4, 0.13), (0.9, 0.2), (0.5, 0.24), (0.5, -0.24), (0.9, -0.2), (1.4, -0.13)], 0.8)
    c.paint(nose)
    body_shading(c, pods, bulges=[(0.2, -0.38, 0.4, 0.1, 0.3), (0.2, 0.38, 0.4, 0.1, 0.3)], dips=[], streaks=[(-0.6, -0.1, 0.6, 0.03, 0.3)], edge=0.1)
    body_shading(c, nose, streaks=[(1.4, -0.04, 0.6, 0.02, 0.4)], edge=0.06)
    for s in (-1, 1):
        c.part(smooth_closed([(0.66, s * 0.22), (0.6, s * 0.52), (0.52, s * 0.5), (0.56, s * 0.24)], 0.5), "#0b0b0c")  # pod intakes
    # cockpit, driver, halo
    c.part(smooth_closed([(0.5, -0.2), (0.52, 0), (0.5, 0.2), (-0.2, 0.22), (-0.28, 0), (-0.2, -0.22)], 0.6), "#0c0c0e")
    c.add("part", f'<path d="{ellipse(0.0, 0, 0.15, 0.12)}" fill="#f2c200"/>')
    c.add("part", f'<path d="{ellipse(0.06, 0, 0.06, 0.09)}" fill="#111"/>')
    c.line(smooth_closed([(0.55, 0), (0.25, 0.17), (-0.15, 0.2), (-0.25, 0), (-0.15, -0.2), (0.25, -0.17)], 0.6), "#111113", 0.045, kind="part")
    c.line("M0.55,0 L0.25,0", "#111113", 0.045, kind="part")
    # airbox and fin
    c.part(ellipse(-0.42, 0, 0.12, 0.1), "#0b0b0c")
    c.line("M-0.5,0 L-1.75,0", "#2a2b2e", 0.03, kind="part")
    # rear wing and rain light
    wing(c, -1.7, -2.05, 0.5)
    c.part(poly([(-2.08, -0.04), (-2.13, -0.04), (-2.13, 0.04), (-2.08, 0.04)]), "#ff3020")
    for s in (-1, 1):
        c.part(smooth_closed([(0.08, s * 0.24), (0.04, s * 0.34), (-0.04, s * 0.33), (-0.02, s * 0.24)]), "#0b0b0c")  # mirrors
    return c


def barchetta():
    """Open 1950s sports racer, in the spirit of a Ferrari barchetta: long rounded bonnet with a scoop,
    pontoon wings swelling over the wheels, an oval grille, covered headlights, a low wrap-round
    screen, open cockpit with a headrest fairing, racing roundel."""
    c = Car()
    wheels(c, 1.25, -1.2, (0.34, 0.2), (0.35, 0.22), 0.74, 0.74)
    half = [(2.2, 0.0), (2.18, 0.25), (2.08, 0.5), (1.8, 0.78), (1.35, 0.86), (0.9, 0.78), (0.3, 0.72), (-0.5, 0.74),
            (-1.0, 0.84), (-1.45, 0.86), (-1.9, 0.74), (-2.12, 0.5), (-2.17, 0.0)]
    body = smooth_closed(sym(half))
    c.paint(body)
    body_shading(c, body, bulges=[(1.3, -0.6, 0.55, 0.2, 0.42), (1.3, 0.6, 0.55, 0.2, 0.42), (-1.3, -0.62, 0.55, 0.2, 0.42),
                                  (-1.3, 0.62, 0.55, 0.2, 0.42)],
                 dips=[(1.5, 0, 0.5, 0.25, 0.08), (-0.1, 0, 0.6, 0.45, 0.15)], streaks=[(1.4, -0.22, 0.55, 0.05, 0.35)], edge=0.2)
    # oval grille with chrome bars, covered headlights, bonnet scoop, roundel
    c.part(smooth_closed([(2.2, -0.3), (2.23, 0), (2.2, 0.3), (2.12, 0.28), (2.15, 0), (2.12, -0.28)], 0.8), "#cfd3d6")
    for s in (-1, 1):
        c.part(ellipse(1.88, s * 0.58, 0.14, 0.1), "#0c0c0e")
        c.part(ellipse(1.89, s * 0.58, 0.12, 0.085), "url(#lens)")
        c.shade(ellipse(1.86, s * 0.6, 0.15, 0.11), "#ffffff", 'opacity="0.18"')
    c.part(smooth_closed([(1.3, -0.14), (1.32, 0), (1.3, 0.14), (0.95, 0.1), (0.95, -0.1)], 0.6), "#0b0b0c")
    c.add("part", f'<path d="{ellipse(1.6, 0, 0.17, 0.17)}" fill="#f4f4f2"/>')
    c.add("part", f'<path d="{ellipse(1.6, 0, 0.13, 0.13)}" fill="none" stroke="#222" stroke-width="0.012"/>')
    # wrap-round screen, open cockpit, tonneau over the passenger side, headrest fairing
    c.part(smooth_closed([(0.55, -0.55), (0.62, 0), (0.55, 0.55), (0.48, 0.55), (0.55, 0), (0.48, -0.55)], 0.7), "#2e3a42")
    c.shade(smooth_closed([(0.6, -0.5), (0.61, -0.2), (0.56, -0.2), (0.55, -0.5)]), "#ffffff", 'opacity="0.35"')
    c.part(smooth_closed([(0.45, -0.52), (0.48, 0), (0.45, 0.52), (-0.45, 0.5), (-0.5, 0), (-0.45, -0.52)], 0.7), "#120d0a")
    c.part(ellipse(-0.15, 0.25, 0.2, 0.17), "#3a2216")  # seat
    c.add("part", f'<path d="{ellipse(0.25, 0.25, 0.1, 0.1)}" fill="none" stroke="#c8b48a" stroke-width="0.018"/>')  # wood wheel
    ton = smooth_closed([(0.45, -0.5), (0.47, -0.05), (-0.48, -0.05), (-0.45, -0.5)], 0.6)
    c.paint(ton)
    c.shade(ton, "#000", 'opacity="0.15"')
    fair = smooth_closed([(-0.45, 0.12), (-0.42, 0.25), (-0.45, 0.38), (-1.4, 0.3), (-1.55, 0.25), (-1.4, 0.2)], 0.7)
    c.paint(fair)
    c.shade(ellipse(-0.8, 0.22, 0.4, 0.05), "url(#bulge)", f'opacity="0.91"')
    # round tail lights, fuel filler, exhausts out the side
    for s in (-1, 1):
        c.part(ellipse(-2.05, s * 0.42, 0.06, 0.06), "#e3261d")
        c.line(f"M-0.6,{s * 0.74:.3f} L-1.0,{s * 0.82:.3f}", "#c9ccd0", 0.035, kind="part")
    c.part(ellipse(-1.75, -0.35, 0.07, 0.07), "#c9ccd0")
    return c


def roadster():
    """1960s open V8 roadster, traced from Guillaume's third reference photo (a red classic roadster
    with grey stripes from straight above, 2026-12-06): outline from the photo, parts measured on a
    10 cm grid. Pontoon wings over all four wheels, twin stripes nose to tail, a bonnet scoop, a low
    chrome-framed screen and an open cockpit with two bucket seats, small lamps on the nose corners."""
    c = Car(stripes=((-0.235, -0.02), (0.02, 0.235)))
    c.stripe_color = "#b9bec4"
    body = outline("bubble")
    c.paint(body)
    c.defs.append(f'<clipPath id="rclip"><path d="{body}"/></clipPath>')
    clip = 'clip-path="url(#rclip)"'
    c.shade(body, "none", 'stroke="#000" stroke-opacity="0.6" stroke-width="0.012"')
    c.at(4)
    # the wings stand high: bright crowns, dark valleys where they meet bonnet and boot
    c.add("shade", f'<g {clip}><path d="{body}" fill="none" stroke="#000" stroke-opacity="0.5" stroke-width="0.22" filter="url(#soft2)"/></g>')
    for sg in (-1, 1):
        c.shade(ellipse(1.45, sg * 0.66, 0.55, 0.18), "url(#bulge)", f'opacity="0.78" {clip}')
        c.shade(ellipse(-1.45, sg * 0.7, 0.55, 0.2), "url(#bulge)", f'opacity="0.78" {clip}')
        c.shade(ellipse(1.3, sg * 0.42, 0.7, 0.07), "url(#dip)", f'opacity="1.00" {clip}')
        c.shade(ellipse(-1.45, sg * 0.45, 0.55, 0.07), "url(#dip)", f'opacity="0.88" {clip}')
    c.at(2)
    c.stripes_over(body)
    # bonnet scoop between the stripes' outer edges, lid seams
    sc = smooth_closed([(1.2, -0.17), (1.22, 0), (1.2, 0.17), (0.62, 0.18), (0.6, 0), (0.62, -0.18)], 0.6)
    c.line(sc, "#000", 0.014, extra='stroke-opacity="0.55"')
    c.line(smooth_closed([(1.95, -0.4), (0.45, -0.42), (0.43, 0), (0.45, 0.42), (1.95, 0.4), (2.0, 0)], 0.5), "#000", 0.008,
           extra='stroke-opacity="0.35"')
    c.line(smooth_closed([(-1.15, -0.38), (-1.17, 0), (-1.15, 0.38), (-1.95, 0.36), (-1.99, 0), (-1.95, -0.36)], 0.5), "#000", 0.008,
           extra='stroke-opacity="0.35"')
    c.at(1)
    # open cockpit from just behind the screen to x -0.88, two buckets
    cock = smooth_closed([(0.02, -0.69), (0.08, 0), (0.02, 0.69), (-0.8, 0.69), (-0.88, 0.55), (-0.88, -0.55), (-0.8, -0.69)], 0.45)
    c.part(cock, "#0c0c0d")
    for sg in (-1, 1):
        seat = smooth_closed([(-0.08, sg * 0.14), (-0.06, sg * 0.4), (-0.1, sg * 0.64), (-0.74, sg * 0.64), (-0.8, sg * 0.4), (-0.74, sg * 0.14)], 0.7)
        c.part(seat, "#1d1d20")
        c.part(smooth_closed([(-0.25, sg * 0.24), (-0.22, sg * 0.4), (-0.25, sg * 0.56), (-0.62, sg * 0.54), (-0.65, sg * 0.4), (-0.62, sg * 0.26)], 0.7),
               "#29292d")
        c.shade(seat, "none", 'stroke="#000" stroke-width="0.02"')
    c.add("part", f'<path d="{ellipse(-0.08, -0.4, 0.035, 0.17)}" fill="none" stroke="#7a5a3a" stroke-width="0.025"/>')
    c.add("shade", f'<path d="{cock}" fill="none" stroke="#c9ccd0" stroke-width="0.018"/>')
    # low screen: glass between two chrome frame lines, leaning back over the cockpit
    scr = smooth_closed([(0.27, -0.74), (0.31, 0), (0.27, 0.74), (-0.03, 0.72), (0.1, 0), (-0.03, -0.72)], 0.7)
    c.shade(scr, "url(#glass)", 'opacity="0.35"')
    c.line("M-0.03,-0.72 Q0.13,0 -0.03,0.72", "#e8ecef", 0.018, kind="part")
    c.line("M0.27,-0.74 Q0.35,0 0.27,0.74", "#e8ecef", 0.018, kind="part")
    c.at(4)
    glass_highlight(c, [(0.25, -0.6), (0.29, -0.1), (0.12, -0.1), (0.05, -0.55)], 0.12)
    c.at(3)
    # lamps in chrome rims on the nose corners, grille, tail lamps, fuel cap, mirror
    for sg in (-1, 1):
        c.shade(ellipse(1.9, sg * 0.6, 0.12, 0.11), "#000", f'opacity="0.3" filter="url(#soft)" {clip}')
        c.part(ellipse(1.93, sg * 0.6, 0.08, 0.09), "url(#chrome)")
        c.part(ellipse(1.935, sg * 0.6, 0.062, 0.072), "url(#lamp)")
        c.part(ellipse(1.94, sg * 0.6, 0.02, 0.022), "#ffffff")
        c.part(ellipse(-2.0, sg * 0.6, 0.04, 0.05), "#e3261d")
    run = nose_run([tuple(p) for p in traced("bubble")["body"]], 1.7)
    front_face(c, run, 0.1, clip, 0.8)
    intake(c, run, 0.015, 0.1, -0.3, 0.3)
    c.line(path_of(inset(sub_run(run, -0.32, 0.32), 0.008)), "#e8ecef", 0.014, kind="part")
    c.part(ellipse(-1.63, 0.68, 0.075, 0.075), "#d5d8db")
    c.part(ellipse(-1.63, 0.68, 0.05, 0.05), "#aeb2b7")
    c.part(ellipse(0.36, -0.86, 0.06, 0.04), "#d5d8db")
    return c


def muscle():
    """American muscle car of the late 60s: very long bonnet with a scoop, short deck, chrome bumpers
    and grille, twin racing stripes, a lip spoiler."""
    c = Car(stripes=((-0.2, -0.08), (0.08, 0.2)))
    half = [(2.17, 0.0), (2.16, 0.7), (2.05, 0.88), (1.6, 0.92), (0.7, 0.9), (-0.3, 0.9), (-1.1, 0.93), (-1.7, 0.92),
            (-2.08, 0.86), (-2.16, 0.7), (-2.17, 0.0)]
    body = smooth_closed(sym(half), 0.5)
    c.paint(body)
    mclip = body_shading(c, body, bulges=[(1.3, -0.68, 0.7, 0.14, 0.3), (1.3, 0.68, 0.7, 0.14, 0.3), (-1.35, -0.72, 0.6, 0.14, 0.32),
                                          (-1.35, 0.72, 0.6, 0.14, 0.32)],
                         streaks=[(1.4, -0.4, 0.6, 0.05, 0.3)], edge=0.14)
    c.stripes_over(body)
    run = nose_run(catmull_pts(sym(half), 0.5), 1.7)
    # bonnet: its own panel, shut lines down both sides and across the front above the grille
    bon = [p for p in inset(run, 0.13) if abs(p[1]) < 0.76]
    shut_line(c, [(0.66, -0.76), (1.95, -0.77)] + bon + [(1.95, 0.77), (0.66, 0.76)])
    front_face(c, run, 0.12, mclip)
    # bumpers, grille, quad lamps peeking under the bonnet lip
    for x0, x1 in ((2.15, 2.24), (-2.15, -2.24)):
        c.part(smooth_closed([(x0, -0.86), (x1, -0.8), (x1, 0.8), (x0, 0.86)], 0.4), "url(#chrome)")
    # full-width grille under the bonnet lip, quad lamps sunk into it
    intake(c, run, 0.012, 0.11, -0.8, 0.8)
    for s in (-1, 1):
        for y in (0.66, 0.46):
            c.part(ellipse(2.115, s * y, 0.045, 0.075), "url(#chrome)")
            c.part(ellipse(2.12, s * y, 0.034, 0.062), "url(#lamp)")
        c.part(poly([(-2.1, s * 0.25), (-2.15, s * 0.25), (-2.15, s * 0.75), (-2.1, s * 0.75)]), "#d42019")
    # bonnet scoop
    sc = smooth_closed([(1.55, -0.2), (1.57, 0), (1.55, 0.2), (1.0, 0.24), (0.95, 0), (1.0, -0.24)], 0.6)
    c.paint(sc)
    c.part(smooth_closed([(1.56, -0.15), (1.58, 0), (1.56, 0.15), (1.48, 0.15), (1.48, -0.15)], 0.5), "#0b0b0c")
    c.shade(sc, "none", 'stroke="#000" stroke-opacity="0.4" stroke-width="0.012"')
    # cabin set back: windscreen, roof, fastback rear window, chrome trim
    house = smooth_closed([(0.6, -0.72), (0.66, 0), (0.6, 0.72), (-0.3, 0.74), (-1.15, 0.66), (-1.25, 0), (-1.15, -0.66), (-0.3, -0.74)], 0.6)
    c.part(house, "url(#glass)")
    c.shade(house, "none", 'stroke="#d8dde0" stroke-width="0.02"')
    glass_highlight(c, [(0.55, -0.55), (0.6, -0.1), (0.25, 0.0), (0.05, -0.2), (0.05, -0.5)], 0.12)
    roof = smooth_closed([(0.0, -0.6), (0.03, 0), (0.0, 0.6), (-0.65, 0.62), (-0.7, 0), (-0.65, -0.62)], 0.6)
    c.paint(roof)
    c.stripes_over(roof)
    c.shade(ellipse(-0.3, -0.25, 0.3, 0.1), "url(#bulge)", f'opacity="0.65"')
    c.shade(roof, "none", 'stroke="#000" stroke-opacity="0.35" stroke-width="0.015"')
    deck = smooth_closed([(-1.25, -0.6), (-1.28, 0), (-1.25, 0.6), (-2.05, 0.7), (-2.08, 0), (-2.05, -0.7)], 0.4)
    c.line(deck, "#000", 0.008, extra='stroke-opacity="0.35"')
    c.part(poly([(-1.98, -0.78), (-2.06, -0.78), (-2.06, 0.78), (-1.98, 0.78)]), "#111113")  # lip spoiler
    for s in (-1, 1):
        c.part(ellipse(-2.24, s * 0.4, 0.03, 0.05), "#c9ccd0")  # exhausts
    mirror(c, 0.5, 0.88, 0.9)
    return c


def rally():
    """Group B rally car, in the spirit of the 80s monsters: a short boxy hatch, bolted-on box arches,
    a roof scoop, a light pod with four spotlamps on the bonnet, mud flaps and a big hatch wing."""
    c = Car(stripes=((-0.12, 0.12),))
    wheels(c, 1.28, -1.25, (0.34, 0.27), (0.34, 0.27), 0.82, 0.82)
    half = [(2.14, 0.0), (2.13, 0.68), (2.0, 0.8), (1.75, 0.82), (1.62, 0.96), (0.9, 0.96), (0.75, 0.86), (-0.6, 0.86),
            (-0.75, 0.96), (-1.75, 0.96), (-1.85, 0.84), (-2.1, 0.8), (-2.14, 0.65), (-2.15, 0.0)]
    body = smooth_closed(sym(half), 0.4)
    c.paint(body)
    body_shading(c, body, bulges=[(1.28, -0.84, 0.36, 0.08, 0.35), (1.28, 0.84, 0.36, 0.08, 0.35), (-1.25, -0.84, 0.48, 0.08, 0.35),
                                  (-1.25, 0.84, 0.48, 0.08, 0.35)], streaks=[(1.6, -0.35, 0.4, 0.05, 0.3)], edge=0.12)
    c.stripes_over(body)
    for s in (-1, 1):  # box-arch seams
        c.line(f"M1.62,{s * 0.86:.3f} L0.9,{s * 0.86:.3f}", "#000", 0.01, extra='stroke-opacity="0.45"')
        c.line(f"M-0.75,{s * 0.86:.3f} L-1.75,{s * 0.86:.3f}", "#000", 0.01, extra='stroke-opacity="0.45"')
        c.part(poly([(-1.82, s * 0.7), (-1.86, s * 0.7), (-1.86, s * 0.95), (-1.82, s * 0.95)]), "#111")  # mud flaps
        c.part(poly([(2.1, s * 0.55), (2.14, s * 0.55), (2.14, s * 0.78), (2.1, s * 0.78)]), "#e8eef2")  # headlamps
        c.part(poly([(-2.11, s * 0.5), (-2.15, s * 0.5), (-2.15, s * 0.78), (-2.11, s * 0.78)]), "#d42019")
    # light pod with four spots on the bonnet nose
    c.part(smooth_closed([(2.08, -0.62), (2.12, 0), (2.08, 0.62), (1.92, 0.62), (1.9, 0), (1.92, -0.62)], 0.4), "#111113")
    for y in (-0.45, -0.15, 0.15, 0.45):
        c.part(ellipse(2.0, y, 0.075, 0.13), "#2a2b2e")
        c.part(ellipse(2.01, y, 0.06, 0.11), "url(#lens)")
    louvres(c, 1.55, 1.25, -0.3, 0.3, 6)
    # cabin: upright windscreen, flat roof with a scoop, hatch glass, big wing on the hatch
    house = smooth_closed([(0.95, -0.76), (0.98, 0), (0.95, 0.76), (-0.9, 0.78), (-1.3, 0.72), (-1.35, 0), (-1.3, -0.72), (-0.9, -0.78)], 0.5)
    c.part(house, "url(#glass)")
    glass_highlight(c, [(0.9, -0.6), (0.94, -0.1), (0.62, 0.0), (0.5, -0.2), (0.5, -0.55)], 0.12)
    roof = smooth_closed([(0.6, -0.68), (0.62, 0), (0.6, 0.68), (-0.95, 0.7), (-0.98, 0), (-0.95, -0.7)], 0.5)
    c.paint(roof)
    c.stripes_over(roof)
    c.shade(roof, "none", 'stroke="#000" stroke-opacity="0.35" stroke-width="0.015"')
    c.part(smooth_closed([(0.2, -0.2), (0.22, 0), (0.2, 0.2), (-0.2, 0.22), (-0.22, 0), (-0.2, -0.22)], 0.5), "#111113")  # scoop
    c.part(poly([(0.2, -0.15), (0.23, -0.15), (0.23, 0.15), (0.2, 0.15)]), "#000")
    for s in (-1, 1):
        c.line(f"M0.5,{s * 0.6:.3f} L-0.8,{s * 0.6:.3f}", "#2a2b2e", 0.03, kind="part")  # roof rails
    wing(c, -1.45, -1.8, 0.8, paint=True)
    mirror(c, 0.85, 0.82, 0.9)
    return c


def proto():
    """Le Mans prototype / hypercar: long, wide and low, separate front wing pods with light strips, a
    bubble canopy in the middle, a shark fin down the engine cover, a full-width wing."""
    c = Car()
    half = [(2.22, 0.0), (2.2, 0.4), (2.12, 0.7), (1.9, 0.92), (1.55, 0.97), (1.05, 0.94), (0.7, 0.72), (-0.4, 0.74),
            (-0.8, 0.96), (-1.7, 0.98), (-2.05, 0.92), (-2.15, 0.7), (-2.17, 0.0)]
    body = smooth_closed(sym(half), 0.6)
    c.paint(body)
    body_shading(c, body, bulges=[(1.45, -0.72, 0.6, 0.17, 0.42), (1.45, 0.72, 0.6, 0.17, 0.42), (-1.3, -0.76, 0.6, 0.17, 0.42),
                                  (-1.3, 0.76, 0.6, 0.17, 0.42)],
                 dips=[(-1.4, 0, 0.6, 0.4, 0.12)], streaks=[(1.7, -0.7, 0.35, 0.04, 0.35)], edge=0.14)
    pclip = f'clip-path="url(#clip{len(c.defs) - 1})"'
    run = nose_run(catmull_pts(sym(half), 0.6), 1.5)
    front_face(c, run, 0.12, pclip)
    intake(c, run, 0.02, 0.09, -0.42, 0.42)
    c.part(band(run, -0.005, 0.02, -0.5, 0.5), "url(#carbon)")
    # the nose's centre keel between two raised wing pods
    for s in (-1, 1):
        c.line(f"M2.1,{s * 0.45:.3f} Q1.6,{s * 0.4:.3f} 1.0,{s * 0.28:.3f}", "#000", 0.012, extra='stroke-opacity="0.3"')
    for s in (-1, 1):
        lamp(c, run, 0.03, 0.19, *sorted((s * 0.5, s * 0.95)), x_min=1.82)
        c.part(smooth_closed([(-0.45, s * 0.74), (-0.8, s * 0.94), (-0.9, s * 0.8), (-0.55, s * 0.7)], 0.5), "url(#carbon)")  # side intakes
    # canopy: a dark glass bubble, small roof panel, the cockpit set back from the nose
    can = smooth_closed([(0.95, -0.45), (1.0, 0), (0.95, 0.45), (0.0, 0.58), (-0.6, 0.46), (-0.7, 0), (-0.6, -0.46), (0.0, -0.58)], 0.7)
    c.part(can, "url(#glass)")
    glass_highlight(c, [(0.88, -0.32), (0.92, -0.05), (0.5, 0.0), (0.35, -0.2), (0.4, -0.38)], 0.14)
    roof = smooth_closed([(0.25, -0.42), (0.27, 0), (0.25, 0.42), (-0.45, 0.4), (-0.48, 0), (-0.45, -0.4)], 0.6)
    c.paint(roof)
    c.shade(roof, "none", 'stroke="#000" stroke-opacity="0.35" stroke-width="0.015"')
    c.part(ellipse(-0.25, 0, 0.12, 0.08), "#0b0b0c")  # roof intake
    # shark fin, engine cover louvres, wing, tail light bar
    c.part(poly([(-0.45, -0.02), (-2.0, -0.025), (-2.0, 0.025), (-0.45, 0.02)]), "#151517")
    c.paint(poly([(-0.45, -0.012), (-2.0, -0.015), (-2.0, 0.015), (-0.45, 0.012)]))
    for s in (-1, 1):
        louvres(c, -1.0, -1.55, s * 0.18, s * 0.5, 6)
    wing(c, -1.82, -2.12, 0.92)
    c.part(smooth_closed([(-2.12, -0.85), (-2.16, 0), (-2.12, 0.85), (-2.15, 0.85), (-2.19, 0), (-2.15, -0.85)], 0.5), "#e3261d")
    mirror(c, 0.62, 0.74, 0.8)
    return c


def speedster():
    """Open-top mid-engined hypercar, in the spirit of a Carrera GT: a low windscreen, open cockpit, two
    humps flowing back from the seats over a slatted engine cover, a deployable rear wing."""
    c = Car()
    half = [(2.2, 0.0), (2.17, 0.4), (2.05, 0.68), (1.8, 0.88), (1.4, 0.93), (0.9, 0.88), (0.2, 0.84), (-0.6, 0.88),
            (-1.2, 0.98), (-1.8, 0.95), (-2.08, 0.82), (-2.16, 0.55), (-2.18, 0.0)]
    body = smooth_closed(sym(half))
    c.paint(body)
    body_shading(c, body, bulges=[(1.35, -0.64, 0.55, 0.2, 0.36), (1.35, 0.64, 0.55, 0.2, 0.36), (-1.3, -0.75, 0.65, 0.18, 0.38),
                                  (-1.3, 0.75, 0.65, 0.18, 0.38)],
                 streaks=[(1.55, -0.3, 0.5, 0.04, 0.35)])
    sclip = f'clip-path="url(#clip{len(c.defs) - 1})"'
    run = nose_run(catmull_pts(sym(half), 1.0), 1.5)
    front_face(c, run, 0.12, sclip)
    intake(c, run, 0.02, 0.09, -0.36, 0.36)
    shut_line(c, [(0.9, -0.62), (1.6, -0.6)] + [p for p in inset(run, 0.16) if abs(p[1]) < 0.6] + [(1.6, 0.6), (0.9, 0.62)], 0.4)
    for s in (-1, 1):
        lamp(c, run, 0.03, 0.19, *sorted((s * 0.4, s * 0.85)), x_min=1.8)
    for s in (-1, 1):
        c.part(smooth_closed([(-0.55, s * 0.86), (-1.0, s * 0.97), (-1.05, s * 0.82), (-0.65, s * 0.78)], 0.5), "url(#carbon)")  # intakes
    # low screen, open two-seat cockpit, carbon tub, seats
    c.part(smooth_closed([(0.85, -0.66), (0.9, 0), (0.85, 0.66), (0.42, 0.62), (0.45, 0), (0.42, -0.62)], 0.6), "url(#glass)")
    glass_highlight(c, [(0.8, -0.5), (0.85, -0.1), (0.6, -0.05), (0.5, -0.4)], 0.14)
    c.part(smooth_closed([(0.42, -0.62), (0.45, 0), (0.42, 0.62), (-0.5, 0.64), (-0.6, 0), (-0.5, -0.64)], 0.6), "#141416")
    for s in (-1, 1):
        c.part(smooth_closed([(0.1, s * 0.12), (0.12, s * 0.3), (0.1, s * 0.5), (-0.45, s * 0.48), (-0.48, s * 0.3), (-0.45, s * 0.12)], 0.6),
               "#2a2b2e")
        c.add("part", f'<path d="{ellipse(0.3, s * 0.3, 0.09, 0.09)}" fill="none" stroke="#000" stroke-width="0.02"/>')
    c.part(poly([(0.42, -0.04), (-0.5, -0.04), (-0.5, 0.04), (0.42, 0.04)]), "url(#carbon)")
    # the two humps behind the seats, slatted engine cover between them, wing
    for s in (-1, 1):
        h = smooth_closed([(-0.5, s * 0.14), (-0.46, s * 0.3), (-0.5, s * 0.46), (-1.6, s * 0.36), (-1.75, s * 0.3), (-1.6, s * 0.24)], 0.7)
        c.paint(h)
        c.shade(ellipse(-0.95, s * 0.27, 0.42, 0.05), "url(#bulge)", f'opacity="0.91"')
        c.shade(h, "none", 'stroke="#000" stroke-opacity="0.35" stroke-width="0.012"')
    louvres(c, -0.75, -1.75, -0.16, 0.16, 9)
    wing(c, -1.8, -2.06, 0.75, paint=True)
    c.part(smooth_closed([(-2.1, -0.7), (-2.16, 0), (-2.1, 0.7), (-2.13, 0.7), (-2.2, 0), (-2.13, -0.7)], 0.5), "#e3261d")
    mirror(c, 0.55, 0.84, 0.9)
    return c



# ---------------------------------------------------------------------------------------------
# Rally cars drawn from Guillaume's photos (2026-12-07), measured on a 10 cm grid: a 2010s and a 2020
# rally hatch with wide arches (he dropped the older ones: "I don't want to play old ones"). Original
# designs, no liveries. half: body half width, nose to tail. screen: windscreen (x_back, x_front,
# half at the back, half at the front). roof: (x_back, x_front, half). rear: rear glass (x_back,
# x_front, half at the back, half at the front). wing: (x_back, x_front, half) or None.

RALLIES = {
    # Arches, the cheap one: smooth and plain. Round nose, soft arches, no vents, a small lip spoiler.
    "r10": {"wheels": (1.3, -1.4, 0.8), "lamps": "round", "aero": False,
            "half": [(2.0, 0), (1.98, 0.42), (1.88, 0.74), (1.66, 0.88), (1.2, 0.91), (0.6, 0.88), (-0.6, 0.88), (-1.25, 0.91),
                     (-1.8, 0.88), (-2.02, 0.72), (-2.08, 0.4), (-2.09, 0)],
            "screen": (0.35, 0.97, 0.66, 0.6), "roof": (-1.35, 0.35, 0.66), "rear": (-1.62, -1.35, 0.5, 0.6),
            "wing": None, "lip": (-2.0, -1.86, 0.7), "scoop": None, "vents": [], "louvres": None, "box": False},
    # Hybrid, the top one: all aero. Wide boxed arches, splitter and canards, bonnet and arch vents,
    # roof scoop, swan-neck wing with big endplates, diffuser fins.
    "r20": {"wheels": (1.35, -1.35, 0.84), "lamps": "swept", "aero": True,
            "half": [(2.12, 0), (2.12, 0.55), (2.02, 0.84), (1.75, 1.0), (0.95, 1.01), (0.8, 0.88), (-0.85, 0.88), (-1.0, 1.0),
                     (-1.82, 1.0), (-1.98, 0.86), (-2.02, 0.45), (-2.04, 0)],
            "screen": (0.5, 1.05, 0.64, 0.58), "roof": (-1.25, 0.5, 0.6), "rear": (-1.75, -1.25, 0.48, 0.58),
            "wing": (-2.3, -1.9, 0.98), "scoop": (-0.55, -0.05, 0.13), "vents": [(1.22, 1.68, 0.3, 0.56)],
            "louvres": (1.05, 1.6), "box": True},
}


def rally_era(rid):
    e = RALLIES[rid]
    c = Car()
    fx, rx, ty = e["wheels"]
    wheels(c, fx, rx, (0.33, 0.26), (0.33, 0.26), ty, ty)
    half = e["half"]
    body = smooth_closed(sym(half), 0.45)
    c.paint(body)
    # layer 1: glass: windscreen, roof between, rear glass
    c.at(1)
    sx0, sx1, sh0, sh1 = e["screen"]
    rx0, rx1, rh0, rh1 = e["rear"]
    house = smooth_closed([(sx1, -sh1), (sx1 + 0.04, 0), (sx1, sh1), (sx0, sh0), (rx1, rh1), (rx0, rh0), (rx0 - 0.02, 0), (rx0, -rh0), (rx1, -rh1),
                           (sx0, -sh0)], 0.45)
    c.part(house, "url(#glass)")
    glass_highlight(c, [(sx1 - 0.05, -sh1 + 0.08), (sx1 - 0.02, -0.1), (sx0 + 0.15, 0.0), (sx0 + 0.08, -sh0 + 0.1)], 0.12)
    ro0, ro1, rh = e["roof"]
    roof = smooth_closed([(ro1, -rh + 0.04), (ro1 + 0.01, 0), (ro1, rh - 0.04), (ro0, rh - 0.04), (ro0 - 0.01, 0), (ro0, -rh + 0.04)], 0.5)
    c.paint(roof)
    c.shade(roof, "none", 'stroke="#000" stroke-opacity="0.35" stroke-width="0.015"')
    # layer 2: panels: bonnet shut lines, box arches, scoop, vents
    c.at(2)
    for sg in (-1, 1):
        c.line(f"M{sx1 + 0.08:.3f},{sg * (sh1 + 0.02):.3f} L{half[1][0] - 0.12:.3f},{sg * (half[1][1] - 0.05):.3f}", "#000", 0.01,
               extra='stroke-opacity="0.35"')
        if e["box"]:
            c.line(f"M1.65,{sg * 0.84:.3f} L0.9,{sg * 0.84:.3f} M-0.9,{sg * 0.84:.3f} L-1.85,{sg * 0.84:.3f}", "#000", 0.01, extra='stroke-opacity="0.45"')
        for x0, x1, y0, y1 in e["vents"]:
            c.part(smooth_closed([(x1, sg * y0), (x1, sg * y1), (x0, sg * y1), (x0, sg * y0)], 0.4), "#0d0d0f")
    if e["scoop"]:
        x0, x1, w = e["scoop"]
        c.part(smooth_closed([(x1, -w), (x1 + 0.02, 0), (x1, w), (x0, w * 0.9), (x0 - 0.02, 0), (x0, -w * 0.9)], 0.5), "#16171a")
        c.part(poly([(x1 - 0.02, -w * 0.7), (x1 + 0.01, -w * 0.7), (x1 + 0.01, w * 0.7), (x1 - 0.02, w * 0.7)]), "#000")
    if e["louvres"] and not e.get("aero"):
        louvres(c, e["louvres"][1], e["louvres"][0], -0.3, 0.3, 6)
    if e.get("aero"):
        lx0, lx1 = e["louvres"]
        for sg in (-1, 1):
            louvres(c, lx0, lx1, sg * 0.66, sg * 0.86, 7)
            # arch exit vents behind each wheel
            c.part(smooth_closed([(fx - 0.38, sg * 0.98), (fx - 0.5, sg * 0.99), (fx - 0.52, sg * 0.78), (fx - 0.4, sg * 0.8)], 0.4), "#0d0d0f")
            c.part(smooth_closed([(rx - 0.4, sg * 0.98), (rx - 0.5, sg * 0.99), (rx - 0.52, sg * 0.8), (rx - 0.42, sg * 0.8)], 0.4), "#0d0d0f")
    # layer 3: lights, mirrors, mud flaps, wing
    c.at(3)
    nose, tail = half[0][0], half[-1][0]
    run = nose_run(catmull_pts(sym(half), 0.45), nose - 0.6)
    rcid = f"rface{len(c.defs)}"
    c.defs.append(f'<clipPath id="{rcid}"><path d="{body}"/></clipPath>')
    front_face(c, run, 0.12, f'clip-path="url(#{rcid})"')
    intake(c, run, 0.02, 0.1 if e.get("aero") else 0.08, -0.4, 0.4)
    for sg in (-1, 1):
        if e["lamps"] == "fog":
            c.part(poly([(nose - 0.04, sg * 0.42), (nose + 0.0, sg * 0.42), (nose + 0.0, sg * 0.7), (nose - 0.04, sg * 0.7)]), "#e8eef2")
            c.part(ellipse(nose - 0.02, sg * 0.22, 0.05, 0.1), "url(#lens)")
        elif e["lamps"] == "round":
            lamp(c, run, 0.03, 0.18, *sorted((sg * 0.4, sg * 0.84)), x_min=nose - 0.32)
        else:
            lamp(c, run, 0.03, 0.19, *sorted((sg * 0.46, sg * 0.92)), x_min=nose - 0.36)
        c.part(poly([(tail + 0.06, sg * 0.45), (tail + 0.02, sg * 0.45), (tail + 0.02, sg * 0.72), (tail + 0.06, sg * 0.72)]), "#d42019")
        c.part(poly([(rx - 0.42, sg * (ty - 0.08)), (rx - 0.46, sg * (ty - 0.08)), (rx - 0.46, sg * (ty + 0.12)), (rx - 0.42, sg * (ty + 0.12))]), "#111")
    if e.get("lip"):
        x0, x1, hw = e["lip"]
        lip = smooth_closed([(x1, -hw), (x1 + 0.02, 0), (x1, hw), (x0, hw - 0.04), (x0 - 0.02, 0), (x0, -hw + 0.04)], 0.5)
        c.paint(lip)
        c.shade(lip, "none", 'stroke="#000" stroke-opacity="0.4" stroke-width="0.012"')
    if e.get("aero"):
        # front splitter lip and canards, diffuser fins poking out at the back
        c.part(smooth_closed([(nose + 0.08, -0.8), (nose + 0.1, 0), (nose + 0.08, 0.8), (nose - 0.02, 0.86), (nose - 0.02, -0.86)], 0.3), "url(#carbon)")
        for sg in (-1, 1):
            for dx in (0.0, 0.13):
                c.part(poly([(1.98 - dx, sg * (0.88 - dx * 0.5)), (1.9 - dx, sg * (1.06 - dx * 0.3)), (1.84 - dx, sg * (1.04 - dx * 0.3)),
                             (1.9 - dx, sg * (0.86 - dx * 0.5))]), "#0b0b0c")
            for y in (0.2, 0.45):
                c.part(poly([(tail - 0.02, sg * (y - 0.015)), (tail - 0.12, sg * (y - 0.015)), (tail - 0.12, sg * (y + 0.015)), (tail - 0.02, sg * (y + 0.015))]), "#0b0b0c")
            # swan-neck uprights
            c.part(poly([(-1.82, sg * 0.36), (-2.12, sg * 0.36), (-2.12, sg * 0.4), (-1.82, sg * 0.4)]), "#0b0b0c")
    if e["wing"]:
        x0, x1, hw = e["wing"]
        wing(c, x1, x0, hw, plate=0.07 if e.get("aero") else 0.04, paint=True)
    mirror(c, sx1 - 0.15, sh1 + 0.22, 0.9)
    # layer 4: shading
    c.at(4)
    body_shading(c, body, bulges=[(fx, -0.78, 0.36, 0.08, 0.32), (fx, 0.78, 0.36, 0.08, 0.32), (rx, -0.78, 0.45, 0.08, 0.32), (rx, 0.78, 0.45, 0.08, 0.32)],
                 streaks=[((sx1 + nose) / 2, -0.3, 0.35, 0.05, 0.3)], edge=0.12)
    return c


def pane(xf, xb, hf, hb, r=0.1, bow_f=0.04, bow_b=0.03, bow_s=0.01):
    """A clean rounded panel (a pane of glass, a roof) from x = xf (front, half width hf) back to xb
    (half width hb): edges bowed slightly outward, corners rounded with radius r. No wobble."""
    def side(sg):
        return (f"Q{(xf + xb) / 2:.4f},{sg * ((hf + hb) / 2 + bow_s):.4f} ")
    d = (f"M{xf - r:.4f},{-hf:.4f} Q{xf:.4f},{-hf:.4f} {xf + bow_f * 0.2:.4f},{-hf + r:.4f} "
         f"Q{xf + bow_f:.4f},0 {xf + bow_f * 0.2:.4f},{hf - r:.4f} Q{xf:.4f},{hf:.4f} {xf - r:.4f},{hf:.4f} "
         f"{side(1)}{xb + r:.4f},{hb:.4f} Q{xb:.4f},{hb:.4f} {xb - bow_b * 0.2:.4f},{hb - r:.4f} "
         f"Q{xb - bow_b:.4f},0 {xb - bow_b * 0.2:.4f},{-hb + r:.4f} Q{xb:.4f},{-hb:.4f} {xb + r:.4f},{-hb:.4f} "
         f"{side(-1)}{xf - r:.4f},{-hf:.4f} Z")
    return d


def clean_hatch(rid):
    """A modern rally hatch drawn clean (Guillaume, 2026-12-08, on the garage cars: "it's also about
    cleanliness"): one smooth outline with the arches flared over the wheels, tyres tucked under it,
    no stray ticks or loose lines, a glasshouse of separate panes (windscreen, side glass, rear glass)
    round a gently crowned roof, glass that reflects the sky instead of black holes, shading as smooth
    gradients rather than blurred smudges, and only the panel lines a real car shows from above."""
    e = RALLIES[rid]
    c = Car()
    aero = e.get("aero")
    nose, tail = 2.04, -2.08
    fx, rx = 1.3, -1.4
    # half outline, nose to tail: bumper corner, front arch flared round the wheel, straight door, rear arch
    w = 0.97 if aero else 0.93
    half = [(nose, 0.0), (nose - 0.02, 0.38), (nose - 0.07, 0.6), (nose - 0.17, 0.74), (fx + 0.38, 0.83), (fx + 0.22, w - 0.01),
            (fx, w), (fx - 0.24, w - 0.01), (fx - 0.42, 0.86), (0.4, 0.85), (-0.6, 0.85), (rx + 0.42, 0.87), (rx + 0.24, w),
            (rx, w + 0.005), (rx - 0.26, w - 0.02), (rx - 0.45, 0.88), (tail + 0.1, 0.74), (tail + 0.02, 0.5), (tail, 0.0)]
    loop = catmull_pts(sym(half), 0.55)
    body = path_of(loop) + " Z"
    for sx in (fx, rx):
        for sg in (-1, 1):
            tyre(c, sx, sg * 0.74, 0.33, 0.26)
    c.paint(body)
    cid = f"hclip{len(c.defs)}"
    c.defs.append(f'<clipPath id="{cid}"><path d="{body}"/></clipPath>')
    clip = f'clip-path="url(#{cid})"'
    c.defs.append('''<linearGradient id="hside" x1="0" y1="-1" x2="0" y2="1" gradientUnits="userSpaceOnUse">
  <stop offset="0" stop-color="#000" stop-opacity="0.42"/><stop offset="0.09" stop-color="#000" stop-opacity="0.12"/>
  <stop offset="0.2" stop-color="#000" stop-opacity="0"/><stop offset="0.8" stop-color="#000" stop-opacity="0"/>
  <stop offset="0.91" stop-color="#000" stop-opacity="0.12"/><stop offset="1" stop-color="#000" stop-opacity="0.42"/>
</linearGradient>
<linearGradient id="hends" x1="-2.1" y1="0" x2="2.1" y2="0" gradientUnits="userSpaceOnUse">
  <stop offset="0" stop-color="#000" stop-opacity="0.35"/><stop offset="0.05" stop-color="#000" stop-opacity="0"/>
  <stop offset="0.95" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.3"/>
</linearGradient>
<linearGradient id="hsky" x1="0" y1="0" x2="1" y2="0.4" gradientUnits="objectBoundingBox">
  <stop offset="0" stop-color="#ffffff" stop-opacity="0"/><stop offset="0.5" stop-color="#cfe2ee" stop-opacity="0.22"/>
  <stop offset="1" stop-color="#ffffff" stop-opacity="0.04"/>
</linearGradient>
<radialGradient id="hcrown" cx="0.5" cy="0.5" r="0.5">
  <stop offset="0" stop-color="#fff" stop-opacity="0.22"/><stop offset="0.7" stop-color="#fff" stop-opacity="0.06"/>
  <stop offset="1" stop-color="#000" stop-opacity="0.08"/>
</radialGradient>
<linearGradient id="hglass" x1="0" y1="-0.8" x2="0" y2="0.8" gradientUnits="userSpaceOnUse">
  <stop offset="0" stop-color="#11181e"/><stop offset="0.3" stop-color="#2a3a46"/><stop offset="0.5" stop-color="#22303a"/>
  <stop offset="1" stop-color="#0f151a"/>
</linearGradient>''')
    # shading: sides and ends roll away from the light, arches crest and catch it (smooth, not smudged)
    c.at(4)
    c.shade(body, "url(#hside)", clip)
    c.shade(body, "url(#hends)", clip)
    for sx in (fx, rx):
        for sg in (-1, 1):
            c.shade(ellipse(sx, sg * (w - 0.17), 0.36, 0.07), "url(#bulge)", clip)
    # panel lines: bonnet shut line and the shoulder where each arch meets the door
    c.at(2)
    run = nose_run(loop, nose - 0.6)
    bon = [p for p in inset(run, 0.14) if abs(p[1]) < 0.64]
    shut_line(c, [(0.97, -0.66), (nose - 0.25, -0.66)] + bon + [(nose - 0.25, 0.66), (0.97, 0.66)], 0.4)
    for sg in (-1, 1):
        for x0, x1 in ((fx + 0.42, fx - 0.44), (rx + 0.44, rx - 0.46)):
            xm = (x0 + x1) / 2
            c.line(f"M{x0:.3f},{sg * 0.82:.3f} Q{xm:.3f},{sg * 0.78:.3f} {x1:.3f},{sg * 0.83:.3f}", "#000", 0.01, extra='stroke-opacity="0.28"')
            c.line(f"M{x0:.3f},{sg * 0.805:.3f} Q{xm:.3f},{sg * 0.765:.3f} {x1:.3f},{sg * 0.815:.3f}", "#fff", 0.008, extra='stroke-opacity="0.3"')
    if aero:
        # the top car's aero, kept tidy: two bonnet vents with slats, louvres over the front arches,
        # a carbon splitter lip that follows the nose
        c.at(3)
        for sg in (-1, 1):
            v = pane(1.64, 1.28, 0.17, 0.19, 0.05, 0.01, 0.01, 0.01)
            c.add("part", f'<g transform="translate(0,{sg * 0.3})"><path d="{v}" fill="#0d0e10"/></g>')
            for k in range(4):
                xx = 1.34 + k * 0.08
                c.add("part", f'<path d="M{xx:.3f},{sg * 0.3 - 0.15:.3f} L{xx:.3f},{sg * 0.3 + 0.15:.3f}" stroke="#2c2f33" stroke-width="0.022"/>')
        c.part(band(run, -0.06, 0.0, -0.86, 0.86), "url(#carbon)")
    # glasshouse: windscreen, side glass, rear glass round the roof, thin seals, sky reflections
    c.at(1)
    ws_f, ws_b, ro_b, rg_b = 0.98, 0.28, -1.32, -1.66
    house = pane(ws_f, rg_b, 0.68, 0.64, 0.16, 0.06, 0.03, 0.06)
    c.part(house, "url(#hglass)")
    c.part(house, "url(#hsky)")
    c.shade(house, "none", 'stroke="#000" stroke-opacity="0.55" stroke-width="0.01"')
    roof = pane(ws_b, ro_b, 0.6, 0.6, 0.12, 0.04, 0.03, 0.025)
    c.paint(roof)
    c.at(4)
    c.shade(roof, "url(#hcrown)")
    c.at(1)
    c.shade(roof, "none", 'stroke="#000" stroke-opacity="0.35" stroke-width="0.01"')
    # B pillar: a thin seam across the side glass
    c.at(4)
    for sg in (-1, 1):
        c.paint(poly([(-0.4, sg * 0.59), (-0.46, sg * 0.59), (-0.48, sg * 0.755), (-0.42, sg * 0.755)]))
    c.at(3)
    # roof scoop on the top car, rear spoiler over the hatch
    if e["scoop"]:
        c.part(smooth_closed([(-0.08, -0.12), (-0.06, 0), (-0.08, 0.12), (-0.5, 0.11), (-0.52, 0), (-0.5, -0.11)], 0.5), "#16181b")
        c.part(poly([(-0.07, -0.08), (-0.11, -0.08), (-0.11, 0.08), (-0.07, 0.08)]), "#050506")
    if e["wing"]:
        # the big wing standing out past the tail
        x0, x1, hw = e["wing"]
        wing(c, x1, x0, hw, plate=0.06, paint=True)
        wg = smooth_closed([(-1.62, -0.66), (-1.6, 0), (-1.62, 0.66), (-1.78, 0.62), (-1.79, 0), (-1.78, -0.62)], 0.4)
    else:
        wg = smooth_closed([(-1.62, -0.66), (-1.6, 0), (-1.62, 0.66), (-1.78, 0.62), (-1.79, 0), (-1.78, -0.62)], 0.4)
    c.paint(wg)
    c.shade(wg, "none", 'stroke="#000" stroke-opacity="0.45" stroke-width="0.01"')
    c.at(4)
    c.shade(poly([(-1.61, -0.6), (-1.64, -0.6), (-1.64, 0.6), (-1.61, 0.6)]), "#ffffff", 'opacity="0.25"')
    c.at(3)
    # front: bumper face, grille, swept lamps; tail lamps wrapped round the rear corners
    front_face(c, run, 0.12, clip)
    intake(c, run, 0.02, 0.1 if aero else 0.08, -0.42, 0.42)
    for sg in (-1, 1):
        lamp(c, run, 0.03, 0.18, *sorted((sg * 0.44, sg * 0.8)), x_min=nose - 0.3)
    rear = [(x, y) for x, y in loop if x < tail + 0.4]
    rear = sorted([p for p in rear if p[1] < 0], key=lambda p: -p[0]) + sorted([p for p in rear if p[1] >= 0], key=lambda p: p[0])
    for sg in (-1, 1):
        c.part(band(rear, 0.015, 0.07, *sorted((sg * 0.5, sg * 0.8))), "#c81e17", 'stroke="#5a0b08" stroke-width="0.008"')
    # mirrors: body-coloured caps on the doors at the foot of the A pillars
    for sg in (-1, 1):
        m = smooth_closed([(ws_f - 0.12, sg * 0.83), (ws_f - 0.17, sg * 0.95), (ws_f - 0.28, sg * 0.96), (ws_f - 0.27, sg * 0.83)], 0.8)
        c.paint(m)
        c.shade(m, "none", 'stroke="#000" stroke-opacity="0.4" stroke-width="0.01"')
    c.shade(body, "none", 'stroke="#000" stroke-opacity="0.55" stroke-width="0.01"')
    return c

CARS = {"dart": coupe, "wedge": wedge, "formula": formula, "bubble": roadster, "muscle": muscle,
        "rally": rally, "proto": proto, "pickup": speedster,
        **{rid: (lambda k: (lambda: rally_era(k)))(rid) for rid in RALLIES}}
CARS["r10"] = lambda: clean_hatch("r10")
CARS["r20"] = lambda: clean_hatch("r20")


# ---------------------------------------------------------------------------------------------
# Rendering (headless Chromium through Playwright)


RENDER_JS = r"""
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
  const jobs = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
  const b = await chromium.launch();
  const pg = await b.newPage();
  for (const j of jobs) {
    await pg.setViewportSize({ width: j.w, height: j.h });
    await pg.setContent('<html><body style="margin:0;background:transparent">' + fs.readFileSync(j.svg, 'utf8') + '</body></html>');
    await pg.screenshot({ path: j.png, omitBackground: true, clip: { x: 0, y: 0, width: j.w, height: j.h } });
  }
  await b.close();
})();
"""


def render_svgs(jobs):
    """jobs: [(svg_text, png_path, w, h)], drawn by headless Chromium (Node's Playwright)."""
    import json
    import subprocess
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        lst = []
        for k, (svg, path, w, h) in enumerate(jobs):
            f = os.path.join(tmp, f"{k}.svg")
            with open(f, "w") as fh:
                fh.write(svg)
            lst.append({"svg": f, "png": os.path.abspath(path), "w": w, "h": h})
        jf = os.path.join(tmp, "jobs.json")
        with open(jf, "w") as fh:
            json.dump(lst, fh)
        js = os.path.join(tmp, "render.js")
        with open(js, "w") as fh:
            fh.write(RENDER_JS)
        env = dict(os.environ)
        root = subprocess.run(["npm", "root", "-g"], capture_output=True, text=True).stdout.strip()
        env["NODE_PATH"] = root + (":" + env["NODE_PATH"] if env.get("NODE_PATH") else "")
        subprocess.run(["node", js, jf], check=True, env=env)


def tint(png, mask, out, paint=(1.0, 0.48, 0.1), ref=0.75, bg=(70, 74, 80)):
    """What the game's car_paint shader does, for previews."""
    from PIL import Image
    c = Image.open(png).convert("RGBA")
    m = Image.open(mask).convert("L").resize(c.size)
    px, mp = c.load(), m.load()
    for j in range(c.size[1]):
        for i in range(c.size[0]):
            r, g, b, a = px[i, j]
            k = mp[i, j] / 255
            if k <= 0 or a == 0:
                continue
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255
            f = max(0.0, min(1.6, lum / ref))
            hl = max(0.0, min(1.0, (lum - 0.8) / 0.2))
            pr = [(paint[q] * f) * (1 - hl) + hl for q in range(3)]
            px[i, j] = tuple(int(255 * min(1, (1 - k) * v / 255 + k * pv)) for v, pv in zip((r, g, b), pr)) + (a,)
    back = Image.new("RGBA", c.size, bg + (255,))
    back.alpha_composite(c)
    back.convert("RGB").save(out)


if __name__ == "__main__":
    args = sys.argv[1:]
    preview = None
    if "--preview" in args:
        i = args.index("--preview")
        preview = args[i + 1]
        del args[i:i + 2]
    if "--detail" in args:
        i = args.index("--detail")
        DETAIL = int(args[i + 1])
        del args[i:i + 2]
    ids = args or list(CARS)
    import tempfile
    import numpy as np
    from PIL import Image
    from bake import bake
    tmp = tempfile.mkdtemp()
    sizes = [(1, ""), (2, "_big")] if preview else [(1, "")]
    jobs = []
    for cid in ids:
        car = CARS[cid]()
        jobs.append((car.svg("mask"), os.path.join(OUT, cid + "_mask.png"), W_PX, H_PX))
        for k, tag in sizes:
            for mode in ("flat", "flat_clean", "glass", "mask"):
                jobs.append((car.svg(mode, k), os.path.join(tmp, f"{cid}{tag}_{mode}.png"), W_PX * k, H_PX * k))
    render_svgs(jobs)
    # light each drawing (tools/cars/bake.py): the race sprite keeps its fine edge, the showroom one not
    for cid in ids:
        for k, tag in sizes:
            ld = lambda m: np.array(Image.open(os.path.join(tmp, f"{cid}{tag}_{m}.png")).convert("RGBA"))
            glass, mask = ld("glass"), ld("mask")
            for mode, name in (("flat", ""), ("flat_clean", "_show")):
                lit = Image.fromarray(bake(ld(mode), glass, mask, k))
                if tag:
                    os.makedirs(preview, exist_ok=True)
                    lit.save(os.path.join(preview, f"{cid}_big{name}.png"))
                    Image.fromarray(mask).save(os.path.join(preview, f"{cid}_big_mask.png"))
                else:
                    lit.save(os.path.join(OUT, f"{cid}{name}.png"))
    if preview:
        for cid in ids:
            tint(os.path.join(preview, cid + "_big.png"), os.path.join(preview, cid + "_big_mask.png"),
                 os.path.join(preview, cid + "_orange.png"))
            tint(os.path.join(preview, cid + "_big_show.png"), os.path.join(preview, cid + "_big_mask.png"),
                 os.path.join(preview, cid + "_orange_show.png"), bg=(236, 234, 230))
    print("drew", ", ".join(ids))
