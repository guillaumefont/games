"""Draws the app icons: icon.png, icons/icon-192.png and the Android adaptive layers (432 px).

    python3 tools/icon.py      (from the quiet-hands folder; needs Pillow)

Greybox placeholder: a night headland, a guard's cone of light sweeping across, and the three
squad colours (Wren teal, Keeper gold, Fuse orange) slipping past in the dark.
"""
from PIL import Image, ImageDraw

S = 1024   # design space, scaled down at the end
NIGHT = (14, 22, 36)
LAND = (26, 36, 30)
CONE = (255, 236, 170, 70)
SQUAD = [(84, 224, 204), (250, 204, 92), (255, 128, 82)]


def background() -> Image.Image:
    im = Image.new("RGBA", (S, S), NIGHT + (255,))
    d = ImageDraw.Draw(im)
    d.polygon([(0, 640), (300, 560), (620, 600), (1024, 520), (1024, 1024), (0, 1024)], fill=LAND + (255,))
    return im


def foreground(mono: bool = False) -> Image.Image:
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    # the guard's cone, from the upper right
    d.polygon([(760, 300), (250, 560), (420, 820)], fill=(255, 255, 255, 120) if mono else CONE)
    im = Image.alpha_composite(im, layer)
    d = ImageDraw.Draw(im)
    # the guard
    d.ellipse((715, 255, 805, 345), fill=(255, 255, 255, 255) if mono else (150, 152, 124, 255))
    # the squad, in a line under the cone's edge
    for i, c in enumerate(SQUAD):
        x, y = 300 + i * 140, 690 + i * 18
        d.ellipse((x - 52, y - 52, x + 52, y + 52), fill=(255, 255, 255, 255) if mono else c + (255,))
    return im


def save(im: Image.Image, path: str, size: int) -> None:
    im.resize((size, size), Image.LANCZOS).save(path)


if __name__ == "__main__":
    bg = background()
    fg = foreground()
    full = Image.alpha_composite(bg, fg)
    save(full, "icon.png", 256)
    save(full, "icons/icon-192.png", 192)
    # adaptive layers: the foreground keeps to the middle 66% (Android's safe zone)
    def inset(im: Image.Image) -> Image.Image:
        out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        small = im.resize((int(S * 0.7), int(S * 0.7)), Image.LANCZOS)
        out.paste(small, ((S - small.width) // 2, (S - small.height) // 2), small)
        return out
    save(bg, "icons/adaptive-background-432.png", 432)
    save(inset(fg), "icons/adaptive-foreground-432.png", 432)
    save(inset(foreground(mono=True)), "icons/adaptive-monochrome-432.png", 432)
    print("icons written")
