class_name Walker
extends Node3D
## Someone who walks in the factory: a wooden peg that hops along a path.

const SIZE := .62
var speed := 6.0
var facing := 0.0              # where to look once arrived
var hold: Node3D               # what is on the tray
var happy := 0.0
var _peg: Node3D
var _path := []
var _then: Callable
var _step := 0.0
var _driven := false
var _tray: Node3D
var _eyes := []
var _blink := randf() * 3


func _init(looks: Array) -> void:
	_peg = Stage.peg(looks)
	_eyes = _peg.get_meta("eyes")
	_peg.scale = Vector3.ONE * SIZE
	_peg.position.y = .49
	add_child(_peg)


func add_tray() -> void:
	_tray = Looks.node(Factory.round_box(Vector3(1.3, .08, .85), .04), Looks.plain(Color.WHITE, .4), Vector3(0, .75, .88), true)
	_peg.add_child(_tray)


func carry(o: Node3D) -> void:
	if hold:
		hold.queue_free()
	hold = o
	if o:
		o.position += Vector3(0, .04, 0)
		_tray.add_child(o)


func go(path: Array, look_to: float, then := Callable()) -> void:
	_path = path
	facing = look_to
	_then = then


## Pushed by the joystick: by is the direction, as long as the push (0 to 1).
func drive(by: Vector3, dt: float) -> void:
	position = Factory.inside(position + by * speed * dt)
	facing = atan2(by.x, by.z)
	_step += dt * 13 * maxf(.5, by.length())
	_driven = true


func walking() -> bool:
	return not _path.is_empty()


func update(dt: float) -> void:
	happy = maxf(0, happy - dt)
	var turn := facing
	if _path:
		var left := speed * dt
		while _path and left > 0:
			var by: Vector3 = _path[0] - position
			var d := by.length()
			if d > .001:
				turn = atan2(by.x, by.z)
			if d <= left:
				position = _path.pop_front()
				left -= d
			else:
				position += by / d * left
				left = 0
		_step += dt * 13
		if _path.is_empty() and _then.is_valid():
			var f := _then
			_then = Callable()
			f.call()
	elif not _driven:
		_step = 0
	_driven = false
	rotation.y = lerp_angle(rotation.y, turn, minf(1, dt * 14))
	var hop := absf(sin(_step)) * .16
	if happy > 0:
		hop = absf(sin(happy * 10)) * .5
	_peg.position.y = .49 + hop
	_peg.rotation.z = sin(_step) * .07
	_blink += dt
	for e in _eyes:
		e.scale.y = .35 if happy > 0 else .15 if fmod(_blink, 3.4) < .12 else 1.3
