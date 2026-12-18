"""Draws Skidit circuits as corners with a radius each, and prints their control points for
scripts/tracks.gd.

Guillaume, 2026-12-18: "I want tighter bends and hairpins". Spline points placed by hand kept every
bend wide (sparse points round a bend), so a circuit is now written like a track plan: corner points
(x, y in metres, screen y down, driven in order) each with the radius of its bend. The road runs
straight between corners and round each one on an arc of that radius; a hairpin is two corners close
together with a small radius. The game then runs the points through its spline and curvature blur
(Sim._smooth_bends), so bends still wind in and out without breaks; an 11 m bend comes out ~12 m.

    python3 tools/tracks/draw.py [name] [png dir]   # lengths, tightest radius, gaps, the points
"""
import math
import sys

import numpy as np

TRACKS = {}


def H(x1, y1, x2, y2, R):
    """A hairpin: two corners of radius R, pushed 2R + 1 m apart about their middle (along the
    line through them) so the two quarter turns meet in one half circle."""
    m = np.array([x1 + x2, y1 + y2]) / 2.0
    d = np.array([x2 - x1, y2 - y1], float)
    d /= np.linalg.norm(d)
    a = m - d * (R + 0.5)
    b = m + d * (R + 0.5)
    return [(a[0], a[1], R), (b[0], b[1], R)]


def T(name, *corners):
    flat = []
    for c in corners:
        flat += c if isinstance(c, list) else [c]
    TRACKS[name] = [(float(c[0]), float(c[1]), float(c[2]) if len(c) > 2 else 0.0) for c in flat]


def path(corners):
    """The road as straights and arcs: dense points every ~1 m and the spline's control points."""
    P = [np.array(c[:2]) for c in corners]
    n = len(P)
    arcs = []
    for i in range(n):
        a, v, b = P[i - 1], P[i], P[(i + 1) % n]
        d1 = (v - a) / np.linalg.norm(v - a)
        d2 = (b - v) / np.linalg.norm(b - v)
        turn = math.atan2(d1[0] * d2[1] - d1[1] * d2[0], d1 @ d2)
        R = corners[i][2]
        t = R * math.tan(abs(turn) / 2.0)
        arcs.append((v - d1 * t, v + d2 * t, d1, turn, R, t))
    dense, ctrl, problems = [], [], []
    for i in range(n):
        s0, s1, d1, turn, R, t = arcs[i]
        if R > 0 and abs(turn) > 1e-6:
            sg = 1.0 if turn > 0 else -1.0
            nrm = np.array([-d1[1], d1[0]]) * sg
            c = s0 + nrm * R
            k = max(2, math.ceil(max(abs(math.degrees(turn)) / 30.0, R * abs(turn) / 22.0)))
            m = max(2, int(R * abs(turn)))
            def at(u, c=c, s0=s0, turn=turn):
                ang = turn * u
                r = s0 - c
                return c + np.array([r[0] * math.cos(ang) - r[1] * math.sin(ang), r[0] * math.sin(ang) + r[1] * math.cos(ang)])
            ctrl += [at(u / k) for u in range(k + 1)]
            dense += [at(u / m) for u in range(m)]
            end = at(1.0)
        else:
            ctrl.append(P[i])
            end = P[i]
        nxt = arcs[(i + 1) % n][0]
        gap = np.linalg.norm(nxt - end)
        if (nxt - end) @ (P[(i + 1) % n] - P[i]) < -1e-6:
            problems.append("corners %d and %d overlap by %.0f m" % (i, (i + 1) % n, gap))
        q = max(1, math.ceil(gap / 40.0))
        ctrl += [end + (nxt - end) * u / q for u in range(1, q)]
        dense += [end + (nxt - end) * u / max(1, int(gap)) for u in range(max(1, int(gap)))]
    # drop control points closer than 4 m (arc ends meeting) to keep the spline calm
    keep = []
    for p in ctrl:
        if not keep or np.linalg.norm(p - keep[-1]) > 4.0:
            keep.append(p)
    if np.linalg.norm(keep[-1] - keep[0]) <= 4.0:
        keep.pop()
    # start the list at the corner given first (the start line)
    i0 = int(np.argmin([np.linalg.norm(p - P[0]) for p in keep]))
    keep = keep[i0:] + keep[:i0]
    return np.array(dense), keep, problems


def report(name, out=None):
    corners = TRACKS[name]
    dense, ctrl, problems = path(corners)
    seg = np.linalg.norm(np.diff(np.vstack([dense, dense[:1]]), axis=0), axis=1)
    along = np.concatenate([[0], np.cumsum(seg)])[:-1]
    length = seg.sum()
    best = 1e9
    for i in range(0, len(dense), 3):
        d = np.hypot(*(dense - dense[i]).T)
        sep = np.abs(along - along[i])
        sep = np.minimum(sep, length - sep)
        d[sep < 120] = 1e9
        best = min(best, d.min())
    tight = min(c[2] for c in corners if c[2] > 0)
    print("%s: %d m, tightest R %.0f, closest %.0f %s" % (name, length, tight, best, "; ".join(problems)))
    print('"points": [%s],' % ", ".join("[%d, %d]" % (round(p[0]), round(p[1])) for p in ctrl))
    if out:
        from PIL import Image, ImageDraw
        lo = dense.min(0) - 30
        hi = dense.max(0) + 30
        im = Image.new("RGB", tuple(((hi - lo) * 2).astype(int)), "#557f3e")
        dr = ImageDraw.Draw(im)
        for p in dense[::2]:
            q = (p - lo) * 2
            dr.ellipse([q[0] - 16, q[1] - 16, q[0] + 16, q[1] + 16], fill="#a68559")
        for i, c in enumerate(corners):
            q = (np.array(c[:2]) - lo) * 2
            dr.text((q[0] + 4, q[1] - 12), str(i), fill="black")
            dr.ellipse([q[0] - 3, q[1] - 3, q[0] + 3, q[1] + 3], fill="red")
        q = (np.array(corners[0][:2]) - lo) * 2
        dr.rectangle([q[0] - 2, q[1] - 18, q[0] + 2, q[1] + 18], fill="black")
        im.save("%s/%s.png" % (out, name))


# --- the circuits (corner x, y, radius) ---------------------------------------------------------

# The five shared drift tracks (tarmac, and their dirt versions). Each hairpin has a sweeper
# winding tighter into it on one side: full lock through it is how a drifting car sheds the speed
# for the hairpin (Sim TUNING lock_brake); a hairpin at the end of a plain straight can't be made.
T("driftpark",
  (0, 0), (170, 0, 90), (225, -30, 50), (252, -85, 30),   
  H(258, -170, 224, -170, 16),                            # ...into the hairpin
  (212, -95, 18), (150, -80, 18),                         # back down, pocket
  (110, -110, 40), (110, -170, 30),                       # up, tightening...
  H(105, -230, 71, -230, 16),                             # ...the top hairpin
  (52, -170, 22), (82, -138, 22), (30, -100, 20),                         # the S
  (-10, -150, 30), (-30, -190, 24),
  H(-40, -235, -74, -235, 16),                            # the left hairpin
  (-85, -160, 30), (-110, -90, 50), (-90, -5, 40))
T("harbourhook",
  (0, 0), (150, 0, 60), (225, -35, 42), (245, -110, 30),
  H(245, -185, 213, -185, 16),
  (200, -120, 18), (140, -105, 24), (110, -150, 30), (60, -200, 40), (-10, -215, 30),
  H(-90, -215, -90, -183, 16),
  (-20, -170, 20), (-40, -110, 22), (-100, -60, 35), (-60, -5, 40))
T("snowsnake",
  (0, 0), (140, 0, 50), (200, -30, 30),
  H(205, -95, 173, -95, 16),
  (155, -58, 18), (110, -55, 20), (80, -90, 18), (40, -60, 18), (10, -100, 18),
  (20, -160, 30), (100, -190, 40), (180, -200, 40),
  H(250, -200, 250, -232, 16),
  (170, -245, 30), (60, -260, 50), (-40, -240, 40), (-85, -170, 40), (-85, -90, 50), (-55, -25, 45))
T("pinering",
  (0, 0), (180, 0, 80), (260, 20, 60), (290, 85, 40), (275, 140, 28),
  H(270, 200, 238, 200, 16),
  (225, 140, 18), (150, 120, 20), (90, 140, 22), (80, 210, 30), (140, 270, 40), (255, 290, 24),
  (235, 345, 22), (120, 350, 60), (40, 335, 50),
  H(-55, 330, -55, 298, 16),
  (20, 275, 18), (-30, 210, 30), (-70, 150, 30), (-70, 80, 40), (-50, 25, 40))
T("mesa",
  (0, 0), (140, 0, 70), (220, -25, 50), (255, -80, 30),
  H(258, -150, 226, -150, 16),
  (215, -95, 18), (150, -90, 22), (110, -130, 18), (60, -100, 18), (20, -140, 20), (40, -200, 30),
  (130, -220, 45), (200, -240, 35),
  H(260, -255, 260, -287, 16),
  (180, -300, 40), (60, -300, 60), (-40, -275, 50), (-95, -215, 35), (-95, -150, 24), (-125, -90, 30), (-100, -25, 40))

if __name__ == "__main__":
    names = [sys.argv[1]] if len(sys.argv) > 1 and sys.argv[1] in TRACKS else list(TRACKS)
    out = sys.argv[-1] if len(sys.argv) > 1 and sys.argv[-1] not in TRACKS else None
    for nm in names:
        report(nm, out)
