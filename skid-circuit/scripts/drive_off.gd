class_name DriveOff
extends Node
## The car leaves the menu in a whoosh (Guillaume, 2026-12-24: "Only the car rotating, then the car leaving
## the screen in a whoosh to choose the circuit"): it squats back a touch, then shoots off the way its nose
## points, and `done` fires once it is gone. Game._press runs it on the way to a circuit or a race.

signal done

const TIME_S := 0.42
const SQUAT := 0.22  # the share of the time spent leaning back
const BACK := 14.0  # how far it leans back

var car: Control  # what moves: it draws the car
var dir := Vector2.RIGHT  # the way its nose points
var reach := 1000.0  # how far until it is off the screen
var _from := Vector2.ZERO
var _t := 0.0


func _ready() -> void:
	_from = car.position


## How far along the car is at `u` (0..1).
func _at(u: float) -> float:
	if u < SQUAT:
		return -BACK * sin(u / SQUAT * PI / 2.0)
	var v := (u - SQUAT) / (1.0 - SQUAT)
	return lerpf(-BACK, reach, v * v)


func _process(dt: float) -> void:
	_t = minf(_t + minf(dt, 1.0 / 30.0), TIME_S)
	if is_instance_valid(car):
		car.position = _from + dir * _at(_t / TIME_S)
	if _t >= TIME_S:
		set_process(false)
		done.emit()
