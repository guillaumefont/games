#!/usr/bin/env python3
"""The broadcasts' sound (believable cutscenes): station idents, the news's music bed, the briefing room's tone and
the newsreel's projector, played by the same CC0 orchestra as the faction themes (tools/score.py over VSCO 2 CE)
plus a little synthesis. Only the rendered files ship.

    python3 tools/stings.py <vsco-2-ce dir> [cue ...]     ->  godot/sfx/story/<cue>.ogg

Cues: see CUES at the bottom. Loops (the bed, the room tone, the projector) wrap their tails onto their starts."""
import os, sys
import numpy as np
import score
from score import Mix, I, tune, hall, master, write_ogg, mtof, SR

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), "sfx", "story")
rng = np.random.default_rng(5)


def one_shot(mx, ir, tail=1.2):
    """A sting: the calm layer through the hall, its reverb tail kept (no loop wrap), faded at the very end."""
    x = mx.dry[0] + score.conv(mx.wet[0], ir)
    n = int((mx.len + tail) * SR); x = x[:n]
    f = int(0.4 * SR); x[-f:] *= np.linspace(1, 0, f)[:, None]
    return x


# ------------------------------------------------------------------ Meridian News: bright, proud, Directorate brass
def meridian_ident():
    """Timpani roll into a rising Bb call, the band hitting the last chord with a cymbal. About 3 s."""
    mx = Mix(132, 6)
    for k in range(8): mx.note('timp', k * .125, 46, .25, .25 + k * .05, (1, 0), 0, .3, hum=False)
    call = [(1, 65, .5), (1.5, 70, .5), (2, 74, .5), (2.5, 77, 2.5)]
    tune(mx, 'tpt', call, 0, .85, (1, 0), .15, .35)
    tune(mx, 'tpt', [(b, m - 4 if m != 77 else 74, d) for b, m, d in call], 0, .7, (.8, 0), -.15, .35)
    for m in (46, 53, 58, 62, 65): mx.note('tbn' if m < 60 else 'hn', 2.5, m, 2.5, .75, (.8, 0), 0, .4)
    mx.note('timp', 2.5, 46, 2, .9, (1, 0), 0, .4, hum=False)
    mx.note('crash', 2.5, 60, 3, .55, (.6, 0), .2, .5, hum=False)
    for k, m in enumerate((82, 86, 89, 94)): mx.note('glock', 2.5 + k * .25, m, 1, .35, (.5, 0), .4, .6)
    return master(one_shot(mx, hall(2.2, 6500)), .16)


def meridian_outro():
    """The ident's last bars as a cadence: F, then home to Bb. About 2.5 s."""
    mx = Mix(120, 4)
    for m in (53, 60, 65, 69, 72): mx.note('tbn' if m < 60 else 'hn', 0, m, 1, .6, (.8, 0), 0, .4)
    tune(mx, 'tpt', [(0, 72, 1), (1, 74, 3)], 0, .75, (1, 0), .1, .35)
    for m in (46, 53, 58, 62, 65): mx.note('tbn' if m < 60 else 'hn', 1, m, 3, .7, (.8, 0), 0, .4)
    mx.note('timp', 1, 46, 2, .8, (1, 0), 0, .4, hum=False)
    mx.note('susp', 1, 60, 3, .35, (.5, 0), -.2, .5, hum=False)
    return master(one_shot(mx, hall(2.2, 6500), 1.0), .14)


def meridian_bed():
    """Under the anchor: quiet, purposeful strings ticking in eighths over a slow Bb progression. A 16 s loop."""
    prog = ['Bb', 'Gm', 'Eb', 'F']; mx = Mix(120, 32)
    for i, c in enumerate(prog):
        bass, pcs = score.chord(c); b0 = i * 8
        mx.note('vc', b0, score.near(bass, 38), 8, .4, (1, 0), -.3, .35, att=.3)
        for k in range(16):
            m = score.voicing(pcs, 62)[k % 3]
            mx.note('vln_sp', b0 + k * .5, m, .4, .28 + .08 * (k % 4 == 0), (1, 0), .25, .3)
        mx.note('hn', b0, score.voicing(pcs, 53)[1], 8, .22, (1, 0), 0, .5, att=1.0)
    mx.note('timp', 0, 46, 1, .3, (1, 0), 0, .3, hum=False)
    calm, _ = mx.render(hall(1.8, 6000))
    return master(calm, .05)


# ------------------------------------------------------------------ the briefing room and the newsreel's projector
def _noise(n, lo, hi, seed):
    r = np.random.default_rng(seed); x = r.standard_normal(n).astype(np.float32)
    return score.shape(x, lambda f: 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4))


def _loop(x, fade=1.0):
    """Crossfade a buffer's end into its start, so it loops."""
    f = int(fade * SR); w = np.linspace(0, 1, f)[:, None] if x.ndim == 2 else np.linspace(0, 1, f)
    y = x[:-f].copy(); y[:f] = y[:f] * w + x[-f:] * (1 - w)
    return y


def dace_room():
    """The flagship's operations room: the engines' hum through the hull, air in the ducts, a far radio, a clock."""
    dur = 14.0; n = int((dur + 1) * SR); t = np.arange(n) / SR
    hum = (.5 * np.sin(2 * np.pi * 47 * t) + .25 * np.sin(2 * np.pi * 94 * t + 1) + .12 * np.sin(2 * np.pi * 141 * t)) \
        * (1 + .15 * np.sin(2 * np.pi * .13 * t))
    air = _noise(n, 120, 900, 1) * .5
    x = hum * .2 + air * .5
    # a far radio: short bursts of band-limited chatter
    r = np.random.default_rng(3); chat = _noise(n, 500, 2600, 4)
    gate = np.zeros(n, np.float32)
    for s0 in r.uniform(0.5, dur - 2, 6):
        i = int(s0 * SR); L = int(r.uniform(.6, 1.6) * SR)
        e = np.sin(np.linspace(0, np.pi, L)) * (0.6 + 0.4 * np.sign(np.sin(np.linspace(0, r.uniform(20, 40), L))))
        gate[i:i + L] += e[:max(0, min(L, n - i))]
    x += chat * gate * .09
    # the wall clock
    for k in range(int(dur)):
        i = int((k + .02) * SR); L = int(.012 * SR)
        x[i:i + L] += np.hanning(L) * _noise(L, 2500, 7000, 10 + k)[:L] * .5
    st = np.stack([x, np.roll(x, 331)], 1)
    return master(_loop(st), .035)


def projector():
    """A film projector: the shutter's 24 Hz flutter, the claw's clatter, a motor whine. A 4 s loop."""
    dur = 4.0; n = int((dur + .5) * SR); t = np.arange(n) / SR
    x = _noise(n, 1500, 6000, 7) * (.5 + .5 * np.sign(np.sin(2 * np.pi * 24 * t))) * .4
    for k in range(int(n / SR * 24)):
        i = int(k / 24 * SR); L = int(.006 * SR)
        x[i:i + L] += np.hanning(L) * .6
    x += .05 * np.sin(2 * np.pi * 410 * t) * (1 + .3 * np.sin(2 * np.pi * 3 * t))
    x += _noise(n, 60, 300, 8) * .15
    st = np.stack([x, x], 1)
    return master(_loop(st, .5), .03)


def newsreel_open():
    """The newsreel's title fanfare: full brass and snare, grander and older than Meridian's. About 4.5 s."""
    mx = Mix(104, 8)
    for k in range(12): mx.note('snare', k * .167, 60, .2, .3 + k * .04, (1, 0), 0, .3, hum=False)
    call = [(2, 58, .75), (2.75, 58, .25), (3, 65, 1), (4, 70, .75), (4.75, 69, .25), (5, 70, 3)]
    tune(mx, 'tpt', call, 0, .9, (1, 0), .15, .4, shift=12)
    tune(mx, 'hn', call, 0, .75, (1, 0), -.15, .45)
    for m in (34, 46, 53, 58, 62): mx.note('tbn' if m > 40 else 'tuba', 5, m, 3, .8, (1, 0), 0, .4)
    for b in (2, 3, 4, 5): mx.note('timp', b, 46 if b != 3 else 41, 1, .7, (1, 0), 0, .4, hum=False)
    mx.note('crash', 5, 60, 3, .6, (.7, 0), .2, .5, hum=False)
    x = one_shot(mx, hall(2.6, 4500), 1.2)
    # an old optical soundtrack: narrow, a little saturated
    x = np.stack([score.shape(x[:, c], lambda f: 1 / (1 + (180 / np.maximum(f, 1)) ** 4) / (1 + (f / 5000) ** 4)) for c in range(2)], 1)
    return master(np.tanh(x * 2.2) / 2.2, .15)


# ------------------------------------------------------------------ the Valley Wire: a pirate set, a folk tune, static
def _am(x, lo=280, hi=3400, drive=1.6):
    """Through a cheap transmitter and a kitchen radio: band-limited, a little driven, close to mono."""
    m = x.mean(1) if x.ndim == 2 else x
    y = score.shape(m, lambda f: 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4))
    y = np.tanh(y * drive) / drive
    return np.stack([y, np.roll(y, 23) * .9 + y * .1], 1)


def _crackle(n, seed, rate=18.0, hiss=.05, click=.6):
    """Static: a hiss and random clicks."""
    r = np.random.default_rng(seed)
    x = _noise(n, 1200, 7000, seed) * hiss
    for i in r.integers(0, n - 200, int(n / SR * rate)):
        L = int(r.integers(20, 160)); x[i:i + L] += np.hanning(L) * r.uniform(-click, click)
    return np.stack([x, np.roll(x, 7)], 1)


def wire_ident():
    """A dial tuned through static onto the Wire's tune: a harp strum and a pizzicato fiddle in D minor. About 3.5 s."""
    mx = Mix(112, 7)
    for k, m in enumerate((50, 57, 62, 65, 69)): mx.note('harp', 1.2 + k * .06, m, 3.2, .62, (1, 0), -.2, .35)
    tune(mx, 'vln_pz', [(1.5, 69, .5), (2, 72, .5), (2.5, 74, .5), (3, 72, .25), (3.25, 69, .25), (3.5, 74, 2)], 0, .8, (1, 0), .2, .3)
    for b, m in ((1.5, 38), (2.5, 45), (3.5, 38)): mx.note('cb_pz', b, m, 1, .8, (1, 0), 0, .3)
    x = one_shot(mx, hall(1.2, 4000), .8)
    n = len(x); t = np.arange(n) / SR
    # the dial: a whistle sliding onto the station through rising static, gone when the tune starts
    f0 = 700 + 900 * np.clip(t / .7, 0, 1) ** .6 + 40 * np.sin(2 * np.pi * 5 * t)
    wh = .12 * np.sin(2 * np.pi * np.cumsum(f0) / SR) * np.clip(1 - (t - .5) / .3, 0, 1)
    y = _am(x) + np.stack([wh, wh], 1)
    y += _crackle(n, 21, 30) * np.clip(1.4 - t / .8, .35, 1)[:, None]
    f = int(.3 * SR); y[-f:] *= np.linspace(1, 0, f)[:, None]
    return master(y, .14)


def wire_outro():
    """The tune's tail: two plucked chords and a harp run down, then the carrier drops into hiss. About 2.5 s."""
    mx = Mix(112, 5)
    for b, ch in ((0, (50, 57, 62, 66)), (1, (45, 52, 57, 61)), (2, (50, 57, 62, 65))):
        for k, m in enumerate(ch): mx.note('harp', b + k * .05, m, 1.6, .58, (1, 0), -.1, .35)
    tune(mx, 'vln_pz', [(0, 74, .5), (1, 73, .5), (2, 74, 1.5)], 0, .75, (1, 0), .2, .3)
    x = one_shot(mx, hall(1.2, 4000), .8)
    n = len(x); t = np.arange(n) / SR
    y = _am(x) + _crackle(n, 22, 20) * np.clip((t - 1.4) / .6, .3, 1.2)[:, None]
    f = int(.4 * SR); y[-f:] *= np.linspace(1, 0, f)[:, None]
    return master(y, .12)


def wire_bed():
    """Under Quill: a harp turning slowly over D minor, a generator's hum and the line's hiss. A 16 s loop."""
    mx = Mix(90, 24)
    for i, ch in enumerate(((50, 57, 62, 65), (46, 53, 58, 62), (41, 48, 53, 57), (45, 52, 57, 61))):
        for k in range(6):
            mx.note('harp', i * 6 + k, ch[[0, 2, 1, 3, 2, 1][k]] + 12 * (k == 3), 2, .35 + .1 * (k == 0), (1, 0), (-.3, .3)[k % 2], .4)
    calm, _ = mx.render(hall(1.6, 4500))
    n = len(calm); t = np.arange(n) / SR
    hum = (.6 * np.sin(2 * np.pi * 50 * t) + .3 * np.sin(2 * np.pi * 100 * t)) * .02
    y = _am(calm, 220, 3600, 1.2) + np.stack([hum, hum], 1) + _crackle(n, 23, 4, .03, .12)
    return master(_loop(y), .045)


def brann_room():
    """Brann's forge: the furnace roaring behind him, fire spitting, a hammer somewhere below, the bellows. A 14 s loop."""
    dur = 14.0; n = int((dur + 1) * SR); t = np.arange(n) / SR
    roar = _noise(n, 30, 260, 31) * (1 + .25 * np.sin(2 * np.pi * .21 * t) + .1 * np.sin(2 * np.pi * .9 * t))
    air = _noise(n, 400, 2200, 32) * (.5 + .5 * np.clip(np.sin(2 * np.pi * t / 5.0), 0, 1) ** 2) * .25
    x = roar * .7 + air
    r = np.random.default_rng(33)
    for i in r.integers(0, n - 400, int(dur * 6)):
        L = int(r.integers(60, 400)); x[i:i + L] += np.hanning(L) * _noise(L, 1500, 8000, int(i))[:L] * r.uniform(.2, .7)
    # a hammer on an anvil, far off in the yard
    for k in range(4):
        i = int((1.3 + k * 3.4) * SR); L = int(.9 * SR)
        e = np.exp(-np.arange(L) / SR * 9)
        ring = (np.sin(2 * np.pi * 1180 * np.arange(L) / SR) + .6 * np.sin(2 * np.pi * 2710 * np.arange(L) / SR)) * e
        x[i:i + L] += score.shape(ring.astype(np.float32), lambda f: 1 / (1 + (f / 2500) ** 2)) * .08
    st = np.stack([x, np.roll(x, 517)], 1)
    return master(_loop(st), .04)


def wire_knock():
    """Dead air on the Wire: three knocks on a wooden door, heard down Quill's microphone. About 1.6 s."""
    n = int(1.6 * SR); t = np.arange(n) / SR; y = np.zeros(n)
    r = np.random.default_rng(77)
    for k, at in enumerate((.05, .33, .58)):
        i = int(at * SR); m = n - i; u = t[:m]
        env = np.exp(-u / .045)
        body = np.sin(2 * np.pi * (118 + 6 * k) * u) + .6 * np.sin(2 * np.pi * 243 * u + 1) + .35 * np.sin(2 * np.pi * 410 * u)
        tap = r.standard_normal(m) * np.exp(-u / .006) * .5
        y[i:] += (body * env + tap) * (.9 - .12 * k)
    x = np.stack([y, y], 1) * .5
    return master(_am(x, 200, 3400, 1.0) + _crackle(n, 31, 3, .02, .1), .07)


def overheard_ident():
    """Campaign III: no station, a dial. Static, a heterodyne whistle sweeping down, then a carrier that locks. About 2.6 s."""
    n = int(2.6 * SR); t = np.arange(n) / SR
    sweep = 2400 * np.exp(-t / .55) + 180
    ph = 2 * np.pi * np.cumsum(sweep) / SR
    whistle = np.sin(ph) * .25 * np.clip(1.6 - t, 0, 1)
    lock = np.clip((t - 1.4) / .3, 0, 1)
    hum = (np.sin(2 * np.pi * 55 * t) + .5 * np.sin(2 * np.pi * 110.4 * t) + .3 * np.sin(2 * np.pi * 164.8 * t)) * .12 * lock
    x = np.stack([whistle + hum, whistle * .9 + hum], 1)
    y = _am(x, 220, 3200, 1.3) + _crackle(n, 41, 26, .07, .4) * (1.2 - .6 * lock)[:, None]
    f = int(.3 * SR); y[-f:] *= np.linspace(1, .35, f)[:, None]
    return master(y, .1)


def overheard_bed():
    """Under an overheard voice: hiss, and under it the crystal's own hum, slowly beating. A 16 s loop."""
    n = int(16 * SR); t = np.arange(n) / SR
    hum = sum(a * np.sin(2 * np.pi * f * t + p) for a, f, p in ((.5, 55, 0), (.3, 110.25, 1), (.2, 165.5, 2), (.1, 330.5, .5)))
    hum *= .55 + .45 * np.sin(2 * np.pi * t / 8)
    y = np.stack([hum, hum], 1) * .05 + _crackle(n, 43, 6, .05, .15)
    return master(_loop(y), .04)


def cantor_room():
    """The Cantor has no room: only the crystal and the hum. Low voices in fifths, breathing. A 16 s loop."""
    n = int(16 * SR); t = np.arange(n) / SR
    y = np.zeros((n, 2))
    for k, (f, pan) in enumerate(((55, -.4), (82.5, .4), (110.2, -.2), (164.9, .2), (220.6, 0))):
        a = (.5 / (k + 1)) * (.6 + .4 * np.sin(2 * np.pi * t / (16 / (k % 3 + 1)) + k))
        v = np.sin(2 * np.pi * f * t + .3 * np.sin(2 * np.pi * 4.5 * t)) * a
        y[:, 0] += v * (1 - pan) / 2; y[:, 1] += v * (1 + pan) / 2
    shimmer = _noise(n, 3000, 9000, 47) * .015 * (.5 + .5 * np.sin(2 * np.pi * t / 4))
    y += np.stack([shimmer, np.roll(shimmer, 900)], 1)
    return master(_loop(y), .05)


CUES = {"meridian_ident": meridian_ident, "meridian_outro": meridian_outro, "meridian_bed": meridian_bed,
        "dace_room": dace_room, "projector": projector, "newsreel_open": newsreel_open,
        "wire_ident": wire_ident, "wire_outro": wire_outro, "wire_bed": wire_bed, "brann_room": brann_room,
        "wire_knock": wire_knock, "overheard_ident": overheard_ident, "overheard_bed": overheard_bed,
        "cantor_room": cantor_room}


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    score.ROOT = args[0]
    score.CACHE = os.environ.get("VSCO_CACHE", os.path.join(OUT, ".vsco_cache"))
    os.makedirs(score.CACHE, exist_ok=True); os.makedirs(OUT, exist_ok=True)
    for name in (args[1:] or list(CUES)):
        score.rng = np.random.default_rng(sum(map(ord, name)))
        write_ogg(os.path.join(OUT, name + ".ogg"), CUES[name]())
        print(name)
