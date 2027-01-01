class_name CrowdSounds
extends Node
## The sounds of the hall: applause, cheers, a disappointed "oh", a whoosh, landings, a sparkle.
## Synthesised like the music (no audio files), but each into its own small sample with its own
## player, so they never touch the music's stream or its clock. They are made a little at a time
## after the start (`_bake`) so a phone does not freeze; a sound asked for before it is ready is skipped.

const RATE := 16000
const SLICE := 1500                 ## samples made per frame

var enabled := true
var players := {}                   ## name -> AudioStreamPlayer
var ready_all := false


func _ready() -> void:
	_bake()


func _bake() -> void:
	for name_: String in ["land", "whoosh", "sparkle", "clap", "applause", "cheer", "oh"]:
		var s := Synth.new(name_)
		while not s.step(SLICE):
			await get_tree().process_frame
		var p := AudioStreamPlayer.new()
		p.stream = s.wav()
		p.max_polyphony = 3
		add_child(p)
		players[name_] = p
	ready_all = true


## vol: 0..1.
func play(name_: String, vol := 1.0, pitch := 1.0) -> void:
	if not enabled or not players.has(name_) or vol <= 0.0:
		return
	var p: AudioStreamPlayer = players[name_]
	p.volume_db = linear_to_db(vol)
	p.pitch_scale = pitch
	p.play()


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		hush()


func hush() -> void:
	for p: AudioStreamPlayer in players.values():
		p.stop()


## Makes one sound, a slice at a time.
class Synth:
	const DUR := {"land": 0.28, "whoosh": 0.5, "sparkle": 0.7, "clap": 0.9, "applause": 2.6, "cheer": 1.8, "oh": 1.1}
	const PEAK := {"land": 0.6, "whoosh": 0.22, "sparkle": 0.2, "clap": 0.25, "applause": 0.3, "cheer": 0.38, "oh": 0.3}
	const VOICES := 7
	var kind := ""
	var out := PackedFloat32Array()
	var i := 0
	var rng := RandomNumberGenerator.new()
	var ph := PackedFloat32Array()
	var detune := PackedFloat32Array()
	var f1 := [0.0, 0.0]            ## two resonant band-pass filters: [low, band]
	var f2 := [0.0, 0.0]
	var claps := 0.0                ## loudness of the claps still ringing

	func _init(k: String) -> void:
		kind = k
		out.resize(int(DUR[k] * RATE))
		rng.seed = 11
		for v in VOICES:
			ph.append(rng.randf())
			detune.append(rng.randf_range(0.8, 1.5))

	static func band(st: Array, x: float, freq: float, q: float) -> float:
		var f := 2.0 * sin(PI * freq / RATE)
		st[0] += f * st[1]
		st[1] += f * (x - st[0] - q * st[1])
		return st[1]

	## True when the sound is finished.
	func step(n: int) -> bool:
		var end := mini(out.size(), i + n)
		while i < end:
			out[i] = _sample(float(i) / RATE, float(i) / out.size())
			i += 1
		return i >= out.size()

	func _sample(t: float, k: float) -> float:
		var noise := rng.randf_range(-1.0, 1.0)
		match kind:
			"land":
				ph[0] += lerpf(120.0, 48.0, minf(1.0, t / 0.1)) / RATE
				return sin(TAU * ph[0]) * exp(-14.0 * t) + band(f1, noise, 500.0, 0.9) * 0.5 * exp(-30.0 * t)
			"whoosh":
				return band(f1, noise, lerpf(500.0, 1900.0, sin(k * PI)), 0.35) * pow(sin(k * PI), 2.0)
			"sparkle":
				var s := 0.0
				for j in 4:
					var tj := t - j * 0.07
					if tj > 0.0:
						s += sin(TAU * [1047.0, 1319.0, 1568.0, 2093.0][j] * tj) * exp(-9.0 * tj) * minf(1.0, tj / 0.004)
				return s
			"clap", "applause":
				# many hands, each clap a very short burst of noise
				var dens := (260.0 if kind == "applause" else 90.0) * minf(1.0, t / 0.15) * pow(1.0 - k, 1.3)
				if rng.randf() < dens / RATE:
					claps += rng.randf_range(0.35, 1.0)
				claps *= 1.0 - 190.0 / RATE
				return tanh(2.5 * (band(f1, noise * claps, 1250.0, 0.6) + band(f2, noise * claps, 2300.0, 0.8) * 0.5))
		# voices: "ouaaais" goes up and opens, "oooh" goes down and closes
		var up := kind == "cheer"
		var bend := lerpf(0.85, 1.15, minf(1.0, k * 2.5)) if up else lerpf(1.1, 0.75, k)
		var x := noise * 0.7
		for v in VOICES:
			ph[v] = fposmod(ph[v] + 260.0 * detune[v] * bend * (1.0 + 0.015 * sin(TAU * (5.0 + v * 0.3) * t)) / RATE, 1.0)
			x += (2.0 * ph[v] - 1.0) * 0.4
		var env := minf(1.0, t / 0.12) * pow(1.0 - k, 1.2)
		var open := minf(1.0, k * 4.0) if up else 0.0
		return (band(f1, x, lerpf(430.0, 780.0, open), 0.25) + band(f2, x, lerpf(820.0, 1300.0, open), 0.25) * 0.6) * env

	func wav() -> AudioStreamWAV:
		var top := 0.0001
		for s in out:
			top = maxf(top, absf(s))
		var g: float = PEAK[kind] / top
		var data := PackedByteArray()
		data.resize(out.size() * 2)
		for j in out.size():
			data.encode_s16(j * 2, int(clampf(out[j] * g, -1.0, 1.0) * 32767.0))
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = RATE
		w.data = data
		return w
