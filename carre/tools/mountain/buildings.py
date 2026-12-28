"""Bakes the shadows of everything built (houses, restaurants, lift stations, pylons) into assets/mountain/sun.bin.

	godot --headless --path . --script tools/buildings.gd -- /tmp/built.bin
	python3 tools/mountain/buildings.py /tmp/built.bin

Run it after bake.py, and after moving or adding a building. A shadow already there only ever gets darker, so after
taking one away the whole mountain has to be baked again."""
import json, os, sys
import numpy as np
import scipy.ndimage as nd
from numba import njit
from PIL import Image

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/mountain")
STEP = 0.2                    # m a dot of the building as the sun sees it
PER = 3                       # looks per metre of snow, each way
info = json.load(open(os.path.join(DIR, "mountain.json")))
read = lambda n: np.array(Image.open(os.path.join(DIR, n)))
h = read("height.bin").astype(np.float64)[:, :, :3] @ [1 / 256, 1, 256] + info["low"]
old = read("sun.bin")
old = (old if old.ndim == 2 else old[:, :, 0]).astype(np.float32) / 255
S = np.array(info["sun"], float)
S /= np.linalg.norm(S)
A = np.cross([0, 1, 0], S)
A /= np.linalg.norm(A)
B = np.cross(S, A)


@njit(cache=True)
def seen(tris, a0, b0, na, nb, step):
	"""How near the sun each dot of the picture is covered."""
	out = np.full((nb, na), -1e9)
	for t in tris:
		(ax, ay, az), (bx, by, bz), (cx, cy, cz) = t
		ax, bx, cx = (ax - a0) / step, (bx - a0) / step, (cx - a0) / step
		ay, by, cy = (ay - b0) / step, (by - b0) / step, (cy - b0) / step
		area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
		if abs(area) < 1e-9:
			continue
		for j in range(max(int(min(ay, by, cy)), 0), min(int(max(ay, by, cy)) + 2, nb)):
			for i in range(max(int(min(ax, bx, cx)), 0), min(int(max(ax, bx, cx)) + 2, na)):
				u = ((bx - i) * (cy - j) - (by - j) * (cx - i)) / area
				v = ((cx - i) * (ay - j) - (cy - j) * (ax - i)) / area
				w = 1 - u - v
				if u >= -0.02 and v >= -0.02 and w >= -0.02:
					out[j, i] = max(out[j, i], u * az + v * bz + w * cz)
	return out


tris = np.fromfile(sys.argv[1], "<f4").reshape(-1, 3, 3).astype(np.float64)
mid = tris.mean(1)
lit = np.ones_like(old)
keys = np.floor(mid[:, [0, 2]] / 48).astype(int)
for key in np.unique(keys, axis=0):
	mine = tris[(keys == key).all(1)]
	p = mine.reshape(-1, 3)
	sun = np.stack([p @ A, p @ B, p @ S], 1).reshape(-1, 3, 3)
	a0, b0 = sun[:, :, 0].min() - 1, sun[:, :, 1].min() - 1
	na, nb = int((sun[:, :, 0].max() + 1 - a0) / STEP) + 1, int((sun[:, :, 1].max() + 1 - b0) / STEP) + 1
	near = seen(sun, a0, b0, na, nb, STEP)
	# the snow they can reach: down the sun's way, 70 m at most
	away = -S[[0, 2]] / np.hypot(S[0], S[2]) * 70
	lo = np.minimum(p[:, [0, 2]].min(0), p[:, [0, 2]].min(0) + away) - 3
	hi = np.maximum(p[:, [0, 2]].max(0), p[:, [0, 2]].max(0) + away) + 3
	i0, j0 = np.maximum(np.floor(lo - [info["x0"], info["z0"]]).astype(int), 0)
	i1, j1 = np.minimum(np.ceil(hi - [info["x0"], info["z0"]]).astype(int), [old.shape[1], old.shape[0]])
	if i1 <= i0 or j1 <= j0:
		continue
	x = info["x0"] + i0 - 0.5 + (np.arange((i1 - i0) * PER) + 0.5) / PER - 0.5
	z = info["z0"] + j0 - 0.5 + (np.arange((j1 - j0) * PER) + 0.5) / PER - 0.5
	x, z = np.meshgrid(x, z)
	y = nd.map_coordinates(h, [(z - info["z0"]) / 2, (x - info["x0"]) / 2], order=1, mode="nearest")
	g = np.stack([x, y, z], 2)
	i = np.round((g @ A - a0) / STEP).astype(int)
	j = np.round((g @ B - b0) / STEP).astype(int)
	ok = (i >= 0) & (j >= 0) & (i < na) & (j < nb)
	dark = np.zeros(x.shape)
	dark[ok] = near[j[ok], i[ok]] > (g @ S)[ok] + 0.25
	dark = nd.gaussian_filter(dark, 0.45 * PER).reshape(j1 - j0, PER, i1 - i0, PER).mean((1, 3))
	w = np.s_[j0:j1, i0:i1]
	lit[w] *= 1 - dark
new = np.minimum(old, 0.06 + 0.94 * lit)
print("darker by more than a fifth: %d m2" % (new < old - 0.2).sum())
Image.fromarray((np.round(new * 24) * 255 / 24).round().astype(np.uint8)).save(os.path.join(DIR, "sun.bin"), "WEBP", lossless=True, quality=100, method=6, exact=True)
