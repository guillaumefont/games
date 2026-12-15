"""Skidit's music: original loops synthesised from scratch (no samples, no downloads).

Guillaume, 2026-12-07: "Work on the background music". One loop for the menus and one per car class,
each with its own mood, so a Muscle race sounds nothing like a Formula race:
  menu     laid-back funk groove (the garage, the cups)
  gt       driving synthwave
  formula  fast four-on-the-floor electro with a racing arpeggio
  muscle   swaggering bluesy shuffle with a fuzz riff
  rally    breakbeat with a gritty bass and a folk-ish lead
  ice      crisp, cold half-time groove: bell plucks, a wide pad, a sub bass (2026-12-15, ice class)

Every loop is a whole number of bars and wraps its echo tail round to the start, so it loops without a
seam. Run:  python3 tools/music/make_music.py   (numpy + scipy + ffmpeg)  ->  music/<name>.ogg
Change a tune: edit its function below and re-run; commit the .ogg files.
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy.signal import butter, lfilter, sosfilt

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "music")
rng = np.random.default_rng(7)

NOTES = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6,
         "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def hz(n):
    """'A4', 'C#3' or a midi number -> Hz."""
    if isinstance(n, str):
        name, octv = n[:-1], int(n[-1])
        n = 12 * (octv + 1) + NOTES[name]
    return 440.0 * 2 ** ((n - 69) / 12)


def midi(n):
    name, octv = n[:-1], int(n[-1])
    return 12 * (octv + 1) + NOTES[name]


# ---------------------------------------------------------------- oscillators and filters

def t_of(dur):
    return np.arange(int(dur * SR)) / SR


def saw(f, dur, detune=0.0):
    t = t_of(dur)
    ph = (t * f * (1 + detune) + rng.random()) % 1.0
    return 2 * ph - 1


def square(f, dur, pw=0.5):
    t = t_of(dur)
    ph = (t * f + rng.random()) % 1.0
    return np.where(ph < pw, 1.0, -1.0)


def tri(f, dur):
    t = t_of(dur)
    ph = (t * f) % 1.0
    return 4 * np.abs(ph - 0.5) - 1


def sine(f, dur):
    return np.sin(2 * np.pi * f * t_of(dur))


def lp(x, fc, q=0.707, order=2):
    fc = min(fc, SR * 0.45)
    sos = butter(order, fc, "low", fs=SR, output="sos")
    return sosfilt(sos, x)


def hp(x, fc, order=2):
    sos = butter(order, fc, "high", fs=SR, output="sos")
    return sosfilt(sos, x)


def bp(x, lo, hi, order=2):
    sos = butter(order, [lo, min(hi, SR * 0.45)], "band", fs=SR, output="sos")
    return sosfilt(sos, x)


def sweep_lp(x, f0, f1, curve=3.0):
    """A low-pass whose cutoff glides from f0 to f1 (exponentially), done in short blocks."""
    out = np.zeros_like(x)
    n = len(x)
    blk = 256
    zi = None
    for i in range(0, n, blk):
        k = i / max(1, n - 1)
        fc = f1 + (f0 - f1) * np.exp(-curve * k)
        fc = float(np.clip(fc, 30, SR * 0.45))
        b, a = butter(2, fc, "low", fs=SR)
        if zi is None:
            zi = np.zeros(2)
        seg, zi = lfilter(b, a, x[i:i + blk], zi=zi)
        out[i:i + blk] = seg
    return out


def env(n, a=0.005, d=0.1, s=0.6, r=0.05, hold=None):
    """ADSR over n samples; hold = seconds before release (default: until n - r)."""
    e = np.zeros(n)
    A, D, R = int(a * SR), int(d * SR), int(r * SR)
    H = n - R if hold is None else min(n, int(hold * SR))
    i = 0
    for seg_len, v0, v1 in ((A, 0, 1), (D, 1, s)):
        m = max(0, min(seg_len, H - i))
        if m:
            e[i:i + m] = np.linspace(v0, v1, m, endpoint=False)
        i += m
    if H > i:
        e[i:H] = s
    level = e[H - 1] if H > 0 else 0
    m = n - H
    if m > 0:
        e[H:] = level * np.linspace(1, 0, m)
    return e


def perc(n, decay):
    return np.exp(-np.arange(n) / (decay * SR))


def drive(x, k):
    return np.tanh(x * k) / np.tanh(k)


# ---------------------------------------------------------------- instruments

def kick(punch=1.0, dur=0.35, f0=160, f1=45):
    t = t_of(dur)
    f = f1 + (f0 - f1) * np.exp(-t * 28)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(ph) * perc(len(t), 0.16)
    click = hp(rng.standard_normal(len(t)), 2000) * perc(len(t), 0.004) * 0.3
    return drive(x * punch + click, 1.5)


def snare(tone=190, dur=0.25, snap=1.0):
    n = int(dur * SR)
    body = sine(tone, dur) * perc(n, 0.05) * 0.5
    nz = bp(rng.standard_normal(n), 1200, 9000) * perc(n, 0.07 * snap) * 0.8
    return body + nz


def clap(dur=0.25):
    n = int(dur * SR)
    nz = bp(rng.standard_normal(n), 900, 5000)
    e = np.zeros(n)
    for k in range(3):
        o = int(k * 0.011 * SR)
        e[o:] += perc(n - o, 0.008 if k < 2 else 0.06)
    return nz * e * 0.8


def hat(open_=False, dur=None):
    dur = dur or (0.35 if open_ else 0.06)
    n = int(dur * SR)
    nz = hp(rng.standard_normal(n), 7000, order=4)
    return nz * perc(n, 0.12 if open_ else 0.018) * 0.5


def shaker(dur=0.08):
    n = int(dur * SR)
    nz = bp(rng.standard_normal(n), 4000, 12000)
    e = np.minimum(np.arange(n) / (0.02 * SR), 1) * perc(n, 0.025)
    return nz * e * 0.35


def tom(f=110, dur=0.3):
    t = t_of(dur)
    ff = f * (1 + 0.6 * np.exp(-t * 20))
    return np.sin(2 * np.pi * np.cumsum(ff) / SR) * perc(len(t), 0.12)


def crash(dur=1.6):
    n = int(dur * SR)
    nz = hp(rng.standard_normal(n), 5000)
    return nz * perc(n, 0.5) * 0.3


def bass_synth(note, dur, cut=900, res_env=2500, wave_="saw", grit=1.0):
    f = hz(note)
    x = saw(f, dur) * 0.6 + square(f * 0.5, dur) * 0.4 if wave_ == "saw" else square(f, dur)
    x = sweep_lp(x, cut + res_env, cut, curve=6)
    x *= env(len(x), 0.004, 0.12, 0.75, 0.03)
    return drive(x, grit)


def fuzz_bass(note, dur):
    f = hz(note)
    x = saw(f, dur) + saw(f * 1.005, dur) * 0.7
    x = drive(lp(x, 1600), 3.0)
    return lp(x, 2500) * env(len(x), 0.003, 0.08, 0.8, 0.04) * 0.7


def pluck(note, dur, bright=3000, decay=0.25):
    f = hz(note)
    x = saw(f, dur) + square(f * 1.003, dur, 0.3) * 0.5
    x = sweep_lp(x, bright, 300, curve=5)
    return x * perc(len(x), decay) * env(len(x), 0.002, 0.0, 1.0, 0.02)


def lead(note, dur, bright=2500, vib=0.0, detune=0.006, wave_="saw"):
    f = hz(note)
    t = t_of(dur)
    if vib:
        fm = f * (1 + vib * np.sin(2 * np.pi * 5.5 * t) * np.minimum(t / 0.25, 1))
        ph = np.cumsum(fm) / SR
        ph2 = np.cumsum(fm * (1 + detune)) / SR
        if wave_ == "square":
            x = np.where(ph % 1 < 0.5, 1.0, -1.0) + np.where(ph2 % 1 < 0.5, 1.0, -1.0) * 0.6
        else:
            x = 2 * (ph % 1) - 1 + (2 * (ph2 % 1) - 1) * 0.7
    else:
        x = saw(f, dur) + saw(f, dur, detune) * 0.7 + saw(f, dur, -detune) * 0.7
    x = lp(x, bright)
    return x * env(len(x), 0.01, 0.2, 0.7, 0.08) * 0.35


def pad(notes, dur, bright=1400):
    x = np.zeros(int(dur * SR))
    for n in notes:
        f = hz(n)
        for d in (-0.007, 0.0, 0.006):
            x += saw(f, dur, d)
    x = lp(x, bright) / (len(notes) * 2.0)
    return x * env(len(x), dur * 0.25, 0.1, 0.9, dur * 0.3)


def ep(notes, dur, bright=2200):
    """Electric-piano-ish chord: sine + a bell partial, soft attack."""
    x = np.zeros(int(dur * SR))
    for n in notes:
        f = hz(n)
        t = t_of(dur)
        x += (np.sin(2 * np.pi * f * t + 0.6 * np.sin(2 * np.pi * f * 2 * t) * perc(len(t), 0.25))
              + 0.15 * np.sin(2 * np.pi * f * 4 * t) * perc(len(t), 0.08))
    x = lp(x, bright) / len(notes)
    return x * perc(len(x), 0.9) * env(len(x), 0.004, 0.0, 1.0, 0.05) * 0.6


def power_chord(note, dur, gain=6.0):
    f = hz(note)
    x = saw(f, dur) + saw(f * 1.4983, dur) + saw(f * 2, dur, 0.004) * 0.6
    x = drive(lp(x, 2500) * 0.6, gain)
    x = lp(x, 3200)
    return x * env(len(x), 0.004, 0.15, 0.7, 0.05) * 0.3


# ---------------------------------------------------------------- arranging

class Song:
    def __init__(self, bpm, bars, swing=0.0):
        self.bpm = bpm
        self.beat = 60.0 / bpm
        self.bars = bars
        self.length = int(round(bars * 4 * self.beat * SR))
        self.swing = swing
        self.tracks = {}

    def at(self, bar, beat):
        """Sample index of a beat (beats can be fractional; 16ths get the swing)."""
        b = beat
        sixteenth = round(b * 4) % 2 == 1 and abs(b * 4 - round(b * 4)) < 1e-6
        if self.swing and sixteenth:
            b += self.swing * 0.25
        return int(round((bar * 4 + b) * self.beat * SR))

    def put(self, track, sound, bar, beat, gain=1.0):
        buf = self.tracks.setdefault(track, np.zeros(self.length + SR * 4))
        i = self.at(bar, beat)
        buf[i:i + len(sound)] += sound * gain

    def mix(self, levels, pans=None, echo=None, verb=None):
        pans = pans or {}
        L = np.zeros(self.length + SR * 4)
        R = np.zeros(self.length + SR * 4)
        for name, buf in self.tracks.items():
            g = levels.get(name, 1.0)
            p = pans.get(name, 0.0)
            x = buf * g
            if echo and name in echo:
                d_beats, fb, wet = echo[name]
                d = int(d_beats * self.beat * SR)
                e = np.zeros_like(x)
                src = x.copy()
                for k in range(1, 6):
                    src = np.concatenate([np.zeros(d), src[:-d]]) * fb
                    src = lp(src, 3500)
                    e += src
                # ping-pong: odd repeats left, even right
                x_l = x + e * wet * (1.0 if p <= 0 else 0.6)
                x_r = x + e * wet * (0.6 if p <= 0 else 1.0)
            else:
                x_l = x_r = x
            L += x_l * np.sqrt(0.5 * (1 - p))
            R += x_r * np.sqrt(0.5 * (1 + p))
        if verb:
            for ch in (L, R):
                wet = np.zeros_like(ch)
                for d_ms, g in ((29, 0.35), (37, 0.3), (43, 0.28), (53, 0.25), (67, 0.2), (79, 0.18)):
                    d = int(d_ms * SR / 1000 * (1.0 if ch is L else 1.07))
                    wet[d:] += lp(ch[:-d], 3000) * g
                ch += wet * verb
        # wrap the tail round to the start: a seamless loop
        n = self.length
        for ch in (L, R):
            ch[:SR * 4] += ch[n:n + SR * 4]
        L, R = L[:n], R[:n]
        st = np.stack([L, R], axis=1)
        st = hp(st.T, 28).T
        rms = np.sqrt(np.mean(st ** 2))
        st *= 0.2 / max(rms, 1e-6)
        st = np.tanh(st * 1.2) / 1.2
        st *= 0.95 / max(1e-6, np.max(np.abs(st)))
        return st


def chord(root, kind):
    r = midi(root)
    iv = {"maj": [0, 4, 7], "min": [0, 3, 7], "min7": [0, 3, 7, 10], "maj7": [0, 4, 7, 11],
          "7": [0, 4, 7, 10], "sus": [0, 5, 7], "add9": [0, 4, 7, 14], "min9": [0, 3, 7, 10, 14]}[kind]
    return [r + i for i in iv]


def note_name(m):
    names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    return names[m % 12] + str(m // 12 - 1)


def chord_names(root, kind):
    return [note_name(m) for m in chord(root, kind)]


# ---------------------------------------------------------------- the tunes

def menu():
    s = Song(98, 16, swing=0.12)
    prog = [("D3", "min9"), ("G3", "7"), ("C3", "maj7"), ("A2", "min7")]
    basses = ["D2", "G1", "C2", "A1"]
    for bar in range(16):
        ci = (bar // 2) % 4
        root, kind = prog[ci]
        # drums: laid back
        if bar >= 2:
            s.put("kick", kick(0.9), bar, 0)
            s.put("kick", kick(0.6), bar, 2.5)
            s.put("snare", snare(200, snap=1.4), bar, 1)
            s.put("snare", snare(200, snap=1.4), bar, 3)
            for k in range(8):
                s.put("hat", hat(), bar, k * 0.5, 0.8 if k % 2 == 0 else 0.45)
            if bar % 4 == 3:
                s.put("hat", hat(True), bar, 3.5, 0.7)
        # bass: syncopated
        b = basses[ci]
        bm = midi(b)
        pat = [(0, 0.75, bm), (0.75, 0.25, bm), (1.5, 0.5, bm + 12), (2.5, 0.5, bm + 7), (3.25, 0.5, bm + 10)]
        if bar >= 1:
            for st, du, m in pat:
                s.put("bass", bass_synth(note_name(m), du * s.beat, cut=500, res_env=900, grit=1.3), bar, st)
        # chords: offbeat electric piano stabs
        if bar % 2 == 0:
            for st in (0.5, 1.75, 3.0):
                s.put("keys", ep(chord_names(root, kind), 1.5 * s.beat), bar, st)
        s.put("pad", pad(chord_names(root, kind), 4 * s.beat, 900), bar, 0)
    # a little lead hook in the second half
    hook = [("A4", 0, 0.5), ("C5", 0.5, 0.5), ("D5", 1.0, 1.0), ("F5", 2.5, 0.5), ("E5", 3.0, 1.0)]
    for bar in (8, 10, 12, 14):
        for n, st, du in hook:
            s.put("lead", lead(n, du * s.beat * 1.1, 2200, vib=0.004, wave_="square"), bar, st)
    return s.mix({"kick": 0.9, "snare": 0.45, "hat": 0.3, "bass": 0.7, "keys": 0.45, "pad": 0.25, "lead": 0.35},
                 pans={"hat": 0.3, "keys": -0.25, "lead": 0.2},
                 echo={"lead": (0.75, 0.4, 0.5), "keys": (0.75, 0.3, 0.3)}, verb=0.5)


def gt():
    """Driving synthwave, A minor, 118 bpm."""
    s = Song(118, 16)
    prog = [("A2", "min"), ("F2", "maj"), ("C3", "maj"), ("G2", "maj")]
    for bar in range(16):
        ci = bar % 4
        root, kind = prog[ci]
        rm = midi(root)
        for k in range(4):
            s.put("kick", kick(1.0), bar, k)
        s.put("snare", snare(180, 0.4), bar, 1)
        s.put("snare", snare(180, 0.4), bar, 3)
        for k in range(8):
            s.put("hat", hat(k % 2 == 1), bar, k * 0.5, 0.5 if k % 2 else 0.25)
        # rolling eighth-note octave bass
        for k in range(8):
            m = rm - 12 + (12 if k % 2 else 0)
            s.put("bass", bass_synth(note_name(m), 0.45 * s.beat, cut=400, res_env=1600, grit=1.6), bar, k * 0.5)
        s.put("pad", pad(chord_names(root, kind) + [note_name(rm + 12)], 4 * s.beat, 1600), bar, 0)
        # sixteenth arpeggio
        if bar >= 4:
            ch = chord(root, kind)
            seq = [ch[0] + 12, ch[1] + 12, ch[2] + 12, ch[0] + 24]
            for k in range(16):
                s.put("arp", pluck(note_name(seq[k % 4]), 0.24 * s.beat, 3500, 0.09), bar, k * 0.25)
        if bar % 8 == 7:
            for k, f in enumerate((180, 150, 120, 95)):
                s.put("tom", tom(f), bar, 3 + k * 0.25)
        if bar % 8 == 0:
            s.put("crash", crash(), bar, 0)
    melody = [("E5", 0, 1.5), ("D5", 1.5, 0.5), ("C5", 2, 2), ("A4", 0, 1.5), ("C5", 1.5, 0.5), ("G5", 2, 2),
              ("E5", 0, 1.5), ("G5", 1.5, 0.5), ("A5", 2, 2), ("G5", 0, 1), ("E5", 1, 1), ("D5", 2, 2)]
    for i, (n, st, du) in enumerate(melody):
        bar = 8 + i // 3 * 2 + (1 if st == 0 and i % 3 else 0) if False else 8 + (i * 2) // 3
        s.put("lead", lead(n, du * s.beat, 2800, vib=0.006), bar, st)
    return s.mix({"kick": 1.0, "snare": 0.5, "hat": 0.25, "bass": 0.6, "pad": 0.3, "arp": 0.22, "lead": 0.45,
                  "tom": 0.5, "crash": 0.4},
                 pans={"arp": 0.35, "hat": -0.2, "lead": -0.1},
                 echo={"lead": (0.75, 0.45, 0.6), "arp": (0.75, 0.3, 0.4), "snare": (0.5, 0.2, 0.2)}, verb=0.7)


def formula():
    """Fast four-on-the-floor electro, E minor, 132 bpm: tight, bright, relentless."""
    s = Song(132, 16)
    prog = [("E2", "min"), ("E2", "min"), ("C2", "maj"), ("D2", "maj")]
    for bar in range(16):
        root, kind = prog[bar % 4]
        rm = midi(root)
        for k in range(4):
            s.put("kick", kick(1.1, f0=180, f1=50), bar, k)
        s.put("clap", clap(), bar, 1)
        s.put("clap", clap(), bar, 3)
        for k in range(16):
            s.put("hat", hat(k % 4 == 2), bar, k * 0.25, 0.5 if k % 4 == 2 else 0.18 + 0.12 * (k % 2 == 0))
        # off-beat pumping bass
        for k in range(4):
            s.put("bass", bass_synth(note_name(rm), 0.45 * s.beat, cut=300, res_env=3000, wave_="saw", grit=2.0),
                  bar, k + 0.5)
            s.put("bass", bass_synth(note_name(rm + 12), 0.2 * s.beat, cut=600, res_env=3000, grit=2.0), bar, k + 0.75, 0.6)
        # screaming arp, filter opening over each 8 bars
        ch = chord(root, kind)
        seq = [ch[0] + 24, ch[2] + 12, ch[1] + 24, ch[2] + 12, ch[0] + 24, ch[2] + 24, ch[1] + 24, ch[2] + 12]
        bright = 1200 + 4000 * ((bar % 8) / 7)
        for k in range(16):
            s.put("arp", pluck(note_name(seq[k % 8]), 0.22 * s.beat, bright, 0.07), bar, k * 0.25)
        if bar % 4 == 0:
            s.put("pad", pad(chord_names(root, kind), 16 * s.beat, 2000), bar, 0)
        if bar % 8 == 0:
            s.put("crash", crash(), bar, 0)
        if bar % 8 == 7:
            for k in range(8):
                s.put("snare", snare(220, 0.12), bar, 2 + k * 0.25, 0.3 + k * 0.08)
    stab = [("B4", 0), ("E5", 0.75), ("G5", 1.5)]
    for bar in range(8, 16):
        for n, st in stab:
            s.put("lead", lead(n, 0.5 * s.beat, 4000, detune=0.012), bar, st)
    return s.mix({"kick": 1.0, "clap": 0.45, "hat": 0.3, "bass": 0.55, "arp": 0.3, "pad": 0.2, "lead": 0.35,
                  "crash": 0.35, "snare": 0.4},
                 pans={"arp": -0.3, "hat": 0.25, "lead": 0.2},
                 echo={"arp": (0.75, 0.35, 0.45), "lead": (0.5, 0.4, 0.5)}, verb=0.4)


def muscle():
    """Swaggering bluesy shuffle, E, 100 bpm: fuzz riff, big snare, stabbing power chords."""
    s = Song(100, 12, swing=0.33)
    # 12-bar blues
    roots = ["E2", "E2", "E2", "E2", "A2", "A2", "E2", "E2", "B2", "A2", "E2", "B2"]
    for bar in range(12):
        r = roots[bar]
        rm = midi(r)
        s.put("kick", kick(1.1, f0=120, f1=48), bar, 0)
        s.put("kick", kick(0.8, f0=120, f1=48), bar, 1.5)
        s.put("kick", kick(0.9, f0=120, f1=48), bar, 2)
        s.put("snare", snare(170, 0.35, 1.6), bar, 1)
        s.put("snare", snare(170, 0.35, 1.6), bar, 3)
        for k in range(8):
            s.put("hat", hat(k == 7), bar, k * 0.5, 0.4 if k % 2 == 0 else 0.25)
        # the riff: root, root, b3, 3, 5, 6, b7, 6 (shuffle eighths)
        riff = [0, 0, 3, 4, 7, 9, 10, 9]
        for k, iv in enumerate(riff):
            s.put("bass", fuzz_bass(note_name(rm - 12 + iv), 0.45 * s.beat), bar, k * 0.5)
        # power chord stabs on the and-of-2 and 4
        s.put("gtr", power_chord(note_name(rm), 0.4 * s.beat), bar, 1.5)
        s.put("gtr", power_chord(note_name(rm), 1.2 * s.beat), bar, 3)
        if bar == 0:
            s.put("crash", crash(), bar, 0)
        if bar == 11:
            for k, f in enumerate((160, 130, 100, 80)):
                s.put("tom", tom(f, 0.4), bar, 2 + k * 0.5)
    # a brassy call that answers every 4 bars
    call = [("G4", 0, 0.5), ("A4", 0.5, 0.5), ("B4", 1.0, 1.5)]
    for bar in (2, 6, 10):
        for n, st, du in call:
            s.put("lead", lead(n, du * s.beat, 2000, vib=0.01, detune=0.01), bar, st)
    return s.mix({"kick": 1.0, "snare": 0.6, "hat": 0.25, "bass": 0.5, "gtr": 0.5, "lead": 0.35, "crash": 0.35,
                  "tom": 0.6},
                 pans={"gtr": -0.35, "lead": 0.3, "hat": 0.2},
                 echo={"lead": (0.5, 0.3, 0.4)}, verb=0.6)


def rally():
    """Breakbeat, D dorian, 140 bpm: busy drums, gritty bass, a folk-ish whistle lead."""
    s = Song(140, 16)
    prog = [("D2", "min7"), ("D2", "min7"), ("C2", "maj"), ("G2", "maj")]
    # classic break: K . . . S . . K . K S . . K S .   in 16ths
    kpos = [0, 1.75, 2.25, 3.5]
    spos = [1, 3]
    for bar in range(16):
        root, kind = prog[bar % 4]
        rm = midi(root)
        for p in kpos:
            s.put("kick", kick(1.0), bar, p)
        for p in spos:
            s.put("snare", snare(210, 0.3), bar, p)
        s.put("snare", snare(210, 0.15), bar, 2.75, 0.35)
        s.put("snare", snare(210, 0.15), bar, 3.75, 0.25)
        for k in range(16):
            s.put("shaker", shaker(), bar, k * 0.25, 0.6 if k % 2 else 0.35)
        if bar % 2 == 1:
            s.put("hat", hat(True), bar, 3.5, 0.6)
        # gritty bass: syncopated, slides an octave
        for st, du, iv in ((0, 0.75, 0), (0.75, 0.5, 0), (1.5, 0.5, 12), (2.5, 0.5, 7), (3, 0.75, 10)):
            s.put("bass", bass_synth(note_name(rm + iv), du * s.beat, cut=350, res_env=2200, grit=3.0), bar, st)
        s.put("pad", pad(chord_names(root, kind), 4 * s.beat, 1100), bar, 0)
        if bar % 8 == 0:
            s.put("crash", crash(), bar, 0)
    tune = [("A4", 0, 0.5), ("D5", 0.5, 0.5), ("E5", 1, 0.5), ("F5", 1.5, 1), ("E5", 2.5, 0.5), ("D5", 3, 1),
            ("C5", 0, 0.5), ("D5", 0.5, 0.5), ("E5", 1, 1), ("G5", 2, 1), ("A5", 3, 1)]
    for rep in (4, 12):
        for i, (n, st, du) in enumerate(tune):
            bar = rep + (0 if i < 6 else 1)
            s.put("lead", lead(n, du * s.beat, 3200, vib=0.008, wave_="square"), bar, st)
        for i, (n, st, du) in enumerate(tune):
            bar = rep + 2 + (0 if i < 6 else 1)
            s.put("lead", lead(n, du * s.beat, 3200, vib=0.008, wave_="square"), bar, st)
    return s.mix({"kick": 1.0, "snare": 0.55, "shaker": 0.35, "hat": 0.3, "bass": 0.55, "pad": 0.25, "lead": 0.32,
                  "crash": 0.35},
                 pans={"shaker": 0.3, "lead": -0.2, "hat": -0.3},
                 echo={"lead": (0.75, 0.35, 0.45)}, verb=0.5)


def ice():
    """Cold and glassy, F# minor, 124 bpm in half time: a steady kick, a snare on 3, ticking hats,
    bell-like plucks in a slow cascade, a wide airy pad and a round sub bass. Glides, like a slide on ice."""
    s = Song(124, 16)
    prog = [("F#2", "min"), ("D2", "maj"), ("A2", "maj"), ("E2", "maj")]
    for bar in range(16):
        root, kind = prog[(bar // 2) % 4]
        rm = midi(root)
        s.put("kick", kick(0.9, 0.4, 140, 40), bar, 0)
        s.put("kick", kick(0.7, 0.4, 140, 40), bar, 2.5)
        s.put("snare", snare(220, 0.35, 0.8), bar, 2)
        for k in range(16):
            if k % 4 != 0:
                s.put("hat", hat(False, 0.03), bar, k * 0.25, 0.35 if k % 2 else 0.2)
        if bar % 2 == 0:
            s.put("pad", pad(chord_names(root, kind) + [note_name(rm + 19)], 8 * s.beat, 2400), bar, 0)
            s.put("bass", bass_synth(note_name(rm - 12), 3.5 * s.beat, cut=220, res_env=300, grit=0.4), bar, 0)
        else:
            s.put("bass", bass_synth(note_name(rm - 12), 1.5 * s.beat, cut=220, res_env=300, grit=0.4), bar, 0)
            s.put("bass", bass_synth(note_name(rm - 5), 1.5 * s.beat, cut=220, res_env=300, grit=0.4), bar, 2)
        # bells: a slow falling cascade over the chord, from bar 4
        if bar >= 4:
            ch = chord(root, kind)
            seq = [ch[2] + 24, ch[1] + 24, ch[0] + 24, ch[2] + 12, ch[1] + 24, ch[0] + 12]
            for k in range(6):
                s.put("bell", pluck(note_name(seq[k]), 0.7 * s.beat, 6000, 0.35), bar, k * (4 / 6))
        if bar % 8 == 0:
            s.put("crash", crash(2.4), bar, 0)
    melody = [("C#6", 0, 2), ("B5", 2, 1), ("A5", 3, 1), ("F#5", 0, 3), ("E5", 3, 1),
              ("A5", 0, 2), ("C#6", 2, 2), ("B5", 0, 4)]
    bars = [8, 8, 8, 9, 9, 10, 10, 11]
    for (n, st, du), bar in zip(melody, bars):
        s.put("lead", lead(n, du * s.beat, 2200, vib=0.004, detune=0.003), bar, st)
        s.put("lead", lead(n, du * s.beat, 2200, vib=0.004, detune=0.003), bar + 4, st)
    return s.mix({"kick": 0.9, "snare": 0.4, "hat": 0.22, "bass": 0.6, "pad": 0.32, "bell": 0.22, "lead": 0.35,
                  "crash": 0.3},
                 pans={"bell": 0.4, "hat": -0.25, "lead": -0.1},
                 echo={"bell": (0.75, 0.45, 0.55), "lead": (0.75, 0.4, 0.5), "snare": (0.75, 0.25, 0.3)}, verb=0.9)


TUNES = {"menu": menu, "gt": gt, "formula": formula, "muscle": muscle, "rally": rally, "ice": ice}


def write_ogg(name, st):
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(st, -1, 1) * 32767).astype(np.int16)
    with tempfile.TemporaryDirectory() as td:
        wav = os.path.join(td, name + ".wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        out = os.path.join(OUT, name + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "2", out],
                       check=True)
    print(name, "%.1fs" % (len(st) / SR), os.path.getsize(out) // 1024, "KB")


if __name__ == "__main__":
    names = sys.argv[1:] or list(TUNES)
    for nm in names:
        write_ogg(nm, TUNES[nm]())
