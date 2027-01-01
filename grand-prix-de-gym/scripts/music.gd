class_name Music
extends Node
## Music and sound effects, all synthesised (no audio files).
## A small cheerful loop per apparatus (chords C-G-Am-F, bass on the beats, chord stabs, a
## pentatonic tune, light drums), mixed sample-accurately into one AudioStreamGenerator.
## Notes are rendered once and cached; the floor routine reads song_time() so its cards stay on the beat.

const RATE := 22050.0
const BUFFER := 0.1
const MOODS := {
	"floor": {"spb": 0.6, "lead": "square", "drums": true, "vol": 0.9},
	"beam": {"spb": 0.62, "lead": "triangle", "drums": false, "vol": 1.0},
	"bars": {"spb": 0.44, "lead": "square", "drums": true, "vol": 0.85},
	"vault": {"spb": 0.42, "lead": "saw", "drums": true, "vol": 0.8},
	# the vault's run-up: a drum roll on the dominant, which the take-off resolves (start_song("vault"))
	"run": {"spb": 0.44, "lead": "saw", "drums": true, "vol": 0.8, "roll": true},
}
const CHORDS := [[48, false], [43, false], [45, true], [41, false]]
const TUNE := [[72, -1, 76, 79, 76, -1, 74, 72], [74, -1, 71, 74, 79, -1, 76, 74],
	[72, -1, 76, 81, 79, 76, -1, 74], [72, 74, 77, -1, 76, 74, 72, -1]]

var enabled := true
var player := AudioStreamPlayer.new()
var gen := AudioStreamGenerator.new()
var pb: AudioStreamGeneratorPlayback
var written := 0                    ## frames pushed so far
var voices: Array = []              ## [samples: PackedFloat32Array, start frame: int, gain]
var cache := {}
var song := false
var mood: Dictionary = {}
var spb := 0.5
var step := 0
## 0 to 2: more instruments while the moves are perfectly on the beat (GymEvent.streak).
var layer := 0
var t0 := 0                         ## frame of the song's first beat


func _ready() -> void:
	gen.mix_rate = RATE
	gen.buffer_length = BUFFER
	player.stream = gen
	add_child(player)
	player.play()
	pb = player.get_stream_playback() as AudioStreamGeneratorPlayback


static func mf(m: float) -> float:
	return 440.0 * pow(2.0, (m - 69.0) / 12.0)


static func osc(kind: String, ph: float) -> float:
	var f := ph - floorf(ph)
	match kind:
		"square":
			return 1.0 if f < 0.5 else -1.0
		"saw":
			return 2.0 * f - 1.0
		"triangle":
			return 4.0 * absf(f - 0.5) - 1.0
	return sin(TAU * f)


## One note: quick attack, exponential fade over dur.
static func render(kind: String, freq: float, dur: float, vol: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var step_ph := freq / RATE
	for i in n:
		var tt := i / RATE
		out[i] = osc(kind, ph) * vol * minf(1.0, tt / 0.012) * exp(-6.0 * tt / dur)
		ph += step_ph
	return out


static func render_drum(kind: String) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var out := PackedFloat32Array()
	match kind:
		"kick":
			out.resize(int(0.18 * RATE))
			var ph := 0.0
			for i in out.size():
				var tt := i / RATE
				ph += 140.0 * pow(45.0 / 140.0, minf(1.0, tt / 0.12)) / RATE
				out[i] = sin(TAU * ph) * 0.5 * exp(-7.0 * tt / 0.18)
		_:
			var snare := kind == "snare"
			var dur := 0.12 if snare else 0.04
			var vol := 0.18 if snare else 0.05
			out.resize(int(dur * RATE))
			var prev := 0.0
			for i in out.size():
				var x := rng.randf_range(-1.0, 1.0)
				var hp := x - prev * (0.6 if snare else 0.95)    # crude high-pass: brighter for the hat
				prev = x
				out[i] = hp * vol * exp(-6.0 * (i / RATE) / dur)
	return out


func note(kind: String, freq: float, dur: float, vol: float) -> PackedFloat32Array:
	var key := "%s:%d:%d:%d" % [kind, int(freq * 10.0), int(dur * 1000.0), int(vol * 1000.0)]
	if not cache.has(key):
		cache[key] = render_drum(kind) if kind in ["kick", "snare", "hat"] else render(kind, freq, dur, vol)
	return cache[key]


## The notes of one eighth-note step of the loop: [[kind, freq, dur, vol], ...]
static func step_notes(m: Dictionary, st: int, lay := 0) -> Array:
	var notes := []
	if m.get("roll", false):
		notes.append(["snare", 0.0, 0.0, 0.0])
		notes.append(["triangle", mf(43 + (12 if st % 2 == 1 else 0)), 0.22, 0.2])
		if st % 2 == 0:
			notes.append(["kick", 0.0, 0.0, 0.0])
		return notes
	var bar := (st / 8) % 4
	var e := st % 8
	var root: int = CHORDS[bar][0]
	var minor: bool = CHORDS[bar][1]
	if e % 2 == 0:
		notes.append(["triangle", mf(root - 12 + (7 if e == 4 else 0)), 0.5, 0.22])
	else:
		for iv: int in [0, 3 if minor else 4, 7]:
			notes.append(["triangle", mf(root + 12 + iv), 0.22, 0.035])
	var n: int = TUNE[bar][e]
	if n > 0 and (st / 32) % 2 == 0:
		notes.append([m.lead, mf(n), 0.4, 0.12 if m.lead == "triangle" else 0.045])
	if n > 0 and (st / 32) % 2 == 1 and e % 2 == 0:
		notes.append(["sine", mf(n + 12), 0.3, 0.06])
	if m.drums:
		if e == 0 or e == 4:
			notes.append(["kick", 0.0, 0.0, 0.0])
		if e == 2 or e == 6:
			notes.append(["snare", 0.0, 0.0, 0.0])
		notes.append(["hat", 0.0, 0.0, 0.0])
	if lay >= 1:
		# playing in rhythm: a sparkling arpeggio, and a clap on beats 2 and 4
		notes.append(["sine", mf(root + 24 + [0, 7, 12, 7][e % 4] + (12 if e >= 4 else 0)), 0.2, 0.07])
		if e == 2 or e == 6:
			notes.append(["snare", 0.0, 0.0, 0.0])
	if lay >= 2:
		# and then the whole band: the chord held high, and the tune an octave up
		if e == 0:
			for iv: int in [0, 3 if minor else 4, 7]:
				notes.append(["triangle", mf(root + 24 + iv), 1.2, 0.05])
		if n > 0:
			notes.append(["triangle", mf(n + 12), 0.3, 0.07])
	return notes


## The chord being heard now, for effects in tune with the music: [root, third, fifth] (MIDI).
func chord_now() -> Array:
	var c: Array = CHORDS[0]
	if song and not mood.get("roll", false):
		var st := maxi(0, floori(float(written - t0) / RATE / (spb * 0.5)))
		c = CHORDS[(st / 8) % 4]
	return [c[0], c[0] + (3 if c[1] else 4), c[0] + 7]


## Starts the loop for an apparatus. beat (s) overrides the tempo (the floor's routine).
func start_song(kind: String, beat := 0.0) -> void:
	mood = MOODS.get(kind, MOODS.floor)
	spb = beat if beat > 0.0 else float(mood.spb)
	step = 0
	layer = 0
	t0 = written + int(0.03 * RATE)
	song = enabled


func stop_song() -> void:
	song = false
	voices.clear()


func step_frame(st: int) -> int:
	return t0 + int(round(st * spb * 0.5 * RATE))


## Seconds since the song's first beat, as heard (what is already out of the speakers).
func song_time() -> float:
	if not song or pb == null:
		return -1.0
	var buffered := int(BUFFER * RATE) - pb.get_frames_available()
	return float(written - buffered - t0) / RATE - AudioServer.get_output_latency()


func sfx(name: String) -> void:
	if not enabled:
		return
	match name:
		"good":
			voices.append([note("sine", 880.0, 0.07, 0.3), written])
			voices.append([note("sine", 1320.0, 0.09, 0.25), written + int(0.07 * RATE)])
		"perfect":
			# three quick notes of the chord being played
			var ch := chord_now()
			for i in 3:
				voices.append([note("sine", mf(ch[i] + 36), 0.16, 0.22), written + int(i * 0.045 * RATE)])
		"bad":
			voices.append([note("saw", 170.0, 0.18, 0.2), written])
		"tap":
			voices.append([note("triangle", 640.0, 0.04, 0.15), written])
		"tick":
			voices.append([note("sine", 523.0, 0.06, 0.12), written])
		"tock":
			voices.append([note("sine", 392.0, 0.06, 0.12), written])
		"fanfare":
			for i in 3:
				voices.append([note("square", [523.0, 659.0, 784.0][i], 0.2, 0.08), written + int(i * 0.13 * RATE)])


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		song = false
		voices.clear()


func _process(_dt: float) -> void:
	if pb == null:
		return
	var n := pb.get_frames_available()
	if n <= 0:
		return
	if song:
		var vol: float = mood.vol
		while step_frame(step) < written + n:
			for nt: Array in step_notes(mood, step, layer):
				voices.append([note(nt[0], nt[1], nt[2], nt[3]), step_frame(step), vol])
			step += 1
	var mix := PackedFloat32Array()
	mix.resize(n)
	var keep := []
	for v: Array in voices:
		var buf: PackedFloat32Array = v[0]
		var start: int = v[1]
		var g: float = v[2] if v.size() > 2 else 1.0
		var from := maxi(0, start - written)
		var j := written + from - start
		var size := buf.size()
		for i in range(from, n):
			if j >= size:
				break
			mix[i] += buf[j] * g
			j += 1
		if start + size > written + n:
			keep.append(v)
	voices = keep
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var s := clampf(mix[i], -1.0, 1.0)
		out[i] = Vector2(s, s)
	pb.push_buffer(out)
	written += n
