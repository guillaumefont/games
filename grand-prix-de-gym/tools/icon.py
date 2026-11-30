"""Draws the app icons: icon.png, icons/icon-192.png and the Android adaptive layers (432 px).

    python3 tools/icon.py      (from the grand-prix-de-gym folder; needs Pillow)

A gymnast in a split leap over a yellow mat, on the hall's blue.
"""
from PIL import Image, ImageDraw

BLUE = (31, 79, 176, 255)
PINK = (255, 79, 154, 255)
SKIN = (241, 195, 155, 255)
HAIR = (91, 54, 27, 255)
MAT = (255, 184, 28, 255)


def figure(dr, S, ox=0.0, oy=0.0, k=1.0, col=None):
    """The gymnast, in a box of size S; k shrinks it toward the centre (adaptive safe zone)."""
    def P(x, y):
        return (S * (0.5 + (x - 0.5) * k + ox), S * (0.5 + (y - 0.5) * k + oy))
    skin = col or SKIN
    pink = col or PINK
    hair = col or HAIR
    w = int(S * 0.07 * k)
    dr.line([P(0.50, 0.46), P(0.20, 0.58)], fill=skin, width=w)
    dr.line([P(0.50, 0.46), P(0.82, 0.40)], fill=skin, width=w)
    dr.line([P(0.47, 0.28), P(0.50, 0.47)], fill=pink, width=int(S * 0.13 * k))
    dr.line([P(0.47, 0.30), P(0.28, 0.14)], fill=skin, width=int(w * 0.8))
    dr.line([P(0.47, 0.30), P(0.67, 0.15)], fill=skin, width=int(w * 0.8))
    x0, y0 = P(0.40, 0.12)
    x1, y1 = P(0.54, 0.26)
    dr.ellipse([x0, y0, x1, y1], fill=skin)
    x0, y0 = P(0.38, 0.10)
    x1, y1 = P(0.52, 0.19)
    dr.ellipse([x0, y0, x1, y1], fill=hair)


def full(size):
    S = size * 4
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    dr.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.22), fill=BLUE)
    dr.ellipse([S * 0.12, S * 0.66, S * 0.88, S * 0.82], fill=MAT)
    figure(dr, S)
    for cx, cy, r in [(0.18, 0.24, 0.05), (0.84, 0.62, 0.035), (0.80, 0.22, 0.03)]:
        dr.ellipse([S * (cx - r), S * (cy - r), S * (cx + r), S * (cy + r)], fill=(255, 255, 255, 220))
    return im.resize((size, size), Image.LANCZOS)


def adaptive():
    S = 432 * 4
    bg = Image.new('RGBA', (S, S), BLUE)
    d = ImageDraw.Draw(bg)
    d.ellipse([S * 0.22, S * 0.62, S * 0.78, S * 0.74], fill=MAT)
    fg = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    figure(ImageDraw.Draw(fg), S, k=0.6)
    mono = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    figure(ImageDraw.Draw(mono), S, k=0.6, col=(255, 255, 255, 255))
    return [im.resize((432, 432), Image.LANCZOS) for im in (bg, fg, mono)]


if __name__ == '__main__':
    full(256).save('icon.png')
    full(192).save('icons/icon-192.png')
    bg, fg, mono = adaptive()
    bg.save('icons/adaptive-background-432.png')
    fg.save('icons/adaptive-foreground-432.png')
    mono.save('icons/adaptive-monochrome-432.png')
    print('icons written')
