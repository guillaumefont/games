"""App icons from the renders of tools/thumbs.gd: python3 tools/icons.py (needs Pillow)."""
import os
from PIL import Image
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
BG = (143, 163, 189, 255)
def bg(n):
    im = Image.new('RGBA', (n, n)); px = im.load()
    for y in range(n):
        for x in range(n):
            k = min(1, (((x / n - .5) ** 2 + (y / n - .42) ** 2) ** .5) * 1.25)
            px[x, y] = tuple(int(a + (b - a) * k) for a, b in zip((205, 218, 234), (96, 118, 150))) + (255,)
    return im
solo = Image.open(D + '/icons/solo.png'); fg = Image.open(D + '/icons/fg.png')
full = bg(512); full.alpha_composite(solo)
full.resize((256, 256), Image.LANCZOS).save(D + '/icon.png'); full.resize((192, 192), Image.LANCZOS).save(D + '/icons/icon-192.png')
bg(432).save(D + '/icons/adaptive-background-432.png'); fg.save(D + '/icons/adaptive-foreground-432.png')
mono = Image.new('RGBA', fg.size, (255, 255, 255, 0)); mono.putalpha(fg.getchannel('A')); mono.save(D + '/icons/adaptive-monochrome-432.png')
for f in ('solo', 'fg'):
    os.remove(D + f'/icons/{f}.png')
