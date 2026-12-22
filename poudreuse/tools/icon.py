"""Draws Poudreuse's icons (Pillow): a snowy peak against a blue sky, a ski track winding
down it between two firs. Run from the game folder: python3 tools/icon.py"""
import math
from PIL import Image, ImageDraw

SKY = (70, 130, 205)
SKY_LOW = (150, 190, 235)
SNOW = (250, 252, 255)
SHADE = (196, 212, 235)
FIR = (41, 92, 74)
TRACK = (214, 60, 54)
INK = (31, 59, 87)


def scene(size, bg=True, mono=False):
    s = 4
    n = size * s
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    u = n / 100.0
    if bg:
        for y in range(n):
            t = y / n
            c = tuple(int(SKY[k] + (SKY_LOW[k] - SKY[k]) * t) for k in range(3))
            d.line([(0, y), (n, y)], fill=c)
    col = (255, 255, 255, 255) if mono else None
    # the peak, lit on the left, in shade on the right
    d.polygon([(8 * u, 92 * u), (50 * u, 18 * u), (92 * u, 92 * u)], fill=col or SNOW)
    if not mono:
        d.polygon([(50 * u, 18 * u), (92 * u, 92 * u), (62 * u, 92 * u), (56 * u, 50 * u)], fill=SHADE)
        # the track: a slalom line from the summit
        pts = []
        for k in range(41):
            t = k / 40
            y = 26 + t * 64
            x = 50 + math.sin(t * math.pi * 3.2) * (4 + 16 * t)
            pts.append((x * u, y * u))
        d.line(pts, fill=TRACK, width=int(3.2 * u), joint="curve")
        for (fx, fy, fs) in [(20, 80, 9), (82, 76, 8)]:
            d.polygon([((fx - fs * 0.5) * u, fy * u), (fx * u, (fy - fs * 1.6) * u), ((fx + fs * 0.5) * u, fy * u)], fill=FIR)
    if bg:
        d.rectangle([0, 92 * u, n, n], fill=SNOW)
    return im.resize((size, size), Image.LANCZOS)


def main():
    scene(512).save("icon.png")
    scene(192).save("icons/icon-192.png")
    fg = scene(432, bg=False)
    pad = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    small = fg.resize((300, 300), Image.LANCZOS)
    pad.paste(small, (66, 66), small)
    pad.save("icons/adaptive-foreground-432.png")
    Image.new("RGBA", (432, 432), SKY + (255,)).save("icons/adaptive-background-432.png")
    mono = scene(432, bg=False, mono=True).resize((300, 300), Image.LANCZOS)
    m = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    m.paste(mono, (66, 66), mono)
    m.save("icons/adaptive-monochrome-432.png")


if __name__ == "__main__":
    main()
