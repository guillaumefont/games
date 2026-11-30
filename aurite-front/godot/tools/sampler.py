"""A small sampler over VSCO 2 Community Edition (CC0 orchestral samples, github.com/sgossner/VSCO-2-CE), used by
tools/score.py to render Aurite Front's faction themes. Only the rendered music ships, never the samples.
Each instrument is a folder of WAVs whose names carry the pitch. Most of the libraries name middle C "C3", so
names are read one octave up (octave=1); the harp and the solo violin name it "C4" (octave=0). Checked against the
spectrum of a few files. Files are decoded once into a cache of .npy files."""
import os, re, glob, wave, hashlib
import numpy as np

SR = 32000
NOTE = {'C': 0, 'C#': 1, 'DB': 1, 'D': 2, 'D#': 3, 'EB': 3, 'E': 4, 'F': 5, 'F#': 6, 'GB': 6, 'G': 7, 'G#': 8, 'AB': 8, 'A': 9, 'A#': 10, 'BB': 10, 'B': 11}


def read_wav(path):
    w = wave.open(path)
    ch, sw, sr, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
    raw = w.readframes(n)
    if sw == 3:
        b = np.frombuffer(raw, np.uint8).reshape(-1, 3)
        x = (b[:, 0].astype(np.int32) | (b[:, 1].astype(np.int32) << 8) | (b[:, 2].astype(np.int32) << 16))
        x = np.where(x >= 1 << 23, x - (1 << 24), x).astype(np.float32) / (1 << 23)
    elif sw == 2:
        x = np.frombuffer(raw, '<i2').astype(np.float32) / 32768
    else:
        x = (np.frombuffer(raw, np.uint8).astype(np.float32) - 128) / 128
    x = x.reshape(-1, ch)
    if ch == 1: x = np.repeat(x, 2, 1)
    x = x[:, :2]
    if sr != SR:
        t = np.arange(int(len(x) * SR / sr)) * sr / SR
        x = np.stack([np.interp(t, np.arange(len(x)), x[:, c]) for c in range(2)], 1).astype(np.float32)
    return x


class Inst:
    """One instrument: files sorted by pitch, with velocity layers (v1 soft ... v3 loud) and round robins."""
    def __init__(self, root, pattern, cache, octave=1, gain=1.0, name=None, fixed=None, pitch_of=None):
        self.name = name or pattern; self.gain = gain; self.cache = cache
        files = sorted(glob.glob(os.path.join(root, pattern)))
        if not files: raise SystemExit('no samples for ' + pattern)
        self.z = []   # (midi, vel 0..1, path)
        for f in files:
            b = os.path.basename(f)
            vm = re.search(r'_v(\d)', b) or re.search(r'_(ppp|pp|p|mp|mf|f|ff|fff)[_.]', b)
            if vm and vm.group(1).isdigit(): v = int(vm.group(1))
            elif vm: v = ['ppp', 'pp', 'p', 'mp', 'mf', 'f', 'ff', 'fff'].index(vm.group(1)) / 2.0 + .5
            else: v = 2
            if fixed is not None or pitch_of is not None:
                self.z.append([fixed if pitch_of is None else pitch_of(b), v, f]); continue
            nm = re.search(r'(?<![A-Za-z])([A-G])(#|b)?(-?\d)(?!\d)', b.replace('sus', '').replace('Sus', ''))
            if not nm: continue
            pc = NOTE[(nm.group(1) + (nm.group(2) or '')).upper()]
            nom = 12 * (int(nm.group(3)) + 1) + pc
            self.z.append([nom, v, f])
        for e in self.z:
            if fixed is None and pitch_of is None: e[0] += 12 * octave
        vs = sorted(set(e[1] for e in self.z))
        for e in self.z: e[1] = (vs.index(e[1]) / max(1, len(vs) - 1)) if len(vs) > 1 else .5
        self.lo = min(e[0] for e in self.z); self.hi = max(e[0] for e in self.z)
        self.rr = 0

    def load(self, path):
        key = hashlib.md5(path.encode()).hexdigest()[:16]
        p = os.path.join(self.cache, key + '.npy')
        if os.path.exists(p): return np.load(p)
        x = read_wav(path)
        # trim the silence before the attack
        a = np.abs(x).max(1); thr = a.max() * .02
        i = max(0, int(np.argmax(a > thr)) - 40)
        x = x[i:]
        np.save(p, x); return x

    def pick(self, midi, vel):
        best = min(self.z, key=lambda e: (abs(e[0] - midi) + 3 * abs(e[1] - vel), e[2]))
        cands = [e for e in self.z if e[0] == best[0] and e[1] == best[1]]
        self.rr += 1
        return cands[self.rr % len(cands)]

    def note(self, midi, dur, vel=.7, rel=.25, att=0.0):
        """Stereo note at midi for dur seconds (then a release), pitched from the nearest sample."""
        e = self.pick(midi, vel)
        x = self.load(e[2])
        r = 2 ** ((midi - e[0]) / 12)
        n = int((dur + rel) * SR)
        src = np.arange(n) * r
        if src[-1] >= len(x) - 1:
            n = int((len(x) - 2) / r); src = src[:n]
        y = np.stack([np.interp(src, np.arange(len(x)), x[:, c]) for c in range(2)], 1).astype(np.float32)
        env = np.ones(len(y), np.float32)
        d = int(dur * SR)
        if d < len(y):
            k = len(y) - d; env[d:] = np.linspace(1, 0, k) ** 2
        else:   # the sample ran out before the note did: fade its end
            k = min(len(y), int(.3 * SR)); env[-k:] *= np.linspace(1, 0, k) ** 2
        if att > 0:
            k = min(len(y), int(att * SR)); env[:k] *= np.linspace(0, 1, k)
        return y * env[:, None] * self.gain * (.35 + .65 * vel)
