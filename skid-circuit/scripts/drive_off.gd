class_name DriveOff
extends Node
## The car leaves the menu in a whoosh (Guillaume, 2026-12-24: "Only the car rotating, then the car leaving
## the screen in a whoosh to choose the circuit"): it shoots straight off the way its nose points, with no roll
## back first and no turn on the way ("Without rolling back"), and `done` fires once it is gone. Game._press runs it on the way to a circuit or a race.

signal done

const TIME_S := 0.36

var car: Control  # what moves: it draws the car
var dir := Vector2.RIGHT  # the way its nose points
var reach := 1000.0  # how far until it is off the screen
var _from := Vector2.ZERO
var _t := 0.0


func _ready() -> void:
	_from = car.position


func _process(dt: float) -> void:
	_t = minf(_t + minf(dt, 1.0 / 30.0), TIME_S)
	if is_instance_valid(car):
		car.position = _from + dir * reach * pow(_t / TIME_S, 1.8)
	if _t >= TIME_S:
		set_process(false)
		done.emit()
