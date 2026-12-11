"""Shot-first sketch of a board at real proportions (48 x 107 cm playfield + shooter lane).

Shots are drawn first as smooth curves (corners replaced by the largest arcs that fit, refused
under the minimum radius), each with a height profile; floor parts are placed around them.
Checks: turn radius, climb/descent grades, ramp-over-ramp clearance where two cross.

    python3 tools/model/sketch.py boards/src/<id>.sketch.yaml out.png [photo.jpg]
"""
import math, os, sys
import yaml
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import zmodel as zm

S = 2
K = 14 * S
M = 40 * S
FONT = '/usr/share/fonts/opentype/inter/Inter-%s.otf'
COLS = [(70, 130, 200), (220, 110, 60), (140, 90, 190), (40, 150, 120), (200, 70, 130)]
CLIMB, DESCENT, CLEAR = 0.16, 0.20, 4.0


def font(size, w='Regular'):
    try:
        return ImageFont.truetype(FONT % w, size * S)
    except OSError:
        return ImageFont.load_default()


def profile(pts, r):
    """Height along a ramp: flat lead, climb at `climb` to `peak`, hold, descend at `descent`,
    landing at `end_z` (0 = floor, or a deck height)."""
    cl = zm.cumlen(pts)
    total = cl[-1]
    lead, peak = r.get('lead', 4.0), r['peak']
    climb, desc = r.get('climb', CLIMB), r.get('descent', 0.12)
    end_z = r.get('end_z', 0.0)
    zs = []
    for s in cl:
        up = max(0.0, (s - lead) * climb)
        down = end_z + max(0.0, (total - s) * desc)
        zs.append(min(peak, up, down) if s > lead else 0.0)
    return zs


def build(desc):
    L = desc['table']['length']
    zm.L = L
    zm.ARC_C = (26.0, L - zm.ARC_R)
    notes, ramps = [], []
    for i, r in enumerate(desc.get('ramps', [])):
        rmin = zm.RAMP_R_MIN[r.get('kind', 'plastic')]
        pts, rr = zm.rounded(r['path'], r.get('r_want', 16.0), rmin, r['name'], 4.0, 0.5)
        zs = profile(pts, r)
        ramps.append(dict(r, pts=pts, z=zs, col=COLS[i % len(COLS)], rmin=rr))
        notes.append(f"{r['name']}: {zm.cumlen(pts)[-1]:.0f} cm long, tightest turn r {rr:.1f} cm, peak {max(zs):.1f} cm")
    # crossings: where two ramp centre lines pass within a ramp width, the heights must differ by CLEAR
    for a in range(len(ramps)):
        for b in range(a + 1, len(ramps)):
            ra, rb = ramps[a], ramps[b]
            worst = None
            for i in range(0, len(ra['pts']), 2):
                for j in range(0, len(rb['pts']), 2):
                    if zm.dist(ra['pts'][i], rb['pts'][j]) < 4.4:
                        dz = abs(ra['z'][i] - rb['z'][j])
                        if worst is None or dz < worst[0]:
                            worst = (dz, ra['pts'][i])
            if worst:
                ok = worst[0] >= CLEAR - 1e-6
                notes.append(f"{'ok' if ok else 'TOO LOW'}: {ra['name']} x {rb['name']} cross at "
                             f"{zm.cell_name(worst[1])}, {worst[0]:.1f} cm apart in height")
    return ramps, notes


def draw(desc, out, photo=None):
    ramps, notes = build(desc)
    L = desc['table']['length']
    TW = 52.0
    bw, bh = int(TW * K) + 2 * M, int(L * K) + 2 * M
    pw = 0
    ph_img = None
    if photo:
        ph_img = Image.open(photo).convert('RGB')
        sc = (bh - 2 * M) / ph_img.height
        ph_img = ph_img.resize((int(ph_img.width * sc), bh - 2 * M))
        pw = ph_img.width + 2 * M
    panel = 520 * S
    img = Image.new('RGB', (pw + bw + panel, bh + 40 * S), (247, 240, 226))
    d = ImageDraw.Draw(img, 'RGBA')
    if ph_img:
        img.paste(ph_img, (M, M))
        d.text((M, bh - M + 8 * S), 'your photo (structure reference)', font=font(13), fill=(110, 100, 90))
    ox = pw
    P = lambda p: (ox + M + p[0] * K, M + (L - p[1]) * K)
    ac = zm.ARC_C
    outline = [(0, 0)] + [(ac[0] + 26 * math.cos(math.radians(a)), ac[1] + 26 * math.sin(math.radians(a)))
                          for a in range(180, -1, -3)] + [(52, 0)]
    d.polygon([P(p) for p in outline], fill=(252, 248, 239), outline=(42, 110, 85), width=S)
    d.rectangle([P((48, ac[1])), P((52, 0))], fill=(236, 228, 210))
    grid = (225, 215, 196, 150)
    fs = font(10, 'SemiBold')
    for i in range(9):
        d.line([P((i * 6, 0)), P((i * 6, L))], fill=grid, width=1)
    for j in range(int(L // 8) + 1):
        d.line([P((0, j * 8)), P((48, j * 8))], fill=grid, width=1)
    for i, c in enumerate('abcdefgh'):
        d.text(P((i * 6 + 3, -1.2)), c, font=fs, fill=(170, 155, 130), anchor='mm')
    for j in range(int(L // 8) + 1):
        d.text(P((-1.6, j * 8 + 4)), str(j + 1), font=fs, fill=(170, 155, 130), anchor='mm')

    ink = (60, 70, 64)
    def poly(pts, w=0.7, col=ink, closed=False):
        q = [P(p) for p in pts]
        if closed:
            q.append(q[0])
        d.line(q, fill=col, width=max(1, int(w * K / 2.2)), joint='curve')

    # lower third (engine geometry)
    for sx in (1, -1):
        X = (lambda x: x) if sx == 1 else (lambda x: 48 - x)
        sa, sb, sc_ = (7.8, 31.0), (7.8, 23.0), (12.6, 21.5)
        d.polygon([P((X(p[0]), p[1])) for p in (sa, sb, sc_)], fill=(250, 210, 120), outline=ink)
        poly([(X(4.2), 34.0), (X(4.2), 20.0), (X(15.0), 16.3)], 0.8)
        corner = [(0.0, 26.0), (0.0, 17.2), (3.0, 16.0), (15.2, 9.6), (17.2, 7.9), (17.2, 0)]
        poly([(X(p[0]), p[1]) for p in corner], 0.8)
        piv = (X(15.2), 15.0)
        ang = math.radians(-30)
        tip = (piv[0] + sx * 7.6 * math.cos(ang), piv[1] + 7.6 * math.sin(ang))
        flipper(d, P, piv, tip, 1.25, 0.62)

    for f in desc.get('flippers', []):
        piv = f['pivot']
        a = math.radians(f['angle'])
        tip = (piv[0] + f['len'] * math.cos(a), piv[1] + f['len'] * math.sin(a))
        flipper(d, P, piv, tip, 1.1, 0.55)
        if f.get('label'):
            d.text(P((piv[0] + f.get('lx', 0), piv[1] + f.get('ly', -2.2))), f['label'], font=font(10, 'Bold'), fill=(150, 60, 40), anchor='mm')

    for z in desc.get('decks', []):
        d.polygon([P(p) for p in z['poly']], fill=(230, 214, 186, 200), outline=(150, 120, 80))
        d.text(P(z['label_at']), z['name'], font=font(11, 'Bold'), fill=(120, 90, 50), anchor='mm')

    for w in desc.get('walls', []):
        poly(w['pts'] if isinstance(w, dict) else w, 0.7)
    for c in desc.get('curves', []):
        pts, _ = zm.rounded(c['pts'], c.get('r', 20), 0, 'wall', 0, 0.5)
        poly(pts, 0.7)
    for s in desc.get('shots', []):
        pts, _ = zm.rounded(s['path'], s.get('r', 18), 0, s['name'], 0, 0.5)
        q = [P(p) for p in pts]
        for i in range(0, len(q) - 1, 2):
            d.line(q[i:i + 2], fill=(40, 150, 90, 220), width=2 * S)
        e, f = pts[-1], pts[-3]
        u = zm.norm(zm.sub(e, f)); n = zm.perp(u)
        d.polygon([P(e), P(zm.add(zm.sub(e, zm.mul(u, 1.6)), zm.mul(n, 0.8))), P(zm.sub(zm.sub(e, zm.mul(u, 1.6)), zm.mul(n, 0.8)))], fill=(40, 150, 90))
        d.text(P(s['label_at']), s['name'], font=font(10, 'Bold'), fill=(40, 110, 70), anchor='mm')
    for b in desc.get('pops', []):
        c = P(b)
        r = 2.6 * K
        d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=(240, 240, 235), outline=(170, 50, 40), width=3 * S)
    for t in desc.get('targets', []):
        c, n = t['at'], zm.norm(t['face'])
        u = zm.perp(n)
        for k in range(t.get('n', 1)):
            off = (k - (t.get('n', 1) - 1) / 2) * 2.6
            m = zm.add(c, zm.mul(u, off))
            a, b = zm.add(m, zm.mul(u, 1.1)), zm.sub(m, zm.mul(u, 1.1))
            d.line([P(a), P(b)], fill=tuple(t.get('col', (210, 60, 50))), width=int(0.9 * K))
    for s in desc.get('scoops', []):
        c = P(s['at'])
        r = 1.8 * K
        d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=(60, 50, 40), outline=(200, 170, 60), width=2 * S)
    for g in desc.get('gates', []):
        d.line([P(g[0]), P(g[1])], fill=(200, 140, 20), width=int(0.5 * K))

    # ramps last, on top: plastic as a band, wire as two rails, shaded by height
    for r in ramps:
        pts, zs = r['pts'], r['z']
        split = int(r.get('wire_from', 0.0) * len(pts)) if r.get('kind') == 'plastic' else 0
        if split:
            left, right = [], []
            for i in range(split + 1):
                a, b = pts[max(0, i - 1)], pts[min(len(pts) - 1, i + 1)]
                n = zm.norm(zm.perp(zm.sub(b, a)))
                left.append(zm.add(pts[i], zm.mul(n, 2.3))); right.append(zm.sub(pts[i], zm.mul(n, 2.3)))
            d.polygon([P(p) for p in left + right[::-1]], fill=r['col'] + (110,))
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            n = zm.norm(zm.perp(zm.sub(b, a)))
            t = min(1.0, zs[i] / 9.0)
            col = tuple(int(c * (0.55 + 0.45 * (1 - t)) + 255 * 0.0) for c in r['col'])
            wire = r.get('kind') == 'wire' or (split and i >= split)
            for sgn in (1, -1):
                d.line([P(zm.add(a, zm.mul(n, (1.5 if wire else 2.3) * sgn))), P(zm.add(b, zm.mul(n, (1.5 if wire else 2.3) * sgn)))], fill=col + (255,), width=max(2, int(0.35 * K)))
        # mouth + arrow
        m0, m1 = pts[0], pts[min(8, len(pts) - 1)]
        d.text(P(r['label_at']), r['name'], font=font(10, 'Bold'), fill=r['col'], anchor='mm')
        e = pts[-1]
        c = P(e)
        d.ellipse([c[0] - 4 * S, c[1] - 4 * S, c[0] + 4 * S, c[1] + 4 * S], fill=r['col'])

    for lab in desc.get('labels', []):
        d.text(P(lab['at']), lab['text'], font=font(lab.get('size', 9), 'SemiBold'), fill=(90, 80, 70), anchor='mm')

    # panel
    x0 = ox + bw + 6 * S
    y = M
    d.text((x0, y), desc['name'], font=font(24, 'Bold'), fill=(40, 52, 46)); y += 36 * S
    d.text((x0, y), f"48 x {L:.0f} cm playfield, shots drawn first", font=font(13), fill=(100, 110, 104)); y += 28 * S
    for line in desc.get('about', []) + [''] + notes:
        for part in wrap(line, 62):
            col = (205, 60, 45) if 'TOO LOW' in part else (40, 52, 46)
            d.text((x0, y), part, font=font(12), fill=col); y += 18 * S
    img.save(out)
    print('\n'.join(notes))


def flipper(d, P, piv, tip, r1, r2):
    k = (P((1, 0))[0] - P((0, 0))[0])
    a, b = P(piv), P(tip)
    n = zm.norm(zm.perp(zm.sub(tip, piv)))
    q = [zm.add(piv, zm.mul(n, r1)), zm.add(tip, zm.mul(n, r2)), zm.sub(tip, zm.mul(n, r2)), zm.sub(piv, zm.mul(n, r1))]
    d.polygon([P(p) for p in q], fill=(250, 200, 40), outline=(120, 90, 20))
    d.ellipse([a[0] - r1 * k, a[1] - r1 * k, a[0] + r1 * k, a[1] + r1 * k], fill=(250, 200, 40), outline=(120, 90, 20))
    d.ellipse([b[0] - r2 * k, b[1] - r2 * k, b[0] + r2 * k, b[1] + r2 * k], fill=(250, 200, 40), outline=(120, 90, 20))


def wrap(s, n):
    words, out, cur = s.split(), [], ''
    for w in words:
        if len(cur) + len(w) + 1 > n:
            out.append(cur); cur = w
        else:
            cur = (cur + ' ' + w).strip()
    out.append(cur)
    return out


if __name__ == '__main__':
    draw(yaml.safe_load(open(sys.argv[1])), sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
