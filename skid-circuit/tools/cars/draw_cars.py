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


class Car:
    """Collects SVG elements tagged by kind: 'paint' (white in the mask), 'shade' (drawn over paint,
    left out of the mask), 'part' (anything else: black in the mask)."""

    def __init__(self):
        self.defs = []
        self.items = []

    def add(self, kind, svg):
        self.items.append((kind, svg))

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
        for kind, s in self.items:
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


def coupe():
    """Rear-engined track coupe, in the spirit of a 911 GT3 RS: round headlights on upright front
    wings, a bonnet with a big vent between them, narrow cabin, wide hips, louvred engine cover and a
    big swan-neck wing at the back."""
    c = Car()
    # wheels, mostly under the body: only their outer edges show past the wings and hips
    for s in (-1, 1):
        tyre(c, 1.3, s * 0.82, 0.345, 0.25)
        tyre(c, -1.15, s * 0.88, 0.365, 0.3)
    # side skirts (carbon) between the wheels, just outside the waist
    for s in (-1, 1):
        c.part(smooth_closed([(0.85, s * 0.8), (0.2, s * 0.89), (-0.6, s * 0.9), (-0.72, s * 0.86), (-0.1, s * 0.82), (0.7, s * 0.78)]),
               "url(#carbon)")
    # front splitter lip under the nose, canards at the corners
    c.part(smooth_closed([(2.05, -0.72), (2.21, -0.45), (2.25, 0), (2.21, 0.45), (2.05, 0.72), (2.0, 0.5), (2.12, 0), (2.0, -0.5)]),
           "url(#carbon)")
    for s in (-1, 1):
        c.part(poly([(2.02, s * 0.74), (1.92, s * 0.86), (1.97, s * 0.87), (2.07, s * 0.76)]), "#18181a")
    # body: the plan shape, narrow at the doors, wide over the rear wheels
    half = [(2.2, 0.0), (2.18, 0.3), (2.12, 0.52), (2.0, 0.72), (1.8, 0.87), (1.45, 0.93), (1.05, 0.91), (0.6, 0.85),
            (0.0, 0.84), (-0.45, 0.86), (-0.75, 0.94), (-1.15, 1.0), (-1.6, 0.99), (-1.95, 0.93), (-2.1, 0.8), (-2.17, 0.55),
            (-2.19, 0.0)]
    body = smooth_closed(sym(half))
    c.paint(body)
    c.defs.append(f'<clipPath id="bodyclip"><path d="{body}"/></clipPath>')
    clip = 'clip-path="url(#bodyclip)"'
    # light and shape: the wings and hips bulge up (highlights), the bonnet and deck sit low between them,
    # the body rolls away at the edges and the ends (darker)
    c.add("shade", f'<g {clip}><path d="{body}" fill="none" stroke="#000" stroke-opacity="0.45" stroke-width="0.16" filter="url(#soft2)"/></g>')
    for s in (-1, 1):
        c.shade(ellipse(1.38, s * 0.6, 0.55, 0.2), "#ffffff", f'opacity="0.35" filter="url(#soft2)" {clip}')
        c.shade(ellipse(-1.3, s * 0.76, 0.62, 0.17), "#ffffff", f'opacity="0.38" filter="url(#soft2)" {clip}')
        c.shade(ellipse(-0.1, s * 0.78, 0.5, 0.06), "#000000", f'opacity="0.25" filter="url(#soft)" {clip}')
    c.shade(ellipse(1.5, 0, 0.62, 0.34), "#000000", f'opacity="0.12" filter="url(#soft2)" {clip}')
    c.shade(ellipse(-1.62, 0, 0.5, 0.42), "#000000", f'opacity="0.12" filter="url(#soft2)" {clip}')
    # sky reflection streaks along the bonnet and the tail
    c.shade(ellipse(1.6, -0.28, 0.45, 0.05), "#ffffff", f'opacity="0.35" filter="url(#soft)" {clip}')
    c.shade(ellipse(-1.95, -0.3, 0.12, 0.35), "#ffffff", f'opacity="0.2" filter="url(#soft)" {clip}')
    c.shade(body, "none", 'stroke="#000" stroke-opacity="0.5" stroke-width="0.012"')
    # front lid and wing seams
    c.line(smooth_closed([(2.06, -0.32), (1.95, -0.5), (1.0, -0.5), (0.97, 0), (1.0, 0.5), (1.95, 0.5), (2.06, 0.32), (2.1, 0)]),
           "#2a2a2c", 0.008)
    # bonnet vent with louvres
    c.part(smooth_closed([(1.62, -0.2), (1.64, 0), (1.62, 0.2), (1.32, 0.22), (1.3, 0), (1.32, -0.22)]), "#0e0e10")
    for k in range(5):
        x = 1.36 + k * 0.06
        c.line(f"M{x:.3f},-0.19 L{x:.3f},0.19", "#6f6f6f", 0.02, kind="paint")
    # round headlights on the front of the wings
    for s in (-1, 1):
        c.part(ellipse(1.88, s * 0.58, 0.17, 0.135), "#0c0c0e")
        c.part(ellipse(1.89, s * 0.58, 0.148, 0.115), "url(#lens)")
        for a in (45, 135, 225, 315):
            ra = math.radians(a)
            c.part(ellipse(1.9 + 0.075 * math.cos(ra), s * 0.58 + 0.06 * math.sin(ra), 0.02, 0.014), "#ffffff")
        c.part(ellipse(1.91, s * 0.58, 0.035, 0.03), "#f4f8ff")
        # fuel flap on the right front wing
    c.line(ellipse(1.0, 0.66, 0.06, 0.06), "#2a2a2c", 0.007)
    # cabin, as one glasshouse seen from above: the side glass shows past the roof because it leans in.
    # Painted roof and C-pillars sit on it, black A-pillars frame the windscreen.
    house = smooth_closed([(0.97, -0.64), (1.01, 0), (0.97, 0.64), (0.45, 0.7), (-0.35, 0.71), (-0.9, 0.63), (-1.17, 0.42),
                           (-1.2, 0), (-1.17, -0.42), (-0.9, -0.63), (-0.35, -0.71), (0.45, -0.7)])
    c.part(house, "url(#glass)")
    c.shade(house, "none", 'stroke="#000" stroke-opacity="0.6" stroke-width="0.02"')
    c.shade(smooth_closed([(0.9, -0.5), (0.95, -0.1), (0.6, 0.05), (0.32, -0.12), (0.3, -0.38)]), "#ffffff",
            'opacity="0.10" filter="url(#soft2)"')
    for sg in (-1, 1):
        c.part(smooth_closed([(0.98, sg * 0.63), (0.6, sg * 0.6), (0.24, sg * 0.52), (0.22, sg * 0.57), (0.6, sg * 0.66),
                              (0.96, sg * 0.69)]), "#0b0b0c")
        # C-pillar: the roof sweeps back into the rear wings
        cp = smooth_closed([(-0.45, sg * 0.52), (-0.75, sg * 0.6), (-1.1, sg * 0.5), (-1.22, sg * 0.36), (-1.1, sg * 0.38),
                            (-0.8, sg * 0.47), (-0.5, sg * 0.46)])
        c.paint(cp)
    roof = smooth_closed([(0.24, -0.52), (0.27, 0), (0.24, 0.52), (-0.5, 0.54), (-0.54, 0), (-0.5, -0.54)])
    c.paint(roof)
    c.shade(ellipse(-0.12, -0.18, 0.32, 0.12), "#ffffff", 'opacity="0.28" filter="url(#soft2)"')
    c.shade(roof, "none", 'stroke="#000" stroke-opacity="0.3" stroke-width="0.015"')
    c.shade(smooth_closed([(-0.6, -0.36), (-0.62, -0.1), (-0.9, -0.05), (-1.0, -0.26)]), "#ffffff", 'opacity="0.08" filter="url(#soft2)"')
    # engine cover: louvre grilles either side of a centre spine
    for s in (-1, 1):
        c.part(smooth_closed([(-1.32, s * 0.1), (-1.32, s * 0.46), (-1.82, s * 0.42), (-1.82, s * 0.1)]), "#0e0e10")
        for k in range(7):
            x = -1.36 - k * 0.065
            c.line(f"M{x:.3f},{s * 0.12:.3f} L{x:.3f},{s * 0.43:.3f}", "#707070", 0.02, kind="paint")
    # mirrors on stalks
    for s in (-1, 1):
        c.part(poly([(0.66, s * 0.8), (0.6, s * 0.8), (0.6, s * 0.9), (0.66, s * 0.9)]), "#141416")
        m = smooth_closed([(0.7, s * 0.9), (0.66, s * 1.04), (0.52, s * 1.03), (0.5, s * 0.92)])
        c.paint(m)
        c.shade(m, "none", 'stroke="#000" stroke-opacity="0.4" stroke-width="0.012"')
    # door handles and seams
    for s in (-1, 1):
        c.line(f"M0.9,{s * 0.86:.3f} L0.85,{s * 0.83:.3f}", "#2a2a2c", 0.008)
        c.line(f"M-0.43,{s * 0.83:.3f} L-0.5,{s * 0.875:.3f}", "#2a2a2c", 0.008)
    # tail: full-width light band right at the back, with brighter ends
    c.part(smooth_closed([(-2.1, -0.75), (-2.17, -0.4), (-2.19, 0), (-2.17, 0.4), (-2.1, 0.75), (-2.13, 0.75), (-2.21, 0.4),
                          (-2.23, 0), (-2.21, -0.4), (-2.13, -0.75)]), "#e3261d")
    for s in (-1, 1):
        c.part(smooth_closed([(-2.02, s * 0.84), (-2.12, s * 0.72), (-2.16, s * 0.76), (-2.07, s * 0.88)]), "#ff4a35")
    # the big wing: carbon airfoil across the car on two swan necks, with endplates
    c.part(smooth_closed([(-1.78, -0.86), (-1.8, 0), (-1.78, 0.86), (-2.12, 0.86), (-2.14, 0), (-2.12, -0.86)], 0.4),
           "url(#carbon)", 'filter="none"')
    c.shade(poly([(-1.79, -0.84), (-1.83, -0.84), (-1.83, 0.84), (-1.79, 0.84)]), "#ffffff", 'opacity="0.25"')
    c.line("M-2.06,-0.84 L-2.06,0.84", "#3a3b3f", 0.008, kind="part")
    for s in (-1, 1):
        c.part(poly([(-1.74, s * 0.86), (-2.18, s * 0.86), (-2.18, s * 0.9), (-1.74, s * 0.9)]), "#0b0b0c")
    return c


CARS = {"dart": coupe}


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
