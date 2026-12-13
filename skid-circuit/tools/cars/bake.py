"""Bakes lighting into Skidit's car drawings (Guillaume, 2026-12-13: "I want each car to be carefully
designed with baked-in ambient occlusion, shading, etc.").

draw_cars.py draws each car as flat shapes. This turns them into a lit render, the way a 3D car is lit
in a studio, but from the drawing alone:

1. A height map: the body rises from its outline with a rounded shoulder (distance to the edge), the
   cabin (the glass and the roof it surrounds) rises again above it, vents and intakes sink in.
2. Normals from that height.
3. Light: a soft sky from above, a key light from the front left, ambient occlusion where the surface
   sits below its surroundings (round the cabin's foot, in vents, along the wing, in panel gaps), and
   a studio environment reflected by the paint's clear coat and by the glass (two long soft boxes
   overhead, a dark floor at the sides, so the edges roll off to dark like real paint).

The paint stays grey around the shader's reference brightness (shaders/car_paint.gdshader tints by
luminance), so any paint colour keeps the baked light; the highlights go white like a clear coat.

    bake(flat, glass, mask) -> RGBA uint8 array      (all arrays H x W from draw_cars.py's renders)
"""
import numpy as np
from scipy import ndimage as ndi

PX = 1 / 240  # metres per pixel (draw_cars.PX_PER_M)

# heights in metres
BODY_H, BODY_R = 0.32, 0.30   # the body's height and how far in from the edge its shoulder rounds off
CABIN_H, CABIN_R = 0.30, 0.34
VENT_D = 0.05                 # vents and intakes sink in this deep
CLOSE = 0.29                  # gaps in the glasshouse up to twice this wide (m) are roof

# light directions: x to the nose (right), y down the picture, z up out of it
KEY = np.array([0.35, -0.45, 1.0])
KEY = KEY / np.linalg.norm(KEY)


def _lum(rgb):
    return rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114


def _profile(d, r):
    """A rounded shoulder: 0 at the edge, 1 from r inward (a quarter circle)."""
    t = np.clip(d / r, 0, 1)
    return np.sqrt(1 - (1 - t) ** 2)


def _box(rx, ry, cx, cy, wx, wy, soft):
    """A soft-edged rectangular light seen in the reflected direction (rx, ry)."""
    ax = np.clip((wx - np.abs(rx - cx)) / soft, 0, 1)
    ay = np.clip((wy - np.abs(ry - cy)) / soft, 0, 1)
    return (ax * ay) ** 1.5


def environment(r):
    """What the clear coat reflects in direction r: a grey studio, two long soft boxes overhead along
    the car, a warm bounce card at the front, a dark floor below the horizon."""
    rx, ry, rz = r[..., 0], r[..., 1], r[..., 2]
    up = np.clip(rz, 0, 1)
    e = 0.06 + 0.32 * up ** 1.4                               # walls darker, ceiling lighter
    e = np.where(rz < 0, 0.03, e)                              # the floor
    e = e + 1.0 * _box(rx, ry, -0.05, -0.45, 0.6, 0.16, 0.14)  # long soft box, upper side
    e = e + 0.5 * _box(rx, ry, -0.05, 0.45, 0.6, 0.1, 0.12)    # a dimmer one, lower side
    e = e + 0.35 * _box(rx, ry, 0.55, 0.0, 0.1, 0.35, 0.12)     # bounce card ahead of the nose
    return e


def _ao(h, body, k):
    """Ambient occlusion from the height map: how far each point sits below the average height around
    it, over a few radii (panel gaps, then vents, then the cabin's foot and the wing)."""
    occ = np.zeros_like(h)
    for s, w in ((2.5, 0.8), (7, 0.9), (18, 0.7), (40, 0.4)):
        occ += w * np.maximum(ndi.gaussian_filter(h, s * k) - h, 0) / (s * PX)
    return np.exp(-2.1 * occ) * body + (1 - body)


def bake(flat, glass, mask, k=1.0):
    """flat: the drawing without painted shading (RGBA 0-255), glass: white where glass is,
    mask: white where the paint is, all drawn at 240 px per metre times `k`. Returns the lit car
    (RGBA uint8)."""
    px = PX / k
    f = flat.astype(np.float32) / 255
    rgb, a = f[..., :3], f[..., 3]
    g = glass[..., 0].astype(np.float32) / 255 * a
    m = mask[..., 0].astype(np.float32) / 255
    body = (a > 0.5)
    lum = _lum(rgb)

    # --- height
    d = ndi.distance_transform_edt(body) * px
    b = body.astype(np.float32)
    # a rounded shoulder at the edge, then the body's own curvature: wide parts (the wheel arches)
    # crown higher than narrow ones, and the whole top domes gently towards the middle
    h = (0.55 * BODY_H * _profile(d, BODY_R) + 0.5 * BODY_H * ndi.gaussian_filter(b, 45 * k)
         + 0.35 * BODY_H * ndi.gaussian_filter(b, 120 * k)) * b
    # the cabin: the glass and the roof it frames (closed across, so a roof between a windscreen and
    # side windows rises with them)
    gl = ndi.binary_opening(g > 0.5, iterations=max(1, round(2 * k)))
    grow = ndi.distance_transform_edt(~gl) < CLOSE / px
    cabin = ndi.binary_fill_holes(ndi.distance_transform_edt(grow) >= CLOSE / px) | gl
    cabin = ndi.binary_fill_holes(cabin) & body
    dc = ndi.distance_transform_edt(cabin) * px
    h = h + CABIN_H * _profile(dc, CABIN_R)
    # dark parts on the body that aren't glass: vents, intakes, grilles sink in; thin dark lines groove
    dark = np.clip((0.22 - lum) / 0.22, 0, 1) * (1 - m) * (1 - g) * body
    h = h - VENT_D * ndi.gaussian_filter(dark, 1.0 * k)
    groove = np.clip((0.55 - lum) / 0.4, 0, 1) * m
    h = h - 0.006 * groove
    h = ndi.gaussian_filter(h, 1.6 * k) * body

    # --- normals
    gy, gx = np.gradient(h, px)
    n = np.dstack([-gx, -gy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    nz = n[..., 2]

    # --- light
    ao = _ao(h, body, k)
    sky = 0.5 + 0.5 * nz
    key = np.clip(n @ KEY, 0, 1)
    diffuse = (0.5 * sky + 0.55 * key) * ao
    r = np.dstack([2 * nz * n[..., 0], 2 * nz * n[..., 1], 2 * nz * nz - 1])
    env = environment(r) * (0.55 + 0.45 * ao)
    fres = 0.05 + 0.95 * (1 - nz) ** 4

    paint_col = rgb * diffuse[..., None] + (0.18 + 0.5 * fres)[..., None] * env[..., None] - 0.05 * (1 - ao)[..., None]
    glass_env = np.maximum(env - 0.2, 0) * 0.9 + 0.05 * env
    # glass: its own tint, a cool sky gradient across it (lighter towards the key light), and the
    # soft boxes as sharp streaks
    sky_tint = np.array([0.55, 0.68, 0.78])
    across = np.clip(0.5 - 0.5 * (n[..., 1] * 2.0 + n[..., 0] * 0.8), 0, 1) * 0.15
    glass_col = (rgb * (0.6 + 0.3 * diffuse)[..., None] + across[..., None] * sky_tint
                 + (0.25 + 0.75 * fres)[..., None] * glass_env[..., None] * 1.1)
    part_col = rgb * diffuse[..., None] + (0.06 + 0.3 * fres)[..., None] * env[..., None]

    out = part_col
    out = out * (1 - g)[..., None] + glass_col * g[..., None]
    out = out * (1 - m)[..., None] + paint_col * m[..., None]
    out = np.clip(out, 0, 1)
    res = np.dstack([out, a])
    return (res * 255 + 0.5).astype(np.uint8)


if __name__ == "__main__":
    import sys
    from PIL import Image
    flat, glass, mask, out = sys.argv[1:5]
    ld = lambda p: np.array(Image.open(p).convert("RGBA"))
    Image.fromarray(bake(ld(flat), ld(glass), ld(mask))).save(out)
