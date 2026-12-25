"""Draws Carre's icons (Pillow): one deep carved turn in blue-white snow, a small orange rider at its
end. Run from the game folder: python3 tools/icon.py"""
import math
from PIL import Image, ImageDraw

SNOW = (222, 234, 250)
WALL = (62, 98, 168)
FLOOR = (150, 186, 238)
HEAP = (255, 255, 255)
RIDER = (242, 153, 43)


def scene(size, bg=True, mono=False):
    n = size * 4
    u = n / 100.0
    im = Image.new("RGBA", (n, n), (SNOW + (255,)) if bg else (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pts = [((50 - math.sin(t * math.pi * 1.9) * (10 + 20 * t)) * u, (24 + 82 * t) * u, (2.2 + 9 * t) * u)
           for t in [k / 300 for k in range(301)]]
    for dx, scale, c in ((0.55, 1.25, HEAP), (-0.25, 1.05, WALL), (0.3, 0.72, FLOOR)):
        if mono and c != WALL:
            continue
        for x, y, r in pts:
            q = r * scale
            d.ellipse([x + dx * r - q, y - q, x + dx * r + q, y + q], fill=c + (255,))
    x, y, _ = pts[0]
    d.ellipse([x - 7 * u, y - 13 * u, x + 7 * u, y + 1 * u], fill=RIDER + (255,))
    return im.resize((size, size), Image.LANCZOS)


def main():
    scene(512).save("icon.png")
    scene(192).save("icons/icon-192.png")
    for name, mono in (("foreground", False), ("monochrome", True)):
        im = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
        small = scene(432, bg=False, mono=mono).resize((290, 290), Image.LANCZOS)
        im.paste(small, (71, 71), small)
        im.save("icons/adaptive-%s-432.png" % name)
    Image.new("RGBA", (432, 432), SNOW + (255,)).save("icons/adaptive-background-432.png")


if __name__ == "__main__":
    main()
