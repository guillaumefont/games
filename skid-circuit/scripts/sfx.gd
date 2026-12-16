class_name Sfx
extends Node
## Sound and music. No sound files for the effects: engines and tyres are synthesised live, beeps,
## thumps and whooshes are made once at start. The music is pre-made loops in `music/`
## (tools/music/make_music.py): one for the menus and one per car class.
##
## Engines (Guillaume, 2026-12-07: "car specific engine sound"): each car gets an engine profile from
## its class (Sfx.CLASS_ENGINES: a muscle V8's lumpy burble, a Formula's high scream, a rally four's
## raspy turbo with crackles, a GT six in between), nudged per car by its id, its ratings and any hint
## in ENGINE_HINTS. So a new car in Garage.MODELS gets a fitting, slightly different sound by itself.
## The model: one exhaust pulse per cylinder firing (lumpy when the firing is uneven) rings two
## resonators (the exhaust note and the body), plus noise for rasp, a low thump, a turbo whistle, and
## pops when you lift off or change gear. The nearest rival gets its own engine, panned and Doppler-shifted.

const RATE := 22050.0

## Each class's engine. cyl: cylinders; idle/red: rpm; gears; uneven: lumpy firing (cross-plane V8 burble);
## res: exhaust resonance (Hz) at idle, which rises with the revs; ring: how long it rings (0..1);
## body: low resonance; sub: low thump; rasp: noise; bright: filter; turbo: whistle; crackle: pops on lift;
## vol: loudness.
const CLASS_ENGINES := {
	"gt": {"cyl": 6, "idle": 900.0, "red": 7600.0, "gears": 6, "uneven": 0.12, "res": 520.0, "ring": 0.55,
		"body": 150.0, "sub": 0.45, "rasp": 0.22, "bright": 0.45, "turbo": 0.0, "crackle": 0.25, "vol": 1.0},
	"formula": {"cyl": 10, "idle": 4200.0, "red": 17500.0, "gears": 8, "uneven": 0.02, "res": 1100.0, "ring": 0.75,
		"body": 330.0, "sub": 0.15, "rasp": 0.1, "bright": 0.85, "turbo": 0.0, "crackle": 0.1, "vol": 1.5},
	"muscle": {"cyl": 8, "idle": 650.0, "red": 5800.0, "gears": 4, "uneven": 0.75, "res": 260.0, "ring": 0.45,
		"body": 85.0, "sub": 1.0, "rasp": 0.3, "bright": 0.3, "turbo": 0.0, "crackle": 0.55, "vol": 0.8},
	"rally": {"cyl": 4, "idle": 1100.0, "red": 7800.0, "gears": 5, "uneven": 0.15, "res": 780.0, "ring": 0.4,
		"body": 190.0, "sub": 0.35, "rasp": 0.75, "bright": 0.55, "turbo": 0.8, "crackle": 1.0, "vol": 1.0},
	# street drift (2026-12-16): a turbo six with a whistle, between the muscle burble and the rally rasp
	"street": {"cyl": 6, "idle": 850.0, "red": 7400.0, "gears": 5, "uneven": 0.1, "res": 480.0, "ring": 0.55,
		"body": 140.0, "sub": 0.5, "rasp": 0.3, "bright": 0.45, "turbo": 0.55, "crackle": 0.45, "vol": 1.0},
	# buggies: an air-cooled flat four, chattering and buzzy, not much of it
	"buggy": {"cyl": 4, "idle": 900.0, "red": 5800.0, "gears": 4, "uneven": 0.45, "res": 560.0, "ring": 0.35,
		"body": 160.0, "sub": 0.35, "rasp": 0.65, "bright": 0.4, "turbo": 0.0, "crackle": 0.5, "vol": 0.9},
	# ice-racing pickups: a big lazy truck V8, deep and low-revving
	"pickup": {"cyl": 8, "idle": 600.0, "red": 5200.0, "gears": 4, "uneven": 0.6, "res": 220.0, "ring": 0.4,
		"body": 75.0, "sub": 1.0, "rasp": 0.35, "bright": 0.28, "turbo": 0.15, "crackle": 0.35, "vol": 0.85},
	# ice racers: a turbo five, its odd warble between the rally four and the GT six
	"ice": {"cyl": 5, "idle": 950.0, "red": 7200.0, "gears": 5, "uneven": 0.3, "res": 640.0, "ring": 0.5,
		"body": 170.0, "sub": 0.5, "rasp": 0.45, "bright": 0.5, "turbo": 0.6, "crackle": 0.6, "vol": 1.0},
}
## Per-car touches by Garage.MODELS id, over the class engine (optional: a car without one still gets
## its own variation from its id and ratings).
const ENGINE_HINTS := {
	"wedge": {"cyl": 12, "red": 8800.0, "uneven": 0.0, "res": 640.0, "bright": 0.6, "vol": 0.8},  # "Sharp V12 wedge"
	"bubble": {"cyl": 8, "uneven": 0.55, "red": 6200.0, "res": 380.0, "sub": 0.75},     # "60s V8 roadster"
	"dart": {"cyl": 6, "red": 9000.0, "rasp": 0.35, "res": 600.0},                     # rear-engined flat six
	"pickup": {"cyl": 8, "uneven": 0.0, "red": 9200.0, "turbo": 0.35, "bright": 0.6},   # flat-plane hypercar V8
	"proto": {"cyl": 6, "red": 12000.0, "turbo": 0.5, "res": 820.0, "uneven": 0.05},    # turbo endurance V6
	"notch": {"cyl": 4, "red": 7600.0, "turbo": 0.0, "res": 620.0, "rasp": 0.4},       # little twin-cam four
	"box": {"cyl": 4, "red": 7000.0, "turbo": 0.0, "res": 560.0},                      # 80s saloon four
	"rotor": {"cyl": 2, "uneven": 0.0, "red": 9000.0, "rasp": 0.55, "bright": 0.7, "res": 700.0},  # rotary buzz
	"kaiju": {"turbo": 0.95, "red": 8000.0},                                            # big turbo six
	"outlaw": {"turbo": 0.7, "sub": 1.0, "vol": 0.85},                                  # the blower's whine
	"talon": {"cyl": 4, "uneven": 0.1, "red": 8000.0, "turbo": 0.6, "rasp": 0.5},       # a race four
	"mammoth": {"turbo": 0.5, "red": 6000.0},
}
## Music loops by class (a class without its own shares its world's).
const CLASS_MUSIC := {"street": "gt", "buggy": "rally", "pickup": "ice"}

var muted := false
var music_on := true
var _gen: AudioStreamGenerator
var _play: AudioStreamPlayer
var _pb: AudioStreamGeneratorPlayback
var _me := Motor.new()
var _rival := Motor.new()
var _rival_car: Sim.Car = null
var _pan := 0.0
var _mine := PackedFloat32Array()
var _theirs := PackedFloat32Array()
var tyres := Tyres.new()
## The race is on gravel (a rally stage): the tyres crunch stones instead of scrubbing rubber.
var gravel := false
## The race is on ice: studded tyres scratch and hiss.
var ice := false
var _shots := {}
var _players: Array[AudioStreamPlayer] = []
var _preview_t := -1.0  # garage rev, seconds since it started (-1: none)
var _music: AudioStreamPlayer
var _music_name := ""
var _music_db := -10.0
var _tw: Tween
var _next: AudioStream


func _ready() -> void:
	_gen = AudioStreamGenerator.new()
	_gen.mix_rate = RATE
	_gen.buffer_length = 0.1
	_play = AudioStreamPlayer.new()
	_play.stream = _gen
	_play.volume_db = -3.0
	add_child(_play)
	_play.play()
	_pb = _play.get_stream_playback()
	_shots.beep = _tone(440.0, 0.16, 0.35)
	_shots.go = _tone(880.0, 0.4, 0.4)
	_shots.win = _tone(990.0, 0.4, 0.35)
	_shots.thump = _noise_burst(0.25, 0.05, 0.9)
	_shots.whoosh = _noise_burst(0.5, 0.25, 0.5)
	_shots.blowoff = _blowoff()
	for k in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	add_child(_music)
	muted = Save.setting("muted", false)
	music_on = Save.setting("music", true)


func _exit_tree() -> void:
	if _tw:
		_tw.kill()
	_music.stop()
	_music.stream = null
	_next = null


func toggle_mute() -> void:
	muted = not muted
	Save.set_setting("muted", muted)
	_apply_music()


func toggle_music() -> void:
	music_on = not music_on
	Save.set_setting("music", music_on)
	_apply_music()


## The engine profile of a garage model: its class's engine, its hints, and a little of its own.
static func engine_of(model: int) -> Dictionary:
	var cls := Sim.class_of(model)
	var e: Dictionary = CLASS_ENGINES.get(cls, CLASS_ENGINES.street).duplicate()
	var m: Dictionary = Garage.MODELS[clampi(model, 0, Garage.MODELS.size() - 1)]
	e.merge(ENGINE_HINTS.get(m.id, {}), true)
	e.merge(m.get("engine", {}), true)
	# a car of its own: a seeded nudge from its id, so two cars of a class never sound the same
	var r := RandomNumberGenerator.new()
	r.seed = hash(m.id)
	e.res *= r.randf_range(0.85, 1.18)
	e.red *= r.randf_range(0.93, 1.08)
	e.rasp = clampf(e.rasp + r.randf_range(-0.08, 0.08), 0.0, 1.0)
	e.bright = clampf(e.bright + r.randf_range(-0.08, 0.08), 0.1, 1.0)
	e.seed = r.randi()
	# ratings: a more powerful car revs higher, louder and rougher
	var rt: Dictionary = m.get("rating", {})
	e.red *= 1.0 + 0.03 * (rt.get("pow", 3) - 3)
	e.vol *= 1.0 + 0.04 * (rt.get("pow", 3) - 3)
	e.rasp = clampf(e.rasp * (1.0 + 0.06 * (rt.get("pow", 3) - 3)), 0.0, 1.0)
	return e


func shot(name: String, vol := 1.0) -> void:
	if muted or not _shots.has(name):
		return
	for p in _players:
		if not p.playing:
			p.stream = _shots[name]
			p.volume_db = linear_to_db(clampf(vol, 0.05, 1.0)) - 4.0
			p.play()
			return


## Plays a music loop: "menu" or a class ("gt", "formula", "muscle", "rally", "ice"); quieter during races so
## the engines come through. Crossfades from the one playing.
func music(name: String, race := false) -> void:
	_music_db = -15.0 if race else -9.0
	if name == _music_name and _music.playing:
		_apply_music()
		return
	if DisplayServer.get_name() == "headless":
		return  # tests: no music (tests/audio_test.gd checks the loops)
	var path := "res://music/%s.ogg" % CLASS_MUSIC.get(name, name)
	if not ResourceLoader.exists(path):
		path = "res://music/gt.ogg"
	var s = load(path)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		s.loop = true
	_music_name = name
	if _tw:
		_tw.kill()
	_tw = create_tween()
	if _music.playing:
		_tw.tween_property(_music, "volume_db", -40.0, 0.4)
	_next = s
	_tw.tween_callback(_swap_music)
	_tw.tween_property(_music, "volume_db", _music_db, 0.8)


func _swap_music() -> void:
	_music.stream = _next
	_next = null
	_music.volume_db = -40.0
	_music.play()
	_music.stream_paused = muted or not music_on


func _apply_music() -> void:
	if _music == null:
		return
	_music.stream_paused = muted or not music_on
	if _tw == null or not _tw.is_running():
		_music.volume_db = _music_db


## Revs the engine of a garage model, for a couple of seconds (the garage plays it when you look at a car).
func rev(model: int) -> void:
	if muted:
		return
	_me.setup(engine_of(model))
	_me.model = -1  # a race sets its own car up again
	_preview_t = 0.0


## Sets the engines and tyres from the player's car (null: silence).
func update(car: Sim.Car, others: Array, running: bool) -> void:
	if car == null or not running or muted:
		if _preview_t < 0.0 or muted:
			_me.target_vol = 0.0
		_rival.target_vol = 0.0
		tyres.target = 0.0
	else:
		_preview_t = -1.0
		if _me.model != car.model:
			_me.setup(engine_of(car.model))
			_me.model = car.model
		_me.drive(car, 1.0)
		tyres.gravel = gravel
		tyres.ice = ice
		tyres.target = car.skid
		tyres.slip = minf(1.0, absf(car.body_slip))
		if _me.shifted:
			_me.shifted = false
			if _me.p.turbo > 0.3:
				shot("blowoff", _me.p.turbo * 0.5)
		var nd := INF
		var near: Sim.Car = null
		for o in others:
			var d := Vector2(o.x - car.x, o.y - car.y).length()
			if d < nd:
				nd = d
				near = o
		if near:
			if _rival.model != near.model:
				_rival.setup(engine_of(near.model))
				_rival.model = near.model
			# Doppler (exaggerated so a pass is heard): closing speed along the line between the cars
			var rel := Vector2(near.x - car.x, near.y - car.y)
			var dir := rel / maxf(rel.length(), 0.01)
			var closing := -((near.vx - car.vx) * dir.x + (near.vy - car.vy) * dir.y)
			_rival.doppler = clampf(1.0 + closing * 0.012, 0.75, 1.3)
			_rival.drive(near, maxf(0.0, 1.0 - nd / 70.0) * 0.55)
			# pan by which side of you it is
			var right := Vector2(-sin(car.h), cos(car.h))
			_pan = clampf(dir.dot(right) * 0.8, -0.8, 0.8)
		else:
			_rival.target_vol = 0.0
	_fill()


func _process(dt: float) -> void:
	if _preview_t >= 0.0:
		_preview_t += dt
		var t := _preview_t
		# idle, a sharp blip, a longer pull, back to idle, fade
		var revs := 0.08
		if t > 0.35 and t < 0.75:
			revs = 0.85 * sin(PI * (t - 0.35) / 0.4)
		elif t > 1.0 and t < 2.0:
			revs = minf(1.0, (t - 1.0) / 0.6) * (1.0 if t < 1.7 else 1.0 - (t - 1.7) / 0.3)
		_me.target_rpm = lerpf(_me.p.idle, _me.p.red, maxf(revs, 0.08))
		_me.target_thr = 1.0 if revs > 0.2 else 0.3
		_me.target_vol = 0.0 if t > 2.6 else 1.0
		if t > 0.75 and t < 0.8 or t > 1.75 and t < 1.8:
			_me.lift()
		_me.recoef()
		if t > 3.2:
			_preview_t = -1.0
	_fill()


func _fill() -> void:
	if _pb == null:
		return
	var n := _pb.get_frames_available()
	if n <= 0:
		return
	if _mine.size() < n:
		_mine.resize(n)
		_theirs.resize(n)
	_mine.fill(0.0)
	_theirs.fill(0.0)
	_me.render(_mine, n)
	_rival.render(_theirs, n)
	var buf := PackedVector2Array()
	buf.resize(n)
	var gl := sqrt(0.5 * (1.0 - _pan)) * 1.4
	var gr := sqrt(0.5 * (1.0 + _pan)) * 1.4
	tyres.render(_mine, n)
	for i in n:
		var c := _mine[i]
		var b := _theirs[i]
		buf[i] = Vector2(clampf(c + b * gl, -1.0, 1.0), clampf(c + b * gr, -1.0, 1.0))
	_pb.push_buffer(buf)


## The tyres sliding. Sliding is most of this game, so this is heard for whole laps: a soft, low
## rubber scrub that sits under the engine and music, never a squeal (Guillaume, 2026-12-08: "The
## sliding noise is screeching, and too loud"). On gravel: a low rumble with stones crunching.
class Tyres:
	const LEVEL := 0.09         # loudness at a full slide (was ~0.66 as a hiss up to 4 kHz)
	const GRAVEL_LEVEL := 0.11
	const ICE_LEVEL := 0.07
	var target := 0.0           # 0..1, how hard the tyres slide (Sim.Car.skid)
	var slip := 0.0             # 0..1, slip angle: a wider slide sounds a little brighter
	var gravel := false
	var ice := false
	var _amp := 0.0
	var _slip := 0.0
	var _seed := 777
	var _lp1 := 0.0
	var _lp2 := 0.0
	var _hp := 0.0
	var _wob := 1.0             # slow judder of the rubber, so a long slide is not a flat hiss
	var _wob_t := 1.0
	var _stone := 0.0           # envelope of the current gravel crunch
	var _stone_lp := 0.0

	func _noise() -> float:
		_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
		return float(_seed) / 1073741824.0 - 1.0

	func render(out: PackedFloat32Array, n: int) -> void:
		if _amp < 0.0005 and target <= 0.0:
			_amp = 0.0
			return
		var k_amp := 1.0 - exp(-1.0 / (RATE * (0.06 if target > _amp else 0.18)))  # 60 ms in, 180 ms out
		var hp_k := 1.0 - exp(-TAU * 110.0 / RATE)
		for i in n:
			_amp += (target - _amp) * k_amp
			_slip += (slip - _slip) * 0.0005
			if i % 64 == 0:
				_wob_t = 0.75 + 0.5 * (0.5 + 0.5 * _noise())
			_wob += (_wob_t - _wob) * 0.004
			var nz := _noise()
			var v := 0.0
			if ice:
				# studs on ice: a thin, bright scratch (noise ~1-2.5 kHz) with fine ticks of ice chips
				var fc := 1700.0 + 800.0 * _slip
				var k := 1.0 - exp(-TAU * fc / RATE)
				_lp1 += (nz - _lp1) * k
				_lp2 += (_lp1 - _lp2) * k
				var hk := 1.0 - exp(-TAU * 900.0 / RATE)
				_hp += (_lp2 - _hp) * hk
				v = (_lp2 - _hp) * 2.2 * _wob
				if _noise() > 1.0 - 0.003 * _amp:
					_stone = 0.3 + 0.4 * (0.5 + 0.5 * _noise())
				_stone *= 0.992
				v = (v + nz * _stone * 0.35) * ICE_LEVEL
			elif gravel:
				# rumble: noise under ~300 Hz
				var fc := 220.0 + 160.0 * _slip
				var k := 1.0 - exp(-TAU * fc / RATE)
				_lp1 += (nz - _lp1) * k
				_lp2 += (_lp1 - _lp2) * k
				_hp += (_lp2 - _hp) * hp_k
				v = (_lp2 - _hp) * 2.6
				# stones: sparse soft clicks, more of them the harder it slides
				if _noise() > 1.0 - 0.0016 * _amp:
					_stone = 0.4 + 0.6 * (0.5 + 0.5 * _noise())
				_stone *= 0.9965
				_stone_lp += (nz * _stone - _stone_lp) * 0.35
				v = (v + _stone_lp * 0.5) * GRAVEL_LEVEL
			else:
				# rubber scrub: noise between ~110 Hz and ~500-900 Hz, rolled off gently above
				var fc := 500.0 + 400.0 * _slip
				var k := 1.0 - exp(-TAU * fc / RATE)
				_lp1 += (nz - _lp1) * k
				_lp2 += (_lp1 - _lp2) * k
				_hp += (_lp2 - _hp) * hp_k
				v = (_lp2 - _hp) * 2.4 * _wob * LEVEL
			out[i] += v * _amp


## One engine voice.
class Motor:
	var p: Dictionary = {}
	var model := -1
	var kmh := 0.0
	var doppler := 1.0
	var shifted := false
	var target_rpm := 900.0
	var target_vol := 0.0
	var target_thr := 1.0
	var _gear := 0
	var _thr := 1.0
	var _fire := 30.0     # firings per second, smoothed
	var _tfire := 30.0
	var _vol := 0.0
	var _cut := 0.0       # samples of ignition cut left (a gear change)
	var _crackle := 0.0   # samples of popping left
	var _ph := 0.0
	var _cyl := 0
	var _amps := PackedFloat32Array()
	var _times := PackedFloat32Array()
	var _stretch := 1.0
	var _since := 0.0     # seconds since the last firing
	var _r1a := 0.0
	var _r1b := 0.0
	var _r2a := 0.0
	var _r2b := 0.0
	var _r3a := 0.0
	var _r3b := 0.0
	var _c1 := 0.0
	var _d1 := 0.0
	var _g1 := 0.0
	var _c2 := 0.0
	var _d2 := 0.0
	var _g2 := 0.0
	var _c3 := 0.0
	var _d3 := 0.0
	var _thump := 0.0
	var _lp := 0.0
	var _co := 0.3
	var _boost := 0.0
	var _rasp := 0.0
	var _sub := 0.0
	var _turbo := 0.0
	var _bright := 0.5
	var _loud := 1.0
	var _red_fire := 0.0
	var _seed := 12345

	func _init() -> void:
		setup(CLASS_ENGINES.street.duplicate().merged({"seed": 1}))

	func setup(e: Dictionary) -> void:
		p = e
		_rasp = e.rasp
		_sub = e.sub
		_turbo = e.turbo
		_bright = e.bright
		_loud = e.vol
		_red_fire = 0.0
		var r := RandomNumberGenerator.new()
		r.seed = int(e.get("seed", 1))
		var n: int = e.cyl
		_red_fire = float(e.red) / 60.0 * n * 0.5
		_amps.resize(n)
		_times.resize(n)
		for k in n:
			# uneven firing: some pulses louder and some gaps longer (the V8 burble)
			_amps[k] = 1.0 + e.uneven * r.randf_range(-0.7, 0.9)
			_times[k] = 1.0 + e.uneven * r.randf_range(-0.35, 0.35)
		_cyl = 0
		target_rpm = e.idle
		_fire = rpm_to_fire(e.idle)
		recoef()

	func rpm_to_fire(rpm: float) -> float:
		return rpm / 60.0 * float(p.cyl) * 0.5

	func on() -> bool:
		return _vol > 0.002 or target_vol > 0.0

	func lift() -> void:
		_crackle = RATE * 0.55 * p.crackle

	## Sets this voice from a car: gear, revs and throttle from its speed.
	func drive(car: Sim.Car, vol: float) -> void:
		var top := 38.0
		if not car.tun.is_empty():
			top = float(car.tun.get("top", 38.0)) * float(car.tun.get("top_k", 1.0))
		kmh = absf(Sim.forward_speed(car)) * 3.6
		var top_kmh := top * 3.6 * 1.03
		var ng: int = p.gears
		var g := 0
		while g < ng - 1 and kmh > top_kmh * pow(float(g + 1) / ng, 0.8):
			g += 1
		var lo := top_kmh * pow(float(g) / ng, 0.8)
		var hi := top_kmh * pow(float(g + 1) / ng, 0.8)
		var frac := clampf((kmh - lo) / maxf(hi - lo, 1.0), 0.0, 1.0)
		if g > 0:
			frac = 0.5 + 0.5 * frac
		frac = maxf(frac, car.wheelspin * 0.95)
		if g > _gear:
			_cut = RATE * 0.07
			shifted = true
			if p.crackle > 0.3:
				_crackle = RATE * 0.18 * p.crackle
		_gear = g
		target_rpm = lerpf(p.idle, p.red, frac)
		if car.throttle < 0.6 and _thr >= 0.6:
			lift()
		target_thr = car.throttle
		target_vol = vol
		recoef()

	## Filter coefficients for the current revs (once a frame).
	func recoef() -> void:
		_tfire = rpm_to_fire(target_rpm) * doppler
		var rf: float = (target_rpm - p.idle) / maxf(p.red - p.idle, 1.0)
		var f1: float = p.res * (0.8 + 0.7 * rf) * doppler
		var bw1: float = lerpf(600.0, 90.0, p.ring)
		var r1 := exp(-PI * bw1 / RATE)
		_c1 = 2.0 * r1 * cos(TAU * minf(f1, RATE * 0.4) / RATE)
		_d1 = r1 * r1
		_g1 = (1.0 - r1) * 2.2
		var f2: float = p.body * (0.9 + 0.4 * rf) * doppler
		var r2 := exp(-PI * 70.0 / RATE)
		_c2 = 2.0 * r2 * cos(TAU * f2 / RATE)
		_d2 = r2 * r2
		_g2 = (1.0 - r2) * 2.0
		# turbo whistle: a narrow ring high up that rises with the boost
		var f3: float = 2600.0 + 3800.0 * rf
		var r3 := exp(-PI * 40.0 / RATE)
		_c3 = 2.0 * r3 * cos(TAU * f3 / RATE)
		_d3 = r3 * r3

	## Adds n samples of this engine into out (from index 0). Everything the loop touches is copied
	## into locals first (much faster in GDScript); the slow-moving controls glide once per 32 samples.
	func render(out: PackedFloat32Array, n: int) -> void:
		if _vol < 0.0005 and target_vol == 0.0:
			_vol = 0.0
			return
		var fire := _fire
		var vol := _vol
		var thr := _thr
		var boost := _boost
		var co := _co
		var ph := _ph
		var since := _since
		var cyl := _cyl
		var stretch := _stretch
		var ncyl := _amps.size()
		var r1a := _r1a
		var r1b := _r1b
		var r2a := _r2a
		var r2b := _r2b
		var r3a := _r3a
		var r3b := _r3b
		var c1 := _c1
		var d1 := _d1
		var g1 := _g1
		var c2 := _c2
		var d2 := _d2
		var g2 := _g2 * 0.8
		var c3 := _c3
		var d3 := _d3
		var thump := _thump
		var lp := _lp
		var cut := _cut
		var crackle := _crackle
		var seed := _seed
		var sub := _sub * 0.25
		var rasp := _rasp * 0.35
		var turbo := _turbo * 0.08
		var inv_rate := 1.0 / RATE
		var pop_p := int(22.0 / RATE * 2147483647.0)
		var amp := 1.0
		var pulse_k := 0.35 + 0.65 * thr
		var rasp_k := rasp * (0.4 + 0.6 * thr)
		var gain := vol * _loud * 0.55
		for i in n:
			if i & 31 == 0:
				var k := 32.0
				fire += (_tfire - fire) * (1.0 - pow(1.0 - 0.0025, k))
				vol += (target_vol - vol) * (1.0 - pow(1.0 - 0.0012, k))
				thr += (target_thr - thr) * (1.0 - pow(1.0 - 0.002, k))
				boost += (thr * clampf(fire / _red_fire, 0.0, 1.0) - boost) * 0.0127
				var cot: float = clampf(0.05 + _bright * (0.35 + 0.5 * thr), 0.03, 0.95)
				co += (cot - co) * 0.062
				pulse_k = 0.35 + 0.65 * thr
				rasp_k = rasp * (0.4 + 0.6 * thr)
				gain = vol * _loud * 0.55
			var x := 0.0
			ph += fire * stretch * inv_rate
			since += inv_rate
			if ph >= 1.0:
				ph -= 1.0
				cyl += 1
				if cyl >= ncyl:
					cyl = 0
				stretch = 1.0 / _times[cyl]
				x = _amps[cyl] * pulse_k
				since = 0.0
			seed = (seed * 1103515245 + 12345) & 0x7fffffff
			var nz := float(seed) / 1073741824.0 - 1.0
			# rasp: noise riding on each pulse
			var burst := 1.0 - since * fire * 1.6
			var exc := x
			if burst > 0.0:
				exc += nz * rasp_k * burst
			# pops and crackles on lift-off and gear changes
			if crackle > 0.0:
				crackle -= 1.0
				if seed < pop_p:
					var sgn := 1.0 if i & 1 else -1.0
					exc += sgn * 5.0
					thump += sgn * 1.2
			var y1 := c1 * r1a - d1 * r1b + exc
			r1b = r1a
			r1a = y1
			var y2 := c2 * r2a - d2 * r2b + exc
			r2b = r2a
			r2a = y2
			thump += (x * 6.0 - thump) * 0.02
			var v := y1 * g1 + y2 * g2 + thump * sub
			if turbo > 0.0:
				var y3 := c3 * r3a - d3 * r3b + nz * 0.02
				r3b = r3a
				r3a = y3
				v += y3 * turbo * boost
			lp += (v - lp) * co
			var o := lp
			if cut > 0.0:
				cut -= 1.0
				o *= 0.2
			out[i] += o / (1.0 + absf(o)) * gain  # soft clip: grit when pushed
		_fire = fire
		_vol = vol
		_thr = thr
		_boost = boost
		_co = co
		_ph = ph
		_since = since
		_cyl = cyl
		_stretch = stretch
		_r1a = r1a
		_r1b = r1b
		_r2a = r2a
		_r2b = r2b
		_r3a = r3a
		_r3b = r3b
		_thump = thump
		_lp = lp
		_cut = cut
		_crackle = crackle
		_seed = seed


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


## A turbo's blow-off valve: a bright hiss that falls away.
func _blowoff() -> AudioStreamWAV:
	var n := int(RATE * 0.35)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var a := 0.0
	var b := 0.0
	for i in n:
		var t := float(i) / n
		var nz := rng.randf() * 2.0 - 1.0
		a += (nz - a) * (0.7 - 0.4 * t)
		b += (a - b) * 0.15
		var env := minf(1.0, t * 30.0) * pow(1.0 - t, 2.0)
		data.encode_s16(i * 2, int(clampf((a - b) * env * 1.6, -1.0, 1.0) * 32000))
	return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(RATE)
	w.stereo = false
	w.data = data
	return w
