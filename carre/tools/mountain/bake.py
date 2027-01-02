"""Makes the mountain: python3 tools/mountain/bake.py (needs numpy, scipy, numba, pillow; a few minutes).

Reads plan.py, writes assets/mountain/*. Steps: stretch a surface over the hand-drawn lines, roughen it, let water cut it, break
cliffs out of it; let snow fall, blow and slide; groom the runs and build the jumps; plant trees and rocks;
and work out the light: the sun's shadows, the trees' too, the sky, and what one slope throws back onto another.
"""
import json, os, sys
import numpy as np
from numba import njit, prange
from scipy import ndimage as nd
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import plan as P
import village as V

ROOT = os.path.join(HERE, "..", "..")
OUT = os.environ.get("BAKE_OUT", os.path.join(ROOT, "assets", "mountain"))
TMP = os.environ.get("BAKE_TMP", "/tmp/mountain")
os.makedirs(OUT, exist_ok=True)
os.makedirs(TMP, exist_ok=True)
SUN = np.array([-0.70, 0.53, -0.50])          # towards the sun, as Scenery.SUN: low, in the south-west, so that every side of the peak but the north has some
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


@njit(cache=True)
def brooks(h, keep, cell, n, k_, most):
	"""What brooks have done to it in the long run: every place gives its water to the lowest one beside it, and where much
	comes together it digs. Leaves branching gullies with spurs between them, as on any real mountain."""
	nz, nx = h.shape
	np.random.seed(8)
	was = h.copy()
	flat_ = np.zeros(nz * nx)
	for it in range(n):
		flat_[:] = h.ravel()
		order = np.argsort(flat_)[::-1]
		water = np.ones((nz, nx))
		cut = np.zeros((nz, nx))
		for o in order:
			j, i = o // nx, o % nx
			if j < 1 or i < 1 or j >= nz - 1 or i >= nx - 1:
				continue
			best, luck, bj, bi = 0.0, 0.0, j, i
			for q in range(-1, 2):
				for p in range(-1, 2):
					if p or q:
						s = (h[j, i] - h[j + q, i + p]) / (cell * np.sqrt(p * p + q * q))
						if s > 0:                        # (as chance has it: always the steepest would only know eight ways)
							by = s * s * np.random.random()
							if by > luck:
								luck, best, bj, bi = by, s, j + q, i + p
			if best > 0:
				water[bj, bi] += water[j, i]
				cut[j, i] = min(k_ * water[j, i] ** 0.5 * best, best * cell * 0.3)
			else:                                    # a hole fills up
				cut[j, i] = -0.4
		for j in range(1, nz - 1):
			for i in range(1, nx - 1):
				soft = 0.25 * (h[j, i - 1] + h[j, i + 1] + h[j - 1, i] + h[j + 1, i]) - h[j, i]
				cut[j, i] = (cut[j, i] - 0.16 * soft) * keep[j, i]
		for j in range(1, nz - 1):
			for i in range(1, nx - 1):
				h[j, i] = min(max(h[j, i] - cut[j, i], was[j, i] - most), was[j, i] + 6.0)
	return h - was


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
def tree_shade(ground, crown, dx, dz, up, reach):
	"""0 .. 1: what is left of the sun behind trees and houses, `crown` m high over the ground (1 m cells)."""
	nz, nx = ground.shape
	out = np.ones((nz, nx), np.float32)
	for j in prange(nz):
		for i in range(nx):
			y0 = ground[j, i] + 0.1
			best = 1.0
			for d in range(1, reach):
				a, b = int(i + dx * d + 0.5), int(j + dz * d + 0.5)
				if a < 0 or b < 0 or a >= nx or b >= nz:
					break
				if crown[b, a] > 0.0:
					best = min(best, 0.5 + (y0 + up * d - ground[b, a] - crown[b, a]) / (0.9 + 0.05 * d))
					if best <= 0.0:
						best = 0.0
						break
			out[j, i] = min(best, 1.0)
	return out


@njit(parallel=True, cache=True)
def bounced(h, gx, gz, cell, sun_out, sky_out, first):
	"""The light a point gets from all round it: out of the open sky (when `first`), and off the snow and rock it sees, that send
	out `sun_out` and `sky_out`. Both weighted as a surface receives them; a flat open field gets 1 of the sky.
	For 16 directions the horizon is followed outwards, and each piece that rises above it adds its share."""
	nz, nx = h.shape
	WAYS = 16
	from_sun = np.zeros((nz, nx), np.float32)
	from_sky = np.zeros((nz, nx), np.float32)
	def part(a, b, t):                           # of the integral of (a cos + b sin) cos over the height in the sky
		return a * (0.5 * t + 0.25 * np.sin(2 * t)) + b * 0.5 * np.sin(t) ** 2
	for j in prange(nz):
		for i in range(nx):
			l = 1.0 / np.sqrt(1.0 + gx[j, i] ** 2 + gz[j, i] ** 2)
			s = k_ = 0.0
			for w in range(WAYS):
				t = (w + 0.5) * 2 * np.pi / WAYS
				dx, dz = np.cos(t), np.sin(t)
				a = -(gx[j, i] * dx + gz[j, i] * dz) * l
				top = np.arctan2(-a, l)                # where its own slope ends
				have = part(a, l, top)
				d = 1.0
				while d < 420.0:
					p, q = int(i + dx * d + 0.5), int(j + dz * d + 0.5)
					if p < 0 or q < 0 or p >= nx or q >= nz:
						break
					e = np.arctan2(h[q, p] - h[j, i], d * cell)
					if e > top + 0.002:
						more = part(a, l, e)
						s += (more - have) * sun_out[q, p]
						k_ += (more - have) * sky_out[q, p]
						top, have = e, more
					d = max(d + 1.0, d * 1.22)
				if first:
					k_ += part(a, l, 0.5 * np.pi) - have
			from_sun[j, i] = s * 2.0 / WAYS
			from_sky[j, i] = k_ * 2.0 / WAYS
	return from_sun, from_sky


def all_light(h, cell, sun, albedo):
	"""(sunlight thrown back by the snow all round, light of the sky): three bounces of both."""
	gz, gx = np.gradient(h, cell)
	n = 1 / np.sqrt(1 + gx ** 2 + gz ** 2)
	hit = sun * np.clip((-gx * SUN[0] + SUN[1] - gz * SUN[2]) * n, 0, 1)
	none = np.zeros(h.shape, np.float32)
	_, sky = bounced(h, gx, gz, cell, none, none, True)
	total, out, sky_out = none.copy(), (hit * albedo).astype(np.float32), (sky * albedo).astype(np.float32)
	for turn in range(3):
		a, b = bounced(h, gx, gz, cell, out, sky_out, False)
		total += a
		sky = sky + b
		out, sky_out = (a * albedo).astype(np.float32), (b * albedo).astype(np.float32)
	return total, sky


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


def over(top, groomed, info, drawn, X, Z):
	"""Two runs on two levels: the lower one dug out under the upper, and what spans the cutting (info.decks): strips along the
	upper run, each point x, z, y and the way across; `cols` are m aside and how much higher or lower it is there."""
	info["decks"] = []
	halves = {p["name"]: p["half"] for p in info["pistes"]}
	def prof(l):
		s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(l, axis=0).T))])
		return s, sample(nd.gaussian_filter(top, 1.5), l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
	for kind, up_, low_, near in P.OVER:
		lu, ll = drawn[up_], drawn[low_]
		d = np.hypot(lu[:, None, 0] - ll[None, :, 0], lu[:, None, 1] - ll[None, :, 1])
		d = np.where(d.min(1, keepdims=True) < 7, d + 0.02 * np.hypot(lu[:, 0] - near[0], lu[:, 1] - near[1])[:, None], 1e9)
		iu, il = np.unravel_index(d.argmin(), d.shape)
		su, yu = prof(lu)
		sl, yl = prof(ll)
		hu, hl = halves[up_], halves[low_]
		cu, cl = su[iu], sl[il]
		tu = lu[min(iu + 3, len(lu) - 1)] - lu[max(iu - 3, 0)]
		tl = ll[min(il + 3, len(ll) - 1)] - ll[max(il - 3, 0)]
		sin_ = abs(tu[0] * tl[1] - tu[1] * tl[0]) / np.hypot(*tu) / np.hypot(*tl)
		wide = hu + 3.0 if kind == "bridge" else 20.0        # of the deck, to each side
		span = (hl + 7.5) / max(sin_, 0.6) + wide * np.sqrt(max(1 - sin_ ** 2, 0)) / max(sin_, 0.6)
		far = span + 34.0
		# the upper one goes straight over at an even grade
		a, b = max(cu - far, 25.0), min(cu + far, su[-1] - 25.0)
		ya, yb = [float(np.interp(v, su, yu)) for v in (a, b)]
		even = np.where((su > a) & (su < b), ya + (yb - ya) * (su - a) / (b - a), yu)
		even = nd.gaussian_filter1d(even, 4) + 2.6 * smooth(far + 24, span * 0.6, np.abs(su - cu))
		dist, at, total, side = along(lu, X, Z, 70)
		k = smooth(hu + 14, hu + 2.5, dist) * smooth(far + 30, far, np.abs(at - cu))
		was = top
		top = top * (1 - k) + np.interp(at, su, even) * k
		yc = float(np.interp(cu, su, even))
		# the lower one: as it was, only deeper, room enough under the upper edge of the deck and a little easier below it
		flat_ = wide + 4.0
		j_ = (sl > cl - 45) & (sl < cl + 45)
		ga = -float(np.polyfit(sl[j_], yl[j_], 1)[0])
		up_edge = float(np.interp(cl - flat_, sl, yl)) - yc + 6.6
		depth = up_edge - 0.4 * ga * (np.clip(sl, cl - flat_, cl + flat_) - cl + flat_)
		# it leaves its old height and comes back to it wherever that makes the least of a wall before, and of a shelf after it
		def dig(up, dn):
			return yl - np.maximum(depth, 6.6) * smooth(cl - flat_ - up, cl - flat_, sl) * smooth(cl + flat_ + dn, cl + flat_, sl)
		before, after = (sl > cl - flat_ - 260) & (sl < cl), (sl > cl) & (sl < cl + flat_ + 260)
		ups = [v for v in range(70, 221, 15) if v < cl - flat_ - 40] or [cl - flat_ - 40]
		dns = [v for v in range(50, 241, 15) if v < sl[-1] - cl - flat_ - 20] or [sl[-1] - cl - flat_ - 20]
		grade_ = lambda y__: -np.gradient(y__, sl)
		up = min(ups, key=lambda v: grade_(dig(v, 90))[before].max() + 0.0002 * v)
		dn = max(dns, key=lambda v: nd.gaussian_filter1d(grade_(dig(90, v)), 4)[after].min() - 0.5 * np.abs(np.gradient(nd.gaussian_filter1d(grade_(dig(90, v)), 4), sl))[after].max() - 0.0002 * v)
		a, b = cl - flat_ - up, cl + flat_ + dn
		under = dig(up, dn)
		# and no lip after it that throws everybody through the air: the snow is cut where it breaks away faster than they fall
		w = np.nonzero((sl > cl - flat_ - 30) & (sl < cl + flat_ + 200))[0]
		x, y_ = sl[w], under[w] + 0.0075 * (sl[w] - cl) ** 2 / 2
		hull = [0]
		for k in range(1, len(w)):
			while len(hull) > 1 and (y_[hull[-1]] - y_[hull[-2]]) * (x[k] - x[hull[-1]]) >= (y_[k] - y_[hull[-1]]) * (x[hull[-1]] - x[hull[-2]]):
				hull.pop()
			hull.append(k)
		lower = np.interp(x, x[hull], y_[hull]) - 0.0075 * (x - cl) ** 2 / 2
		print("  lip after it cut by", round(float((under[w] - lower).max()), 1))
		dig_ends = x[(under[w] - lower) > 0.05]
		if len(dig_ends):
			b = max(b, dig_ends.max() + 14)
		under[w] = lower
		steps = -np.gradient(under, sl)
		print("over", kind, up_, low_, lu[iu].round(), "crossing at", round(float(np.degrees(np.arcsin(sin_)))), "deg, span", round(float(span)), "steepest", round(float(steps[(sl > a) & (sl < b)].max()), 2),
			"least", round(float(steps[(sl > a) & (sl < b)].min()), 2), "was", round(ga, 2), "cut", round(float((yl - under).max()), 1), "fill", round(float((under - yl).max()), 1), 'away', up, dn)
		dist, at, total, side = along(ll, X, Z, 60)
		w = hl + 2.0
		near_ = smooth(wide + 26, wide + 6, np.abs(at - cl))
		skirt = 24 - 20.0 * near_                            # walls by the bridge, slopes farther off
		k = smooth(w + skirt, w, dist) * smooth(a - 1, a + 12, at) * smooth(b + 1, b - 12, at)
		dug = np.interp(at, sl, under)
		top = np.where(dist < 60, top * (1 - k) + dug * k, top)
		g = smooth(hu + 1.5, hu - 1.0, along(lu, X, Z, 40)[0]) * (np.abs(along(lu, X, Z, 40)[1] - cu) < far)
		groomed = np.maximum(groomed, g)
		groomed = np.where((dist > w + 0.5) & (dist < w + 5) & (near_ > 0.5), 0.0, groomed)
		# the strip that spans it
		line = []
		for s_ in np.arange(cu - span - 3.0, cu + span + 3.01, 3.0):
			q = [np.interp(s_, su, lu[:, c]) for c in (0, 1)]
			t = np.array([np.interp(s_ + 4, su, lu[:, c]) - np.interp(s_ - 4, su, lu[:, c]) for c in (0, 1)])
			t /= np.hypot(*t)
			line.append([round(float(v), 3) for v in (*q, np.interp(s_, su, even), -t[1], t[0])])
		cols = [[-wide, 0.0], [wide, 0.0]]
		if kind == "tunnel":                                 # the hill goes on over it: higher on the side it comes from
			up = 1.0 if (np.array(line[len(line) // 2][3:5]) @ -tl) > 0 else -1.0
			lean = 0.55 * max(ga, 0.2)
			cols = [[-wide, round(-up * lean * (wide - hu), 2)], [-hu, 0.0], [hu, 0.0], [wide, round(up * lean * (wide - hu), 2)]]
		info["decks"].append({"kind": kind, "upper": up_, "lower": low_, "line": line, "cols": cols, "half": hl, "over": hu, "deep": round(float(wide / max(sin_, 0.6)), 1),
			"at": [round(float(v), 2) for v in (*ll[il], *(tl / np.hypot(*tl)))]})
	for name, a, b in P.GALLERIES:
		l, h = drawn[name], halves[name]
		s, y = prof(l)
		line = []
		for s_ in np.arange(a, b + 0.1, 3.0):
			q = np.array([np.interp(s_, s, l[:, c]) for c in (0, 1)])
			t = np.array([np.interp(s_ + 6, s, l[:, c]) - np.interp(s_ - 6, s, l[:, c]) for c in (0, 1)])
			t /= np.hypot(*t)
			line.append([round(float(v), 3) for v in (*q, np.interp(s_, s, y), -t[1], t[0])])
		sides = []
		for sd in (-1, 1):
			e = np.array([[q[0] + sd * q[3] * (h + 8), q[1] + sd * q[4] * (h + 8), q[2]] for q in line])
			sides.append(float((sample(top, e[:, 0], e[:, 1], P.X0, P.Z0, P.CELL) - e[:, 2]).mean()))
		wall = -1 if sides[0] > sides[1] else 1             # the side the hill rises on
		cols = [[wall * (h + 8.0), 10.7], [-wall * (h + 2.6), 8.0]]
		cols.sort()
		mid = line[len(line) // 2]
		print("gallery", name, "walls", [round(v, 1) for v in sides])
		info["decks"].append({"kind": "gallery", "upper": "", "lower": name, "line": line, "cols": cols, "half": h, "over": 0, "deep": round((b - a) / 2, 1),
			"at": [mid[0], mid[1], round(mid[4], 3), round(-mid[3], 3)]})
	return top, groomed


ROAD = 3.4                                                  # m, half its width
TURNS = [(1, 0), (2, 1), (1, 1), (1, 2), (0, 1), (-1, 2), (-1, 1), (-2, 1), (-1, 0), (-2, -1), (-1, -1), (-1, -2), (0, -1), (1, -2), (1, -1), (2, -1)]


def _route(y, cost, a, b, step, most):
	"""The cheapest way from cell a to cell b over heights y, in steps of `step` m: a place and a heading at a time."""
	import heapq
	nz, nx = y.shape
	long_ = [float(np.hypot(*t)) for t in TURNS]
	best, came = {}, {}
	heap = [(0.0, (a[0], a[1], h)) for h in range(16)]
	best.update({s[1]: 0.0 for s in heap})
	while heap:
		c, at = heapq.heappop(heap)
		if c > best[at]:
			continue
		i, j, h = at
		if abs(i - b[0]) + abs(j - b[1]) <= 1:
			way = [at]
			while way[-1] in came:
				way.append(came[way[-1]])
			return [(q[0], q[1]) for q in way[::-1]]
		for o in (-2, -1, 0, 1, 2):
			k = (h + o) % 16
			u, v = i + TURNS[k][0], j + TURNS[k][1]
			if not (1 <= u < nx - 1 and 1 <= v < nz - 1) or cost[v, u] > 900:
				continue
			d = long_[k] * step
			g = abs(y[v, u] - y[j, i]) / d
			new = c + d * (1.0 + cost[v, u] + (150.0 * (g - most) if g > most else 0.0)) + 5.0 * o * o
			to = (u, v, k)
			if new < best.get(to, 1e18):
				best[to] = new
				came[to] = at
				heapq.heappush(heap, (new + 1.0 * step * np.hypot(u - b[0], v - b[1]) * 0.0, to))
	return []


def road(top, groomed, info, lake, X, Z):
	"""The roads: benches cut along the hill, and what they do where they meet a run (info.roads)."""
	info["roads"] = []
	off = np.full(top.shape, 99.0)                   # m from the nearest road
	step = 14.0
	xs, zs = np.arange(P.X0 + 8, P.X0 + P.NX * P.CELL - 8, step), np.arange(P.Z0 + 8, P.Z0 + P.NZ * P.CELL - 8, step)
	GX, GZ = np.meshgrid(xs, zs)
	get = lambda a, o=1: sample(a, GX, GZ, P.X0, P.Z0, P.CELL, o)
	soft = nd.gaussian_filter(top, 4)
	y = get(soft)
	gz, gx = np.gradient(soft, P.CELL)
	steep = get(np.hypot(gx, gz))
	on_run = get(groomed)
	near_run = get(nd.gaussian_filter(groomed, 7))
	keep = np.zeros(GX.shape)
	for h in info["huts"]:
		keep = np.maximum(keep, np.hypot(GX - h["at"][0], GZ - h["at"][1]) < 20)
	for x, z, *_ in info["chalets"]:
		keep = np.maximum(keep, np.hypot(GX - x, GZ - z) < 16)
	for d in info["decks"]:
		keep = np.maximum(keep, np.hypot(GX - d["at"][0], GZ - d["at"][1]) < 95)
	for _, a, b in P.LIFTS + P.DRAGS:
		for q in (a, b):
			keep = np.maximum(keep, np.hypot(GX - q[0], GZ - q[1]) < 45)
	for x, z, a_, b_, _ in info["lips"]:             # nor where somebody comes down out of the air
		for t in (-8, 4, 16, 28):
			keep = np.maximum(keep, np.hypot(GX - x - a_ * t, GZ - z - b_ * t) < 12)
	for name, by, *shy in P.ROADS:               # (`shy`: how much more it minds a run than the others do)
		cost = 1.6 * np.maximum(steep - 0.25, 0) + 6.0 * np.maximum(steep - 0.75, 0) + 2.5 * smooth(0.02, 0.4, near_run) + (shy[0] * 14.0 * get(nd.maximum_filter(groomed, 9)) if shy else 14.0 * on_run * (0.4 + steep)) + 1000.0 * (keep > 0) + 1000.0 * (get(lake) > 0.1)
		for old in info["roads"]:                    # not back along another one
			cost += 3.0 * smooth(40, 15, along([q[:2] for q in old["line"]], GX, GZ, 60)[0])
		cells = [(int(round((x - xs[0]) / step)), int(round((z - zs[0]) / step))) for x, z in by]
		for c in cells:
			cost[max(c[1] - 2, 0):c[1] + 3, max(c[0] - 2, 0):c[0] + 3] = np.minimum(cost[max(c[1] - 2, 0):c[1] + 3, max(c[0] - 2, 0):c[0] + 3], 1.0)
		way = []
		for a, b in zip(cells, cells[1:]):
			leg = _route(y, cost, way[-1] if way else a, b, step, P.HIGH_ROADS.get(name, 0.17))
			way += leg[1:] if way else leg
		if len(way) < 4:
			print("no way for", name)
			continue
		l = np.array([(xs[i], zs[j]) for i, j in way], float)
		for _ in range(2):                           # its corners rounded
			l[1:-1] = 0.25 * l[:-2] + 0.5 * l[1:-1] + 0.25 * l[2:]
		l = np.array(P._curve([tuple(q) for q in l], 6))
		s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(l, axis=0).T))])
		t = np.linspace(0, s[-1], int(s[-1] / 3.0) + 1)
		l = np.stack([np.interp(t, s, l[:, c]) for c in (0, 1)], 1)
		s = t
		here = lambda a: sample(a, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
		hill = here(soft)
		run = here(groomed) > 0.5
		# where it meets a run
		kind = np.zeros(len(s))                      # 1: straight across it, 2: under it
		meets = []
		i = 0
		while i < len(s):
			if run[i]:
				j = i
				while j + 1 < len(s) and run[j + 1:j + 5].any():
					j += 1
				m = (i + j) // 2
				if i > 4 and j < len(s) - 5 and s[j] - s[i] < 90:
					easy = float(here(np.hypot(gx, gz))[i:j + 1].mean()) < 0.55
					kind[i:j + 1] = 1 if easy else 2
					meets.append((i, j, 1 if easy else 2))
				i = j + 1
			i += 1
		for a in range(1, len(meets)):               # two close together are one: under both or over both
			(i, j, k), (u, v, w) = meets[a - 1], meets[a]
			if s[u] - s[j] < 45 and k != w:
				meets[a - 1], meets[a] = (i, j, 2), (u, v, 2)
				kind[i:v + 1] = 2
		lo, hi = np.full(len(s), -1e9), np.full(len(s), 1e9)
		for i, j, k in meets:
			if k == 1:                               # near enough the run's own height
				own = nd.gaussian_filter1d(here(top), 1.0)[i:j + 1]
				lo[i:j + 1], hi[i:j + 1] = own - 0.5, own + 0.5
			else:                                    # deep enough under it
				hi[max(i - 2, 0):j + 3] = here(top)[i:j + 1].min() - 6.6
		most = 0.25 if name in P.HIGH_ROADS else 0.20
		y_ = np.clip(hill, lo, hi)
		d_ = np.diff(s) * most
		for _ in range(2):                           # within what a pin allows, then even
			for a in range(1, len(s)):
				lo[a], hi[a] = max(lo[a], lo[a - 1] - d_[a - 1]), min(hi[a], hi[a - 1] + d_[a - 1])
			for a in range(len(s) - 2, -1, -1):
				lo[a], hi[a] = max(lo[a], lo[a + 1] - d_[a]), min(hi[a], hi[a + 1] + d_[a])
		up, dn = y_.copy(), y_.copy()
		for a in range(1, len(s)):
			up[a], dn[a] = min(up[a], up[a - 1] + d_[a - 1]), max(dn[a], dn[a - 1] - d_[a - 1])
		for a in range(len(s) - 2, -1, -1):
			up[a], dn[a] = min(up[a], up[a + 1] + d_[a]), max(dn[a], dn[a + 1] - d_[a])
		y_ = np.clip(nd.gaussian_filter1d(0.5 * (up + dn), 3), np.minimum(lo, hi), np.maximum(lo, hi))
		tunnel = kind == 2
		far = nd.distance_transform_edt(~tunnel) * 3.0 if tunnel.any() else np.full(len(s), 999.0)
		dist, at, total, side = along(l, X, Z, 30)
		put = np.interp(at, s, y_)
		on_ = np.interp(at, s, (~tunnel).astype(float)) > 0.6
		across = np.interp(at, s, (kind == 1).astype(float))
		skirt = np.interp(at, s, np.where(far < 40, 5.0, 11.0))
		k = smooth(ROAD + 1.0 + skirt, ROAD + 1.0, dist) * on_ * (dist < 29) * (1 - 0.45 * np.clip(across, 0, 1))
		k *= smooth(0.7, 0.15, nd.gaussian_filter(groomed, 1.2)) * (1 - np.clip(across * 1.5, 0, 1)) + np.clip(across * 1.5, 0, 1)
		# on a run it is a slight easing of the slope, never a step (1073 to 1074: two of them threw everybody into the air)
		most_ = 0.5 + 40.0 * smooth(0.25, 0.02, nd.gaussian_filter(groomed, 1.5))
		top = top + np.clip(put - top, -most_, most_) * k
		off = np.minimum(off, np.where(on_, dist, 99.0))
		info["roads"].append({"name": name, "line": [[round(float(v), 2) for v in (a, b, c)] + [int(k_)] for (a, b), c, k_ in zip(l, y_, kind)]})
		print("road", name, "worst at", l[np.abs(hill - y_).argmax()].round(), round(s[-1]), "m, up", round(float(np.abs(np.diff(y_)).sum())), "meets", [(int(s[i]), "across" if k == 1 else "under", [int(v) for v in l[(i + j) // 2]]) for i, j, k in meets], "steepest", round(float((np.abs(np.diff(y_)) / np.diff(s)).max()), 2),
			"dug", round(float((hill - y_)[~tunnel].max()), 1), "filled", round(float((y_ - hill).max()), 1))
	return top, off


def settle(top, groomed, info, lake, drawn, meets, X, Z):
	"""Roads, streets, places to stop at, and the houses, each on a level place of its own."""
	top, off_road = road(top, groomed, info, lake, X, Z)
	here = lambda x, z: sample(top, np.asarray(x, float), np.asarray(z, float), P.X0, P.Z0, P.CELL)
	for l in V.streets(info, here):              # the streets of the village: level across
		dist, at, total, side = along(l[:, :2], X, Z, 20)
		put = np.interp(at, np.concatenate([[0], np.cumsum(np.hypot(*np.diff(l[:, :2], axis=0).T))]), l[:, 2])
		k = smooth(ROAD + 6.0, ROAD + 1.0, dist) * (dist < 19) * smooth(0.5, 0.1, groomed)
		top = top * (1 - k) + put * k
		off_road = np.minimum(off_road, dist)
	top, stops = halts(top, off_road, info, drawn, meets, X, Z)
	free = nd.distance_transform_edt(groomed < 0.2) * P.CELL
	V.houses(info, here, lambda x, z, r: sample(free, [x], [z], P.X0, P.Z0, P.CELL)[0] < r + 5 or any(np.hypot(x - a, z - b) < r + c + 4 for a, b, c in stops))
	for x, z, _, w_, _, d__, _ in info["houses"]:      # each on a level place of its own
		r_ = np.hypot(w_, d__) * 0.5
		i, j, m = int((x - P.X0) / P.CELL), int((z - P.Z0) / P.CELL), int((r_ + 6) / P.CELL) + 2
		w = np.s_[max(j - m, 0):j + m, max(i - m, 0):i + m]
		k = smooth(r_ + 5, r_ + 0.5, np.hypot(X[w] - x, Z[w] - z)) * smooth(0.5, 0.1, groomed[w]) * smooth(ROAD, ROAD + 2.5, off_road[w])
		top[w] = top[w] * (1 - k) + (float(here([x], [z])[0]) - 0.2) * k
	return top, off_road, stops


def halts(top, off_road, info, drawn, meets, X, Z):
	"""Level places right beside the runs, where the hill lies easy: small restaurants (into info.huts) and picnic places (info.tables)."""
	lines = [np.array(p["line"], float) for p in info["pistes"]]
	flats = [(np.array(f["line"], float), f["half"]) for f in info["flats"]]
	ropes = [(np.array([a, b], float), 0.0) for _, a, b in P.LIFTS + P.DRAGS]
	taken = [(np.array(h["at"], float), 90.0) for h in info["huts"]] + [(np.array(c[:2], float), 24.0) for c in info["chalets"]]
	def off(q, l):
		a, b = l[:-1], l[1:]
		u = np.clip(((q - a) * (b - a)).sum(1) / np.maximum(((b - a) ** 2).sum(1), 1e-6), 0, 1)
		return float(np.hypot(*(q - a - u[:, None] * (b - a)).T).min())
	ring = np.array([[r_ * np.cos(t), r_ * np.sin(t)] for r_ in (0.5, 1.0, 1.5) for t in np.arange(12) * np.pi / 6])
	found = []
	for r, easy in ((12.0, 0.33), (7.5, 0.38)):
		these = []
		for k, p in enumerate(info["pistes"]):
			if p["kind"] in ("wing", "cross") or r > 10 and p["color"] == "black":
				continue
			l = lines[k]
			d = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(l, axis=0).T))])
			y = sample(top, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
			for i in range(3, len(l) - 3):
				if d[i] < 110 or d[-1] - d[i] < 90:
					continue
				way = l[i + 2] - l[i - 2]
				long_ = np.hypot(*way)
				way /= long_
				steep = (y[i - 2] - y[i + 2]) / long_
				if steep > easy or steep < 0.04:
					continue
				for sd in (-1, 1):
					out = np.array([-way[1], way[0]]) * sd
					q = l[i] + out * (p["half"] + r + 2.5)
					lie = sample(top, q[0] + ring[:, 0] * r, q[1] + ring[:, 1] * r, P.X0, P.Z0, P.CELL) - y[i]
					if np.abs(lie).max() > (8.5 if r > 10 else 6.5):
						continue
					if any(off(q, o) < info["pistes"][j]["half"] + r + (1.5 if j == k else 7) for j, o in enumerate(lines)):
						continue
					if sample(off_road, [q[0]], [q[1]], P.X0, P.Z0, P.CELL)[0] < r + 9 or any(np.hypot(q[0] - d_["at"][0], q[1] - d_["at"][1]) < 75 for d_ in info["decks"]):
						continue
					if any(off(q, f) < h_ + r + 16 for f, h_ in flats) or any(off(q, o) < r + 9 for o, _ in ropes):
						continue
					if any(np.hypot(*(q - m[:2])) < 60 for m in np.array([np.array(m_)[:2] for m_ in meets], float).reshape(-1, 2)):
						continue
					these.append((float(np.abs(lie).max() + 14 * abs(steep)), k, q, out, way, float(y[i]), float(steep)))
		these.sort(key=lambda c: c[0])
		had, n = {}, 0
		for bad, k, q, out, way, y0, steep in these:
			if n >= (len(P.CABANES) if r > 10 else P.PICNICS):
				break
			if had.get(k, 0) >= (1 if r > 10 else 2) or any(np.hypot(*(q - o)) < g + r + (60 if r > 10 else 0) for o, g in taken):
				continue
			had[k] = had.get(k, 0) + 1
			taken.append((q, 95.0))
			turn = round(float(np.arctan2(-out[0], out[1])), 3)
			at = [round(float(v), 1) for v in q]
			if r > 10:
				info["huts"].append({"name": P.CABANES[n], "at": at, "turn": turn, "small": True})
			else:
				info.setdefault("tables", []).append([*at, turn])
			n += 1
			dx, dz = X - q[0], Z - q[1]
			dist = np.hypot(dx, dz)
			lane = dx * -out[0] + dz * -out[1]             # towards the run: it comes in level there, with a bank before and after
			k_ = smooth(r + 13, r, dist) * smooth(r + 2.5, r - 3.0, lane)
			top = top * (1 - k_) + (y0 + 0.1 - 0.05 * (dx * way[0] + dz * way[1])) * k_
			found.append((float(q[0]), float(q[1]), r))
		print("beside the runs:", len(these), "possible,", n, "places of", r, "m")
	return top, found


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
FAST = {"blue": (0.88, 128.0, 6.5, 3, 95.0), "red": (0.80, 108.0, 6.0, 4, 88.0), "black": (0.66, 92.0, 5.6, 6, 74.0)}


def esses(s, long, wide, many, rest, seed):
	"""The quick bends along a run: how far aside at every metre `s`, and where there are any. In handfuls, some of one
	bend and some of many, short and sharp or long and wide, and stretches of every length between them (Guillaume, 2026-12-29:
	"natural randomness ... will help slope monotony as well")."""
	dice = np.random.default_rng(seed)
	wave, on = np.zeros(len(s)), np.zeros(len(s), bool)
	t = 80.0 + dice.uniform(0, 50)
	side = dice.choice((-1, 1))
	while t < s[-1] - 90:
		size = dice.uniform(0.72, 1.45)
		for _ in range(int(dice.integers(1, 2 * many))):
			leg = 0.5 * long * size * dice.uniform(0.86, 1.18)
			k = (s >= t) & (s < t + leg)
			wave[k] = side * wide * min(size, 1.25) * np.sin(np.pi * (s[k] - t) / leg)
			on |= k
			side = -side
			t += leg
		t += rest * dice.uniform(0.3, 1.7)
	return wave, on


# m from one roll of a cross run to the next, and how high they are
ROLL, ROLLS = 15.0, 1.05


# how much wider a bend is than the rest of the run
WIDER = {"blue": 0.28, "red": 0.14, "black": 0.06}


# "woods": where along the run it parts round a clump of trees, always between two gates (`Challenges.EVERY`, and where its
# races start); how long each clump is, and how much wider the run gets for a way on either side
CLUMPS = [118.0 + 96.0 * k for k in (1, 3, 5, 8, 10)] + [1428.0 + 96.0 * k for k in (0, 2, 4)]
CLUMP, PARTED = 34.0, 11.0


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
		if kind in ("path", "cross", "wing"):
			made[name] = l
			continue
		keep, long, wide, many, rest = FAST[color]
		if kind in ("slalom", "giant"):
			keep = 0.7
		n = len(l)
		axis = nd.gaussian_filter1d(np.pad(l, ((90, 90), (0, 0)), mode="reflect", reflect_type="odd"), 26, axis=0)[90:-90]
		q = axis + (l - axis) * keep
		for end in (0, -1):                          # still where it was drawn to start and end, or on the run it meets there
			to = l[end]
			for other, was in drawn.items():
				d = np.hypot(*(was - l[end]).T)
				i = d.argmin()                       # side by side on one flat they stay apart
				if other != name and d.min() < 30 and (i > 12 if end == 0 else i < len(d) - 13):
					to = made[other][np.hypot(*(made[other] - q[end]).T).argmin()]
			t = np.arange(n) * 4.0
			t = t if end == 0 else t[::-1]
			q = q + (to - q[end]) * smooth(260, 0, t)[:, None]
		q = nd.gaussian_filter1d(evenly(q), 3, axis=0, mode="nearest")
		if kind not in ("slalom", "giant"):          # there the gates do it
			s = np.arange(len(q)) * 4.0
			way = np.unwrap(np.arctan2(np.gradient(q[:, 0]), -np.gradient(q[:, 1])))
			calm = nd.maximum_filter1d(np.abs(np.gradient(nd.gaussian_filter1d(way, 4), s)), 9) < (0.016 if color == "red" else 0.010)
			wave, on = esses(s, long, wide, many, rest, sum(map(ord, name)))
			on &= calm & (s > 80) & (s < s[-1] - 100)
			if kind == "woods":
				for c_ in CLUMPS:
					on &= np.abs(s - c_) > 58
			on = nd.binary_opening(on, iterations=int(long / 16))         # no half ones
			env = np.clip(nd.gaussian_filter1d(on.astype(float), 4), 0, 1)
			side_ = np.stack([np.cos(way), np.sin(way)], 1)
			new = q + side_ * (env * wave)[:, None]
			for i in range(2, len(q) - 2):
				if env[i] > 0.8 and abs(wave[i]) >= max(abs(wave[i - 2:i + 3])) and abs(wave[i]) > 0.6 * wide:
					# on a black run all the way to its edge: no way round on the inside
					for more in {"blue": (0.0,), "red": (0.0, 3.0), "black": (0.0, 2.8, 5.6)}[color]:
						stand[name].append(new[i] - side_[i] * np.sign(wave[i]) * (half * 0.5 + 3.0 + more))
			q = nd.gaussian_filter1d(evenly(new), 2.0, axis=0, mode="nearest")
		made[name] = q
	return made, stand


def broken(s, y, t, flat, steep, high, dip):
	"""A run's heights with a slope that hardly falls breaking into a drop, and a dip below it that presses you into the snow.
	Half of what the shelf stands out from the hill is dug out behind it."""
	i, j = int(np.searchsorted(s, t - flat)), int(np.searchsorted(s, t))
	before = max(i - 22, 1)
	stand_ = (y[i] - y[j]) - 0.10 * (s[j] - s[i])            # how far a shelf from here would stand out
	new = y.copy()
	new[before:i + 1] -= 0.45 * stand_ * smooth(s[before], s[i], s[before:i + 1])
	new[i:j + 1] = new[i] - 0.10 * (s[i:j + 1] - s[i])
	edge = s[j:] - s[j]
	new[j:] = new[j] - 0.10 * np.minimum(edge, 6) - steep * np.maximum(edge - 5, 0)
	k = j + int(np.argmax(new[j:] <= y[j:] - dip))
	if k == j or s[k] > s[j] + 1.5 * high / steep:
		k = min(j + int(1.5 * high / steep / 4), len(y) - 1)
	new[k:] = y[k:] + (new[k] - y[k]) * smooth(90, 0, s[k:] - s[k])
	m = nd.gaussian_filter1d(new, 1.2, mode="nearest")
	return np.where((s > s[before] - 16) & (s < s[k] + 110), m, y), s[k]


def spots(top, drawn, clear):
	"""What the hill does by itself before anybody grooms it (`BREAKS`, `CORNICES`, `BANDS`): the ground is raised to each and
	falls away below it, for as far to either side as it reaches."""
	X, Z = grid(P.X0, P.Z0, P.CELL, P.NX, P.NZ)
	breaks, lips, taken = {}, [], []
	def place(name, wish, before, after, reach, want=0.68, straight=0):
		"""Where it is as steep as it should be (`want`) near `wish`, and nothing else is"""
		l = drawn[name]
		s = np.arange(len(l)) * 4.0
		wide = nd.gaussian_filter(top, 5)
		y = sample(wide, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
		others = np.concatenate([o for n, o in drawn.items() if n != name])
		far = np.array([np.hypot(*(others - q).T).min() for q in l])
		open_ = sample(clear, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
		way_ = np.unwrap(np.arctan2(np.gradient(l[:, 0]), -np.gradient(l[:, 1])))
		turn_ = np.abs(np.gradient(nd.gaussian_filter1d(way_, 2), s))
		best = None
		for i in range(int((before + 40) / 4), len(l) - int((after + 60) / 4)):
			if abs(s[i] - wish) > (190 if not straight else 330):
				continue
			a, b = i - int(before / 4), i + int(after / 4)
			if far[a:b].min() < reach or open_[a:b].min() < 30 or any(np.hypot(*(l[i] - q)) < r_ + before + after for q, r_ in taken if r_):
				continue
			fall = (y[i] - y[min(i + int(after / 4), len(y) - 1)]) / after
			near_ = [(y[i + u] - y[i + u + 6]) / 24 for u in (-6, 0, 6, 12)]        # and even
			score = -0.6 * max(abs(v - want) for v in near_) - abs(fall - want) - 0.0006 * abs(s[i] - wish) - (24.0 * turn_[i - 2:i + straight].max() if straight else 0.0)      # whoever flies off a break needs room to land
			if best is None or score > best[0]:
				best = (score, i, fall)
		if best is None or best[0] < -0.75:
			print("no room", name, wish)
			return None
		taken.append((l[best[1]], 20.0))
		print("score", round(best[0], 2), end=" ")
		return l, s, y, best[1], best[2]
	for name, wish, flat, steep, high, dip in P.BREAKS:
		at_ = place(name, wish, flat, high / steep + 60, 36, 0.62 * steep, 26)
		if at_:
			l, s, y, i, fall = at_
			new, end = broken(s, y, s[i], flat, max(steep, fall + 0.22), high, dip)
			dist, at, total, side = along(l, X, Z, 170)
			top += np.interp(at, s, new - y) * smooth(150, 45, dist) * smooth(8, 60, clear)
			breaks.setdefault(name, []).append((s[i], flat, max(steep, fall + 0.22), high, dip))
			print("break", name, round(s[i]), "m, from", round(fall, 2), "to", round(max(steep, fall + 0.22), 2), "for", round(end - s[i]), "m at", l[i].round())
	for what, all_ in (("cornice", P.CORNICES), ("band", P.BANDS)):
		for k, (name, wish, left, right, high) in enumerate(all_):
			at_ = place(name, wish, 40, 60, 30)
			if not at_:
				continue
			l, s, y, i, fall = at_
			dist, at, total, side = along(l, X, Z, 170)
			lane = np.minimum(dist, 199) * side
			# its edge runs in bays and noses, bent up the hill towards its ends as the rim of a bowl
			def rim(a_):
				return s[i] + 9.0 * noise(a_, a_ * 0 + k * 17, 38, 211) + 4.0 * noise(a_, a_ * 0 + k * 23, 13, 213) - 14.0 * (np.abs(a_) / 100.0) ** 2
			d = at - rim(lane)
			tall = high * (0.75 + 0.5 * noise(lane, lane * 0 + k * 31, 46, 215)) * smooth(-left - 1, -left * 0.6, lane) * smooth(right + 1, right * 0.6, lane) \
				* smooth(0, 14, clear) * np.minimum(1.0, smooth(9, 18, dist) + (0.0 if what == "cornice" else 0.0))
			up_ = tall * smooth(-46 if what == "cornice" else -30, -1, d) * (d <= 0)
			scour = -0.35 * tall * smooth(0, 3, d) * smooth(34, 8, d) * (d > 0)
			top += (up_ + scour) * smooth(168, 150, dist)
			line = []
			for a_ in np.arange(-left, right + 1, 3.0):
				t = float(rim(np.array([a_]))[0])
				j = int(np.clip(np.searchsorted(s, t), 1, len(l) - 2))
				w_ = (l[j + 1] - l[j - 1]) / np.hypot(*(l[j + 1] - l[j - 1]))
				q = l[j] + w_ * (t - s[j]) + a_ * np.array([-w_[1], w_[0]])
				if sample(tall, [q[0]], [q[1]], P.X0, P.Z0, P.CELL)[0] > 1.6:
					line.append((q[0], q[1], w_[0], w_[1], a_))
				elif line:
					lips.append((what, name, line)); line = []
			if line:
				lips.append((what, name, line))
			print(what, name, round(s[i]), "m, slope below", round(fall, 2), "at", l[i].round())
	return top, breaks, lips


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
	built *= flat_at(*P.LAKE[:2], 95, 190)
	built *= flat_at(P.VILLAGE[0], P.VILLAGE[1], P.VILLAGE[2], P.VILLAGE[2] + 160)
	built *= flat_at(P.HAMLET[0], P.HAMLET[1], P.HAMLET[2], P.HAMLET[2] + 140)
	calm *= built
	alt = smooth(-250, 420, h)
	wx = X + 60 * fbm(X, Z, 420, 3)
	wz = Z + 60 * fbm(X, Z, 420, 9)
	# between the runs the hill stands up, here more and there less: what parts them is never the same twice
	free = np.ones(h.shape, bool)
	for l in P.LAID.values():
		g = np.zeros(h.shape); r_ = np.zeros(h.shape, bool); draw(g, r_, [q[:3] for q in l], x4, z4, 4.0); free &= ~r_
	away = nd.distance_transform_edt(free) * 4.0
	h += built * smooth(40, 150, away) * np.clip(26 + 58 * fbm(X, Z, 380, 201, 3) + 30 * fbm(X, Z, 170, 207, 2), -14, 80) * smooth(-520, -250, h)
	rough = (ridged(wx, wz, 520, 21) - 0.45) * (16 + 100 * alt) + fbm(wx, wz, 260, 5) * (6 + 12 * alt)
	rough += near_ridge * alt * (ridged(wx, wz, 190, 77, 4) - 0.4) * 62
	h = h + rough * (0.10 + 0.90 * calm)
	quiet = np.ones(h.shape, bool)               # not where the jumps are built, nor on the ways to them
	for l in (P.PARK, P.LINE, P.BIG_AIR, *[q for q, _ in P.LINKS], *[(a, b) for _, a, b in P.DRAGS], *[[q[:2] for q in r[4]] for r in P.RUNS if r[3] in ("cross", "wing")]):
		g = np.zeros(h.shape); r_ = np.zeros(h.shape, bool); draw(g, r_, [(*q[:2], 0.0) for q in l], x4, z4, 4.0); quiet &= ~r_
	away = np.minimum(away, nd.distance_transform_edt(quiet) * 4.0)
	b = nd.gaussian_filter(h, 1.5)[::4, ::4].copy()
	dug = brooks(b, (np.clip(calm, 0, 1) * smooth(48, 145, away))[::4, ::4], 16.0, 70, 0.55, 75.0)
	h += nd.gaussian_filter(nd.zoom(dug, 4, order=1), 3)
	print("brooks", dug.min(), dug.max())
	h0 = h.copy()
	kept = TMP + "/carved.npy"                   # --keep: the last carving again, when only later steps changed
	if "--keep" in sys.argv and os.path.exists(kept):
		h = np.load(kept)
	else:
		erode(h, 40000 if fast else 930000, 3, 3, 0.34, np.clip(calm + 0.1, 0, 1))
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
	# (they dip across the whole range and are folded, or every hill has rings round it like a map's contour lines)
	bed = 0.62 * h + 0.34 * X - 0.21 * Z + 95 * fbm(X, Z, 640, 41, 2) + 26 * fbm(X, Z, 170, 47, 2)
	where = smooth(0.34, 0.62, steep + 0.22 * fbm(X, Z, 170, 43, 3)) * smooth(-0.12, 0.30, fbm(X, Z, 330, 45, 3) + 0.30 * near_ridge) * calm
	for period, sharp, seed in ((46.0, 0.95, 0), (17.0, 0.65, 7)):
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
	print("snow")

	# --- the lake
	lx, lz, ra, rb, level = P.LAKE
	d = np.hypot((X - lx) / ra, (Z - lz) / rb) + 0.10 * fbm(X, Z, 60, 81, 2)
	k = smooth(1.45, 0.95, d)
	top = top * (1 - k) + (level + np.maximum(d - 1.0, 0) * 9) * k
	lake = smooth(1.02, 0.96, d)

	# --- what the hill does by itself: slopes breaking into drops, cornices, bands of rock
	drawn, stand = courses()
	clear_ = np.full(h.shape, 99.0)              # m from where people have built
	for line_f, half in P.FLATS:
		clear_ = np.minimum(clear_, along([q[:2] for q in line_f], X, Z, 110)[0] - half)
	for _, a, b in P.LIFTS + P.DRAGS:
		for x, z in (a, b):
			clear_ = np.minimum(clear_, np.hypot(X - x, Z - z) - 30)
	for l_ in (P.PARK, P.LINE, P.BIG_AIR, *[r_[4] for r_ in P.RUNS if r_[3] in ("cross", "wing")]):
		clear_ = np.minimum(clear_, along([q[:2] for q in l_], X, Z, 110)[0] - 25)
	for _, (x, z), _ in P.HUTS:
		clear_ = np.minimum(clear_, np.hypot(X - x, Z - z) - 20)
	clear_ = np.clip(np.minimum(clear_, np.minimum((np.hypot((X - P.VILLAGE[0]) / 1.3, Z - P.VILLAGE[1]) - P.VILLAGE[2] * 1.2), (np.hypot((X - P.HAMLET[0]) / 1.5, Z - P.HAMLET[1]) - P.HAMLET[2] * 1.3))), 0, 99)
	crest_ = np.zeros(h.shape)                   # how near the back of a long ridge
	lee_ = np.zeros(h.shape)
	for k, (name, l_, high, foot) in enumerate(P.CRESTS):
		l_ = swing(l_)
		dist, at, total, side = along(l_, X, Z, 120)
		lane = np.minimum(dist, 119) * side + 7.0 * noise(at, at * 0 + k * 19, 70, 221) + 3.0 * noise(at, at * 0 + k * 29, 24, 223)
		tall = high * (0.78 + 0.45 * noise(at, at * 0 + k * 37, 95, 225)) * smooth(0, 70, at) * smooth(total, total - 90, at) * smooth(0, 34, clear_)
		# a little steeper to the lee; rounded only over its last two metres
		reach_ = np.where(lane > 0, foot * 0.8, foot * 1.1)
		d = np.sqrt(lane ** 2 + 4.0) - 2.0
		up_ = np.clip(1 - d / reach_, 0, 1)
		top += tall * (0.55 * up_ + 0.45 * up_ ** 2.2)
		on_ = np.clip(tall / 8.0, 0, 1)
		crest_ = np.maximum(crest_, on_ * smooth(11, 3, np.abs(lane + 2.0)))
		lee_ = np.maximum(lee_, on_ * smooth(3, 9, lane) * smooth(40, 24, lane))
		print("ridge", name, round(total), "m, up to", round(float(tall.max()), 1), "m high")
	top, breaks, lips = spots(top, drawn, clear_)
	loaded_ = np.full(h.shape, 99.0)
	edges_ = np.full(h.shape, 99.0)              # m from the edge of a cornice, of a band of rock
	bands_ = np.full(h.shape, 99.0)
	for what, _, line in lips:
		if len(line) > 1:
			d = along([q[:2] for q in line], X, Z, 40)[0]
			if what == "cornice":
				edges_ = np.minimum(edges_, d)
				loaded_ = np.minimum(loaded_, along([(q[0] + 24 * q[2], q[1] + 24 * q[3]) for q in line], X, Z, 60)[0] + 14)
			else:
				bands_ = np.minimum(bands_, d)

	# --- what people built
	groomed = np.zeros(h.shape)
	info = {"pistes": [], "lifts": [], "stations": [], "lips": [], "huts": [], "falls": [], "roofs": [], "chalets": []}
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
	d = np.hypot((X - vx) / 1.3, Z - vz)
	# the hill stands right behind it: the runs are steep until their very end (Guillaume, 2026-12-30)
	foot = lambda a, b, d: (1 - np.clip((d - a) / (b - a), 0, 1)) ** 2
	k = foot(vr * 0.93, vr * 1.50, d)
	base = np.median(top[d < vr])
	top = top * (1 - k) + (base + (Z - vz) * 0.045 + 0.5 * fbm(X, Z, 90, 91, 2)) * k
	hx, hz_, hr = P.HAMLET
	k = foot(hr * 0.76, hr * 1.55, np.hypot((X - hx) / 1.5, Z - hz_))
	top = top * (1 - k) + (np.median(top[np.hypot(X - hx, Z - hz_) < hr]) + (Z - hz_) * 0.045 + 0.5 * fbm(X, Z, 90, 91, 2)) * k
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
	info["flats"], plateau = [], []
	for line_f, half in P.FLATS:
		q, y = level(line_f, nd.gaussian_filter(top, 8))
		if any(c is None for _, _, c in line_f):
			y[:] = y.mean() + np.linspace(0.3, -0.3, len(y))
		top, dist = lay(top, q, y, half, half * 2.1)
		plateau.append((q, y, half))
		near = dist - half < flat
		flat = np.where(near, dist - half, flat)
		flat_y = np.where(near, top, flat_y)
		groomed = np.maximum(groomed, smooth(half + 1.5, half - 1, dist))
		info["flats"].append({"line": q.tolist(), "half": half})
	for name, (x, z), turn in P.HUTS:
		top = pad(top, x, z, 15)
		info["huts"].append({"name": name, "at": [x, z], "turn": turn})
	def ledge_of(p):
		"""The flat a run leaves from or comes to, though its first metre lies a little beside it: (its height there, m from its edge)"""
		best = (0.0, 99.0)
		for q, y, half in plateau:
			for a, b, ya, yb in zip(q, q[1:], y, y[1:]):
				u = float(np.clip((p - a) @ (b - a) / max((b - a) @ (b - a), 1e-6), 0, 1))
				d = float(np.hypot(*(p - a - u * (b - a)))) - half
				if d < best[1]:
					best = (float(ya + u * (yb - ya)), d)
		return best
	# where one run crosses another, leaves it or joins it: nothing is built there, on either of them
	meets = []
	names_ = list(drawn)
	for a_, one in enumerate(names_):
		for other in names_[a_ + 1:]:
			d = np.hypot(drawn[one][:, None, 0] - drawn[other][None, :, 0], drawn[one][:, None, 1] - drawn[other][None, :, 1])
			near_ = d.min(1)
			for i in np.flatnonzero((near_ < 6.0) & (near_ <= nd.minimum_filter1d(near_, 41))):
				q = drawn[one][i]
				if float(sample(np.minimum(flat, 99), [q[0]], [q[1]], P.X0, P.Z0, P.CELL)[0]) > 12 and np.hypot(q[0] - vx, q[1] - vz) > vr * 1.25 and np.hypot(q[0] - hx, q[1] - hz_) > hr * 1.4 \
						and not any(np.hypot(*(q - m_)) < 25 for m_ in meets):
					meets.append(q)
					print("meet", one, other, q.round())
	meets = np.array(meets)
	isle_ = np.zeros(h.shape)
	clumps, brook, gulf = [], np.zeros(h.shape), np.zeros(h.shape)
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
		if kind in ("walls", "pitches", "hamlet"):   # steep where it points down the hill, easy where it crosses it
			hz, hx = np.gradient(nd.gaussian_filter(top, 20), P.CELL)
			fz, fx = [sample(a, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL) for a in (hz, hx)]
			down = -(fx * np.sin(way) - fz * np.cos(way)) / np.maximum(np.hypot(fx, fz), 0.05)
			down = nd.gaussian_filter1d(np.clip(down, 0, 1), 3)
			low_ = 0.36 if kind == "walls" else 0.40
			drops = low_ + (1 - low_) * smooth(-0.35, 0.35, np.cos(2 * np.pi * s / (118.0 if kind == "walls" else 104.0)))      # wall, ledge, wall
			y = keep_going(y, s, 0.03 + 0.97 * smooth(0.40, 0.90, down) * drops, *((0.24, 1.02, 45) if kind == "walls" else (0.20, 0.78)))
			steep_ = nd.gaussian_filter1d(-np.gradient(y, s), 2)
			t = 130.0 if kind != "hamlet" else 1e9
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
		if kind == "ledge":
			y = 0.12 * y + 0.88 * np.interp(s, [0, s[-1]], [y[0], y[-1]])
		on_ = sample(flat, l[-1:, 0], l[-1:, 1], P.X0, P.Z0, P.CELL)[0] < 0
		low_ = float(sample(flat_y, l[-1:, 0], l[-1:, 1], P.X0, P.Z0, P.CELL)[0]) if on_ else y[-1]
		out_ = np.stack([np.cos(way), np.sin(way)], 1)
		beside = [np.mean([sample(wide, *(l + out_ * sd * (half + d)).T, P.X0, P.Z0, P.CELL) for d in (10, 22, 34)], 0) for sd in (-1, 1)]
		low_side = nd.gaussian_filter1d(0.5 * (beside[0] + beside[1]), 5, mode="nearest") - 1.6
		if name in P.LAID:                           # but not far under the height it was drawn at: where it crosses others they agree on that
			q = np.array(P.LAID[name])
			low_side = np.maximum(low_side, nd.gaussian_filter1d(np.array([q[np.hypot(q[:, 0] - a, q[:, 1] - b).argmin(), 2] for a, b in l]), 5, mode="nearest") - 12.0)
		y = np.minimum(y, low_side)
		y = np.maximum(np.minimum.accumulate(y), low_ + min(0.17 if kind == "ledge" else 0.09, (0.8 if kind == "ledge" else 0.6) * (y[0] - low_) / s[-1]) * (s[-1] - s))      # but there is still a way down to its end
		y = nd.gaussian_filter1d(y, 4, mode="nearest")
		# out of the flat it starts on, not steeper than its colour for the first of it and never up; and down onto
		# the one it ends on
		most = {"blue": 0.54, "red": 0.7, "black": 0.86}[color] + {"blue": 0.14, "red": 0.15, "black": 0.2}[color] * smooth(90, 200, np.minimum(s, s[-1] - s))
		if kind in ("cross", "wing"):
			most = np.minimum(most, 0.62 if kind == "cross" else 0.70)            # its rolls and banks are the work, not the steepness
		n = len(y)
		on_flat = sample(np.where(np.isfinite(flat), flat, 999.0), l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL) < 0
		off = np.flatnonzero(~on_flat)
		first, last = off[0], off[-1] + 1
		there = sample(flat_y, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
		y[:first] = there[:first]
		y[last:] = there[last:]
		high_, by_ = ledge_of(l[0])
		if first == 0 and by_ < 30:                  # from the flat's own height, or the way to its flags is a cliff
			y[0] = high_ - 0.35 * max(by_, 0)
		high_, by_ = ledge_of(l[-1])
		if last == n and by_ < 30:
			last = n - 1
			y[last] = high_ + 0.12 * max(by_, 0)
		for i in range(max(first, 1), last):
			y[i] = np.clip(y[i], y[i - 1] - most[i] * (s[i] - s[i - 1]), y[i - 1] - 0.02 * (s[i] - s[i - 1]))
		if last < n:
			for i in range(last - 1, max(last - 110, first), -1):
				y[i] = np.clip(y[i], y[i + 1] + 0.05 * (s[i + 1] - s[i]), y[i + 1] + most[i] * (s[i + 1] - s[i]))
		y[first:] = nd.gaussian_filter1d(y, 1.6, mode="nearest")[first:]
		if kind != "path":                           # nowhere so level that they come to a stop
			for i in range(max(first, 30), last - 30):
				y[i] = min(y[i], y[i - 1] - 0.065 * (s[i] - s[i - 1]))
		drops_ = np.zeros(n, bool)
		for t, flat__, steep__, high__, dip__ in breaks.get(name, []):
			y, end__ = broken(s, y, t, flat__, steep__, high__, dip__)
			drops_ |= (s > t - flat__ - 90) & (s < end__ + 90)
			most = np.where((s > t - 10) & (s < end__ + 20), np.maximum(most, steep__ + 0.1), most)
		# where it meets a run already there it takes that one's height, and nothing is built
		met = sample(groomed, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL) > 0.5
		if met.any():
			there = sample(top, l[:, 0], l[:, 1], P.X0, P.Z0, P.CELL)
			gap = np.array([np.abs(s[met] - v).min() for v in s])
			y += nd.gaussian_filter1d(np.interp(s, s[met], (there - y)[met]), 2) * smooth(90, 10, gap)
			if met[:n // 3].any():                   # and down from there, however low that one lies
				for i in range(int(np.flatnonzero(met[:n // 3]).max()) + 1, last):
					y[i] = min(y[i], y[i - 1] - 0.10 * (s[i] - s[i - 1]))
			for i in range(max(first, 1), last):         # and nowhere a wall because of it
				if not met[i]:
					y[i] = max(y[i], y[i - 1] - most[i] * (s[i] - s[i - 1]))
		if name in P.EVEN:                           # from there on evenly down to its end, a little steeper here and easier there
			i, j = int(np.searchsorted(s, P.EVEN[name])), min(last, n - 1)
			t_ = np.clip((s - s[i]) / (s[j] - s[i]), 0, 1)
			t_ = t_ - 0.028 * np.sin(6.283 * 3 * t_)
			y = np.where((np.arange(n) >= i) & (np.arange(n) <= j), y[i] + (y[j] - y[i]) * t_, y)
			y[max(i - 12, first):i + 12] = nd.gaussian_filter1d(y, 4)[max(i - 12, first):i + 12]
		# steep until its very end, not easing out over the last hundred metres
		end_ = min(last, n - 1)
		if last == n and by_ >= 30 and not met[max(end_ - 25, 0):].any():      # (a flat up on the mountain has its own way in)
			rise = y[end_] + {"blue": 0.28, "red": 0.35, "black": 0.42}[color] * (s[end_] - s)
			y = np.where(np.arange(n) < end_, np.maximum(y, np.minimum(rise, y + 9.0)), y)
		busy = nd.maximum_filter1d(met.astype(float), 25) > 0
		for q in meets:                              # nor so shortly before that they would come down on it
			d = np.hypot(l[:, 0] - q[0], l[:, 1] - q[1])
			if d.min() < 25:
				busy |= (s > s[d.argmin()] - 80) & (s < s[d.argmin()] + 84)
		slack = nd.gaussian_filter1d(-np.gradient(y, s), 6) < 0.15
		isles = []                                   # where rock stands up in the middle of it: between two gates, no jump near
		for run_, wish, tall_ in P.ISLES:
			if run_ != name:
				continue
			may = []
			for c_ in np.arange(118.0, s[-1] - 190, 96.0):
				a_, b_ = int(np.searchsorted(s, c_ - 70)), int(np.searchsorted(s, c_ + 60))
				if not busy[a_:b_].any() and -(y[b_ - 1] - y[a_]) / (s[b_ - 1] - s[a_]) > 0.24:
					may.append((abs(c_ - wish) + 2.0e4 * np.abs(turn[a_ + 6:b_ - 4]).mean(), c_))
			if may:
				c_ = min(may)[1]
				isles.append((c_, tall_))
				busy |= (s > c_ - 95) & (s < c_ + 70)
				print("isle", name, c_)
			else:
				print("no isle", name)
		kicks = []                                   # m along, m aside, height, up, flat, down, half width
		busy |= drops_                               # the edge is the jump
		mark = 120.0 if kind in ("kickers", "jumps") else 1e9
		if kind == "wing":                           # a ramp to fly from every time there is room to come down again
			t = 130.0
			while t < s[-1] - 190:
				i = int(np.searchsorted(s, t))
				if busy[i - 4:i + 25].any() or slack[i:i + 9].any() or np.abs(turn[i - 4:i + 9]).max() > 0.011:
					t += 8
					continue
				kicks.append([t, 0.0, min(2.6 + 0.4 * len(kicks), 4.2), 18, 5, 46, half * 0.62])
				t += 225
			print(name, round(s[-1]), "m, ramps", [round(k_[0]) for k_ in kicks], "busy", [int(v) for v in s[busy]][::10])
		while mark < s[-1] - 130:
			near = np.abs(s - mark) < 34
			t = s[near][np.argmin(bend[near])]
			i = int(np.searchsorted(s, t))
			if busy[i] or slack[i:i + 9].any() or np.abs(turn[i:i + (15 if kind == "jumps" else 9)]).max() > 0.016:      # not into a bend
				mark = max(mark, t) + 24
				continue
			if kind == "jumps":                       # to clear, or to roll over
				kicks.append([t, 0.0, 1.5 + 0.7 * rng.random(), 13, 6 + 3 * rng.random(), 42, half * 0.72])
			else:
				kicks.append([t, 3.0 * (-1) ** len(kicks), 1.35 * (0.95 + 0.2 * rng.random()), 9, 2.5, 32, 4.4])
			mark = t + 140
		edges = [t for t in edges if not drops_[min(int(np.searchsorted(s, t)), n - 1)]]
		for t in edges:                              # off the ledge and out over the wall
			if not busy[min(int(np.searchsorted(s, t)), n - 1)]:
				kicks.append([t - 10, 0.0, 1.5 if kind == "pitches" else 0.6, 10, 3, 34, half * 0.55])
		waves = []                                   # rolls from edge to edge: where they begin, how many
		if kind == "cross":                          # wherever it is straight for a while: rolls, a table, rolls ...
			t = 44.0
			while t < s[-1] - 150:                   # nothing before its last bend: thrown into that one, no one makes it
				i = int(np.searchsorted(s, t))
				if np.abs(turn[i:i + 11]).max() > 0.017:
					t += 4
				elif len(waves) <= len(kicks):
					waves.append([t, 3])
					t += 3 * ROLL + 16
				else:
					kicks.append([t + 10, 0.0, 1.5 + 0.25 * len(kicks), 10, 7, 26, half + 2.0])
					t += 60
			print(name, "rolls", [round(w_[0]) for w_ in waves], "tables", [round(k_[0]) for k_ in kicks])
		if kind in ("stream", "hamlet"):             # the falls of the brook, the roofs of the chalets: off a straight edge and down
			t = 150.0
			while t < s[-1] - 150:
				near = np.abs(s - t) < 40
				t = max(t, s[near][np.argmin(bend[near])])
				i = int(np.searchsorted(s, t))
				if busy[i] or np.abs(turn[i - 2:i + 9]).max() > 0.016:
					t += 24
					continue
				if kind == "stream":
					kicks.append([t, 0.0, 1.7 + 0.5 * rng.random(), 15, 1.2, 44, half + 1.0])
				else:
					kicks.append([t, 3.6 * (-1) ** len(kicks), 2.6, 17, 1.0, 40, 4.6])
				t += 150 if kind == "stream" else 175
		for t, aside, *_, wide_ in kicks:
			i = int(np.searchsorted(s, t))
			q = l[i] + np.array([np.cos(way[i]), np.sin(way[i])]) * aside
			info["lips"].append([round(float(v), 2) for v in (q[0], q[1], np.sin(way[i]), -np.cos(way[i]), wide_)])
			if kind in ("stream", "hamlet"):
				info[{"stream": "falls", "hamlet": "roofs"}[kind]].append(info["lips"][-1])
		dist, at, total, side = along(l, X, Z, 150)
		prof = np.interp(at, s, y)
		bow = np.interp(at, s, turn)
		tight = smooth(0.004, 0.03, np.abs(bow))
		# wider in the bends, and narrow now and then between them, more so on the harder ones
		w = half * (1 + WIDER[color] * tight + {"blue": 0.14, "red": 0.24, "black": 0.30}[color] * (1 - tight) * noise(at, at * 0, 90, 101))
		clump = np.zeros(h.shape)
		fan = np.zeros(h.shape)
		if name in P.FANS:                           # what came down the couloir lies below it in a wide cone
			fan = smooth(s[-1] - 260, s[-1] - 150, at) * smooth(s[-1] - 30, s[-1] - 90, at)
			w = w + 13.0 * fan
		for c_, tall_ in isles:
			w = w + (PARTED + 4.0) * smooth(64, 24, np.abs(at - c_))
			clump = np.maximum(clump, smooth(8.0, 5.0, np.minimum(dist, 99)) * smooth(-24, -18, at - c_) * smooth(17, 13, at - c_))
		if kind == "woods":
			for c_ in CLUMPS:
				if c_ < s[-1] - 150:
					w = w + PARTED * smooth(56, 20, np.abs(at - c_))
					clump = np.maximum(clump, 1.0 - np.hypot((at - c_) / CLUMP, np.minimum(dist, 99) / 7.0))
					stand[name] += [(np.interp(c_ + a_, s, l[:, 0]) + b_, np.interp(c_ + a_, s, l[:, 1])) for a_, b_ in zip(np.linspace(-29, 29, 26), rng.uniform(-3.8, 3.8, 26))]
					clumps.append((float(np.interp(c_, s, l[:, 0])), float(np.interp(c_, s, l[:, 1]))))
		skirt = {"walls": 26, "pitches": 24}.get(kind, 22)
		k = smooth(w + skirt, w + 1.5, dist)
		k *= smooth(0.75, 0.05, nd.gaussian_filter(groomed, 2.5))     # not into the other run
		lane = np.minimum(dist, 99.0) * side
		# across the flank it keeps some of the hill's own lean, and a bend is built up on its outside
		tilt = np.clip(wide - prof, -9, 9) * ((0.08 if kind == "ledge" else {"blue": 0.30, "red": 0.16, "black": 0.10}[color]) + 0.5 * smooth(w * 0.6, w * 1.4, dist))
		for run_, from_, to_, lean_ in P.SIDES:       # it lies on the flank as the flank is
			if run_ == name:
				lies = nd.gaussian_filter1d(np.sign(nd.gaussian_filter1d(beside[1] - beside[0], 12)), 5)
				tilt = tilt * (1 - smooth(from_, from_ + 50, at) * smooth(to_, to_ - 50, at) * smooth(w * 1.4, w, dist)) \
					+ lean_ * np.clip(lane, -w - 6, w + 6) * np.interp(at, s, lies) * smooth(from_, from_ + 50, at) * smooth(to_, to_ - 50, at) * smooth(w * 1.4, w, dist)
		bank = {"blue": 0.30, "red": 0.26, "black": 0.20}[color] * smooth(0, 60, at) * smooth(total, total - 60, at)
		if kind == "cross":
			bank = 0.62 * smooth(0, 40, at) * smooth(total, total - 40, at)
		tilt = tilt * (1 - 0.6 * tight) - np.sign(bow) * tight * bank * np.clip(lane, -w - 5, w + 5)
		# where the hill falls away faster than a run may, it would stand on a dam of its own: there the hill itself is
		# brought up to it on its higher side, so that it lies along a flank all the same
		beside = [np.mean([sample(wide, *(l + out_ * sd * (half + d)).T, P.X0, P.Z0, P.CELL) for d in (12, 20, 30)], 0) - y for sd in (-1, 1)]
		dam = nd.gaussian_filter1d(smooth(0.5, -2.5, np.maximum(beside[0], beside[1])), 7) * smooth(0, 50, s) * smooth(s[-1], s[-1] - 50, s)
		upper = nd.gaussian_filter1d(np.where(nd.gaussian_filter1d((beside[1] - beside[0]) * (dam + 0.01), 14) > 0, 1.0, -1.0), 4)      # one side of it, not a little of both
		near_ = smooth(130, 50, dist) * np.interp(at, s, dam) * smooth(-0.2, 0.6, side * np.interp(at, s, upper)) * smooth(0.3, 0.0, nd.gaussian_filter(groomed, 6)) * (1 - lake)
		top = top + np.maximum(prof + 3.0 + 0.16 * np.clip(dist - w, 0, 200) - top, 0) * near_
		ends_ = smooth(10, 70, at) * smooth(total - 10, total - 70, at)
		tilt = tilt + 3.2 * fan * np.clip(1 - (lane / (w + 16)) ** 2, 0, 1)
		if kind == "pipe":                           # a U: flat in the middle, its sides to ride up and drop back from
			tilt = tilt * (1 - ends_) + (np.clip(np.abs(lane) - 2.5, 0, w) ** 2 / 17.0) * ends_
		top = top * (1 - k) + (prof + tilt) * k
		for c_, tall_ in isles:                       # level with the snow above it, a wall below and to its sides
			u_ = at - c_
			wall_ = 6.4 + 1.6 * noise(at, at * 0 + c_, 9, 221) - 3.4 * smooth(-4, -24, u_)
			end_ = 13.0 + 3.0 * noise(lane, lane * 0 + c_, 6, 223)
			slope_ = float(np.interp(c_ - 14, s, -np.gradient(y, s)))
			rock_ = np.clip(slope_ * (u_ + 24), 0, tall_) + 0.35 * tall_ * smooth(2, 9, u_) + 0.9 * noise(X, Z, 6, 225) * smooth(-24, -10, u_)
			top += np.maximum(rock_, 0) * smooth(wall_ + 1.8, wall_, np.abs(lane)) * smooth(-25, -19, u_) * (u_ < end_)
			for a_, b_ in ((-9, 1.5), (-5, -2.5), (-1, 2.0), (2, -1.0), (5, 2.8), (7, -2.6)):       # firs on its back
				q = np.array([np.interp(c_ + a_, s, l[:, 0]), np.interp(c_ + a_, s, l[:, 1])])
				o_ = way[min(int(np.searchsorted(s, c_ + a_)), n - 1)]
				stand[name].append(q + b_ * np.array([np.cos(o_), np.sin(o_)]))
			isle_ = np.maximum(isle_, smooth(3.0, 0.0, np.hypot(np.maximum(np.abs(lane) - 8, 0), np.maximum(np.abs(u_ + 4) - 20, 0))))
		if kind == "ledge":                          # nothing beside it on the lower side: rock, and a long way down
			d = np.clip(dist - w - 2.0, 0, 200)
			under_ = prof - np.where(d < 26, 1.9 * d, 49.4 + 0.45 * (d - 26))
			open_ = smooth(0.0, -0.5, side * np.interp(at, s, upper)) * ends_ * smooth(150, 80, dist) * smooth(1.0, 5.0, flat) * smooth(0.3, 0.0, groomed) * smooth(w + 0.5, w + 3.0, dist)
			for other in drawn:                      # but never the ground from under another run below it
				if other != name and other in P.LAID:
					past = drawn[other][30:]         # (they may leave from the same flat)
					open_ = open_ * smooth(22, 50, along(past, X, Z, 60)[0])
			away_ = np.maximum(top - under_, 0) * open_
			away_ = away_ + (nd.gaussian_filter(away_, 4) - away_) * smooth(w + 10, w + 26, dist)
			top -= away_
			gulf = np.maximum(gulf, open_ * (dist < w + 40))
		# the snow pushed aside lies along both edges, higher outside a bend
		wall = {"blue": 1.3, "red": 1.7, "black": 2.2}[color] * (1 + 0.5 * tight * (np.sign(lane) != np.sign(bow))) * (1 + 0.35 * noise(at, at * 0 + 7, 40, 161))
		top += wall * smooth(w + 0.5, w + 8, dist) * smooth(w + 26, w + 9, dist) * smooth(0.3, 0.0, nd.gaussian_filter(groomed, 1.5)) \
			* smooth(20, 70, at) * smooth(total - 20, total - 70, at) * smooth(2, 14, flat) \
			* (1 - (smooth(0.0, -0.5, side * np.interp(at, s, upper)) if kind == "ledge" else 0.0))
		for t, aside, high, up_, table_, down_, wide_ in kicks:
			shape_ = table(at, [t - up_, high, up_, table_, down_])
			if kind in ("stream", "hamlet"):         # sheer below its edge
				shape_ = np.where(at > t + 0.5, 0.22 * shape_, shape_)
			top += shape_ * smooth(wide_ + 2.4, wide_, np.abs(lane - aside)) * k
		for t, many_ in waves:
			top += ROLLS * np.sin(np.pi * np.clip((at - t) / ROLL, 0, many_)) ** 2 * smooth(w + 3.0, w, dist) * k
		if kind == "stream":                         # the brook winds from side to side, frozen, and shows wherever it falls
			bed_ = lane - w * 0.62 * np.sin(at / 31.0) * smooth(0, 60, at)
			line_i = smooth(4.2, 0.9, np.abs(bed_)) * smooth(-0.45, -0.1, noise(at, at * 0, 58, 171)) * (dist < w + 1)
			for t, aside, *_ in kicks:
				line_i = np.maximum(line_i, smooth(-0.8, 0.4, at - t) * smooth(6.5, 4.5, at - t) * smooth(w * 0.75, w * 0.5, np.abs(lane)))
			line_i = nd.gaussian_filter(line_i, 0.8) * ends_       # a soft edge: the grid is coarser than the brook is wide
			brook = np.maximum(brook, line_i)
			top -= 0.22 * line_i
		groomed = np.maximum(groomed, smooth(w + 1.5, w - 1.0, dist) * smooth(0.25, 0.0, clump))
		if kind == "hamlet":                         # its chalets, shoulder to shoulder on both sides, looking onto the run
			for sd in (-1, 1):
				t = 0.30 * s[-1]
				while t < 0.72 * s[-1]:
					i = int(np.searchsorted(s, t))
					q = l[i] + np.array([np.cos(way[i]), np.sin(way[i])]) * sd * (half + rng.uniform(10.5, 15.0))
					if sample(groomed, [q[0]], [q[1]], P.X0, P.Z0, P.CELL)[0] < 0.1:
						info["chalets"].append([round(float(v), 2) for v in (q[0], q[1], way[i] - sd * np.pi / 2 + rng.uniform(-0.2, 0.2), rng.uniform(0.8, 1.1))])
					t += rng.uniform(21, 34)
		info["pistes"].append({"name": name, "color": color, "half": half, "kind": kind,
			"clumps": [c_ for c_ in CLUMPS if c_ < s[-1] - 150] if kind == "woods" else [c_ for c_, _ in isles], "isles": [c_ for c_, _ in isles],
			"breaks": [round(float(b_[0])) for b_ in breaks.get(name, [])], "line": [[round(float(a), 1), round(float(b), 1)] for a, b in l[::3]]})
		if kind in ("slalom", "giant"):              # gates from side to side of the way straight down
			step, wide_ = (33.0, 3.2) if kind == "slalom" else (52.0, 3.6)
			gates, side_ = ([], 1) if kind == "giant" else ([], -1)
			t = 110.0 if kind == "giant" else 100.0
			while t < s[-1] - 90:
				i = int(np.searchsorted(s, t))
				a = way[i]
				q = l[i] + np.array([np.cos(a), np.sin(a)]) * wide_ * side_ * (1 - 0.7 * smooth(0.004, 0.018, abs(turn[i])))       # the bend is work enough
				if all(abs(t - c_) > 52 for c_, _ in isles):      # a rock leaves the choice of side: no gate just before or behind it
					gates.append([round(float(v), 2) for v in (q[0], q[1], np.sin(a), -np.cos(a))])
					side_ = -side_
				t += step
			info["pistes"][-1]["gates"] = gates
	# the banks of the one lie across the way of the other: evened out
	even = nd.gaussian_filter(top, 4.5)
	k = np.zeros(h.shape)
	for q in meets:
		k = np.maximum(k, smooth(40, 16, np.hypot(X - q[0], Z - q[1])))
	k *= smooth(0, 10, flat)
	top = top * (1 - k) + even * k
	# jumps: each on its own straight, groomed ramp
	for line_, js, half, bend_ in ((P.PARK, P.JUMPS, 9.0, P.BENDS["park"]), (P.LINE, P.LINE_JUMPS, 9.0, P.BENDS["line"]), (P.BIG_AIR, [P.BIG_JUMP], 10.0, P.BENDS["air"])):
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
		if line_ is P.BIG_AIR:              # dead even up to its lip and where they land: any hump before it and they are in the air too soon
			y = np.minimum(hill[1], hill[1] + 7.0 - 0.49 * s)
		if bend_:                           # it runs out onto the flat it ends on, steep until then
			a, b = bend_, s[-1] - 54
			i = int(np.searchsorted(s, a))
			ya, da = y[i], (y[i + 1] - y[i - 1]) / (s[i + 1] - s[i - 1])
			yb = float(hill[-14])
			u = np.clip((s - s[i]) / (b - s[i]), 0, 1)
			w = b - s[i]
			bent = (2 * u ** 3 - 3 * u ** 2 + 1) * ya + (u ** 3 - 2 * u ** 2 + u) * w * da + (3 * u ** 2 - 2 * u ** 3) * yb + (u ** 3 - u ** 2) * w * (-0.30 if line_ is P.BIG_AIR else -0.12)
			y = np.where(np.arange(len(s)) > i, bent, y)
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
	top, groomed = over(top, groomed, info, drawn, X, Z)
	if os.environ.get("STOP"):                   # for `village.py --try`: roads and houses again and again, without the rest
		import pickle
		pickle.dump((top, groomed, info, lake, drawn, meets), open(TMP + "/stop.pickle", "wb"))
		sys.exit()
	top, off_road, stops = settle(top, groomed, info, lake, drawn, meets, X, Z)
	# what stands beside the runs
	print("built")
	built = groomed
	room = nd.distance_transform_edt(groomed < 0.2) * P.CELL
	room = np.minimum(room, np.minimum(flat, 99) * 0.6)
	for x, z in pads:
		room = np.minimum(room, np.maximum(np.hypot(X - x, Z - z) - 46, 0))
	for name, (x, z), turn in P.HUTS:
		room = np.minimum(room, np.maximum(np.hypot(X - x, Z - z) - 26, 0))
	room = np.minimum(room, np.maximum(off_road - 8, 0))
	for d_ in info["decks"]:
		reach_ = max(abs(c_[0]) for c_ in d_["cols"]) + 3
		room = np.minimum(room, np.maximum(along([q[:2] for q in d_["line"]], X, Z, reach_ + 30)[0] - reach_, 0))
	for x, z, r in stops:
		room = np.minimum(room, np.maximum(np.hypot(X - x, Z - z) - r - 4, 0))
	for name, a, b in P.LIFTS + P.DRAGS:
		room = np.minimum(room, np.maximum(along([a, b], X, Z, 30)[0] - 5, 0))
	room = np.minimum(room, np.maximum((np.hypot((X - vx) / 1.3, Z - vz) - vr) * 0.5, 0))
	# none where another run comes through the hamlet
	info["chalets"] = [c for c in info["chalets"] if not any(min(np.hypot(q[0] - c[0], q[1] - c[1]) for q in p["line"]) < p["half"] + 3.6 * c[3] + 3.5
		for p in info["pistes"] if p["kind"] != "hamlet")]
	for x, z, _, w_, _, d__, _ in info["houses"]:
		room = np.minimum(room, np.maximum(np.hypot(X - x, Z - z) - np.hypot(w_, d__) * 0.5 - 3, 0))
	for x, z, *_ in info["chalets"]:
		room = np.minimum(room, np.maximum(np.hypot(X - x, Z - z) - 9, 0))
	room = np.minimum(room, np.maximum((np.hypot((X - hx) / 1.5, Z - hz_) - hr) * 0.5, 0))
	room = np.where(lake > 0, 0, room)
	lake = np.maximum(lake, 0.94 * brook)
	info["areas"], crack, area = [], np.zeros(h.shape), {}
	for name, kind, l, reach in P.AREAS:
		info["areas"].append({"name": name, "kind": kind, "line": l, "reach": reach})
		far_ = along(l, X, Z, reach + 60)[0]
		area[kind] = np.maximum(area.get(kind, 0.0), smooth(reach + 20, reach - 40, far_))
	guards, rows, info["nets"] = [], [], []
	line_ = 150 + 55 * fbm(X, Z, 420, 121, 2)              # the tree line
	def tree_line(x, z):                         # how far under it a place lies (m)
		return sample(line_ - top, x, z, P.X0, P.Z0, P.CELL)
	for p in info["pistes"]:
		l = np.array(p["line"])
		s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(l, axis=0).T))])
		# at the inside of every bend something stands close to the edge: trees, as far up as they grow. They hide
		# what comes after, and whoever cuts the bend meets them
		way = np.unwrap(np.arctan2(np.gradient(l[:, 0]), -np.gradient(l[:, 1])))
		turn = np.gradient(way, s)
		for i in np.flatnonzero((np.abs(turn) > 0.011) & (np.abs(turn) >= nd.maximum_filter1d(np.abs(turn), 5) - 1e-9)):
			for k in range(int(rng.integers(5, 9))):
				j = int(np.clip(i + rng.integers(-2, 3), 0, len(l) - 1))
				in_ = np.array([np.cos(way[j]), np.sin(way[j])]) * np.sign(turn[i])
				at = l[j] + in_ * (p["half"] * 1.3 + rng.uniform(1.0, 13.0)) + rng.uniform(-3, 3, 2)
				if float(sample(room, [at[0]], [at[1]], P.X0, P.Z0, P.CELL)[0]) > 2.0:
					guards.append((at[0], at[1], rng.random()))
			# and on the harder runs a net on poles outside it, with trees behind where they grow: who misses the bend is down (Guillaume,
			# 2026-12-28: "si tu rates ton virage, tu te plantes"). No loose rocks anywhere (Guillaume, same day: "I want the
			# rocks to go away"). Beside a precipice there is nothing: over the edge is down too
			if p["color"] == "blue":
				continue
			net = []
			for t in np.arange(-10.0, 47.0, 3.0):
				j = int(np.clip(i + round(t / 12), 0, len(l) - 2))
				a = (l[j + 1] - l[j]) / np.hypot(*(l[j + 1] - l[j]))
				at = l[j] + a * (t - 12 * round(t / 12)) - np.array([np.cos(way[j]), np.sin(way[j])]) * np.sign(turn[i]) * (p["half"] * (1 + WIDER[p["color"]]) + 1.6)
				here = [[at[0]], [at[1]], P.X0, P.Z0, P.CELL]
				if sample(room, *here)[0] > 0.5 and sample(gulf, *here)[0] < 0.4:
					net.append([round(float(v), 2) for v in at])
				elif len(net) > 2:
					break
				else:
					net = []
			if len(net) > 2:
				info["nets"].append(net)
			if p["kind"] == "cross":                 # four abreast: whoever is pushed wide has room
				continue
			for t in np.arange(-8.0, 44.0, 2.5):
				j = int(np.clip(i + round(t / 12), 0, len(l) - 2))
				a = (l[j + 1] - l[j]) / np.hypot(*(l[j + 1] - l[j]))
				on = l[j] + a * (t - 12 * round(t / 12))
				out_ = -np.array([np.cos(way[j]), np.sin(way[j])]) * np.sign(turn[i])
				for row in (1,):
					at = on + out_ * (p["half"] * (1 + WIDER[p["color"]]) + 2.0 + 2.8 * row + rng.uniform(-0.3, 0.6)) + a * 1.5 * row
					if float(sample(room, [at[0]], [at[1]], P.X0, P.Z0, P.CELL)[0]) > 0.6:
						rows.append((at[0], at[1], row))
				if p["color"] == "black":            # and behind the gaps of that row a second one: nobody slips through there
					at = on + out_ * (p["half"] * (1 + WIDER[p["color"]]) + 8.0) + a * 1.2
					if float(sample(room, [at[0]], [at[1]], P.X0, P.Z0, P.CELL)[0]) > 0.6:
						rows.append((at[0], at[1], 2))
	# and in the run itself, one in the middle of every quick bend: a tree, a small one where they hardly grow. Straight on
	# is into it
	islands = []
	for name, l in stand.items():
		woods = next(p[4] for p in P.PISTES if p[0] == name) == "woods" or any(p["name"] == name and p["isles"] for p in info["pistes"])
		for x, z in l:
			q = drawn[name] - (x, z)                 # never so close to the way round it that a loose line meets it
			d = np.hypot(*q.T)
			k = d.argmin()
			if 0.5 < d[k] < 7.6 and not woods:
				x, z = drawn[name][k] - q[k] / d[k] * 7.6
			others = min(np.hypot(*(drawn[o] - (x, z)).T).min() for o in drawn if o != name)
			lift = min(float(along([a, b], np.array([[x]]), np.array([[z]]), 30)[0][0, 0]) for _, a, b in P.LIFTS + P.DRAGS)
			if others > 26 and lift > 7 and float(sample(np.minimum(flat, 99), [x], [z], P.X0, P.Z0, P.CELL)[0]) > 24 \
					and float(sample(area["ice"], [x], [z], P.X0, P.Z0, P.CELL)[0]) < 0.5:
				islands.append((x, z))
	islands, rows = np.array(islands), np.array(rows)
	print("standing in the runs", len(islands), "outside their bends", len(rows))
	# the glacier: crevasses across the slope, open here and closed there, and towers of ice
	u = (X * 0.35 - Z * 0.94) + 26 * noise(X, Z, 90, 141)
	open_ = smooth(0.05, 0.4, noise(X, Z, 60, 143)) * area["ice"] * smooth(5, 12, room)
	crack = smooth(0.80, 0.97, np.cos(u * 2 * np.pi / 31.0)) * open_
	top -= 4.2 * crack
	# where the cornices and the bands of rock have come to lie, for whoever hangs the snow over them
	info["edges"] = []
	for what, name, line in lips:
		on_ = []
		for x, z, a_, b_, lane_ in line:
			t = np.arange(-9, 9.1, 0.5)              # up the hill to down it: its lip is the top of the steepest metres
			h_ = sample(top, x + a_ * t, z + b_ * t, P.X0, P.Z0, P.CELL)
			fall_ = h_[:-4] - h_[4:]
			j = int(fall_.argmax())
			if fall_[j] > 1.7 and sample(groomed, [x], [z], P.X0, P.Z0, P.CELL)[0] < 0.1:
				while j > 0 and h_[j] - h_[j + 1] > 0.55:
					j -= 1
				on_.append([round(float(v), 2) for v in (x + a_ * t[j], z + b_ * t[j], a_, b_, fall_.max())])
			else:
				if len(on_) > 3:
					info["edges"].append({"kind": what, "run": name, "line": on_})
				on_ = []
		if len(on_) > 3:
			info["edges"].append({"kind": what, "run": name, "line": on_})
	print("edges", [(e_["kind"], e_["run"], len(e_["line"])) for e_ in info["edges"]])
	# the couloir: a rib of rock on either side of the run, broken by gaps
	for p in info["pistes"]:
		if p["name"] == "Le Couloir":
			dist, at, total, side = along(np.array(p["line"]), X, Z, 90)
			for sd in (-1, 1):
				high = 8 + 13 * smooth(-0.35, 0.35, noise(at, at * 0 + sd * 50, 70, 151)) + 3.0 * noise(X, Z, 13, 153)
				high *= smooth(-0.62, -0.38, noise(at, at * 0 + sd * 90, 95, 155)) * area["gorge"]
				edge_ = p["half"] + 7 + 5 * noise(at, at * 0 + sd * 20, 40, 157)
				top += high * smooth(edge_, edge_ + 9, dist) * smooth(edge_ + 62, edge_ + 14, dist) * (side == sd) * smooth(4, 10, room)

	# a knob of rock by itself on an even slope looks like a boulder somebody left there: gone, back into the hill. Rock
	# belongs to the mountain's own faces (Guillaume, 2026-12-28)
	kept = smooth(6, 14, off_road)               # but no road bed is blurred, nor a place that was made level
	for x, z, r in stops:
		kept = np.minimum(kept, smooth(r + 1, r + 7, np.hypot(X - x, Z - z)))
	for again in range(2):
		gz, gx = np.gradient(top, P.CELL)
		steep = np.hypot(gx, gz)
		rock = (np.maximum(smooth(0.55, 0.12, depth) * smooth(0.55, 0.85, steep), smooth(1.02, 1.36, steep)) > 0.35) & (built < 0.5)
		lab, n = nd.label(nd.binary_dilation(rock, iterations=2))
		each = np.arange(1, n + 1)
		size = nd.sum(rock, lab, each) * P.CELL ** 2
		hill = nd.mean(nd.gaussian_filter(steep, 10), lab, each)
		rock &= (bands_ > 16) & (isle_ < 0.1)
		alone = np.isin(lab, each[(size < 1100) & (hill < 0.68)])
		k = nd.gaussian_filter(nd.binary_dilation(alone, iterations=5).astype(float), 3) * smooth(0.6, 0.0, nd.gaussian_filter(built, 2)) * kept
		top = top * (1 - k) + nd.gaussian_filter(top, 9) * k
		depth = np.maximum(depth, 1.2 * smooth(0.3, 0.8, k))
		print("knobs of rock smoothed", int(((size < 1100) & (hill < 0.68)).sum()))

	# --- what the ground is
	gz, gx = np.gradient(top, P.CELL)
	steep = np.hypot(gx, gz)
	bare = np.clip(smooth(0.55, 0.12, depth), 0, 1) * smooth(0.55, 0.85, steep)
	bare = np.maximum(bare, smooth(1.02, 1.36, steep + 0.18 * noise(X, Z, 6, 111)))
	bare = np.maximum(bare, smooth(9, 5, bands_) * smooth(0.75, 1.1, steep))
	bare *= smooth(5, 14, edges_)                # a cornice is snow, however steep
	bare *= smooth(0.5, 0.0, built) * (1 - lake)
	bare = np.maximum(bare, isle_ * smooth(0.7, 1.0, steep))
	bare *= 1 - smooth(0.0, 0.15, nd.gaussian_filter(crack, 2.5))        # a crevasse is ice, not rock
	# the day's first metres, from the top of the summit lift to the first run, are on snow
	bare *= smooth(34, 58, np.hypot(X + 380, Z - 1200)) * smooth(2, 16, flat)
	powder = smooth(0.2, 1.6, depth) * smooth(0.95, 0.6, steep) * (0.55 + 0.45 * smooth(-0.1, 0.5, lee))
	powder = np.maximum(powder, smooth(46, 24, loaded_) * smooth(1.0, 0.7, steep))      # the wind's load below a cornice
	powder = np.maximum(powder, lee_ * smooth(1.1, 0.8, steep))
	bare *= 1 - 0.9 * np.maximum(crest_, lee_)   # the ridges are snow to the top
	icy = near_ridge * alt * smooth(0.15, -0.25, lee)
	icy = np.maximum(icy, crest_ * smooth(-0.55, -0.05, noise(X + 0.4 * Z, Z * 0.3, 9, 227)))
	icy = np.maximum(icy, np.maximum(area["ice"] * 0.55 * smooth(3, 14, room), crack) * smooth(-0.35, 0.2, noise(X, Z, 34, 145) + crack))
	powder = np.clip(powder * (1 - 0.8 * icy), 0, 1) * (1 - groomed) * (1 - lake)

	# --- trees: larch and spruce in woods, thinner with height, none where people pass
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
	wood *= smooth(6, 26, flat) * smooth(8, 18, np.minimum(edges_, bands_)) * smooth(0.3, 0.0, isle_)
	for x, z in pads:
		wood *= smooth(34, 60, np.hypot(X - x, Z - z))
	huts_clear = np.ones(h.shape)
	for name, (x, z), turn in P.HUTS:
		huts_clear *= smooth(16, 26, np.hypot(X - x, Z - z))
		wood *= smooth(20, 34, np.hypot(X - x, Z - z))
	wood *= smooth(6, 12, off_road)
	for d_ in info["decks"]:
		reach_ = max(abs(c_[0]) for c_ in d_["cols"])
		wood *= smooth(reach_ + 1, reach_ + 6, along([q[:2] for q in d_["line"]], X, Z, reach_ + 8)[0])
	for x, z, r in stops:
		huts_clear *= smooth(r, r + 8, np.hypot(X - x, Z - z))
		wood *= smooth(r + 1, r + 7, np.hypot(X - x, Z - z))
	for x, z, _, w_, _, d__, _ in info["houses"]:
		wood *= smooth(np.hypot(w_, d__) * 0.5 + 1.5, np.hypot(w_, d__) * 0.5 + 6, np.hypot(X - x, Z - z))
	for x, z, *_ in info["chalets"]:
		wood *= smooth(8, 14, np.hypot(X - x, Z - z))
	for x, z in clumps:                          # only the clump's own trees between the two ways
		wood *= smooth(18, 30, np.hypot(X - x, (Z - z) * 0.6))
	wood *= smooth(1.0, 1.5, np.hypot((X - vx) / 1.3, Z - vz) / vr) * smooth(1.0, 1.5, np.hypot((X - hx) / 1.5, Z - hz_) / hr)
	wood *= smooth(0.10, 0.0, nd.maximum_filter(lake, 3))      # none on the ice, nor in a brook
	trees = []
	cell = 5.2
	gxs, gzs = np.meshgrid(np.arange(P.X0 + 8, P.X0 + P.NX * P.CELL - 8, cell), np.arange(P.Z0 + 8, P.Z0 + P.NZ * P.CELL - 8, cell))
	tx = gxs.ravel() + rng.uniform(-2.2, 2.2, gxs.size)
	tz = gzs.ravel() + rng.uniform(-2.2, 2.2, gxs.size)
	keep = rng.random(tx.size) < sample(wood, tx, tz, P.X0, P.Z0, P.CELL) ** 1.3 * 0.72
	tx, tz = tx[keep], tz[keep]
	guards = np.array(guards)
	low_ = tree_line(guards[:, 0], guards[:, 1]) > -40
	small = ~(tree_line(islands[:, 0], islands[:, 1]) > 0)
	young = np.concatenate([np.ones(tx.size), np.ones(low_.sum()), np.where(small, 0.62, 1.0), np.ones(len(rows))])
	tx, tz = np.concatenate([tx, guards[low_, 0], islands[:, 0], rows[:, 0]]), np.concatenate([tz, guards[low_, 1], islands[:, 1], rows[:, 1]])
	ty = sample(top, tx, tz, P.X0, P.Z0, P.CELL)
	high = smooth(-500, 170, ty)
	tall = (13.5 - 7.0 * high) * rng.uniform(0.62, 1.25, tx.size) * young
	print("trees", tx.size)
	from thin import thin
	tx, tz, tall = thin(np.stack([tx, tz, tall], 1), info["pistes"]).T
	# --- light
	flat_ = np.hypot(SUN[0], SUN[2])
	sun = sun_seen(top.astype(np.float64), P.CELL, SUN[0] / flat_, SUN[2] / flat_, SUN[1] / flat_, 0.05)
	woody = nd.gaussian_filter(np.histogram2d(tz, tx, [np.append(Z[:, 0], Z[-1, 0] + P.CELL) - 1, np.append(X[0], X[0, -1] + P.CELL) - 1])[0], 2.0) * 9
	albedo = 0.86 * (1 - 0.68 * np.clip(bare, 0, 1)) * (1 - 0.72 * np.clip(woody, 0, 1)) * (1 - 0.4 * lake)
	bounce, sky = all_light(top.astype(np.float64), P.CELL, sun * (1 - 0.6 * np.clip(woody, 0, 1)), albedo)
	sky *= 1 - 0.45 * np.clip(woody, 0, 1)          # the woods are dark at their feet
	bounce *= 1 - 0.35 * np.clip(woody, 0, 1)
	# the sun's shadows once more at 1 m, with the trees and the houses
	x1, z1 = grid(P.X0, P.Z0, 1.0, P.NX * 2, P.NZ * 2)
	fine = sample(top, x1, z1, P.X0, P.Z0, P.CELL).astype(np.float32)
	crown = np.zeros(fine.shape, np.float32)
	for x, z, t in zip(tx, tz, tall):            # a cone, a little ragged
		i, j, n = int(round(x - P.X0)), int(round(z - P.Z0)), int(t * 0.2) + 2
		w = np.s_[max(j - n, 0):j + n + 1, max(i - n, 0):i + n + 1]
		d = np.hypot(x1[w] - x, z1[w] - z) / (t * 0.19 + 0.25)
		crown[w] = np.maximum(crown[w], t * np.clip(1.0 - d * 0.92, 0, 1) * (d < 1.0))
	for x, z, turn, size_, tall_ in [(*c, 7.4) for c in info["chalets"]] + [(x, z, t, 1.5, 9.0) for _, (x, z), t in P.HUTS] + [(h_["at"][0] - 5.6 * np.sin(h_["turn"]), h_["at"][1] + 5.6 * np.cos(h_["turn"]), h_["turn"], 0.75, 5.4) for h_ in info["huts"] if h_.get("small")]:
		i, j = int(round(x - P.X0)), int(round(z - P.Z0))
		w = np.s_[max(j - 12, 0):j + 13, max(i - 12, 0):i + 13]
		u, v = (x1[w] - x) * np.cos(turn) + (z1[w] - z) * np.sin(turn), (x1[w] - x) * np.sin(turn) - (z1[w] - z) * np.cos(turn)
		crown[w] = np.where((np.abs(u) < 4.8 * size_) & (np.abs(v) < 5.4 * size_), np.maximum(crown[w], (tall_ - 0.55 * np.abs(u)) * size_ ** 0.5), crown[w])
	shade = tree_shade(fine, crown, SUN[0] / flat_, SUN[2] / flat_, SUN[1] / flat_, 60)
	shadow = smooth(0.12, 0.88, sample(nd.gaussian_filter(sun, 1.1), x1, z1, P.X0, P.Z0, P.CELL, 1)) * (0.06 + 0.94 * shade)
	print("light")

	# --- the far country: 32 m, with this mountain's real shape inside
	fy = far_shape(big, top, bx, bz)

	save(top, gx, gz, bounce, sky, shadow, bare, powder, groomed, icy, lake, wood, tx, tz, tall, fy, info, sun)


def webp(name, a):
	Image.fromarray(a).save(os.path.join(OUT, name), "WEBP", lossless=True, quality=100, method=1 if "--fast" in sys.argv else 6, exact=True)


def bounds(top, out):
	"""Of every 32 m block its lowest and highest, to know what the camera can see."""
	n = int(32 / P.CELL)
	pad = np.pad(top, ((0, 1), (0, 1)), mode="edge")
	lo = np.stack([np.stack([[f(pad[j:j + n + 1, i:i + n + 1]) for f in (np.min, np.max)] for i in range(0, P.NX, n)]) for j in range(0, P.NZ, n)])
	lo.astype("<f4").tofile(os.path.join(out, "bounds.bin"))


def far_shape(big, top, bx, bz):
	"""The country all round, roughened and washed by water, with the mountain itself in its middle."""
	rough = (ridged(bx + 200 * fbm(bx, bz, 1500, 3), bz, 1700, 21) - 0.45) * 330 + (ridged(bx, bz, 520, 23, 3) - 0.45) * 60
	d_in = np.maximum(np.maximum(P.X0 - bx, bx - (P.X0 + P.NX * P.CELL)), np.maximum(P.Z0 - bz, bz - (P.Z0 + P.NZ * P.CELL)))
	away = smooth(40, 900, d_in)
	valley = smooth(-560, -300, big)
	mine = sample(nd.gaussian_filter(top, 5), bx, bz, P.X0, P.Z0, P.CELL)
	far = nd.gaussian_filter(big, 0.8) + rough * away * (0.08 + 0.92 * valley)
	edge = smooth(320, 0, np.maximum(d_in, 0))
	far = far * (1 - edge) + (mine + (far - far)) * edge
	fy = far.astype(np.float64).copy()
	erode(fy, 60000, 5, 2, 0.3, away)
	return fy


def far_look(fy):
	"""What the mountains all round look like, a picture of 16 m a point laid over their coarse shape: the sun and the sky on them, rock and
	forest. Buttresses, gullies, the clearings and slides in the woods are only in the picture: from every run that goes
	south one looks at them, and a face of one colour is a wall of fog."""
	cell = FARC / 2
	n_ = FARN * 2
	h = nd.zoom(np.pad(fy, 1, mode="edge"), 2, order=1)
	h = nd.gaussian_filter(nd.map_coordinates(fy, np.meshgrid((np.arange(n_) - 0.5) / 2, (np.arange(n_) - 0.5) / 2, indexing="ij"), order=3, mode="nearest"), 0.7)
	x, z = np.meshgrid(FAR0[0] + (np.arange(n_) - 0.5) * cell, FAR0[1] + (np.arange(n_) - 0.5) * cell)
	gz, gx = np.gradient(nd.gaussian_filter(h, 5), cell)
	steep = np.hypot(gx, gz)
	# ribs and gullies run down the fall line: noise long that way and short across it
	a = np.arctan2(gz, gx)
	ribs = np.zeros(h.shape)
	for k in range(8):                            # eight ways of it, each where the hill falls about that way
		b_ = k * np.pi / 8
		much = np.clip(np.cos(2 * (a - b_)), 0, 1) ** 4
		u, v = x * np.cos(b_) + z * np.sin(b_), -x * np.sin(b_) + z * np.cos(b_)
		ribs += much * (0.6 * ridged(u / 3.4 + 40 * noise(x, z, 300, 171), v, 210, 173 + k, 3) + 0.4 * ridged(u / 2.6, v, 95, 183 + k, 2) - 0.42)
	peak = smooth(-480, 200, h)
	h += ribs * (26 + 74 * peak) * smooth(0.10, 0.5, steep) + (ridged(x, z, 420, 175, 4) - 0.45) * 60 * peak
	gz, gx = np.gradient(h, cell)
	steep_ = np.hypot(gx, gz)
	flat_ = np.hypot(SUN[0], SUN[2])
	seen = sun_seen(h, cell, SUN[0] / flat_, SUN[2] / flat_, SUN[1] / flat_, 0.08)
	n = 1 / np.sqrt(1 + gx ** 2 + gz ** 2)
	band = 0.5 + 0.5 * np.sin((h + 0.25 * x) * 2 * np.pi / 115.0 + 2.5 * noise(x, z, 260, 177))      # beds of rock
	bare = steep + 0.55 * np.clip(ribs, -0.2, 0.5) + 0.20 * band + 0.16 * noise(x, z, 45, 155) - 0.25 * smooth(-100, -520, h)
	rock = smooth(*np.quantile(bare[h > -300], (0.85, 0.95)), bare)      # a tenth of the high faces: it is winter
	line = 165 + 90 * fbm(x, z, 700, 151, 3) + 150 * ribs                 # the forest climbs the ribs, slides keep the gullies open
	below = smooth(line + 60, line - 60, h)
	wood = smooth(line, line - 90, h) * (1 - (1 - smooth(-0.34, -0.10, ribs + 0.35 * fbm(x, z, 240, 153, 3))) * smooth(line - 260, line - 90, h)) * smooth(1.25, 0.95, steep) * smooth(0.06, 0.16, steep)
	wood = nd.gaussian_filter(wood, 1.2) * (0.74 + 0.40 * noise(x, z, 34, 157))
	rock *= 1 - 0.9 * below              # trees stand on what is steep lower down: no patches of rock with a rim of snow in the woods
	wood *= 1 - 0.8 * rock
	half = lambda q: q.reshape(FARN, 2, FARN, 2).mean((1, 3))
	seen_ = half(seen)
	bounce, sky = all_light(half(h), FARC, seen_, 0.8 * (1 - 0.6 * half(rock)) * (1 - 0.7 * half(wood)))
	big_ = lambda q: nd.zoom(q, 2, order=1)
	lit = np.clip(((-gx * SUN[0] + SUN[1] - gz * SUN[2]) * n + 0.06) / 1.06, 0, 1) * seen + big_(bounce)
	hollow = smooth(-0.35, 0.25, ribs)             # less sky in a gully
	b = lambda q: np.clip(np.round(q * 63) * 255 / 63, 0, 255).astype(np.uint8)      # 64 steps: the file stays small
	webp("far_light.bin", np.stack([b(lit * 0.8), b(big_(sky) * 0.8 * (0.72 + 0.28 * hollow)), b(rock), b(np.clip(wood, 0, 1))], 2))


def save(top, gx, gz, bounce, sky, shadow, bare, powder, groomed, icy, lake, wood, tx, tz, tall, fy, info, sun):
	low = float(np.floor(top.min())) - 2
	q = np.round((top - low) * 256).astype(np.uint32)      # 4 mm steps in 24 bits
	webp("height.bin", np.stack([q & 255, (q >> 8) & 255, q >> 16], 2).astype(np.uint8))
	b = lambda a: np.clip(np.round(a * 255), 0, 255).astype(np.uint8)
	enc = lambda g: b(g / (1 + np.abs(g)) * 0.5 + 0.5)
	webp("light.bin", np.stack([enc(gx), enc(gz), b(bounce * 4), b(sky * 0.8)], 2))
	webp("sun.bin", (np.clip(np.round(shadow * 24), 0, 24) * 255 / 24).round().astype(np.uint8))      # 1 m; few steps, the picture blends them
	webp("ground.bin", np.stack([b(bare), b(powder), b(groomed), b(np.maximum(icy * 0.8, lake))], 2))
	bounds(top, OUT)
	np.stack([tx, tz, tall], 1).astype("<f4").tofile(os.path.join(OUT, "things.bin"))
	q = np.round((fy + 1000) * 16).astype(int)
	np.stack([q & 255, q >> 8, q * 0], 2).astype(np.uint8).tofile(os.path.join(OUT, "far.bin"))
	far_look(fy)
	info.update({"x0": P.X0, "z0": P.Z0, "cell": P.CELL, "nx": P.NX, "nz": P.NZ, "low": low, "trees": int(tx.size),
		"far": {"x0": FAR0[0], "z0": FAR0[1], "n": FARN, "cell": FARC},
		"lifts": [{"name": n, "bottom": [a[0], a[1]], "top": [b_[0], b_[1]], **({"cabin": True} if n in P.CABINS else {})} for n, a, b_ in P.LIFTS]
			+ [{"name": n, "bottom": list(a), "top": list(b_), "drag": True} for n, a, b_ in P.DRAGS],
		"village": list(P.VILLAGE), "hamlet": list(P.HAMLET), "park": {"line": P.PARK, "jumps": P.JUMPS}, "line": {"line": P.LINE, "jumps": P.LINE_JUMPS}, "big_air": {"line": P.BIG_AIR, "jump": P.BIG_JUMP},
		"lake": list(P.LAKE), "summit": list(P.SUMMIT), "sun": [float(v) for v in SUN]})
	json.dump(info, open(os.path.join(OUT, "mountain.json"), "w"), ensure_ascii=False, separators=(",", ":"))
	np.savez(TMP + "/out.npz", top=top, sun=sun, sky=sky, bare=bare, powder=powder, groomed=groomed, wood=wood, tx=tx, tz=tz)
	for f in sorted(os.listdir(OUT)):
		print(f, os.path.getsize(os.path.join(OUT, f)))


if __name__ == "__main__":
	main()
	import paint
	paint.paint()
