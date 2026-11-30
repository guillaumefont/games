#!/usr/bin/env python3
"""Aurite Front's faction themes, composed in code and played by an orchestra of CC0 samples (tools/sampler.py over
VSCO 2 Community Edition) plus a few synth voices written here (the Vanguard's pulse, the Choir's voices).

Every theme is one score rendered twice on the same timeline: a calm layer and a battle layer, which the game
crossfades with the fighting (Audio.intensity). Both loop seamlessly (the reverb tail wraps to the start).

    python3 tools/score.py <vsco-2-ce dir> <out dir> [theme ...] [--preview]

writes <theme>_calm.ogg and <theme>_combat.ogg (the menu theme has no battle layer); --preview also writes <theme>_preview.ogg (calm, then the battle
layer fading in, the way a match sounds). Themes: see THEMES at the bottom. Audio.MUSIC lists which ones each faction plays."""
import os, sys, wave, subprocess
import numpy as np
from sampler import Inst, SR

ROOT = CACHE = None
_inst = {}
rng = np.random.default_rng(11)


def I(key):
    """Instruments by short name, loaded on first use."""
    if key in _inst: return _inst[key]
    V = 'VSCO 1 Percussion/'
    tim = {'1': 41.5, '2': 41.6, '3': 44.3, '4': 46.9, '5': 42.6}
    spec = {
        'tpt': ('Brass/Trumpet/sus/*.wav', {}), 'tpt_st': ('Brass/Trumpet/stac/*.wav', {}),
        'hn': ('Brass/F Horn/sus/*.wav', {}), 'hn_st': ('Brass/F Horn/stac/*.wav', {}),
        'tbn': ('Brass/Tenor Trombone/sus/*.wav', {}), 'tbn_st': ('Brass/Tenor Trombone/stac/*.wav', {}),
        'tuba': ('Brass/Tuba/sus/*.wav', {}), 'tuba_st': ('Brass/Tuba/stac/*.wav', {}),
        'vln': ('Strings/Violin Section/susVib/*.wav', {}), 'vln_sp': ('Strings/Violin Section/Spic/*.wav', {}),
        'vln_tr': ('Strings/Violin Section/Trem/*.wav', {}), 'vln_pz': ('Strings/Violin Section/Pizz/*.wav', {}),
        'vla': ('Strings/Viola Section/susvib/*.wav', {}), 'vla_tr': ('Strings/Viola Section/trem/*.wav', {}),
        'vc': ('Strings/Cello Section/susvib/*.wav', {}), 'vc_sp': ('Strings/Cello Section/spic/*.wav', {}),
        'vc_tr': ('Strings/Cello Section/trem/*.wav', {}), 'vc_pz': ('Strings/Cello Section/pizzT/*.wav', {}),
        'cb': ('Strings/Solo Contrabass/SusNV/*.wav', {}), 'cb_pz': ('Strings/Solo Contrabass/Pizz/*.wav', {}),
        'solo': ('Strings/Solo Violin/Arco Vib/*.wav', {'octave': 0}),
        'harp': ('Strings/Harp/*.wav', {'octave': 0}),
        'fl': ('Woodwinds/Flute/susvib/*.wav', {}), 'ob': ('Woodwinds/Oboe/Vib/*.wav', {}),
        'cl': ('Woodwinds/Clarinet/susLong/*.wav', {}), 'bsn': ('Woodwinds/Bassoon/sus/*.wav', {}),
        'glock': ('Percussion/Glock/*.wav', {}), 'mar': ('Percussion/Marimba/*.wav', {}),
        'timp': ('Percussion/Timpani/Timpani*_Hit_*.wav', {'pitch_of': lambda b: tim[b[7]]}),
        'snare': (V + 'drums/snare/drum3_marching/snare3_[fmp]*.wav', {'fixed': 60}),
        'bd': (V + 'drums/bass/bdrum_[fmp]*.wav', {'fixed': 60}),
        'tenor': (V + 'drums/tenor/tenor_lower/*.wav', {'fixed': 60}),
        'crash': (V + 'varMetal/Cymbals/clash/crash_hit_*.wav', {'fixed': 60}),
        'susp': (V + 'varMetal/Cymbals/susp/susp_hit_*.wav', {'fixed': 60}),
        'gong': (V + 'varMetal/Gong/gong_hit_*.wav', {'fixed': 60}),
        'anvil': (V + 'varMetal/various/brake_*.wav', {'fixed': 60}),
        'tri': ('Percussion/temp/Triangle3-Hit_*.wav', {'fixed': 60}),
        'log': (V + 'varWood/log_drum/slitdrum0_*.wav', {'fixed': 60}),
    }
    p, kw = spec[key]
    _inst[key] = Inst(ROOT, p, CACHE, name=key, **kw)
    return _inst[key]


# ------------------------------------------------------------------ the mix
class Mix:
    """Two stereo layers (calm, combat) on one timeline, each with a reverb send."""
    def __init__(self, bpm, beats, beat=1.0):
        self.spb = 60 / bpm * beat; self.len = beats * self.spb
        n = int((self.len + 8) * SR)
        self.dry = [np.zeros((n, 2), np.float32) for _ in range(2)]
        self.wet = [np.zeros((n, 2), np.float32) for _ in range(2)]

    def t(self, b): return b * self.spb

    def put(self, b, y, g=(1, 1), pan=0.0, wet=.3, dt=0.0):
        """Place audio y at beat b with gains g = (calm, combat)."""
        i = int((self.t(b) + dt) * SR)
        if i < 0 or y is None or not len(y): return
        lr = np.array([np.sqrt((1 - pan) / 2), np.sqrt((1 + pan) / 2)], np.float32) * 1.414
        for k in range(2):
            if g[k] <= 0: continue
            m = min(len(y), len(self.dry[k]) - i)
            yy = y[:m] * lr * g[k]
            self.dry[k][i:i + m] += yy; self.wet[k][i:i + m] += yy * wet

    def note(self, key, b, m, d, v=.7, g=(1, 1), pan=0.0, wet=.3, rel=.3, att=0.0, hum=True):
        """A sampled note: d in beats; a little human timing unless hum is off."""
        dt = float(rng.normal(0, .006)) if hum else 0.0
        v = float(np.clip(v * (1 + rng.normal(0, .06)), .05, 1)) if hum else v
        self.put(b, I(key).note(m, d * self.spb, v, rel, att), g, pan, wet, dt)

    def render(self, ir):
        out = []
        ln = int(self.len * SR)
        for k in range(2):
            x = self.dry[k] + conv(self.wet[k], ir)
            x[:len(x) - ln] += x[ln:]   # wrap the tail onto the start: a seamless loop
            out.append(x[:ln])
        return out


def conv(x, ir):
    n = len(x) + len(ir); F = 1 << int(np.ceil(np.log2(n)))
    y = np.stack([np.fft.irfft(np.fft.rfft(x[:, c], F) * np.fft.rfft(ir[:, c], F), F)[:len(x)] for c in range(2)], 1)
    return y.astype(np.float32)


def hall(dur=2.8, damp=5000, seed=5):
    """A stereo hall: decaying noise, darker as it fades, a short pre-delay."""
    r = np.random.default_rng(seed); n = int(dur * SR); t = np.arange(n) / SR
    out = []
    for c in range(2):
        x = r.standard_normal(n).astype(np.float32) * np.exp(-t * 6.9 / dur)
        X = np.fft.rfft(x); f = np.fft.rfftfreq(n, 1 / SR)
        x = np.fft.irfft(X / (1 + (f / damp) ** 2), n)
        x = np.concatenate([np.zeros(int(.018 * SR)), x])
        out.append(x)
    ir = np.stack(out, 1).astype(np.float32)
    return ir / np.sqrt((ir ** 2).sum() / 2) * .5


# ------------------------------------------------------------------ synth voices
def saw(f, n, det=0.0, vib=0.0, vr=5.0):
    t = np.arange(n) / SR
    ff = f * 2 ** (det / 1200) * (1 + vib * np.sin(2 * np.pi * vr * t + rng.uniform(0, 6)))
    ph = np.cumsum(ff) / SR + rng.uniform(0, 1)
    return (2 * (ph % 1) - 1).astype(np.float32)


def shape(x, curve):
    """Static filter by a magnitude curve(freqs)."""
    n = len(x); F = 1 << int(np.ceil(np.log2(n)))
    f = np.fft.rfftfreq(F, 1 / SR)
    return np.fft.irfft(np.fft.rfft(x, F) * curve(f), F)[:n].astype(np.float32)


def mtof(m): return 440 * 2 ** ((m - 69) / 12)


VOWEL = {'a': [(730, 90, 1.0), (1090, 110, .5), (2440, 160, .25)], 'o': [(570, 80, 1.0), (840, 100, .45), (2410, 160, .15)],
         'u': [(300, 60, 1.0), (870, 90, .3), (2240, 160, .1)]}


def voice(m, dur, vowel='o', n_voices=6, att=1.2, rel=1.2):
    """A wordless choir on one pitch: detuned saws with their own vibrato through vowel formants."""
    n = int((dur + rel) * SR); x = np.zeros(n, np.float32)
    for k in range(n_voices):
        x += saw(mtof(m), n, det=rng.uniform(-14, 14), vib=.006, vr=rng.uniform(4.3, 5.6))
    fm = VOWEL[vowel]
    y = shape(x, lambda f: sum(a * np.exp(-((f - c) / bw) ** 2) for c, bw, a in fm) + .02)
    t = np.arange(n) / SR
    env = np.clip(t / att, 0, 1) ** 1.5 * np.clip((dur + rel - t) / rel, 0, 1)
    y = y * env / n_voices * 2.2
    return np.stack([y, np.roll(y, 160)], 1)


def pulse(m, dur, cut=1800, v=1.0):
    """The Vanguard's machine pulse: two detuned saws, a fast filter close, a click of attack."""
    n = int((dur + .08) * SR)
    x = saw(mtof(m), n, -7) + saw(mtof(m), n, 7) + .5 * saw(mtof(m) / 2, n)
    t = np.arange(n) / SR
    y = shape(x, lambda f: 1 / (1 + (f / cut) ** 4)) * np.exp(-t / max(.03, dur * .55)) * v * .25
    return np.stack([y, y], 1)


def crystal(m, v=1.0):
    """A struck crystal: bell partials with a slow shimmer, for the living aurite."""
    n = int(3.5 * SR); t = np.arange(n) / SR; f = mtof(m)
    y = (np.sin(2 * np.pi * f * t) * np.exp(-t * 1.1) + .5 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 2.5)
         + .25 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t * 5)) * (1 + .15 * np.sin(2 * np.pi * 3.1 * t))
    y = (y * v * .22).astype(np.float32)
    return np.stack([y, np.roll(y, 90)], 1)


def rumble(dur, v=1.0, lo=70):
    """A low sub swell (the ground under the Choir)."""
    n = int(dur * SR); t = np.arange(n) / SR
    x = shape(rng.standard_normal(n).astype(np.float32), lambda f: 1 / (1 + (f / lo) ** 4))
    x *= np.sin(np.pi * np.clip(t / dur, 0, 1)) * v * 3
    return np.stack([x, x], 1)


# ------------------------------------------------------------------ harmony helpers
PC = {'C': 0, 'C#': 1, 'Db': 1, 'D': 2, 'D#': 3, 'Eb': 3, 'E': 4, 'F': 5, 'F#': 6, 'Gb': 6, 'G': 7, 'G#': 8, 'Ab': 8, 'A': 9,
      'A#': 10, 'Bb': 10, 'B': 11}
KIND = {'': (0, 4, 7), 'm': (0, 3, 7), '7': (0, 4, 7, 10), 'm7': (0, 3, 7, 10), 'sus': (0, 5, 7), 'sus2': (0, 2, 7),
        '5': (0, 7), 'maj7': (0, 4, 7, 11), 'madd9': (0, 3, 7, 14), 'add9': (0, 4, 7, 14), 'dim': (0, 3, 6)}


def chord(name):
    """'Bb', 'Gm', 'E/D', 'F#m7' -> (bass pitch class, chord pitch classes)."""
    base, _, bass = name.partition('/')
    r = base[:2] if len(base) > 1 and base[1] in '#b' else base[:1]
    pcs = [(PC[r] + i) % 12 for i in KIND[base[len(r):]]]
    return (PC[bass] if bass else PC[r]), pcs


def near(pc, lo):
    """The first pitch of pitch class pc at or above lo."""
    return lo + (pc - lo) % 12


def voicing(pcs, lo):
    return sorted(near(p, lo) for p in pcs)


def bars_of(prog, bpb):
    """['Bb', 'F', ...] (one per bar, or 'A|B' for two halves) -> [(beat, beats, chord name)]."""
    out = []
    for i, c in enumerate(prog):
        parts = c.split('|'); h = bpb / len(parts)
        for k, p in enumerate(parts): out.append((i * bpb + k * h, h, p))
    return out


def tune(mx, key, notes, start=0, v=.7, g=(1, 1), pan=0.0, wet=.35, shift=0, legato=1.0, att=0.0, rel=.35):
    for b, m, d in notes:
        mx.note(key, start + b, m + shift, d * legato, v, g, pan, wet, rel, att)


# ================================================================== the Vanguard (I, Iron Tide)
# High tech and sure of itself: a heroic brass march in B-flat over a machine pulse. Bright, the least dark of the three.
VAN_A_TUNE = [(0, 70, 1.5), (1.5, 65, .5), (2, 70, 1), (3, 74, 1), (4, 72, 3), (7, 69, 1), (8, 67, 1.5), (9.5, 69, .5),
              (10, 70, 1), (11, 72, 1), (12, 75, 2), (14, 74, 2), (16, 70, 1.5), (17.5, 65, .5), (18, 70, 1), (19, 74, 1),
              (20, 77, 3), (23, 75, 1), (24, 74, 1), (25, 72, 1), (26, 70, 1), (27, 69, 1), (28, 70, 4),
              (32, 74, 1), (33, 74, .5), (33.5, 75, .5), (34, 77, 2), (36, 79, 3), (39, 77, 1), (40, 77, 1.5), (41.5, 74, .5),
              (42, 70, 2), (44, 72, 4), (48, 74, 1), (49, 74, .5), (49.5, 75, .5), (50, 77, 2), (52, 79, 2), (54, 82, 2),
              (56, 79, 2), (58, 76, 2), (60, 77, 3), (63, 72, 1)]
VAN_A_PROG = ['Bb', 'F', 'Gm', 'Eb', 'Bb', 'F7', 'Gm|F', 'Bb', 'Gm', 'Eb', 'Bb', 'F', 'Gm', 'Eb', 'C', 'F']


def vanguard_march():
    bpb = 4; prog = VAN_A_PROG * 2; mx = Mix(108, len(prog) * bpb)
    for b, d, c in bars_of(prog, bpb):
        bass, pcs = chord(c); bar = int(b // bpb); sec = bar // 8   # 0 A, 1 B, 2 A', 3 B'
        mx.note('cb', b, near(bass, 34), d, .6, (.5, .55), -.2, .25)
        mx.note('vc', b, near(bass, 46), d, .5, (.35, .3), -.3, .3)
        for m in voicing(pcs, 57): mx.note('vln' if m > 60 else 'vla', b, m, d, .4, (.16, .08), .3, .45, att=.15)
        # the machine pulse, 16ths on the root and fifth
        for s in range(int(d * 4)):
            m = near(bass, 46) + (7 if s % 4 == 2 else 12 if s % 8 == 7 else 0)
            mx.put(b + s / 4, pulse(m, mx.spb / 4 * .9, 900 + 1400 * (s % 4 == 0)), (.18 if sec % 2 else .12, .3), .15 * (1 if s % 2 else -1), .1)
        # battle: driving spiccato strings and low brass on the beats
        for s in range(int(d * 2)):
            vv = .75 if s % 2 == 0 else .55
            mx.note('vln_sp', b + s / 2, voicing(pcs, 62)[s % len(pcs)] + (12 if s % 4 == 3 else 0), .5, vv, (0, .42), .35, .2)
            mx.note('vc_sp', b + s / 2, near(bass, 38) + (12 if s % 2 else 0), .5, vv, (0, .5), -.35, .2)
        if b % 2 == 0:
            for m in voicing(pcs, 53)[:3]: mx.note('tbn_st', b, m, .5, .7, (0, .3), -.1, .3)
            mx.note('tuba', b, near(bass, 34), .9, .7, (0, .45), 0, .25)
        # drums: a march snare, kick, timpani
        if b % bpb == 0:
            mx.note('timp', b, near(bass, 41), 2, .7, (.35, .8), 0, .4, hum=False)
            if bar % 8 == 0: mx.note('crash', b, 60, 3, .8, (.12, .5), .2, .5, hum=False)
        if True:
            for s in range(int(d * 4)):
                ss = int((b * 4 + s) % 16); vv = [3, 0, 1, 0, 2, 0, 1, 1, 3, 0, 1, 0, 2, 1, 1, 1][ss]
                if bar % 4 == 3 and ss >= 12: vv = 2 + (ss - 12) // 2
                if vv: mx.note('snare', b + s / 4, 60, .3, .3 + vv * .2, (.08 if vv >= 2 else 0, .25 + vv * .09), .1, .2, hum=False)
                if ss in (0, 8) or (ss in (6, 14)): mx.note('bd', b + s / 4, 60, .5, .8, (.25 if ss == 0 else 0, .7), 0, .15, hum=False)
    # the tune: horns alone in the calm, horns and trumpets in battle; violins and flute sing the second strain
    for rep in range(2):
        st = rep * 64
        a = [(b, m, d) for b, m, d in VAN_A_TUNE if b < 32]; bb = [(b, m, d) for b, m, d in VAN_A_TUNE if b >= 32]
        tune(mx, 'hn', a, st, .75, (.55, .55), -.2, .4, shift=-12)
        tune(mx, 'tpt', a, st, .8, (0, .5), .2, .35, legato=.92)
        tune(mx, 'vln', bb, st, .6, (.45, .35), .3, .45, att=.06)
        tune(mx, 'fl', bb, st, .6, (.3 if rep else .0, .0), .4, .5)
        tune(mx, 'tpt', bb, st, .85, (0, .45), .1, .35, legato=.92)
        tune(mx, 'hn', bb, st, .8, (0, .45), -.25, .4, shift=-12)
    return mx


VAN_B_PROG = ['D', 'E/D', 'Bm', 'G', 'D', 'E/D', 'G', 'A', 'Bm', 'G', 'D', 'A', 'Bm', 'G', 'Em', 'Asus|A']
VAN_B_TUNE = [(0, 69, 3), (3, 71, 1), (4, 76, 3), (7, 74, .5), (7.5, 73, .5), (8, 71, 4), (12, 74, 2), (14, 79, 2),
              (16, 78, 3), (19, 76, 1), (20, 80, 4), (24, 79, 2), (26, 78, 1), (27, 76, 1), (28, 76, 2), (30, 73, 2),
              (32, 74, 1.5), (33.5, 73, .5), (34, 71, 2), (36, 74, 2), (38, 79, 2), (40, 78, 3), (43, 76, 1), (44, 73, 4),
              (48, 74, 1.5), (49.5, 76, .5), (50, 78, 2), (52, 79, 2), (54, 83, 2), (56, 79, 2), (58, 78, 2), (60, 76, 4)]


def vanguard_landing():
    """Landing Zone: D lydian (the bright raised fourth), an arpeggiated machine pulse, a soaring horn line."""
    bpb = 4; prog = VAN_B_PROG * 2; mx = Mix(120, len(prog) * bpb)
    for b, d, c in bars_of(prog, bpb):
        bass, pcs = chord(c); bar = int(b // bpb)
        mx.note('cb', b, near(bass, 33), d, .55, (.45, .5), -.2, .25)
        for m in voicing(pcs, 55): mx.note('vla', b, m, d, .4, (.2, .1), .25, .5, att=.2)
        arp = voicing(pcs, 62) + [voicing(pcs, 62)[0] + 12]
        for s in range(int(d * 4)):
            m = arp[[0, 1, 2, 3, 2, 1, 2, 3][s % 8] % len(arp)]
            mx.put(b + s / 4, pulse(m, mx.spb / 4 * .8, 1200 + 900 * (s % 4 == 0), .7), (.22, .3), .3 * (1 if s % 2 else -1), .25)
        # da-da-dum: low strings and toms
        for o, l, vv in ((0, .5, .8), (.5, .5, .6), (1, 1, .9), (2, .5, .8), (2.5, .5, .6), (3, 1, .9)):
            if o >= d: continue
            mx.note('vc_sp', b + o, near(bass, 38), l, vv, (.2, .55), -.3, .2)
            mx.note('vln_sp', b + o, voicing(pcs, 62)[-1], l, vv, (0, .3), .35, .2)
            mx.note('tenor', b + o, 60, .4, vv, (0, .35), -.15, .25, hum=False)
        if b % bpb == 0:
            mx.note('bd', b, 60, .5, .9, (.25, .75), 0, .15, hum=False)
            mx.note('timp', b, near(bass, 41), 2, .7, (.2, .7), 0, .4, hum=False)
            if bar % 8 == 0: mx.note('crash', b, 60, 3, .8, (.1, .5), -.2, .5, hum=False)
        if b % bpb == 2: mx.note('snare', b, 60, .3, .9, (0, .55), .1, .25, hum=False)
        if b % bpb == 0 and bar % 2 == 1:
            for m in voicing(pcs, 55)[:3]: mx.note('tbn', b, m, 1.5, .75, (0, .35), -.1, .35)
    for rep in range(2):
        st = rep * 64
        tune(mx, 'hn', VAN_B_TUNE, st, .75, (.5, .55), -.2, .45, shift=-12)
        tune(mx, 'vln', VAN_B_TUNE, st, .6, (.3 if rep else 0, .35), .3, .45, att=.08)
        tune(mx, 'tpt', VAN_B_TUNE, st, .85, (0, .45 if rep else .25), .15, .35, legato=.92)
    return mx


# ================================================================== the Ashen Pact (II, Embers of the Pact)
# Raw power and foundry towns: E minor, power-fifth riffs in the low strings and trombones, an anvil on the
# backbeat, war drums; a folk fiddle tune that the brass take up when the fighting starts. Heavier and darker.
PACT_A_PROG = ['Em', 'Em', 'C', 'D', 'Em', 'Em', 'C', 'B', 'Am', 'Em', 'C', 'B', 'Am', 'Em', 'C|D', 'Em']
PACT_A_TUNE = [(0, 64, 1.5), (1.5, 66, .5), (2, 67, 1), (3, 71, 1), (4, 69, 2), (6, 67, 1), (7, 66, 1), (8, 64, 3), (11, 67, 1),
               (12, 66, 4), (16, 64, 1.5), (17.5, 66, .5), (18, 67, 1), (19, 71, 1), (20, 74, 2), (22, 72, 1), (23, 71, 1),
               (24, 72, 1), (25, 71, 1), (26, 69, 1), (27, 67, 1), (28, 66, 2), (30, 63, 2),
               (32, 76, 2), (34, 74, 1), (35, 72, 1), (36, 71, 3), (39, 67, 1), (40, 72, 1.5), (41.5, 71, .5), (42, 69, 2),
               (44, 71, 2), (46, 66, 2), (48, 76, 2), (50, 79, 1), (51, 76, 1), (52, 74, 1.5), (53.5, 71, .5), (54, 67, 2),
               (56, 69, 2), (58, 66, 2), (60, 64, 4)]


def pact_embers():
    bpb = 4; prog = PACT_A_PROG * 2; mx = Mix(92, len(prog) * bpb)
    riff = [0, 0, 12, 0, 7, 0, 12, 7]
    for b, d, c in bars_of(prog, bpb):
        bass, pcs = chord(c); bar = int(b // bpb); r = near(bass, 28)
        mx.note('cb', b, r + 12 if r < 31 else r, d, .65, (.5, .4), -.2, .2)
        mx.note('vc', b, near(bass, 40), d, .55, (.35, 0), -.3, .3)
        for m in voicing(pcs, 52): mx.note('vla', b, m, d, .45, (.18, .1), .25, .4, att=.2)
        for s in range(int(d * 2)):
            m = near(bass, 36) + riff[int((b * 2 + s) % 8)]
            vv = .9 if s % 2 == 0 else .7
            mx.note('vc_sp', b + s / 2, m, .5, vv, (.12, .6), -.3, .15)
            mx.note('tbn_st', b + s / 2, m + (12 if m < 43 else 0), .5, vv * .9, (0, .35), .15, .2)
        if b % 2 == 0: mx.note('tuba', b, near(bass, 28) + 12 * (near(bass, 28) < 31), .9, .8, (0, .5), 0, .2)
        if b % bpb == 0:
            mx.note('bd', b, 60, .5, .9, (.35, .8), 0, .2, hum=False)
            mx.note('timp', b, near(bass, 40), 2, .8, (.25, .7), 0, .35, hum=False)
            if bar % 8 == 0: mx.note('crash', b, 60, 3, .9, (.1, .5), .2, .5, hum=False)
            if bar % 2 == 0:
                for m in voicing(pcs, 52)[:3]: mx.note('hn', b, m, 3.5, .6, (.2, .35), -.15, .45, att=.1)
        for o in (1, 3):   # the anvil on the backbeat
            if o < d: mx.note('anvil', b + o, 60, .6, .8, (.15 if o == 3 else 0, .45), .25, .3, hum=False)
        for o in (1.5, 2):
            if o < d: mx.note('bd', b + o, 60, .4, .7, (0, .55), 0, .15, hum=False)
        for s in range(int(d * 2)):
            if (b * 2 + s) % 8 in (3, 5, 6, 7): mx.note('tenor', b + s / 2, 60, .3, .5 + .1 * (s % 2), (0, .4), -.2, .25, hum=False)
    for rep in range(2):
        st = rep * 64
        tune(mx, 'solo', PACT_A_TUNE, st, .7, (.55, .25), .2, .45)
        tune(mx, 'cl', PACT_A_TUNE, st, .55, (.25 if rep else 0, 0), -.2, .45, shift=-12)
        tune(mx, 'hn', PACT_A_TUNE, st, .9, (0, .55), -.2, .4, shift=-12)
        tune(mx, 'tbn', PACT_A_TUNE, st, .85, (0, .4 if rep else .2), .15, .35, shift=-24 + 12 * 0, legato=.95)
        tune(mx, 'tpt', PACT_A_TUNE, st, .85, (0, .3 if rep else 0), .1, .35, legato=.92)
    return mx


PACT_B_PROG = ['Dm', 'Bb', 'F', 'C', 'Dm', 'Gm', 'A7', 'Dm', 'Bb', 'F', 'Gm', 'Dm', 'Bb', 'C', 'A', 'A7']
PACT_B_TUNE = [(0, 62, 2), (2, 65, 1), (3, 69, 1), (4, 70, 3), (7, 69, 1), (8, 65, 2), (10, 67, 1), (11, 69, 1), (12, 67, 4),
               (16, 62, 2), (18, 65, 1), (19, 69, 1), (20, 74, 2), (22, 72, 1), (23, 70, 1), (24, 69, 2), (26, 67, 1),
               (27, 64, 1), (28, 62, 4), (32, 70, 2), (34, 69, 1), (35, 67, 1), (36, 65, 3), (39, 69, 1), (40, 67, 2),
               (42, 70, 1), (43, 74, 1), (44, 69, 4), (48, 70, 1.5), (49.5, 72, .5), (50, 74, 2), (52, 76, 2), (54, 72, 2),
               (56, 73, 2), (58, 69, 2), (60, 69, 2), (62, 67, 1), (63, 64, 1)]


def pact_foundry():
    """Foundry Hymn: D minor in a slow 12/8, a brass chorale and an oboe over the hammering of triplets."""
    bpb = 4; prog = PACT_B_PROG * 2; mx = Mix(72, len(prog) * bpb)
    for b, d, c in bars_of(prog, bpb):
        bass, pcs = chord(c); bar = int(b // bpb)
        mx.note('cb', b, near(bass, 26) + 12 * (near(bass, 26) < 31), d, .65, (.5, .45), -.2, .25)
        mx.note('vc', b, near(bass, 38), d, .55, (.35, .25), -.3, .35)
        for m in voicing(pcs, 53): mx.note('tbn', b, m, d * .98, .45, (.16, .4), .1, .45, att=.25)
        for m in voicing(pcs, 60): mx.note('vla' if m < 64 else 'vln', b, m, d, .4, (.15, .12), .3, .5, att=.3)
        # hammering triplets: harp in the calm, cello and the anvil in battle
        tr = voicing(pcs, 50) + [voicing(pcs, 50)[0] + 12]
        for s in range(int(d * 3)):
            m = tr[[0, 1, 2, 3, 2, 1][s % 6]]
            mx.note('harp', b + s / 3, m, .6, .55, (.3, .12), .35, .4)
            mx.note('vc_sp', b + s / 3, near(bass, 38) + (7 if s % 3 == 2 else 0), .33, .8 if s % 3 == 0 else .55, (0, .45), -.3, .15)
        for o in (0, 2):
            mx.note('bd', b + o, 60, .5, .9 if o == 0 else .7, (.25 if o == 0 else 0, .75), 0, .2, hum=False)
        for o in (1, 3):
            mx.note('anvil', b + o, 60, .6, .75, (.1, .4), .25, .35, hum=False)
        for s in range(int(d * 3)):
            if s % 3 != 0 or s // 3 in (1, 3): mx.note('tenor', b + s / 3, 60, .3, .45 + .2 * (s % 3 == 0), (0, .4), -.2, .25, hum=False)
        if b % bpb == 0:
            mx.note('timp', b, near(bass, 40), 3, .8, (.25, .7), 0, .4, hum=False)
            if bar % 4 == 0: mx.note('susp', b, 60, 3, .7, (.1, .4), .2, .6, hum=False)
    for rep in range(2):
        st = rep * 64
        tune(mx, 'ob', PACT_B_TUNE, st, .65, (.55, .2), .2, .5)
        tune(mx, 'hn', PACT_B_TUNE, st, .85, (.2 if rep else 0, .55), -.2, .45, shift=-12)
        tune(mx, 'tpt', PACT_B_TUNE, st, .8, (0, .35 if rep else 0), .1, .4, legato=.94)
    return mx


# ================================================================== the Hollow Choir (III, The Hollow Song)
# The miners sealed alive, singing to the aurite that is alive: no march, no brass tune. Wordless voices on a
# phrygian C-sharp, tremolo strings, crystal chimes, a heartbeat; in battle the ground itself pounds.
CHO_A_PROG = ['C#m', 'C#m', 'D/C#', 'D/C#', 'Am/C#', 'Am/C#', 'G#sus', 'G#', 'C#m', 'C#m', 'Bm/C#', 'Bm/C#', 'Am/C#', 'D/C#', 'G#sus', 'G#']
CHO_SONG = [(0, 85, 1), (1, 88, 1), (2, 87, 2), (4, 80, 3), (8, 85, 1), (9, 88, 1), (10, 90, 1.5), (11.5, 86, 2.5),
            (16, 85, 1), (17, 88, 1), (18, 87, 1), (19, 84, 1), (20, 80, 4), (24, 81, 2), (26, 80, 1), (27, 76, 1), (28, 80, 4)]


def choir_song():
    bpb = 4; prog = CHO_A_PROG * 2; mx = Mix(64, len(prog) * bpb)
    for b, d, c in bars_of(prog, bpb):
        bass, pcs = chord(c); bar = int(b // bpb)
        if bar % 2 == 0:
            mx.note('cb', b, 37, 2 * d, .55, (.5, .5), -.1, .35, att=.4)
            mx.put(b, rumble(2 * d * mx.spb, .5), (.25, .6), 0, .1)
            vw = 'ou'[bar // 2 % 2]
            for k, m in enumerate(voicing(pcs, 56)):
                mx.put(b, voice(m, 2 * d * mx.spb, vw), (.42, .3), (-.5, 0, .5, .2)[k % 4], .7)
            for k, m in enumerate(voicing(pcs, 68)[:2]):
                mx.note('vla_tr' if m < 72 else 'vln_tr', b, m, 2 * d, .35, (.14, .4), (.4, -.4)[k], .6, att=1.5, rel=1.0)
        # the heartbeat
        mx.note('bd', b, 60, .5, .65, (.4, .7), 0, .3, hum=False)
        mx.note('bd', b + .45, 60, .5, .45, (.25, .5), 0, .3, hum=False)
        if bar % 4 == 0: mx.note('gong', b, 60, 6, .55, (.2, .55), .2, .6, hum=False)
        # battle: the ground pounds, in fives over the four
        for s in range(int(d * 4)):
            if (bar * 16 + s) % 5 == 0: mx.note('log', b + s / 4, 60, .4, .75, (.1, .45), -.3, .35, hum=False)
            if (bar * 16 + s) % 7 == 0: mx.note('tenor', b + s / 4, 60, .3, .7, (0, .4), .3, .3, hum=False)
        if b % bpb == 0:
            mx.note('timp', b, 41, 3, .8, (0, .75), 0, .4, hum=False)
            mx.note('timp', b + 2.5, 44, 2, .7, (0, .55), 0, .4, hum=False)
            for m in (near(bass, 37), near(bass, 37) + 1, near(bass, 37) + 6):   # a low brass cluster, in battle only
                mx.note('tbn', b, m, 3.5, .6, (0, .22 if bar % 2 == 0 else 0), -.2, .5, att=.6)
            mx.note('vc_sp', b, 37, .5, .9, (0, .5), -.3, .2)
            mx.note('vc_sp', b + 1.5, 37, .5, .8, (0, .45), -.3, .2)
            mx.note('vc_sp', b + 3, 38, .5, .85, (0, .45), -.3, .2)
    # the song, on crystal and glockenspiel; in battle the horns moan it two octaves down
    for rep in range(4):
        st = rep * 32
        for b, m, d in CHO_SONG:
            mx.put(st + b, crystal(m - 12, .9), (.45, .3), float(rng.uniform(-.6, .6)), .8)
            mx.note('glock', st + b, m, d, .45, (.12 if rep % 2 else .2, .1), .4, .7)
            mx.note('harp', st + b, m - 24, d, .5, (.25, .1), -.3, .6)
        if rep >= 1: tune(mx, 'hn', CHO_SONG, st, .7, (0, .45), -.2, .6, shift=-24, att=.3)
        if rep >= 2: tune(mx, 'vc', CHO_SONG, st, .7, (0, .35), .3, .5, shift=-36, att=.2)
    return mx


CHO_B_PROG = ['Em', 'Em', 'Fmaj7/E', 'Fmaj7/E', 'Em', 'Bb/E', 'Cm/E', 'Bb/E']


def choir_deep():
    """The Deep: a slow 6/8 in E with a tritone at its heart (B-flat), a harp turning like a pump far below,
    the voices on 'oo', a solo violin crying high; in battle cellos and drums pound the pulse."""
    bpb = 6; prog = CHO_B_PROG * 3; mx = Mix(132, len(prog) * bpb)   # 132 eighths = 44 dotted quarters a minute
    harp = [40, 47, 53, 52, 47, 46]
    cry = [(0, 88, 3), (3, 87, 3), (6, 83, 6), (12, 88, 2), (14, 89, 1), (15, 88, 3), (18, 82, 6),
           (24, 84, 3), (27, 83, 3), (30, 82, 6), (36, 79, 2), (38, 82, 1), (39, 83, 3), (42, 76, 6)]
    for b, d, c in bars_of(prog, bpb):
        bass, pcs = chord(c); bar = int(b // bpb)
        mx.note('cb', b, 40, d, .5, (.45, .5), -.1, .35, att=.3)
        if bar % 2 == 0:
            for k, m in enumerate(voicing(pcs, 55)):
                mx.put(b, voice(m, 2 * d * mx.spb, 'u' if k % 2 else 'o'), (.4, .3), (-.5, .5, 0, .3)[k % 4], .7)
            mx.put(b, rumble(2 * d * mx.spb, .6, 55), (.3, .6), 0, .1)
        for s in range(int(d)):
            m = harp[s] + (1 if 'F' in c and s in (2, 3) else 0) + (-1 if 'Bb' in c and s == 1 else 0)
            mx.note('harp', b + s, m + 12, 1.2, .55 if s == 0 else .42, (.38, .2), .3, .55)
            mx.note('vc_sp', b + s, 40 if s % 3 == 0 else 47 if s % 3 == 1 else 46 + ('F' in c), .9, .85 if s % 3 == 0 else .6, (0, .5), -.3, .2)
        mx.note('bd', b, 60, .5, .7, (.35, .8), 0, .3, hum=False)
        mx.note('bd', b + 3, 60, .5, .5, (.2, .6), 0, .3, hum=False)
        for o in (2, 4, 5):
            mx.note('tenor', b + o, 60, .3, .6, (0, .4), .25, .3, hum=False)
        if bar % 4 == 0:
            mx.note('gong', b, 60, 6, .6, (.25, .55), -.2, .6, hum=False)
            mx.note('timp', b, 41, 3, .8, (0, .7), 0, .45, hum=False)
            mx.note('tbn', b, 40, 10, .6, (0, .3), -.1, .5, att=.8)
            mx.note('tbn', b, 46, 10, .6, (0, .25), .1, .5, att=.8)
        if bar % 8 == 4: mx.note('timp', b + 3, 46.9, 3, .7, (0, .55), 0, .45, hum=False)
    for rep in range(len(prog) * bpb // 48 + 1):
        st = rep * 48 + 24
        if st >= len(prog) * bpb: break
        tune(mx, 'solo', [(b, m - 12, d) for b, m, d in cry if st + b < len(prog) * bpb], st, .55, (.35, .2), .35, .7, att=.4)
        for b, m, d in cry[::2]:
            if st + b < len(prog) * bpb: mx.put(st + b, crystal(m - 12, .7), (.3, .25), float(rng.uniform(-.6, .6)), .8)
    tune(mx, 'hn', [(b, m - 24, d) for b, m, d in cry], 0, .7, (0, .4), -.2, .6, att=.4)
    return mx


# ================================================================== the menu (all three campaigns)
MENU_PROG = ['Bbm', 'Gb', 'Db', 'Ab', 'Bbm', 'Gb', 'Ebm', 'F', 'Bbm', 'Gb', 'Db', 'Ab', 'Gb', 'Ebm', 'Fsus', 'F']


def menu_title():
    """The title: the Iron Tide's opening call turned minor, low strings breathing, the Choir's crystal underneath.
    Calm only (the menu never fights)."""
    bpb = 4; prog = MENU_PROG; mx = Mix(66, len(prog) * bpb)
    call = [(0, 70, 1.5), (1.5, 65, .5), (2, 70, 1), (3, 73, 1), (4, 72, 3), (7, 68, 1), (8, 66, 1.5), (9.5, 68, .5),
            (10, 70, 1), (11, 72, 1), (12, 73, 2), (14, 72, 2), (16, 70, 1.5), (17.5, 65, .5), (18, 70, 1), (19, 73, 1),
            (20, 78, 3), (23, 77, 1), (24, 75, 2), (26, 73, 2), (28, 72, 4)]
    for b, d, c in bars_of(prog, bpb):
        bass, pcs = chord(c); bar = int(b // bpb)
        mx.note('cb', b, near(bass, 29) + 12 * (near(bass, 29) < 31), d, .5, (.5, 0), -.2, .35, att=.3)
        mx.note('vc', b, near(bass, 41), d, .45, (.4, 0), -.3, .45, att=.4)
        for m in voicing(pcs, 56): mx.note('vla' if m < 64 else 'vln', b, m, d, .35, (.3, 0), .3, .6, att=.8)
        if bar % 2 == 0: mx.note('timp', b, near(bass, 41), 3, .45, (.3, 0), 0, .5, hum=False)
        if bar % 4 == 0:
            for k, m in enumerate(voicing(pcs, 58)):
                mx.put(b, voice(m, 4 * d * mx.spb, 'o'), (.18, 0), (-.5, 0, .5)[k % 3], .7)
    tune(mx, 'hn', call, 0, .6, (.5, 0), -.2, .55, shift=-12)
    tune(mx, 'vln', call, 32, .5, (.4, 0), .3, .6, att=.1)
    tune(mx, 'fl', [(b, m, d) for b, m, d in call if b >= 16], 32, .45, (.2, 0), .4, .6)
    for b, m, d in CHO_SONG[::2]:
        mx.put(b + 8, crystal(m - 12 - 3, .6), (.3, 0), float(rng.uniform(-.6, .6)), .8)
        mx.put(b + 40, crystal(m - 12 - 3, .6), (.3, 0), float(rng.uniform(-.6, .6)), .8)
    return mx


THEMES = {
    'vanguard_1': vanguard_march, 'vanguard_2': vanguard_landing,
    'pact_1': pact_embers, 'pact_2': pact_foundry,
    'choir_1': choir_song, 'choir_2': choir_deep,
    'menu': menu_title,
}
IRS = {'vanguard': (2.4, 6500), 'pact': (2.2, 4200), 'choir': (4.5, 3800), 'menu': (3.5, 4500)}


def master(x, target):
    """Level a layer to a loudness (RMS) target, with a soft ceiling."""
    rms = np.sqrt((x ** 2).mean()) + 1e-9
    x = x * (target / rms)
    return (np.tanh(x / .9) * .9).astype(np.float32)


def write_ogg(path, x):
    tmp = path + '.wav'
    with wave.open(tmp, 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'libvorbis', '-q:a', '3', path], check=True)
    os.remove(tmp)


def main():
    global ROOT, CACHE, rng
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    ROOT, out = args[0], args[1]
    CACHE = os.environ.get('VSCO_CACHE', os.path.join(out, '.vsco_cache'))
    os.makedirs(CACHE, exist_ok=True); os.makedirs(out, exist_ok=True)
    for name in (args[2:] or list(THEMES)):
        rng = np.random.default_rng(sum(map(ord, name)))
        mx = THEMES[name]()
        dur, damp = IRS[name.split('_')[0]]
        calm, combat = mx.render(hall(dur, damp))
        calm = master(calm, .085); combat = master(combat, .13)
        write_ogg(f'{out}/{name}_calm.ogg', calm)
        if name != 'menu': write_ogg(f'{out}/{name}_combat.ogg', combat)   # the menu has no battle layer
        if '--preview' in sys.argv:
            # about 25 s calm, the battle comes in over 4 s, then the rest of the loop in battle (the game's crossfade)
            n = len(calm); t = np.arange(n) / SR
            w = np.clip((t - 25) / 4, 0, 1)[:, None]
            p = calm * .8 * (1 - w * .6) + combat * .85 * w
            p = p[:min(n, int(75 * SR))]
            fo = int(3 * SR); p[-fo:] *= np.linspace(1, 0, fo)[:, None]
            write_ogg(f'{out}/{name}_preview.ogg', p)
        print(name, round(mx.len, 1), 's')


if __name__ == '__main__':
    main()
