"""Makes textures/ciel.jpg, the sky and the sea round the platform: python3 tools/sky.py SKY.jpg (Pillow and numpy).

SKY.jpg is "Kloofendal 48d Partly Cloudy (Pure Sky)" of polyhaven.com (CC0), tonemapped JPG. The game wraps the picture
round a cylinder-like dome: full turn in width, from 50 degrees below the horizon to 70 above in height.
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter
Image.MAX_IMAGE_PIXELS = None
W, H, LOW, HIGH = 2048, 1024, -50.0, 70.0
src = Image.open(sys.argv[1]).convert('RGB').resize((4096, 2048), Image.LANCZOS)
# a painted look: small details melt, edges of the clouds stay
src = np.asarray(src.filter(ImageFilter.MedianFilter(9)).filter(ImageFilter.ModeFilter(5)).filter(ImageFilter.GaussianBlur(1.2)), float) / 255
el = HIGH - (np.arange(H) + .5) / H * (HIGH - LOW)
rows = np.clip((90 - (5 + np.clip(el, 0, None) * 1.1)) / 180 * 2048, 0, 1023).astype(int)
sky = src[rows][:, ::2]
# clouds are what is not blue
lum = sky.mean(2); cloud = np.clip((sky[..., 0] - sky[..., 2] * .45 - .14) / .42, 0, 1)
cloud = cloud * cloud * (3 - 2 * cloud)
t = np.clip(el / 60, 0, 1)[:, None, None]
blue = np.array([.50, .80, .93]) * (1 - t) ** 1.5 + np.array([.13, .42, .72]) * (1 - (1 - t) ** 1.5)
lit = np.array([.62, .76, .88]) + (np.array([1.0, .99, .96]) - np.array([.62, .76, .88])) * np.clip((lum - .5) / .38, 0, 1)[..., None]
sky = blue * (1 - cloud[..., None]) + lit * cloud[..., None]
# the sea, far below: turquoise, darker towards the viewer, with long swells
rng = np.random.default_rng(2)
d = np.clip(-el, 0.01, None)
near = np.clip(d / 50, 0, 1)[:, None, None]
sea = np.array([.38, .78, .80]) * (1 - near) ** 1.3 + np.array([.05, .38, .50]) * (1 - (1 - near) ** 1.3)
waves = np.zeros((H, W))
for cells in (40, 90, 200):
    g = rng.standard_normal((H // 2 * 2, cells)); g = np.concatenate([g, g[:, :2]], 1)
    x = np.arange(W) / W * cells; i = x.astype(int); f = x - i; f = f * f * (3 - 2 * f)
    depth = np.log(d) * 26; j = np.floor(depth).astype(int) % H; fy = (depth % 1)[:, None]
    a = g[j][:, i] * (1 - f) + g[j][:, i + 1] * f; b = g[(j + 1) % H][:, i] * (1 - f) + g[(j + 1) % H][:, i + 1] * f
    waves += a * (1 - fy) + b * fy
sea = sea * (1 + waves[..., None] * .035) + np.clip(waves - 2.6, 0, .5)[..., None] * .16 * (1 - near)
out = np.where((el >= 0)[:, None, None], sky, sea)
haze = np.exp(-np.abs(el) / 2.6)[:, None, None] * .75
out = out * (1 - haze) + np.array([.80, .93, .97]) * haze
Image.fromarray((np.clip(out, 0, 1) * 255).astype('u1')).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'textures', 'ciel.jpg'), quality=88)

# the floor: dark steel with rows of raised studs, 2 m a side, grey so that the mesh gives the colour
N = 256; a = np.full((N, N), .80); yy, xx = np.mgrid[0:N, 0:N].astype(float)
for i in range(8):
    for j in range(8):
        cx, cy = (i + (j % 2) * .5 + .25) * 32 % N, (j + .5) * 32
        dx = (xx - cx + N / 2) % N - N / 2; dy = yy - cy
        r = np.hypot(dx, dy) / 9.5
        a += np.where(r < 1.25, (1 - np.clip(r, 0, 1) ** 3) * .07 - (dx + dy) / 13 * .16 * np.exp(-((r - .85) / .28) ** 2), 0)
a += rng.normal(0, .014, (N, N))
Image.fromarray((np.clip(a, 0, 1) * 255).astype('u1')).convert('RGB').save(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'textures', 'tole.png'), optimize=True)
