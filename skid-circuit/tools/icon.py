"""Draws the app icons: icon.png, icons/icon-192.png and the Android adaptive layers (432 px).

    python3 tools/icon.py      (from the skid-circuit folder; needs Pillow)

The orange car seen from above, mid-drift, with two curved skid marks behind it, on asphalt
with a red and white kerb. Drawn at 4x then scaled down for smooth edges.
"""
import math
from PIL import Image, ImageDraw

S = 4  # supersampling
ASPHALT_TOP = (64, 69, 78)
ASPHALT_BOT = (38, 41, 48)
ORANGE = (255, 107, 53, 255)
ORANGE_DARK = (201, 74, 30, 255)
GLASS = (28, 32, 40, 255)
WHITE = (255, 255, 255, 255)
RED = (216, 71, 58, 255)
SKID = (16, 17, 20, 200)


def background(size):
    img = Image.new("RGBA", (size, size))
    d = ImageDraw.Draw(img)
    for y in range(size):
        t = y / (size - 1)
        d.line([(0, y), (size, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(ASPHALT_TOP, ASPHALT_BOT)) + (255,))
    # a kerb arcing across the bottom left
    cx, cy, r = -0.15 * size, 1.15 * size, 0.62 * size
    for k in range(18):
        a0, a1 = -90 + k * 6, -90 + (k + 1) * 6
        d.arc([cx - r, cy - r, cx + r, cy + r], a0, a1, fill=RED if k % 2 else WHITE, width=int(size * 0.07))
    return img


def car_layer(size, mono=False):
    big = size * S
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    u = big / 512.0
    # skid marks: two arcs from bottom left curving to the car's rear wheels
    for off in (-34, 34):
        pts = []
        for i in range(40):
            t = i / 39
            x = 70 + t * 170 + off * 0.6
            y = 470 - t * 150 - math.sin(t * math.pi) * 40 + off * 0.8
            pts.append((x * u, y * u))
        d.line(pts, fill=(255, 255, 255, 255) if mono else SKID, width=int(16 * u), joint="curve")
    # the car, rotated: nose up-right, tail kicked out
    car = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    c = ImageDraw.Draw(car)
    w, h = 150 * u, 270 * u
    x0, y0 = big / 2 - w / 2, big / 2 - h / 2
    body = WHITE if mono else ORANGE
    for wx in (x0 - 14 * u, x0 + w - 18 * u):
        for wy in (y0 + 40 * u, y0 + h - 90 * u):
            c.rounded_rectangle([wx, wy, wx + 32 * u, wy + 56 * u], radius=8 * u, fill=WHITE if mono else (20, 20, 24, 255))
    c.rounded_rectangle([x0, y0, x0 + w, y0 + h], radius=40 * u, fill=body)
    if not mono:
        c.rounded_rectangle([x0 + 18 * u, y0 + 70 * u, x0 + w - 18 * u, y0 + 130 * u], radius=14 * u, fill=GLASS)
        c.rounded_rectangle([x0 + 22 * u, y0 + 185 * u, x0 + w - 22 * u, y0 + 220 * u], radius=10 * u, fill=GLASS)
        c.rectangle([big / 2 - 14 * u, y0 + 6 * u, big / 2 + 14 * u, y0 + 66 * u], fill=WHITE)
        c.rectangle([big / 2 - 14 * u, y0 + 134 * u, big / 2 + 14 * u, y0 + 180 * u], fill=WHITE)
        c.rectangle([big / 2 - 14 * u, y0 + 224 * u, big / 2 + 14 * u, y0 + h - 6 * u], fill=WHITE)
    car = car.rotate(-28, resample=Image.BICUBIC, center=(big / 2, big / 2))
    car = car.transform(car.size, Image.AFFINE, (1, 0, -26 * u, 0, 1, 34 * u), resample=Image.BICUBIC)
    img.alpha_composite(car)
    return img.resize((size, size), Image.LANCZOS)


def full(size):
    img = background(size)
    img.alpha_composite(car_layer(size))
    return img


if __name__ == "__main__":
    full(512).convert("RGB").save("icon.png")
    full(192).save("icons/icon-192.png")
    background(432).save("icons/adaptive-background-432.png")
    # adaptive foreground: the car inside the middle 66% safe zone
    fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    fg.alpha_composite(car_layer(288), (72, 72))
    fg.save("icons/adaptive-foreground-432.png")
    mono = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    mono.alpha_composite(car_layer(288, mono=True), (72, 72))
    mono.save("icons/adaptive-monochrome-432.png")
    print("icons written")
