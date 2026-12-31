"""The dotted lines along the runs, painted on the snow: assets/mountain/paint.bin, one dot per cell.
Red: how far inside the run (-4 .. 4 m), so the line lies where it is 0. Green, blue: where in the row of
dots it is (cosine, sine), so it reads smoothly between cells. Alpha: the run's colour.
Where runs cross, their shapes are one: no line runs across a piste. bake.py calls this last."""
import json, os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "mountain")
DOTS = 12.0            # m from one to the next
ROAD = 3.4             # m, half the width of a road
GAP = 2 * np.pi / 3     # between two dots, also when the snow shader doubles them close by
INK = {"blue": 0.2, "red": 0.5, "black": 0.8}


def paint():
	m = json.load(open(os.path.join(OUT, "mountain.json")))
	nx, nz, c = m["nx"], m["nz"], m["cell"]
	inside = np.full((nz, nx), -4.0)
	turn = np.zeros((nz, nx))
	ink = np.zeros((nz, nx))
	for p in m["pistes"]:
		l = np.array(p["line"], float)
		half = p["half"] - 0.6
		seg = np.hypot(*np.diff(l, axis=0).T)
		start = np.concatenate([[0], np.cumsum(seg)])
		# a whole number of dots, so both ends look the same
		k = 2 * np.pi * max(round(start[-1] / DOTS), 1) / start[-1]
		best = np.full((nz, nx), np.inf)
		s = np.zeros((nz, nx))
		for a, b, d0, n in zip(l[:-1], l[1:], start, seg):
			lo, hi = np.minimum(a, b) - half - 6, np.maximum(a, b) + half + 6
			i0, i1 = [int(np.clip((v - m["x0"]) / c, 0, nx)) for v in (lo[0], hi[0])]
			j0, j1 = [int(np.clip((v - m["z0"]) / c, 0, nz)) for v in (lo[1], hi[1])]
			if i0 >= i1 or j0 >= j1:
				continue
			z, x = np.mgrid[j0:j1, i0:i1] * c
			x, z = x + m["x0"] - a[0], z + m["z0"] - a[1]
			t = (x * (b - a)[0] + z * (b - a)[1]) / n
			past = (d0 == 0) & (t < 0) | (d0 + n > start[-1] - 0.01) & (t > n)     # round the ends: no line
			t = np.clip(t, 0, n)
			r = np.hypot(x - t * (b - a)[0] / n, z - t * (b - a)[1] / n)
			w = np.s_[j0:j1, i0:i1]
			near = r < best[w]
			best[w] = np.where(near, r, best[w])
			s[w] = np.where(near, np.where(past, GAP / k, d0 + t), s[w])
		mine = np.clip(half - best, -4, 4)
		over = mine > inside
		inside[over] = mine[over]
		turn[over] = s[over] * k
		ink[over] = INK[p["color"]]
	# no line across the flats where lifts start and end
	for f in m["flats"]:
		l = np.array(f["line"], float)
		z, x = np.mgrid[0:nz, 0:nx] * c
		x, z = x + m["x0"], z + m["z0"]
		best = np.full((nz, nx), np.inf)
		for a, b in zip(l[:-1], l[1:]):
			u = b - a
			t = np.clip(((x - a[0]) * u[0] + (z - a[1]) * u[1]) / (u @ u), 0, 1)
			best = np.minimum(best, np.hypot(x - a[0] - t * u[0], z - a[1] - t * u[1]))
		mine = np.clip(f["half"] + 1 - best, -4, 4)
		over = mine > inside
		inside[over] = mine[over]
		turn[over] = GAP
	# the roads, where no run lies: their own "colour", and how far inside the edge; no dots
	for r in m.get("roads", []) + [{"line": l} for l in m.get("streets", [])]:
		l = np.array([q[:2] for q in r["line"] if True], float)
		kinds = [q[3] if len(q) > 3 else 0 for q in r["line"]]
		for n, (a, b) in enumerate(zip(l[:-1], l[1:])):
			if kinds[n] == 2:
				continue
			across = 1 in kinds[max(n - 3, 0):n + 4]           # a crossing starts at the run's very edge
			lo, hi = np.minimum(a, b) - 13, np.maximum(a, b) + 13
			i0, i1 = [int(np.clip((v - m["x0"]) / c, 0, nx)) for v in (lo[0], hi[0])]
			j0, j1 = [int(np.clip((v - m["z0"]) / c, 0, nz)) for v in (lo[1], hi[1])]
			if i0 >= i1 or j0 >= j1:
				continue
			z, x = np.mgrid[j0:j1, i0:i1] * c
			x, z = x + m["x0"] - a[0], z + m["z0"] - a[1]
			u = b - a
			t = np.clip((x * u[0] + z * u[1]) / (u @ u), 0, 1)
			w = np.s_[j0:j1, i0:i1]
			mine = ROAD - np.hypot(x - t * u[0], z - t * u[1])
			if across:                        # no dots where the run's cells meet the road's: between two inks lies a third
				turn[w] = np.where(mine > -8, GAP, turn[w])
			mine = np.clip(mine, -4, 4)
			# over a run it takes the place of whatever was there, 4 m to each side: its edge is read between two cells
			take = (mine > -4) & np.where(ink[w] == 1.0, mine > inside[w], (inside[w] <= -4) | (across))
			inside[w] = np.where(take, mine, inside[w])
			ink[w] = np.where(take, 1.0, ink[w])
	b = lambda a: np.clip(np.round(a * 255), 0, 255).astype(np.uint8)
	a = np.stack([b(inside / 8 + 0.5), b(np.cos(turn) * 0.5 + 0.5), b(np.sin(turn) * 0.5 + 0.5), b(ink)], 2)
	a[inside <= -4] = 0
	path = os.path.join(OUT, "paint.bin")
	Image.fromarray(a).save(path, "WEBP", lossless=True, quality=100, method=6, exact=True)
	print("paint.bin", os.path.getsize(path))


if __name__ == "__main__":
	paint()
