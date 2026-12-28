"""Writes the simple placeholder sounds: python3 tools/sounds.py (needs numpy)."""
import os, wave
import numpy as np
R = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'sounds')
rng = np.random.default_rng(7)
T = lambda d: np.arange(int(R * d)) / R
def low(x, k):
    n = max(1, int(k)); return np.convolve(x, np.ones(n) / n, 'same')
def noise(d): return rng.uniform(-1, 1, int(R * d))
def tone(f0, f1, d, shape=np.sin):
    t = T(d); f = f0 * (f1 / f0) ** (t / d); return shape(2 * np.pi * np.cumsum(f) / R)
def env(x, a=.002, p=4.): t = np.linspace(0, 1, len(x)); return x * np.minimum(1, t * len(x) / R / a) * (1 - t) ** p
sq = lambda x: np.sign(np.sin(x)) * .6
def save(n, x, g=.8):
    x = x / np.max(np.abs(x)) * g
    with wave.open(f'{OUT}/{n}.wav', 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((x * 32767).astype('<i2').tobytes())
def loop(x, n):   # crossfades the end into the start
    f = np.linspace(0, 1, n); y = x[:-n].copy(); y[:n] = y[:n] * f + x[-n:] * (1 - f); return y
def seq(notes, d): return np.concatenate([env(tone(f, f, d, sq) * .5 + tone(f, f, d), p=2) for f in notes])
save('fusil', env(low(noise(.13), 3), p=5) + .7 * env(tone(520, 130, .13), p=4), .55)
save('roquettes', env(low(noise(.5), 9), a=.03, p=2) + .3 * env(tone(180, 420, .5), a=.03, p=2), .6)
save('explosion', env(low(noise(.8), 14), p=3) * 2 + env(tone(110, 32, .8), p=3), .9)
save('touche', env(low(noise(.07), 2), p=5) * .5 + env(tone(900, 500, .07), p=5), .35)
save('casse', env(noise(.35), p=5) * .6 + env(tone(1400, 160, .35, sq), p=3) * .5, .7)
save('scie', loop(tone(410, 410, .5, sq) * .3 + low(noise(.5), 2) * .5, 2000), .4)
save('flammes', loop(low(noise(.9), 11), 4000), .6)
save('clic', env(tone(700, 900, .05), p=3), .35)
save('pose', env(tone(240, 90, .16), p=3) + .4 * env(noise(.16), p=9), .6)
save('gagne', seq([523, 659, 784, 1047], .13), .5)
save('perdu', seq([392, 330, 262], .2), .5)
