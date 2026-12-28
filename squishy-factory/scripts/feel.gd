class_name Feel
extends RefCounted
## The feel of a squishy through the phone's motor. It is worked out from the simulated squishy, never from how
## hard the finger presses the screen: small ticks while it gives way under the finger, that swell and fade
## smoothly and calm down as it gets compact (Guillaume, 2026-12-28: "plus il est compact, moins il vibre").
## Nothing once the finger has left: he does not want to feel it taking its shape again.
##
## Android decides by the kind of vibration: one that is not marked, like Input.vibrate_handheld's, counts as
## touch feedback, which is switched off on his phone. So the motor is reached directly and told this is a game.

const STEP := .02              # a tick each time the dent has moved this far
const GAP := .03              # but never closer than this, seconds
const RUB := 26.0              # and one each time a finger has rubbed this far, points
const TICK := 7                # VibrationEffect.Composition.PRIMITIVE_TICK: finer than any plain vibration
const GAME := 19               # VibrationAttributes.USAGE_MEDIA, which games belong to
const GAME_AUDIO := 14         # AudioAttributes.USAGE_GAME, for older phones
var log_to = null              # tests: an Array that receives [milliseconds, strength]
var _wait := 0.0               # until the next piece, seconds
var _moved := 0.0
var _force := 0.0              # follows the squishy smoothly, 0 to 1
var _rubbed := 0.0
var _fine := false             # this motor knows PRIMITIVE_TICK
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
		_fine = sdk >= 30 and motor.callv("areAllPrimitivesSupported", [PackedInt32Array([TICK])]) == true


## One knock (a pleat, a crack in the wax, a bowl that is full).
func tap(ms := 30, force := .6) -> void:
	_buzz(ms, force)
	_wait = ms / 1000.0


## A finger that rubs, pulls or draws.
func slide(points: float) -> void:
	_rubbed += points
	if _rubbed > RUB and _wait <= 0:
		_rubbed = 0
		_tick(.3)


## Every frame.
func update(dt: float) -> void:
	_wait -= dt


## Every frame while slime runs out of the tap.
func hum() -> void:
	if _wait <= 0:
		_tick(.25)
		_wait = .09


## Every frame while a finger is on it, with the dent it makes.
func follow(soft: Soft, i: int, dt: float) -> void:
	var by := absf(soft.motion[i])
	var compact := clampf(absf(soft.depth[i]) / maxf(.05, soft.goal[i]), 0, 1)
	var fast := clampf(by / maxf(dt, .001) / (soft.sink * soft.goal[i] / exp(1)), 0, 1)   # 1: the fastest it sinks
	_force += (fast * (1 - .6 * compact) - _force) * (1 - exp(-dt * 9))
	_moved += by
	if _moved < STEP or _wait > 0 or _force < .03:
		return
	_moved = 0
	_tick(_force)


## A finger lands on it: from nothing.
func start() -> void:
	_force = 0
	_moved = 0


func _tick(force: float) -> void:
	_wait = GAP
	if log_to != null:
		log_to.append([0, force])
	if _fine:
		var all = _effects.callv("startComposition", [])
		if all:
			all.callv("addPrimitive", [TICK, clampf(force, .05, 1)])
			var effect = all.callv("compose", [])
			if effect:
				_motor.callv("vibrate", [effect, _mark])
				return
		_fine = false
	_send(16, force)


func _buzz(ms: int, force: float) -> void:
	force = clampf(force, 0, 1)
	if log_to != null:
		log_to.append([ms, force])
	_send(ms, force)


func _send(ms: int, force: float) -> void:
	if _motor:
		# the hand feels small differences better at the soft end
		var effect = _effects.callv("createOneShot", [ms, clampi(roundi(lerpf(6, 255, pow(force, 1.5))), 1, 255)])
		if effect:
			_motor.callv("vibrate", [effect, _mark])
			return
	Input.vibrate_handheld(ms, maxf(.05, force))
