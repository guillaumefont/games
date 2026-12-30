"""The music, all of it made here. Guillaume, 2026-12-30: "And add music", "Chill électro", "Prépare two music moods, roaming and attack
challenge". Two pieces of 32 bars on the same beat and the same roots, so that one can turn into the other at any moment.

	python3 tools/music.py          (needs numpy, scipy and an ffmpeg with vorbis; writes assets/music_0..2.bin, which are ogg files)

0 roaming, the air of it: a wide breathing pad, an electric piano, a pluck that echoes from side to side. 1 roaming, the beat: half time,
round bass, brushed hats; it joins with speed. 2 attack: four to the floor, a rolling bass, a gated chord, a lead. `scripts/music.gd` plays them."""
import os, subprocess
import numpy as np
from scipy import signal

SR = 44100
BEAT = 60.0 / 112
BARS = 32
N = int(round(BARS * 4 * BEAT * SR))
rng = np.random.default_rng(11)
hz = lambda m: 440.0 * 2 ** ((m - 69) / 12)

# two bars each: bass note, the chord for roaming, the barer one for the attack
F, G, A, E, D, C = 41, 43, 45, 40, 38, 36
CHORDS = [
	(F, [57, 60, 64, 67, 72], [57, 60, 65]), (G, [57, 59, 62, 67, 74], [55, 59, 62]), (A, [55, 60, 64, 67, 71], [57, 60, 64]), (E, [55, 59, 62, 67, 71], [55, 59, 64]),
	(F, [57, 60, 64, 67, 76], [57, 60, 65]), (G, [57, 59, 62, 66 + 1, 71], [55, 59, 62]), (A, [55, 60, 64, 67, 74], [57, 60, 64]), (A, [55, 60, 64, 69, 72], [57, 60, 64]),
	(D, [57, 60, 64, 65, 72], [57, 62, 65]), (F, [57, 60, 64, 67, 72], [57, 60, 65]), (C, [55, 59, 62, 64, 74], [55, 60, 64]), (G, [55, 59, 62, 69, 71], [55, 59, 62]),
	(D, [57, 60, 64, 65, 76], [57, 62, 65]), (F, [57, 60, 64, 67, 72], [57, 60, 65]), (A, [55, 60, 64, 67, 71], [57, 60, 64]), (E, [55, 59, 62, 67, 74], [56, 59, 64]),
]


def put(track, at, sound, gain=1.0, pan=0.0):
	"""Adds a sound at a beat; what goes on past the end comes round to the start, so that it loops without a seam."""
	i = int(round(at * BEAT * SR)) % N
	for c, g in ((0, np.cos((pan + 1) * np.pi / 4)), (1, np.sin((pan + 1) * np.pi / 4))):
		s = sound * gain * g * 1.414
		n = min(len(s), N - i)
		track[c, i:i + n] += s[:n]
		if n < len(s):
			track[c, :len(s) - n] += s[n:]


def filt(x, f, kind, order=2):
	return signal.sosfilt(signal.butter(order, f, kind, fs=SR, output="sos"), x)


def ends(x, a, b):
	"""In over a s, out over b."""
	n, m = max(int(a * SR), 1), max(int(b * SR), 1)
	x[:n] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(n) / n)
	x[-m:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(m) / m)
	return x


def saw(m, long, cut, close=0.0, floor=0.0, cents=(0,), most=40):
	"""Sawtooth voices through a low-pass that closes `close` times a second from `cut` down to `floor` Hz: overtone by overtone, so nothing folds back."""
	t = np.arange(int(long * SR)) / SR
	x = np.zeros(len(t))
	at = floor + (cut - floor) * np.exp(-t * close)
	for c in cents:
		f = hz(m) * 2 ** (c / 1200)
		ph = rng.uniform(0, 1)
		for k in range(1, most):
			if f * k > min(cut * 3.0, 16000):
				break
			x += np.sin(2 * np.pi * k * (f * t + ph)) / k / (1 + (f * k / at) ** 4)
	return x / len(cents)


def piano(m, long, hard=1.0):
	"""An electric piano: a sine struck by another, with a slow tremble."""
	t = np.arange(int(long * SR)) / SR
	f = hz(m)
	x = np.sin(2 * np.pi * f * t + 1.3 * hard * np.exp(-t * 5) * np.sin(2 * np.pi * f * t)) * np.exp(-t * 1.5)
	x += 0.10 * hard * np.sin(2 * np.pi * f * 14 * t) * np.exp(-t * 24) * (f * 14 < 15000)
	return ends(x * (1 + 0.14 * np.sin(2 * np.pi * 4.2 * t)), 0.004, 0.25)


def kick(hard):
	t = np.arange(int(0.36 * SR)) / SR
	x = np.sin(2 * np.pi * (48 * t + (75 + 60 * hard) * (1 - np.exp(-t * 36)) / 36)) * np.exp(-t * (9 - 1.5 * hard))
	x = np.tanh(x * (1.2 + hard))
	x += 0.25 * hard * filt(rng.normal(0, 1, len(t)), 3000, "high") * np.exp(-t * 300)
	return ends(x, 0.0008, 0.06)


def hat(long, f=7500, soft=0.0015):
	t = np.arange(int(max(long * 2.5, 0.05) * SR)) / SR
	return ends(filt(rng.normal(0, 1, len(t)), f, "high", 4) * np.exp(-t * 2.5 / long) * np.minimum(t / soft, 1), 0.001, 0.015) * 0.45


def clap(tone=0.3):
	t = np.arange(int(0.3 * SR)) / SR
	x = filt(rng.normal(0, 1, len(t)), [1000, 7000], "band")
	env = sum(np.where(t >= d, np.exp(-(t - d) * (95 if d < 0.02 else 17)), 0) for d in (0, 0.010, 0.021))
	return ends(x * env, 0.001, 0.06) * 0.6 + tone * ends(np.sin(2 * np.pi * 180 * t) * np.exp(-t * 28), 0.001, 0.05)


def room(track, wet, long=2.4, dark=4500):
	"""A wide, dark hall, once round the loop as well."""
	t = np.arange(int(long * SR)) / SR
	out = np.zeros_like(track)
	for c in range(2):
		ir = filt(filt(rng.normal(0, 1, len(t)), dark, "low", 1) * np.exp(-t * 6.9 / long), 220, "high")
		ir[: int(0.015 * SR)] = 0
		ir /= np.sqrt((ir ** 2).sum())
		out[c] = np.fft.irfft(np.fft.rfft(track[c]) * np.fft.rfft(ir, N), N)
	return track + wet * out


def echo(track, beats, back, times=5):
	"""Repeats that change sides and get darker."""
	out, last = track.copy(), track
	for k in range(times):
		last = np.roll(last[::-1], int(round(beats * BEAT * SR)), axis=1) * back
		last = np.stack([filt(np.tile(c, 2), 3800, "low", 1)[N:] for c in last])
		out += last
	return out


def duck(track, hits, deep, back=0.30):
	"""What makes room for the kick, and swells back: the breathing."""
	g = np.ones(N)
	n = int(back * 2.2 * SR)
	dip = 1 - deep * np.exp(-((np.arange(n) / SR) / back) ** 2 * 2.5)
	for at in hits:
		i = int(round(at * BEAT * SR)) % N
		k = (i + np.arange(n)) % N
		g[k] = np.minimum(g[k], dip)
	g = np.convolve(np.concatenate([g[-200:], g, g[:200]]), np.ones(201) / 201, "same")[200:-200]
	return track * g


HALF_TIME = [b * 4 + q for b in range(BARS) for q in ((0, 2.75) if b % 2 == 0 else (0, 1.5, 2.75))]
FOUR = [b * 4 + q for b in range(BARS) for q in range(4) if not (b % 16 == 15 and q >= 2)]


def air():
	soft, keys, pluck = np.zeros((2, N)), np.zeros((2, N)), np.zeros((2, N))
	for c, (root, notes, _) in enumerate(CHORDS):
		for k, m in enumerate([root + 12] + notes[:4]):
			for side in (-1, 1):
				x = ends(saw(m, 8 * BEAT + 1.6, 950 + 350 * np.sin(c * 0.8), cents=(-9 + side * 2, 1, 8 + side * 2)), 1.1, 1.6)
				put(soft, c * 8 - 0.4, x, 0.085 if k else 0.10, side * 0.85)
		for at, some in ((0, notes[:4]), (2.5, notes[1:4]), (5.5, notes[2:5])) if c % 2 == 0 else ((0, notes[:4]), (3.5, notes[1:5])):
			for j, m in enumerate(some):
				put(keys, c * 8 + at + j * 0.025 + rng.normal(0, 0.006), piano(m, 2.8, 0.8 if at else 1.0), 0.105 * rng.uniform(0.85, 1.05), (j - 1.5) * 0.3)
		if c % 8 >= 2:                               # the pluck rests, then comes with a line of its own
			for at, k in (((0.5, 4), (1.25, 3), (2.0, 2), (4.5, 4), (5.25, 3), (6.5, 1)), ((0.5, 3), (1.25, 4), (2.75, 2), (4.0, 3), (6.75, 4)))[c % 2]:
				put(pluck, c * 8 + at, ends(saw(notes[k] + 12, 0.7, 3600, 9, 300, (-4, 4)), 0.002, 0.2), 0.12, 0.35 * (-1) ** k)
	soft = duck(np.stack([filt(np.tile(s, 2), 120, "high")[N:] for s in soft]), HALF_TIME, 0.35, 0.34)
	return room(soft, 0.45) + room(keys, 0.4) + room(echo(pluck, 0.75, 0.5), 0.3)


def cruise():
	low_, beat = np.zeros((2, N)), np.zeros((2, N))
	for c, (root, notes, _) in enumerate(CHORDS):
		for at, up, long in ((0, 0, 1.3), (2.75, 0, 0.6), (3.5, 12, 0.4), (4, 0, 1.2), (5.5, 7, 0.45), (6.75, 0, 0.9)):
			put(low_, c * 8 + at, ends(saw(root + up, long * BEAT + 0.06, 620, 5, 170) + 0.5 * np.sin(2 * np.pi * hz(root + up) * np.arange(int((long * BEAT + 0.06) * SR)) / SR), 0.006, 0.05), 0.30)
	for at in HALF_TIME:
		put(beat, at, kick(0.25), 0.55)
	for bar in range(BARS):
		put(beat, bar * 4 + 2, clap(), 0.36)
		for q in range(16):
			swing = 0.045 if q % 2 else 0.0
			put(beat, bar * 4 + q / 4 + swing, hat(0.03 if q % 8 != 6 else 0.13), 0.20 * (0.9, 0.35, 0.75, 0.45)[q % 4] * rng.uniform(0.8, 1.1), 0.25)
		if bar % 4 == 3:
			for q in (3.25, 3.5):
				put(beat, bar * 4 + q, clap(0.1), 0.13, -0.3)
	return duck(low_, HALF_TIME, 0.5, 0.2) + room(beat, 0.10, 1.1)


# bar, beat, note, how long
LEAD = [(0, 0, 76, 1.5), (0, 1.5, 72, 0.5), (0, 2, 74, 1), (0, 3, 76, 1), (1, 0.5, 79, 1.5), (1, 2, 76, 2), (2, 0, 74, 1.5), (2, 1.5, 71, 0.5), (2, 2, 74, 2), (3, 0.5, 76, 1), (3, 1.5, 74, 1), (3, 2.5, 71, 1.5),
	(4, 0, 72, 1.5), (4, 1.5, 76, 0.5), (4, 2, 79, 1), (4, 3, 81, 1), (5, 0.5, 79, 1.5), (5, 2, 76, 2), (6, 0, 79, 1.5), (6, 1.5, 76, 0.5), (6, 2, 74, 2), (7, 0.5, 71, 1), (7, 1.5, 74, 1), (7, 2.5, 76, 1.5)]


def attack():
	roll, stab, arp, lead, beat = (np.zeros((2, N)) for _ in range(5))
	for c, (root, _, notes) in enumerate(CHORDS):
		wide = 1500 + 1500 * (c % 8) / 7                # it opens over sixteen bars
		for q in range(32):                            # sixteenths, off the kick
			if q % 4 == 0:
				continue
			up = 12 if q % 8 == 7 or q % 16 == 14 else 0
			put(roll, c * 8 + q / 4, ends(saw(root + up, 0.16, 500 + wide * 0.45, 13, 160, (-3, 3)), 0.003, 0.03), 0.42 * (1.0 if q % 4 == 2 else 0.8))
		gate = (0, 0.75, 1.5, 2.5, 3.25) if c % 2 == 0 else (0, 0.75, 1.5, 2.25, 3.0, 3.5)
		for bar in (0, 4):
			for at in gate:
				for j, m in enumerate(notes):
					for side in (-1, 1):
						put(stab, c * 8 + bar + at, ends(saw(m, 0.26, wide * 1.3, 7, 350, (-11 * side, 3, 9 * side), 30), 0.003, 0.06), 0.085, side * 0.8)
		if c % 8 >= 2:
			for q in range(32):
				m = (notes + [notes[0] + 12])[(0, 2, 3, 1, 2, 3, 0, 3)[q % 8]] + 12
				put(arp, c * 8 + q / 4, ends(saw(m, 0.2, 2600 + wide * 0.6, 16, 300, most=20), 0.002, 0.05), 0.075 * (1.0 if q % 4 == 0 else 0.7), 0.6 * np.sin(q * 0.79))
	for start in (8, 24):                              # the lead has every other eight bars
		for bar, at, m, long in LEAD:
			root, _, notes = CHORDS[(start + bar) // 2]
			near = min((n + o for n in notes for o in (12, 24)), key=lambda n: abs(n - m)) if long >= 1.5 else m      # long notes belong to the chord
			for side in (-1, 1):
				put(lead, (start + bar) * 4 + at, ends(saw(near, long * BEAT + 0.10, 3000, 1.6, 1100, (-6 * side, 5 * side)), 0.008, 0.09), 0.11, side * 0.5)
	for at in FOUR:
		put(beat, at, kick(1.0), 0.56)
	for bar in range(BARS):
		for at in (1, 3):
			put(beat, bar * 4 + at, clap(), 0.36)
		for q in range(16):
			put(beat, bar * 4 + q / 4, hat(0.11 if q % 4 == 2 else 0.022), 0.26 * (0.45, 0.35, 1.0, 0.4)[q % 4], 0.2)
		if bar % 8 == 7:                               # a roll into the next eight
			for q in range(8):
				put(beat, bar * 4 + 2 + q / 4, clap(0.5), 0.07 + 0.026 * q, 0.25 * (-1) ** q)
	for bar in (15, 31):                               # and the wind before each half
		n = int(4 * BEAT * SR)
		x = rng.normal(0, 1, n)
		up = np.linspace(0, 1, n)
		x = filt(x, [700, 9000], "band") * up ** 2.2
		put(beat, bar * 4, ends(x, 0.05, 0.02), 0.13)
	for bar in (0, 16):
		put(beat, bar * 4, hat(1.1, 4500), 0.30, -0.2)
	music = duck(roll, FOUR, 0.75, 0.16) + duck(room(stab, 0.22, 1.5), FOUR, 0.65, 0.22) + duck(room(echo(arp, 0.75, 0.38, 3), 0.15, 1.5), FOUR, 0.4, 0.2)
	return music + room(echo(lead, 0.75, 0.34, 3), 0.25, 1.8) + room(beat, 0.07, 0.9)


def bright(x, much):
	"""For a phone's little speaker: `much` dB more from 1 kHz up, a third of it less at the bottom."""
	f = np.fft.rfftfreq(N, 1 / SR)
	g = much / (1 + (900 / np.maximum(f, 1)) ** 2) - much / 3 / (1 + (f / 130) ** 2)
	return np.fft.irfft(np.fft.rfft(x) * 10 ** (g / 20), N)


def loud(x):
	"""As the ear weighs it, roughly: little of the lowest."""
	y = np.stack([filt(c, 150, "high") for c in x])
	return np.sqrt((y ** 2).mean())


def write(x, path, *how):
	subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", *how, path], input=x.T.astype("<f4").tobytes(), check=True)


if __name__ == "__main__":
	parts = [bright(air(), 4.5), bright(cruise(), 6.0), bright(attack(), 7.5)]
	parts[0] *= 0.085 / loud(parts[0])
	parts[1] *= 0.060 / loud(parts[1])
	parts[2] *= 0.125 / loud(parts[2])
	parts[2] = np.tanh(parts[2] * 1.1) / 1.1            # the peaks a little rounder
	most = max(np.abs(parts[0] + parts[1]).max(), np.abs(parts[2]).max())
	parts = [p * 0.84 / most for p in parts]
	out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../assets")
	for i, p in enumerate(parts):
		print(i, "peak %.2f" % np.abs(p).max(), "loud %.1f dB" % (20 * np.log10(loud(p))))
		write(p, os.path.join(out, "music_%d.bin" % i), "-c:a", "libvorbis", "-q:a", "3", "-f", "ogg")
	if os.environ.get("HEAR"):                         # to listen to: HEAR=<folder>
		os.makedirs(os.environ["HEAR"], exist_ok=True)
		come = np.clip(np.arange(N) / (8 * BEAT * SR) - 1, 0, 1) ** 0.5      # the beat joins after two bars, as it does with speed
		write(parts[0] + parts[1] * come, os.environ["HEAR"] + "/roaming.mp3", "-b:a", "192k")
		write(parts[2], os.environ["HEAR"] + "/attack.mp3", "-b:a", "192k")
