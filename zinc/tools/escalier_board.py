"""Writes boards/l_escalier.json: the board Guillaume drew with Claude on the design canvas
(2026-12-10, https://claude.ai/artifact/Vz3NiCLxpKEtn8nCYhegAc), in table centimetres (x right,
y up; the canvas generator board4.py uses the same coordinates and only squeezes the drawing).

Shots: 2 L'Escalier (left ramp, big loop over the back, S down over itself to the left inlane),
3 La Cave (floor lane up the left and along the back of the cabinet into three top lanes over two
bumpers, which drain into 7), 4 (ramp up beside 3 that arcs right inside 2's loop and joins 2),
5 (small ramp from P: right, up, back left and down into 3), 6 (right ramp, small loop, one big
wire arch to the right inlane), 7 (floor lane straight up the right edge beside the start track
to the bumpers). P is a small flipper hanging down between 2 and 3. Square top-right corner.

    python3 tools/escalier_board.py && python3 tools/boards_pack.py
"""
import json, math, os

here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def catmull(pts, n=10):
    out = []
    pts = [pts[0]] + pts + [pts[-1]]
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for k in range(n):
            t = k / n; t2 = t * t; t3 = t2 * t
            out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    out.append(pts[-2])
    return out


def offset(pl, d):
    out = []
    for i, p in enumerate(pl):
        a = pl[max(i - 1, 0)]; b = pl[min(i + 1, len(pl) - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dy) or 1
        out.append((p[0] - dy / L * d, p[1] + dx / L * d))
    return out


def plen(pl):
    return sum(math.dist(pl[i], pl[i + 1]) for i in range(len(pl) - 1))


def r2(p):
    return [round(p[0], 2), round(p[1], 2)]


# ---- the canvas geometry (board4.py) ----
R6 = [(36, 47), (38.7, 57), (41.4, 67), (44.1, 77), (45.4, 88), (45.6, 102), (45.6, 112), (45.6, 118.4), (45.41, 119.85), (44.85, 121.2), (43.96, 122.36), (42.8, 123.25), (41.45, 123.81), (40.0, 124.0), (38.55, 123.81), (37.2, 123.25), (36.04, 122.36), (35.15, 121.2), (34.59, 119.85), (34.4, 118.4), (34.59, 116.95), (35.15, 115.6), (36.04, 114.44), (37.07, 113.33), (38.02, 112.12), (38.91, 110.82), (39.73, 109.44), (40.49, 107.96), (41.19, 106.41), (41.83, 104.78), (42.41, 103.07), (42.94, 101.3), (43.41, 99.45), (43.83, 97.55), (44.2, 95.58), (44.52, 93.56), (44.8, 91.49), (45.03, 89.37), (45.22, 87.2), (45.36, 84.99), (45.47, 82.75), (45.55, 80.47), (45.58, 78.17), (45.59, 75.83), (45.56, 73.48), (45.51, 71.11), (45.43, 68.72), (45.32, 66.32), (45.19, 63.91), (45.04, 61.5), (44.87, 59.09), (44.68, 56.68), (44.47, 54.28), (44.26, 51.89), (44.03, 49.52), (43.79, 47.16), (43.54, 44.83), (43.29, 42.52), (43.03, 40.24), (42.77, 38.0), (42.51, 35.79), (42.25, 33.62), (42.0, 31.5)]
R4 = [(18.9, 66.6), (17.4, 76), (15.9, 86), (14.8, 95), (14.2, 103), (14.0, 110.5), (14.26, 112.44), (15.0, 114.25), (16.2, 115.8), (17.75, 117.0), (19.56, 117.74), (21.5, 118.0), (23.44, 117.74), (25.25, 117.0), (26.8, 115.8), (28.0, 114.25), (28.74, 112.44), (28.89, 111.8), (28.95, 110.5)]
R5 = [(24.6, 52.4), (27.4, 53.4), (29.6, 56.2), (30.0, 60.0), (28.2, 63.6), (24.8, 66.0), (20.6, 67.2), (16.8, 66.9), (14.5, 65.5), (13.8, 63.8)]
ESC = [(12, 47), (9.3, 57), (6.6, 67), (3.9, 77), (2.9, 87), (2.9, 99), (3.0, 111.0), (4.22, 116.49), (7.64, 120.96), (12.64, 123.56), (18.26, 123.8), (23.46, 121.65), (27.26, 117.5), (28.95, 112.13), (28.84, 108.0), (28.5, 105.37), (27.94, 102.74), (27.17, 100.1), (26.2, 97.47), (25.03, 94.84), (23.68, 92.21), (22.17, 89.58), (20.52, 86.95), (18.74, 84.31), (16.85, 81.68), (14.89, 79.05), (12.86, 76.42), (10.81, 73.79), (8.74, 71.16), (6.78, 68.53), (5.06, 65.89), (3.73, 63.26), (2.89, 60.63), (2.6, 58.0), (3.1, 49), (4.6, 40.5), (6, 31.5)]
C3 = [(14.4, 63.6), (11.6, 72.5), (8.0, 81.5), (4.6, 91), (2.75, 100), (2.76, 106.1), (4.12, 110.84), (6.43, 115.2), (9.61, 118.98), (13.49, 122.01), (17.93, 124.18), (22.72, 125.37), (29.0, 125.6), (31.6, 125.6)]
C7 = [(45.8, 104.0), (45.8, 92), (45.8, 78), (45.8, 64), (45.4, 55), (44.4, 48.6)]
POPS = [(36.4, 114.4), (43.4, 114.8)]
LANEX = [33.4, 38.2, 43.0, 47.8]
PF = (13.6, 57.4)


def ramp(name, path, z, half, mouth_i=0, wire=False, plastic_to=None, draw_to=None):
    """path: points; z: one height per point. The mouth sits on the first point, facing the second."""
    m = path[mouth_i]; n = path[mouth_i + 1]
    d = (n[0] - m[0], n[1] - m[1]); L = math.hypot(*d)
    out = {"name": name, "mouth": r2(m), "dir": [round(d[0] / L, 4), round(d[1] / L, 4)], "half": half,
           "path": [[round(p[0], 2), round(p[1], 2), round(h, 2)] for p, h in zip(path[mouth_i:], z[mouth_i:])],
           "wire": wire, "mouth_layers": "own"}
    total = plen(path[mouth_i:])
    if plastic_to is not None:
        out["plastic_to"] = round(plen(path[mouth_i:plastic_to + 1]) / total, 4)
    if draw_to is not None:
        out["draw_to"] = round(plen(path[mouth_i:draw_to + 1]) / total, 4)
    return out


def ramp2():
    # climbs to the left edge, loop over the back, S down over its own climb, left inlane
    z = []
    for i, p in enumerate(ESC):
        if i <= 5:
            z.append(6.0 * plen(ESC[:i + 1]) / plen(ESC[:6]))
        elif i <= 13:
            z.append(6.0 + 1.0 * (i - 5) / 8)
        elif i <= 29:
            z.append(7.0)
        else:
            z.append(7.0 * (1.0 - plen(ESC[29:i + 1]) / plen(ESC[29:])) + 0.3 * plen(ESC[29:i + 1]) / plen(ESC[29:]))
    return ramp("L'ESCALIER", ESC, z, 2.3, plastic_to=13), z


def ramp4(z2):
    # from its mouth beside 3, up and round inside 2's loop, onto 2 where its plastic ends
    path = R4[1:] + ESC[14:]
    z = []
    k = len(R4) - 1
    for i, p in enumerate(path):
        if i < k:
            z.append(7.0 * plen(path[:i + 1]) / plen(path[:k]))
        else:
            z.append(z2[14 + i - k])
    # the mouth a little lower, at the lane's entrance (clear of 2's descent overhead)
    path = [(18.3, 70.4)] + path
    z = [0.0] + z
    z[1] = 0.8
    return ramp("LE KIOSQUE", path, z, 2.3, draw_to=len(R4) - 1)


def ramp5():
    path = R5     # ends in track 3's mouth, heading down out of it
    z = [0.0, 3.0, 4.2, 4.6, 4.6, 4.6, 4.4, 4.0, 3.2, 1.6]
    r = ramp("", path, z, 2.3)
    # a small raised ramp over the middle: only a short lip on the floor, nothing behind it, so
    # shots to 3 and 4 roll on under it (Guillaume: "5 should not obstruct the way to 3 and 4")
    r.update({"mouth_back": 1.5, "mouth_front": 1.5, "roof": False})
    return r


def ramp6():
    climb = lambda y: 7.0 * max(0.0, y - 47.0) / 65.0
    z = []
    for i, p in enumerate(R6):
        if i <= 6:
            z.append(climb(p[1]))
        elif i <= 22:
            z.append(7.0 + 2.0 * (i - 6) / 16)
        else:
            y = p[1]
            if y >= 47.0:
                z.append(min(9.0, climb(y) + 4.0))
            else:
                z.append(4.0 * (y - 31.5) / 15.5)
    return ramp("LE ZINC", R6, z, 2.3, plastic_to=22)


def build():
    spec = {"id": "l_escalier", "name": "L'Escalier", "pattern": "design",
            "about": "Guillaume's design · 4 ramps · back lane to the bumpers · P flipper",
            "corner": "square", "deflectors": False}
    r2s, z2 = ramp2()
    spec["ramps"] = [r2s, ramp4(z2), ramp5(), ramp6()]
    rails, posts = [], []
    # track 3 (La Cave): floor lane up the left and along the back; the cabinet is its outer wall up top
    c3 = catmull([(15.3, 60.4)] + C3, 8)
    wl = offset(c3, 2.15); wr = offset(c3, -2.15)
    wl_in = []
    for p in wl:
        if (p[1] <= 102 and p[0] < 1.2) or (p[1] > 102 and math.hypot(p[0] - 26, p[1] - 102) > 24.6):
            break
        wl_in.append(p)
    rails.append(wl_in); rails.append(wr)
    posts += [wl[0], wr[0]]
    # track 7: floor lane up the right edge; the shooter lane wall is its right side
    c7 = catmull(C7 + [(43.8, 46.6)], 8)
    wr7 = offset(c7, -2.15)
    rails.append(wr7)
    posts.append(wr7[-1])
    # bumper pocket floor: from the end of 3 down to the right into 7
    rails.append(catmull([wr[-1], (32.7, 117.0), (32.9, 111.4), (33.6, 110.4)], 6) + [wr7[0]])
    # closed tops between neighbours, so no ball sits in the V between them: track 3's inner wall to
    # ramp 4's mouth roof, track 7's wall to ramp 6's mouth roof, ramp 2's mouth roof up to P's pivot
    rails.append([(10.9, 80.02), (17.09, 77.9)])
    rails.append([(43.26, 55.2), (37.98, 54.34)])
    rails.append([(10.02, 54.34), (12.75, 56.9)])
    # tracks 3 and 7 count as the board's orbits (they go round the back)
    k3 = min(range(len(c3)), key=lambda i: abs(c3[i][1] - 70.0))
    k7 = min(range(len(c7)), key=lambda i: abs(c7[i][1] - 58.0))
    spec["sensors"] = [{"a": r2(wl[k3]), "b": r2(wr[k3]), "kind": "orbit", "id": 0},
                       {"a": r2(wr7[k7]), "b": [48.0, round(wr7[k7][1], 2)], "kind": "orbit", "id": 1}]
    spec["rails"] = [[r2(p) for p in rl[::2] + ([rl[-1]] if len(rl) % 2 == 0 else [])] for rl in rails]
    spec["posts"] = [r2(p) for p in posts]
    spec["bumpers"] = [list(p) for p in POPS]
    spec["lanes"] = {"guides": LANEX, "y0": 117.6, "y1": 122.6}
    spec["upper"] = {"pivot": list(PF), "right": False, "len": 6.2, "rest": -74.0, "up": -24.0}
    # painted floor bands for the floor lanes
    spec["paint"] = [{"pts": [r2(p) for p in catmull(C3, 4)], "w": 3.4, "color": "e3d4ec"},
                     {"pts": [r2(p) for p in catmull(C7, 4)], "w": 3.4, "color": "f1e3b4"}]
    # shot arrows, as on the canvas
    arrows = []
    for code, mp, txt in [("2", (12.1, 48.5), ""), ("3", (14.4, 63.6), "LA CAVE"), ("4", (18.9, 66.6), ""),
                          ("7", (44.4, 48.6), ""), ("6", (36.3, 48.5), "")]:
        ang = math.degrees(math.atan2(mp[1] - 15, mp[0] - 24))
        d = (math.cos(math.radians(ang)), math.sin(math.radians(ang)))
        ip = (mp[0] - d[0] * 5.2, mp[1] - d[1] * 5.2)
        arrows.append({"p": r2(ip), "deg": round(ang, 1), "text": txt})
    spec["arrows"] = arrows
    return spec


if __name__ == "__main__":
    spec = build()
    with open(os.path.join(here, "boards", "l_escalier.json"), "w") as f:
        json.dump(spec, f, indent=1, ensure_ascii=False)
    print("boards/l_escalier.json")
