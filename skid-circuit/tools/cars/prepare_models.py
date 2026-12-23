#!/usr/bin/env python3
"""Turns the source car models (tools/cars/models/<id>.glb) into the game's (cars/models/<id>.glb):

    python3 tools/cars/prepare_models.py [id ...]      (needs numpy, scipy)

The sources are Guillaume's own models (made from scratch with Claude, 2026-12-22), one per garage
car: a body in two materials (Paint, tinted in the game; Details, its own colours) and four wheels.
Kept as delivered; every change is made here, so it can be redone or tuned:

- no black bumpers (Guillaume, 2026-12-21): bumper bars, splitters and front corner intakes move
  from Details to Paint; the middle grille, lamps and rear diffuser stay dark;
- no piece too small to read in a race (Guillaume, 2026-12-23), see `tidy`; the Notch's lamps are shut;
- the glass is a dark blue-grey rather than pure black;
- Roadster, Dune and Scamp are open cars again, Rail a tube frame: the roof and its glass come off,
  the hole it leaves becomes a cockpit, with seats, a wheel and a roll hoop (or cage).

Stripes and numbers are painted by the car shader (View3D.LIVERY), not here.
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

HERE = Path(__file__).resolve().parent
SRC = HERE / "models"
OUT = HERE.parent.parent / "cars" / "models"
DTYPE = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

GLASS = (0.016, 0.026, 0.040)  # linear
TRIM = (0.012, 0.013, 0.015)
GREY = (0.16, 0.17, 0.19)
TAN = (0.36, 0.17, 0.07)
FLOOR = (0.006, 0.007, 0.008)
CHROME = (0.30, 0.32, 0.35)


# --- glTF in and out ------------------------------------------------------------------------

class Part:
    """Triangles with a normal and a linear colour per corner's vertex."""

    def __init__(self, p, n, c, i):
        self.p, self.n, self.c, self.i = p, n, c, i

    @staticmethod
    def join(parts):
        parts = [q for q in parts if len(q.i)]
        base = np.cumsum([0] + [len(q.p) for q in parts[:-1]])
        return Part(*(np.concatenate([getattr(q, k) for q in parts]) for k in "pnc"),
                    np.concatenate([q.i + b for q, b in zip(parts, base)]))

    def faces(self, keep):
        i = self.i[keep]
        used, inv = np.unique(i, return_inverse=True)
        return Part(self.p[used], self.n[used], self.c[used], inv.reshape(-1, 3))


def read(path):
    raw = path.read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    doc, blob = json.loads(raw[20:20 + size]), raw[28 + size:]

    def get(k):
        a = doc["accessors"][k]
        v = doc["bufferViews"][a["bufferView"]]
        t, w = np.dtype(DTYPE[a["componentType"]]), WIDTH[a["type"]]
        x = np.ndarray((a["count"], w), t, blob, v.get("byteOffset", 0) + a.get("byteOffset", 0),
                       (v.get("byteStride", t.itemsize * w), t.itemsize)).astype(float)
        return x / np.iinfo(t).max if a.get("normalized") else x

    meshes = []
    for m in doc["meshes"]:
        prims = {}
        for q in m["primitives"]:
            at = q["attributes"]
            prims[doc["materials"][q["material"]]["name"]] = Part(
                get(at["POSITION"]), get(at["NORMAL"]), get(at["COLOR_0"])[:, :3], get(q["indices"]).astype(int).reshape(-1, 3))
        meshes.append(prims)
    return doc, meshes


def write(path, doc, meshes):
    blob, views, accs, out = b"", [], [], []

    def put(x, ctype, kind, target, norm=False):
        nonlocal blob
        data = x.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data), "target": target})
        a = {"bufferView": len(views) - 1, "componentType": ctype, "count": len(x), "type": kind}
        if norm:
            a["normalized"] = True
        if kind == "VEC3" and ctype == 5126:
            a["min"], a["max"] = x.min(0).tolist(), x.max(0).tolist()
        accs.append(a)
        blob += data + b"\0" * (-len(data) % 4)
        return len(accs) - 1

    names = [m["name"] for m in doc["materials"]]
    for m, prims in zip(doc["meshes"], meshes):
        ps = []
        for mat, q in prims.items():
            rgba = np.c_[np.clip(q.c, 0, 1), np.ones(len(q.c))]
            ps.append({"attributes": {
                "POSITION": put(q.p.astype("<f4"), 5126, "VEC3", 34962),
                "NORMAL": put(q.n.astype("<f4"), 5126, "VEC3", 34962),
                "COLOR_0": put(np.round(rgba * 65535).astype("<u2"), 5123, "VEC4", 34962, True)},
                "indices": put(q.i.astype("<u4").ravel(), 5125, "SCALAR", 34963),
                "material": names.index(mat)})
        out.append({"name": m["name"], "primitives": ps})
    new = {k: doc[k] for k in ("scene", "scenes", "nodes", "materials") if k in doc}
    new.update(asset={"version": "2.0", "generator": "tools/cars/prepare_models.py"}, meshes=out,
               accessors=accs, bufferViews=views, buffers=[{"byteLength": len(blob)}])
    js = json.dumps(new, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(blob)) +
                     struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def pieces(part):
    """Which connected piece each triangle belongs to, and each piece's bounds and colour."""
    _, inv = np.unique(np.round(part.p, 3), axis=0, return_inverse=True)
    q = inv.ravel()[part.i]
    a, b = np.r_[q[:, 0], q[:, 1]], np.r_[q[:, 1], q[:, 2]]
    n = q.max() + 1
    _, lab = connected_components(coo_matrix((np.ones(len(a)), (a, b)), shape=(n, n)), directed=False)
    tri = lab[q[:, 0]]
    out = []
    for k in np.unique(tri):
        v = np.unique(part.i[tri == k])
        out.append((k, part.p[v].min(0), part.p[v].max(0), part.c[v]))
    return tri, out


# --- what every car gets --------------------------------------------------------------------

def colour_bumpers(paint, det):
    nose, tail = paint.p[:, 0].max(), paint.p[:, 0].min()
    tri, ps = pieces(det)
    move = []
    for k, lo, hi, c in ps:
        if c.mean() > 0.06 or c.std(0).max() > 0.05 or lo[1] < 0.12:  # lit, lamps; mud flaps
            continue
        half = max(abs(lo[2]), abs(hi[2]))
        front, rear = hi[0] > nose - 0.45, lo[0] < tail + 0.3
        across = lo[2] < 0.0 < hi[2]
        bar = (front or rear) and across and half > 0.68 and hi[1] < 0.62
        corner = front and not across and min(abs(lo[2]), abs(hi[2])) > 0.6 and hi[1] < 0.6
        if bar or corner:
            move.append(k)
    sel = np.isin(tri, move)
    if not sel.any():
        return paint, det
    m = det.faces(sel)
    m.c = np.repeat((0.30 + 0.35 * np.clip(m.n[:, 1:2], 0, 1)) * np.ones((len(m.p), 1)), 3, 1)
    return Part.join([paint, m]), det.faces(~sel)


SPECK = 0.22  # m: about 8 pixels of a phone's screen in a race


def tidy(car, paint, det):
    """Drops what is too small to read in a race, where a metre is about 35 pixels (Guillaume,
    2026-12-23: "lower the car geometry complexity, at least in game... not everything, but for
    example Notch's popping headlights"): mirrors, door handles, exhaust tips, little vents, bolts,
    window slats, diffuser fins. The shapes that make each car (arches, wings, scoops, lamps, light
    pods, bull bars) stay. A piece that covers a hole in the body is painted over instead."""
    parts = {"paint": (paint, *pieces(paint)), "det": (det, *pieces(det))}
    lamps = [(lo - 0.03, hi + 0.03) for _, lo, hi, c in parts["det"][2] if c[:, 0].max() > 0.8 and c[:, 0].mean() > 0.6]
    tail = paint.p[:, 0].min()
    drop = {"paint": [], "det": []}
    for name, (_, _, ps) in parts.items():
        for k, lo, hi, c in ps:
            size = np.sort(hi - lo)
            speck = size[2] < SPECK or (size[1] < 0.08 and size[2] < 0.35)
            fin = name == "det" and hi[2] - lo[2] < 0.05 and hi[0] < tail + 0.4 and hi[1] < 0.5
            slat = name == "det" and car in SLATS and hi[1] - lo[1] < 0.03 and lo[1] > 0.9 and size[1] < 0.2
            if (speck or fin or slat) and not any((lo < b).all() and (hi > a).all() for a, b in lamps):
                drop[name].append((k, lo, hi))
    left = {n: parts[n][0].faces(~np.isin(parts[n][1], [d[0] for d in drop[n]])) for n in parts}
    body = Part.join([left["paint"], left["det"]])
    patch, spots = [], []
    for name, gone in drop.items():
        for k, lo, hi in gone:
            x, z = (lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2
            dx, dz = (hi[0] - lo[0]) / 2 + 0.03, (hi[2] - lo[2]) / 2 + 0.03
            round_it = [deck_height(body, x + a * dx, z + b * dz) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            under = deck_height(body, x, z)
            if min(round_it) > lo[1] - 0.12 and not under > lo[1] - 0.12:
                q = parts[name][0].faces(parts[name][1] == k)
                q.n[:] = [0, 1, 0]
                patch.append(q)
                spots.append((lo, hi))
    paint, det = Part.join([left["paint"], *patch]), left["det"]
    for lo, hi in spots:
        clear_shade(paint, lo, hi)
    if car == "notch":
        paint, det = flush_lamps(paint, det)
    print(car, "dropped", sum(map(len, drop.values())), "small pieces, painted over", len(patch))
    return paint, det


SLATS = ("notch", "fastback")


def flush_lamps(paint, det):
    """The Notch's pop-up headlights, shut: their pods sink into the bonnet, the lamps go."""
    tri, ps = pieces(det)
    lids = [k for k, lo, hi, _ in ps if lo[0] > 1.55 and hi[0] < 1.7 and lo[1] > 0.68]
    det = det.faces(~np.isin(tri, lids))
    tri, ps = pieces(paint)
    pods = [k for k, lo, hi, _ in ps if lo[0] > 1.3 and hi[0] < 1.7 and lo[1] > 0.62 and hi[1] < 0.85]
    assert len(lids) == 4 and len(pods) == 2, "notch: pop-up lamps not found"
    rest = paint.faces(~np.isin(tri, pods))
    for k in pods:
        pod = paint.faces(tri == k)
        lo, hi = pod.p.min(0), pod.p.max(0)
        x, z = (lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2
        if not deck_height(rest, x, z) > lo[1] - 0.12:  # the bonnet is open under it
            raise SystemExit("notch: the bonnet is open under a lamp pod")
        clear_shade(rest, lo, hi)
    return rest, det


def clear_shade(paint, lo, hi, reach=0.16):
    """Wipes the shading baked round a piece that is gone: the paint there takes the bonnet's tone."""
    p = paint.p
    out = np.maximum(np.maximum(lo - p, p - hi)[:, [0, 2]].max(1), 0)
    top = (paint.n[:, 1] > 0.5) & (np.abs(p[:, 1] - hi[1]) < 0.3)
    tone = np.percentile(paint.c[top & (out < 0.6)], 80)
    k = np.clip((reach + 0.1 - out) / 0.1, 0, 1)[:, None] * top[:, None]
    paint.c[:] = np.maximum(paint.c, paint.c + (tone - paint.c) * k)


def cabin(paint):
    """The roof shell: the biggest separate piece of paint standing over the deck."""
    tri, ps = pieces(paint)
    top = [(lo[1], k, lo, hi) for k, lo, hi, _ in ps
           if hi[0] - lo[0] > 0.9 and hi[2] - lo[2] > 0.6 and lo[1] > 0.5]
    return (tri, *max(top, key=lambda t: t[0])[1:]) if top else None


def glass_pieces(det, lo, hi):
    """Glass by position: the dark panes inside the roof shell's bounds. [(piece, front?)]"""
    tri, ps = pieces(det)
    mid = (lo[0] + hi[0]) / 2
    out = []
    for k, a, b, c in ps:
        inside = a[0] > lo[0] - 0.2 and b[0] < hi[0] + 0.35 and a[2] >= lo[2] - 0.05 and b[2] <= hi[2] + 0.05
        if inside and c.max() < 0.12 and b[1] - a[1] > 0.2 and b[1] <= hi[1] + 0.02 and a[1] > lo[1] - 0.12 and b[0] - a[0] > 0.1:
            out.append((k, a[0] > mid - 0.05 and b[0] > hi[0]))
    return tri, out


# --- open cars ------------------------------------------------------------------------------

def shade(n, col):
    return np.asarray(col) * (0.6 + 0.4 * np.clip(n[:, 1:2], 0, 1))


def solid(p, n, i, col):
    p, n = np.asarray(p, float), np.asarray(n, float)
    n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    return Part(p, n, shade(n, col), np.asarray(i, int))


def tube(path, r, col, closed=False, segs=8):
    path = np.asarray(path, float)
    m = len(path)
    d = np.roll(path, -1, 0) - np.roll(path, 1, 0) if closed else np.gradient(path, axis=0)
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    up = np.array([0.0, 1.0, 0.0]) if np.abs(d[:, 1]).max() < 0.95 else np.array([1.0, 0.0, 0.03])
    a = np.cross(d, up)
    a /= np.linalg.norm(a, axis=1, keepdims=True)
    b = np.cross(d, a)
    t = np.linspace(0, 2 * np.pi, segs, endpoint=False)
    n = (a[:, None] * np.cos(t)[None, :, None] + b[:, None] * np.sin(t)[None, :, None])
    p = path[:, None] + n * r
    tri = []
    for k in range(m if closed else m - 1):
        for s in range(segs):
            w = [k * segs + s, k * segs + (s + 1) % segs, (k + 1) % m * segs + s, (k + 1) % m * segs + (s + 1) % segs]
            tri += [[w[0], w[1], w[2]], [w[1], w[3], w[2]]]
    return solid(p.reshape(-1, 3), n.reshape(-1, 3), tri, col)


def bend(points, n=6):
    """A polyline with its corners rounded."""
    points = np.asarray(points, float)
    out = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        r = min(0.12, np.linalg.norm(b - a) * 0.45, np.linalg.norm(c - b) * 0.45)
        p, q = b + (a - b) / np.linalg.norm(a - b) * r, b + (c - b) / np.linalg.norm(c - b) * r
        out += [(1 - t) ** 2 * p + 2 * t * (1 - t) * b + t * t * q for t in np.linspace(0, 1, n)]
    return np.array(out + [points[-1]])


def cushion(centre, size, col, lean=0.0, seg=12):
    """A rounded box (a superellipsoid), leaning back by `lean` radians."""
    u, v = np.meshgrid(np.linspace(-np.pi / 2, np.pi / 2, seg), np.linspace(-np.pi, np.pi, seg * 2), indexing="ij")
    f = lambda x, e: np.sign(x) * np.abs(x) ** e
    e = 0.45
    s = np.stack([f(np.cos(u), e) * f(np.cos(v), e), f(np.sin(u), e), f(np.cos(u), e) * f(np.sin(v), e)], -1).reshape(-1, 3)
    n = np.stack([f(np.cos(u), 2 - e) * f(np.cos(v), 2 - e), f(np.sin(u), 2 - e), f(np.cos(u), 2 - e) * f(np.sin(v), 2 - e)], -1).reshape(-1, 3)
    size = np.asarray(size) / 2
    c, w = np.cos(lean), np.sin(lean)
    rot = np.array([[c, w, 0], [-w, c, 0], [0, 0, 1]])
    tri, m = [], seg * 2
    for i in range(seg - 1):
        for j in range(m - 1):
            a = i * m + j
            tri += [[a, a + m, a + 1], [a + 1, a + m, a + m + 1]]
    return solid(s * size @ rot + np.asarray(centre), n / size @ rot, tri, col)


def deck_hole(part, lo, hi):
    """The edge of the hole the source leaves in the deck under the roof, as vertex indices."""
    _, first, inv = np.unique(np.round(part.p, 3), axis=0, return_index=True, return_inverse=True)
    q = inv.ravel()[part.i]
    e = np.concatenate([q[:, [0, 1]], q[:, [1, 2]], q[:, [2, 0]]])
    e = e[e[:, 0] != e[:, 1]]
    u, n = np.unique(np.sort(e, 1), axis=0, return_counts=True)
    pos = part.p[first]
    near = (pos[:, 1] > 0.5) & (pos[:, 0] > lo[0] - 0.1) & (pos[:, 0] < hi[0] + 0.3) & (np.abs(pos[:, 2]) < hi[2] + 0.1)
    u = u[(n == 1) & near[u].all(1)]
    links = {}
    for x, y in u:
        links.setdefault(x, []).append(y)
        links.setdefault(y, []).append(x)
    best = []
    seen = set()
    for start in links:
        if start in seen:
            continue
        todo, group = [start], []
        while todo:
            k = todo.pop()
            if k not in seen:
                seen.add(k)
                group.append(k)
                todo += links[k]
        if len(group) > len(best):
            best = group
    return first[np.array(best)]


def deck_height(part, x, z):
    """The body's top under (x, z)."""
    a, b, c = (part.p[part.i[:, k]] for k in range(3))
    d = (b[:, 2] - c[:, 2]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 2] - c[:, 2])
    with np.errstate(all="ignore"):
        u = ((b[:, 2] - c[:, 2]) * (x - c[:, 0]) + (c[:, 0] - b[:, 0]) * (z - c[:, 2])) / d
        v = ((c[:, 2] - a[:, 2]) * (x - c[:, 0]) + (a[:, 0] - c[:, 0]) * (z - c[:, 2])) / d
        y = u * a[:, 1] + v * b[:, 1] + (1 - u - v) * c[:, 1]
        ok = (np.abs(d) > 1e-9) & (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6)
    return y[ok].max() if ok.any() else np.nan


# x range and half width of the cockpit, its floor, seats (x, z, scale), the windscreen's height
# kept (1 = as modelled), hoop or cage, the seats' and the metal's colour
OPEN = {
    "bubble": dict(x=(-0.86, 0.22), half=0.52, floor=0.42, seats=[(-0.42, -0.25, 1.0), (-0.42, 0.25, 1.0)],
                   screen=0.62, seat=TAN, hoop="twin", metal=CHROME),
    "dune": dict(x=(-0.84, 0.14), half=0.46, floor=0.42, seats=[(-0.42, -0.22, 0.95), (-0.42, 0.22, 0.95)],
                 screen=0.85, seat=GREY, hoop="hoop", metal=CHROME),
    "scamp": dict(x=(-0.80, 0.16), half=0.36, floor=0.40, seats=[(-0.42, -0.17, 0.8), (-0.42, 0.17, 0.8)],
                  screen=1.0, seat=GREY, hoop="hoop", metal=TRIM),
    "rail": dict(x=(-0.72, 0.24), half=0.29, floor=0.38, seats=[(-0.36, 0.0, 0.95)], screen=0.0, seat=GREY, hoop="cage",
                 metal="paint", widen=1.25),
}


def open_up(car, paint, det):
    o = OPEN[car]
    tri, k, lo, hi = cabin(paint)
    gtri, glass = glass_pieces(det, lo, hi)
    gone = [g for g, front in glass if not (front and o["screen"])]
    screen = det.faces(np.isin(gtri, [g for g, front in glass if front]))
    det = det.faces(~np.isin(gtri, [g for g, _ in glass]))
    paint = paint.faces(tri != k)
    assert len(gone) >= 3 and len(screen.i), f"{car}: glass not found"
    if o.get("widen"):  # the pod only, not the wheels or arms: a rail was hard to see in a race
        paint.p[:, 2] *= o["widen"]
        paint.c = np.clip(paint.c * 1.35, 0, 1)
    # the deck closes in from the old roof's edge to the cockpit's
    edge = deck_hole(paint, lo, hi)
    outer = paint.p[edge]
    cx, rx = sum(o["x"]) / 2, (o["x"][1] - o["x"][0]) / 2
    ang = np.arctan2(outer[:, 2], outer[:, 0] - cx)
    order = np.argsort(ang)
    edge, outer, ang = edge[order], outer[order], ang[order]
    reach = np.hypot(outer[:, 0] - cx, outer[:, 2])
    r = (np.abs(np.cos(ang) / rx) ** 3.5 + np.abs(np.sin(ang) / o["half"]) ** 3.5) ** (-1 / 3.5)
    r = np.minimum(r, reach * 0.94)
    rim = np.c_[cx + r * np.cos(ang), outer[:, 1] + 0.25 * np.minimum(reach - r, 0.12), r * np.sin(ang)]
    m = len(rim)
    c_out = paint.c[edge]
    deck = Part(np.r_[outer, rim], np.r_[paint.n[edge], np.tile([0, 1.0, 0], (m, 1))], np.r_[c_out, np.maximum(c_out, 0.5)],
                np.array([t for a in range(m) for t in ([a, m + a, (a + 1) % m], [(a + 1) % m, m + a, m + (a + 1) % m])]))
    deck.n /= np.linalg.norm(deck.n, axis=1, keepdims=True)
    paint = Part.join([paint, deck])
    paint_new, new = [paint], [det]
    low = rim.copy()
    low[:, 1] = o["floor"]
    inward = np.c_[cx - rim[:, 0], np.zeros(m), -rim[:, 2]]
    wall = [[a, (a + 1) % m, m + a] for a in range(m)] + [[(a + 1) % m, m + (a + 1) % m, m + a] for a in range(m)]
    new.append(solid(np.r_[rim, low], np.r_[inward, inward], wall, (0.02, 0.021, 0.024)))
    new.append(solid(np.r_[low, [[cx, o["floor"], 0]]], np.tile([0, 1.0, 0], (m + 1, 1)), [[a, (a + 1) % m, m] for a in range(m)], FLOOR))
    new.append(tube(rim + [0, 0.008, 0], 0.022, TRIM, closed=True, segs=6))
    top = np.nanmean(rim[:, 1])
    for x, z, s in o["seats"]:
        new.append(cushion((x + 0.14, o["floor"] + 0.10, z), (0.46 * s, 0.16, 0.36 * s), o["seat"]))
        new.append(cushion((x - 0.14, top + 0.02, z), (0.14, 0.62, 0.36 * s), o["seat"], lean=-0.22))
        new.append(cushion((x - 0.23, top + 0.34, z), (0.10, 0.15, 0.22 * s), o["seat"], lean=-0.22))
    wheel_z = o["seats"][0][1]
    a = np.linspace(0, 2 * np.pi, 20, endpoint=False)
    hub = np.array([o["x"][1] - 0.22, top + 0.04, wheel_z])
    new.append(tube(hub + np.c_[0.05 * np.sin(a), 0.14 * np.sin(a), 0.14 * np.cos(a)], 0.015, TRIM, closed=True, segs=6))
    new.append(tube([hub, hub + [0.2, -0.06, 0]], 0.015, TRIM, segs=6))
    metal = o["metal"]
    dest = new if metal != "paint" else paint_new
    mcol = metal if metal != "paint" else (0.62, 0.62, 0.62)
    if o["screen"]:
        base = screen.p[:, 1].min()
        front = screen.p[:, 0].max()
        s = o["screen"]
        screen.p[:, 1] = base + (screen.p[:, 1] - base) * s
        screen.p[:, 0] = front + (screen.p[:, 0] - front) * (0.55 + 0.45 * s)
        screen.c[:] = GLASS
        new.append(screen)
        # its frame: the pane's own two sides and top edge
        ys = np.linspace(screen.p[:, 1].min(), screen.p[:, 1].max(), 7)
        side = []
        for y in ys:
            near = screen.p[np.abs(screen.p[:, 1] - y) < (ys[1] - ys[0]) * 0.75]
            if len(near):
                side.append(near[near[:, 2].argmax()])
        side = np.array([q for k, q in enumerate(side) if k == 0 or np.linalg.norm(q - side[k - 1]) > 0.02])
        side[0, 1] -= 0.05
        frame = np.r_[side, (side * [1, 1, -1])[::-1]]
        new.append(tube(bend(frame), 0.03, mcol if metal != "paint" else TRIM, segs=6))
    back = o["x"][0] + 0.02
    foot = top - 0.06
    if o["hoop"] == "twin":  # a small hoop behind each head
        for _, z, _ in o["seats"]:
            new.append(tube(bend([[back, foot, z - 0.15], [back, top + 0.40, z - 0.13], [back, top + 0.40, z + 0.13], [back, foot, z + 0.15]]), 0.035, mcol))
    elif o["hoop"] == "hoop":
        h, w = hi[1] - 0.02, o["half"] - 0.02
        new.append(tube(bend([[back, foot, -w], [back + 0.03, h, -w * 0.85], [back + 0.03, h, w * 0.85], [back, foot, w]]), 0.042, mcol))
        for z in (-1, 1):
            new.append(tube([[back + 0.02, h - 0.10, z * w * 0.86], [back - 0.42, deck_height(paint, back - 0.42, z * w * 0.7), z * w * 0.7]], 0.034, mcol))
    else:  # a cage: two hoops, roof rails, stays to the tail
        h, w = hi[1] - 0.02, o["half"] + 0.03
        r, fx = 0.045, -0.08
        A = lambda x, y, z: [x, y, z]
        dest.append(tube(bend([A(back, foot, -w), A(back + 0.04, h, -w * 0.9), A(back + 0.04, h, w * 0.9), A(back, foot, w)]), r, mcol))
        dest.append(tube(bend([A(0.36, foot - 0.03, -w * 0.9), A(fx, h, -w * 0.85), A(fx, h, w * 0.85), A(0.36, foot - 0.03, w * 0.9)]), r, mcol))
        for z in (-1, 1):
            dest.append(tube([A(back + 0.04, h, z * w * 0.84), A(fx, h, z * w * 0.8)], r, mcol))
            dest.append(tube([A(back + 0.04, h - 0.05, z * w * 0.88), A(-1.25, 0.70, z * 0.20)], r, mcol))
    return Part.join(paint_new), Part.join(new)


def prepare(car):
    doc, meshes = read(SRC / f"{car}.glb")
    paint, det = tidy(car, meshes[0]["Paint"], meshes[0]["Details"])
    if car in OPEN:
        paint, det = open_up(car, paint, det)
    else:
        shell = cabin(paint)
        assert shell, f"{car}: no roof found"
        tri, glass = glass_pieces(det, shell[2], shell[3])
        assert len(glass) >= 3, f"{car}: only {len(glass)} panes found"
        det.c = det.c.copy()
        det.c[np.unique(det.i[np.isin(tri, [k for k, _ in glass])])] = GLASS
    paint, det = colour_bumpers(paint, det)
    meshes[0] = {"Paint": paint, "Details": det}
    for m in meshes[1:]:  # the wheels: no nuts or valves
        for name, q in m.items():
            tri, ps = pieces(q)
            m[name] = q.faces(~np.isin(tri, [k for k, lo, hi, _ in ps if (hi - lo).max() < 0.1]))
    write(OUT / f"{car}.glb", doc, meshes)
    wheels = sum(len(q.i) for n in doc["nodes"] if n.get("mesh", 0) for q in meshes[n["mesh"]].values())
    print(car, len(paint.i) + len(det.i) + wheels, "triangles with its wheels")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[1:] or sorted(p.stem for p in SRC.glob("*.glb")):
        prepare(name)
