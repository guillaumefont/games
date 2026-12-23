"""Draws Skidit's shared drift circuits as a walk of straights and arcs, and prints (or writes) their
control points for scripts/tracks.gd.

Guillaume, 2026-12-18: "I want tighter bends and hairpins"; then 2026-12-19, after playing them:
"too many small curves, that you can't really drift around ... long curves, hairpins, continuous
curves, not small sections". So each circuit is a few long arcs linked straight into each other,
and two hairpins, each fed by a long bend winding tighter into it (that is where a drift sheds the
speed for it: full lock brakes, Sim TUNING lock_brake). No short kinks.

S(length[, fit]) = straight (m); A(radius, degrees) = arc, + turns left on screen (toward -y).
The last arc's angle is set so the loop turns once (or not at all: a figure of eight); two straights (the two marked fit=True, or
else the pair that changes least) are lengthened to close it. The game runs the points through its
spline and curvature blur (Sim._smooth_bends): an 18 m hairpin comes out ~16 m.

    python3 tools/tracks/draw.py            # lengths, closest stretches, preview in /tmp/tracks.png
    python3 tools/tracks/draw.py --apply    # also write the points into scripts/tracks.gd
"""
import math
import re
import sys

import numpy as np

def S(L, fit=False): return ("S", float(L), fit)
def A(R, deg): return ("A", float(R), float(deg))

def walk(segs, extra):
    x = np.zeros(2); h = 0.0; dense = [x.copy()]
    for idx, s in enumerate(segs):
        if s[0] == "S":
            L = s[1] + extra.get(idx, 0.0)
            d = np.array([math.cos(h), -math.sin(h)])
            n = max(1, int(L))
            for k in range(1, n + 1): dense.append(x + d * L * k / n)
            x = x + d * L
        else:
            R, a = s[1], math.radians(s[2]); sg = 1.0 if a > 0 else -1.0
            c = x + R * sg * np.array([-math.sin(h), -math.cos(h)])
            m = max(2, int(R * abs(a)))
            for k in range(1, m + 1):
                hh = h + a * k / m
                dense.append(c - R * sg * np.array([-math.sin(hh), -math.cos(hh)]))
            x = dense[-1].copy(); h += a
    return np.array(dense), x

def close(segs):
    """The last arc's angle makes the headings add up to one turn; then the two straights whose
    lengths change least (none shorter than 10 m) close the loop."""
    segs = list(segs)
    turn = sum(s[2] for s in segs if s[0] == "A")
    goal = 360.0 * round(turn / 360.0)  # 0 for a figure of eight: the road crosses itself
    last = max(i for i, s in enumerate(segs) if s[0] == "A")
    segs[last] = ("A", segs[last][1], segs[last][2] + goal - turn)
    e0 = walk(segs, {})[1]
    sidx = [i for i, s in enumerate(segs) if s[0] == "S"]
    if sum(1 for i in sidx if segs[i][2]) == 2:
        sidx = [i for i in sidx if segs[i][2]]
    best = None
    for a in sidx:
        for b in sidx:
            if b <= a: continue
            ea = walk(segs, {a: 1.0})[1] - e0; eb = walk(segs, {b: 1.0})[1] - e0
            M = np.array([ea, eb]).T
            if abs(np.linalg.det(M)) < 0.2: continue
            da, db = np.linalg.solve(M, -e0)
            if segs[a][1] + da < 10 or segs[b][1] + db < 10: continue
            cost = max(abs(da), abs(db))
            if best is None or cost < best[0]: best = (cost, {a: da, b: db})
    assert best, "no pair of straights closes the loop"
    return segs, best[1]
def points(segs):
    """control points: every ~12 m along the walked path (dense enough that the spline follows the arcs)"""
    segs, L = close(segs)
    d, _ = walk(segs, L)
    seg = np.linalg.norm(np.diff(d, axis=0), axis=1)
    cum = np.concatenate([[0], np.cumsum(seg)])
    n = int(cum[-1] // 12)
    out = []
    for k in range(n):
        s = cum[-1] * k / n
        j = np.searchsorted(cum, s) - 1
        j = max(0, min(j, len(d) - 2))
        out.append(d[j])
    return out, segs, L, d


TR = {}


def T(name, *segs):
    TR[name] = segs


# --- the circuits ---------------------------------------------------------------------------------
T("driftpark",
  S(200), A(65, 90), S(110), A(45, 40), A(16, 125),  # long left, winding into the first hairpin
  S(25), A(48, -95),                                       # a long right...
  A(48, 110),                                              # ...flowing into a long left...
  A(38, -150),                                             # ...into a long right
  S(50), A(55, 40), A(16, 130),                            # winding into the second hairpin
  S(80), A(70, 70))                                  # a sweeper home
# Figures of eight (Guillaume, 2026-12-23: "I would like circuits ... to come over one another"): the
# far straight goes over the start straight, on a bridge on tarmac and by a jump on dirt
# (Sim._find_bridges). It needs ~70 m of straight either side of the crossing for the ramps, and the
# crossing past the grandstand (100 m from the start line).
T("harbourhook",
  S(247.21, True), A(74, 71), A(75, 68), A(44, 81), A(56, 42),  # the carousel: one long left
  S(205.91, True), A(42, -108), S(27.5), A(48, 72), S(18.91), A(60, -123),  # over the start straight, linked bends
  S(69.1), A(58, -35), A(19, -59.35), S(54.64), A(59, -8.65))  # winding into the hook, and home
T("snowsnake",
  S(150, True), A(50, 90),
  S(125), A(40, 30), A(18, 140),                      # first hairpin -> 260
  S(20), A(45, -90),                                       # -> 170
  A(55, 80), A(55, -80),                        # the snake -> 210
  A(40, -80),                                              # a long right -> 90
  S(50), A(45, 30), A(18, 140),                            # second hairpin -> 260
  S(60, True), A(60, 100))
T("pinering",
  S(250, True), A(75, -278), S(191, True),                 # the keyhole: one long right, then over
  A(71, 137), S(87), A(68, -50), A(56, 71), A(38, 90),     # fast sweepers and a tight left home
  S(52), A(85, 30))
T("mesa",
  S(223.9, True), A(59, 104), A(46, 17), A(19, 75.8), A(60, 64),  # long left into a hairpin
  S(200.81, True), A(53, -161), S(17.48), A(56, 104), S(17.57), A(51, -111), A(45, -105),  # over, then linked bends
  S(24.15), A(83, 12.2))
T("quarrysweep",                                           # dirt only
  S(170, True), A(85, 171), S(12), A(85, 103),             # one huge left round the pit
  S(170, True), A(56, -123), A(67, 56), A(61, -155),       # the jump, then sweepers
  S(42), A(85, -52))

T("glacier",                                               # ice only: the tunnel, then a slalom
  S(238.01, True), A(74, 63), A(62, 135), A(62, 58),       # one long left, back over the tunnel's roof
  S(300.21, True), A(54, -133), S(29.67), A(63, 68), S(15.42), A(53, -97), S(24.28), A(60, 51),
  S(18.71), A(54, -140), S(51.54), A(26, -42.9), S(60.29), A(65, 37.9))
T("polarring",                                             # ice only
  S(299.77, True), A(78, 114), A(52, 68), A(59, 68),       # the ring, over the tunnel's roof
  S(159.5, True), A(58, -95), S(27.13), A(61, 80), S(29.61), A(56, -182), S(23.35), A(74, -53))

# --- report / apply -------------------------------------------------------------------------------
if __name__ == "__main__":
    from PIL import Image, ImageDraw
    apply = "--apply" in sys.argv
    src = open("scripts/tracks.gd").read()
    ims = []
    for name, segs in TR.items():
        pts, sg, L, d = points(segs)
        seg = np.linalg.norm(np.diff(d, axis=0), axis=1)
        al = np.concatenate([[0], np.cumsum(seg)])
        length = al[-1]
        al, d = al[:-1], d[:-1]
        best = 1e9
        for i in range(0, len(d), 3):
            dd = np.hypot(*(d - d[i]).T)
            sep = np.abs(al - al[i])
            sep = np.minimum(sep, length - sep)
            dd[sep < 120] = 1e9
            best = min(best, dd.min())
        print("%s: %d m, straights changed %s, closest other stretch %.0f m" % (
            name, length, " ".join("%d:%+.0f" % (k, v) for k, v in L.items()), best))
        lo, hi = d.min(0) - 30, d.max(0) + 30
        im = Image.new("RGB", tuple(((hi - lo) * 1.5).astype(int)), "#557f3e")
        dr = ImageDraw.Draw(im)
        for p in d[::2]:
            q = (p - lo) * 1.5
            dr.ellipse([q[0] - 12, q[1] - 12, q[0] + 12, q[1] + 12], fill="#a68559")
        q = (d[0] - lo) * 1.5
        dr.rectangle([q[0] - 2, q[1] - 14, q[0] + 2, q[1] + 14], fill="black")
        dr.text((5, 5), name, fill="white")
        ims.append(im)
        if apply:
            # to a tenth of a metre (the older two stay as they were drawn, to the metre)
            nd = 0 if name in ("driftpark", "snowsnake") else 1
            txt = '"points": [%s],' % ", ".join("[%g, %g]" % (round(p[0], nd) + 0.0, round(p[1], nd) + 0.0) for p in pts)
            src, k = re.subn(r'("id": "%s".*?\n\t\t)"points": \[\[.*?\]\],' % name,
                             lambda m: m.group(1) + txt, src, count=1, flags=re.S)
            assert k == 1, name
    if apply:
        open("scripts/tracks.gd", "w").write(src)
    m = Image.new("RGB", (sum(i.width for i in ims), max(i.height for i in ims)), "white")
    x = 0
    for i in ims:
        m.paste(i, (x, 0))
        x += i.width
    m.save("/tmp/tracks.png")
