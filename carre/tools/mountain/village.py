"""The village and Les Praz (Guillaume, 2026-12-30: "The village is too far away from the bottom of the slopes", "Bring the village with a
few roads. Nothing fancy, but just something to reach the houses at least"): streets between the runs' ends, joined to the valley
roads, and houses along both sides of them. Snow stays open where a run comes in and from each run to the lifts beside it."""
import numpy as np
import scipy.ndimage as nd
import plan as P

ROAD = 3.4
STEEP = 0.16                                     # the most a street climbs, but for where it joins another


def _along(l, x, z):
	"""How far (x, z) is from a line."""
	l = np.asarray(l, float)[:, :2]
	a, b = l[:-1], l[1:]
	u = np.clip(((x - a[:, 0]) * (b - a)[:, 0] + (z - a[:, 1]) * (b - a)[:, 1]) / np.maximum(((b - a) ** 2).sum(1), 1e-6), 0, 1)
	return float(np.hypot(x - a[:, 0] - u * (b - a)[:, 0], z - a[:, 1] - u * (b - a)[:, 1]).min())


def _even(l, step=3.0):
	"""The same line in steps of 3 m, whatever else its points have."""
	l = np.asarray(l, float)
	s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(l[:, :2], axis=0).T))])
	l, s = l[np.concatenate([[True], np.diff(s) > 1e-6])], np.unique(s)
	t = np.linspace(0, s[-1], int(round(s[-1] / step)) + 1)
	return np.stack([np.interp(t, s, l[:, c]) for c in range(l.shape[1])], 1)


def streets(info, height):
	"""Joins the valley roads through the village, and lays the streets (info.streets). Each [x, z, y, 0]."""
	soft = lambda l: nd.gaussian_filter1d(height(l[:, 0], l[:, 1]), 4, mode="nearest")
	def lay(by):
		l = _even(P._curve([tuple(q) for q in by], 6))
		return np.column_stack([l, soft(l), np.zeros(len(l))])
	roads = {r["name"]: r for r in info["roads"]}
	new = []
	for a, b, by, skip in P.THROUGH:
		one, two = np.array(roads[a]["line"], float), np.array(roads[b]["line"], float)
		if np.hypot(*(two[-1, :2] - by[-1])) < np.hypot(*(two[0, :2] - by[-1])):
			two = two[::-1]
		two = two[int(skip / 3.0):]              # (the end of it that would make a sharp corner)
		mid = lay([one[-6, :2], one[-1, :2]] + list(by) + [two[0, :2], two[5, :2]])
		n = int((np.hypot(mid[:, 0] - one[-1, 0], mid[:, 1] - one[-1, 1])).argmin())
		m = int((np.hypot(mid[:, 0] - two[0, 0], mid[:, 1] - two[0, 1])).argmin())
		mid = mid[n + 1:m]
		new.append(mid)
		l = _even(np.concatenate([one, mid, two]))
		j = np.hypot(l[:, 0] - one[-1, 0], l[:, 1] - one[-1, 1]).argmin(), np.hypot(l[:, 0] - two[0, 0], l[:, 1] - two[0, 1]).argmin()
		for k in j:                              # even where they join
			w = np.exp(-((np.arange(len(l)) - k) / 6.0) ** 2)
			l[:, 2] = l[:, 2] * (1 - w) + nd.gaussian_filter1d(l[:, 2], 5, mode="nearest") * w
		l[:, 3] = np.round(l[:, 3])
		roads[a]["line"] = [[round(float(v), 2) for v in q[:3]] + [int(q[3])] for q in l]
		info["roads"].remove(roads[b])
	info["streets"], laid = [], [np.array(q["line"], float) for q in info["roads"]]
	for by in P.STREETS:                         # no steeper than a car gets up in winter, and even with what they start from or come to
		l = lay(by)
		s = np.arange(len(l)) * 3.0
		away = STEEP * np.abs(s[:, None] - s)
		l[:, 2] = 0.5 * ((l[:, 2] + away).min(1) + (l[:, 2] - away).max(1))
		for end, far in ((0, s), (len(l) - 1, s[::-1])):
			d = [np.hypot(*(q[:, :2] - l[end, :2]).T) for q in laid]
			k = int(np.argmin([v.min() for v in d]))
			if d[k].min() < 6:
				off = laid[k][d[k].argmin(), 2] - l[end, 2]
				l[:, 2] += off * np.clip(1 - far / min(max(abs(off) / 0.08, 20.0), s[-1]), 0, 1)
		laid.append(l)
		info["streets"].append([[round(float(v), 2) for v in q[:3]] + [0] for q in l])
	for name in P.UP:                            # from the nearest street or other road up
		l = np.array(roads[name]["line"], float)
		all_ = np.concatenate([np.array(q, float) for q in info["streets"]] + [np.array(q["line"], float) for q in info["roads"] if q["name"] != name])
		at = all_[np.hypot(all_[:, 0] - l[0, 0], all_[:, 1] - l[0, 1]).argmin()]
		l = _even(np.concatenate([[at], l[2:]]))
		l[:, 3] = np.round(l[:, 3])
		m = max(12, int(abs(l[24, 2] - at[2]) / 0.17 / 3.0) + 2)      # up from the street no steeper than the rest of it
		while abs(l[m, 2] - at[2]) / (m * 3.0) > 0.18 and m < 60 and not l[m + 1, 3]:
			m += 1
		l[:m + 1, 2] = np.linspace(at[2], l[m, 2], m + 1)
		roads[name]["line"] = [[round(float(v), 2) for v in q[:3]] + [int(q[3])] for q in l]
		new.append(l[:m + 4])
	return new + [np.array(l, float) for l in info["streets"]]


def houses(info, height, taken):
	"""info.houses: [x, z, turn, wide, high, deep, what]: 0 a chalet, 1 a big one with flats, 2 the church.
	`taken(x, z, r)`: is there a run, or anything else that stands or is stood on, that near?"""
	rng = np.random.default_rng(12)
	ways = [np.array(r["line"], float) for r in info["roads"]] + [np.array(l, float) for l in info["streets"]]
	keep = []                                    # lines nobody builds on, and how near them
	ends = [(np.array(p["line"], float)[:, :2], p["half"]) for p in info["pistes"]]
	feet = [np.array(q, float) for _, q, _t in P.LIFTS + P.DRAGS]
	for l, half in ends:
		to = l[-1] - l[-8]
		to /= np.hypot(*to)
		keep.append(([l[-1], l[-1] + to * 62], 13.0))     # it runs out straight ahead ...
		for f in sorted(feet, key=lambda f: np.hypot(*(f - l[-1])))[:2]:
			if np.hypot(*(f - l[-1])) < 190:
				keep.append(([l[-1], f], 9.0))        # ... or over to a lift
	for _, a, b in P.LIFTS + P.DRAGS:
		keep.append(([a, b], 11.0))
	out = []
	def fits(x, z, w, d, turn, front):
		r = np.hypot(w, d) * 0.5
		if any(np.hypot(x - q[0], z - q[1]) < r + np.hypot(q[3], q[5]) * 0.5 + 2.5 for q in out):
			return False
		if any(_along(l, x, z) < r + far for l, far in keep) or any(np.hypot(*(f - (x, z))) < 27 + r for f in feet):
			return False
		c, s = np.cos(turn), np.sin(turn)
		for a in (-0.5, 0, 0.5):                 # its corners off every street
			for b in (-0.5, 0, 0.5):
				q = x + c * w * a + s * d * b, z - s * w * a + c * d * b
				if any(_along(l, *q) < ROAD + 1.6 for l in ways):
					return False
		y = height(np.array([x - r, x + r, x, x]), np.array([z, z, z - r, z + r]))
		return y.max() - y.min() < 0.46 * 2 * r and not taken(x, z, r)
	for x, z, turn in P.CHURCH:
		out.append([x, z, turn, 9.0, 7.0, 24.0, 2])
	for near, most in P.TOWNS:
		n = 0
		for l in sorted(ways, key=lambda l: _along(l, *near[:2])):
			s = 6.0
			side_ = [s, s + 5]
			while min(side_) < (len(l) - 3) * 3.0:
				k = int(np.argmin(side_))
				i = int(side_[k] / 3.0)
				p, q = l[i, :2], l[min(i + 2, len(l) - 1), :2] - l[max(i - 2, 0), :2]
				q /= np.hypot(*q) + 1e-9
				inside = np.hypot((p[0] - near[0]) / near[2], (p[1] - near[1]) / near[3])
				sd = (-1, 1)[k]
				side_[k] += 3.0
				if inside > 1 or n >= most or l[i, 3] or rng.random() < 0.12:
					continue
				big = rng.random() < near[4] * (1.2 - inside)
				w, h, d = ((rng.uniform(13, 17), rng.uniform(9.5, 12), rng.uniform(12, 14)) if big else (rng.uniform(7.4, 10.5), rng.uniform(5.0, 6.8), rng.uniform(8.5, 12)))
				out_ = np.array([-q[1], q[0]]) * sd
				at = p + out_ * (ROAD + rng.uniform(2.6, 5.5) + d * 0.5)
				turn = float(np.arctan2(-out_[0], -out_[1]) + rng.normal(0, 0.05))        # its front to the street
				if rng.random() < 0.3 and not big:
					turn += np.pi / 2
				if fits(*at, w, d, turn, True):
					out.append([*at, turn, w, h, d, int(big)])
					n += 1
					side_[k] += w * 0.5 + rng.uniform(1, 9)
		print("houses", n, "round", near[:2])
	info["houses"] = [[round(float(v), 2) for v in q[:6]] + [int(q[6])] for q in out]


if __name__ == "__main__":                       # a look at it without baking: village.py <game> <out.json>
	import json, sys
	from PIL import Image
	d = sys.argv[1] + "/assets/mountain/"
	info = json.load(open(d + "mountain.json"))
	pic = lambda n: np.array(Image.open(d + n)).astype(float)
	h = pic("height.bin")[:, :, :3] @ [1 / 256, 1, 256] + info["low"]
	g = pic("ground.bin")[:, :, 2] / 255
	at = lambda a, x, z: nd.map_coordinates(a, [(np.asarray(z) - info["z0"]) / info["cell"], (np.asarray(x) - info["x0"]) / info["cell"]], order=1, mode="nearest")
	room = nd.distance_transform_edt(g < 0.2) * info["cell"]
	streets(info, lambda x, z: at(h, x, z))
	houses(info, lambda x, z: at(h, x, z), lambda x, z, r: at(room, [x], [z])[0] < r + 5)
	json.dump(info, open(sys.argv[2], "w"))
