"""Skidit's cars drawn directly as top-down 2D illustrations (SVG), rendered to the game's sprites.

Guillaume, 2026-12-06: after the 3D attempts, "Ok draw the top down 2d version". The game only ever
sees the cars from above, so each car is drawn from above with real proportions, glass, panels, vents,
wings and lights where real cars have them, inspired by the most exciting real cars (original designs,
no badges).

    python3 tools/cars/draw_cars.py [car ...]           (from the skid-circuit folder; uses Playwright)

Writes, in `cars/`: <id>.png (paint drawn in grey, nose to the right) and <id>_mask.png (white where
the paint is, for the car_paint shader), 600x300 px, 120 px per metre (as the 3D renders were).
`--preview DIR` also writes a large orange version of each car to DIR, to look at.
Drawing units are metres: x forward (nose at +2.15), y to the side, car centre at 0, 0.
"""
import math
import os
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "cars")
W_PX, H_PX, PX_PER_M = 600, 300, 120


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
        out.append("<defs>" + COMMON_DEFS + "".join(self.defs) + "</defs>")
        if bg:
            out.append(f'<rect x="-2.5" y="-1.25" width="5" height="2.5" fill="{bg}"/>')
        for kind, s, layer in self.items:
            if layer > DETAIL:
                continue
            if mode == "color":
                out.append(s)
            elif kind == "paint":
                out.append(_fill_all(s, "#ffffff"))
            elif kind == "part":
                out.append(_fill_all(s, "#000000"))
        out.append("</svg>")
        return "\n".join(out)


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
# Cars


def traced(cid):
    """The body outline traced from the car's reference photo by trace.py (metres, nose +x)."""
    import json
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "traced", cid + ".json")) as f:
        return json.load(f)


def outline(cid):
    pts = [tuple(p) for p in traced(cid)["body"]]
    return "M" + " L".join(f"{x:.4f},{y:.4f}" for x, y in pts) + " Z"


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
        c.shade(ellipse(1.3, sg * 0.66, 0.6, 0.16), "#ffffff", f'opacity="0.3" filter="url(#soft2)" {clip}')
        c.shade(ellipse(-1.3, sg * 0.76, 0.6, 0.14), "#ffffff", f'opacity="0.32" filter="url(#soft2)" {clip}')
    c.shade(ellipse(-0.5, 0, 0.6, 0.4), "#ffffff", f'opacity="0.3" filter="url(#soft2)" {clip}')
    c.at(2)
    # two big outlets in the bonnet
    for sg in (-1, 1):
        o = smooth_closed([(1.98, sg * 0.15), (1.98, sg * 0.45), (1.5, sg * 0.48), (1.47, sg * 0.18)], 0.2)
        c.part(o, "#0a0a0b")
        for k in range(3):
            x = 1.86 - k * 0.13
            c.line(f"M{x:.3f},{sg * 0.18:.3f} L{x - 0.01:.3f},{sg * 0.45:.3f}", "#2b2c2f", 0.018, kind="part")
        c.shade(poly([(1.47, sg * 0.18), (1.5, sg * 0.48), (1.54, sg * 0.48), (1.51, sg * 0.18)]), "#ffffff", 'opacity="0.25"')
    c.at(3)
    # round headlights right at the front corners, small vents behind them
    for sg in (-1, 1):
        c.part(ellipse(1.72, sg * 0.82, 0.18, 0.14), "#0c0c0e")
        c.part(ellipse(1.73, sg * 0.82, 0.155, 0.118), "url(#lens)")
        for a in (45, 135, 225, 315):
            ra = math.radians(a)
            c.part(ellipse(1.74 + 0.08 * math.cos(ra), sg * 0.82 + 0.06 * math.sin(ra), 0.02, 0.014), "#ffffff")
        c.part(ellipse(1.75, sg * 0.82, 0.035, 0.03), "#f4f8ff")
        c.part(smooth_closed([(1.55, sg * 0.84), (1.4, sg * 0.86), (1.36, sg * 0.92), (1.52, sg * 0.92)], 0.4), "#0a0a0b")
    c.at(1)
    # cabin: windscreen with a curved front edge, side glass strips, roof, dark rear deck
    for sg in (-1, 1):
        c.part(smooth_closed([(0.5, sg * 0.84), (0.1, sg * 0.78), (-0.6, sg * 0.73), (-1.4, sg * 0.66), (-1.3, sg * 0.6),
                              (-0.6, sg * 0.61), (0.05, sg * 0.62)], 0.5), "url(#glass_x)")
        c.line(f"M0.3,{sg * 0.83:.3f} Q-0.5,{sg * 0.82:.3f} -1.25,{sg * 0.72:.3f}", "#000", 0.025, kind="part", extra='stroke-opacity="0.6"')
    ws = smooth_closed([(0.98, 0.0), (0.92, 0.45), (0.78, 0.68), (0.5, 0.84), (0.0, 0.66), (-0.02, 0.0), (0.0, -0.66),
                        (0.5, -0.84), (0.78, -0.68), (0.92, -0.45)], 0.9)
    c.part(ws, "url(#glass)")
    c.shade(ws, "none", 'stroke="#000" stroke-width="0.025"')
    c.at(4)
    glass_highlight(c, [(0.9, -0.4), (0.95, -0.05), (0.55, 0.05), (0.2, -0.1), (0.2, -0.45)], 0.1)
    c.at(1)
    roof = smooth_closed([(0.0, -0.6), (-0.02, 0), (0.0, 0.6), (-1.02, 0.58), (-1.05, 0), (-1.02, -0.58)], 0.7)
    c.paint(roof)
    c.at(4)
    c.shade(ellipse(-0.5, 0, 0.55, 0.32), "#ffffff", 'opacity="0.28" filter="url(#soft2)"')
    c.at(1)
    for sg in (-1, 1):
        c.line(f"M-0.15,{sg * 0.22:.3f} L-0.95,{sg * 0.22:.3f}", "#000", 0.02, extra='stroke-opacity="0.12" filter="url(#soft)"')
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
        c.shade(ellipse(x, y, rx, ry), "#ffffff", f'opacity="{op}" filter="url(#soft2)" {clip}')
    for x, y, rx, ry, op in dips:
        c.shade(ellipse(x, y, rx, ry), "#000000", f'opacity="{op}" filter="url(#soft2)" {clip}')
    for x, y, rx, ry, op in streaks:
        c.shade(ellipse(x, y, rx, ry), "#ffffff", f'opacity="{op}" filter="url(#soft)" {clip}')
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
    for s in (-1, 1):
        c.part(poly([(x + 0.03, s * (y - 0.06)), (x - 0.03, s * (y - 0.06)), (x - 0.03, s * (y + 0.04)), (x + 0.03, s * (y + 0.04))]),
               "#141416")
        m = smooth_closed([(x + 0.07 * size, s * (y + 0.04)), (x + 0.03 * size, s * (y + 0.17 * size)), (x - 0.1 * size, s * (y + 0.16 * size)),
                           (x - 0.12 * size, s * (y + 0.05))])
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
    c.shade(smooth_closed(pts), "#ffffff", f'opacity="{op}" filter="url(#soft2)"')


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
    c.shade(ellipse(-0.1, 0, 1.4, 0.4), "#ffffff", f'opacity="0.14" filter="url(#soft2)" {clip}')
    for sg in (-1, 1):
        c.shade(ellipse(1.9, sg * 0.55, 0.4, 0.2), "#ffffff", f'opacity="0.18" filter="url(#soft2)" {clip}')
        c.shade(ellipse(-1.3, sg * 0.75, 0.7, 0.12), "#ffffff", f'opacity="0.22" filter="url(#soft2)" {clip}')
    c.at(2)
    # nose creases and slim lamps in the front corners
    for sg in (-1, 1):
        c.at(2)
        for a, b, col, op in (((2.2, sg * 0.3), (1.65, sg * 0.42), "#000", 0.4), ((2.2, sg * 0.32), (1.65, sg * 0.44), "#fff", 0.3),
                              ((2.05, sg * 0.66), (1.45, sg * 0.82), "#000", 0.35)):
            c.line(f"M{a[0]},{a[1]} L{b[0]},{b[1]}", col, 0.012, extra=f'stroke-opacity="{op}"')
        c.at(3)
        c.part(poly([(2.02, sg * 0.64), (1.76, sg * 0.86), (1.72, sg * 0.84), (1.98, sg * 0.62)]), "#0c0c0e")
        c.part(poly([(2.0, sg * 0.65), (1.77, sg * 0.84), (1.75, sg * 0.83), (1.98, sg * 0.635)]), "#f2f7ff")
    c.at(1)
    # huge windscreen, cowl strip, long side glass, roof with two grooves
    ws = smooth_closed([(0.47, -0.62), (0.95, -0.74), (1.2, -0.77), (1.45, -0.6), (1.58, -0.34), (1.62, 0), (1.58, 0.34),
                        (1.45, 0.6), (1.2, 0.77), (0.95, 0.74), (0.47, 0.62)], 0.6)
    c.part(ws, "url(#glass)")
    c.shade(ws, "none", 'stroke="#000" stroke-width="0.025"')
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
    c.shade(ellipse(-0.8, 0.22, 0.4, 0.05), "#ffffff", 'opacity="0.35" filter="url(#soft)"')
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
        c.shade(ellipse(1.45, sg * 0.66, 0.55, 0.18), "#ffffff", f'opacity="0.3" filter="url(#soft2)" {clip}')
        c.shade(ellipse(-1.45, sg * 0.7, 0.55, 0.2), "#ffffff", f'opacity="0.3" filter="url(#soft2)" {clip}')
        c.shade(ellipse(1.3, sg * 0.42, 0.7, 0.07), "#000000", f'opacity="0.25" filter="url(#soft2)" {clip}')
        c.shade(ellipse(-1.45, sg * 0.45, 0.55, 0.07), "#000000", f'opacity="0.22" filter="url(#soft2)" {clip}')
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
        c.part(ellipse(1.99, sg * 0.64, 0.07, 0.08), "#c9ccd0")
        c.part(ellipse(2.0, sg * 0.64, 0.05, 0.06), "url(#lens)")
        c.part(ellipse(-2.0, sg * 0.6, 0.04, 0.05), "#e3261d")
    c.part(smooth_closed([(2.08, -0.28), (2.11, 0), (2.08, 0.28), (2.05, 0.28), (2.07, 0), (2.05, -0.28)], 0.6), "#111113")
    c.part(ellipse(-1.63, 0.68, 0.075, 0.075), "#d5d8db")
    c.part(ellipse(-1.63, 0.68, 0.05, 0.05), "#aeb2b7")
    c.part(ellipse(0.36, -0.86, 0.06, 0.04), "#d5d8db")
    return c


def muscle():
    """American muscle car of the late 60s: very long bonnet with a scoop, short deck, chrome bumpers
    and grille, twin racing stripes, a lip spoiler."""
    c = Car(stripes=((-0.2, -0.08), (0.08, 0.2)))
    wheels(c, 1.3, -1.32, (0.34, 0.25), (0.36, 0.33), 0.8, 0.8)
    half = [(2.17, 0.0), (2.16, 0.7), (2.05, 0.88), (1.6, 0.92), (0.7, 0.9), (-0.3, 0.9), (-1.1, 0.93), (-1.7, 0.92),
            (-2.08, 0.86), (-2.16, 0.7), (-2.17, 0.0)]
    body = smooth_closed(sym(half), 0.5)
    c.paint(body)
    body_shading(c, body, bulges=[(1.3, -0.68, 0.7, 0.14, 0.3), (1.3, 0.68, 0.7, 0.14, 0.3), (-1.35, -0.72, 0.6, 0.14, 0.32),
                                  (-1.35, 0.72, 0.6, 0.14, 0.32)],
                 streaks=[(1.4, -0.4, 0.6, 0.05, 0.3)], edge=0.14)
    c.stripes_over(body)
    # bumpers, grille, quad lamps peeking under the bonnet lip
    for x0, x1 in ((2.15, 2.24), (-2.15, -2.24)):
        c.part(smooth_closed([(x0, -0.86), (x1, -0.8), (x1, 0.8), (x0, 0.86)], 0.4), "url(#chrome)")
    c.part(poly([(2.1, -0.6), (2.16, -0.6), (2.16, 0.6), (2.1, 0.6)]), "#0b0b0c")
    for s in (-1, 1):
        for y in (0.68, 0.48):
            c.part(ellipse(2.13, s * y, 0.035, 0.07), "#e8eef2")
        c.part(poly([(-2.1, s * 0.25), (-2.15, s * 0.25), (-2.15, s * 0.75), (-2.1, s * 0.75)]), "#d42019")
        c.line(f"M1.6,{s * 0.5:.3f} L0.75,{s * 0.48:.3f}", "#000", 0.008, extra='stroke-opacity="0.35"')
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
    c.shade(ellipse(-0.3, -0.25, 0.3, 0.1), "#ffffff", 'opacity="0.25" filter="url(#soft2)"')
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
    wheels(c, 1.38, -1.3, (0.34, 0.3), (0.36, 0.34), 0.78, 0.78)
    half = [(2.22, 0.0), (2.2, 0.4), (2.12, 0.7), (1.9, 0.92), (1.55, 0.97), (1.05, 0.94), (0.7, 0.72), (-0.4, 0.74),
            (-0.8, 0.96), (-1.7, 0.98), (-2.05, 0.92), (-2.15, 0.7), (-2.17, 0.0)]
    body = smooth_closed(sym(half), 0.6)
    c.paint(body)
    body_shading(c, body, bulges=[(1.45, -0.72, 0.6, 0.17, 0.42), (1.45, 0.72, 0.6, 0.17, 0.42), (-1.3, -0.76, 0.6, 0.17, 0.42),
                                  (-1.3, 0.76, 0.6, 0.17, 0.42)],
                 dips=[(1.4, 0, 0.6, 0.38, 0.2), (-1.4, 0, 0.6, 0.4, 0.12)], streaks=[(1.7, -0.7, 0.35, 0.04, 0.35)], edge=0.14)
    for s in (-1, 1):
        c.part(poly([(2.12, s * 0.62), (1.95, s * 0.88), (1.9, s * 0.86), (2.06, s * 0.6)]), "#f2f7ff")  # light strips
        c.part(smooth_closed([(1.05, s * 0.3), (1.2, s * 0.55), (0.75, s * 0.62), (0.7, s * 0.4)], 0.5), "#0b0b0c")  # louvre vents
        c.part(smooth_closed([(-0.45, s * 0.74), (-0.8, s * 0.94), (-0.9, s * 0.8), (-0.55, s * 0.7)], 0.5), "#0b0b0c")  # side intakes
    c.part(poly([(2.2, -0.45), (2.24, -0.45), (2.24, 0.45), (2.2, 0.45)]), "url(#carbon)")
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
    mirror(c, 0.75, 0.88, 0.8)
    return c


def speedster():
    """Open-top mid-engined hypercar, in the spirit of a Carrera GT: a low windscreen, open cockpit, two
    humps flowing back from the seats over a slatted engine cover, a deployable rear wing."""
    c = Car()
    wheels(c, 1.3, -1.28, (0.34, 0.27), (0.37, 0.33), 0.8, 0.83)
    half = [(2.2, 0.0), (2.17, 0.4), (2.05, 0.68), (1.8, 0.88), (1.4, 0.93), (0.9, 0.88), (0.2, 0.84), (-0.6, 0.88),
            (-1.2, 0.98), (-1.8, 0.95), (-2.08, 0.82), (-2.16, 0.55), (-2.18, 0.0)]
    body = smooth_closed(sym(half))
    c.paint(body)
    body_shading(c, body, bulges=[(1.35, -0.64, 0.55, 0.2, 0.36), (1.35, 0.64, 0.55, 0.2, 0.36), (-1.3, -0.75, 0.65, 0.18, 0.38),
                                  (-1.3, 0.75, 0.65, 0.18, 0.38)],
                 dips=[(1.55, 0, 0.55, 0.3, 0.12)], streaks=[(1.55, -0.3, 0.5, 0.04, 0.35)])
    for s in (-1, 1):
        c.part(smooth_closed([(2.05, s * 0.46), (2.0, s * 0.72), (1.76, s * 0.8), (1.8, s * 0.56)], 0.6), "#0c0c0e")  # headlights
        c.part(smooth_closed([(2.02, s * 0.49), (1.98, s * 0.69), (1.79, s * 0.76), (1.83, s * 0.58)], 0.6), "url(#lens)")
        c.part(smooth_closed([(-0.55, s * 0.86), (-1.0, s * 0.97), (-1.05, s * 0.82), (-0.65, s * 0.78)], 0.5), "#0b0b0c")  # intakes
    c.part(smooth_closed([(2.2, -0.42), (2.23, 0), (2.2, 0.42), (2.12, 0.4), (2.15, 0), (2.12, -0.4)], 0.5), "#0b0b0c")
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
        c.shade(ellipse(-0.95, s * 0.27, 0.42, 0.05), "#ffffff", 'opacity="0.35" filter="url(#soft)"')
        c.shade(h, "none", 'stroke="#000" stroke-opacity="0.35" stroke-width="0.012"')
    louvres(c, -0.75, -1.75, -0.16, 0.16, 9)
    wing(c, -1.8, -2.06, 0.75, paint=True)
    c.part(smooth_closed([(-2.1, -0.7), (-2.16, 0), (-2.1, 0.7), (-2.13, 0.7), (-2.2, 0), (-2.13, -0.7)], 0.5), "#e3261d")
    mirror(c, 0.55, 0.84, 0.9)
    return c



# ---------------------------------------------------------------------------------------------
# Formula cars from six eras (Guillaume, 2026-12-07: "two Formula Ones from different eras because
# they're supposed to race each other"; he sent six top-down photos, 1960s to today). Each is drawn
# from measurements taken off its photo on a 10 cm grid (tyres, wings, the body's half width along
# its length), so the proportions follow the photo; the designs are kept original (no liveries).
# Then checked against published dimensions (Guillaume: "Challenge F1 shapes with online photos"):
# the ratios of wheelbase, track and width to length follow 1960s Cooper T53, Ferrari 312 (1969),
# Lotus 98T (1986), Ferrari F2002, 2019 and 2024 F1 figures; photo perspective had the 60s car too
# wide, the 1969 and 2002 wheelbases short, the 1986 tracks swapped and the 2019 car a touch wide.
# Units: metres, nose +x. tyre: (x_back, x_front, y_in, y_out). fw: front wing (x at the centre,
# x at the tips, half span, chord). rw: rear wing (x_back, x_front, half span). body: half width
# along the car, nose to tail (painted). floor: a dark floor/undertray half profile under it.

ERAS = {
    "f60": {"name": "1960s cigar", "ft": (0.93, 1.57, 0.55, 0.77), "rt": (-1.6, -0.9, 0.53, 0.8), "fw": None, "rw": None,
            "body": [(1.95, 0), (1.88, 0.14), (1.6, 0.26), (1.2, 0.32), (0.6, 0.37), (0, 0.38), (-0.6, 0.37), (-1.1, 0.32),
                     (-1.5, 0.24), (-1.85, 0.15), (-1.95, 0)], "floor": None, "cockpit": (-0.5, 0.55, 0.24), "halo": False,
            "engine": (-1.9, -0.85, 0.2), "screen": True, "fins": []},
    "f69": {"name": "1969 high wing", "ft": (0.7, 1.25, 0.55, 0.97), "rt": (-1.72, -1.12, 0.6, 1.05), "fw": None,
            "rw": (-1.67, -1.17, 0.62),
            "body": [(2.05, 0), (2.02, 0.2), (1.8, 0.3), (1.4, 0.34), (1.0, 0.37), (0.5, 0.41), (0, 0.41), (-0.5, 0.38), (-1.0, 0.31),
                     (-1.5, 0.27), (-1.95, 0.22), (-2.05, 0)], "floor": None, "cockpit": (-0.85, 0.7, 0.26), "halo": False,
            "engine": (-2.0, -1.0, 0.22), "screen": True, "fins": [(1.45, 1.72, 0.31, 0.58)]},
    "f86": {"name": "1986 turbo", "ft": (1.05, 1.7, 0.68, 1.02), "rt": (-1.7, -1.0, 0.5, 1.02), "fw": (2.1, 2.1, 0.68, 0.4),
            "rw": (-2.15, -1.6, 0.6),
            "body": [(2.12, 0), (2.06, 0.12), (1.5, 0.18), (1.0, 0.24), (0.78, 0.28), (0.74, 0.55), (0.62, 0.71), (0, 0.72),
                     (-0.6, 0.66), (-1.1, 0.48), (-1.4, 0.3), (-1.62, 0.2), (-1.66, 0)], "floor": None,
            "cockpit": (0.42, 1.0, 0.17), "halo": False, "engine": None, "screen": False, "fins": []},
    "f02": {"name": "2002 V10", "ft": (1.0, 1.6, 0.55, 0.9), "rt": (-2.0, -1.4, 0.5, 0.85), "fw": (2.12, 1.9, 0.68, 0.38),
            "rw": (-2.25, -1.85, 0.48),
            "body": [(2.15, 0), (2.1, 0.05), (1.6, 0.08), (1.0, 0.15), (0.62, 0.22), (0.56, 0.52), (0.3, 0.66), (-0.3, 0.68),
                     (-0.8, 0.6), (-1.2, 0.38), (-1.5, 0.18), (-1.75, 0.1), (-1.8, 0)], "floor": None,
            "cockpit": (-0.3, 0.36, 0.18), "halo": False, "engine": None, "screen": False, "fins": []},
    "f20": {"name": "2019 halo", "ft": (1.0, 1.55, 0.5, 0.84), "rt": (-1.95, -1.4, 0.48, 0.86), "fw": (2.25, 1.8, 0.8, 0.3),
            "rw": (-2.25, -1.75, 0.48),
            "body": [(2.2, 0), (2.15, 0.06), (1.4, 0.1), (0.62, 0.16), (0.52, 0.4), (0.35, 0.52), (0, 0.56), (-0.4, 0.5),
                     (-0.9, 0.35), (-1.3, 0.2), (-1.7, 0.12), (-1.8, 0)],
            "floor": [(0.62, 0.0), (0.6, 0.62), (0.3, 0.66), (-1.0, 0.66), (-1.55, 0.5), (-1.62, 0.0)],
            "cockpit": (-0.1, 0.45, 0.2), "halo": True, "engine": None, "screen": False, "fins": []},
    "f24": {"name": "2024 ground effect", "ft": (1.0, 1.55, 0.4, 0.8), "rt": (-1.85, -1.25, 0.42, 0.82), "fw": (2.25, 1.72, 0.8, 0.28),
            "rw": (-2.25, -1.95, 0.5),
            "body": [(2.0, 0), (1.95, 0.08), (1.2, 0.12), (0.5, 0.18), (0.45, 0.4), (0.28, 0.55), (-0.2, 0.62), (-0.6, 0.6),
                     (-1.0, 0.42), (-1.3, 0.22), (-1.7, 0.14), (-1.95, 0.1), (-2.0, 0)],
            "floor": [(0.6, 0.0), (0.6, 0.5), (0.2, 0.68), (-1.0, 0.68), (-1.5, 0.45), (-1.6, 0.0)],
            "cockpit": (-0.15, 0.45, 0.18), "halo": True, "engine": None, "screen": False, "fins": []},
}


def front_wing_shape(fw):
    """A front wing seen from above: straight across the middle, then swept back to the tips."""
    xc, xt, half, chord = fw
    top = [(xc, 0.0), (xc - (xc - xt) * 0.15, half * 0.4), (xc - (xc - xt) * 0.6, half * 0.8), (xt, half)]
    back = [(xt - chord, half), (xc - chord - (xc - xt) * 0.55, half * 0.78), (xc - chord - (xc - xt) * 0.1, half * 0.35), (xc - chord, 0.0)]
    pts = [(x, -y) for x, y in top[1:]] + [(x, -y) for x, y in back[:-1]] + [back[-1]] + list(reversed(back[:-1])) + list(reversed(top[1:])) + [top[0]]
    return smooth_closed(pts, 0.3)


def _halfw(prof, x):
    """The body's half width at x (linear along the profile)."""
    for (xa, ya), (xb, yb) in zip(prof, prof[1:]):
        if xb <= x <= xa:
            return ya + (yb - ya) * (xa - x) / max(1e-6, xa - xb)
    return 0.0


def formula_era(eid):
    e = ERAS[eid]
    c = Car()
    prof = e["body"]
    modern = e["floor"] is not None or e["fw"] is not None
    # layer 3 (drawn first, under everything): wishbones and push rods from the tub to each wheel
    c.at(3)
    for s in (-1, 1):
        for x0, x1, y0, y1 in (e["ft"], e["rt"]):
            xm, ym = (x0 + x1) / 2, (y0 + y1) / 2
            hw = max(0.12, _halfw(prof, xm) * 0.8)
            for dx_in, dx_out in ((0.28, 0.08), (-0.3, -0.08)):
                c.line(f"M{xm + dx_in:.3f},{s * hw:.3f} L{xm + dx_out:.3f},{s * (y0 + 0.02):.3f}", "#1a1b1e", 0.035, kind="part")
            if eid in ("f60", "f69"):
                c.line(f"M{xm:.3f},{s * hw:.3f} L{xm:.3f},{s * (y0 + 0.02):.3f}", "#8a8f95", 0.03, kind="part")  # coil-over
    # layer 0: the outline: tyres, floor, body, wings
    c.at(0)
    for s in (-1, 1):
        for x0, x1, y0, y1 in (e["ft"], e["rt"]):
            r, w = (x1 - x0) / 2, y1 - y0
            c.at(0)
            tyre(c, (x0 + x1) / 2, s * (y0 + y1) / 2, r, w)
            c.at(3)
            yo = y1
            c.part(poly([((x0 + x1) / 2 - r * 0.7, s * yo), ((x0 + x1) / 2 + r * 0.7, s * yo), ((x0 + x1) / 2 + r * 0.7, s * (yo + 0.02)),
                         ((x0 + x1) / 2 - r * 0.7, s * (yo + 0.02))]), "#9aa0a6")
    c.at(0)
    if e["floor"]:
        c.part(smooth_closed(sym(e["floor"]), 0.4), "url(#carbon)")
    if e["engine"]:
        # an exposed engine and gearbox behind the driver (1960s): dark bay, cam covers, exhausts
        x0, x1, hw = e["engine"]
        c.at(2)
        c.part(smooth_closed(sym([(x1, 0.0), (x1, hw), (x0 + 0.1, hw * 0.8), (x0, 0.0)]), 0.5), "#1b1c1f")
        for sgn in (-1, 1):
            c.part(poly([(x1 - 0.08, sgn * 0.05), (x0 + 0.35, sgn * 0.05), (x0 + 0.35, sgn * 0.13), (x1 - 0.08, sgn * 0.13)]), "url(#chrome)")
            c.line(f"M{x0 + 0.4:.3f},{sgn * 0.16:.3f} L{x0 - 0.05:.3f},{sgn * 0.1:.3f}", "#7d8288", 0.04, kind="part")  # exhausts
        c.part(poly([(x0 + 0.3, -0.09), (x0 - 0.02, -0.07), (x0 - 0.02, 0.07), (x0 + 0.3, 0.09)]), "#3a3c40")  # gearbox
    c.at(0)
    body_pts = sym(prof)
    if e["engine"]:
        # the body stops at the engine bay: the tub, then the bay open behind it
        x1 = e["engine"][1]
        tub = [(x, y) for x, y in prof if x >= x1 - 0.05] + [(x1 - 0.05, _halfw(prof, x1 - 0.05) * 0.6), (x1 - 0.1, 0.0)]
        body_pts = sym(tub)
        c.at(0)
        c.paint(smooth_closed(sym(prof), 0.7), extra='opacity="0"')  # keeps the outline layer complete in previews
    body = smooth_closed(body_pts, 0.7)
    c.paint(body)
    if e["fw"]:
        fwd = front_wing_shape(e["fw"])
        c.paint(fwd)
        c.at(3)
        xc, xt, half, chord = e["fw"]
        for k in (0.35, 0.65):  # the wing's elements
            c.line(f"M{xt - chord * k:.3f},{-half:.3f} Q{xc - chord * k:.3f},0 {xt - chord * k:.3f},{half:.3f}", "#141416", 0.012, kind="part")
        for sgn in (-1, 1):
            c.part(poly([(xt + 0.02, sgn * half), (xt - chord - 0.04, sgn * half), (xt - chord - 0.04, sgn * (half + 0.035)), (xt + 0.02, sgn * (half + 0.035))]),
                   "#0b0b0c")
        c.at(0)
    if e["rw"]:
        x0, x1, half = e["rw"]
        wing(c, x1, x0, half, paint=True)
    for x0, x1, y0, y1 in e["fins"]:
        for sgn in (-1, 1):
            c.paint(smooth_closed([(x1, sgn * y0), (x1 - 0.03, sgn * y1), (x0, sgn * y1), (x0 + 0.02, sgn * y0)], 0.3))
    # layer 2: panels: sidepod intakes, the spine of the engine cover, the airbox
    c.at(2)
    x_pod = max((x for x, y in prof if y > 0.45), default=None)
    if x_pod is not None:
        for sgn in (-1, 1):
            w0 = _halfw(prof, x_pod - 0.02)
            c.part(smooth_closed([(x_pod - 0.02, sgn * (w0 - 0.04)), (x_pod - 0.02, sgn * 0.26), (x_pod - 0.12, sgn * 0.26), (x_pod - 0.12, sgn * (w0 - 0.06))], 0.4),
                   "#0b0b0c")
    xc0, xc1, cw = e["cockpit"]
    if modern:
        c.line(f"M{xc0 - 0.2:.3f},0 L{prof[-1][0] + 0.15:.3f},0", "#000", 0.025, kind="shade", extra='stroke-opacity="0.25"')
        c.part(ellipse(xc0 - 0.12, 0, 0.1, 0.08), "#0b0b0c")  # airbox
    # layer 1: cockpit, driver, windscreen or halo
    c.at(1)
    c.part(smooth_closed([(xc1, 0), (xc1 - 0.08, cw * 0.85), ((xc0 + xc1) / 2, cw), (xc0 + 0.05, cw * 0.9), (xc0, 0), (xc0 + 0.05, -cw * 0.9),
                          ((xc0 + xc1) / 2, -cw), (xc1 - 0.08, -cw * 0.85)], 0.7), "#0c0c0e")
    hx = xc0 + (xc1 - xc0) * (0.3 if not e["screen"] else 0.25)
    c.add("part", f'<path d="{ellipse(hx, 0, 0.14, 0.12)}" fill="#f4f4f2"/>')  # helmet
    c.add("part", f'<path d="{ellipse(hx + 0.07, 0, 0.05, 0.085)}" fill="#1c2a33"/>')  # visor
    c.line(f"M{hx - 0.13:.3f},-0.03 L{hx + 0.12:.3f},-0.03 M{hx - 0.13:.3f},0.03 L{hx + 0.12:.3f},0.03", "#d83a2a", 0.018, kind="part")
    if e["screen"]:
        c.add("part", f'<path d="M{xc1 + 0.02:.3f},{-cw * 0.95:.3f} Q{xc1 + 0.2:.3f},0 {xc1 + 0.02:.3f},{cw * 0.95:.3f}" fill="none" stroke="#a9c3d0" stroke-opacity="0.8" stroke-width="0.03"/>')
    if e["halo"]:
        c.line(smooth_closed([(xc1 + 0.05, 0), (xc1 - 0.1, cw * 0.95), (xc0 + 0.05, cw), (xc0 - 0.02, 0), (xc0 + 0.05, -cw), (xc1 - 0.1, -cw * 0.95)], 0.6),
               "#16171a", 0.05, kind="part")
        c.line(f"M{xc1 + 0.18:.3f},0 L{xc1 + 0.04:.3f},0", "#16171a", 0.05, kind="part")
    # layer 3: mirrors, rain light
    c.at(3)
    for sgn in (-1, 1):
        mx = xc1 + 0.05
        c.part(smooth_closed([(mx + 0.05, sgn * (cw + 0.04)), (mx + 0.03, sgn * (cw + 0.16)), (mx - 0.05, sgn * (cw + 0.15)), (mx - 0.04, sgn * (cw + 0.05))]),
               "#121214")
    if modern:
        c.part(poly([(prof[-1][0] - 0.02, -0.04), (prof[-1][0] - 0.08, -0.04), (prof[-1][0] - 0.08, 0.04), (prof[-1][0] - 0.02, 0.04)]), "#ff3020")
    # layer 4: shading
    c.at(4)
    widest = max(y for x, y in prof)
    xw = [x for x, y in prof if y == widest][0]
    body_shading(c, body, bulges=[(xw, -widest * 0.55, 0.45, widest * 0.18, 0.28), (xw, widest * 0.55, 0.45, widest * 0.18, 0.28)],
                 streaks=[((prof[0][0] + xc1) / 2, -0.03, 0.4, 0.025, 0.4)], edge=0.08)
    return c


for _eid in ERAS:
    globals()["formula_" + _eid] = (lambda k: (lambda: formula_era(k)))(_eid)


# ---------------------------------------------------------------------------------------------
# Rally cars from three eras, drawn from Guillaume's photos (2026-12-07: an 80s Group B quattro, a
# 90s rally sedan, a 2000s rally hatch), measured on a 10 cm grid like the Formula eras. Original
# designs, no liveries. Then a 2010s and a 2020 rally hatch with wide arches. half: body half width, nose to tail. screen: windscreen (x_back, x_front,
# half at the back, half at the front). roof: (x_back, x_front, half). rear: rear glass (x_back,
# x_front, half at the back, half at the front). wing: (x_back, x_front, half) or None.

RALLIES = {
    "r80": {"wheels": (1.25, -1.3, 0.78), "lamps": "fog",
            "half": [(2.05, 0), (2.04, 0.66), (1.95, 0.8), (1.8, 0.84), (1.65, 0.9), (0.9, 0.9), (0.75, 0.84), (-0.75, 0.84),
                     (-0.9, 0.92), (-1.85, 0.92), (-1.95, 0.84), (-2.05, 0.8), (-2.07, 0)],
            "screen": (0.45, 0.82, 0.64, 0.6), "roof": (-1.05, 0.45, 0.64), "rear": (-1.85, -1.05, 0.55, 0.62),
            "wing": (-2.04, -1.9, 0.7), "scoop": None, "vents": [], "louvres": (1.2, 1.5), "box": True},
    "r90": {"wheels": (1.3, -1.25, 0.78), "lamps": "round",
            "half": [(2.12, 0), (2.08, 0.5), (2.0, 0.7), (1.75, 0.83), (1.0, 0.84), (0, 0.85), (-1.0, 0.85), (-1.8, 0.81),
                     (-2.08, 0.7), (-2.17, 0.4), (-2.18, 0)],
            "screen": (0.35, 1.1, 0.62, 0.55), "roof": (-1.1, 0.35, 0.6), "rear": (-1.65, -1.1, 0.5, 0.56),
            "wing": (-2.15, -1.8, 0.76), "scoop": (1.25, 1.62, 0.13), "vents": [(1.55, 1.75, 0.38, 0.55)], "louvres": None, "box": False},
    "r00": {"wheels": (1.3, -1.25, 0.8), "lamps": "swept",
            "half": [(2.0, 0), (1.97, 0.45), (1.85, 0.72), (1.5, 0.85), (0.5, 0.87), (-1.5, 0.87), (-1.9, 0.8), (-2.08, 0.55), (-2.12, 0)],
            "screen": (0.55, 1.22, 0.62, 0.55), "roof": (-1.3, 0.55, 0.62), "rear": (-1.95, -1.75, 0.45, 0.52),
            "wing": (-1.75, -1.4, 0.66), "scoop": None, "vents": [(1.3, 1.6, 0.42, 0.6)], "louvres": None, "box": False},
    "r10": {"wheels": (1.3, -1.4, 0.8), "lamps": "swept",
            "half": [(2.02, 0), (2.0, 0.45), (1.92, 0.78), (1.7, 0.92), (1.2, 0.95), (0.85, 0.88), (-0.9, 0.88), (-1.2, 0.95),
                     (-1.8, 0.94), (-2.05, 0.8), (-2.1, 0.5), (-2.12, 0)],
            "screen": (0.35, 0.97, 0.66, 0.6), "roof": (-1.35, 0.35, 0.66), "rear": (-1.62, -1.35, 0.5, 0.6),
            "wing": (-1.78, -1.55, 0.74), "scoop": None, "vents": [(1.25, 1.62, 0.5, 0.74)], "louvres": None, "box": True},
    "r20": {"wheels": (1.35, -1.35, 0.82), "lamps": "swept",
            "half": [(2.1, 0), (2.08, 0.5), (1.95, 0.8), (1.6, 0.95), (0.9, 0.97), (0.75, 0.9), (-0.9, 0.9), (-1.1, 0.97),
                     (-1.85, 0.95), (-1.95, 0.8), (-2.0, 0.4), (-2.02, 0)],
            "screen": (0.5, 1.05, 0.66, 0.6), "roof": (-1.25, 0.5, 0.62), "rear": (-1.75, -1.25, 0.5, 0.6),
            "wing": (-2.15, -1.85, 0.85), "scoop": None, "vents": [(1.25, 1.65, 0.45, 0.75)], "louvres": None, "box": True},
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
    if e["louvres"]:
        louvres(c, e["louvres"][1], e["louvres"][0], -0.3, 0.3, 6)
    # layer 3: lights, mirrors, mud flaps, wing
    c.at(3)
    nose, tail = half[0][0], half[-1][0]
    for sg in (-1, 1):
        if e["lamps"] == "fog":
            c.part(poly([(nose - 0.04, sg * 0.42), (nose + 0.0, sg * 0.42), (nose + 0.0, sg * 0.7), (nose - 0.04, sg * 0.7)]), "#e8eef2")
            c.part(ellipse(nose - 0.02, sg * 0.22, 0.05, 0.1), "url(#lens)")
        elif e["lamps"] == "round":
            c.part(smooth_closed([(nose - 0.07, sg * 0.5), (nose - 0.12, sg * 0.72), (nose - 0.25, sg * 0.75), (nose - 0.2, sg * 0.52)], 0.6), "url(#lens)")
        else:
            c.part(smooth_closed([(nose - 0.12, sg * 0.5), (nose - 0.28, sg * 0.78), (nose - 0.45, sg * 0.8), (nose - 0.3, sg * 0.55)], 0.6), "url(#lens)")
        c.part(poly([(tail + 0.06, sg * 0.45), (tail + 0.02, sg * 0.45), (tail + 0.02, sg * 0.72), (tail + 0.06, sg * 0.72)]), "#d42019")
        c.part(poly([(rx - 0.42, sg * (ty - 0.08)), (rx - 0.46, sg * (ty - 0.08)), (rx - 0.46, sg * (ty + 0.12)), (rx - 0.42, sg * (ty + 0.12))]), "#111")
    if e["wing"]:
        x0, x1, hw = e["wing"]
        wing(c, x1, x0, hw, paint=True)
    mirror(c, sx1 - 0.15, sh1 + 0.22, 0.9)
    # layer 4: shading
    c.at(4)
    body_shading(c, body, bulges=[(fx, -0.78, 0.36, 0.08, 0.32), (fx, 0.78, 0.36, 0.08, 0.32), (rx, -0.78, 0.45, 0.08, 0.32), (rx, 0.78, 0.45, 0.08, 0.32)],
                 streaks=[((sx1 + nose) / 2, -0.3, 0.35, 0.05, 0.3)], edge=0.12)
    return c

CARS = {"dart": coupe, "wedge": wedge, "formula": formula, "bubble": roadster, "muscle": muscle,
        "rally": rally, "proto": proto, "pickup": speedster,
        **{eid: (lambda k: (lambda: formula_era(k)))(eid) for eid in ERAS},
        **{rid: (lambda k: (lambda: rally_era(k)))(rid) for rid in RALLIES}}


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
    jobs = []
    for cid in ids:
        car = CARS[cid]()
        jobs.append((car.svg("color"), os.path.join(OUT, cid + ".png"), W_PX, H_PX))
        jobs.append((car.svg("mask"), os.path.join(OUT, cid + "_mask.png"), W_PX, H_PX))
        if preview:
            os.makedirs(preview, exist_ok=True)
            jobs.append((car.svg("color", 4), os.path.join(preview, cid + "_big.png"), W_PX * 4, H_PX * 4))
            jobs.append((car.svg("mask", 4), os.path.join(preview, cid + "_big_mask.png"), W_PX * 4, H_PX * 4))
    render_svgs(jobs)
    if preview:
        for cid in ids:
            tint(os.path.join(preview, cid + "_big.png"), os.path.join(preview, cid + "_big_mask.png"),
                 os.path.join(preview, cid + "_orange.png"))
    print("drew", ", ".join(ids))
