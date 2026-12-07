"""Makes the app icons from the 3D car renders (Guillaume, 2026-12-06: the car alone as the logo).

    python3 tools/cars/build_cars.py logo     (renders cars/logo.png and cars/logo_fg.png)
    python3 tools/icon.py                     (from the skid-circuit folder; needs Pillow)

Writes icon.png (512), icons/icon-192.png, and the Android adaptive layers (432): a plain dark
asphalt background, the car alone inside the safe zone, and its white silhouette (themed icons).

Size (Guillaume, 2026-12-07: "The car logo is too big"): the car used to fill the whole icon and
was clipped by round launcher masks. Now it is about half the icon's height, with asphalt all round.
"""
from PIL import Image, ImageDraw, ImageFilter

FULL_CAR = 0.6       # car length as a share of the square icon (icon.png, icon-192)
ADAPTIVE_CAR = 0.6   # car length as a share of the launcher's visible circle (72 of the 108 dp)


def car_layer(fg_src, car_px, side):
    """The car (with its soft shadow) scaled so its body is car_px long, centred on a side x side layer."""
    a = fg_src.getchannel("A")
    body = a.point(lambda v: 255 if v > 200 else 0).getbbox()
    k = car_px / (body[3] - body[1])
    # fade the outer edge of the render so its faint shadow never shows a cut line
    edge = Image.new("L", fg_src.size, 0)
    ImageDraw.Draw(edge).rectangle((40, 40, fg_src.width - 41, fg_src.height - 41), fill=255)
    edge = edge.filter(ImageFilter.GaussianBlur(20))
    src = fg_src.copy()
    src.putalpha(Image.composite(a, Image.new("L", a.size, 0), edge))
    sc = src.resize((round(src.width * k), round(src.height * k)), Image.LANCZOS)
    cx, cy = (body[0] + body[2]) / 2 * k, (body[1] + body[3]) / 2 * k
    out = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    out.alpha_composite(sc, (round(side / 2 - cx), round(side / 2 - cy)))
    return out


if __name__ == "__main__":
    logo = Image.open("cars/logo.png").convert("RGBA")
    fg_src = Image.open("cars/logo_fg.png").convert("RGBA")
    asphalt = logo.getpixel((8, 8))
    full = Image.new("RGBA", (512, 512), asphalt)
    full.alpha_composite(car_layer(fg_src, 512 * FULL_CAR, 512))
    full = full.convert("RGB")
    full.save("icon.png")
    full.resize((192, 192), Image.LANCZOS).save("icons/icon-192.png")
    Image.new("RGBA", (432, 432), asphalt).save("icons/adaptive-background-432.png")
    fg = car_layer(fg_src, 432 * 72 / 108 * ADAPTIVE_CAR, 432)
    fg.save("icons/adaptive-foreground-432.png")
    mono = Image.new("RGBA", (432, 432), (255, 255, 255, 0))
    mono.putalpha(fg.getchannel("A").point(lambda v: 255 if v > 200 else 0))
    mono.save("icons/adaptive-monochrome-432.png")
    print("icons written")
