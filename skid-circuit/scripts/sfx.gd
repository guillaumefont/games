class_name Sfx
extends Node
## Synthesised sound, no audio files: the player's engine (with gear changes) and tyre squeal
## are generated live; rivals are one soft drone; beeps, thumps and the boost whoosh are short
## sounds made once at start.

const RATE := 22050.0

var muted := false
var _gen: AudioStreamGenerator
var _play: AudioStreamPlayer
var _pb: AudioStreamGeneratorPlayback
var _phase := 0.0
var _phase2 := 0.0
var _rphase := 0.0
var _lp := 0.0
var _rlp := 0.0
var _nlp1 := 0.0
var _nlp2 := 0.0
var _rng := RandomNumberGenerator.new()
# targets, set every frame by the game, smoothed per sample
var freq := 60.0
var _f := 60.0
var eng_vol := 0.0
var _ev := 0.0
var cutoff := 0.2
var _co := 0.2
var squeal := 0.0
var _sq := 0.0
var squeal_pitch := 0.3
var rival_freq := 60.0
var rival_vol := 0.0
var _rv := 0.0
var _shots := {}
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	_gen = AudioStreamGenerator.new()
	_gen.mix_rate = RATE
	_gen.buffer_length = 0.1
	_play = AudioStreamPlayer.new()
	_play.stream = _gen
	_play.volume_db = -6.0
	add_child(_play)
	_play.play()
	_pb = _play.get_stream_playback()
	_shots.beep = _tone(440.0, 0.16, 0.35)
	_shots.go = _tone(880.0, 0.4, 0.4)
	_shots.win = _tone(990.0, 0.4, 0.35)
	_shots.thump = _noise_burst(0.25, 0.05, 0.9)
	_shots.whoosh = _noise_burst(0.5, 0.25, 0.5)
	for k in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	muted = Save.setting("muted", false)


func toggle_mute() -> void:
	muted = not muted
	Save.set_setting("muted", muted)


func shot(name: String, vol := 1.0) -> void:
	if muted or not _shots.has(name):
		return
	for p in _players:
		if not p.playing:
			p.stream = _shots[name]
			p.volume_db = linear_to_db(clampf(vol, 0.05, 1.0)) - 4.0
			p.play()
			return


## Sets the engine and tyres from the player's car (null: silence).
func update(car: Sim.Car, others: Array, running: bool) -> void:
	if car == null or not running or muted:
		eng_vol = 0.0
		squeal = 0.0
		rival_vol = 0.0
	else:
		var kmh := absf(Sim.forward_speed(car)) * 3.6
		var gears := [0.0, 45.0, 80.0, 115.0, 150.0, 185.0, 400.0]
		var g := 0
		while g < gears.size() - 2 and kmh > gears[g + 1]:
			g += 1
		var frac: float = (kmh - gears[g]) / (gears[g + 1] - gears[g])
		frac = maxf(frac, car.wheelspin * 0.9)
		freq = 48.0 + frac * 105.0 + g * 7.0
		eng_vol = 0.16 + car.throttle * 0.12
		cutoff = clampf(0.08 + car.throttle * 0.25 + frac * 0.1, 0.05, 0.6)
		squeal = car.skid * 0.3
		squeal_pitch = 0.25 + absf(car.body_slip) * 0.4
		var nd := INF
		var near: Sim.Car = null
		for o in others:
			var d := Vector2(o.x - car.x, o.y - car.y).length()
			if d < nd:
				nd = d
				near = o
		if near:
			var v := absf(Sim.forward_speed(near)) * 3.6
			rival_freq = 55.0 + fmod(v, 38.0) * 2.6 + v * 0.15
			rival_vol = maxf(0.0, 1.0 - nd / 60.0) * 0.07
	_fill()


func _process(_dt: float) -> void:
	_fill()


func _fill() -> void:
	if _pb == null:
		return
	var n := _pb.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	for i in n:
		_f += (freq - _f) * 0.002
		_ev += (eng_vol - _ev) * 0.001
		_co += (cutoff - _co) * 0.002
		_sq += (squeal - _sq) * 0.002
		_rv += (rival_vol - _rv) * 0.001
		_phase = fmod(_phase + _f / RATE, 1.0)
		_phase2 = fmod(_phase2 + _f * 0.5 / RATE, 1.0)
		var raw := (_phase * 2.0 - 1.0) + (0.5 if _phase2 < 0.5 else -0.5)
		_lp += (raw - _lp) * _co
		_rphase = fmod(_rphase + rival_freq / RATE, 1.0)
		_rlp += ((_rphase * 2.0 - 1.0) - _rlp) * 0.12
		var nz := _rng.randf() * 2.0 - 1.0
		_nlp1 += (nz - _nlp1) * squeal_pitch
		_nlp2 += (_nlp1 - _nlp2) * 0.08
		var tyre := _nlp1 - _nlp2  # a rough band-pass
		var v := _lp * _ev + _rlp * _rv + tyre * _sq * 2.2
		v = clampf(v, -1.0, 1.0)
		buf[i] = Vector2(v, v)
	_pb.push_buffer(buf)


func _tone(f: float, dur: float, vol: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var env := pow(1.0 - float(i) / n, 2.0)
		var s := (1.0 if fmod(i * f / RATE, 1.0) < 0.5 else -1.0) * env * vol
		data.encode_s16(i * 2, int(s * 32000))
	return _wav(data)


func _noise_burst(dur: float, rise: float, vol: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in n:
		var t := float(i) / n
		var env := (t / rise if t < rise else pow(1.0 - (t - rise) / (1.0 - rise), 2.0)) if rise > 0.06 else pow(1.0 - t, 3.0)
		var k := 0.08 + (t * 0.5 if rise > 0.06 else 0.0)
		lp += (rng.randf() * 2.0 - 1.0 - lp) * k
		data.encode_s16(i * 2, int(clampf(lp * env * vol * 2.0, -1.0, 1.0) * 32000))
	return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(RATE)
	w.stereo = false
	w.data = data
	return w
