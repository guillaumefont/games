"""Zinc's background music: two original café loops synthesised from scratch (no samples, no downloads).

Guillaume, 2026-12-15: "Also add a background music. It's quite empty sound for now."
The table is a French café, so the music is the café's band, small and acoustic:
  valse   a musette waltz in A minor (accordion lead, oom-pah-pah of bass and accordion chords,
          brushes) for the title, the menus and the attract demo
  swing   a medium swing in D minor (clarinet lead, walking bass, guitar "pompe" on 2 and 4,
          brushes) under play, quieter so the table's own sounds stay on top

Both tunes are written note by note below (melodies and changes are Zinc's own). Every loop is a
whole number of bars and wraps its reverb tail round to the start, so it loops without a seam.
Run:  python3 tools/music/make_music.py [valse|swing]   (numpy + scipy + ffmpeg)  ->  music/<name>.ogg
Change a tune: edit its function below and re-run; commit the .ogg files.
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "music")
rng = np.random.default_rng(1908)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def t_of(dur):
    return np.arange(int(dur * SR)) / SR


def lp(x, fc, order=2):
    return sosfilt(butter(order, min(fc, SR * 0.45), "low", fs=SR, output="sos"), x)


def hp(x, fc, order=2):
    return sosfilt(butter(order, fc, "high", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, min(hi, SR * 0.45)], "band", fs=SR, output="sos"), x)


def perc(n, decay):
    return np.exp(-np.arange(n) / (decay * SR))


def adsr(n, a, d, s, r):
    e = np.full(n, s, dtype=float)
    A, D, R = max(1, int(a * SR)), max(1, int(d * SR)), max(1, int(r * SR))
    A = min(A, n)
    e[:A] = np.linspace(0, 1, A, endpoint=False)
    m = min(D, n - A)
    if m > 0:
        e[A:A + m] = np.linspace(1, s, m, endpoint=False)
    R = min(R, n)
    e[n - R:] *= np.linspace(1, 0, R)
    return e


# ---------------------------------------------------------------- the band

def accordion(m, dur, vol=1.0, bright=3200):
    """Three free reeds, two of them tuned a little apart (the 'wet' musette tremolo), plus the
    bassoon reed an octave down; a bellows swell on the attack."""
    f = hz(m)
    t = t_of(dur + 0.08)
    x = np.zeros(len(t))
    for mult, det, g in ((1.0, 0.0, 1.0), (1.0, 0.0042, 0.8), (1.0, -0.0031, 0.7), (0.5, 0.0, 0.45)):
        ph = (t * f * mult * (1 + det) + rng.random()) % 1.0
        # a reed: a narrow pulse, rich but softer than a saw
        x += (np.where(ph < 0.32, 1.0, -0.47) - 0.0) * g
    x = lp(x, bright)
    x = bp(x, 180, 5200, 1)
    swell = 1 + 0.06 * np.sin(2 * np.pi * 0.7 * t + rng.random() * 6)
    return x * adsr(len(t), 0.035, 0.12, 0.82, 0.07) * swell * 0.16 * vol


def clarinet(m, dur, vol=1.0):
    """Odd harmonics (a hollow square), a breath of noise and a late, gentle vibrato."""
    f = hz(m)
    t = t_of(dur + 0.06)
    vib = 1 + 0.0045 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.18) / 0.3, 0, 1)
    ph = np.cumsum(f * vib) / SR
    x = sum(np.sin(2 * np.pi * k * ph) / k ** 1.25 for k in (1, 3, 5, 7, 9))
    x = lp(x, 2600) + bp(rng.standard_normal(len(t)), 1500, 4000) * 0.04
    return x * adsr(len(t), 0.03, 0.1, 0.85, 0.06) * 0.32 * vol


def upright(m, dur, vol=1.0):
    """A plucked double bass: round fundamental, a woody second partial, a soft finger thump."""
    f = hz(m)
    n = int(max(dur, 0.25) * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t) * perc(n, 0.12) \
        + 0.12 * np.sin(2 * np.pi * 3 * f * t) * perc(n, 0.05)
    thump = lp(rng.standard_normal(n), 400) * perc(n, 0.012) * 0.6
    e = perc(n, 0.55) * np.minimum(1, np.arange(n) / (0.004 * SR))
    e[-int(0.03 * SR):] *= np.linspace(1, 0, int(0.03 * SR))
    return (x + thump) * e * 0.5 * vol


def guitar(notes, dur, vol=1.0, strum=0.009):
    """A short strummed chord (Karplus-Strong strings), damped quickly like the 'pompe'."""
    n = int(dur * SR)
    out = np.zeros(n + int(strum * SR * len(notes)) + 10)
    for k, m in enumerate(notes):
        p = int(SR / hz(m))
        buf = rng.uniform(-1, 1, p)
        y = np.zeros(n)
        idx = 0
        for i in range(n):
            v = buf[idx]
            nxt = buf[(idx + 1) % p]
            buf[idx] = 0.5 * (v + nxt) * 0.994
            y[i] = v
            idx = (idx + 1) % p
        o = int(k * strum * SR)
        out[o:o + n] += y
    out = hp(out, 120) * perc(len(out), dur * 0.45)
    out[-int(0.02 * SR):] *= np.linspace(1, 0, int(0.02 * SR))
    return out * 0.22 * vol


def piano(notes, dur, vol=1.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for m in notes:
        f = hz(m)
        for k, g, dcy in ((1, 1.0, 0.9), (2, 0.4, 0.5), (3, 0.18, 0.3), (4.02, 0.08, 0.15)):
            x += np.sin(2 * np.pi * f * k * t) * g * perc(n, dcy)
    x[-int(0.03 * SR):] *= np.linspace(1, 0, int(0.03 * SR))
    return lp(x, 3500) * np.minimum(1, np.arange(n) / 60) * 0.12 * vol / max(1, len(notes) ** 0.5)


def brush_swish(dur=0.32, vol=1.0):
    """A brush swept round the snare head: filtered noise that fades in and out."""
    n = int(dur * SR)
    e = np.sin(np.pi * np.arange(n) / n) ** 1.5
    return bp(rng.standard_normal(n), 2000, 9000) * e * 0.10 * vol


def brush_tap(vol=1.0):
    n = int(0.09 * SR)
    x = bp(rng.standard_normal(n), 1500, 8000) * perc(n, 0.02)
    return x * 0.22 * vol


def ride(vol=1.0):
    n = int(0.45 * SR)
    t = np.arange(n) / SR
    metal = sum(np.sin(2 * np.pi * f * t + rng.random() * 6) for f in (3120, 4370, 5210, 6830))
    x = (hp(rng.standard_normal(n), 6000) * 0.5 + metal * 0.25) * perc(n, 0.16)
    return x * 0.06 * vol


def kick_soft(vol=1.0):
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    f = 50 + 40 * np.exp(-t * 30)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * perc(n, 0.09) * 0.35 * vol


# ---------------------------------------------------------------- arranging

class Song:
    def __init__(self, bpm, bars, per_bar, swing=0.0):
        self.beat = 60.0 / bpm
        self.per_bar = per_bar
        self.length = int(round(bars * per_bar * self.beat * SR))
        self.swing = swing   # how late an off-beat eighth lands, in beats (1/6 = triplet swing)
        self.tracks = {}

    def at(self, bar, beat):
        frac = beat % 1.0
        if self.swing and abs(frac - 0.5) < 1e-6:
            beat += self.swing
        return int(round((bar * self.per_bar + beat) * self.beat * SR))

    def put(self, track, sound, bar, beat, gain=1.0):
        buf = self.tracks.setdefault(track, np.zeros(self.length + SR * 4))
        i = self.at(bar, beat) + int(rng.normal(0, 0.004) * SR) if track != "bass" else self.at(bar, beat)
        i = max(0, i)
        buf[i:i + len(sound)] += sound[:len(buf) - i] * gain

    def mix(self, levels, pans, verb=0.3):
        L = np.zeros(self.length + SR * 4)
        R = np.zeros(self.length + SR * 4)
        for name, buf in self.tracks.items():
            x = buf * levels.get(name, 1.0)
            p = pans.get(name, 0.0)
            L += x * np.sqrt(0.5 * (1 - p))
            R += x * np.sqrt(0.5 * (1 + p))
        # a small room: a handful of early reflections and a short diffuse tail
        for ch, sk in ((L, 1.0), (R, 1.09)):
            wet = np.zeros_like(ch)
            src = lp(ch, 3800)
            for d_ms, g in ((17, 0.5), (23, 0.42), (31, 0.36), (41, 0.3), (53, 0.24), (71, 0.2), (97, 0.14),
                            (131, 0.1), (173, 0.07)):
                d = int(d_ms * sk * SR / 1000)
                wet[d:] += src[:-d] * g
            ch += wet * verb
        # wrap the tail round to the start: a seamless loop
        # (filter first: a filter after the wrap would restart at the seam and click)
        L, R = hp(L, 35), hp(R, 35)
        n = self.length
        for ch in (L, R):
            ch[:SR * 4] += ch[n:n + SR * 4]
        st = np.stack([L[:n], R[:n]], axis=1)
        st *= 0.13 / max(np.sqrt(np.mean(st ** 2)), 1e-6)
        st = np.tanh(st * 1.1) / 1.1
        st *= min(1.0, 0.8 / max(1e-6, np.max(np.abs(st))))
        return st


# chord shapes, as midi notes: the bass root and the voicing the band plays
A2, B2, C3, D3, E2, F2, G2 = 45, 47, 48, 50, 40, 41, 43
CH = {
    "Am": [57, 60, 64], "A7": [57, 61, 64, 67], "Dm": [57, 62, 65], "E7": [56, 59, 62, 64],
    "C": [55, 60, 64], "G7": [55, 59, 62, 65], "Dm6": [57, 62, 65, 71], "Gm6": [58, 62, 64, 67],
    "Bb7": [58, 62, 65, 68], "F": [57, 60, 65], "C7": [58, 60, 64, 67], "D7": [57, 60, 62, 66],
}
ROOT = {"Am": A2, "A7": A2, "Dm": D3, "E7": E2, "C": C3, "G7": G2, "Dm6": D3, "Gm6": G2, "Bb7": 46,
        "F": F2, "C7": C3, "D7": D3}
FIFTH = {k: v + 7 if v + 7 <= 52 else v - 5 for k, v in ROOT.items()}


# ---------------------------------------------------------------- the tunes

def valse():
    """Title and menus: a musette waltz, A minor, AABA of 8 bars."""
    s = Song(150, 32, 3)
    A1 = [
        [(0, 1, 76), (1, .5, 77), (1.5, .5, 76), (2, .5, 75), (2.5, .5, 76)],
        [(0, 1, 72), (1, 2, 69)],
        [(0, 1, 71), (1, .5, 72), (1.5, .5, 71), (2, .5, 70), (2.5, .5, 71)],
        [(0, 1, 68), (1, 2, 64)],
        [(0, 1, 74), (1, .5, 76), (1.5, .5, 74), (2, .5, 71), (2.5, .5, 74)],
        [(0, 1, 80), (1, 1, 77), (2, 1, 74)],
        [(0, .5, 72), (.5, .5, 71), (1, .5, 72), (1.5, .5, 76), (2, 1, 81)],
        [(0, 1, 76), (1, 2, 69)],
    ]
    A2 = [
        A1[0],
        [(0, 1, 73), (1, 1, 76), (2, 1, 79)],
        [(0, 1, 77), (1, .5, 76), (1.5, .5, 77), (2, .5, 76), (2.5, .5, 74)],
        [(0, 1, 74), (1, 2, 69)],
        [(0, 1, 72), (1, .5, 76), (1.5, .5, 72), (2, 1, 69)],
        [(0, 1, 71), (1, .5, 74), (1.5, .5, 71), (2, 1, 68)],
        [(0, 3, 69)],
        [(0, .5, 64), (.5, .5, 68), (1, .5, 69), (1.5, .5, 71), (2, .5, 72), (2.5, .5, 74)],
    ]
    B = [
        [(0, 1, 76), (1, 1, 79), (2, 1, 84)],
        [(0, 1.5, 81), (1.5, .5, 79), (2, 1, 76)],
        [(0, 1, 77), (1, 1, 74), (2, 1, 71)],
        [(0, .5, 74), (.5, .5, 77), (1, 1, 79), (2, 1, 77)],
        [(0, 1, 77), (1, .5, 76), (1.5, .5, 74), (2, 1, 71)],
        [(0, 1, 74), (1, 2, 67)],
        [(0, 1, 72), (1, .5, 74), (1.5, .5, 76), (2, 1, 79)],
        [(0, 1, 80), (1, 1, 76), (2, 1, 71)],
    ]
    A3 = A2[:6] + [[(0, 2, 69), (2, 1, 76)], [(0, 1, 80), (1, 1, 74), (2, 1, 71)]]
    melody = A1 + A2 + B + A3
    changes = (["Am", "Am", "E7", "E7", "E7", "E7", "Am", "Am"]
               + ["Am", "A7", "Dm", "Dm", "Am", "E7", "Am", "E7"]
               + ["C", "C", "G7", "G7", "G7", "G7", "C", "E7"]
               + ["Am", "A7", "Dm", "Dm", "Am", "E7", "Am", "E7"])
    for bar in range(32):
        c = changes[bar]
        # oom: the bass, root then fifth on alternate bars; pah-pah: the accordion's left hand
        s.put("bass", upright(ROOT[c] if bar % 2 == 0 else FIFTH[c], s.beat * 0.95), bar, 0)
        for b in (1, 2):
            s.put("chords", _chord_acc(c, s.beat * 0.5), bar, b, 0.9 if b == 1 else 0.75)
        s.put("drums", brush_tap(0.8), bar, 0)
        s.put("drums", brush_swish(s.beat * 1.6, 0.8), bar, 1)
        if bar >= 16 and bar < 24:   # the bridge gets a piano doubling the chords an octave up
            s.put("piano", piano([n + 12 for n in CH[c]], s.beat * 0.6), bar, 1, 0.8)
            s.put("piano", piano([n + 12 for n in CH[c]], s.beat * 0.6), bar, 2, 0.6)
        for b, d, m in melody[bar]:
            s.put("lead", accordion(m, d * s.beat * 0.97), bar, b)
    return s.mix({"bass": 1.0, "chords": 0.6, "drums": 0.9, "lead": 1.0, "piano": 0.9},
                 {"chords": -0.3, "drums": 0.25, "lead": 0.1, "piano": 0.35}, verb=0.32)


def _chord_acc(c, dur):
    x = None
    for m in CH[c]:
        a = accordion(m, dur, 0.55, bright=2200)
        x = a if x is None else x + a
    return x


def swing():
    """Under play: a medium swing, D minor, AABA of 8 bars."""
    s = Song(138, 32, 4, swing=1 / 6)
    A = [
        [(.5, .5, 69), (1, .5, 74), (1.5, .5, 77), (2, 1.5, 76), (3.5, .5, 74)],
        [(0, 1, 73), (1, 1, 74), (2, 2, 69)],
        [(.5, .5, 70), (1, .5, 74), (1.5, .5, 79), (2, 1.5, 77), (3.5, .5, 76)],
        [(0, 1, 74), (1, .5, 76), (1.5, .5, 74), (2, 2, 70)],
        [(0, .5, 73), (.5, .5, 76), (1, .5, 79), (1.5, .5, 81), (2, 1, 79), (3, .5, 77), (3.5, .5, 76)],
        [(0, 1, 77), (1, .5, 76), (1.5, .5, 74), (2, 1, 73), (3, 1, 69)],
        [(0, 1, 74), (1, .5, 77), (1.5, .5, 81), (2, 2, 81)],
        [(0, .5, 79), (.5, .5, 77), (1, .5, 76), (1.5, .5, 73), (2, 1, 69)],
    ]
    A2 = A[:4] + [
        [(0, .5, 70), (.5, .5, 74), (1, .5, 77), (1.5, .5, 80), (2, 1.5, 79), (3.5, .5, 77)],
        [(0, 1, 76), (1, 1, 73), (2, 1, 69), (3, 1, 67)],
        [(0, 1, 65), (1, .5, 69), (1.5, .5, 74), (2, 2, 74)],
        [(2, .5, 69), (2.5, .5, 72), (3, .5, 74), (3.5, .5, 76)],
    ]
    B = [
        [(0, 1.5, 77), (1.5, .5, 76), (2, 1, 77), (3, 1, 81)],
        [(0, 2, 79), (2, 1, 77), (3, 1, 72)],
        [(0, .5, 76), (.5, .5, 79), (1, .5, 82), (1.5, .5, 81), (2, 1, 79), (3, 1, 76)],
        [(0, 1, 72), (1, 1, 70), (2, 2, 67)],
        [(0, .5, 69), (.5, .5, 72), (1, .5, 77), (1.5, .5, 81), (2, 1.5, 84), (3.5, .5, 81)],
        [(0, 1, 78), (1, 1, 74), (2, 1, 72), (3, 1, 66)],
        [(0, 1, 67), (1, .5, 70), (1.5, .5, 74), (2, 1, 79), (3, 1, 77)],
        [(0, 1, 76), (1, 1, 73), (2, 1, 79), (3, 1, 76)],
    ]
    A3 = A2[:6] + [
        [(0, 1, 74), (1, .5, 69), (1.5, .5, 65), (2, 2, 62)],
        [(2, .5, 73), (2.5, .5, 76), (3, 1, 73)],
    ]
    melody = A + A2 + B + A3
    changes = (["Dm6", "Dm6", "Gm6", "Gm6", "A7", "A7", "Dm6", "A7"]
               + ["Dm6", "Dm6", "Gm6", "Gm6", "Bb7", "A7", "Dm6", "Dm6"]
               + ["F", "F", "C7", "C7", "F", "D7", "Gm6", "A7"]
               + ["Dm6", "Dm6", "Gm6", "Gm6", "Bb7", "A7", "Dm6", "A7"])
    for bar in range(32):
        c = changes[bar]
        nxt = ROOT[changes[(bar + 1) % 32]]
        r = ROOT[c]
        third = CH[c][1] - 12 if CH[c][1] - 12 > r else CH[c][1]
        # walking bass: root, a chord tone, the fifth, then a half step into the next root
        walk = [r, third if bar % 2 else r + 12, FIFTH[c], nxt + (1 if bar % 2 else -1)]
        for b, m in enumerate(walk):
            s.put("bass", upright(m, s.beat * 0.9, 1.0 if b == 0 else 0.85), bar, b)
        # la pompe: a short bass-string strum on 1 and 3, a sharp chop on 2 and 4
        for b in range(4):
            v = [n + 12 for n in CH[c]]
            s.put("guitar", guitar(v, s.beat * (0.55 if b % 2 == 0 else 0.3)), bar, b, 0.6 if b % 2 == 0 else 1.0)
        # brushes: swish on 2 and 4, a ride's ding-ding-a-ding
        s.put("drums", brush_swish(s.beat * 0.9), bar, 1)
        s.put("drums", brush_swish(s.beat * 0.9), bar, 3)
        for b in (0, 1, 1.5, 2, 3, 3.5):
            s.put("ride", ride(1.0 if b in (1, 3) else 0.7), bar, b)
        s.put("drums", kick_soft(0.6), bar, 0)
        # the band's accordion holds soft chords where the clarinet rests
        if bar % 8 in (1, 3, 7):
            s.put("pad", _chord_acc(c, s.beat * 3.6), bar, 0, 0.5)
        for b, d, m in melody[bar]:
            s.put("lead", clarinet(m, d * s.beat * 0.95), bar, b)
    return s.mix({"bass": 1.0, "guitar": 0.75, "drums": 0.9, "ride": 0.9, "lead": 0.95, "pad": 0.5},
                 {"guitar": -0.35, "ride": 0.35, "drums": 0.15, "lead": 0.05, "pad": 0.3}, verb=0.3)


TUNES = {"valse": valse, "swing": swing}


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
    for nm in sys.argv[1:] or list(TUNES):
        write_ogg(nm, TUNES[nm]())
