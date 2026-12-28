class_name Sfx
extends Node
## All sounds are made here at the start, nothing is loaded. A small music box plays during rushes.

const RATE := 22050
var muted := false
var _wav := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _music := false
var _fast := false
var _beat := 0.0
var _step := 0


func _ready() -> void:
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_make()


func _tone(b: PackedFloat32Array, f0: float, f1: float, dur: float, vol := .2, soft := false, at := 0.0) -> void:
	var n := int(dur * RATE)
	var o := int(at * RATE)
	if b.size() < o + n:
		b.resize(o + n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += f0 * pow(f1 / f0, t / dur) / RATE
		var e := t / .006 if t < .006 else pow(.001, (t - .006) / dur)
		b[o + i] += (absf(fmod(ph, 1.0) * 4 - 2) - 1 if soft else sin(ph * TAU)) * e * vol


func _hiss(b: PackedFloat32Array, f0: float, q: float, dur: float, vol: float, at := 0.0, f1 := 0.0) -> void:
	var n := int(dur * RATE)
	var o := int(at * RATE)
	if b.size() < o + n:
		b.resize(o + n)
	var lo := 0.0
	var band := 0.0
	for i in n:   # noise through a band-pass filter whose pitch slides
		var k := float(i) / n
		var f := 2 * sin(PI * minf(f0 if f1 == 0 else f0 * pow(f1 / f0, k), 3500) / RATE)
		lo += f * band
		band += f * (randf_range(-1, 1) - lo - band / q)
		b[o + i] += band / sqrt(q) * pow(.001, k) * vol


func _add(id: String, b: PackedFloat32Array) -> void:
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size():
		data.encode_s16(i * 2, int(clampf(b[i], -1, 1) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	if not _wav.has(id):
		_wav[id] = []
	_wav[id].append(w)


func _make() -> void:
	var b := PackedFloat32Array()
	_tone(b, 520, 760, .07, .15); _add("tap", b)
	b = PackedFloat32Array(); _tone(b, 300, 90, .16, .4); _hiss(b, 700, 2, .1, .3, 0, 300); _add("plop", b)
	for v in 3:
		b = PackedFloat32Array(); _hiss(b, 420 + v * 90, 3, .2, .7, 0, 900); _tone(b, 150, 85, .15, .25); _add("squish", b)
		b = PackedFloat32Array(); _hiss(b, 260 + v * 100, 4, .12, .55, 0, 520); _add("knead", b)
		b = PackedFloat32Array()
		for i in 3: _hiss(b, randf_range(2500, 3500), 5, .025, .8, randf() * .06)
		_add("crunch", b)
		b = PackedFloat32Array()
		for i in 4: _hiss(b, randf_range(1800, 3500), 2, .05, 1.0, randf() * .07)
		_tone(b, 220, 120, .05, .2); _add("crack", b)
	b = PackedFloat32Array(); _hiss(b, 380, 4, 1.1, .5, 0, 760); _tone(b, 120, 210, .9, .12); _add("pour", b)
	b = PackedFloat32Array(); _tone(b, 90, 150, .7, .16); _hiss(b, 240, 3, .8, .3, 0, 420); _tone(b, 640, 660, .05, .1, true, .74); _add("belt", b)
	for v in 3:
		b = PackedFloat32Array(); _tone(b, 420 + v * 90, 1100 + v * 120, .06, .16); _add("bubble", b)
	b = PackedFloat32Array(); _tone(b, 210, 150, .05, .14, true); _add("step", b)
	b = PackedFloat32Array(); _tone(b, 1318, 1318, .5, .12); _tone(b, 1046, 1046, .7, .12, false, .16); _add("bell", b)
	b = PackedFloat32Array(); _hiss(b, 2400, 2, .12, .3, 0, 1200); _add("page", b)
	b = PackedFloat32Array(); _tone(b, 180, 620, .13, .4); _hiss(b, 900, 2, .1, .4, .04, 2000); _add("pop", b)
	b = PackedFloat32Array(); _hiss(b, 800, 3, .3, .3, 0, 350); _add("unsquish", b)
	b = PackedFloat32Array()
	for i in 9: _tone(b, randf_range(2200, 4400), 2000, .04, .07, true, i * .03)
	_add("sprinkle", b)
	b = PackedFloat32Array(); _tone(b, 420, 520, .12, .25, true); _add("pleat", b)
	b = PackedFloat32Array(); _tone(b, 1500, 2100, .12, .15, true); _add("gem", b)
	b = PackedFloat32Array(); _tone(b, 1100, 1000, .04, .12, true); _add("tick", b)
	b = PackedFloat32Array(); _tone(b, 240, 170, .18, .25, true); _tone(b, 180, 130, .22, .25, true, .13); _add("no", b)
	b = PackedFloat32Array()
	for i in 4: _tone(b, [523, 659, 784, 1047][i], [523, 659, 784, 1047][i], .22, .18, true, i * .07)
	_add("good", b)
	b = PackedFloat32Array()
	for i in 7: _tone(b, [523, 659, 784, 1047, 784, 1047, 1319][i], [523, 659, 784, 1047, 784, 1047, 1319][i], .3, .2, true, i * .11)
	_add("win", b)
	b = PackedFloat32Array()
	for i in 3: _tone(b, [440, 392, 330][i], [431, 384, 323][i], .35, .2, true, i * .2)
	_add("lose", b)
	b = PackedFloat32Array()
	for i in 14: _tone(b, 500 * pow(1.09, i), 520 * pow(1.09, i), .16, .12, false, i * .045)
	for i in 4: _tone(b, [784, 988, 1175, 1568][i], [784, 988, 1175, 1568][i], .7, .13, true, .7 + i * .03)
	_add("reveal", b)
	b = PackedFloat32Array(); _tone(b, 1046, 1046, .5, .1); _tone(b, 2092, 2092, .25, .03); _add("note", b)


func play(id: String, pitch := 1.0) -> void:
	if muted:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _wav[id].pick_random()
	p.pitch_scale = pitch
	p.play()


func music(on: bool, fast := false) -> void:
	_music = on
	_fast = fast


const TUNE := [0, 4, 7, 4, 9, 7, 4, 2, 0, 4, 7, 11, 9, 7, 4, 7]
const BASS := [0, 0, -3, -3, -7, -7, -5, -5]


func _process(dt: float) -> void:
	if not _music or muted:
		return
	_beat -= dt
	if _beat > 0:
		return
	_beat = .15 if _fast else .215
	var n := _step % 16
	var up := 2 if (_step >> 4) % 4 == 3 else 0
	if n % 2 == 0 or randf() < .35:
		play("note", pow(2, (TUNE[n] + up) / 12.0))
	if n % 4 == 0:
		play("note", pow(2, (BASS[(_step >> 2) % 8] + up - 24) / 12.0))
	_step += 1
