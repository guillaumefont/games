class_name Feel
extends RefCounted
## The feel of a squishy through the phone's motor. While a finger works on it, the motor beats: fast and
## strong as the dent sinks or the finger slides, then slower and softer while the squishy rises back.
##
## A phone's motor needs some 30 ms and half its strength before a hand notices anything, and each new
## vibration cuts the one before. So beats are never weaker than FLOOR nor closer than their own length,
## and the material is told by their rhythm, which phones without a strength setting play as well.

const FLOOR := .5
const REST := .1             # a dent this shallow is no longer felt
var log_to = null            # tests: an Array that receives [milliseconds, strength]
var _wait := 0.0             # until the next beat, seconds
var _was := 0.0
var _slide := 0.0


## One knock (a finger lands, a pleat, a crack in the wax).
func tap(ms := 35, force := .8) -> void:
	_buzz(ms, force)
	_wait = ms / 1000.0 + .02


func slide(points: float) -> void:
	_slide += points


## Every frame, with the depth of the dent under the finger and whether it is still held.
func follow(depth: float, held: bool, dt: float) -> void:
	_wait -= dt
	var speed := (depth - _was) / maxf(dt, .001)
	_was = depth
	if _wait > 0:
		return
	if held:
		# sinking, or dragging the gel along; a finger that rests feels nothing
		var f := clampf(maxf(speed * .3, _slide / 25), 0, 1)
		_slide = 0
		if f > .08:
			_beat(40, f, .025)
	elif depth > REST:
		_beat(35, depth, lerpf(.16, .04, clampf(depth * 1.6, 0, 1)))


func _beat(ms: int, f: float, gap: float) -> void:
	_buzz(ms, lerpf(FLOOR, 1, f))
	_wait = ms / 1000.0 + gap


func _buzz(ms: int, force: float) -> void:
	if log_to != null:
		log_to.append([ms, force])
	Input.vibrate_handheld(ms, clampf(force, FLOOR, 1))
