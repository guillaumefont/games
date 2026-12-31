#!/usr/bin/env python3
"""The cars' soft shadows (scripts/car_shadow.gd says what the pictures hold): tools/cars/shadows.gd flattens each
3D model along many rays of light, this averages them. python3 tools/cars/shadows.py [id ...] (needs numpy, Pillow,
`godot` on the path and a display: xvfb-run), then `godot --headless --path . --import`, and commit cars/shadows/."""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None
ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "cars" / "shadows"
MENU_PX = (640, 400)  # CarShadow's
TILE = (128, 64)
ANGLES, RAYS, COLS = 25, 32, 32
GRID = (5, 6)


def cells(path, px, cols):
    """The sheet's pictures, one a ray: [n, height, width], 0..1."""
    a = np.asarray(Image.open(path).convert("L"), np.float32) / 255
    rows = a.shape[0] // px[1]
    return a.reshape(rows, px[1], cols, px[0]).swapaxes(1, 2).reshape(-1, px[1], px[0])


def soften(a, times=1):
    """Hides the steps between the rays."""
    for _ in range(times):
        for ax in (0, 1):
            a = (np.roll(a, 1, ax) + 2 * a + np.roll(a, -1, ax)) / 4
    return a


def to8(a):
    # the picture's last pixels are bare ground, so nothing shows its edge
    h, w = a.shape
    x = np.minimum(np.arange(w), np.arange(w)[::-1])
    y = np.minimum(np.arange(h), np.arange(h)[::-1])
    edge = np.clip((np.minimum.outer(y, x) - 1) / (h * 0.06), 0, 1)
    return np.round(np.clip(a * edge, 0, 1) * 255).astype(np.uint8)


IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://cars/shadows/%s"

[params]

compress/mode=0
mipmaps/generate=%s
detect_3d/compress_to=0
"""


def save(a, name, mipmaps):
    Image.fromarray(a).save(OUT / name, optimize=True)
    if not (OUT / (name + ".import")).exists():
        (OUT / (name + ".import")).write_text(IMPORT % (name, "true" if mipmaps else "false"))


def main():
    ids = sys.argv[1:]
    OUT.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["godot", "--path", str(ROOT), "--rendering-method", "gl_compatibility", "--script",
                        "tools/cars/shadows.gd", "--", tmp, *ids], check=True, stdout=subprocess.DEVNULL)
        for f in sorted(Path(tmp).glob("*_race.png")):
            name = f.name[:-9]
            menu = [to8(soften(cells(f"{tmp}/{name}_menu{k}.png", MENU_PX, 8).mean(0), 2)) for k in range(2)]
            sky = soften(cells(f"{tmp}/{name}_menu2.png", (MENU_PX[0] // 2, MENU_PX[1] // 2), 16).mean(0), 4)
            menu.append(to8(np.asarray(Image.fromarray(sky).resize(MENU_PX, Image.BICUBIC))))
            save(np.dstack(menu), f"{name}_menu.png", True)
            c = cells(f, TILE, COLS)
            tiles = [c[k * RAYS:(k + 1) * RAYS].mean(0) for k in range(ANGLES)] + [c[ANGLES * RAYS:].mean(0)]
            atlas = np.zeros((TILE[1] * GRID[1], TILE[0] * GRID[0]), np.uint8)
            for k, t in enumerate(tiles):
                y, x = k // GRID[0] * TILE[1], k % GRID[0] * TILE[0]
                atlas[y:y + TILE[1], x:x + TILE[0]] = to8(soften(t))
            save(atlas, f"{name}_race.png", False)
            print(name, os.path.getsize(OUT / f"{name}_menu.png"), os.path.getsize(OUT / f"{name}_race.png"))


if __name__ == "__main__":
    main()
