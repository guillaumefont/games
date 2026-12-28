"""Makes the mountain: python3 tools/mountain/bake.py (needs numpy, scipy, numba, pillow; a few minutes).

Reads plan.py, writes assets/mountain/*. Steps: stretch a surface over the hand-drawn lines, roughen it, let water cut it, break
cliffs out of it; let snow fall, blow and slide; groom the runs and build the jumps; plant trees and rocks;
and work out the sun's shadows and the light of the sky.
"""
import json, os, sys
import numpy as np
from numba import njit, prange
from scipy import ndimage as nd
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import plan as P

ROOT = os.path.join(HERE, "..", "..")
OUT = os.path.join(ROOT, "assets", "mountain")
TMP = os.environ.get("BAKE_TMP", "/tmp/mountain")
os.makedirs(OUT, exist_ok=True)
os.makedirs(TMP, exist_ok=True)
SUN = np.array([-0.84, 0.47, -0.27])          # towards the sun, as Scenery.SUN: low, ahead on the left going down
SUN /= np.linalg.norm(SUN)
rng = np.random.default_rng(4)


def smooth(a, b, x):
	t = np.clip((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)


# --- noise: tiling-free value/gradient noise on any grid

def _hash(ix, iy, seed):
	h = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + seed * 1274126177) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	return h ^ (h >> 16)


def noise(x, z, scale, seed):
	"""Gradient noise, about -1 .. 1."""
	u, v = x / scale, z / scale
	i, j = np.floor(u), np.floor(v)
	fu, fv = u - i, v - j
	su = fu * fu * fu * (fu * (fu * 6 - 15) + 10)
	sv = fv * fv * fv * (fv * (fv * 6 - 15) + 10)
	def g(a, b):
		ang = _hash(i + a, j + b, seed) * (2 * np.pi / 4294967296.0)
		return np.cos(ang) * (fu - a) + np.sin(ang) * (fv - b)
	return 1.5 * ((g(0, 0) * (1 - su) + g(1, 0) * su) * (1 - sv) + (g(0, 1) * (1 - su) + g(1, 1) * su) * sv)


def fbm(x, z, scale, seed, octaves=4, gain=0.5):
	y, a, t = 0.0, 1.0, 0.0
	for o in range(octaves):
		y = y + a * noise(x, z, scale / 2 ** o, seed + o * 17)
		t += a
		a *= gain
	return y / t


def ridged(x, z, scale, seed, octaves=5):
	y, a, w, t = 0.0, 1.0, 1.0, 0.0
	for o in range(octaves):
		n = (1 - np.abs(noise(x, z, scale / 2.03 ** o, seed + o * 31))) ** 2
		y = y + a * n * w
		w = np.clip(n * 1.6, 0, 1)
		t += a
		a *= 0.5
	return y / t


def grid(x0, z0, cell, nx, nz):
	return np.meshgrid(x0 + np.arange(nx) * cell, z0 + np.arange(nz) * cell)


# --- 1. the surface stretched over the lines

@njit(parallel=True, cache=True)
def relax(h, fixed, n, stiff):
	nz, nx = h.shape
	for it in range(n):
		for c in range(2):
			for j in prange(1, nz - 1):
				for i in range(1 + (j + c) % 2, nx - 1, 2):
					if not fixed[j, i]:
						m = 0.25 * (h[j, i - 1] + h[j, i + 1] + h[j - 1, i] + h[j + 1, i])
						h[j, i] += 1.5 * (m - h[j, i]) if stiff == 0 else (m - h[j, i])
		h[0, :] = h[1, :]; h[-1, :] = h[-2, :]; h[:, 0] = h[:, 1]; h[:, -1] = h[:, -2]


def draw(h, fixed, line, x0, z0, cell):
	for a, b in zip(line, line[1:]):
		n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) / cell * 2) + 1
		for t in np.linspace(0, 1, n + 1):
			i = int(round((a[0] + (b[0] - a[0]) * t - x0) / cell))
			j = int(round((a[1] + (b[1] - a[1]) * t - z0) / cell))
			if 0 <= i < h.shape[1] and 0 <= j < h.shape[0]:
				h[j, i] = a[2] + (b[2] - a[2]) * t
				fixed[j, i] = True


def round_line(line, steps=8):
	"""Catmull-Rom through the points."""
	p = np.array(line, float)
	q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
	out = []
	for k in range(1, len(q) - 2):
		for t in np.arange(steps) / steps:
			out.append(0.5 * (2 * q[k] + (q[k + 1] - q[k - 1]) * t + (2 * q[k - 1] - 5 * q[k] + 4 * q[k + 1] - q[k + 2]) * t ** 2
				+ (3 * q[k] - q[k - 1] - 3 * q[k + 1] + q[k + 2]) * t ** 3))
	out.append(p[-1])
	return np.array(out)


FAR0, FARN, FARC = (-6144, -6144), 384, 32.0


def stretch():
	lines = [round_line(l) for l in P.RIDGES + P.VALLEYS]
	h = None
	for cell in (128.0, 64.0, 32.0):
		n = int(FARN * FARC / cell)
		f = np.zeros((n, n), bool)
		h = np.zeros((n, n)) if h is None else nd.zoom(h, 2, order=1)
		if cell == 128.0:
			h[:] = -200
		for l in lines:
			draw(h, f, l, *FAR0, cell)
		relax(h, f, 1500, 0)
	# straight Laplace is all tents: round the ridges a little and hollow the valleys
	return h, lines


# --- 2. water

@njit(cache=True)
def erode(h, n, seed, radius, strength, keep):
	"""Droplets running down and carrying ground with them."""
	np.random.seed(seed)
	nz, nx = h.shape
	for d in range(n):
		x = np.random.random() * (nx - 3) + 1
		z = np.random.random() * (nz - 3) + 1
		dx = dz = 0.0
		speed, water, load = 1.0, 1.0, 0.0
		for life in range(90):
			i, j = int(x), int(z)
			u, v = x - i, z - j
			a, b, c, e = h[j, i], h[j, i + 1], h[j + 1, i], h[j + 1, i + 1]
			gx = (b - a) * (1 - v) + (e - c) * v
			gz = (c - a) * (1 - u) + (e - b) * u
			y = a * (1 - u) * (1 - v) + b * u * (1 - v) + c * (1 - u) * v + e * u * v
			dx = dx * 0.25 - gx * 0.75
			dz = dz * 0.25 - gz * 0.75
			l = np.sqrt(dx * dx + dz * dz)
			if l < 1e-7:
				break
			dx /= l; dz /= l
			nx_, nz_ = x + dx, z + dz
			if nx_ < 1 or nz_ < 1 or nx_ >= nx - 2 or nz_ >= nz - 2:
				break
			i2, j2 = int(nx_), int(nz_)
			u2, v2 = nx_ - i2, nz_ - j2
			y2 = h[j2, i2] * (1 - u2) * (1 - v2) + h[j2, i2 + 1] * u2 * (1 - v2) + h[j2 + 1, i2] * (1 - u2) * v2 + h[j2 + 1, i2 + 1] * u2 * v2
			dy = y2 - y
			cap = min(max(-dy, 0.01) * speed * water * 1.2, 5.0)
			if load > cap or dy > 0:
				drop = min(dy, load) if dy > 0 else (load - cap) * 0.3
				load -= drop
				h[j, i] += drop * (1 - u) * (1 - v); h[j, i + 1] += drop * u * (1 - v)
				h[j + 1, i] += drop * (1 - u) * v; h[j + 1, i + 1] += drop * u * v
			else:
				take = min((cap - load) * strength, -dy * 0.35, 0.6) * keep[j, i]
				t = 0.0
				for q in range(-radius, radius + 1):
					for p in range(-radius, radius + 1):
						t += max(0.0, radius + 0.5 - np.sqrt(p * p + q * q))
				for q in range(-radius, radius + 1):
					for p in range(-radius, radius + 1):
						w = max(0.0, radius + 0.5 - np.sqrt(p * p + q * q)) / t
						jj, ii = j + q, i + p
						if w > 0 and 0 <= ii < nx and 0 <= jj < nz:
							h[jj, ii] -= take * w
				load += take
			speed = min(np.sqrt(max(speed * speed - dy * 0.3, 0.0)), 4.0)
			water *= 0.985
			x, z = nx_, nz_


@njit(parallel=True, cache=True)
def slide(h, move, cell, tan_max, n, rate):
	"""Loose material (`move` of it on top) slides where the surface is steeper than it can stand."""
	nz, nx = h.shape
	for it in range(n):
		flow = np.zeros_like(h)
		for j in prange(1, nz - 1):
			for i in range(1, nx - 1):
				if move[j, i] <= 0:
					continue
				best = 0.0
				tot = 0.0
				for q in range(-1, 2):
					for p in range(-1, 2):
						if p or q:
							s = (h[j, i] - h[j + q, i + p]) / (cell * np.sqrt(p * p + q * q)) - tan_max
							if s > 0:
								tot += s
								best = max(best, s)
				flow[j, i] = min(best * cell * rate, move[j, i]) if tot > 0 else 0.0
		add = np.zeros_like(h)
		for j in prange(1, nz - 1):
			for i in range(1, nx - 1):
				g = -flow[j, i]
				for q in range(-1, 2):
					for p in range(-1, 2):
						jj, ii = j + q, i + p
						if (p or q) and 0 < jj < nz - 1 and 0 < ii < nx - 1 and flow[jj, ii] > 0:
							# the share of the neighbour's slide that comes here
							tot = 0.0
							mine = 0.0
							for b in range(-1, 2):
								for a in range(-1, 2):
									if a or b:
										s = (h[jj, ii] - h[jj + b, ii + a]) / (cell * np.sqrt(a * a + b * b)) - tan_max
										if s > 0:
											tot += s
											if a == -p and b == -q:
												mine = s
							if tot > 0:
								g += flow[jj, ii] * mine / tot
				add[j, i] = g
		h += add
		move += add


# --- the light

@njit(parallel=True, cache=True)
def sun_seen(h, cell, dx, dz, up, soft):
	"""0 .. 1: how much of the sun each point sees (soft edges)."""
	nz, nx = h.shape
	out = np.ones((nz, nx), np.float32)
	top = h.max()
	for j in prange(nz):
		for i in range(nx):
			y0 = h[j, i] + 0.35
			best = 1.0
			d = 1.5
			while True:
				x, z = i + dx * d, j + dz * d
				y = y0 + up * d * cell
				if x < 0 or z < 0 or x >= nx - 1 or z >= nz - 1 or y > top:
					break
				a, b = int(x), int(z)
				u, v = x - a, z - b
				g = (h[b, a] * (1 - u) + h[b, a + 1] * u) * (1 - v) + (h[b + 1, a] * (1 - u) + h[b + 1, a + 1] * u) * v
				best = min(best, 0.5 + (y - g) / (soft * (d * cell + 4.0)))
				if best <= 0:
					best = 0.0
					break
				d += max(1.0, d * 0.012)
			out[j, i] = min(best, 1.0)
	return out


@njit(parallel=True, cache=True)
def sky_seen(h, cell):
	"""0 .. 1: how open the sky is over each point, from the horizon in 12 directions."""
	nz, nx = h.shape
	out = np.ones((nz, nx), np.float32)
	for j in prange(nz):
		for i in range(nx):
			s = 0.0
			for k in range(12):
				a = k * np.pi / 6 + 0.2
				dx, dz = np.cos(a), np.sin(a)
				t = 0.0
				d = 1.5
				while d < 60:
					x, z = int(i + dx * d + 0.5), int(j + dz * d + 0.5)
					if x < 0 or z < 0 or x >= nx or z >= nz:
						break
					t = max(t, (h[z, x] - h[j, i]) / (d * cell))
					d *= 1.35
				s += 1 - t / np.sqrt(1 + t * t)
			out[j, i] = s / 12
	return out


def sample(h, x, z, x0, z0, cell, order=1):
	return nd.map_coordinates(h, [(np.asarray(z) - z0) / cell, (np.asarray(x) - x0) / cell], order=order, mode="nearest")


# --- jumps

def kick(t):
	H = 0.7
	return np.where(t < H, t * t, H * (2 * t - H)) / (H * (2 - H))


def landing(t):
	K, F = 0.15, 0.35
	TOP = 1 - K / 2 - F / 2
	r = np.where(t < K, t * t / (2 * K) / TOP, np.where(t > 1 - F, 1 - (1 - t) ** 2 / (2 * F) / TOP, (t - K / 2) / TOP))
	return np.where(t >= 1, 1.0, r)


def table(d, j):
	at, high, up, flat, down = j
	d = d - at
	y = np.where(d <= 0, 0.0, np.where(d <= up, kick(np.clip(d / up, 0, 1)), np.where(d <= up + flat, 1 - 0.12 * np.sin(np.pi * (d - up) / flat),
		1 - landing(np.clip((d - up - flat) / down, 0, 1)))))
	return y * high


def along(line, X, Z, reach):
	"""Distance along and across (right +) a polyline, for the cells within reach."""
	p = np.array(line, float)
	seg = np.hypot(*np.diff(p[:, :2], axis=0).T)
	start = np.concatenate([[0], np.cumsum(seg)])
	best = np.full(X.shape, np.inf)
	s = np.zeros(X.shape)
	side = np.zeros(X.shape)
	for k in range(len(seg)):
		a, b = p[k, :2], p[k + 1, :2]
		lo, hi = np.minimum(a, b) - reach, np.maximum(a, b) + reach
		i0, i1 = [int(np.clip((v - P.X0) / P.CELL, 0, P.NX)) for v in (lo[0], hi[0] + P.CELL)]
		j0, j1 = [int(np.clip((v - P.Z0) / P.CELL, 0, P.NZ)) for v in (lo[1], hi[1] + P.CELL)]
		if i0 >= i1 or j0 >= j1:
			continue
		w = np.s_[j0:j1, i0:i1]
		d = (b - a) / seg[k]
		px, pz = X[w] - a[0], Z[w] - a[1]
		t = np.clip(px * d[0] + pz * d[1], 0, seg[k])
		dx, dz = px - t * d[0], pz - t * d[1]
		r = np.hypot(dx, dz)
		near = r < best[w]
		best[w] = np.where(near, r, best[w])
		s[w] = np.where(near, start[k] + t, s[w])
		side[w] = np.where(near, np.sign(-(px * d[1] - pz * d[0])), side[w])
	return best, s, start[-1], side


def corners(pts):
	"""Straight from corner to corner, each one (x, z, radius) cut by an arc of that radius."""
	p = np.array([q[:2] for q in pts], float)
	out = [p[0]]
	for a, b, c, q in zip(p, p[1:], p[2:], pts[1:]):
		u, v = (a - b) / np.hypot(*(a - b)), (c - b) / np.hypot(*(c - b))
		half = np.arccos(np.clip(u @ v, -1, 1)) / 2
		r = q[2]
		t = min(r / np.tan(half), 0.48 * min(np.hypot(*(a - b)), np.hypot(*(c - b))))
		r = t * np.tan(half)
		mid = b + (u + v) / np.hypot(*(u + v)) * r / np.sin(half)
		g, h = b + u * t - mid, b + v * t - mid
		turn = np.arctan2(g[0] * h[1] - g[1] * h[0], g @ h)
		for k in np.linspace(0, 1, 16) * turn:
			out.append(mid + np.array([g[0] * np.cos(k) - g[1] * np.sin(k), g[0] * np.sin(k) + g[1] * np.cos(k)]))
	out.append(p[-1])
	# and no leg between two corners is quite straight either: it wanders a few metres from side to side
	way = [out[0]]
	for a, b in zip(out, out[1:]):
		long = np.hypot(*(b - a))
		if long > 60:
			waves = max(round(long / 85), 1)
			t = np.arange(1, 24) / 24
			aside = 0.085 * long / waves * np.sin(np.pi * waves * t) * np.sin(np.pi * t) ** 0.5 * (-1) ** len(way)
			way += list(a + (b - a) * t[:, None] + aside[:, None] * np.array([-(b - a)[1], (b - a)[0]]) / long)
		way.append(b)
	return np.array(way)


def keep_going(y, s, shape, least, most, reach=30):
	"""The same drop spread by `shape`: never flatter than `least`, for nobody likes to stop halfway, nor steeper than
	`most`, and as high as before on the whole."""
	soft = lambda a, k: nd.gaussian_filter1d(a, k, mode="nearest")
	mean = -np.gradient(soft(y, reach), s)
	grade = np.clip(least + np.maximum(mean - least, 0) * shape / np.maximum(soft(shape, reach), 0.02), least, most)
	mine = -np.cumsum(soft(grade, 2) * np.gradient(s))
	return mine + soft(y - mine, reach * 2)


def swing(pts):
	"""The hand-drawn line every 4 m, its corners just round enough to ride. It is the drawing that makes the run:
	nothing here straightens it or moves it off the flank of the hill."""
	l = corners(pts) if any(len(p) > 2 for p in pts) else round_line(pts, 24)
	d = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(l, axis=0).T))])
	l = np.stack([np.interp(np.arange(0, d[-1], 4.0), d, l[:, i]) for i in (0, 1)], 1)
	return nd.gaussian_filter1d(l, 1.6, axis=0, mode="nearest")


def evenly(l, step=4.0):
	d = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(l, axis=0).T))])
	return np.stack([np.interp(np.arange(0, d[-1], step), d, l[:, i]) for i in (0, 1)], 1)


# how much of the drawn swing across the hill is kept; then the esses: m from one to the next on the same side, m to either
# side, how many in a row, and the straight after them, for a kicker or for speed
FAST = {"blue": (0.42, 128.0, 6.5, 3.0, 90.0), "red": (0.36, 108.0, 6.0, 4.0, 84.0), "black": (0.30, 92.0, 5.6, 6.0, 72.0)}


# how much wider a bend is than the rest of the run
WIDER = {"blue": 0.28, "red": 0.14, "black": 0.06}


def courses():
	"""Every run's line, and what stands in it. The drawing says where a run goes; here it is pulled nearly straight down
	the hill and given quick bends one after another, each round something that stands in the way (Guillaume,
	2026-12-28: fast, "quasiment vertical", "avec des virages rapides", no time to rest). Where one ran into another it
	still does."""
	drawn, made, stand = {}, {}, {}
	for name, color, half, pts, kind in P.PISTES:
		l = swing(pts)
		drawn[name] = l
		stand[name] = []
		if kind == "path":
			made[name] = l
			continue
		keep, long, wide, many, rest = FAST[color]
		if kind in ("slalom", "giant"):
			keep = 0.95
		n = len(l)
		axis = nd.gaussian_filter1d(np.pad(l, ((90, 90), (0, 0)), mode="reflect", reflect_type="odd"), 34, axis=0)[90:-90]
		q = axis + (l - axis) * keep
		for end in (0, -1):                          # still where it was drawn to start and end, or on the run it meets there
			to = l[end]
			for other, was in drawn.items():
				d = np.hypot(*(was - l[end]).T)
				if other != name and d.min() < 30:
					to = made[other][np.hypot(*(made[other] - q[end]).T).argmin()]
			t = np.arange(n) * 4.0
			t = t if end == 0 else t[::-1]
			q = q + (to - q[end]) * smooth(260, 0, t)[:, None]
		q = nd.gaussian_filter1d(evenly(q), 3, axis=0, mode="nearest")
		if kind not in ("slalom", "giant"):          # there the gates do it
			s = np.arange(len(q)) * 4.0
			way = np.unwrap(np.arctan2(np.gradient(q[:, 0]), -np.gradient(q[:, 1])))
			calm = nd.maximum_filter1d(np.abs(np.gradient(nd.gaussian_filter1d(way, 4), s)), 9) < (0.016 if color == "red" else 0.010)
			at = (s - 100.0) % (many * long + rest)
			on = calm & (s > 100) & (s < s[-1] - 110) & (at < many * long)
			on = nd.binary_opening(on, iterations=int(long / 8))         # no half ones
			env = np.clip(nd.gaussian_filter1d(on.astype(float), 4), 0, 1)
			wave = np.sin(2 * np.pi * at / long)
			side_ = np.stack([np.cos(way), np.sin(way)], 1)
			new = q + side_ * (env * wave * wide)[:, None]
			for i in range(2, len(q) - 2):
				if env[i] > 0.8 and abs(wave[i]) >= max(abs(wave[i - 2:i + 3])) and abs(wave[i]) > 0.9:
					# on a black run all the way to its edge: no way round on the inside
					for more in {"blue": (0.0,), "red": (0.0, 3.0), "black": (0.0, 2.8, 5.6)}[color]:
						stand[name].append(new[i] - side_[i] * np.sign(wave[i]) * (half * 0.5 + 3.0 + more))
			q = nd.gaussian_filter1d(evenly(new), 2.0, axis=0, mode="nearest")
		made[name] = q
	return made, stand


def main():
	fast = "--fast" in sys.argv
	big, lines = stretch()
	bx, bz = grid(*FAR0, FARC, FARN, FARN)
	print("stretched")

	# --- roughen and carve at 4 m
	n4x, n4z = P.NX // 2 + 64, P.NZ // 2 + 64           # with a margin, so the edges behave
	x4, z4 = P.X0 - 128, P.Z0 - 128
	X, Z = grid(x4, z4, 4.0, n4x, n4z)
	h = sample(big, X, Z, *FAR0, FARC, 3)
	f = np.zeros(h.shape, bool)
	h = nd.gaussian_filter(h, 7)
	line = np.zeros(h.shape)
	for l in lines[:len(P.RIDGES)]:
		g = np.zeros(h.shape); draw(g, f, l, x4, z4, 4.0)
	near_ridge = np.exp(-(nd.distance_transform_edt(~f) * 4.0 / 120.0) ** 2)
	calm = np.ones(h.shape)                      # 0 where the hill is to stay as smooth as it was drawn
	built = np.ones(h.shape)
	def flat_at(x, z, r0, r1):
		return smooth(r0, r1, np.hypot(X - x, Z - z))
	for _, a, b in P.LIFTS:
		built *= flat_at(*a, 25, 90) * flat_at(*b, 25, 80)
	built *= flat_at(P.VILLAGE[0], P.VILLAGE[1], P.VILLAGE[2], P.VILLAGE[2] + 160)
	calm *= built
	alt = smooth(-250, 420, h)
	wx = X + 60 * fbm(X, Z, 420, 3)
	wz = Z + 60 * fbm(X, Z, 420, 9)
	rough = (ridged(wx, wz, 520, 21) - 0.45) * (16 + 100 * alt) + fbm(wx, wz, 260, 5) * (6 + 12 * alt)
	rough += near_ridge * alt * (ridged(wx, wz, 190, 77, 4) - 0.4) * 62
	h = h + rough * (0.10 + 0.90 * calm)
	h0 = h.copy()
	kept = TMP + "/carved.npy"                   # --keep: the last carving again, when only later steps changed
	if "--keep" in sys.argv and os.path.exists(kept):
		h = np.load(kept)
	else:
		erode(h, 40000 if fast else 700000, 3, 3, 0.34, np.clip(calm + 0.1, 0, 1))
		slide(h, np.full(h.shape, 30.0) * calm, 4.0, 1.15, 40, 0.25)
		h = h0 + np.clip(h - h0, -28, 14)
		np.save(kept, h)
	print("carved", (h - h0).min(), (h - h0).max())

	# --- 2 m: cliffs, small rock
	X, Z = grid(P.X0, P.Z0, P.CELL, P.NX, P.NZ)
	up = lambda a, o=1: sample(a, X, Z, x4, z4, 4.0, o)
	calm, alt, near_ridge = up(calm), up(alt), up(near_ridge)
	h = up(h, 3)
	gz, gx = np.gradient(nd.gaussian_filter(h, 6), P.CELL)
	steep = np.hypot(gx, gz)
	# bands of harder rock, tilted a little, that stand out as walls with ledges between
	bed = h + 0.10 * X - 0.05 * Z + 14 * fbm(X, Z, 300, 41, 3)
	where = smooth(0.40, 0.72, steep + 0.22 * fbm(X, Z, 170, 43, 3)) * smooth(-0.25, 0.10, fbm(X, Z, 420, 45, 3) + 0.35 * near_ridge) * calm
	for period, sharp, seed in ((46.0, 0.80, 0), (17.0, 0.55, 7)):
		t = (bed + seed) / period
		k = t - np.floor(t)
		riser = np.where(k < 0.68, k * 0.42 / 0.68, 0.42 + (k - 0.68) * 0.58 / 0.32)
		h += (riser - k) * period * sharp * where
	rock_noise = (ridged(X, Z, 46, 51, 4) - 0.4) * 5.5 + fbm(X, Z, 11, 53, 2) * 0.8
	h += rock_noise * smooth(0.55, 0.95, steep) * calm
	h += fbm(X, Z, 80, 57, 2) * 2.6 * calm
	print("cliffs")

	# --- snow: it falls, blows over the crests from the west and slides off what is too steep
	gz, gx = np.gradient(h, P.CELL)
	wind = np.array([0.92, -0.38])                       # the way it blows
	upwind = nd.shift(nd.gaussian_filter(h, 4), (wind[1] * 16, wind[0] * 16), order=1, mode="nearest")
	lee = np.clip((upwind - h) / 32 + 0.45, -0.6, 1.0)
	curve = nd.gaussian_filter(h, 7) - h                 # hollows fill, noses are bare
	depth = 1.5 + 1.1 * alt + np.clip(curve, -2.0, 4.0) * 0.55 + lee * 1.5 * (0.4 + alt)
	depth *= 1 - 0.85 * near_ridge * alt * smooth(0.1, -0.3, lee)
	depth = np.clip(depth, 0.05, 8.0)
	top = h + depth
	slide(top, depth, P.CELL, 0.92, 60 if fast else 260, 0.22)
	depth = np.maximum(depth, 0.0)
	top = h + depth
	# the wind's hand: drifts smoothed, then long low waves across it, higher in the lee
	soft = nd.gaussian_filter(top, 1.6)
	deep = smooth(0.35, 1.4, depth)
	top = top * (1 - deep) + soft * deep
	drift = noise(X * wind[0] + Z * wind[1] + 9 * noise(X, Z, 40, 61), (Z * wind[0] - X * wind[1]) / 3.2, 15, 63)
	top += deep * calm * (0.50 * drift * (0.3 + 0.7 * alt) + 0.7 * noise(X, Z, 27, 67))
	# knolls: round backs with a steeper side down the hill, the size you ride over or off
	knoll = smooth(0.12, 0.75, noise(X + 8 * noise(X, Z, 30, 73), Z, 46, 69)) * smooth(-0.1, 0.3, fbm(X, Z, 330, 75, 2))
	top += 3.4 * knoll * deep * calm * smooth(0.95, 0.6, steep)
	# mounds: boulders and bushes under the snow
	mound = np.zeros(h.shape)
	pillow = smooth(0.10, 0.34, fbm(X, Z, 260, 71, 2)) * smooth(0.62, 0.42, steep) * calm
	n = 9000
	mx = rng.uniform(P.X0, -P.X0, n); mz = rng.uniform(P.Z0, P.Z0 + P.NZ * P.CELL, n)
	r_ = rng.uniform(3.0, 10.0, n); hi = r_ * rng.uniform(0.16, 0.42, n)
	ok = rng.random(n) < sample(pillow, mx, mz, P.X0, P.Z0, P.CELL)
	for x, z, r, a in zip(mx[ok], mz[ok], r_[ok], hi[ok]):
		i, j, q = int((x - P.X0) / P.CELL), int((z - P.Z0) / P.CELL), int(r * 1.8 / P.CELL) + 2
		w = np.s_[max(j - q, 0):j + q + 1, max(i - q, 0):i + q + 1]
		d = np.hypot(X[w] - x, Z[w] - z) / r
		mound[w] = np.maximum(mound[w], a * np.where(d < 1.6, (1 - smooth(0.25, 1.6, d)), 0))
	top += mound
	print("snow")

	# --- the lake
	lx, lz, ra, rb, level = P.LAKE
	d = np.hypot((X - lx) / ra, (Z - lz) / rb) + 0.10 * fbm(X, Z, 60, 81, 2)
	k = smooth(1.45, 0.95, d)
	top = top * (1 - k) + (level + np.maximum(d - 1.0, 0) * 9) * k
	lake = smooth(1.02, 0.96, d)

	# --- what people built
	groomed = np.zeros(h.shape)
	info = {"pistes": [], "lifts": [], "stations": [], "lips": [], "huts": []}
	def ground(x, z):
		return float(sample(top, [x], [z], P.X0, P.Z0, P.CELL)[0])
	pads = []
	for name, a, b in P.LIFTS:
		pads += [a, b]
	# flat ground first: the runs start and end on it
	def pad(top, x, z, r):
		d = np.hypot(X - x, Z - z)
		y = float(np.mean(top[d < r]))
		k = smooth(r * 3.2, r, d)
		return top * (1 - k) + (y + (Z - z) * 0.03) * k
	vx, vz, vr = P.VILLAGE
	d = np.hypot((X - vx) / 1.7, Z - vz)
	k = smooth(vr * 1.9, vr * 0.8, d)
	base = np.median(top[d < vr])
	top = top * (1 - k) + (base + (Z - vz) * 0.045 + 0.5 * fbm(X, Z, 90, 91, 2)) * k
	def level(line, soft):
		"""The heights along a flat or a link: as drawn, or as the hill is."""
		q = np.array([(a, b) for a, b, c in line], float)
		y = np.array([sample(soft, [a], [b], P.X0, P.Z0, P.CELL)[0] if c is None else c for a, b, c in line], float)
		return q, y
	def lay(top, q, y, half, skirt):
		dist, at, total, side = along(q, X, Z, half + skirt + 4)
		s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(q, axis=0).T))])
		k = smooth(half + skirt, half, dist)
		return top * (1 - k) + np.interp(at, s, y) * k, dist
	flat = np.full(h.shape, np.inf)                      # m from the nearest flat's edge, less than 0 on it
	flat_y = np.zeros(h.shape)
	info["flats"] = []
	for line_f, half in P.FLATS:
		q, y = level(line_f, nd.gaussian_filter(top, 8))
		if any(c is None for _, _, c in line_f):
			y[:] = y.mean() + np.linspace(0.3, -0.3, len(y))
		top, dist = lay(top, q, y, half, half * 2.1)
		near = dist - half < flat
		flat = np.where(near, dist - half, flat)
		flat_y = np.where(near, top, flat_y)
		groomed = np.maximum(groomed, smooth(half + 1.5, half - 1, dist))
		info["flats"].append({"line": q.tolist(), "half": half})
	for name, (x, z), turn in P.HUTS:
		top = pad(top, x, z, 15)
		info["huts"].append({"name": name, "at": [x, z], "turn": turn})
	drawn, stand = courses()
	for name, color, half, pts, kind in P.PISTES:
		l = drawn[name]
		s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(l, axis=0).T))])
		wide = nd.gaussian_filter(top, 5)
		y = sample(wide, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
		# never uphill, cutting as much as it fills, and no sudden walls
		y = 0.5 * (np.minimum.accumulate(y) + np.maximum.accumulate(y[::-1])[::-1])
		y = nd.gaussian_filter1d(y, 3.2, mode="nearest") - np.arange(len(y)) * 0.004
		if kind == "path":                           # dug out along the crest, down all the way
			fall_ = y[0] - sample(top, l[-1:, 0], l[-1:, 1], P.X0, P.Z0, P.CELL)[0]                      # a drop to get going, then even
			first_ = min(9.0, fall_ * 0.4)
			y = y[0] - first_ * smooth(0, 70, s) - (fall_ - first_) * s / s[-1]
		# long, soft waves, nothing a board would rattle over
		roll = {"blue": 0.9, "red": 0.6, "black": 0.6}[color] * {"slalom": 0.3, "giant": 0.5, "path": 0.2}.get(kind, 1.0)
		y += roll * noise(s, s * 0 + half, 72, 131) * smooth(0, 60, s) * smooth(s[-1], s[-1] - 80, s)
		way = np.unwrap(np.arctan2(np.gradient(l[:, 0]), -np.gradient(l[:, 1])))
		turn = nd.gaussian_filter1d(np.gradient(way, s), 2.0)          # 1/m, right +
		bend = nd.maximum_filter1d(np.abs(turn), 9)
		edges = []                                   # where a pitch drops away
		if kind in ("walls", "pitches"):             # steep where it points down the hill, easy where it crosses it
			hz, hx = np.gradient(nd.gaussian_filter(top, 20), P.CELL)
			fz, fx = [sample(a, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL) for a in (hz, hx)]
			down = -(fx * np.sin(way) - fz * np.cos(way)) / np.maximum(np.hypot(fx, fz), 0.05)
			down = nd.gaussian_filter1d(np.clip(down, 0, 1), 3)
			drops = 0.40 + 0.60 * smooth(-0.35, 0.35, np.cos(2 * np.pi * s / (118.0 if kind == "walls" else 104.0)))      # wall, ledge, wall
			y = keep_going(y, s, 0.03 + 0.97 * smooth(0.40, 0.90, down) * drops, *((0.24, 1.02, 45) if kind == "walls" else (0.20, 0.78)))
			steep_ = nd.gaussian_filter1d(-np.gradient(y, s), 2)
			t = 130.0
			while t < s[-1] - 150:                   # a jump only where the way on is straight for a while
				i = int(np.searchsorted(s, t))
				if steep_[i:i + 12].mean() > (0.5 if kind == "walls" else 0.20) and np.abs(turn[i - 3:i + 12]).max() < (0.012 if kind == "walls" else 0.017):
					edges.append(t)
					t += 190
				t += 4
		if color == "blue" and kind != "path":
			y = keep_going(y, s, np.maximum(-np.gradient(y, s) - 0.12, 0.01), 0.16, 0.62)
		# never on a hump: no higher than the middle of what lies to its left and right, so it runs along a flank or in a hollow
		# (Guillaume, 2026-12-28: "jamais sur une crête")
		on_ = sample(flat, l[-1:, 0], l[-1:, 1], P.X0, P.Z0, P.CELL)[0] < 0
		low_ = float(sample(flat_y, l[-1:, 0], l[-1:, 1], P.X0, P.Z0, P.CELL)[0]) if on_ else y[-1]
		out_ = np.stack([np.cos(way), np.sin(way)], 1)
		beside = [np.mean([sample(wide, *(l + out_ * sd * (half + d)).T, P.X0, P.Z0, P.CELL) for d in (10, 22, 34)], 0) for sd in (-1, 1)]
		y = np.minimum(y, nd.gaussian_filter1d(0.5 * (beside[0] + beside[1]), 5, mode="nearest") - 1.0)
		y = np.maximum(np.minimum.accumulate(y), low_ + min(0.09, 0.6 * (y[0] - low_) / s[-1]) * (s[-1] - s))      # but there is still a way down to its end
		y = nd.gaussian_filter1d(y, 4, mode="nearest")
		# out of the flat it starts on, not steeper than its colour for the first of it and never up; and down onto
		# the one it ends on
		most = {"blue": 0.54, "red": 0.7, "black": 0.86}[color] + {"blue": 0.14, "red": 0.15, "black": 0.2}[color] * smooth(90, 200, np.minimum(s, s[-1] - s))
		n = len(y)
		on_flat = sample(np.where(np.isfinite(flat), flat, 999.0), l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL) < 0
		off = np.flatnonzero(~on_flat)
		first, last = off[0], off[-1] + 1
		there = sample(flat_y, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
		y[:first] = there[:first]
		y[last:] = there[last:]
		for i in range(max(first, 1), last):
			y[i] = np.clip(y[i], y[i - 1] - most[i] * (s[i] - s[i - 1]), y[i - 1] - 0.02 * (s[i] - s[i - 1]))
		if last < n:
			for i in range(last - 1, max(last - 110, first), -1):
				y[i] = np.clip(y[i], y[i + 1] + 0.05 * (s[i + 1] - s[i]), y[i + 1] + most[i] * (s[i + 1] - s[i]))
		y[first:] = nd.gaussian_filter1d(y, 1.6, mode="nearest")[first:]
		# where it meets a run already there it takes that one's height, and nothing is built
		met = sample(groomed, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL) > 0.5
		if met.any():
			there = sample(top, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
			gap = np.array([np.abs(s[met] - v).min() for v in s])
			y += nd.gaussian_filter1d(np.interp(s, s[met], (there - y)[met]), 2) * smooth(90, 10, gap)
			if met[:n // 3].any():                   # and down from there, however low that one lies
				for i in range(int(np.flatnonzero(met[:n // 3]).max()) + 1, last):
					y[i] = min(y[i], y[i - 1] - 0.10 * (s[i] - s[i - 1]))
		busy = nd.maximum_filter1d(met.astype(float), 25) > 0
		kicks = []                                   # m along, m aside, height, up, flat, down, half width
		mark = 120.0 if kind in ("kickers", "jumps") else 1e9
		while mark < s[-1] - 130:
			near = np.abs(s - mark) < 34
			t = s[near][np.argmin(bend[near])]
			i = int(np.searchsorted(s, t))
			if busy[i] or np.abs(turn[i:i + (15 if kind == "jumps" else 9)]).max() > 0.016:      # not into a bend
				mark = max(mark, t) + 24
				continue
			if kind == "jumps":                       # to clear, or to roll over
				kicks.append([t, 0.0, 1.5 + 0.7 * rng.random(), 13, 6 + 3 * rng.random(), 42, half * 0.72])
			else:
				kicks.append([t, 3.0 * (-1) ** len(kicks), 1.35 * (0.95 + 0.2 * rng.random()), 9, 2.5, 32, 4.4])
			mark = t + 140
		for t in edges:                              # off the ledge and out over the wall
			if not busy[min(int(np.searchsorted(s, t)), n - 1)]:
				kicks.append([t - 10, 0.0, 1.25 if kind == "pitches" else 0.6, 10, 3, 34, half * 0.55])
		for t, aside, *_, wide_ in kicks:
			i = int(np.searchsorted(s, t))
			q = l[i] + np.array([np.cos(way[i]), np.sin(way[i])]) * aside
			info["lips"].append([round(float(v), 2) for v in (q[0], q[1], np.sin(way[i]), -np.cos(way[i]), wide_)])
		dist, at, total, side = along(l, X, Z, 135)
		prof = np.interp(at, s, y)
		bow = np.interp(at, s, turn)
		tight = smooth(0.004, 0.03, np.abs(bow))
		# wider in the bends, and narrow now and then between them, more so on the harder ones
		w = half * (1 + WIDER[color] * tight + {"blue": 0.14, "red": 0.24, "black": 0.30}[color] * (1 - tight) * noise(at, at * 0, 90, 101))
		skirt = {"walls": 26, "pitches": 24}.get(kind, 22)
		k = smooth(w + skirt, w + 1.5, dist)
		k *= smooth(0.75, 0.05, nd.gaussian_filter(groomed, 2.5))     # not into the other run
		lane = np.minimum(dist, 99.0) * side
		# across the flank it keeps some of the hill's own lean, and a bend is built up on its outside
		tilt = np.clip(wide - prof, -9, 9) * ({"blue": 0.30, "red": 0.16, "black": 0.10}[color] + 0.5 * smooth(w * 0.6, w * 1.4, dist))
		bank = {"blue": 0.30, "red": 0.26, "black": 0.20}[color] * smooth(0, 60, at) * smooth(total, total - 60, at)
		tilt = tilt * (1 - 0.6 * tight) - np.sign(bow) * tight * bank * np.clip(lane, -w - 5, w + 5)
		# where the hill falls away faster than a run may, it would stand on a dam of its own: there the hill itself is
		# brought up to it on its higher side, so that it lies along a flank all the same
		beside = [np.mean([sample(wide, *(l + out_ * sd * (half + d)).T, P.X0, P.Z0, P.CELL) for d in (12, 20, 30)], 0) - y for sd in (-1, 1)]
		dam = nd.gaussian_filter1d(smooth(0.5, -2.5, np.maximum(beside[0], beside[1])), 7) * smooth(0, 50, s) * smooth(s[-1], s[-1] - 50, s)
		upper = nd.gaussian_filter1d(np.where(beside[1] > beside[0], 1.0, -1.0), 14)
		near_ = smooth(130, 50, dist) * np.interp(at, s, dam) * smooth(-0.2, 0.6, side * np.interp(at, s, upper)) * smooth(0.3, 0.0, nd.gaussian_filter(groomed, 6)) * (1 - lake)
		top = top + np.maximum(prof + 3.0 + 0.16 * np.clip(dist - w, 0, 200) - top, 0) * near_
		top = top * (1 - k) + (prof + tilt) * k
		# the snow pushed aside lies along both edges, higher outside a bend
		wall = {"blue": 1.3, "red": 1.7, "black": 2.2}[color] * (1 + 0.5 * tight * (np.sign(lane) != np.sign(bow))) * (1 + 0.35 * noise(at, at * 0 + 7, 40, 161))
		top += wall * smooth(w + 0.5, w + 8, dist) * smooth(w + 26, w + 9, dist) * smooth(0.3, 0.0, nd.gaussian_filter(groomed, 1.5)) \
			* smooth(20, 70, at) * smooth(total - 20, total - 70, at) * smooth(2, 14, flat)
		for t, aside, high, up_, table_, down_, wide_ in kicks:
			top += table(at, [t - up_, high, up_, table_, down_]) * smooth(wide_ + 2.4, wide_, np.abs(lane - aside)) * k
		groomed = np.maximum(groomed, smooth(w + 1.5, w - 1.0, dist))
		info["pistes"].append({"name": name, "color": color, "half": half, "kind": kind, "line": [[round(float(a), 1), round(float(b), 1)] for a, b in l[::3]]})
		if kind in ("slalom", "giant"):              # gates from side to side of the way straight down
			step, wide_ = (27.0, 3.2) if kind == "slalom" else (46.0, 5.5)
			gates, side_ = [], 1
			t = 110.0
			while t < s[-1] - 90:
				i = int(np.searchsorted(s, t))
				a = way[i]
				q = l[i] + np.array([np.cos(a), np.sin(a)]) * wide_ * side_ * (1 - 0.7 * smooth(0.004, 0.018, abs(turn[i])))       # the bend is work enough
				gates.append([round(float(v), 2) for v in (q[0], q[1], np.sin(a), -np.cos(a))])
				side_ = -side_
				t += step
			info["pistes"][-1]["gates"] = gates
	# jumps: each on its own straight, groomed ramp
	for line_, js, half in ((P.PARK, P.JUMPS, 9.0), (P.BIG_AIR, [P.BIG_JUMP], 10.0)):
		s = np.arange(0, np.hypot(line_[1][0] - line_[0][0], line_[1][1] - line_[0][1]) + 60, 4.0)
		way = np.array(line_[1], float) - line_[0]
		way /= np.hypot(*way)
		l = np.array(line_[0]) + s[:, None] * way
		y = sample(nd.gaussian_filter(top, 8), l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
		y = nd.gaussian_filter1d(y, 9, mode="nearest")
		fit = np.polyfit(s, y, 2)
		y = 0.35 * y + 0.65 * np.polyval(fit, s)
		# it leaves the hill and comes back to it at the hill's own height, or there is a drop to fall down
		hill = sample(nd.gaussian_filter(top, 2), l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
		y += (hill[1] - y[1]) * smooth(110, 0, s) + (hill[-4] - y[-4]) * smooth(s[-1] - 90, s[-1] - 10, s)
		dist, at, total, side = along(l, X, Z, 50)
		k = smooth(half + 24, half + 1, dist)
		prof = np.interp(at, s, y)
		k *= smooth(0, 12, at) * smooth(total, total - 24, at)
		top = top * (1 - k) + prof * k
		groomed = np.maximum(groomed, smooth(half + 1.5, half - 1.0, dist) * (k > 0.9))
		shape = sum(table(at, j) for j in js)
		for j in js:
			q = np.array(line_[0]) + (j[0] + j[2]) * way
			info["lips"].append([round(float(v), 2) for v in (q[0], q[1], way[0], way[1], half * 0.62)])
		top += shape * smooth(half * 0.62 + 2.6, half * 0.62, dist) * k
	# the ways between places, and the flats once more where runs have been dug beside them
	for line_f, half in P.LINKS:
		q, y = level(line_f, nd.gaussian_filter(top, 3))
		r = round_line(q, 12)
		s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(q, axis=0).T))])
		d = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(r, axis=0).T))])
		top, dist = lay(top, r, nd.gaussian_filter1d(np.interp(d / d[-1] * s[-1], s, y), 3, mode="nearest"), half, 26)
		groomed = np.maximum(groomed, smooth(half + 1.5, half - 1, dist))
		info["flats"].append({"line": q.tolist(), "half": half})
	k = smooth(3.0, -4.0, flat)
	top = top * (1 - k) + flat_y * k
	# a drag lift's track: smooth, and a little sunk by all who have been up it
	for name, a, b in P.DRAGS:
		dist, at, total, side = along([a, b], X, Z, 30)
		k = smooth(6.0, 2.5, dist)
		top = top * (1 - k) + (nd.gaussian_filter(top, 5) - 0.12) * k
		groomed = np.maximum(groomed, smooth(3.6, 2.2, dist))
	# beside the runs: drifts with boulders breaking out of them, now on one side and now on the other
	print("built")
	built = groomed
	room = nd.distance_transform_edt(groomed < 0.2) * P.CELL
	room = np.minimum(room, np.minimum(flat, 99) * 0.6)
	for x, z in pads:
		room = np.minimum(room, np.maximum(np.hypot(X - x, Z - z) - 46, 0))
	for name, (x, z), turn in P.HUTS:
		room = np.minimum(room, np.maximum(np.hypot(X - x, Z - z) - 26, 0))
	for name, a, b in P.LIFTS + P.DRAGS:
		room = np.minimum(room, np.maximum(along([a, b], X, Z, 30)[0] - 5, 0))
	room = np.minimum(room, np.maximum((np.hypot((X - vx) / 1.7, Z - vz) - vr) * 0.5, 0))
	room = np.where(lake > 0, 0, room)
	drifts, stones, guards, rows = np.zeros(h.shape), [], [], []
	for p in info["pistes"]:
		l = np.array(p["line"])
		s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(l, axis=0).T))])
		for side_ in (-1, 1):
			t = rng.uniform(60, 110)
			while t < s[-1] - 60:
				i = min(int(np.searchsorted(s, t)), len(l) - 2)
				a = l[i + 1] - l[i]
				a /= np.hypot(*a)
				q = l[i] + np.array([-a[1], a[0]]) * side_ * (p["half"] + rng.uniform(9, 17))
				free = float(sample(room, [q[0]], [q[1]], P.X0, P.Z0, P.CELL)[0])
				t += rng.uniform(34, 95)
				if free < 5.0:
					continue
				wide_, high_ = min(rng.uniform(6, 13), free * 1.4), rng.uniform(1.0, 2.6)
				u = (X - q[0]) * a[0] + (Z - q[1]) * a[1]          # long down the hill, its steep side below
				v = (X - q[0]) * a[1] - (Z - q[1]) * a[0]
				d = np.hypot(np.where(u > 0, u / 0.75, u / 1.7), v) / wide_
				drifts = np.maximum(drifts, high_ * smooth(1.0, 0.1, d))
				for k in range(rng.integers(0, 4)):
					at = q + a * rng.uniform(-1, 5) + np.array([-a[1], a[0]]) * rng.uniform(-3.5, 3.5)
					if float(sample(room, [at[0]], [at[1]], P.X0, P.Z0, P.CELL)[0]) > 4.0:
						stones.append((at[0], at[1], rng.uniform(1.8, 5.2) if k else rng.uniform(3.2, 6.2)))
		# at the inside of every bend something stands close to the edge: trees in the woods, boulders above them. It hides
		# what comes after, and whoever cuts the bend meets it
		way = np.unwrap(np.arctan2(np.gradient(l[:, 0]), -np.gradient(l[:, 1])))
		turn = np.gradient(way, s)
		for i in np.flatnonzero((np.abs(turn) > 0.011) & (np.abs(turn) >= nd.maximum_filter1d(np.abs(turn), 5) - 1e-9)):
			for k in range(int(rng.integers(5, 9))):
				j = int(np.clip(i + rng.integers(-2, 3), 0, len(l) - 1))
				in_ = np.array([np.cos(way[j]), np.sin(way[j])]) * np.sign(turn[i])
				at = l[j] + in_ * (p["half"] * 1.3 + rng.uniform(1.0, 13.0)) + rng.uniform(-3, 3, 2)
				if float(sample(room, [at[0]], [at[1]], P.X0, P.Z0, P.CELL)[0]) > 2.0:
					guards.append((at[0], at[1], rng.random()))
			# and on the harder runs a row of them outside it: who misses the bend is down (Guillaume, 2026-12-28: "si tu
			# rates ton virage, tu te plantes")
			if p["color"] == "blue":
				continue
			for t in np.arange(-6.0, 34.0, 3.0 if p["color"] == "black" else 3.8):
				j = int(np.clip(i + round(t / 12), 0, len(l) - 2))
				a = (l[j + 1] - l[j]) / np.hypot(*(l[j + 1] - l[j]))
				on = l[j] + a * (t - 12 * round(t / 12))
				out_ = -np.array([np.cos(way[j]), np.sin(way[j])]) * np.sign(turn[i])
				for row in (0, 1):
					at = on + out_ * (p["half"] * (1 + WIDER[p["color"]]) + 2.0 + 2.8 * row + rng.uniform(-0.3, 0.6)) + a * 1.5 * row
					if float(sample(room, [at[0]], [at[1]], P.X0, P.Z0, P.CELL)[0]) > 0.6:
						rows.append((at[0], at[1], row))
	# and in the run itself, one in the middle of every quick bend: a tree in the woods, a boulder above them. Straight on
	# is into it
	islands = []
	for name, l in stand.items():
		for x, z in l:
			others = min(np.hypot(*(drawn[o] - (x, z)).T).min() for o in drawn if o != name)
			lift = min(float(along([a, b], np.array([[x]]), np.array([[z]]), 30)[0][0, 0]) for _, a, b in P.LIFTS + P.DRAGS)
			if others > 26 and lift > 7 and float(sample(np.minimum(flat, 99), [x], [z], P.X0, P.Z0, P.CELL)[0]) > 24:
				islands.append((x, z))
	islands, rows = np.array(islands), np.array(rows)
	print("standing in the runs", len(islands), "outside their bends", len(rows))
	top += drifts * smooth(1.5, 6.0, room)
	info["areas"], crack, area = [], np.zeros(h.shape), {}
	for name, kind, l, reach in P.AREAS:
		info["areas"].append({"name": name, "kind": kind, "line": l, "reach": reach})
		far_ = along(l, X, Z, reach + 60)[0]
		area[kind] = smooth(reach + 20, reach - 40, far_)
	# the glacier: crevasses across the slope, open here and closed there, and towers of ice
	u = (X * 0.35 - Z * 0.94) + 26 * noise(X, Z, 90, 141)
	open_ = smooth(0.05, 0.4, noise(X, Z, 60, 143)) * area["ice"] * smooth(5, 12, room)
	crack = smooth(0.80, 0.97, np.cos(u * 2 * np.pi / 31.0)) * open_
	top -= 4.2 * crack
	# the couloir: a rib of rock on either side of the run, broken by gaps
	for p in info["pistes"]:
		if p["name"] == "Combe Noire":
			dist, at, total, side = along(np.array(p["line"]), X, Z, 90)
			for sd in (-1, 1):
				high = 8 + 13 * smooth(-0.35, 0.35, noise(at, at * 0 + sd * 50, 70, 151)) + 3.0 * noise(X, Z, 13, 153)
				high *= smooth(-0.62, -0.38, noise(at, at * 0 + sd * 90, 95, 155)) * area["gorge"]
				edge_ = p["half"] + 7 + 5 * noise(at, at * 0 + sd * 20, 40, 157)
				top += high * smooth(edge_, edge_ + 9, dist) * smooth(edge_ + 62, edge_ + 14, dist) * (side == sd) * smooth(4, 10, room)
	for kind, n, least, most_ in (("ice", 1500, 2.6, 7.0), ("needles", 1100, 2.4, 5.5)):
		ax, az = rng.uniform(P.X0, -P.X0, 40000), rng.uniform(P.Z0, P.Z0 + P.NZ * P.CELL, 40000)
		ok = (sample(area[kind], ax, az, P.X0, P.Z0, P.CELL) > 0.6) & (sample(room, ax, az, P.X0, P.Z0, P.CELL) > 7)
		for x, z in list(zip(ax[ok], az[ok]))[:n // 14]:
			for k in range(rng.integers(1, 4)):       # in twos and threes
				x_, z_ = x + rng.uniform(-6, 6), z + rng.uniform(-6, 6)
				if float(sample(room, [x_], [z_], P.X0, P.Z0, P.CELL)[0]) > 5:
					stones.append((x_, z_, rng.uniform(least, most_)))
	stones = np.array(stones)

	# --- what the ground is
	gz, gx = np.gradient(top, P.CELL)
	steep = np.hypot(gx, gz)
	bare = np.clip(smooth(0.55, 0.12, depth), 0, 1) * smooth(0.55, 0.85, steep)
	bare = np.maximum(bare, smooth(1.15, 1.5, steep + 0.18 * noise(X, Z, 6, 111)))
	bare *= smooth(0.5, 0.0, built) * (1 - lake)
	bare *= 1 - smooth(0.0, 0.15, nd.gaussian_filter(crack, 2.5))        # a crevasse is ice, not rock
	# the day's first metres, from the top of the summit lift to the first run, are on snow
	bare *= smooth(34, 58, np.hypot(X + 150, Z - 1432)) * smooth(2, 16, flat)
	powder = smooth(0.2, 1.6, depth) * smooth(0.95, 0.6, steep) * (0.55 + 0.45 * smooth(-0.1, 0.5, lee))
	icy = near_ridge * alt * smooth(0.15, -0.25, lee)
	icy = np.maximum(icy, np.maximum(area["ice"] * 0.55 * smooth(3, 14, room), crack) * smooth(-0.35, 0.2, noise(X, Z, 34, 145) + crack))
	powder = np.clip(powder * (1 - 0.8 * icy), 0, 1) * (1 - groomed) * (1 - lake)

	# --- trees: larch and spruce in woods, thinner with height, none where people pass
	line_ = 150 + 55 * fbm(X, Z, 420, 121, 2)              # the tree line
	wood = smooth(line_, line_ - 230, top)
	patch = fbm(X, Z, 170, 123, 3)
	wood = np.clip(wood * smooth(-0.10, 0.12, patch), 0, 1)
	stand = smooth(-0.15, 0.2, noise(X, Z, 75, 147))          # the two woods with a character stand closer to the runs
	wood = np.maximum(wood, np.maximum(area["frost"] * 0.72, area["larch"] * 0.55) * stand)
	wood *= smooth(0.92, 0.62, steep)
	clear = nd.distance_transform_edt(groomed < 0.3) * P.CELL
	gully = smooth(1.0, -1.5, nd.gaussian_filter(top, 14) - nd.gaussian_filter(top, 3))   # creeks stay open
	wood *= 0.25 + 0.75 * gully
	# the woods come right up to the runs, thickest there: in the bends it is them you must not run into
	wood = np.maximum(wood, smooth(line_ + 30, line_ - 60, top) * smooth(62, 26, clear) * smooth(0.95, 0.68, steep) * 0.92 * (0.5 + 0.5 * stand))
	wood *= smooth(3.5, 8, clear)
	for name, a, b in P.LIFTS + P.DRAGS:
		dist, at, total, side = along([a, b], X, Z, 30)
		wood *= smooth(8, 14, dist)
	wood *= smooth(6, 26, flat)
	for x, z in pads:
		wood *= smooth(34, 60, np.hypot(X - x, Z - z))
	huts_clear = np.ones(h.shape)
	for name, (x, z), turn in P.HUTS:
		huts_clear *= smooth(16, 26, np.hypot(X - x, Z - z))
		wood *= smooth(20, 34, np.hypot(X - x, Z - z))
	wood *= smooth(1.0, 1.5, np.hypot((X - vx) / 1.7, Z - vz) / vr)
	trees = []
	cell = 5.2
	gxs, gzs = np.meshgrid(np.arange(P.X0 + 8, -P.X0 - 8, cell), np.arange(P.Z0 + 8, P.Z0 + P.NZ * P.CELL - 8, cell))
	tx = gxs.ravel() + rng.uniform(-2.2, 2.2, gxs.size)
	tz = gzs.ravel() + rng.uniform(-2.2, 2.2, gxs.size)
	keep = rng.random(tx.size) < sample(wood, tx, tz, P.X0, P.Z0, P.CELL) ** 1.3 * 0.72
	tx, tz = tx[keep], tz[keep]
	guards = np.array(guards)
	low_ = sample(line_ - top, guards[:, 0], guards[:, 1], P.X0, P.Z0, P.CELL) > -40
	tx, tz = np.concatenate([tx, guards[low_, 0]]), np.concatenate([tz, guards[low_, 1]])
	few = np.flatnonzero(~low_ & (guards[:, 2] < 0.45))
	stones = np.concatenate([stones, np.stack([guards[few, 0], guards[few, 1], 1.6 + 7.0 * guards[few, 2]], 1)])
	in_wood = sample(line_ - top, islands[:, 0], islands[:, 1], P.X0, P.Z0, P.CELL) > 0
	low_ = (sample(line_ - top, rows[:, 0], rows[:, 1], P.X0, P.Z0, P.CELL) > 0) & (rows[:, 2] == 1)          # a tree behind, a rock before
	tx, tz = np.concatenate([tx, islands[in_wood, 0], rows[low_, 0]]), np.concatenate([tz, islands[in_wood, 1], rows[low_, 1]])
	stones = np.concatenate([stones, np.column_stack([islands[~in_wood], rng.uniform(1.3, 2.0, (~in_wood).sum())]),
		np.column_stack([rows[~low_, :2], rng.uniform(1.2, 2.3, (~low_).sum())])])
	ty = sample(top, tx, tz, P.X0, P.Z0, P.CELL)
	high = smooth(-500, 170, ty)
	tall = (13.5 - 7.0 * high) * rng.uniform(0.62, 1.25, tx.size)
	print("trees", tx.size)
	# --- loose rocks, under walls and on the noses
	rocky = smooth(0.02, 0.25, nd.gaussian_filter(bare, 7)) * huts_clear * smooth(6, 24, flat) * (1 - bare) * smooth(1.1, 0.8, steep) * smooth(0.3, 0.0, built)
	rx = rng.uniform(P.X0 + 8, -P.X0 - 8, 60000); rz = rng.uniform(P.Z0 + 8, P.Z0 + P.NZ * P.CELL - 8, 60000)
	keep = rng.random(rx.size) < sample(rocky, rx, rz, P.X0, P.Z0, P.CELL) * 0.36 + 0.004 * (sample(powder * smooth(6, 24, flat), rx, rz, P.X0, P.Z0, P.CELL) > 0.5)
	rx, rz = rx[keep], rz[keep]
	rs = 0.8 + 4.4 * rng.random(rx.size) ** 2.4
	rx, rz, rs = np.concatenate([rx, stones[:, 0]]), np.concatenate([rz, stones[:, 1]]), np.concatenate([rs, stones[:, 2]])
	apart = np.hypot(tx[:, None] - stones[None, :, 0], tz[:, None] - stones[None, :, 1]).min(1) > 5.0     # no tree through a rock
	tx, tz, tall = tx[apart], tz[apart], tall[apart]
	print("rocks", rx.size, "of them beside the runs", len(stones))

	# --- light
	sun = sun_seen(top.astype(np.float64), P.CELL, SUN[0] / np.hypot(SUN[0], SUN[2]), SUN[2] / np.hypot(SUN[0], SUN[2]), SUN[1] / np.hypot(SUN[0], SUN[2]), 0.05)
	sky = sky_seen(top.astype(np.float64), P.CELL)
	i, j = np.round((tx - P.X0) / P.CELL).astype(int), np.round((tz - P.Z0) / P.CELL).astype(int)
	under = np.zeros(h.shape); np.add.at(under, (j, i), 1.0)
	sky *= 1 - 0.45 * np.clip(nd.gaussian_filter(under, 1.6) * 9, 0, 1)          # the woods are dark at their feet
	print("light")

	# --- the far country: 32 m, with this mountain's real shape inside
	rough = (ridged(bx + 200 * fbm(bx, bz, 1500, 3), bz, 1700, 21) - 0.45) * 330 + (ridged(bx, bz, 520, 23, 3) - 0.45) * 60
	d_in = np.maximum(np.abs(bx) - 1536, np.maximum(P.Z0 - bz, bz - (P.Z0 + P.NZ * P.CELL)))
	away = smooth(40, 900, d_in)
	valley = smooth(-560, -300, big)
	mine = sample(nd.gaussian_filter(top, 5), bx, bz, P.X0, P.Z0, P.CELL)
	far = nd.gaussian_filter(big, 0.8) + rough * away * (0.08 + 0.92 * valley)
	edge = smooth(320, 0, np.maximum(d_in, 0))
	far = far * (1 - edge) + (mine + (far - far)) * edge
	fy = far.astype(np.float64).copy()
	erode(fy, 60000, 5, 2, 0.3, away)
	fsun = sun_seen(fy, FARC, SUN[0] / np.hypot(SUN[0], SUN[2]), SUN[2] / np.hypot(SUN[0], SUN[2]), SUN[1] / np.hypot(SUN[0], SUN[2]), 0.08)

	save(top, gx, gz, sun, sky, bare, powder, groomed, icy, lake, wood, tx, tz, tall, rx, rz, rs, fy, fsun, info, ground)


def webp(name, a):
	Image.fromarray(a).save(os.path.join(OUT, name), "WEBP", lossless=True, quality=100, method=1 if "--fast" in sys.argv else 6, exact=True)


def save(top, gx, gz, sun, sky, bare, powder, groomed, icy, lake, wood, tx, tz, tall, rx, rz, rs, fy, fsun, info, ground):
	low = float(np.floor(top.min())) - 2
	q = np.round((top - low) * 256).astype(np.uint32)      # 4 mm steps in 24 bits
	webp("height.bin", np.stack([q & 255, (q >> 8) & 255, q >> 16], 2).astype(np.uint8))
	b = lambda a: np.clip(np.round(a * 255), 0, 255).astype(np.uint8)
	enc = lambda g: b(g / (1 + np.abs(g)) * 0.5 + 0.5)
	webp("light.bin", np.stack([enc(gx), enc(gz), b(sun), b(sky)], 2))
	webp("ground.bin", np.stack([b(bare), b(powder), b(groomed), b(np.maximum(icy * 0.8, lake))], 2))
	# lowest and highest of every 32 m block, to know what the camera can see
	n = int(32 / P.CELL)
	pad = np.pad(top, ((0, 1), (0, 1)), mode="edge")
	lo = np.stack([np.stack([[f(pad[j:j + n + 1, i:i + n + 1]) for f in (np.min, np.max)] for i in range(0, P.NX, n)]) for j in range(0, P.NZ, n)])
	lo.astype("<f4").tofile(os.path.join(OUT, "bounds.bin"))
	things = np.concatenate([
		np.stack([tx, tz, tall], 1), np.stack([rx, rz, rs], 1)]).astype("<f4")
	things.tofile(os.path.join(OUT, "things.bin"))
	gz, gx = np.gradient(fy, FARC)
	x, z = grid(*FAR0, FARC, FARN, FARN)
	fwood = smooth(230, -40, fy + 120 * fbm(x, z, 900, 151, 3)) * smooth(-0.25, 0.2, fbm(x, z, 520, 153, 4)) * smooth(0.85, 0.6, np.hypot(gx, gz)) * smooth(0.10, 0.2, np.hypot(gx, gz))
	q = np.round((fy + 1000) * 16).astype(int)
	np.stack([q & 255, q >> 8, b(fwood), b(fsun)], 2).astype(np.uint8).tofile(os.path.join(OUT, "far.bin"))
	info.update({"x0": P.X0, "z0": P.Z0, "cell": P.CELL, "nx": P.NX, "nz": P.NZ, "low": low, "trees": int(tx.size), "rocks": int(rx.size),
		"far": {"x0": FAR0[0], "z0": FAR0[1], "n": FARN, "cell": FARC},
		"lifts": [{"name": n, "bottom": [a[0], a[1]], "top": [b_[0], b_[1]]} for n, a, b_ in P.LIFTS]
			+ [{"name": n, "bottom": list(a), "top": list(b_), "drag": True} for n, a, b_ in P.DRAGS],
		"village": list(P.VILLAGE), "park": {"line": P.PARK, "jumps": P.JUMPS}, "big_air": {"line": P.BIG_AIR, "jump": P.BIG_JUMP},
		"lake": list(P.LAKE), "summit": list(P.SUMMIT), "sun": [float(v) for v in SUN]})
	json.dump(info, open(os.path.join(OUT, "mountain.json"), "w"), ensure_ascii=False, separators=(",", ":"))
	np.savez(TMP + "/out.npz", top=top, sun=sun, sky=sky, bare=bare, powder=powder, groomed=groomed, wood=wood, tx=tx, tz=tz)
	for f in sorted(os.listdir(OUT)):
		print(f, os.path.getsize(os.path.join(OUT, f)))


main()
import paint
paint.paint()
