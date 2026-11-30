"""Draws the app icons: icon.png, icons/icon-192.png and the Android adaptive layers (432 px).

    python3 tools/icon.py      (from the grand-prix-de-gym folder; needs Pillow)

A gold medal on its pink ribbon, with a white gymnast in a split leap on it, on the hall's blue.
Constance and Guillaume picked it on 2026-11-30 out of five proposals. Shapes are drawn in a
512 x 512 design space, the same as the proposal's SVG, then scaled.
"""
from PIL import Image, ImageDraw, ImageChops

BLUE_TOP = (43, 95, 217)
BLUE_BOT = (23, 58, 150)
PINK = (255, 79, 154, 255)
PINK_LIGHT = (255, 127, 182, 255)
GOLD_LIGHT = (255, 226, 122)
GOLD_DARK = (242, 168, 18)
GOLD_EDGE = (201, 131, 6, 255)
RING = (255, 243, 196, 180)
WHITE = (255, 255, 255, 255)
STAR_GOLD = (255, 226, 122, 255)

# The gymnast (split leap, moving right): quadratic curves (start, control, end) with a width.
LIMBS = [
    (((262, 288), (190, 286), (98, 244)), 28),    # back leg
    (((268, 288), (344, 280), (430, 238)), 28),   # front leg
    (((280, 196), (244, 168), (222, 118)), 18),   # arm up
    (((286, 200), (330, 178), (372, 168)), 18),   # arm forward
    (((284, 194), (276, 244), (266, 290)), 50),   # torso
]
HEAD = ((300, 148), 32)
PONYTAIL = [((276, 128), (244, 118), (230, 148)), ((230, 148), (252, 140), (270, 150))]


def quad(p0, p1, p2, n=24):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1])
            for t in (i / n for i in range(n + 1))]


class Pen:
    """Draws design-space shapes on an image; f maps a design point to pixels."""

    def __init__(self, im, f, scale):
        self.im, self.f, self.k = im, f, scale
        self.d = ImageDraw.Draw(im)

    def stroke(self, pts, w, col):
        pts = [self.f(p) for p in pts]
        r = w * self.k / 2
        self.d.line(pts, fill=col, width=int(w * self.k))
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):   # discs along the curve: round joints and caps
            for i in range(4):
                x, y = x0 + (x1 - x0) * i / 4, y0 + (y1 - y0) * i / 4
                self.d.ellipse([x - r, y - r, x + r, y + r], fill=col)
        x, y = pts[-1]
        self.d.ellipse([x - r, y - r, x + r, y + r], fill=col)

    def circle(self, c, r, fill=None, outline=None, width=0):
        x, y = self.f(c)
        r *= self.k
        self.d.ellipse([x - r, y - r, x + r, y + r], fill=fill, outline=outline,
                       width=int(width * self.k))

    def poly(self, pts, col):
        self.d.polygon([self.f(p) for p in pts], fill=col)

    def sparkle(self, x, y, r, col):
        pts = []
        for a, b, c in [((x, y - r), (x, y), (x + r, y)), ((x + r, y), (x, y), (x, y + r)),
                        ((x, y + r), (x, y), (x - r, y)), ((x - r, y), (x, y), (x, y - r))]:
            pts += quad(a, b, c, 12)
        self.poly(pts, col)


def gymnast(pen, col):
    """Sits on the medal: the proposal's leap scaled by 0.62 around (265, 230), moved by (-8, 86)."""
    f0 = pen.f
    pen.f = lambda p: f0((265 + (p[0] - 265) * 0.62 - 8, 230 + (p[1] - 230) * 0.62 + 86))
    k0 = pen.k
    pen.k = k0 * 0.62
    for curve, w in LIMBS:
        pen.stroke(quad(*curve), w, col)
    pen.circle(*HEAD, fill=col)
    pen.poly(quad(*PONYTAIL[0]) + quad(*PONYTAIL[1]), col)
    pen.f, pen.k = f0, k0


def gradient(size, c0, c1, diagonal=False):
    """A size x size gradient, top to bottom (or top-left to bottom-right)."""
    g = Image.linear_gradient('L').resize((size, size))
    if diagonal:
        g = g.rotate(45, expand=True).resize((size * 2, size * 2)).crop(
            (size // 2, size // 2, size // 2 + size, size // 2 + size))
    a = Image.new('RGBA', (size, size), c0 + (255,))
    b = Image.new('RGBA', (size, size), c1 + (255,))
    return Image.composite(b, a, g)


def ribbon_end(x_low, x_top, top):
    """Where the ribbon's edge from (x_low, 200) through (x_top, -10) reaches the height top."""
    return x_low + (x_top - x_low) * (200 - top) / 210


def medal(im, f, k, mono=False, top=-10):
    """Ribbon (from the height top), medal and gymnast. mono: one white shape, gymnast cut out."""
    pen = Pen(im, f, k)
    pen.poly([(ribbon_end(232, 150, top), top), (232, 200), (280, 200), (ribbon_end(280, 210, top), top)],
             WHITE if mono else PINK)
    pen.poly([(ribbon_end(280, 362, top), top), (280, 200), (232, 200), (ribbon_end(232, 302, top), top)],
             WHITE if mono else PINK_LIGHT)
    if mono:
        pen.circle((256, 302), 168, fill=WHITE)
        hole = Image.new('L', im.size, 0)
        gymnast(Pen(hole, f, k), 255)
        im.putalpha(ImageChops.subtract(im.getchannel('A'), hole))
        return
    pen.circle((256, 310), 168, fill=GOLD_EDGE)
    # the gold face: a gradient through a disc mask
    S = im.size[0]
    disc = Image.new('L', im.size, 0)
    Pen(disc, f, k).circle((256, 302), 168, fill=255)
    im.paste(gradient(S, GOLD_LIGHT, GOLD_DARK, diagonal=True), (0, 0), disc)
    ring = Image.new('RGBA', im.size, (0, 0, 0, 0))
    Pen(ring, f, k).circle((256, 302), 136, outline=RING, width=8)
    im.alpha_composite(ring)
    gymnast(pen, WHITE)


def sparkles(im, f, k):
    pen = Pen(im, f, k)
    pen.sparkle(70, 90, 26, WHITE)
    pen.sparkle(448, 120, 18, STAR_GOLD)
    pen.sparkle(452, 420, 22, WHITE)


def full(size):
    S = size * 4
    k = S / 512
    f = lambda p: (p[0] * k, p[1] * k)
    im = gradient(S, BLUE_TOP, BLUE_BOT)
    medal(im, f, k)
    sparkles(im, f, k)
    mask = Image.new('L', (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=int(112 * k), fill=255)
    im.putalpha(mask)
    return im.resize((size, size), Image.LANCZOS)


def adaptive():
    """Android layers: the medal shrunk into the safe zone (the middle 66 %) of the foreground."""
    S = 432 * 4
    k = S / 512
    bg = gradient(S, BLUE_TOP, BLUE_BOT)
    sparkles(bg, lambda p: (S / 2 + (p[0] - 256) * k * 0.8, S / 2 + (p[1] - 256) * k * 0.8), k * 0.8)
    s = 0.75   # the medal fits in the 288 px safe circle out of 432; the ribbon runs out of it
    f = lambda p: (S / 2 + (p[0] - 256) * k * s, S / 2 + (p[1] - 270) * k * s)
    fg = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    medal(fg, f, k * s, top=-300)
    mono = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    medal(mono, f, k * s, mono=True, top=-300)
    return [im.resize((432, 432), Image.LANCZOS) for im in (bg, fg, mono)]


if __name__ == '__main__':
    full(256).save('icon.png')
    full(192).save('icons/icon-192.png')
    bg, fg, mono = adaptive()
    bg.save('icons/adaptive-background-432.png')
    fg.save('icons/adaptive-foreground-432.png')
    mono.save('icons/adaptive-monochrome-432.png')
    print('icons written')
