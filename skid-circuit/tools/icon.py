"""Makes the app icons from the 3D car renders (Guillaume, 2026-12-06: the car alone as the logo).

    python3 tools/cars/build_cars.py logo     (renders cars/logo.png and cars/logo_fg.png)
    python3 tools/icon.py                     (from the skid-circuit folder; needs Pillow)

Writes icon.png (512), icons/icon-192.png, and the Android adaptive layers (432): a plain dark
asphalt background, the car alone inside the safe zone, and its white silhouette (themed icons).
"""
from PIL import Image


def crop(im, frac):
    w = im.width
    c = int(w * (1 - frac) / 2)
    return im.crop((c, c, w - c, w - c))


if __name__ == "__main__":
    logo = Image.open("cars/logo.png").convert("RGBA")
    fg_src = Image.open("cars/logo_fg.png").convert("RGBA")
    full = crop(logo, 0.97).convert("RGB")
    full.resize((512, 512), Image.LANCZOS).save("icon.png")
    full.resize((192, 192), Image.LANCZOS).save("icons/icon-192.png")
    Image.new("RGBA", (432, 432), logo.getpixel((8, 8))).save("icons/adaptive-background-432.png")
    fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    fg.alpha_composite(crop(fg_src, 0.82).resize((300, 300), Image.LANCZOS), (66, 66))
    fg.save("icons/adaptive-foreground-432.png")
    mono = Image.new("RGBA", (432, 432), (255, 255, 255, 0))
    mono.putalpha(fg.getchannel("A").point(lambda v: 255 if v > 200 else 0))
    mono.save("icons/adaptive-monochrome-432.png")
    print("icons written")
