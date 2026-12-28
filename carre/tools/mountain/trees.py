"""Bakes the light of the forest: on a tree, and on where each one stands.

	godot --headless --path . --script tools/trees.gd -- /tmp/trees.bin
	python3 tools/mountain/trees.py /tmp/trees.bin

tree_light.bin: for each corner of the three meshes (`Woods.TREES`), 8 bytes. The sun on it depends on how the tree is
turned: a0 + a1 cos + b1 sin + a2 cos 2 + b2 sin 2 of the sun's bearing from the tree (5 bytes), then how much of the sky
it sees, how much of the snow, and nothing. Branches throw shade on those below.
tree_stand.bin: for each tree 3 bytes: the sun at its foot, the sun at its top (the mountain's shade and its
neighbours'), how open the sky is round it.

Run it after bake.py, or when the shape of a tree changes."""
import json, os, sys
import numpy as np
from numba import njit, prange
from PIL import Image

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/mountain")
info = json.load(open(os.path.join(DIR, "mountain.json")))
S = np.array(info["sun"], float)
S /= np.linalg.norm(S)
RAYS = 220
TURNS = 16
rng = np.random.default_rng(4)


@njit(cache=True)
def hits(o, d, tris):
	for t in tris:
		a, e, f = t[0], t[1] - t[0], t[2] - t[0]
		px, py, pz = d[1] * f[2] - d[2] * f[1], d[2] * f[0] - d[0] * f[2], d[0] * f[1] - d[1] * f[0]
		det = e[0] * px + e[1] * py + e[2] * pz
		if abs(det) < 1e-12:
			continue
		s = o - a
		u = (s[0] * px + s[1] * py + s[2] * pz) / det
		if u < 0 or u > 1:
			continue
		qx, qy, qz = s[1] * e[2] - s[2] * e[1], s[2] * e[0] - s[0] * e[2], s[0] * e[1] - s[1] * e[0]
		v = (d[0] * qx + d[1] * qy + d[2] * qz) / det
		if v < 0 or u + v > 1:
			continue
		if (f[0] * qx + f[1] * qy + f[2] * qz) / det > 1e-4:
			return True
	return False


@njit(parallel=True, cache=True)
def bake(tris, norms, bary, rays, suns):
	"""For each corner: the sun from each bearing, the sky, the snow; the best straight line through what the face gets."""
	n, m = len(tris), len(bary)
	k = len(suns)
	got = np.zeros((n, m, k + 2))
	for i in prange(n):
		nn = norms[i]
		for j in range(m):
			w = bary[j]
			o = w[0] * tris[i, 0] + w[1] * tris[i, 1] + w[2] * tris[i, 2] + nn * 2e-3
			for q in range(k):
				c = nn[0] * suns[q, 0] + nn[1] * suns[q, 1] + nn[2] * suns[q, 2]
				# needles are rough: the light goes a little round the edge
				lit = max(c * 0.85 + 0.15, 0.0)
				if lit > 0 and not hits(o, suns[q], tris):
					got[i, j, q] = lit
			sky = snow = 0.0
			for r in rays:
				c = nn[0] * r[0] + nn[1] * r[1] + nn[2] * r[2]
				if c <= 0 or hits(o, r, tris):
					continue
				if r[1] > 0:
					sky += c
				else:
					snow += c
			got[i, j, k] = sky * 4 / len(rays)
			got[i, j, k + 1] = snow * 4 / len(rays)
	return got


raw = open(sys.argv[1], "rb").read()
at = 0
rays = rng.normal(size=(RAYS, 3))
rays /= np.linalg.norm(rays, axis=1)[:, None]
turn = np.arange(TURNS) * 2 * np.pi / TURNS
flat = np.hypot(S[0], S[2])
suns = np.stack([np.cos(turn) * flat, np.full(TURNS, S[1]), np.sin(turn) * flat], 1)
bary = np.array([[i, j, 6 - i - j] for i in range(7) for j in range(7 - i)], float) * 0.94 / 6 + 0.02
fit = np.linalg.pinv(bary)
waves = np.stack([np.ones(TURNS), np.cos(turn), np.sin(turn), np.cos(2 * turn), np.sin(2 * turn)], 1)
out = b""
while at < len(raw):
	n = int(np.frombuffer(raw, "<u4", 1, at)[0])
	v = np.frombuffer(raw, "<f4", n * 3, at + 4).reshape(-1, 3, 3).astype(float)
	norm = np.frombuffer(raw, "<f4", n * 3, at + 4 + n * 12).reshape(-1, 3, 3)[:, 0].astype(float)
	at += 4 + n * 24
	got = bake(v, norm, bary, rays, suns)
	corner = np.einsum("cm,imk->ick", fit, got).reshape(n, -1).clip(0, 1)
	sun = corner[:, :TURNS] @ np.linalg.pinv(waves).T
	b = np.zeros((n, 8))
	b[:, 0] = sun[:, 0]
	b[:, 1:5] = sun[:, 1:] * 0.5 + 0.5
	b[:, 5:7] = corner[:, TURNS:]
	print(n // 3, "faces, sun %.2f sky %.2f snow %.2f, off by %.3f" % (sun[:, 0].mean(), b[:, 5].mean(), b[:, 6].mean(), np.abs(sun @ waves.T - corner[:, :TURNS]).mean()))
	out += (b.clip(0, 1) * 255).round().astype(np.uint8).tobytes()
open(os.path.join(DIR, "tree_light.bin"), "wb").write(out)

pic = lambda n: np.array(Image.open(os.path.join(DIR, n)))
h = pic("height.bin").astype(np.float64)[:, :, :3] @ [1 / 256, 1, 256] + info["low"]
f = np.fromfile(os.path.join(DIR, "things.bin"), "<f4").reshape(-1, 3).astype(float)
CELL = 16.0
gx, gz = ((f[:, 0] - info["x0"]) // CELL).astype(int), ((f[:, 1] - info["z0"]) // CELL).astype(int)
nx, nz = gx.max() + 2, gz.max() + 2
order = np.argsort(gz * nx + gx, kind="stable")
start = np.searchsorted((gz * nx + gx)[order], np.arange(nx * nz + 1))


@njit(cache=True)
def ground(h, x, z, x0, z0):
	a, b = (x - x0) / 2, (z - z0) / 2
	a, b = min(max(a, 0), h.shape[1] - 1.001), min(max(b, 0), h.shape[0] - 1.001)
	i, j = int(a), int(b)
	a -= i
	b -= j
	return (h[j, i] * (1 - a) + h[j, i + 1] * a) * (1 - b) + (h[j + 1, i] * (1 - a) + h[j + 1, i + 1] * a) * b


@njit(parallel=True, cache=True)
def stand(f, h, order, start, nx, nz, x0, z0, S, cell):
	out = np.zeros((len(f), 3))
	flat = np.hypot(S[0], S[2])
	sx, sz, up = S[0] / flat, S[2] / flat, S[1] / flat
	foot = np.array([ground(h, t[0], t[1], x0, z0) for t in f])
	for i in prange(len(f)):
		x, z, tall = f[i]
		for part in range(2):
			y = foot[i] + tall * (0.12, 0.85)[part]
			# the mountain: the sun is half a degree wide
			lit = 1.0
			far = 3.0
			while far < 1400 and lit > 0:
				over = y + far * up - ground(h, x + sx * far, z + sz * far, x0, z0)
				lit = min(lit, min(max(over / (0.012 * far + 0.4) + 0.5, 0.0), 1.0))
				far += 2.0 + far * 0.01
			out[i, part] = lit
		shut = 0.0
		ci, cj = int((x - x0) // cell), int((z - z0) // cell)
		for b in range(max(cj - 2, 0), min(cj + 3, nz)):
			for a in range(max(ci - 2, 0), min(ci + 3, nx)):
				for q in range(start[b * nx + a], start[b * nx + a + 1]):
					j = order[q]
					if j == i:
						continue
					dx, dz = f[j, 0] - x, f[j, 1] - z
					d = np.hypot(dx, dz)
					if d > 32 or d < 0.3:
						continue
					# its share of the sky round this one
					top = foot[j] + f[j, 2] - (foot[i] + tall * 0.35)
					if top > 0:
						shut += min(f[j, 2] * 0.3 / (d * 6.283), 0.12) * (top / np.hypot(top, d))
					along = dx * sx + dz * sz
					if along <= 0:
						continue
					off = abs(dx * sz - dz * sx)
					for part in range(2):
						y = foot[i] + tall * (0.12, 0.85)[part] + along * up - foot[j]
						if y < 0 or y > f[j, 2]:
							continue
						r = 0.2 * f[j, 2] * (1.05 - y / f[j, 2])
						out[i, part] *= 1 - 0.8 * min(max((r - off) / 0.5 + 0.5, 0.0), 1.0)
		out[i, 2] = max(1 - 1.5 * shut, 0.25)
	return out


o = stand(f, h, order, start, nx, nz, info["x0"], info["z0"], S, CELL)
print(len(f), "trees: foot in the sun %.2f, top %.2f, open sky %.2f (%.2f to %.2f)" % (*o.mean(0), *np.percentile(o[:, 2], [5, 95])))
(o * 255).round().astype(np.uint8).tofile(os.path.join(DIR, "tree_stand.bin"))
