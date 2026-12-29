"""Draws one quarter of the arena floor, mirrored by the game: python3 tools/floor.py (needs Pillow and numpy)."""
import os, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'textures', 'sol.png')
N, S, R = 1024, 3, 14.4           # pixels, oversampling, metres from the centre to the edge
rng = np.random.default_rng(4)
P = N * S / R                     # pixels a metre
im = Image.new('RGB', (N * S, N * S)); d = ImageDraw.Draw(im)
ring = lambda r, w, c: d.ellipse([-r * P, -r * P, r * P, r * P], outline=c, width=max(1, int(w * P)))
disc = lambda r, c: d.ellipse([-r * P, -r * P, r * P, r * P], fill=c)
pt = lambda r, a: (r * P * math.sin(a), r * P * math.cos(a))
shade = lambda c, k: tuple(int(max(0, min(255, v * k))) for v in c)
STEEL, DARK, SEAM, CYAN, ORANGE = (74, 92, 124), (52, 66, 94), (34, 44, 66), (40, 214, 238), (232, 104, 40)
im.paste(DARK, (0, 0, N * S, N * S))
# plates: rings cut in sectors, each with its own shade
for r0, r1, n in ((9.6, 13.0, 9), (6.6, 9.6, 6), (3.9, 6.6, 6), (1.6, 3.9, 3)):
    for i in range(n):
        a0, a1 = math.pi / 2 * i / n, math.pi / 2 * (i + 1) / n
        arc = [pt(r1, a0 + (a1 - a0) * k / 24) for k in range(25)] + [pt(r0, a1 - (a1 - a0) * k / 24) for k in range(25)]
        d.polygon(arc, fill=shade(STEEL, rng.uniform(.93, 1.08) * (1.06 if r0 in (3.9, 9.6) else .96)))
        inner = [pt(r1 - .22, a0 + .25 / r1 + (a1 - a0 - .5 / r1) * k / 24) for k in range(25)] + [pt(r0 + .22, a1 - .25 / r0 - (a1 - a0 - .5 / r0) * k / 24) for k in range(25)]
        d.line(inner + inner[:1], fill=shade(STEEL, 1.14), width=int(.025 * P))
        for r, a in ((r0 + .32, a0 + .36 / r0), (r0 + .32, a1 - .36 / r0), (r1 - .32, a0 + .36 / r1), (r1 - .32, a1 - .36 / r1)):
            x, y = pt(r, a); q = .055 * P; d.ellipse([x - q, y - q, x + q, y + q], fill=SEAM)
    for i in range(n + 1): d.line([pt(r0, math.pi / 2 * i / n), pt(r1, math.pi / 2 * i / n)], fill=SEAM, width=int(.07 * P))
    ring(r1, .08, SEAM); ring(r0, .08, SEAM)
# hazard band along the wall
for i in range(60):
    a0 = math.pi / 2 * i / 60; a1 = a0 + math.pi / 240; k = .045
    d.polygon([pt(13.12, a0), pt(13.12, a1), pt(13.62, a1 + k), pt(13.62, a0 + k)], fill=ORANGE)
ring(13.72, .09, CYAN)
# centre: a cog and a glowing ring
disc(1.6, SEAM)
for i in range(3):
    a = math.pi / 2 * i / 2 - .16
    d.polygon([pt(.9, a), pt(1.42, a + .05), pt(1.42, a + .27), pt(.9, a + .32)], fill=(214, 224, 240))
disc(1.05, (214, 224, 240)); disc(.66, SEAM); disc(.4, ORANGE)
ring(3.98, .07, CYAN); ring(1.68, .05, CYAN)
im = im.resize((N, N), Image.LANCZOS)
# wear: soft stains and scratches
g = rng.standard_normal((N // 16, N // 16)); g = np.asarray(Image.fromarray(((g - g.min()) / np.ptp(g) * 255).astype('u1')).resize((N, N), Image.BICUBIC).filter(ImageFilter.GaussianBlur(9)), float)
g = (g - g.mean()) / g.std() * .035
s = Image.new('L', (N, N), 0); ds = ImageDraw.Draw(s)
for _ in range(170):
    x, y = rng.uniform(0, N, 2); a = rng.uniform(0, math.pi); l = rng.uniform(8, 60)
    ds.line([x, y, x + l * math.cos(a), y + l * math.sin(a)], fill=int(rng.uniform(40, 150)), width=1)
a = np.asarray(im, float) * (1 + g[..., None] + rng.normal(0, .012, (N, N, 1))) + np.asarray(s, float)[..., None] * .16
os.makedirs(os.path.dirname(OUT), exist_ok=True)
Image.fromarray(np.clip(a, 0, 255).astype('u1')).save(OUT, optimize=True)

# plates around the middle disc: 2 x 2 plates that repeat, laid in rings by the game
def save(im, name, n, grain=.012):
    im = im.resize(n, Image.LANCZOS)
    a = np.asarray(im, float) * (1 + rng.normal(0, grain, (n[1], n[0], 1)))
    Image.fromarray(np.clip(a, 0, 255).astype('u1')).save(os.path.join(os.path.dirname(OUT), name), optimize=True)
M = 1536; H = M // 2; Q = M / 11                      # 11 m a side
im = Image.new('RGB', (M, M), SEAM); d = ImageDraw.Draw(im)
for i in range(2):
    for j in range(2):
        x, y, e = i * H, j * H, int(.04 * Q)
        d.rectangle([x + e, y + e, x + H - e, y + H - e], fill=shade(STEEL, (.95, 1.03, 1.06, .98)[i * 2 + j]))
        e = int(.24 * Q); d.rectangle([x + e, y + e, x + H - e, y + H - e], outline=shade(STEEL, 1.14), width=int(.03 * Q))
        for u in (.4, 5.1):
            for v in (.4, 5.1):
                q = .06 * Q; d.ellipse([x + u * Q - q, y + v * Q - q, x + u * Q + q, y + v * Q + q], fill=SEAM)
        for _ in range(9):
            u, v = rng.uniform(.6, 4.4, 2) * Q; a = rng.uniform(0, math.pi); l = rng.uniform(.1, .7) * Q
            d.line([x + u, y + v, x + u + l * math.cos(a), y + v + l * math.sin(a)], fill=shade(STEEL, 1.12), width=3)
save(im, 'plaques.png', (512, 512))
# hazard band along the wall, repeats sideways
im = Image.new('RGB', (384, 384), DARK); d = ImageDraw.Draw(im)
for k in (-384, 0, 384): d.polygon([(k, 384), (k + 192, 384), (k + 384 , 0), (k + 192, 0)], fill=ORANGE)
save(im, 'bande.png', (64, 64))
