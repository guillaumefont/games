"""Bakes the sun's shadows: hills, every tree in its real shape, and everything built (houses, lift stations, pylons).

	godot --path . --script tools/buildings.gd -- /tmp/built.bin        (with a screen or xvfb-run: headless, crowds have no places)
	godot --headless --path . --script tools/trees.gd -- /tmp/trees.bin /tmp/stands.bin
	python3 tools/mountain/shadows.py /tmp/built.bin /tmp/trees.bin /tmp/stands.bin

sun.bin: the whole mountain at 1 m. sun_fine.bin: the snow along the runs and round the buildings again at 0.5 m
(Guillaume, 2026-12-29: "précalculés à 50cm"), squares of 32 m with a rim of one dot, one after the other in a sheet;
For the finer squares the phone works out itself (`Shades`, 16 m at 10 cm): hills.bin (4 m), red, the hills' shadows alone, green and
blue at the first dot of a square, which place it has in built.bin plus one; and built.bin, what the buildings throw on
those: where each picture starts and the last ends (four bytes each), then the pictures. sun_where.bin: which place in the sheet each square of the mountain has, plus one, 0 for none (two bytes, low one first).

Each triangle is laid on the snow along the sun's way and painted there, 8 dots to a metre. Run it after bake.py, and
after moving or adding anything that stands."""
import io, json, os, sys
import numpy as np
import scipy.ndimage as nd
from numba import njit, prange
from PIL import Image
from bake import sun_seen, smooth

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/mountain")
SQUARE = 32                   # m
PER = 8                       # dots a metre while painting
SHEET = 62                    # squares across the sheet
RIM = 2                       # m painted beyond a square, for what the softening and the rim need

info = json.load(open(os.path.join(DIR, "mountain.json")))
X0, Z0 = info["x0"], info["z0"]
h = np.array(Image.open(os.path.join(DIR, "height.bin"))).astype(np.float64)[:, :, :3] @ [1 / 256, 1, 256] + info["low"]
S = np.array(info["sun"], float)
S /= np.hypot(S[0], S[2])      # one metre along the snow


@njit(cache=True)
def ground(h, x, z):
	a, b = min(max((x - X0) / 2, 0), h.shape[1] - 1.001), min(max((z - Z0) / 2, 0), h.shape[0] - 1.001)
	i, j = int(a), int(b)
	a -= i
	b -= j
	return (h[j, i] * (1 - a) + h[j, i + 1] * a) * (1 - b) + (h[j + 1, i] * (1 - a) + h[j + 1, i + 1] * a) * b


@njit(cache=True)
def thrown(h, x, y, z, sx, sy, sz):
	"""Where the sun's ray through a point comes down on the snow."""
	over = y - ground(h, x, z)
	if over <= 0:
		return x, z
	far = 0.0
	while far < 140:
		step = max(over * 0.5, 0.4)
		now = y - (far + step) * sy - ground(h, x - sx * (far + step), z - sz * (far + step))
		if now <= 0:
			far += step * over / (over - now)
			break
		over = now
		far += step
	return x - sx * far, z - sz * far


@njit(parallel=True, cache=True)
def lay(h, p, sx, sy, sz):
	out = np.empty((len(p), 2), np.float32)
	for i in prange(len(p)):
		out[i] = thrown(h, p[i, 0], p[i, 1], p[i, 2], sx, sy, sz)
	return out


@njit(parallel=True, cache=True)
def lay_trees(h, corners, stands, sx, sy, sz):
	n = len(corners)
	out = np.empty((len(stands) * n, 2), np.float32)
	for i in prange(len(stands)):
		t = stands[i]
		for k in range(n):
			c = corners[k]
			out[i * n + k] = thrown(h, c[0] * t[0] + c[1] * t[3] + c[2] * t[6] + t[9], c[0] * t[1] + c[1] * t[4] + c[2] * t[7] + t[10],
				c[0] * t[2] + c[1] * t[5] + c[2] * t[8] + t[11], sx, sy, sz)
	return out


@njit(cache=True)
def paint(tris, which, x0, z0, n, per):
	out = np.zeros((n, n), np.uint8)
	for q in which:
		ax, az, bx, bz, cx, cz = tris[q]
		ax, bx, cx = (ax - x0) * per - 0.5, (bx - x0) * per - 0.5, (cx - x0) * per - 0.5
		az, bz, cz = (az - z0) * per - 0.5, (bz - z0) * per - 0.5, (cz - z0) * per - 0.5
		area = (bx - ax) * (cz - az) - (bz - az) * (cx - ax)
		if abs(area) < 1e-6:
			continue
		for j in range(max(int(np.ceil(min(az, bz, cz))), 0), min(int(max(az, bz, cz)) + 1, n)):
			for i in range(max(int(np.ceil(min(ax, bx, cx))), 0), min(int(max(ax, bx, cx)) + 1, n)):
				u = ((bx - i) * (cz - j) - (bz - j) * (cx - i)) / area
				v = ((cx - i) * (az - j) - (cz - j) * (ax - i)) / area
				if u >= -1e-6 and v >= -1e-6 and u + v <= 1.000001:
					out[j, i] = 1
	return out


@njit(cache=True)
def sort(tris, nx, nz, rim, wide=SQUARE):
	"""Which triangles touch each square: counted, then listed."""
	count = np.zeros(nx * nz + 1, np.int64)
	for go in range(2):
		if go:
			count = np.cumsum(count)
			where = np.empty(count[-1], np.int32)
			at = count.copy()
		for q in range(len(tris)):
			t = tris[q]
			i0, i1 = max(int((min(t[0], t[2], t[4]) - X0 - rim) // wide), 0), min(int((max(t[0], t[2], t[4]) - X0 + rim) // wide), nx - 1)
			j0, j1 = max(int((min(t[1], t[3], t[5]) - Z0 - rim) // wide), 0), min(int((max(t[1], t[3], t[5]) - Z0 + rim) // wide), nz - 1)
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					if go:
						where[at[j * nx + i]] = q
						at[j * nx + i] += 1
					else:
						count[j * nx + i + 1] += 1
	return count, where


def corners_of(name):
	raw = open(name, "rb").read()
	n = int(np.frombuffer(raw, "<u4", 1)[0])
	return np.frombuffer(raw, "<f4", n * 3, 4).reshape(-1, 3).astype(np.float64)


def save(name, a):
	Image.fromarray(a).save(os.path.join(DIR, name), "WEBP", lossless=True, quality=100, method=6, exact=True)


def steps(a):
	return (np.clip(np.round(a * 24), 0, 24) * 255 / 24).round().astype(np.uint8)


if __name__ == "__main__":
	built = np.fromfile(sys.argv[1], "<f4").reshape(-1, 3).astype(np.float64)
	stands = np.fromfile(sys.argv[3], "<f4").reshape(-1, 12).astype(np.float64)
	houses = lay(h, built, *S).reshape(-1, 6)
	tris = np.concatenate([houses, lay_trees(h, corners_of(sys.argv[2]), stands, *S).reshape(-1, 6)])
	nx, nz = h.shape[1] * 2 // SQUARE, h.shape[0] * 2 // SQUARE
	count, where = sort(tris, nx, nz, RIM)
	print(len(tris), "triangles laid")
	hills = smooth(0.12, 0.88, nd.gaussian_filter(sun_seen(h, 2.0, S[0], S[2], S[1], 0.05), 1.1))

	four = hills.reshape(h.shape[0] // 2, 2, h.shape[1] // 2, 2).mean((1, 3))     # a dot's middle is 1 m past its first corner
	hills_ = np.zeros((*four.shape, 3), np.uint8)
	hills_[:, :, 0] = (four * 255).round()
	sheet = []
	mx, mz = nx * 2, nz * 2
	c2, w2 = sort(houses, mx, mz, 0.2, 16)
	for k in np.flatnonzero(np.diff(c2)):
		x0, z0 = X0 + k % mx * 16, Z0 + k // mx * 16
		dark = paint(houses, w2[c2[k]:c2[k + 1]], x0 - 0.1, z0 - 0.1, 162, 10)
		if dark.any():
			f = io.BytesIO()
			Image.fromarray(np.dstack([np.zeros((162, 162, 3), np.uint8), dark * 255])).save(f, "WEBP", lossless=True, quality=100, method=6)
			sheet.append(f.getvalue())
			hills_[k // mx * 4, k % mx * 4, 1:] = len(sheet) % 256, len(sheet) // 256
	ends = np.cumsum([4 * (len(sheet) + 1)] + [len(s) for s in sheet]).astype("<u4")
	open(os.path.join(DIR, "built.bin"), "wb").write(ends.tobytes() + b"".join(sheet))
	save("hills.bin", hills_)
	print(len(sheet), "squares with buildings;", *("%s %d" % (f, os.path.getsize(os.path.join(DIR, f))) for f in ("hills.bin", "built.bin")))
	if "--hills" in sys.argv:
		sys.exit()

	# the snow somebody rides past close by
	wanted = np.zeros((nz, nx), bool)
	mid = np.stack(np.meshgrid(X0 + (np.arange(nx) + 0.5) * SQUARE, Z0 + (np.arange(nz) + 0.5) * SQUARE), 2)
	for p in info["pistes"]:
		for q in np.array(p["line"])[::2]:
			wanted |= np.abs(mid - q).max(2) < SQUARE / 2 + p["half"] + 14
	for q in np.unique(np.round(houses.reshape(-1, 2) / 8) * 8, axis=0):
		wanted |= np.abs(mid - q).max(2) < SQUARE / 2 + 4

	coarse = np.ones((nz * SQUARE + 1, nx * SQUARE + 1))
	sheet = np.full((SHEET * 66, SHEET * 66), 255, np.uint8)
	index = np.zeros((nz, nx), np.uint16)
	used = 0
	n = (SQUARE + 2 * RIM) * PER

	def hill(x, z):
		x, z = np.meshgrid(x, z)
		return nd.map_coordinates(hills, [(z - Z0) / 2, (x - X0) / 2], order=1, mode="nearest")

	for j in range(nz):
		for i in range(nx):
			x0, z0 = X0 + i * SQUARE, Z0 + j * SQUARE
			mine = where[count[j * nx + i]:count[j * nx + i + 1]]
			dark = paint(tris, mine, x0 - RIM, z0 - RIM, n, PER).astype(np.float32) if len(mine) else np.zeros((n, n), np.float32)
			# a dot of sun.bin is the middle of its metre, half a metre back from where one would think
			one = nd.uniform_filter(dark, PER)[RIM * PER - PER // 2:, RIM * PER - PER // 2:][::PER, ::PER][:SQUARE, :SQUARE]
			coarse[j * SQUARE:(j + 1) * SQUARE, i * SQUARE:(i + 1) * SQUARE] = one
			if not wanted[j, i] or not len(mine):
				continue
			half = PER // 2
			fine = nd.gaussian_filter(dark, PER * 0.16)[RIM * PER - half:-(RIM * PER - half), RIM * PER - half:-(RIM * PER - half)]
			fine = fine.reshape(66, half, 66, half).mean((1, 3))
			lit = hill(x0 + (np.arange(66) - 0.5) * 0.5, z0 + (np.arange(66) - 0.5) * 0.5) * (1 - 0.94 * fine)
			if lit.max() - lit.min() < 0.06:
				continue
			a, b = used % SHEET, used // SHEET
			used += 1
			sheet[b * 66:b * 66 + 66, a * 66:a * 66 + 66] = steps(lit)
			index[j, i] = used
	size = h.shape[0] * 2, h.shape[1] * 2
	sun = hill(X0 + np.arange(size[1]) - 0.5, Z0 + np.arange(size[0]) - 0.5) * (1 - 0.94 * coarse[:size[0], :size[1]])
	save("sun.bin", steps(sun))
	save("sun_fine.bin", sheet[:-(-used // SHEET) * 66])
	index.astype("<u2").tofile(os.path.join(DIR, "sun_where.bin"))
	print(used, "squares at half a metre;", *("%s %d" % (f, os.path.getsize(os.path.join(DIR, f))) for f in ("sun.bin", "sun_fine.bin")))
