"""Writes every sound of the game: python3 tools/sounds.py (needs numpy). Nothing is sampled, so nothing to credit."""
import os, wave
import numpy as np
R = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'sounds')
rng = np.random.default_rng(7)
T = lambda d: np.arange(int(R * d)) / R


def band(x, lo, hi, soft=.35):
    """Keeps lo..hi Hz, with soft edges (in octaves)."""
    f = np.fft.rfftfreq(len(x), 1 / R); lf = np.log2(np.maximum(f, 1))
    g = 1 / (1 + np.exp(-(lf - np.log2(lo)) / soft * 4)) / (1 + np.exp((lf - np.log2(hi)) / soft * 4))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def noise(d, lo=20, hi=15000):
    x = band(rng.standard_normal(int(R * d)), lo, hi); return x / np.max(np.abs(x))


def sweep(f0, f1, d, k=1., shape=np.sin):
    t = T(d) / d; return shape(2 * np.pi * np.cumsum(f1 + (f0 - f1) * (1 - t) ** (3 * k)) / R)


def dec(x, tau, a=.001):
    t = np.arange(len(x)) / R; return x * np.minimum(1, t / a) * np.exp(-t / tau) * np.minimum(1, (len(x) / R - t) / .01)


saw = lambda p: 2 * ((p / (2 * np.pi)) % 1) - 1
sq = lambda p: np.sign(np.sin(p))
fm = lambda f, r, i, d, tau: np.sin(2 * np.pi * f * T(d) + i * np.exp(-T(d) / tau) * np.sin(2 * np.pi * f * r * T(d)))


def mix(d, *parts):
    """parts: (start in seconds, gain, samples)"""
    y = np.zeros(int(R * d))
    for at, g, x in parts:
        i = int(at * R); n = min(len(x), len(y) - i); y[i:i + n] += g * x[:n]
    return y


def room(x, tail=.25, wet=.18):
    """A short metal hall."""
    n = int(R * tail); ir = band(rng.standard_normal(n), 300, 5000) * np.exp(-np.arange(n) / R / (tail / 5)); ir /= np.sqrt(np.sum(ir ** 2))
    L = len(x) + n; w = np.fft.irfft(np.fft.rfft(x, L) * np.fft.rfft(ir, L), L); y = np.concatenate([x, np.zeros(n)]); return y + wet * w


def metal(f, d, tau):
    """A struck plate: partials that are not harmonic."""
    return sum(dec(np.sin(2 * np.pi * f * r * T(d) + r), tau / r ** .6) / r ** .5 for r in (1, 1.51, 2.27, 2.94, 4.1, 5.43))


def save(n, x, g=.8, drive=1.):
    x = np.tanh(x / np.max(np.abs(x)) * drive); x = x / np.max(np.abs(x)) * g
    with wave.open(f'{OUT}/{n}.wav', 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((x * 32767).astype('<i2').tobytes())


def loop(x, n=3200):   # crossfades the end into the start
    f = np.linspace(0, 1, n); y = x[:-n].copy(); y[:n] = y[:n] * f ** .5 + x[-n:] * (1 - f) ** .5; return y


# ---- weapons
shot = lambda lo, thump, tau: mix(.35, (0, 1, dec(noise(.3, lo, 9000), tau)), (0, .9, dec(sweep(thump * 3, thump, .25, 2), tau * 1.6)), (0, .5, dec(noise(.02, 2000, 15000), .004)))
save('fusil', room(shot(500, 110, .035), .15), .6, 1.6)
save('pistolet', room(mix(.3, (0, 1, dec(sweep(3200, 420, .22, 1.6), .06)), (0, .35, dec(sweep(1600, 210, .22, 1.6, sq), .05)))), .45)
zap = band(sq(2 * np.pi * 95 * T(.28)) * (rng.random(int(R * .28)) > .35) * noise(.28, 400, 12000), 600, 11000)
save('taser', dec(zap, .11), .5, 2)
save('pilon', room(mix(.6, (0, 1, dec(sweep(210, 42, .45, 2), .11)), (0, .5, metal(310, .5, .13)), (0, .6, dec(noise(.1, 200, 5000), .02))), .35), .9, 2)
save('mitraillette', room(mix(.2, (0, 1, dec(noise(.16, 700, 10000), .018)), (0, .8, dec(sweep(330, 130, .14, 2), .026)), (.012, .22, metal(1900, .1, .02))), .1), .55, 1.8)
save('poing', room(mix(.4, (0, 1, dec(sweep(240, 60, .3, 2), .06)), (0, .45, metal(520, .35, .07)), (0, .6, dec(noise(.06, 300, 6000), .012))), .2), .8, 1.8)
save('vent', noise(.24, 300, 2200) * np.hanning(int(R * .24)), .4)
save('roquettes', mix(.9, (0, 1, dec(noise(.12, 200, 5000), .03)), (.02, .8, noise(.8, 250, 2600) * np.exp(-T(.8) / .28) * np.minimum(1, T(.8) / .05)), (0, .5, dec(sweep(150, 60, .3), .1))), .7, 1.4)
save('canon', room(mix(1., (0, 1.2, dec(sweep(190, 34, .9, 2.5), .2)), (0, .9, dec(noise(.6, 60, 2200), .11)), (0, .5, dec(noise(.03, 1500, 12000), .006))), .5, .25), .95, 2.4)
save('rail', room(mix(1.1, (0, .9, dec(sweep(5200, 90, .5, 3, saw), .09)), (0, 1, dec(sweep(160, 38, .8, 2), .17)), (0, .5, dec(noise(.9, 2500, 12000), .16)), (.02, .3, dec(fm(880, 1.41, 6, .9, .2), .2))), .5, .3), .9, 1.8)
save('rayon', room(mix(.5, (0, 1, dec(sweep(180, 900, .4, 1, saw), .3, .05)), (0, .4, dec(noise(.4, 800, 6000), .15, .05)))), .5)
d = .8; t = T(d + .1)
save('mega', loop(np.sin(2 * np.pi * 110 * t) + .6 * saw(2 * np.pi * 220 * t) * (.7 + .3 * np.sin(2 * np.pi * 30 * t)) + .5 * fm(440, 2, 2, d + .1, 9) * .6 + .25 * noise(d + .1, 1500, 7000)), .5, 1.2)
pulse = np.zeros(int(R * .9))
for i in range(11): pulse[int(i * .08 * R):][:int(R * .07)] += dec(noise(.07, 350, 7000), .014)[:len(pulse) - int(i * .08 * R)] * (.9 + .1 * (i % 2)) + .8 * dec(sweep(300, 90, .07, 2), .022)[:len(pulse) - int(i * .08 * R)]
save('minigun', pulse[:int(.88 * R)], .6, 1.8)
t = T(.7)
save('scie', loop(.35 * saw(2 * np.pi * 390 * t) + .25 * saw(2 * np.pi * 587 * t + np.sin(2 * np.pi * 14 * t)) + .8 * noise(.7, 1500, 9000) * (.7 + .3 * np.sin(2 * np.pi * 28 * t))), .4)
t = T(1.4)
save('flammes', loop(noise(1.4, 90, 1100) * (.75 + .25 * np.sin(2 * np.pi * 5 * t) * np.sin(2 * np.pi * 7.3 * t)) + .25 * noise(1.4, 1200, 5000)), .6)
# ---- hits
save('explosion', room(mix(1.5, (0, 1.2, dec(sweep(130, 28, 1.2, 2), .26)), (0, 1, dec(noise(1.3, 40, 1600), .22)), (0, .5, dec(noise(.3, 1500, 9000), .04)), (.09, .4, dec(noise(1., 100, 900), .3))), .6, .25), .95, 2.2)
save('touche', mix(.18, (0, 1, metal(1250, .16, .028)), (0, .7, dec(noise(.05, 900, 9000), .008))), .4)
save('casse', room(mix(.9, (0, 1, dec(noise(.4, 150, 5000), .06)), (0, .9, dec(sweep(240, 48, .5, 2), .12)), *[(.02 + a, .3, metal(f, .5, .09)) for a, f in ((0, 420), (.09, 640), (.17, 530), (.28, 810))]), .4), .9, 1.9)
save('chute', room(mix(1., (0, 1.3, dec(sweep(120, 30, .8, 2), .2)), (0, .5, metal(170, .8, .2)), (.12, .5, dec(noise(.4, 80, 1500), .1)), (.2, .35, metal(260, .5, .1))), .5), .95, 2)
# ---- interface
save('clic', mix(.07, (0, 1, dec(sweep(1500, 900, .06), .012)), (0, .4, dec(noise(.02, 2000, 9000), .003))), .35)
save('pose', room(mix(.4, (0, 1, dec(sweep(260, 75, .3, 2), .06)), (.0, .45, metal(720, .3, .05)), (.07, .3, metal(980, .25, .04))), .15), .6, 1.4)
save('construit', room(mix(.9, (0, .8, metal(520, .3, .06)), (.12, .8, metal(520, .3, .06)), (.26, .6, dec(sweep(300, 80, .3, 2), .08)), *[(.3 + .07 * i, .4, dec(fm(f, 2, 1.5, .5, .1), .16)) for i, f in enumerate((784, 988, 1175))]), .25), .6)
save('non', mix(.22, (0, 1, dec(sweep(190, 150, .1, 1, sq), .06)), (.1, 1, dec(sweep(150, 120, .1, 1, sq), .06))), .25)
save('bip', dec(np.sin(2 * np.pi * 660 * T(.16)) + .3 * np.sin(2 * np.pi * 1320 * T(.16)), .05), .4)
save('depart', room(dec(np.sin(2 * np.pi * 1320 * T(.5)) + .4 * np.sin(2 * np.pi * 1980 * T(.5)), .16)), .45)
brass = lambda f, d: dec(band(saw(2 * np.pi * f * T(d)) + saw(2 * np.pi * f * 1.006 * T(d)), 80, 3200) + .4 * np.sin(np.pi * f * T(d)), d * .45, .012)
save('gagne', room(mix(1.7, *[(a, .5, brass(f, d)) for a, d, fs in ((0, .22, (392, 494)), (.15, .22, (494, 587)), (.3, 1.3, (392, 494, 587, 784))) for f in fs]), .5, .3), .55)
save('perdu', room(mix(1.6, *[(a, .5, brass(f, d)) for a, d, fs in ((0, .4, (330, 392)), (.28, .4, (294, 349)), (.56, 1., (220, 262, 330))) for f in fs]), .5, .3), .5)
# ---- crowd: many voices as filtered noise that swells
def crowd(d, k):
    y = np.zeros(int(R * d)); t = T(d)
    for i in range(k):
        f = rng.uniform(220, 900); x = band(rng.standard_normal(len(y)), f, f * 1.5, .5); x /= np.std(x)
        y += x * (.55 + .45 * np.sin(2 * np.pi * rng.uniform(.3, 1.7) * t + rng.uniform(0, 6.28))) ** 2
    return y
save('foule', loop(crowd(3.2, 14), 9600), .5)
t = T(1.8); save('clameur', room(crowd(1.8, 18) * np.minimum(1, t / .18) * np.exp(-np.maximum(0, t - .5) / .4), .5, .3), .7)
