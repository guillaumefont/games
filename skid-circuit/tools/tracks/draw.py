"""Draws Skidit's shared drift circuits as a walk of straights and arcs, and prints (or writes) their
control points for scripts/tracks.gd.

Guillaume, 2026-12-18: "I want tighter bends and hairpins"; then 2026-12-19, after playing them:
"too many small curves, that you can't really drift around ... long curves, hairpins, continuous
curves, not small sections". So each circuit is a few long arcs linked straight into each other,
and two hairpins, each fed by a long bend winding tighter into it (that is where a drift sheds the
speed for it: full lock brakes, Sim TUNING lock_brake). No short kinks.

S(length[, fit]) = straight (m); A(radius, degrees) = arc, + turns left on screen (toward -y).
The last arc's angle is set so the loop turns once; two straights (the two marked fit=True, or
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
    goal = 360.0 if turn > 0 else -360.0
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
T("harbourhook",
  S(170), A(65, 95), A(50, 85),                            # the carousel: one long left, tightening -> 180
  S(20), A(55, -110),                                      # a long right -> 70
  S(50), A(60, 30), A(16, 140),                            # winding into the hairpin hook -> 240
  S(30), A(55, -80),                                       # a long right... -> 160
  A(60, 110),                                              # ...into a long left -> 270
  S(60), A(70, 90))
T("snowsnake",
  S(150, True), A(50, 90),
  S(125), A(40, 30), A(18, 140),                      # first hairpin -> 260
  S(20), A(45, -90),                                       # -> 170
  A(55, 80), A(55, -80),                        # the snake -> 210
  A(40, -80),                                              # a long right -> 90
  S(50), A(45, 30), A(18, 140),                            # second hairpin -> 260
  S(60, True), A(60, 100))
T("pinering",
  S(200, True), A(80, 90),                                 # a fast sweeper -> 90
  S(60, True), A(70, 90),                                  # another -> 180
  S(80), A(50, 40), A(18, 140),                            # winding into a hairpin -> 360
  S(70), A(42, -180),                                      # the keyhole: one long right -> 180
  S(60), A(90, -35), A(90, 35), S(20), A(75, 180))                                       # a long left home
T("mesa",
  S(170), A(60, 80), A(45, 50),                      # a long left winding... -> 130
  S(80), A(18, 130),                                        # ...into a hairpin -> 260
  A(45, -150), A(45, 140), A(40, -120),                     # long linked bends through the middle -> 130
  S(40), A(50, 40), A(18, 130),                       # winding into a hairpin -> 300
  S(60), A(60, 60))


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
            txt = '"points": [%s],' % ", ".join("[%d, %d]" % (round(p[0]), round(p[1])) for p in pts)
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
