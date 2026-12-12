"""Playfield plastics for a described board (Guillaume, 2026-12-12: "there is kind of a cover, that goes
from the outside of the board up to the edge of the playing area" -- "you're going to need both",
blocks and covers). Covers are raised panels over every place the ball can't reach: found by flooding
the ball's centre from the middle of the playfield, then growing that by a ball's radius (the play
area); what is left inside the cabinet is covered. Low ramp parts (under COVER_Z) cut holes in the
covers so the ramps stay visible. The game draws them as smoked plastic on posts (stage.gd _covers).

    python3 tools/model/covers.py boards/src/<id>.yaml        (after zmodel.py; rewrites boards/<id>.json)

Only numpy is needed. The result goes in the spec as runs of covered cells:
    covers: {res, z, runs: [[row, x0, x1]...], closed: [...]}   row 0 at y = 0, cells res cm
    (runs: the panels as drawn; closed: every place the ball can't reach, for the rest-point check)
"""
import json, math, os, sys
from collections import deque

import numpy as np
import yaml

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import zmodel as zm

RES = 0.25          # flood grid (cm)
BLOCK_MARGIN = 1.2  # no plastic within this of a solid block
OUT_RES = 0.25      # grid stored in the spec (cm)
COVER_Z = 4.6       # the panels' height above the playfield (cm): ramps lower than this cut them
MIN_AREA = 40.0     # smaller covered bits (cm2) are dropped: wall bodies, post tops, slivers by blocks
                    # (Guillaume, 2026-12-12: small grey patches read as leftover pieces)


def _disk(r_cells):
    k = int(math.ceil(r_cells))
    yy, xx = np.mgrid[-k:k + 1, -k:k + 1]
    return [(dy, dx) for dy, dx in zip(yy.ravel(), xx.ravel()) if dx * dx + dy * dy <= r_cells * r_cells]


def _dilate(m, r_cells):
    out = m.copy()
    H, W = m.shape
    for dy, dx in _disk(r_cells):
        src = m[max(0, -dy):H - max(0, dy), max(0, -dx):W - max(0, dx)]
        out[max(0, dy):H - max(0, -dy) if dy < 0 else H, max(0, dx):W - max(0, -dx) if dx < 0 else W] |= src
    return out


def _erode(m, r_cells):
    return ~_dilate(~m, r_cells)


def _flood(free, seed):
    seen = np.zeros_like(free)
    q = deque([seed])
    seen[seed] = True
    H, W = free.shape
    while q:
        j, i = q.popleft()
        for dj, di in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nj, ni = j + dj, i + di
            if 0 <= nj < H and 0 <= ni < W and free[nj, ni] and not seen[nj, ni]:
                seen[nj, ni] = True
                q.append((nj, ni))
    return seen


def _components(m):
    lab = np.zeros(m.shape, dtype=np.int32)
    n = 0
    for j, i in zip(*np.nonzero(m)):
        if lab[j, i]:
            continue
        n += 1
        comp = _flood(m & (lab == 0), (j, i))
        lab[comp] = n
    return lab, n


def cover_mask(b):
    xs = np.arange(0, 52 + RES / 2, RES)
    ys = np.arange(0, zm.L + RES / 2, RES)
    X, Y = np.meshgrid(xs, ys)
    top = np.array([zm.arch_y(min(x, zm.W)) if x <= zm.W else zm.arch_y(zm.W) for x in xs])
    shooter_top = getattr(zm, "SHOOTER_TOP", zm.ARC_C[1])
    inside = (Y <= top[None, :]) & ((X <= zm.W) | (Y >= shooter_top))
    plunger = (X > zm.W) & (Y < shooter_top)
    free = inside.copy()
    for kind, name, segs, r in b.floor:
        for a, c in segs:
            ax, ay = a
            abx, aby = c[0] - a[0], c[1] - a[1]
            L2 = max(1e-9, abx * abx + aby * aby)
            t = np.clip(((X - ax) * abx + (Y - ay) * aby) / L2, 0, 1)
            free &= np.hypot(X - (ax + t * abx), Y - (ay + t * aby)) > r + zm.BALL / 2
    # a ramp lower than a ball past its mouth: the ball can't get under it (its sides are walls
    # on the floor there, Board._low_sides)
    for rid, (path, z) in b.ramp_geo.items():
        cum = zm.cumlen(path)
        for p, h, s_ in zip(path, z, cum):
            if h < zm.BALL + 0.5 and s_ >= 4.0:
                free &= np.hypot(X - p[0], Y - p[1]) > zm.RAMP_HALF + 0.4 + zm.BALL / 2
    free &= _erode(inside, zm.BALL / 2 / RES)
    seed = (int(round(30 / RES)), int(round(24 / RES)))
    reach = _flood(free, seed)
    play = _dilate(reach, (zm.BALL / 2 + 0.05) / RES)
    cover = inside & ~play & ~plunger
    closed = cover.copy()          # every place the ball can't reach (G2 skips them)
    for kind, name, segs, r in b.floor:
        if kind == "bumper":
            c = segs[0][0]
            cover &= np.hypot(X - c[0], Y - c[1]) > r + 0.6      # pop caps stay uncovered
    # low ramps pass under nothing: cut the cover around them
    for rid, (path, z) in b.ramp_geo.items():
        for p, h in zip(path, z):
            if h < COVER_Z + 1.0:
                cover &= np.hypot(X - p[0], Y - p[1]) > zm.RAMP_HALF + 0.9
    # a solid block is its own cover: plastic over it left a ragged grey halo round the wood
    # (Guillaume, 2026-12-12: "clean up the leftover pieces")
    for bl in b.spec.get("blocks", []):
        inb = _in_poly(X, Y, bl["pts"])
        cover &= ~_dilate(inb, BLOCK_MARGIN / RES)
    cover = _dilate(_erode(cover, 4), 4)          # drop slivers along the walls
    lab, n = _components(cover)
    for k in range(1, n + 1):
        if (lab == k).sum() * RES * RES < MIN_AREA:
            cover[lab == k] = False
    return cover, closed


def _in_poly(X, Y, pts):
    """Cells inside a closed polygon (even-odd ray casting)."""
    inside = np.zeros(X.shape, dtype=bool)
    n = len(pts)
    for k in range(n):
        (x1, y1), (x2, y2) = pts[k], pts[(k + 1) % n]
        if y1 == y2:
            continue
        crosses = ((y1 > Y) != (y2 > Y)) & (X < x1 + (Y - y1) * (x2 - x1) / (y2 - y1))
        inside ^= crosses
    return inside


def _smooth(m, sigma):
    """Rounds the panels' outlines: a Gaussian blur of the mask, cut at half."""
    k = int(3 * sigma)
    g = np.exp(-np.arange(-k, k + 1) ** 2 / (2 * sigma * sigma))
    g /= g.sum()
    f = m.astype(float)
    f = np.apply_along_axis(lambda r: np.convolve(r, g, mode="same"), 1, f)
    f = np.apply_along_axis(lambda c: np.convolve(c, g, mode="same"), 0, f)
    return f >= 0.5


def _runs(m):
    out = []
    for j in range(m.shape[0]):
        row = m[j]
        i = 0
        while i < len(row):
            if row[i]:
                k = i
                while k < len(row) and row[k]:
                    k += 1
                out.append([j, i, k - 1])
                i = k
            else:
                i += 1
    return out


def main(src):
    desc = yaml.safe_load(open(src))
    b = zm.compile_board(desc)
    cover, closed = cover_mask(b)
    s = int(round(OUT_RES / RES))

    def down(m):
        m = m[:m.shape[0] // s * s, :m.shape[1] // s * s]
        return m.reshape(m.shape[0] // s, s, m.shape[1] // s, s).mean(axis=(1, 3)) >= 0.5
    small = _smooth(down(cover), 0.5 / OUT_RES)
    out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(src))), b.spec["id"] + ".json")
    spec = json.load(open(out))
    spec["covers"] = {"res": OUT_RES, "z": COVER_Z, "runs": _runs(small), "closed": _runs(down(closed))}
    if desc.get("table", {}).get("covers") == "hidden":
        # Guillaume, 2026-12-12: "remove blocks and cover, geometry first": the sealed zones are
        # still known (checks skip them) but no panel is drawn
        spec["covers"]["runs"] = []
    json.dump(spec, open(out, "w"), indent=1, ensure_ascii=False)
    print(f"covers: {small.sum() * OUT_RES * OUT_RES:.0f} cm2 in {len(spec['covers']['runs'])} runs -> {out}")


if __name__ == "__main__":
    main(sys.argv[1])
