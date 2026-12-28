class_name Shop
extends Node3D
## The customers: they come in, leaf through the catalogue, then order at the counter. In casual mode they
## only look around.

signal ordered(order: Dictionary)
signal entered

const DOOR := Vector3(0, 0, 11.9)
const LINE := Vector3(1.9, 0, 10.0)       # waiting for the catalogue
const BOOK := Vector3(4.1, 0, 10.0)
const SPOTS := [Vector3(-2.6, 0, 9.2), Vector3(-.95, 0, 9.2), Vector3(.7, 0, 9.2)]
const READ := 2.3

var folk := []                 # {w: walker, look, order, at: "line" | "book" | "spot" | "out", t, spot}
var queue := []
var casual := false
var _next := 0                 # who comes next
var _gap := 0.0


func open(orders: Array, first: int, browse := false) -> void:
	for f in folk:
		f.w.queue_free()
	folk = []
	queue = orders
	casual = browse
	_next = first
	_gap = 0


## Customers in the shop who were not served yet.
func inside() -> int:
	return folk.filter(func(f): return f.at != "out").size()


func _enter(order) -> void:
	var w := Walker.new(Stage.FOLK[_next % Stage.FOLK.size()])
	w.position = DOOR
	w.rotation.y = PI
	w.speed = 5.0
	add_child(w)
	var f := {"w": w, "look": _next, "order": order, "at": "line", "t": 0.0, "spot": -1}
	_next += 1
	folk.append(f)
	w.go([Vector3(0, 0, 10.6), LINE], PI / 2)
	entered.emit()


func _leaf(f: Dictionary) -> void:
	f.at = "walk"
	f.w.go([BOOK], PI, func():
		f.at = "book"
		f.t = 0.0)


func _to_counter(f: Dictionary) -> void:
	var taken := folk.map(func(x): return x.spot)
	for i in SPOTS.size():
		if f.spot < 0 and i not in taken:
			f.spot = i
	f.at = "walk"
	f.w.go([SPOTS[maxi(0, f.spot)]], PI, func():
		f.at = "spot"
		ordered.emit(f.order))


func _out(f: Dictionary) -> void:
	f.at = "out"
	f.spot = -1
	f.w.go([Vector3(0, 0, 10.7), DOOR + Vector3(0, 0, 2.4)], 0, func():
		folk.erase(f)
		f.w.queue_free())


func who(order) -> Dictionary:
	for f in folk:
		if is_same(f.order, order):
			return f
	return {}


## The customer of this order has their squishy.
func served(order) -> void:
	var f := who(order)
	if f:
		f.w.happy = 1.3
		_out(f)


## Whoever turns the pages now, or {}.
func reader() -> Dictionary:
	for f in folk:
		if f.at == "book":
			return f
	return {}


func update(dt: float) -> void:
	_gap -= dt
	if _gap <= 0 and inside() < (2 if casual else 3) and (casual or queue):
		_enter(null if casual else queue.pop_front())
		_gap = 5.0 if casual else 1.6
	var free := not folk.any(func(f): return f.at == "book" or (f.at == "walk" and f.spot < 0))
	for f in folk.duplicate():
		f.w.update(dt)
		f.t += dt
		if f.at == "line" and free and (not f.w.walking() or folk.size() == 1):
			free = false
			_leaf(f)
		elif f.at == "book" and f.t > (6.0 if casual else READ):
			if casual:
				_out(f)
			else:
				_to_counter(f)
