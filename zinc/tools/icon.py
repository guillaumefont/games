"""Draws Zinc's icons (Pillow): a café awning over an espresso cup seen from above, with a
chrome pinball on the saucer. Run from the game folder: python3 tools/icon.py"""
from PIL import Image, ImageDraw

GREEN = (61, 122, 99)
RED = (208, 88, 63)
CREAM = (244, 237, 220)
PAPER = (251, 247, 238)
COFFEE = (107, 68, 48)
CREMA = (176, 122, 82)
ZINC = (188, 194, 200)


def scene(size, bg=True, mono=False):
    s = 4
    n = size * s
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    u = n / 100.0
    if bg:
        d.rectangle([0, 0, n, n], fill=GREEN)
        # awning stripes with a scalloped hem
        w = n / 6
        for i in range(6):
            c = RED if i % 2 == 0 else PAPER
            d.rectangle([i * w, 0, (i + 1) * w, 22 * u], fill=c)
            d.ellipse([i * w, 22 * u - w / 2, (i + 1) * w, 22 * u + w / 2], fill=c)
    col = (255, 255, 255, 255) if mono else None
    cx, cy = 50 * u, 60 * u
    def circ(r, f, x=cx, y=cy):
        d.ellipse([x - r * u, y - r * u, x + r * u, y + r * u], fill=col or f)
    circ(27, PAPER)
    if not mono:
        circ(25.5, CREAM)
        circ(17, PAPER)
        circ(14, COFFEE)
        circ(8, CREMA)
        circ(6.5, ZINC, x=cx + 20 * u, y=cy + 17 * u)
        circ(2.2, (250, 250, 250), x=cx + 18 * u, y=cy + 15 * u)
    return im.resize((size, size), Image.LANCZOS)


def main():
    scene(512).save("icon.png")
    scene(192).save("icons/icon-192.png")
    fg = scene(432, bg=False)
    pad = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    small = fg.resize((300, 300), Image.LANCZOS)
    pad.paste(small, (66, 66), small)
    pad.save("icons/adaptive-foreground-432.png")
    bgim = Image.new("RGBA", (432, 432), GREEN + (255,))
    bgim.save("icons/adaptive-background-432.png")
    mono = scene(432, bg=False, mono=True).resize((300, 300), Image.LANCZOS)
    m = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    m.paste(mono, (66, 66), mono)
    m.save("icons/adaptive-monochrome-432.png")


if __name__ == "__main__":
    main()
