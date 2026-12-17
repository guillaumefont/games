"""Plan preview of a described board: what the model builds (grid a-h x 1-16 for cell references,
floor parts, ramps shaded by height with their names, flippers and their sweeps), and the rules
checked, or the reason the board was refused.

    python3 tools/model/plan.py boards/src/<id>.yaml out.png
"""
import math, os, sys
import yaml
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import zmodel as zm

S = 3
K = 12 * S
M = 46 * S
PANEL = 640 * S
FONT = '/usr/share/fonts/opentype/inter/Inter-%s.otf'
RAMP_COL = [(96, 150, 205), (226, 120, 70), (150, 110, 190), (60, 160, 140), (200, 90, 140)]


def font(size, w='Regular'):
    try:
        return ImageFont.truetype(FONT % w, size * S)
    except OSError:
        return ImageFont.load_default()


def render(src, out, fan=None):
    desc = yaml.safe_load(open(src))
    refused = None
    try:
        b = zm.compile_board(desc)
    except zm.Refused as e:
        refused = str(e)
        b = None
    TW = 52.0
    bw, bh = int(TW * K) + 2 * M, int(zm.L * K) + 2 * M
    img = Image.new('RGB', (bw + PANEL, bh), (247, 240, 226))
    d = ImageDraw.Draw(img, 'RGBA')
    P = lambda p: (M + p[0] * K, M + (zm.L - p[1]) * K)
    # cabinet
    if b is not None and zm.SQUARE:
        outline = [(0, 0)] + [(x, zm.arch_y(x)) for x in [i * 0.5 for i in range(105)]] + [(52, 0)]
    else:
        outline = [(0, 0)] + [(zm.ARC_C[0] + zm.ARC_R * math.cos(math.radians(a)), zm.ARC_C[1] + zm.ARC_R * math.sin(math.radians(a)))
                              for a in range(180, -1, -3)] + [(2 * zm.ARC_C[0], 0)]
    d.polygon([P(p) for p in outline], fill=(252, 248, 239), outline=(42, 110, 85))
    if b is not None and b.spec.get('shooter') == 'merge':
        sh = [(48, 0), (52, 0), (52, zm.SHOOTER_KINK), (48, zm.SHOOTER_GATE[1])]
        d.polygon([P(p) for p in sh], fill=(252, 248, 239))
        for g in b.spec.get('gates', []):
            d.line([P(g['a']), P(g['b'])], fill=(205, 60, 45), width=int(5 * S))
    if not getattr(zm, 'NO_SHOOTER', False): d.rectangle([P((48, getattr(zm, 'SHOOTER_TOP', 101) if b is not None and getattr(zm, 'SHOOTER_TOP', 101) < zm.ARC_C[1] else 101)), P((52, 0))], fill=(252, 248, 239))  # the shooter lane is part of the board (Guillaume, 2026-12-17)
    fs = font(14, 'SemiBold')
    grid = (222, 212, 192)
    for i in range(9):
        d.line([P((i * 6, 0)), P((i * 6, zm.L))], fill=grid + (160,), width=S)
    for j in range(17):
        d.line([P((0, j * 8)), P((48, j * 8))], fill=grid + (160,), width=S)
    for i, c in enumerate('abcdefgh'):
        d.text(P((i * 6 + 3, -1.4)), c, font=fs, fill=(170, 155, 130), anchor='mm')
    for j in range(16):
        d.text(P((-1.9, j * 8 + 4)), str(j + 1), font=fs, fill=(170, 155, 130), anchor='mm')
    if b:
        draw_board(b, d, P, img)
    if fan:
        import json
        cols = [(40, 110, 220, 150), (220, 60, 60, 150), (120, 60, 180, 160)]
        for sh in json.load(open(fan)):
            pts = [P(p) for p in sh['pts']]
            if len(pts) > 1:
                d.line(pts, fill=cols[sh['f']] if sh['hit'] != 'none' else cols[sh['f']][:3] + (60,), width=2 * S)
    # panel
    x0 = bw + 8 * S
    y = M
    d.text((x0, y), desc['board']['name'], font=font(30, 'Bold'), fill=(40, 52, 46)); y += 44 * S
    if desc['board'].get('about'):
        d.text((x0, y), desc['board']['about'], font=font(15), fill=(100, 110, 104)); y += 34 * S
    if refused:
        d.text((x0, y), 'REFUSED', font=font(22, 'Bold'), fill=(205, 60, 45)); y += 34 * S
        for line in wrap(refused, 64):
            d.text((x0, y), line, font=font(15), fill=(40, 52, 46)); y += 22 * S
    else:
        bad = sum(1 for c in b.checks if not c[0])
        head = f'{len(b.checks)} rules checked, ' + (f'{bad} broken' if bad else 'all pass')
        d.text((x0, y), head, font=font(16, 'SemiBold'), fill=(205, 60, 45) if bad else (52, 140, 90)); y += 30 * S
        for ok, rule, detail in sorted(b.checks, key=lambda c: c[0]):
            if y > bh - 40 * S:
                d.text((x0, y), '...', font=font(13), fill=(100, 110, 104)); break
            d.text((x0, y), '✓' if ok else '✗', font=font(14, 'Bold'), fill=(52, 140, 90) if ok else (205, 60, 45))
            d.text((x0 + 18 * S, y), rule, font=font(13, 'SemiBold'), fill=(40, 52, 46))
            d.text((x0 + 18 * S, y + 17 * S), detail[:92], font=font(11), fill=(100, 110, 104))
            y += 38 * S
    img = img.resize((img.width // S, img.height // S), Image.LANCZOS)
    img.save(out)
    return b, refused


def wrap(t, n):
    out, line = [], ''
    for w in t.split():
        if len(line) + len(w) + 1 > n:
            out.append(line); line = w
        else:
            line = (line + ' ' + w).strip()
    return out + [line]


def disc(d, P, c, r, fill, outline=None, w=2):
    q = P(c)
    rr = r * K
    d.ellipse([q[0] - rr, q[1] - rr, q[0] + rr, q[1] + rr], fill=fill, outline=outline, width=w * S)


def draw_board(b, d, P, img):
    sp = b.spec
    green = (42, 110, 85)
    # painted lanes (orbits)
    for poly, k, lab in b.draw['lanes']:
        d.polygon([P(p) for p in poly], fill=(205, 228, 210, 160))
    # floor solids
    for kind, name, segs, r in b.floor:
        if kind in ('wall', 'target'):
            w = max(int(2 * max(r, 0.35) * K), 2 * S)
            for a, c in segs:
                d.line([P(a), P(c)], fill=green if kind == 'wall' else (230, 150, 40), width=w)
                disc(d, P, a, max(r, 0.35), green if kind == 'wall' else (230, 150, 40), None, 0)
                disc(d, P, c, max(r, 0.35), green if kind == 'wall' else (230, 150, 40), None, 0)
        elif kind == 'post':
            disc(d, P, segs[0][0], r, (255, 255, 255), green)
        elif kind == 'bumper':
            disc(d, P, segs[0][0], r + 0.9, (255, 255, 255), green)
            disc(d, P, segs[0][0], r * 0.8, (214, 82, 60), None)
        elif kind == 'sling':
            pts = [a for a, c in segs]
            d.polygon([P(p) for p in pts], fill=(250, 140, 115), outline=(255, 255, 255))
            d.line([P(pts[0]), P(pts[2])], fill=(214, 82, 60), width=int(0.35 * K))
    # flippers
    lw = sp['lower']
    fp = lw.get('flipper', {})
    lp, fln, frest = tuple(fp.get('pivot', zm.FLIP_L)), fp.get('len', zm.FLIP_LEN), fp.get('rest', -30)
    for right in (False, True):
        piv = (zm.W - lp[0], lp[1]) if right else lp
        flipper(d, P, piv, fln, frest, right)
    if 'upper' in sp:
        u = sp['upper']
        piv, sweep, ln = b.upper_sweep
        d.polygon([P(piv)] + [P(p) for p in sweep], fill=(214, 82, 60, 40))
        flipper(d, P, tuple(u['pivot']), u['len'], u['rest'], u['right'])
        d.text(P(add(tuple(u['pivot']), (0, -2.6))), 'U', font=font(16, 'Bold'), fill=(214, 82, 60), anchor='mm')
    d.rectangle([P((lw['corner'][-1][0], 1.6)), P((zm.W - lw['corner'][-1][0], 0))], fill=(60, 70, 100))
    # scoop, bank
    if 'scoop' in sp:
        p = tuple(sp['scoop']['p'])
        disc(d, P, p, 1.8, (60, 70, 100), (255, 255, 255))
        k = sp['scoop']['kick']
        e = add(p, zm.mul(zm.norm(k), 6))
        d.line([P(p), P(e)], fill=(60, 70, 100, 150), width=2 * S)
    # ramps, lowest first, shaded by height
    tracks = [t for t in b.tracks if t[1] == 'ramp']
    for idx, (name, kind, pts, z, h, over) in enumerate(tracks):
        col = RAMP_COL[idx % len(RAMP_COL)]
        rs = sp['ramps'][idx]
        n = len(pts)
        edges = {}
        for side in (-1, 1):
            e = []
            for k in range(n):
                a = pts[max(0, k - 1)]; c = pts[min(n - 1, k + 1)]
                nv = zm.perp(zm.norm(zm.sub(c, a)))
                e.append(zm.add(pts[k], zm.mul(nv, side * (zm.RAMP_HALF + 0.3))))
            edges[side] = e
        for k in range(n - 1):
            t = min(1.0, z[k] / 10.0)
            f = 0.45 + 0.55 * t
            fill = tuple(int(col[j] * f + 255 * (1 - f)) for j in range(3)) + (240,)
            quad = [edges[-1][k], edges[-1][k + 1], edges[1][k + 1], edges[1][k]]
            d.polygon([P(p) for p in quad], fill=fill)
        for side in (-1, 1):
            d.line([P(p) for p in edges[side]], fill=(40, 60, 70) if rs['wire'] else (255, 255, 255), width=int(0.3 * K), joint='curve')
        # arrows along it
        cum = zm.cumlen(pts)
        for s in range(14, int(cum[-1]) - 6, 22):
            k = next(i for i in range(n) if cum[i] >= s)
            a, c = pts[k], pts[min(n - 1, k + 2)]
            dv = zm.norm(zm.sub(c, a))
            tip = zm.add(a, zm.mul(dv, 1.2))
            l1 = zm.add(zm.sub(a, zm.mul(dv, 0.6)), zm.mul(zm.perp(dv), 0.9))
            l2 = zm.sub(zm.sub(a, zm.mul(dv, 0.6)), zm.mul(zm.perp(dv), 0.9))
            d.polygon([P(tip), P(l1), P(l2)], fill=(255, 255, 255))
        m = tuple(rs['mouth'])
        lab = zm.sub(m, zm.mul(tuple(rs['dir']), 4.0))
        d.text(P(lab), rs['name'], font=font(14, 'Bold'), fill=col, anchor='mm', stroke_width=3 * S, stroke_fill=(252, 248, 239))
        pk = max(range(n), key=lambda i: z[i])
        d.text(P(zm.add(pts[pk], (0, 0))), f'{z[pk]:.1f}', font=font(11, 'SemiBold'), fill=(40, 52, 46), anchor='mm')


def flipper(d, P, piv, ln, rest, right):
    a = math.radians(rest)
    dv = (math.cos(a) * (-1 if right else 1), math.sin(a))
    tip = zm.add(piv, zm.mul(dv, ln))
    n = zm.perp(dv)
    poly = [zm.add(piv, zm.mul(n, zm.FLIP_R1)), zm.add(tip, zm.mul(n, zm.FLIP_R2)),
            zm.add(tip, zm.mul(n, -zm.FLIP_R2)), zm.add(piv, zm.mul(n, -zm.FLIP_R1))]
    d.polygon([P(p) for p in poly], fill=(255, 255, 255), outline=(214, 82, 60), width=2 * S)
    disc(d, P, piv, zm.FLIP_R1, (255, 255, 255), (214, 82, 60))
    disc(d, P, tip, zm.FLIP_R2, (255, 255, 255), (214, 82, 60))


def add(a, b):
    return (a[0] + b[0], a[1] + b[1])


if __name__ == '__main__':
    b, refused = render(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
    print('REFUSED: ' + refused if refused else f'ok, {len(b.checks)} rules')
