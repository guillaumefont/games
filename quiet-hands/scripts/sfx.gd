class_name Sfx
extends Node
## Placeholder sounds, synthesised once at start (no audio files): short blips, noise bursts
## and a siren wail, played from a small pool of players.

const RATE := 22050

var sounds := {}
var players: Array[AudioStreamPlayer] = []
var _next := 0
var _seed := 12345


func _ready() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	sounds = {
		"switch": _tone(880.0, 0.05, 0.25, 0.0),
		"whistle": _sweep(1400.0, 2100.0, 0.25, 0.3),
		"throw": _sweep(500.0, 900.0, 0.12, 0.15),
		"bang": _noise(0.35, 0.6, 8.0),
		"shot": _noise(0.12, 0.5, 30.0),
		"hit": _tone(140.0, 0.12, 0.4, 20.0),
		"miss": _noise(0.08, 0.2, 40.0),
		"startle": _sweep(500.0, 760.0, 0.15, 0.25),
		"shout": _sweep(380.0, 210.0, 0.4, 0.45),
		"takedown": _tone(90.0, 0.15, 0.6, 15.0),
		"save": _sweep(700.0, 1200.0, 0.18, 0.3),
		"siren": _siren(2.6),
		"boom": _noise(0.8, 0.8, 4.0),
		"blast": _noise(1.8, 1.0, 1.6),
		"plant": _tone(1200.0, 0.06, 0.2, 0.0),
		"cut": _noise(0.1, 0.25, 30.0),
		"aboard": _sweep(520.0, 780.0, 0.3, 0.3),
		"won": _sweep(440.0, 880.0, 0.7, 0.35),
		"failed": _sweep(330.0, 110.0, 0.8, 0.4),
		"wound": _tone(200.0, 0.2, 0.5, 10.0),
		"lights_out": _sweep(300.0, 60.0, 0.5, 0.35),
		"truck": _tone(70.0, 1.2, 0.4, 1.0),
	}


func play(kind: String) -> void:
	if not sounds.has(kind):
		return
	var p := players[_next]
	_next = (_next + 1) % players.size()
	p.stream = sounds[kind]
	p.play()


func _rand() -> float:
	_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
	return float(_seed) / 0x7fffffff * 2.0 - 1.0


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w


func _tone(f: float, dur: float, vol: float, decay: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var x := float(i) / RATE
		s[i] = sin(TAU * f * x) * vol * exp(-decay * x) * minf(1.0, (n - i) / 200.0)
	return _wav(s)


func _sweep(f0: float, f1: float, dur: float, vol: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var u := float(i) / n
		ph += TAU * lerpf(f0, f1, u) / RATE
		s[i] = (1.0 if sin(ph) > 0.0 else -1.0) * vol * 0.4 * minf(1.0, (n - i) / 300.0) * minf(1.0, i / 100.0)
	return _wav(s)


func _noise(dur: float, vol: float, decay: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var x := float(i) / RATE
		lp = lerpf(lp, _rand(), 0.35)
		s[i] = lp * vol * exp(-decay * x)
	return _wav(s)


func _siren(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var x := float(i) / RATE
		ph += TAU * (520.0 + 260.0 * sin(TAU * 0.8 * x)) / RATE
		s[i] = sin(ph) * 0.35 * minf(1.0, (n - i) / 2000.0)
	return _wav(s)
