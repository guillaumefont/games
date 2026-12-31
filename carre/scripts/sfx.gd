class_name Sfx
extends Node
## The ride's sound, made at start-up from filtered noise: the hiss of the edges, the deep rush of
## powder, the wind, and thumps. Each frame `ride` sets how loud and how high they are.

const RATE := 22050

var _loops := {}
var _thump: AudioStreamPlayer
var _hop: AudioStreamPlayer
var _beep: AudioStreamPlayer
var _vol := {}


func _ready() -> void:
	_loops["edge"] = _player(_noise(1.7, 5200.0, 1500.0, 1))
	_loops["rush"] = _player(_noise(2.3, 750.0, 90.0, 2))
	_loops["wind"] = _player(_noise(3.1, 420.0, 60.0, 3))
	_loops["road"] = _player(_scrape(1.9))
	for k in _loops:
		_vol[k] = 0.0
	_thump = _player(_hit(0.45, 170.0, 9.0))
	_hop = _player(_hit(0.22, 1500.0, 18.0))
	_beep = _player(_tone(0.35, 660.0))


func _player(s: AudioStreamWAV) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = -60.0
	add_child(p)
	return p


## Looping noise between two cut-offs; its end is faded into its start so the loop can't be heard.
static func _noise(seconds: float, high: float, low: float, seed_: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var n := int(seconds * RATE)
	var tail := RATE / 5
	var a := 1.0 - exp(-TAU * high / RATE)
	var b := 1.0 - exp(-TAU * low / RATE)
	var l1 := 0.0
	var l2 := 0.0
	var h := 0.0
	var v := PackedFloat32Array()
	v.resize(n + tail)
	var top := 0.001
	for i in n + tail:
		l1 += (rng.randf_range(-1.0, 1.0) - l1) * a
		l2 += (l1 - l2) * a
		h += (l2 - h) * b
		v[i] = l2 - h
		top = maxf(top, absf(v[i]))
	for i in tail:
		var k := float(i) / tail
		v[i] = v[i] * sqrt(k) + v[n + i] * sqrt(1.0 - k)
	return _wav(v, n, 0.8 / top, true)


## Bases and edges over tarmac: harsh, hollow and uneven, thousands of little stones a second instead of a hiss.
static func _scrape(seconds: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var n := int(seconds * RATE)
	var tail := RATE / 5
	var v := PackedFloat32Array()
	v.resize(n + tail)
	var top := 0.001
	var knock := 0.0                        # how hard the stone under it just now hits
	var y1 := 0.0
	var y2 := 0.0
	var z1 := 0.0
	var z2 := 0.0
	var low := 0.0
	for i in n + tail:
		if rng.randf() < 420.0 / RATE:
			knock = maxf(knock, rng.randf() * rng.randf())
		knock *= 0.988
		var x := rng.randf_range(-1.0, 1.0) * (0.16 + knock)
		# the hollow of the board rings at two pitches
		var y := x + 1.72 * y1 - 0.86 * y2          # about 1300 Hz
		y2 = y1
		y1 = y
		var z := x + 1.90 * z1 - 0.93 * z2          # and about 610
		z2 = z1
		z1 = z
		low += (x - low) * 0.12
		v[i] = y * 0.55 + z * 0.42 + (x - low) * 4.5
		top = maxf(top, absf(v[i]))
	for i in tail:
		var k := float(i) / tail
		v[i] = v[i] * sqrt(k) + v[n + i] * sqrt(1.0 - k)
	return _wav(v, n, 0.95 / top, true)


static func _hit(seconds: float, high: float, decay: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var n := int(seconds * RATE)
	var a := 1.0 - exp(-TAU * high / RATE)
	var l1 := 0.0
	var l2 := 0.0
	var v := PackedFloat32Array()
	v.resize(n)
	var top := 0.001
	for i in n:
		var t := float(i) / RATE
		l1 += (rng.randf_range(-1.0, 1.0) - l1) * a
		l2 += (l1 - l2) * a
		v[i] = l2 * exp(-decay * t) * minf(t * 200.0, 1.0) * minf((seconds - t) * 20.0, 1.0)
		top = maxf(top, absf(v[i]))
	return _wav(v, n, 0.9 / top, false)


static func _wav(v: PackedFloat32Array, n: int, gain: float, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(v[i] * gain, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	return w


static func _tone(seconds: float, pitch: float) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var v := PackedFloat32Array()
	v.resize(n)
	for i in n:
		var t := float(i) / RATE
		v[i] = (sin(TAU * pitch * t) + 0.25 * sin(TAU * pitch * 2.0 * t)) * minf(t * 200.0, 1.0) * exp(-9.0 * t) * 0.6
	return _wav(v, n, 1.0, false)


## A gate passed; higher for a start and for being home.
func beep(last: bool) -> void:
	_once(_beep, 0.35, 1.5 if last else 1.0)


func start() -> void:
	for k in _loops:
		if not _loops[k].playing:
			_loops[k].play()


func ride(r: Rider, dt: float, on: bool) -> void:
	var v := clampf(r.speed / 26.0, 0.0, 1.2)
	var bite := clampf(absf(r.side) / Rider.GRIP, 0.0, 1.3)
	var slide := clampf(absf(r.slip) / 0.5, 0.0, 1.0)
	var ground := 0.0 if r.air or not on else 1.0
	# the edge sings higher the faster it cuts, and growls when it slides
	var road := r.tarmac * ground
	ground -= road
	_mix("road", road * minf(0.25 + v * 1.1, 1.0) * smoothstep(0.2, 1.5, r.speed) * (0.8 + 0.35 * slide), 0.72 + 0.38 * v, dt)
	_mix("edge", ground * v * (0.07 + 0.75 * bite + 0.4 * slide), 0.55 + 0.45 * v + 0.28 * bite - 0.35 * slide, dt)
	_mix("rush", ground * v * (0.35 + 0.5 * bite + 0.6 * slide), 0.7 + 0.5 * v, dt)
	_mix("wind", v * v * (1.1 if r.air else 0.65) if on else 0.0, 0.5 + 0.95 * v, dt)
	if on and r.netted > 1.5:
		_once(_thump, clampf(r.netted / 9.0, 0.3, 1.0), 1.5)
	if on and r.bumped > 0.8:
		_once(_thump, clampf(r.bumped / 7.0, 0.3, 1.0), 1.9)
	if on and r.landed > 1.2:
		_once(_thump, clampf(r.landed / 9.0, 0.2, 1.0), randf_range(0.85, 1.05) * (1.0 + 0.7 * r.tarmac))
	if on and r.skated != 0.0:
		_once(_hop, 0.2, randf_range(0.75, 0.9))
	if on and (r.popped > 0.0 or r.released > 0.25):
		_once(_hop, 0.25 + 0.3 * r.released, randf_range(0.9, 1.15))


func thump(level: float, pitch: float) -> void:
	_once(_thump, level, pitch)


## On a lift: only a little wind.
func hush(dt: float) -> void:
	for k in _loops:
		_mix(k, 0.10 if k == "wind" else 0.0, 0.6, dt)


func _mix(k: String, level: float, pitch: float, dt: float) -> void:
	_vol[k] = lerpf(_vol[k], level, 1.0 - exp(-14.0 * dt))
	_loops[k].volume_db = linear_to_db(maxf(_vol[k], 0.001))
	_loops[k].pitch_scale = maxf(pitch, 0.3)


func _once(p: AudioStreamPlayer, level: float, pitch: float) -> void:
	p.volume_db = linear_to_db(level)
	p.pitch_scale = pitch
	p.play()
