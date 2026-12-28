class_name Table
extends Node3D
## The board: choose the skin, roll it, fill it, pleat it.

signal said(what: String)
signal pleated(i: int)
signal moved_on                # to the next stage

var stage := "skin"            # skin, roll, fill, fold, deco (closed: the game takes it away)
var type := "dum"
var skin = null
var dough: Dough
var fill = null                # a slime of the reserve
var amount := 0.0
var sq: Squishy                # once closed
var done := 0                  # pleats made
var _dots := []
var _want := PackedFloat32Array()
var _blob: Node3D
var _soft: Soft
var _now := 0.0


func _init() -> void:
	position = Vector3(0, .12, 0)
	add_child(Looks.node(Stage._cylinder(2.0, 2.0, .12), Looks.plain(Color("d99f5c"), .7), Vector3(0, -.06, 0), true))


func set_skin(color, clear: bool) -> void:
	skin = {"color": color, "clear": clear}
	if dough:
		dough.dress(skin)
	else:
		dough = Dough.new(type, skin)
		add_child(dough)
		stage = "roll"
	said.emit("plop")


func set_type(t: String) -> void:
	if t == type:
		return
	type = t
	said.emit("tap")
	if dough:
		var r := dough.roll
		dough.queue_free()
		dough = Dough.new(type, skin)
		dough.roll = r
		dough.apply()
		add_child(dough)


func rolling(d: float) -> void:
	if dough.roll >= 1:
		return
	dough.roll = minf(1, dough.roll + d)
	dough.apply()
	if dough.roll == 1:
		stage = "fill"
		said.emit("good")
		moved_on.emit()


func set_fill(f: Dictionary) -> void:
	fill = f
	if _blob:
		_blob.queue_free()
	_soft = Soft.new(Shapes.FLOOR.bowl)
	_blob = Node3D.new()
	_blob.add_child(Looks.node(Shapes.mesh("bowl"), Looks.slime(_soft, f.base, Color(Looks.RAW[f.base]), Looks.mixed_color(f.base, f.color), f.mix)))
	for k in Looks.COUNT:
		if f[k]:
			var o := Looks.bits(_soft, k)
			Looks.scatter(o, "bowl")
			_blob.add_child(o)
	add_child(_blob)
	_size(0)


func _size(closed: float) -> void:
	var s := maxf(.01, (.55 if type == "mini" else .8) * pow(amount / Rules.FILL, 1 / 3.0))
	_blob.visible = amount > .01
	_blob.scale = Vector3(s * (1 - closed * .25), s * (1 - closed * .2), s * (1 - closed * .35))
	_blob.position.y = .05 + .44 * s


func pour(dt: float) -> void:
	if fill == null:
		return
	amount = minf(1.1, amount + dt * .42)
	_size(0)
	_soft.shake(randf() * .2)


func start_fold() -> void:
	stage = "fold"
	_want.resize(dough.n)
	var m := Looks.plain(Color("ef4d7f"), .3)
	for i in dough.n:
		var a := dough.angle(i)
		var d := Looks.node(Looks.sphere(.13, 20, 12), m, Vector3(cos(a) * dough.reach * 1.02, .16, sin(a) * dough.reach * 1.02))
		add_child(d)
		_dots.append(d)
	moved_on.emit()


## The finger passes over the board, at p in the world.
func fold_at(p: Vector3) -> void:
	for i in _dots.size():
		var d: Node3D = _dots[i]
		if d.visible and Vector2(p.x - position.x - d.position.x, p.z - d.position.z).length() < .42:
			d.visible = false
			_want[i] = 1
			pleated.emit(done)
			done += 1


func _close() -> void:
	var f: Dictionary = fill.duplicate()
	f.erase("portions")
	sq = Squishy.new({"type": type, "fill": f, "skin": skin, "strass": [], "charm": null, "wax": false, "q": {"mix": f.mix, "kept": f.get("kept", false), "fill": amount}})
	sq.position.y = sq.lift
	dough.queue_free()
	_blob.queue_free()
	for d in _dots:
		d.queue_free()
	_dots = []
	add_child(sq)
	sq.soft.bounce(3.5)
	stage = "deco"
	moved_on.emit()


func update(dt: float) -> void:
	_now += dt
	if _soft and stage != "deco":
		_soft.update(dt)
	if sq:
		sq.update(dt)
	if stage != "fold":
		return
	var moving := false
	var all := true
	var sum := 0.0
	for i in dough.n:
		if dough.shut[i] < _want[i]:
			dough.shut[i] = minf(1, dough.shut[i] + dt * 4.5)
			moving = true
		all = all and dough.shut[i] >= 1
		sum += dough.shut[i]
		_dots[i].scale = Vector3.ONE * (1 + .18 * sin(_now * 7 - i * .8))
	if moving:
		dough.apply()
		_size(sum / dough.n)
	if all:
		_close()


## Gives the finished dumpling away.
func take() -> Squishy:
	var s := sq
	sq = null
	remove_child(s)
	return s
