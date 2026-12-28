class_name Feel
extends RefCounted
## The feel of a squishy through the phone's motor. While a finger works on it, the motor follows the
## material: how fast the dent sinks, how deep it is, how much the finger slides, then a wave that fades
## while it rises back. Many small vibrations a second, each with its own strength.
##
## Phones whose motor has no strength setting, and browsers, get shorter or longer pulses instead.

const STEP := .04
var strength := 0.0          # what the motor plays now, 0 to 1 (also read by the tests)
var log_to = null            # tests: an Array that receives [milliseconds, strength]
var _t := 0.0
var _was := 0.0
var _slide := 0.0
var _phase := 0.0
var _fine := false


func _init() -> void:
	_fine = _has_strength()


static func _has_strength() -> bool:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return false
	var app = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	var motor = app.getSystemService("vibrator") if app else null
	return motor != null and motor.hasAmplitudeControl()


## One short knock (a pleat, a crack in the wax).
func tap(ms: int, force := .6) -> void:
	_buzz(ms, force)
	_t = ms / 1000.0


func slide(points: float) -> void:
	_slide += points


## Every frame, with the depth of the dent under the finger and whether it is still held.
func follow(depth: float, held: bool, dt: float) -> void:
	_t -= dt
	if _t > 0:
		return
	var span := STEP - _t
	_t = STEP
	var speed := (depth - _was) / span
	_was = depth
	var f := 0.0
	if held:
		# sinking: resistance grows with depth; sliding: the gel drags along
		f = clampf(speed * .16, 0, .5) * (.35 + depth) + minf(_slide / 40, 1) * (.08 + .35 * depth)
	elif depth > .02:
		# rising back: a slow wave that fades
		_phase += span * TAU * 5
		f = depth * .55 * (.55 + .45 * sin(_phase))
	_slide = 0
	strength = clampf(f, 0, 1)
	if strength > .03:
		_buzz(int(STEP * 1000) + 12 if _fine else int(5 + strength * 34), strength)


func _buzz(ms: int, force: float) -> void:
	if log_to != null:
		log_to.append([ms, force])
	Input.vibrate_handheld(ms, clampf(force, .02, 1))
