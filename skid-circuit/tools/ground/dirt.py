#!/usr/bin/env python3
"""Makes ground/dirt.webp, the tiling close-up of a dirt road (World._dirt_road, shaders/dirt_road.gdshader).

    pip install numpy pillow
    python3 tools/ground/dirt.py          then: godot --headless --path . --import

16 m of ground a side. Red and green: which way the surface leans (128 = level), so the game can light it from each
circuit's own sun. Blue: loose stones, how pale each one is (0 = none).
"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "ground", "dirt.webp")
N = 1024
SIZE = 16.0  # m
PX = N / SIZE
STEEP = 0.9  # the slope that red and green's ends stand for
rng = np.random.default_rng(7)


def clouds(lo, hi):
    """Tiling noise with shapes from `lo` to `hi` metres across, -1..1 or so."""
    f = np.hypot(np.fft.fftfreq(N)[:, None], np.fft.rfftfreq(N)[None]) * PX  # per metre
    band = np.exp(-(f * lo) ** 2) * (1 - np.exp(-(f * hi) ** 2)) / np.maximum(f, 1e-6)
    out = np.fft.irfft2(np.fft.rfft2(rng.standard_normal((N, N))) * band, s=(N, N))
    return out / out.std() * 0.5


# clods and lumps, flattened on top as if driven over
lumps = clouds(0.16, 0.7)
height = 0.035 * np.tanh(lumps * 1.6) + 0.05 * clouds(0.5, 2.5)
stone = np.zeros((N, N))

# stones: rounded, a little angular, the small ones many
for _ in range(1500):
    r = min(0.07 * (1 - rng.random()) ** -0.45, 0.26)  # m
    cx, cy = rng.random(2) * N
    k = int(r * PX * 1.6) + 2
    xs, ys = np.arange(-k, k + 1), np.arange(-k, k + 1)
    ix, iy = (xs + int(cx)) % N, (ys + int(cy)) % N
    gx, gy = np.meshgrid(xs - cx % 1, ys - cy % 1)
    a = rng.random() * np.pi
    u, v = gx * np.cos(a) + gy * np.sin(a), (gy * np.cos(a) - gx * np.sin(a)) * rng.uniform(1.1, 1.6)
    corners = 1 + 0.1 * np.cos(np.arctan2(v, u) * rng.integers(3, 6) + rng.random() * 6)
    d = np.hypot(u, v) / (r * PX) * corners
    dome = np.sqrt(np.clip(1 - d ** 2.6, 0, 1)) * r * 0.55
    at = np.ix_(iy, ix)
    inside = np.clip((1 - d) * r * PX, 0, 1)
    height[at] = np.maximum(height[at], height[at] * (1 - inside) + dome)
    stone[at] = np.maximum(stone[at] * (1 - inside), inside * rng.uniform(0.45, 1.0))

gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * PX / 2
gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * PX / 2
lean = [np.clip(g / STEEP, -1, 1) * 127 + 128 for g in (gx, gy)]
Image.fromarray(np.dstack([*lean, stone * 255]).round().astype(np.uint8)).save(OUT, quality=88, method=6)
