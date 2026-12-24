#!/usr/bin/env python3
"""Makes the riders' body, assets/rider.bin: a person in race kit, modelled as soft solids round the
bones of RiderBody's riding stance, turned into one mesh and tied to those bones.

    pip install numpy scipy scikit-image fast-simplification pillow
    godot --headless --path . --script tools/rest_pose.gd -- /tmp/rest.json
    python3 tools/rider_mesh.py /tmp/rest.json assets/rider.bin

Every part (jacket, trousers, boots ...) is its own distance field and its own closed surface; the
colours, the bib and the number are painted by the shader from the place on the part (uv, uv2).
"""
import gzip
import json
import struct
import sys

import fast_simplification
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from skimage.measure import marching_cubes

BONES = ["pelvis", "torso", "head", "thigh_f", "thigh_b", "shin_f", "shin_b", "foot_f", "foot_b",
         "upper_f", "upper_b", "fore_f", "fore_b", "hand_f", "hand_b"]
THIGH, SHIN, SPINE, UPPER, FORE = 0.44, 0.45, 0.50, 0.29, 0.27
JACKET, TROUSERS, BOOT, GLOVE, HELMET, GOGGLES, FACE, BINDING = range(8)

rest = {k: (np.array(v[:9]).reshape(3, 3), np.array(v[9:])) for k, v in json.load(open(sys.argv[1])).items()}


def local(bone, p):
    axes, origin = rest[bone]
    return (p - origin) @ axes.T


def world(bone, q):
    axes, origin = rest[bone]
    return np.asarray(q) @ axes + origin


# --- distance fields

def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def egg(q, c, r):
    """An ellipsoid."""
    r = np.asarray(r, float)
    v = (q - np.asarray(c, float)) / r
    k0 = np.linalg.norm(v, axis=-1)
    k1 = np.linalg.norm(v / r, axis=-1)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-6)


def limb(q, length, radii, squash=1.0):
    """Along y from 0 to `length`, its radius running through `radii` [(place, radius) ...]."""
    y = q[..., 1]
    c = np.clip(y, 0, length)
    r = np.interp(c / length, [a for a, _ in radii], [b for _, b in radii])
    return np.sqrt(q[..., 0] ** 2 + (q[..., 2] * squash) ** 2 + (y - c) ** 2) - r


def block(q, c, half, round_):
    v = np.abs(q - np.asarray(c, float)) - (np.asarray(half, float) - round_)
    return np.linalg.norm(np.maximum(v, 0), axis=-1) + np.minimum(v.max(-1), 0) - round_


def folds(q, at, reach, wave, tilt=0.0, seed=0.0):
    """Creases round a limb near `at`, deepest on the inside of the bend (-z)."""
    a = np.arctan2(q[..., 0], q[..., 2])
    y = q[..., 1] - at
    w = np.exp(-(y / reach) ** 2)
    ring = np.sin(TAU * (y / wave + tilt * np.sin(a + seed) + 0.13 * np.sin(2 * a + seed * 1.7)))
    return w * (0.55 - 0.45 * np.cos(a)) * (1 - np.abs(ring)) ** 1.5


TAU = 2 * np.pi


def trousers(p):
    d = None
    for i, s in enumerate("fb"):
        q, k = local("thigh_" + s, p), local("shin_" + s, p)
        t = limb(q, THIGH, [(0, 0.112), (0.35, 0.106), (1, 0.082)])
        t = t - 0.012 * folds(q, 0.40, 0.11, 0.055, 0.25, i) + 0.004 * folds(q, 0.1, 0.12, 0.09, 0.5, 2 + i)
        # knee pads under the cloth, and wide legs that fall over the boots
        n = limb(k, SHIN - 0.055, [(0, 0.083), (0.2, 0.080), (0.45, 0.086), (0.8, 0.086), (1, 0.092)])
        n = np.maximum(n, k[..., 1] - (SHIN - 0.035))
        n = n - 0.012 * folds(k, 0.03, 0.09, 0.05, 0.2, 1 + i) - 0.014 * folds(k * [1, 1, -1], 0.33, 0.09, 0.062, 0.35, 3 + i)
        leg = smin(t, n, 0.035)
        d = leg if d is None else smin(d, leg, 0.045)
    q = local("pelvis", p)
    hips = smin(egg(q, [0, 0.03, 0.0], [0.180, 0.135, 0.125]), egg(q, [0.075, -0.045, -0.055], [0.095, 0.11, 0.098]), 0.05)
    hips = smin(hips, egg(q, [-0.075, -0.045, -0.055], [0.095, 0.11, 0.098]), 0.05)
    return smin(d, hips, 0.05)


def jacket(p):
    q = local("torso", p)
    y = q[..., 1]
    # the trunk: hips, waist, chest, sloping to the neck; flatter front to back
    wide = np.interp(y, [-0.12, 0.0, 0.14, 0.30, 0.42, 0.50, 0.56], [0.214, 0.196, 0.166, 0.180, 0.185, 0.135, 0.070])
    deep = np.interp(y, [-0.12, 0.0, 0.14, 0.30, 0.42, 0.50, 0.56], [0.180, 0.158, 0.122, 0.132, 0.122, 0.092, 0.066])
    z = q[..., 2] + 0.012 - 0.012 * np.sin(np.clip(y / 0.5, 0, 1) * np.pi)
    e = 2.4
    r = (np.abs(q[..., 0] / wide) ** e + np.abs(z / deep) ** e) ** (1 / e)
    trunk = (r - 1) * np.minimum(wide, deep) * 0.9
    trunk = smax(trunk, np.maximum(-0.105 - y, y - 0.575), 0.02)
    a = np.arctan2(q[..., 0], q[..., 2])
    slack = np.sin(TAU * (y / 0.085 + 0.45 * np.sin(a * 2 + 0.6) + 0.2 * np.sin(a * 3)))
    trunk = trunk - 0.007 * (1 - np.abs(slack)) ** 1.5 * np.exp(-((y - 0.08) / 0.12) ** 2)
    d = trunk
    for i, s in enumerate("fb"):
        o = 1 if s == "f" else -1
        u, f = local("upper_" + s, p), local("fore_" + s, p)
        up = limb(u, UPPER, [(0, 0.077), (0.4, 0.070), (1, 0.060)])
        up = up - 0.010 * folds(u, 0.25, 0.08, 0.045, 0.25, i) - 0.005 * folds(u, 0.06, 0.06, 0.05, 0.4, 2 + i)
        lo = limb(f, FORE - 0.05, [(0, 0.061), (0.35, 0.062), (1, 0.047)])
        lo = np.maximum(lo, f[..., 1] - (FORE - 0.03))
        lo = lo - 0.010 * folds(f, 0.03, 0.07, 0.042, 0.2, 1 + i) - 0.005 * folds(f, 0.18, 0.05, 0.035, 0.2, 4 + i)
        arm = smin(up, lo, 0.022)
        shoulder = egg(q, [o * 0.150, 0.462, -0.005], [0.090, 0.066, 0.078])
        d = smin(d, smin(arm, shoulder, 0.04), 0.045)
    collar = limb(q - [0, 0.50, 0.012], 0.085, [(0, 0.074), (1, 0.068)])
    return smin(d, collar, 0.03)


def boots(p):
    d = None
    for s in "fb":
        q = local("foot_" + s, p)                # z to the toes, the ankle at the origin
        sole = block(q, [0, -0.128, 0.040], [0.056, 0.013, 0.156], 0.010)
        b = smin(np.maximum(boots_one(q), q[..., 1] - 0.13), sole, 0.006)
        d = b if d is None else np.minimum(d, b)
    return d


def bindings(p):
    d = None
    for i, s in enumerate("fb"):
        q = local("foot_" + s, p)
        base = block(q, [0, -0.147, 0.02], [0.068, 0.012, 0.115], 0.008)
        side = np.minimum(block(q, [0.066, -0.110, -0.02], [0.006, 0.035, 0.085], 0.005), block(q, [-0.066, -0.110, -0.02], [0.006, 0.035, 0.085], 0.005))
        # the highback, curved round the boot's heel
        r = np.hypot(q[..., 0], q[..., 2] + 0.028)
        lean = 0.080 + 0.10 * np.clip(q[..., 1], -0.2, 0.2) * 0.3
        back = np.abs(r - lean) - 0.006
        back = np.maximum(back, np.maximum(q[..., 2] + 0.055 + 0.10 * np.clip(q[..., 1] + 0.02, 0, 1), np.maximum(-0.145 - q[..., 1], q[..., 1] - 0.065)))
        # two straps over the boot
        full = boots_one(q)
        strap = np.abs(full - 0.004) - 0.005
        ankle = np.maximum(strap, np.abs((q[..., 1] + 0.012) * 0.80 - (q[..., 2] - 0.035) * -0.60) - 0.019)
        ankle = np.maximum(ankle, -q[..., 2] - 0.02)
        front = np.maximum(strap, np.maximum(np.abs(q[..., 2] - 0.125) - 0.016, -0.120 - q[..., 1]))
        b = np.minimum(np.minimum(np.minimum(base, side), back), np.minimum(ankle, front))
        d = b if d is None else np.minimum(d, b)
    return d


def boots_one(q):
    shaft = limb(q - [0, -0.05, -0.028], 0.20, [(0, 0.062), (0.5, 0.066), (1, 0.074)])
    toe = smin(block(q, [0, -0.092, 0.045], [0.054, 0.040, 0.150], 0.036), egg(q, [0, -0.062, 0.05], [0.050, 0.050, 0.085]), 0.03)
    return smin(shaft, toe, 0.045)


def gloves(p):
    d = None
    for s in "fb":
        q = local("hand_" + s, p)                # y along the forearm, z the side the elbow bends to
        cuff = limb(q - [0, -0.055, 0], 0.055, [(0, 0.053), (1, 0.043)])
        o = 1 if s == "f" else -1
        palm = egg(q, [0, 0.055, 0.004], [0.026, 0.056, 0.046])
        g = smin(cuff, palm, 0.03)
        for k in range(4):                       # half closed fingers
            z = -0.030 + 0.021 * k
            a = np.array([0.004 * o, 0.092 - 0.004 * abs(k - 1.5), z])
            g = smin(g, rod(q, a, a + [-0.016 * o, 0.036, 0.0], 0.0125), 0.008)
            g = smin(g, rod(q, a + [-0.016 * o, 0.036, 0], a + [-0.045 * o, 0.040, 0.002], 0.0115), 0.006)
        g = smin(g, rod(q, np.array([-0.006 * o, 0.030, 0.036]), np.array([-0.030 * o, 0.078, 0.052]), 0.0135), 0.012)
        d = g if d is None else np.minimum(d, g)
    return d


def rod(q, a, b, r):
    v = b - a
    t = np.clip(((q - a) @ v) / (v @ v), 0, 1)
    return np.linalg.norm(q - a - t[..., None] * v, axis=-1) - r


def helmet(p):
    q = local("head", p)
    shell = egg(q, [0, 0.022, -0.012], [0.112, 0.128, 0.140])
    ears = smin(egg(q, [0.078, -0.045, -0.014], [0.034, 0.062, 0.058]), egg(q, [-0.078, -0.045, -0.014], [0.034, 0.062, 0.058]), 0.01)
    d = smin(shell, ears, 0.035)
    d = smax(d, -egg(q, [0, -0.022, 0.150], [0.092, 0.062, 0.110]), 0.012)       # the opening for the goggles
    d = smax(d, -egg(q, [0, -0.115, 0.075], [0.070, 0.090, 0.110]), 0.012)       # and the face
    d = smax(d, -egg(q, [0, -0.135, -0.05], [0.066, 0.060, 0.090]), 0.012)       # and the neck
    peak = egg(q, [0, 0.062, 0.105], [0.078, 0.010, 0.034])
    return smin(d, peak, 0.018)


def goggles(p):
    q = local("head", p)
    r = np.sqrt(q[..., 0] ** 2 + (q[..., 2] + 0.005) ** 2)
    d = np.abs(r - 0.112) - 0.012
    tall = (np.abs((q[..., 0]) / 0.096) ** 2.6 + np.abs((q[..., 1] - 0.008) / 0.050) ** 2.6) ** (1 / 2.6) - 1
    nose = -egg(q, [0, -0.048, 0.11], [0.021, 0.030, 0.05])
    return smax(smax(d, tall * 0.05, 0.010), np.maximum(nose, 0.02 - q[..., 2]), 0.008)


def face(p):
    q = local("head", p)
    d = smin(egg(q, [0, 0.0, -0.004], [0.078, 0.108, 0.094]), egg(q, [0, -0.072, 0.034], [0.050, 0.046, 0.056]), 0.03)
    d = smin(d, egg(q, [0, -0.032, 0.100], [0.013, 0.024, 0.020]), 0.012)         # nose
    d = smin(d, egg(q, [0, -0.074, 0.084], [0.024, 0.011, 0.011]), 0.010)         # mouth
    a, b = world("head", [0, -0.05, -0.02]), world("torso", [0, SPINE + 0.03, 0.01])
    return smin(d, rod(p, a, b, 0.060), 0.03)


# --- weights: which bones carry a point, blended round each joint

def bend(p, joint, a, b, band):
    """0 on bone a's side of a joint, 1 on b's: across the plane that halves the bend."""
    ya, yb = rest[a][0][1], rest[b][0][1]
    n = ya + yb
    n = n / np.linalg.norm(n)
    return step(-band, band, (p - joint) @ n)


def nearest(p, group):
    """0 where the front limb is nearer, 1 for the back one."""
    ds = []
    for s in "fb":
        d = np.full(len(p), 9.0)
        for bone, length in group:
            d = np.minimum(d, limb(local(bone + "_" + s, p), length, [(0, 0), (1, 0)]))
        ds.append(d)
    return ds


def weigh(part, p):
    w = np.zeros((len(p), len(BONES)))
    at = {b: i for i, b in enumerate(BONES)}
    if part == TROUSERS:
        df, db = nearest(p, [("thigh", THIGH), ("shin", SHIN)])
        back = step(-0.03, 0.03, df - db)
        q = local("pelvis", p)
        for s, share in (("f", 1 - back), ("b", back)):
            hip = rest["thigh_" + s][1]
            leg = step(-0.05, 0.11, (p - hip) @ (rest["thigh_" + s][0][1] - 0.35 * rest["pelvis"][0][1]))
            knee = bend(p, rest["shin_" + s][1], "thigh_" + s, "shin_" + s, 0.055)
            w[:, at["thigh_" + s]] += share * leg * (1 - knee)
            w[:, at["shin_" + s]] += share * leg * knee
            w[:, at["pelvis"]] += share * (1 - leg)
    elif part == JACKET:
        q = local("torso", p)
        up = step(-0.06, 0.16, q[:, 1])
        df, db = nearest(p, [("upper", UPPER), ("fore", FORE)])
        for s, d, o in (("f", df, 1), ("b", db, -1)):
            mine = (df < db) if s == "f" else (df >= db)
            sh = rest["upper_" + s][1]
            out = (p - sh) @ rest["upper_" + s][0][1]
            arm = step(-0.045, 0.075, out) * step(0.125, 0.085, d) * mine
            elbow = bend(p, rest["fore_" + s][1], "upper_" + s, "fore_" + s, 0.045)
            w[:, at["upper_" + s]] += arm * (1 - elbow)
            w[:, at["fore_" + s]] += arm * elbow
        left = 1 - w.sum(1)
        w[:, at["torso"]] += left * up
        w[:, at["pelvis"]] += left * (1 - up)
    elif part in (BOOT, BINDING):
        front = np.linalg.norm(p - rest["foot_f"][1], axis=1) < np.linalg.norm(p - rest["foot_b"][1], axis=1)
        w[:, at["foot_f"]] = front
        w[:, at["foot_b"]] = ~front
        if part == BOOT:                       # the shaft gives with the shin
            for s, m in (("f", front), ("b", ~front)):
                soft = 0.5 * step(-0.02, 0.12, local("foot_" + s, p)[:, 1]) * m
                w[:, at["shin_" + s]] = soft
                w[:, at["foot_" + s]] -= soft
    elif part == GLOVE:
        front = np.linalg.norm(p - rest["hand_f"][1], axis=1) < np.linalg.norm(p - rest["hand_b"][1], axis=1)
        w[:, at["hand_f"]] = front
        w[:, at["hand_b"]] = ~front
    elif part == FACE:
        neck = step(-0.17, -0.09, local("head", p)[:, 1])
        w[:, at["head"]] = neck
        w[:, at["torso"]] = 1 - neck
    else:
        w[:, at["head"]] = 1
    return w


def region(part, p):
    """Which piece of a part a point belongs to: each has its own coordinates to paint in."""
    if part == JACKET:
        w = weigh(part, p)
        df, db = nearest(p, [("upper", UPPER), ("fore", FORE)])
        return np.where(1 - w[:, 9:13].sum(1) > 0.5, 0, np.where(df < db, 1, 2))
    if part == TROUSERS:
        w = weigh(part, p)
        df, db = nearest(p, [("thigh", THIGH), ("shin", SHIN)])
        return np.where(df < db, 0, 2) + (w[:, 5:7].sum(1) > 0.5)
    return np.zeros(len(p), int)


def place(part, p, of):
    """Where on its piece a point is, for the shader's paint (x, y, z, extra)."""
    if part == JACKET:
        out = np.c_[local("torso", p), np.ones(len(p))]
        for k, s in ((1, "f"), (2, "b")):
            out[of == k] = np.c_[local("upper_" + s, p) * [1, -1, 1], np.zeros(len(p))][of == k]
        return out
    if part == TROUSERS:
        out = np.zeros((len(p), 4))
        for k, bone in enumerate(("thigh_f", "shin_f", "thigh_b", "shin_b")):
            out[of == k] = np.c_[local(bone, p), np.full(len(p), 1 if k < 2 else -1)][of == k]
        return out
    if part in (BOOT, BINDING, GLOVE):
        b = "hand_" if part == GLOVE else "foot_"
        front = np.linalg.norm(p - rest[b + "f"][1], axis=1) < np.linalg.norm(p - rest[b + "b"][1], axis=1)
        return np.c_[np.where(front[:, None], local(b + "f", p), local(b + "b", p)), np.zeros(len(p))]
    return np.c_[local("head", p), np.zeros(len(p))]


# --- to a mesh

def field(f, lo, hi, cell):
    axes = [np.arange(a, b + cell, cell) for a, b in zip(lo, hi)]
    out = np.empty([len(a) for a in axes], np.float32)
    yz = np.stack(np.meshgrid(axes[1], axes[2], indexing="ij"), -1)
    for i, x in enumerate(axes[0]):
        out[i] = f(np.concatenate([np.full(yz.shape[:2] + (1,), x), yz], -1))
    return out


def gradient(f, p, e=0.004):
    g = np.stack([f(p + d) - f(p - d) for d in np.eye(3) * e], -1)
    return g / np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-9)


PARTS = [  # part, its field, cell (m), triangles to keep, the bones it lies round
    (JACKET, jacket, 0.011, 3400, ["torso", "upper_f", "upper_b", "fore_f", "fore_b", "hand_f", "hand_b", "head"]),
    (TROUSERS, trousers, 0.011, 2800, ["pelvis", "thigh_f", "thigh_b", "shin_f", "shin_b", "foot_f", "foot_b"]),
    (BOOT, boots, 0.009, 900, ["foot_f", "foot_b"]),
    (BINDING, bindings, 0.006, 1300, ["foot_f", "foot_b"]),
    (GLOVE, gloves, 0.006, 1100, ["hand_f", "hand_b"]),
    (HELMET, helmet, 0.007, 900, ["head"]),
    (GOGGLES, goggles, 0.005, 400, ["head"]),
    (FACE, face, 0.007, 500, ["head", "torso"]),
]


def everything(p):
    d = np.full(p.shape[:-1], 9.0)
    for part, f, *_ in PARTS:
        d = np.minimum(d, f(p))
    return d


def digits():
    pic = Image.new("L", (256, 96), 0)
    d = ImageDraw.Draw(pic)
    font = ImageFont.truetype("fonts/Inter-Variable.ttf", 100)
    font.set_variation_by_axes([32, 800] if len(font.get_variation_axes()) == 2 else [800])
    for i in range(4):
        x0, y0, x1, y1 = font.getbbox(str(i + 1))
        d.text((i * 64 + 32 - (x0 + x1) / 2, 48 - (y0 + y1) / 2), str(i + 1), 255, font)
    return pic.tobytes()


def main():
    verts, tris, bones, weights = [], [], [], []
    n = 0
    for part, f, cell, keep, round_ in PARTS:
        c = np.array([rest[b][1] for b in round_])
        pad = 0.36 if len(round_) > 2 else 0.24
        lo, hi = c.min(0) - pad, c.max(0) + pad
        v, t, _, _ = marching_cubes(field(f, lo, hi, cell), 0.0, spacing=(cell,) * 3)
        v = (v + lo).astype(np.float32)
        t = t[:, ::-1]
        v, t = fast_simplification.simplify(v, t.astype(np.int32), target_count=keep)
        v = v.astype(float)
        # a triangle lies on one piece only: points on a border are doubled
        piece = region(part, v[t].mean(1))
        pairs, t = np.unique(np.c_[t.ravel(), np.repeat(piece, 3)], axis=0, return_inverse=True)
        t = t.reshape(-1, 3)
        v, piece = v[pairs[:, 0]], pairs[:, 1]
        g = gradient(f, v)
        v = v - g * np.clip(f(v), -0.01, 0.01)[:, None]          # back onto the true surface
        g = gradient(f, v)
        # Godot's front faces are clockwise
        face_n = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
        if np.mean(np.sum(face_n * g[t[:, 0]], 1) > 0) > 0.5:
            t = t[:, ::-1]
        # how open to the light: how fast the rest of the body falls away
        shade = np.ones(len(v))
        for d in (0.03, 0.07, 0.14):
            shade -= 0.42 * np.clip(1 - everything(v + g * d) / d, 0, 1)
        w = weigh(part, v)
        top = np.argsort(-w, 1)[:, :4]
        tw = np.take_along_axis(w, top, 1)
        tw /= tw.sum(1, keepdims=True)
        at = place(part, v, piece)
        verts.append(np.c_[v, g, np.full(len(v), part), np.clip(shade, 0, 1), at])
        bones.append(top)
        weights.append(tw)
        tris.append(t + n)
        n += len(v)
        print("part %d: %d points, %d triangles" % (part, len(v), len(t)))
    verts, tris = np.concatenate(verts), np.concatenate(tris)
    out = struct.pack("<II", n, len(tris))
    for b in BONES:
        out += np.r_[rest[b][0].ravel(), rest[b][1]].astype("<f4").tobytes()
    out += verts.astype("<f4").tobytes()
    out += np.concatenate(bones).astype("<i4").tobytes()
    out += np.concatenate(weights).astype("<f4").tobytes()
    out += tris.astype("<i4").tobytes()
    out += digits()
    with open(sys.argv[2], "wb") as f:
        f.write(gzip.compress(out, 9, mtime=0))
    print("%d points, %d triangles" % (n, len(tris)))


main()
