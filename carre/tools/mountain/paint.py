"""The dotted lines along the runs, painted on the snow: assets/mountain/paint.bin, one dot per cell.
Red: how far inside the run (-4 .. 4 m), so the line lies where it is 0. Green, blue: where in the row of
dots it is (cosine, sine), so it reads smoothly between cells. Alpha: the run's colour.
Between a slalom's gates two more lines run from pole to pole, in grey (alpha 0.05).
Where runs cross, their shapes are one: no line runs across a piste. bake.py calls this last."""
import json, os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "mountain")
DOTS = 12.0            # m from one to the next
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
	for p in m["pistes"]:
		if "gates" in p:
			lane(p, m, inside, turn, ink)
	b = lambda a: np.clip(np.round(a * 255), 0, 255).astype(np.uint8)
	a = np.stack([b(inside / 8 + 0.5), b(np.cos(turn) * 0.5 + 0.5), b(np.sin(turn) * 0.5 + 0.5), b(ink)], 2)
	a[inside <= -4] = 0
	path = os.path.join(OUT, "paint.bin")
	Image.fromarray(a).save(path, "WEBP", lossless=True, quality=100, method=6, exact=True)
	print("paint.bin", os.path.getsize(path))


def lane(p, m, inside, turn, ink):
	"""The way through a slalom: drawn where it is nearer than the run's own edge."""
	nx, nz, c = m["nx"], m["nz"], m["cell"]
	g = np.array(p["gates"], float)
	half = {"slalom": 3.4, "giant": 4.6}[p["kind"]]
	# smooth through the gates, along the way each one looks
	pts = []
	for a, b in zip(g[:-1], g[1:]):
		d = np.hypot(*(b - a)[:2])
		t = np.linspace(0, 1, 14, endpoint=False)[:, None]
		pts.append((2*t**3 - 3*t**2 + 1) * a[:2] + (t**3 - 2*t**2 + t) * a[2:] * d + (3*t**2 - 2*t**3) * b[:2] + (t**3 - t**2) * b[2:] * d)
	l = np.vstack(pts + [g[-1:, :2]])
	seg = np.hypot(*np.diff(l, axis=0).T)
	start = np.concatenate([[0], np.cumsum(seg)])
	k = 2 * np.pi * round(start[-1] / DOTS) / start[-1]
	lo, hi = l.min(0) - 12, l.max(0) + 12
	i0, i1 = [int(np.clip((v - m["x0"]) / c, 0, nx)) for v in (lo[0], hi[0])]
	j0, j1 = [int(np.clip((v - m["z0"]) / c, 0, nz)) for v in (lo[1], hi[1])]
	z, x = np.mgrid[j0:j1, i0:i1] * c
	best = np.full(x.shape, np.inf)
	s = np.zeros(x.shape)
	for a, e, d0, n in zip(l[:-1], l[1:], start, seg):
		u = (e - a) / n
		dx, dz = x + m["x0"] - a[0], z + m["z0"] - a[1]
		t = dx * u[0] + dz * u[1]
		past = (d0 == 0) & (t < 0) | (d0 + n > start[-1] - 0.01) & (t > n)
		t = np.clip(t, 0, n)
		r = np.hypot(dx - t * u[0], dz - t * u[1])
		near = r < best
		best = np.where(near, r, best)
		s = np.where(near, np.where(past, GAP / k, d0 + t), s)
	w = np.s_[j0:j1, i0:i1]
	mine = np.clip(best - half, -4, 4)            # counted the other way, so that the sum of both never jumps over 0
	over = mine < inside[w]
	inside[w] = np.where(over, mine, inside[w])
	turn[w] = np.where(over, s * k, turn[w])
	ink[w] = np.where(over, 0.05, ink[w])


if __name__ == "__main__":
	paint()
