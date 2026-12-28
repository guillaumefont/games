"""Makes the app icons from a picture of a dumpling taken in the game (tools/icon_shot.gd).

    python3 tools/icon.py /tmp/dumpling.png      (from the squishy-factory folder; needs Pillow)
"""
import sys
from PIL import Image, ImageDraw

S = 1024
YELLOW, PALE = (255, 212, 62, 255), (255, 228, 92, 255)


def back(size):
    im = Image.new('RGBA', (S, S), YELLOW)
    ImageDraw.Draw(im).ellipse([S * .08, S * .08, S * .92, S * .92], fill=PALE)
    return im.resize((size, size), Image.LANCZOS)


def front(size, k):
    """The dumpling, k of the width, in the middle."""
    d = Image.open(sys.argv[1]).convert('RGBA')
    d = d.crop(d.getchannel('A').point(lambda a: 255 if a > 20 else 0).getbbox())
    w = int(size * k)
    d = d.resize((w, d.height * w // d.width), Image.LANCZOS)
    im = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    im.alpha_composite(d, ((size - w) // 2, (size - d.height) // 2))
    return im


def full(size):
    im = back(S)
    im.alpha_composite(front(S, .84))
    mask = Image.new('L', (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=S * .22, fill=255)
    im.putalpha(mask)
    return im.resize((size, size), Image.LANCZOS)


full(256).save('icon.png')
full(192).save('icons/icon-192.png')
back(432).save('icons/adaptive-background-432.png')
fg = front(432, .62)   # inside the circle every launcher keeps
fg.save('icons/adaptive-foreground-432.png')
mono = Image.new('RGBA', fg.size, (255, 255, 255, 0))
mono.putalpha(fg.getchannel('A'))
px, a = fg.load(), mono.load()
for y in range(432):   # the face is cut out
    for x in range(432):
        if px[x, y][3] and sum(px[x, y][:3]) < 190:
            a[x, y] = (255, 255, 255, 0)
mono.save('icons/adaptive-monochrome-432.png')
