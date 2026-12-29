"""Win rates from the outputs of tools/balance_armes.gd: python3 tools/balance_armes.py out0 out1 out2 out3"""
import sys, collections
W, win, n, t, tab = [], collections.Counter(), collections.Counter(), collections.Counter(), collections.Counter()
rows = [l.split()[1:] for f in sys.argv[1:] for l in open(f) if l.startswith('D ')]
for a, b, r, s in rows:
    for w in (a, b):
        if w not in W: W.append(w)
        n[w] += 1; t[w] += float(s)
    r = int(r); pa = .5 if r == 2 else 1 - r
    win[a] += pa; win[b] += 1 - pa; tab[a, b] += pa; tab[b, a] += 1 - pa
for a in sorted(W, key=lambda w: -win[w] / n[w]):
    print(f'{a:10} {100 * win[a] / n[a]:5.1f} % {t[a] / n[a]:4.0f} s | ' + ' '.join(f'{b[:4]}:{tab[a, b]:g}' for b in W if b != a))
