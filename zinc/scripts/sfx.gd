class_name Sfx
extends Node
## Sounds of an old café table, synthesised once at start (no audio files): the solenoids'
## thunk, pops, rubber snaps and the three chime bells of the score reels. The café's band plays
## underneath: pre-made loops in `music/` (tools/music/make_music.py), a musette waltz on the
## title and menus, a quieter swing under play.

const RATE := 22050

var sounds := {}
var players: Array[AudioStreamPlayer] = []
var muted := false
var _next := 0
var _seed := 12345


func _ready() -> void:
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	sounds = {
		"flip": _thunk(95.0, 0.11, 0.55, 0.5),
		"unflip": _thunk(70.0, 0.07, 0.25, 0.25),
		"bumper": _mix([_thunk(120.0, 0.12, 0.6, 0.7), _bell(1046.0, 0.25, 0.12)]),
		"sling": _thunk(160.0, 0.08, 0.5, 0.8),
		"rubber": _click(0.025, 0.25),
		"clack": _click(0.03, 0.35),
		"drop": _thunk(85.0, 0.14, 0.55, 0.4),
		"standup": _click(0.04, 0.45),
		"spin": _click(0.012, 0.18),
		"chime_hi": _bell(1318.5, 0.6, 0.32),
		"chime_mid": _bell(880.0, 0.8, 0.36),
		"chime_lo": _bell(523.3, 1.1, 0.4),
		"ramp": _mix([_roll(0.7, 0.18), _bell(784.0, 0.5, 0.2)]),
		"scoop": _thunk(65.0, 0.18, 0.6, 0.3),
		"eject": _thunk(130.0, 0.1, 0.6, 0.6),
		"plunge": _mix([_thunk(110.0, 0.1, 0.5, 0.4), _spring(0.25, 0.2)]),
		"pull": _spring(0.18, 0.08),
		"drain": _sweep(330.0, 140.0, 0.55, 0.32),
		"saved": _arp([784.0, 1046.0], 0.09, 0.28),
		"skill": _arp([523.3, 659.3, 784.0, 1046.0], 0.07, 0.3),
		"cafe": _arp([659.3, 784.0, 1046.0], 0.08, 0.3),
		"jackpot": _arp([523.3, 659.3, 784.0, 1046.0, 1318.5, 1568.0], 0.06, 0.34),
		"multiball": _arp([392.0, 523.3, 659.3, 784.0, 659.3, 784.0, 1046.0], 0.1, 0.32),
		"lock": _arp([392.0, 523.3], 0.12, 0.3),
		"order": _arp([659.3, 523.3, 659.3], 0.1, 0.28),
		"served": _arp([523.3, 784.0, 1046.0, 1318.5], 0.08, 0.32),
		"knocker": _thunk(55.0, 0.25, 0.9, 0.2),
		"tilt": _buzz(0.9, 0.3),
		"warning": _buzz(0.25, 0.22),
		"start": _arp([1046.0, 1318.5, 1568.0], 0.05, 0.22),
		"game_over": _arp([523.3, 392.0, 329.6, 261.6], 0.16, 0.3),
		"nudge": _thunk(50.0, 0.12, 0.5, 0.2),
		"thud": _thunk(52.0, 0.09, 0.55, 0.12),
	}
	for k in 7:                   # LE XYLOPHONE's bars, C to B
		sounds["bar%d" % k] = _mix([_thunk(85.0, 0.1, 0.25, 0.3), _bell([523.3, 587.3, 659.3, 698.5, 784.0, 880.0, 987.8][k], 0.7, 0.4)])
	# the ball rolling on the wood: a low rumble that follows the ball's speed
	_rumble = AudioStreamPlayer.new()
	_rumble.stream = _rumble_loop()
	_rumble.volume_db = -60.0
	add_child(_rumble)


# ---------------------------------------------------------------- music

## Each tune's level at full music volume: the swing sits lower, under the table's own sounds.
const TUNES := {"valse": -9.0, "swing": -14.0}
const FADE := 1.2           # seconds of crossfade between tunes
const DUCK := -8.0          # dB under the pause card

var music_level := 0.7      # the menu's Music slider, 0..1
var _tunes := {}            # name -> AudioStreamPlayer
var _tune := ""
var _duck := false


## Plays `name` (looping, crossfaded from the tune before); "" fades the music out.
## `duck` lowers it (the game is paused). Cheap to call every frame.
func music(name: String, duck := false) -> void:
	_duck = duck
	if name == _tune:
		return
	_tune = name
	if name != "" and not _tunes.has(name):
		var stream := load("res://music/%s.ogg" % name) as AudioStreamOggVorbis
		if stream == null:
			return
		stream.loop = true
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.volume_db = -60.0
		add_child(p)
		_tunes[name] = p
	if _tunes.has(name) and not _tunes[name].playing:
		_tunes[name].volume_db = -60.0
		_tunes[name].play()


func _exit_tree() -> void:
	for p in _tunes.values():
		p.stop()
		p.stream = null


## The volume each tune is heading to now, in dB.
func _tune_target(name: String) -> float:
	if name != _tune or music_level <= 0.001:
		return -60.0
	return TUNES.get(name, -12.0) + linear_to_db(music_level) + (DUCK if _duck else 0.0)


func _process(delta: float) -> void:
	for name in _tunes:
		var p: AudioStreamPlayer = _tunes[name]
		if not p.playing:
			continue
		var target := _tune_target(name)
		p.volume_db = move_toward(p.volume_db, target, delta * 50.0 / FADE)
		if p.volume_db <= -59.9 and target <= -59.9:
			p.stop()   # the next time it is chosen it starts again from the top
	if _tunes.has(_tune) and not _tunes[_tune].playing and _tune_target(_tune) > -59.9:
		_tunes[_tune].play()


func play(kind: String, vol_db: float = 0.0) -> void:
	if muted or not sounds.has(kind):
		return
	var p := players[_next]
	_next = (_next + 1) % players.size()
	p.stream = sounds[kind]
	p.volume_db = vol_db
	p.play()


var _rumble: AudioStreamPlayer
var _rumble_level := 0.0


## Speed of the fastest ball rolling on the playfield, cm/s on screen; 0 when none.
func roll(speed: float) -> void:
	if _rumble == null:
		return
	var target := 0.0 if muted or speed <= 0.0 else clampf(speed / 260.0, 0.0, 1.0)
	_rumble_level = 0.0 if target == 0.0 and speed <= 0.0 else lerpf(_rumble_level, target, 0.25)
	if _rumble_level < 0.02:
		if _rumble.playing:
			_rumble.stop()
		return
	if not _rumble.playing:
		_rumble.play()
	_rumble.volume_db = linear_to_db(_rumble_level * 0.55)
	_rumble.pitch_scale = 0.8 + _rumble_level * 0.5


func _rumble_loop() -> AudioStreamWAV:
	var s := _buf(1.0)
	var lp := 0.0
	var lp2 := 0.0
	for i in s.size():
		lp = lerpf(lp, _rand(), 0.05)
		lp2 = lerpf(lp2, lp, 0.2)
		s[i] = lp2 * 2.2
	# fade the seam so the loop does not click
	var n := 400
	for i in n:
		var k := float(i) / n
		s[i] = s[i] * k + s[s.size() - n + i] * (1.0 - k)
	s.resize(s.size() - n)
	var w := _wav(s)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = s.size()
	return w


func _rand() -> float:
	_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
	return float(_seed) / 0x7fffffff * 2.0 - 1.0


func _wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w


func _buf(dur: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(int(dur * RATE))
	return s


func _samples(w: AudioStreamWAV) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(w.data.size() / 2)
	for i in s.size():
		s[i] = w.data.decode_s16(i * 2) / 32000.0
	return s


func _mix(parts: Array) -> AudioStreamWAV:
	var out := PackedFloat32Array()
	for p in parts:
		var s := _samples(p)
		if s.size() > out.size():
			out.resize(s.size())
		for i in s.size():
			out[i] += s[i]
	return _wav(out)


## A solenoid or a ball hitting wood: a falling low tone under a burst of filtered noise.
func _thunk(f: float, dur: float, vol: float, noise: float) -> AudioStreamWAV:
	var s := _buf(dur)
	var ph := 0.0
	var lp := 0.0
	for i in s.size():
		var x := float(i) / RATE
		ph += TAU * f * (1.0 + 1.5 * exp(-40.0 * x)) / RATE
		lp = lerpf(lp, _rand(), 0.5)
		s[i] = (sin(ph) * exp(-18.0 * x) + lp * noise * exp(-60.0 * x)) * vol * minf(1.0, (s.size() - i) / 80.0)
	return _wav(s)


func _click(dur: float, vol: float) -> AudioStreamWAV:
	var s := _buf(dur)
	var hp := 0.0
	var prev := 0.0
	for i in s.size():
		var x := float(i) / RATE
		var r := _rand()
		hp = r - prev
		prev = r
		s[i] = (hp * 0.6 + sin(TAU * 2400.0 * x) * 0.5) * vol * exp(-160.0 * x)
	return _wav(s)


## A chime bell: a few inharmonic partials with long decays.
func _bell(f: float, dur: float, vol: float) -> AudioStreamWAV:
	var s := _buf(dur)
	var parts := [[1.0, 1.0, 3.5], [2.76, 0.45, 6.0], [5.4, 0.22, 10.0], [0.5, 0.25, 4.0]]
	for i in s.size():
		var x := float(i) / RATE
		var v := 0.0
		for p in parts:
			v += sin(TAU * f * p[0] * x) * p[1] * exp(-p[2] * x)
		s[i] = v * vol * 0.6 * minf(1.0, i / 30.0) * minf(1.0, (s.size() - i) / 200.0)
	return _wav(s)


func _arp(notes: Array, gap: float, vol: float) -> AudioStreamWAV:
	var dur := gap * notes.size() + 0.6
	var s := _buf(dur)
	for k in notes.size():
		var start := int(k * gap * RATE)
		var f: float = notes[k]
		for i in range(start, s.size()):
			var x := float(i - start) / RATE
			s[i] += (sin(TAU * f * x) + 0.35 * sin(TAU * f * 2.0 * x)) * exp(-5.0 * x) * vol * 0.5 * minf(1.0, (i - start) / 40.0)
	return _wav(s)


func _roll(dur: float, vol: float) -> AudioStreamWAV:
	var s := _buf(dur)
	var lp := 0.0
	for i in s.size():
		var x := float(i) / RATE
		lp = lerpf(lp, _rand(), 0.08)
		s[i] = lp * vol * 3.0 * sin(PI * x / dur)
	return _wav(s)


func _spring(dur: float, vol: float) -> AudioStreamWAV:
	var s := _buf(dur)
	for i in s.size():
		var x := float(i) / RATE
		s[i] = sin(TAU * 310.0 * x + 3.0 * sin(TAU * 37.0 * x)) * vol * exp(-9.0 * x)
	return _wav(s)


func _sweep(f0: float, f1: float, dur: float, vol: float) -> AudioStreamWAV:
	var s := _buf(dur)
	var ph := 0.0
	for i in s.size():
		var u := float(i) / s.size()
		ph += TAU * lerpf(f0, f1, u) / RATE
		s[i] = (sin(ph) + 0.3 * sin(ph * 2.0)) * vol * minf(1.0, (s.size() - i) / 300.0) * minf(1.0, i / 100.0)
	return _wav(s)


func _buzz(dur: float, vol: float) -> AudioStreamWAV:
	var s := _buf(dur)
	var ph := 0.0
	for i in s.size():
		ph += TAU * 110.0 / RATE
		s[i] = (1.0 if sin(ph) > 0.0 else -1.0) * vol * 0.5 * minf(1.0, (s.size() - i) / 400.0)
	return _wav(s)
