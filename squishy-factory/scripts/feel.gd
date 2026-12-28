class_name Feel
extends RefCounted
## The feel of a squishy through the phone's motor. It is worked out from the simulated squishy, never from how
## hard the finger presses the screen: it swells while the squishy gives way under the finger and calms down as it gets
## compact (Guillaume, 2026-12-28: "plus il est compact, moins il vibre"). Nothing once the finger has left.
##
## How a dent sinks is known as soon as the finger lands, so the whole curve is given to the phone at once and played
## without a seam; it is cut when the finger leaves. Small pieces sent one by one, as before, always felt chopped.
## A finger that then moves adds pieces of its own.
##
## Android decides by the kind of vibration: one that is not marked, like Input.vibrate_handheld's, counts as
## touch feedback, which is switched off on his phone. So the motor is reached directly and told this is a game.

const KINDS := ["wave", "grain", "paste"]   # to compare: one smooth curve, tiny grains, an uneven thick paste
const BEAT := .02              # one step of a curve, seconds
const POINT := 4               # an envelope has a point every so many steps
const STEP := .02              # a grain each time the dent has moved this far
const GAP := .03               # but never closer than this, seconds
const PIECE := 90              # a piece while the finger moves, milliseconds, renewed before it ends
const RUB := 26.0              # and one each time a finger has rubbed this far, points
const TICK := 7                # VibrationEffect.Composition.PRIMITIVE_TICK: finer than any plain vibration
const LOW_TICK := 8            # PRIMITIVE_LOW_TICK: the same, deeper
const GAME := 19               # VibrationAttributes.USAGE_MEDIA, which games belong to
const GAME_AUDIO := 14         # AudioAttributes.USAGE_GAME, for older phones
var log_to = null              # tests: an Array that receives [what, milliseconds, strengths]
var kind := "wave"
var _curve := []               # what is felt of the dent if the finger stays put, a strength for each BEAT
var _t := 0.0                  # since it began
var _on := false               # something may still be playing for the finger
var _wait := 0.0               # until the next piece, seconds
var _moved := 0.0
var _force := 0.0              # follows the squishy smoothly, 0 to 1
var _rubbed := 0.0
var _grain := 0                # the finest primitive this motor knows, or 0
var _smooth := false           # it can play envelopes (Android 16 and a motor made for it)
var _sdk := 0
var _rng := RandomNumberGenerator.new()
var _motor = null              # android.os.Vibrator
var _effects = null            # android.os.VibrationEffect
var _mark = null               # "this is a game"


func _init() -> void:
	if OS.has_feature("android") and not OS.has_feature("web"):
		_find_motor()


func _find_motor() -> void:
	var runtime = Engine.get_singleton("AndroidRuntime")
	var version = JavaClassWrapper.wrap("android.os.Build$VERSION")
	if runtime == null or version == null:
		return
	var sdk := int(version.get("SDK_INT"))
	var motor = runtime.getApplicationContext().callv("getSystemService", ["vibrator"])
	if motor == null or sdk < 26:
		return
	# A phone whose own class shows its private `vibrate` hides the public one from Godot.
	var own: JavaClass = motor.get_java_class()
	if own.get_java_class_name() != "android.os.Vibrator" and own.has_java_method("vibrate"):
		return
	if sdk >= 33:
		_mark = JavaClassWrapper.wrap("android.os.VibrationAttributes").callv("createForUsage", [GAME])
	else:
		var b = JavaClassWrapper.wrap("android.media.AudioAttributes$Builder").callv("AudioAttributes$Builder", [])
		if b:
			b.callv("setUsage", [GAME_AUDIO])
			_mark = b.callv("build", [])
	_effects = JavaClassWrapper.wrap("android.os.VibrationEffect")
	if _effects and _mark:
		_motor = motor
		_sdk = sdk
		if sdk >= 31 and motor.callv("areAllPrimitivesSupported", [PackedInt32Array([LOW_TICK])]) == true:
			_grain = LOW_TICK
		elif sdk >= 30 and motor.callv("areAllPrimitivesSupported", [PackedInt32Array([TICK])]) == true:
			_grain = TICK
		_smooth = sdk >= 36 and motor.callv("areEnvelopeEffectsSupported", []) == true


## What this phone can do, for the comparison panel.
func report() -> String:
	if not OS.has_feature("android") or OS.has_feature("web"):
		return "À essayer sur le téléphone, dans l'application"
	if _motor == null:
		return "Ce téléphone ne laisse pas le jeu régler la vibration"
	return "Android %d  ·  courbe continue : %s  ·  grains fins : %s" % [_sdk, "oui" if _smooth else "non", "oui" if _grain else "non"]


## One knock (a pleat, a crack in the wax, a bowl that is full).
func tap(ms := 30, force := .6) -> void:
	_buzz(ms, force)
	_wait = ms / 1000.0
	_curve = []


## A finger that rubs, pulls or draws.
func slide(points: float) -> void:
	_rubbed += points
	if _rubbed > RUB and _wait <= 0:
		_rubbed = 0
		_tick(.3)


## Every frame.
func update(dt: float) -> void:
	_wait -= dt
	_t += dt


## Every frame while slime runs out of the tap.
func hum() -> void:
	if _wait <= 0:
		_tick(.25)
		_wait = .09


## How it feels when a dent sinks at `speed`. 1 at most.
static func _strength(soft: Soft, i: int, depth: float, speed: float) -> float:
	var compact := clampf(absf(depth) / maxf(.05, soft.goal[i]), 0, 1)
	var fast := clampf(speed / (soft.sink * soft.goal[i] / exp(1)), 0, 1)   # 1: the fastest it sinks
	return fast * (1 - .6 * compact)


## The strengths of a whole press, from now until the squishy is compact.
static func curve_of(soft: Soft, i: int) -> Array:
	var out := []
	var x: float = soft.depth[i]
	var v := 0.0
	var f := 0.0
	for k in 90:
		var gap: float = x - soft.goal[i]
		var u := (v + soft.sink * gap) * BEAT
		v = (v - soft.sink * u) * exp(-soft.sink * BEAT)
		x = soft.goal[i] + (gap + u) * exp(-soft.sink * BEAT)
		f += (_strength(soft, i, x, absf(v)) - f) * (1 - exp(-BEAT * 9))
		out.append(f)
		if k > 5 and f < .03:
			break
	return out


## A finger lands on it.
func start(soft: Soft, i: int) -> void:
	_force = 0
	_moved = 0
	_t = 0
	_on = true
	_curve = curve_of(soft, i)
	var played := _uneven(_curve) if kind == "paste" else _curve
	if log_to != null:
		log_to.append(["curve", played.size() * BEAT * 1000, played])
	if kind == "grain" and _grain:
		_play(_grains(played))
	elif kind == "wave" and _smooth:
		_play(_envelope(played))
	else:
		_play(_steps(played))


## Every frame while a finger is on it: what its moves add to the curve that is playing.
func follow(soft: Soft, i: int, dt: float) -> void:
	var by := absf(soft.motion[i])
	_force += (_strength(soft, i, soft.depth[i], by / maxf(dt, .001)) - _force) * (1 - exp(-dt * 9))
	_moved += by
	var k := int(_t / BEAT)
	var playing: float = _curve[k] if k < _curve.size() else 0.0
	if _wait > 0 or _force < playing + .08:
		return
	_curve = []   # the moves have taken over
	_on = true
	if kind == "grain":
		if _moved >= STEP:
			_moved = 0
			_tick(_force)
		return
	_buzz(PIECE, _force * (_rng.randf_range(.45, 1) if kind == "paste" else 1.0))
	_wait = PIECE / 1000.0 - .03


## The finger has left: silence at once.
func stop() -> void:
	if not _on:
		return
	_on = false
	_curve = []
	if log_to != null:
		log_to.append(["stop", 0, []])
	if _motor:   # a new effect takes the place of the one that plays; this one cannot be felt
		_play(_effects.callv("createOneShot", [1, 1]))


## Thick slime: it gives way by small slips.
func _uneven(curve: Array) -> Array:
	var out := []
	var a := 1.0
	var b := .5
	for k in curve.size():
		if k % 4 == 0:
			a = b
			b = _rng.randf_range(.3, 1) if b > .7 else _rng.randf_range(.75, 1)
		out.append(curve[k] * lerpf(a, b, (k % 4) / 4.0))
	return out


## The motor's 1 to 255: the hand feels small differences better at the soft end.
static func _amplitude(force: float) -> int:
	return clampi(roundi(lerpf(6, 255, pow(clampf(force, 0, 1), 1.5))), 1, 255)


func _steps(curve: Array):
	var times := PackedInt64Array()
	var forces := PackedInt32Array()
	for f in curve:
		times.append(int(BEAT * 1000))
		forces.append(_amplitude(f))
	return _effects.callv("createWaveform", [times, forces, -1]) if _motor else null


## Points joined by slopes; deep, a little brighter when it moves fast. It must end at 0.
func _envelope(curve: Array):
	var b = JavaClassWrapper.wrap("android.os.VibrationEffect$BasicEnvelopeBuilder").callv("VibrationEffect$BasicEnvelopeBuilder", [])
	if b == null:
		return _steps(curve)
	b.callv("setInitialSharpness", [.1])
	for k in range(POINT - 1, curve.size(), POINT):
		b.callv("addControlPoint", [clampf(curve[k], .02, 1), .1 + .3 * curve[k], int(POINT * BEAT * 1000)])
	b.callv("addControlPoint", [0.0, .1, int(POINT * BEAT * 1000)])
	var effect = b.callv("build", [])
	return effect if effect else _steps(curve)


## Grains close together when it is felt most, further apart when it calms down.
func _grains(curve: Array):
	var all = _effects.callv("startComposition", [])
	var due := 0.0
	var since := 0
	for f in curve:
		due += BEAT / lerpf(.09, GAP, clampf(f * 1.4, 0, 1))
		since += int(BEAT * 1000)
		if due >= 1:
			due -= 1
			all.callv("addPrimitive", [_grain, clampf(f, .05, 1), maxi(0, since - 12)])   # a grain lasts about 12 ms
			since = 0
	var effect = all.callv("compose", [])
	return effect if effect else _steps(curve)


func _play(effect) -> void:
	if _motor and effect:
		_motor.callv("vibrate", [effect, _mark])


func _tick(force: float) -> void:
	_wait = GAP
	if log_to != null:
		log_to.append(["tick", 0, [force]])
	if _grain:
		var all = _effects.callv("startComposition", [])
		all.callv("addPrimitive", [_grain, clampf(force, .05, 1)])
		_play(all.callv("compose", []))
	else:
		_send(16, force)


func _buzz(ms: int, force: float) -> void:
	force = clampf(force, 0, 1)
	if log_to != null:
		log_to.append(["buzz", ms, [force]])
	_send(ms, force)


func _send(ms: int, force: float) -> void:
	if _motor:
		var effect = _effects.callv("createOneShot", [ms, _amplitude(force)])
		if effect:
			_motor.callv("vibrate", [effect, _mark])
			return
	Input.vibrate_handheld(ms, maxf(.05, force))
