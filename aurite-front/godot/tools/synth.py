#!/usr/bin/env python3
"""Offline renderer for Aurite Front's sound: the web version's WebAudio synth recipes,
rendered to WAV. Run: python3 tools/synth.py <project dir>. The music is tools/score.py (faction themes)."""
import sys, os, wave
import numpy as np

SR = 32000
rng = np.random.default_rng(7)
NOISE = rng.uniform(-1, 1, SR * 4).astype(np.float32)


def biquad_mag(kind, f, q, freqs):
    """Magnitude response of an RBJ biquad (lowpass/highpass/bandpass) at freqs."""
    w0 = 2 * np.pi * f / SR
    w = 2 * np.pi * freqs / SR
    alpha = np.sin(w0) / (2 * q)
    c = np.cos(w0)
    if kind == 'lowpass':
        b = [(1 - c) / 2, 1 - c, (1 - c) / 2]
    elif kind == 'highpass':
        b = [(1 + c) / 2, -(1 + c), (1 + c) / 2]
    else:
        b = [alpha, 0, -alpha]
    a = [1 + alpha, -2 * c, 1 - alpha]
    z = np.exp(-1j * w)
    H = (b[0] + b[1] * z + b[2] * z * z) / (a[0] + a[1] * z + a[2] * z * z)
    return np.abs(H)


def filt(sig, kind, f0, f1=None, q=None, dur=None):
    """Filter with an (exponentially) swept cutoff via overlap-add FFT chunks."""
    q = q or 0.707
    n = len(sig)
    N = 512
    hop = N // 2
    win = np.hanning(N).astype(np.float32)
    out = np.zeros(n + N, np.float32)
    padded = np.concatenate([sig, np.zeros(N, np.float32)])
    freqs = np.fft.rfftfreq(N, 1 / SR)
    dur = dur or n / SR
    for s in range(0, n, hop):
        t = (s + hop) / SR
        if f1 and f1 != f0:
            k = min(1.0, t / dur)
            f = f0 * (f1 / f0) ** k
        else:
            f = f0
        f = min(max(f, 20), SR / 2 - 100)
        seg = padded[s:s + N] * win
        spec = np.fft.rfft(seg) * biquad_mag(kind, f, q, freqs)
        out[s:s + N] += np.fft.irfft(spec, N).astype(np.float32)
    return out[:n]


def env_exp(n, vol, att, dur):
    """WebAudio-style: .0001 -> vol over att (exponential), then -> .0001 at dur."""
    t = np.arange(n) / SR
    e = np.empty(n, np.float32)
    a = t < att
    e[a] = 0.0001 * (vol / 0.0001) ** (t[a] / att)
    b = ~a
    k = np.clip((t[b] - att) / max(1e-4, dur - att), 0, 1)
    e[b] = vol * (0.0001 / vol) ** k
    e[t > dur] = 0
    return e


def nz(buf, t, dur, kind, f, vol, f2=None, q=None):
    n = int((dur + 0.05) * SR)
    off = rng.integers(0, len(NOISE) - n - 1)
    s = filt(NOISE[off:off + n].copy(), kind, f, f2, q, dur)
    s *= env_exp(n, vol, 0.004, dur)
    mix(buf, t, s)


def osc(kind, f1, f2, n, dur):
    t = np.arange(n) / SR
    if f2 != f1:
        k = np.clip(t / dur, 0, 1)
        f = f1 * (f2 / f1) ** k
    else:
        f = np.full(n, f1)
    ph = np.cumsum(f) / SR
    if kind == 'sine':
        return np.sin(2 * np.pi * ph)
    if kind == 'square':
        return np.sign(np.sin(2 * np.pi * ph))
    if kind == 'sawtooth':
        return 2 * (ph % 1) - 1
    if kind == 'triangle':
        return 2 * np.abs(2 * (ph % 1) - 1) - 1


def tn(buf, t, f1, f2, dur, kind, vol, att=0.004):
    n = int((dur + 0.05) * SR)
    s = osc(kind, f1, f2, n, dur).astype(np.float32) * env_exp(n, vol, att, dur)
    mix(buf, t, s)


def mix(buf, t, s):
    i = int(t * SR)
    if i >= len(buf):
        return
    m = min(len(s), len(buf) - i)
    buf[i:i + m] += s[:m]


def crack(buf, t, vol, f=3200, dur=.012):
    """The attack of a shot: a few milliseconds of bright noise, so a hit starts with a snap, not a fade-in."""
    nz(buf, t, dur, 'highpass', f, vol)


def thump(buf, t, f1, f2, dur, vol):
    """A low body under a shot or a blast: a fast falling sine that is felt more than heard."""
    tn(buf, t, f1, f2, dur, 'sine', vol, .002)


def impulse(dur, decay):
    n = int(SR * dur)
    return (rng.uniform(-1, 1, n) * (1 - np.arange(n) / n) ** decay).astype(np.float32)


IMP = impulse(2.6, 3)


def reverb(dry, wet):
    if wet <= 0:
        return dry
    L = len(dry) + len(IMP)
    F = 1 << int(np.ceil(np.log2(L)))
    r = np.fft.irfft(np.fft.rfft(dry, F) * np.fft.rfft(IMP, F), F)[:L].astype(np.float32)
    r *= 0.32 * wet * 1.6 / max(1e-6, np.sqrt(np.sum(IMP ** 2)))
    out = np.concatenate([dry, np.zeros(len(IMP), np.float32)]) + r
    return out


def trim(s):
    a = np.abs(s)
    thr = a.max() * 0.002 if a.max() > 0 else 0
    idx = np.where(a > thr)[0]
    end = idx[-1] + 200 if len(idx) else len(s)
    s = s[:end]
    fade = min(len(s), int(0.02 * SR))
    s[-fade:] *= np.linspace(1, 0, fade)
    return s


def write_wav(path, s, sr=SR, stereo=False):
    s = np.clip(s, -1, 1)
    data = (s * 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(2 if stereo else 1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())


def sfx(name):
    b = np.zeros(SR * 4, np.float32)
    t = 0.005
    wet = 0.2
    if name == 'gun':
        wet = .12; nz(b, t, .05, 'bandpass', 2600, .22, None, 1.2); tn(b, t, 190, 90, .035, 'square', .05)
    elif name == 'snipe':
        wet = .55; nz(b, t, .035, 'highpass', 2800, .45); nz(b, t + .01, .3, 'bandpass', 900, .12, 300); tn(b, t, 900, 120, .06, 'square', .06)
    elif name == 'shell':
        wet = .3; nz(b, t, .28, 'lowpass', 1400, .45, 250); tn(b, t, 120, 42, .26, 'sine', .4)
    elif name == 'heavy':
        wet = .4; nz(b, t, .4, 'lowpass', 1100, .6, 160); tn(b, t, 90, 32, .38, 'sine', .55); nz(b, t + .04, .25, 'bandpass', 500, .15, 200)
    elif name == 'mortar':
        wet = .35; tn(b, t, 170, 55, .22, 'sine', .45); nz(b, t, .18, 'lowpass', 700, .3, 200); nz(b, t + .05, .5, 'bandpass', 1200, .04, 3000)
    elif name == 'rocket':
        wet = .25; nz(b, t, .4, 'bandpass', 500, .25, 2800, .8); tn(b, t, 260, 900, .3, 'sawtooth', .03)
    elif name == 'flak':
        wet = .3; nz(b, t, .09, 'lowpass', 1800, .3); nz(b, t + .1, .09, 'lowpass', 1600, .26); tn(b, t, 300, 120, .06, 'square', .04)
    elif name == 'flame':
        wet = .15; nz(b, t, .38, 'bandpass', 800, .2, 1500, .6); nz(b, t, .3, 'lowpass', 300, .15)
    elif name == 'arc':
        wet = .35; tn(b, t, 1900, 180, .2, 'sawtooth', .08); tn(b, t, 700, 3200, .12, 'square', .035); nz(b, t, .14, 'highpass', 4200, .12)
    elif name == 'small':
        wet = .2; nz(b, t, .22, 'lowpass', 800, .25, 200)
    elif name == 'boom':
        wet = .45; nz(b, t, .9, 'lowpass', 700, .6, 70); tn(b, t, 95, 28, .6, 'sine', .55); nz(b, t + .08, .6, 'highpass', 1800, .06)
    elif name == 'bigboom':
        wet = .7; nz(b, t, 1.8, 'lowpass', 900, .9, 40); tn(b, t, 70, 20, 1.4, 'sine', .8); nz(b, t + .12, 1.2, 'bandpass', 600, .2, 150); nz(b, t + .2, .9, 'highpass', 2400, .07)
    elif name == 'click':
        wet = 0; tn(b, t, 1400, 1000, .03, 'square', .04)
    elif name in ('ack', 'ack_ashen'):
        wet = .08; nz(b, t, .05, 'bandpass', 2400, .06, None, 3); f = 820 if name == 'ack_ashen' else 1180
        tn(b, t + .03, f, f, .05, 'square', .035); tn(b, t + .09, f * 1.33, f * 1.33, .06, 'square', .03)
    elif name == 'ready':
        wet = .3
        for i, f in enumerate([660, 880, 1320]):
            tn(b, t + i * .08, f, f, .14, 'triangle', .13)
    elif name == 'alert':
        wet = .25
        for k in range(2):
            tn(b, t + k * .36, 560, 560, .14, 'square', .06); tn(b, t + k * .36 + .17, 420, 420, .16, 'square', .06)
    elif name == 'place':
        wet = .25; tn(b, t, 200, 80, .22, 'square', .07); nz(b, t, .3, 'lowpass', 500, .25); nz(b, t + .12, .15, 'bandpass', 1500, .05)
    elif name == 'shard':
        # glassy ping: two detuned high sines over a short bright click
        wet = .35; nz(b, t, .03, 'highpass', 5200, .14); tn(b, t, 2600, 2350, .16, 'sine', .055); tn(b, t, 3920, 3500, .12, 'sine', .03); tn(b, t, 1300, 1200, .1, 'triangle', .03)
    elif name == 'geode':
        # a sling thump, then a ringing crystal
        wet = .4; tn(b, t, 150, 60, .2, 'sine', .4); nz(b, t, .14, 'lowpass', 600, .22, 200)
        tn(b, t + .03, 1760, 1700, .45, 'sine', .05); tn(b, t + .03, 2640, 2560, .35, 'sine', .03)
    elif name == 'burrow':
        # dirt shifting: low rumble and gritty noise
        wet = .2; nz(b, t, .45, 'lowpass', 420, .3, 140); nz(b, t + .05, .3, 'bandpass', 1100, .08, 600, 1.5); tn(b, t, 70, 45, .35, 'sine', .18)
    elif name == 'ack_choir':
        # a soft hummed chord instead of a radio chirp
        wet = .3
        for f, v in ((440, .03), (554, .024), (660, .02)):
            tn(b, t, f, f * 1.01, .22, 'sine', v, .03)
    elif name == 'horn':
        # a ship's horn: two low detuned saws swelling and fading, a boat answering the yard (naval and air phase 8)
        wet = .45
        for f, v in ((116, .09), (117.5, .08), (174, .04)):
            tn(b, t, f, f * .99, .9, 'sawtooth', v, .12)
        b[:] = filt(b, 'lowpass', 900)
    elif name == 'splash':
        # water thrown up: a soft thud and a falling hiss (a shell into the sea, a ship going down)
        wet = .35; tn(b, t, 110, 50, .18, 'sine', .3); nz(b, t, .6, 'bandpass', 1800, .3, 500, .7); nz(b, t + .08, .5, 'highpass', 3000, .06)
    elif name == 'whistle':
        # a bomb falling: a thin whistle that drops in pitch
        wet = .3; tn(b, t, 1500, 620, .55, 'sine', .07); nz(b, t, .5, 'bandpass', 1400, .025, 700, 4)
    elif name == 'hit':
        # a round glancing off armour: a short metallic tink over a dull knock
        wet = .18; nz(b, t, .03, 'bandpass', 3400, .3, None, 4); tn(b, t, 2650, 2500, .09, 'triangle', .12); tn(b, t, 3900, 3700, .06, 'sine', .06)
        nz(b, t, .06, 'lowpass', 900, .3, 300); tn(b, t, 180, 90, .05, 'sine', .25, .002)
    elif name == 'siren':
        wet = .4
        n = int(2.7 * SR); tt = np.arange(n) / SR
        f = np.empty(n)
        for i, x in enumerate(tt):
            k = x % .85
            f[i] = 380 + 500 * (k / .45) if k < .45 else 880 - 500 * ((k - .45) / .4)
        ph = np.cumsum(f) / SR
        s = (2 * (ph % 1) - 1).astype(np.float32)
        g = np.clip(tt / .1, 0, 1) * 0.07
        g[tt > 2.3] *= np.clip(1 - (tt[tt > 2.3] - 2.3) / .3, 0, 1)
        s = filt(s * g.astype(np.float32), 'lowpass', 1800)
        mix(b, t, s)
    # punch (2026-12-02 review: combat sat 8 to 30 dB under the music): weapons and blasts get a snap and a low body
    P = PUNCH.get(name)
    if P and P[0]:
        crack(b, t, P[0], P[1])
        if P[2]: thump(b, t, P[2], P[2] * .4, P[3], P[4])
    b = trim(b)
    out = trim(reverb(b, wet))
    # a soft saturation fattens the sound, so it holds its own against the music without clipping
    k = DRIVE.get(name, 1.0)
    if k > 1:
        out = np.tanh(out / np.abs(out).max() * k) / np.tanh(k)
    return out


# snap level, snap high-pass (Hz), body start freq (0 = none), body length (s), body level
PUNCH = {
    'gun': (.35, 3000, 140, .05, .35), 'snipe': (.5, 3500, 120, .08, .3), 'shell': (.45, 2500, 90, .16, .6),
    'heavy': (.5, 2200, 75, .22, .7), 'mortar': (.4, 2400, 110, .14, .55), 'rocket': (.3, 2800, 120, .1, .35),
    'flak': (.4, 2800, 130, .06, .35), 'flame': (0, 0, 0, 0, 0), 'arc': (.3, 4000, 0, 0, 0), 'small': (.35, 2000, 100, .1, .5),
    'boom': (.6, 1800, 60, .35, .8), 'bigboom': (.7, 1500, 50, .6, .9), 'geode': (.3, 2500, 0, 0, 0), 'shard': (.2, 5000, 0, 0, 0),
    'splash': (.25, 2000, 0, 0, 0), 'hit': (0, 0, 0, 0, 0),
}
# saturation drive per sound (1 = clean)
DRIVE = {'gun': 3.0, 'snipe': 2.2, 'shell': 2.5, 'heavy': 2.5, 'mortar': 2.5, 'rocket': 2.2, 'flak': 2.6, 'flame': 2.0, 'arc': 1.8,
         'small': 2.6, 'boom': 2.4, 'bigboom': 2.0, 'hit': 2.0, 'shard': 1.6, 'geode': 1.8, 'splash': 1.8}
# peak level each sound is written at (dBFS): combat near full scale, the interface quieter so it never shouts
PEAK = {'gun': -6.0, 'snipe': -3.0, 'shell': -1.5, 'heavy': -1.0, 'mortar': -1.5, 'rocket': -4.0, 'flak': -4.0, 'flame': -9.0, 'arc': -5.0,
        'small': -5.0, 'boom': -0.5, 'bigboom': -0.3, 'hit': -7.0, 'shard': -7.0, 'geode': -3.5, 'burrow': -6.0, 'splash': -3.5,
        'whistle': -11.0, 'horn': -6.0, 'siren': -13.0, 'alert': -10.0, 'ready': -10.0, 'place': -8.0, 'click': -14.0,
        'ack': -12.0, 'ack_ashen': -12.0, 'ack_choir': -12.0}


def main():
    root = sys.argv[1]
    os.makedirs(f'{root}/sfx', exist_ok=True);
    names = ['gun', 'snipe', 'shell', 'heavy', 'mortar', 'rocket', 'flak', 'flame', 'arc', 'small', 'boom', 'bigboom', 'click', 'ack', 'ack_ashen', 'ready', 'alert', 'place', 'siren',
             'shard', 'geode', 'burrow', 'ack_choir', 'horn', 'splash', 'whistle', 'hit']
    for n in names:
        s = sfx(n)
        s = s / np.abs(s).max() * 10 ** (PEAK.get(n, -6.0) / 20)
        write_wav(f'{root}/sfx/{n}.wav', s)
        print(n, round(len(s) / SR, 2), 's')

main()
