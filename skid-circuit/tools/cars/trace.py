"""Traces a top-down car photo into outlines for draw_cars.py, so proportions match the reference.

Guillaume, 2026-12-06, on cars drawn by eye from his reference photos: "Your renders are off,
proportions look bad". So the body outline and the dark areas (glass, vents, engine bay) are traced
from the photo: segmented, made symmetric about the car's axis, scaled to metres, simplified, and
saved as tools/cars/traced/<id>.json. The photos themselves are not kept in the repo.

    pip install opencv-python-headless
    python3 tools/cars/trace.py <id> <photo> <turn> <mode> [length_m] [nose_round_m] [--debug DIR]

turn: how to turn the photo so the nose points right (0, 90 = counter-clockwise, -90, 180).
mode: how the body separates from the background: "bright" (a light car on a dark floor),
"red" (a red/orange car), "redgrey" (red with grey stripes).
"""
import json
import os
import sys

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))


def load(path, turn, up=4):
    im = cv2.imread(path)
    im = {0: im, 180: cv2.rotate(im, cv2.ROTATE_180), 90: cv2.rotate(im, cv2.ROTATE_90_COUNTERCLOCKWISE),
          -90: cv2.rotate(im, cv2.ROTATE_90_CLOCKWISE)}[turn]
    return cv2.resize(im, None, fx=up, fy=up, interpolation=cv2.INTER_CUBIC)


def body_mask(im, mode):
    hsv = cv2.cvtColor(im, cv2.COLOR_BGR2HSV)
    g = cv2.cvtColor(im, cv2.COLOR_BGR2GRAY)
    red = (hsv[..., 1] > 110) & (hsv[..., 2] > 80) & ((hsv[..., 0] < 22) | (hsv[..., 0] > 160))
    if mode == "bright":
        m = g > 95
    elif mode == "red":
        m = red
    else:
        m = red | ((g > 120) & (hsv[..., 1] < 60))
    m = m.astype(np.uint8) * 255
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (25, 25))
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, k)
    n, lab, stats, _ = cv2.connectedComponentsWithStats(m)
    big = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    m = np.where(lab == big, 255, 0).astype(np.uint8)
    return fill_holes(m)


def fill_holes(m):
    h, w = m.shape
    ff = m.copy()
    msk = np.zeros((h + 2, w + 2), np.uint8)
    cv2.floodFill(ff, msk, (0, 0), 255)
    return m | cv2.bitwise_not(ff)


def axis_row(m):
    """The row about which the car is most symmetric."""
    ys = np.where(m.any(axis=1))[0]
    best, br = -1, 0
    for r in range(ys[0] + (ys[-1] - ys[0]) // 3, ys[-1] - (ys[-1] - ys[0]) // 3):
        h = min(r - ys[0], ys[-1] - r) + 1
        a = m[r - h + 1:r + 1][::-1].astype(bool)
        b = m[r:r + h].astype(bool)
        s = (a & b).sum() / max(1, (a | b).sum())
        if s > best:
            best, br = s, r
    return br


def symmetric(m, r, how="union"):
    h, w = m.shape
    out = np.zeros_like(m)
    span = min(r, h - 1 - r)
    top = m[r - span:r + 1]
    bot = m[r:r + span + 1][::-1]
    half = (top | bot) if how == "union" else (top & bot)
    out[r - span:r + 1] = half
    out[r:r + span + 1] = half[::-1]
    return out


def contours(m, eps, min_area):
    cs, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    out = []
    for c in cs:
        if cv2.contourArea(c) < min_area:
            continue
        a = cv2.approxPolyDP(c, eps, True)[:, 0, :]
        out.append(a)
    return out


def main():
    args = sys.argv[1:]
    debug = None
    if "--debug" in args:
        i = args.index("--debug")
        debug = args[i + 1]
        del args[i:i + 2]
    cid, path, turn, mode = args[0], args[1], int(args[2]), args[3]
    length = float(args[4]) if len(args) > 4 else 4.5
    nose_round = float(args[5]) if len(args) > 5 else 0.0
    im = load(path, turn)
    m = body_mask(im, mode)
    r = axis_row(m)
    m = symmetric(m, r)
    xs = np.where(m.any(axis=0))[0]
    x0, x1 = xs[0], xs[-1]
    ppm = (x1 - x0) / length  # pixels per metre
    cx = (x0 + x1) / 2

    def to_m(pts):
        return [[round((p[0] - cx) / ppm, 4), round((p[1] - r) / ppm, 4)] for p in pts]

    # the outline: small notches (intakes, gaps) closed over, then smoothed along its length
    mo = cv2.morphologyEx(m, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (int(0.12 * ppm) | 1,) * 2))
    mo = symmetric(fill_holes(mo), r)
    # half width at every column, spikes (mirrors, stalks, noise) removed by a wide median, then smoothed
    cols = np.arange(x0, x1 + 1)
    half = np.array([np.abs(np.where(mo[:, x])[0] - r).max() if mo[:, x].any() else 0 for x in cols], float)
    from scipy.ndimage import median_filter, gaussian_filter1d  # noqa
    half = median_filter(half, size=max(3, int(0.22 * ppm)), mode="nearest")
    half = gaussian_filter1d(half, max(1.0, 0.035 * ppm), mode="nearest")
    if nose_round:
        # the nose's last metres as a quarter ellipse (where the photo's shading lost the wing tips)
        n = int(nose_round * ppm)
        w0 = half[-n]
        for k in range(1, n + 1):
            t = k / n
            half[-n + k - 1] = w0 * np.sqrt(max(0.0, 1 - t * t)) if k < n else 0.0
    step = max(1, int(0.02 * ppm))
    top = [(cols[k], r - half[k]) for k in range(0, len(cols), step)] + [(cols[-1], r - half[-1] * 0.0)]
    top = [(cols[0], r)] + top
    body = np.array(top + [(x, 2 * r - y) for x, y in reversed(top[1:-1])], np.float32)
    # dark areas inside the body: glass, vents, engine bay (symmetrised, small specks dropped)
    g = cv2.cvtColor(im, cv2.COLOR_BGR2GRAY)
    hsv = cv2.cvtColor(im, cv2.COLOR_BGR2HSV)
    dark = ((g < 70) & (hsv[..., 1] < 140)).astype(np.uint8) * 255
    dark &= cv2.erode(m, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15)))
    dark = cv2.morphologyEx(dark, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
    dark = cv2.morphologyEx(dark, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (11, 11)))
    dark = symmetric(dark, r, "union")
    darks = contours(dark, 1.5, (0.06 * ppm) ** 2)
    out = {"source_turn": turn, "length_m": length, "body": to_m(body), "dark": [to_m(c) for c in darks],
           "width_m": round(2 * max(abs(p[1] - r) for p in body) / ppm, 3)}
    os.makedirs(os.path.join(HERE, "traced"), exist_ok=True)
    with open(os.path.join(HERE, "traced", cid + ".json"), "w") as f:
        json.dump(out, f)
    print(cid, "width", out["width_m"], "dark areas", len(darks))
    if debug:
        os.makedirs(debug, exist_ok=True)
        # the photo in the sprite's frame (metres -> 480 px/m, car centre in the middle), with and
        # without a 10 cm grid, to measure parts and to overlay the drawing on
        S = 480
        M = np.float32([[S / ppm, 0, 1200 - cx * S / ppm], [0, S / ppm, 600 - r * S / ppm]])
        norm = cv2.warpAffine(im, M, (2400, 1200))
        cv2.imwrite(os.path.join(debug, cid + "_ref.png"), norm)
        grid = norm.copy()
        for i in range(-25, 26):
            x = int(1200 + i * 0.1 * S)
            cv2.line(grid, (x, 0), (x, 1199), (0, 255, 255) if i % 5 == 0 else (90, 90, 90), 1)
            if i % 5 == 0:
                cv2.putText(grid, f"{i / 10:.1f}", (x + 3, 20), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 255), 2)
        for j in range(-12, 13):
            y = int(600 + j * 0.1 * S)
            cv2.line(grid, (0, y), (2399, y), (0, 255, 255) if j % 5 == 0 else (90, 90, 90), 1)
            if j % 5 == 0:
                cv2.putText(grid, f"{j / 10:.1f}", (3, y - 4), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 255), 2)
        cv2.imwrite(os.path.join(debug, cid + "_grid.png"), grid)
        dbg = im.copy()
        cv2.drawContours(dbg, [body.reshape(-1, 1, 2).astype(np.int32)], -1, (0, 255, 0), 3)
        cv2.drawContours(dbg, [c.reshape(-1, 1, 2) for c in darks], -1, (255, 0, 255), 3)
        cv2.line(dbg, (0, r), (dbg.shape[1], r), (255, 255, 0), 1)
        cv2.imwrite(os.path.join(debug, cid + "_trace.png"), dbg)


if __name__ == "__main__":
    main()
