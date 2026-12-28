class_name Mould
extends Node3D
## The moulding bench: choose a mould and a colour, pour the foam up to the line, let it rise in the heat, then
## pull the mould off.

signal said(what: String)
signal moved_on                # to the next stage
signal out(spec: Dictionary)   # the squishy is free

const HEAT := 7.0             # seconds in the oven: time to work on something else
const PULL := 1.5              # how far the finger pulls the mould off
const SHELL := 1.13
var stage := "pick"            # pick, fill, heat, pull
var type := "cat"
var color = null
var amount := 0.0
var heat := 0.0
var pulled := 0.0
var _shell: Node3D
var _foam: MeshInstance3D
var _thread: MeshInstance3D
var _glow := OmniLight3D.new()
var _steam := []
var _now := 0.0


func _init(t := "cat") -> void:
	type = t
	position = Vector3(0, .3, 0)
	add_child(Looks.node(Stage._cylinder(1.7, 1.85, .3), Looks.plain(Color("c9b2f0"), .45), Vector3(0, -.15, 0), true))
	_glow.light_color = Color("ff9340")
	_glow.light_energy = 0
	_glow.omni_range = 5
	_glow.position = Vector3(0, 1.2, 1.6)
	add_child(_glow)
	_thread = Looks.node(Stage._cylinder(1.3, .85, 1, 20), null)
	_thread.visible = false
	add_child(_thread)
	for i in 4:
		var s := Looks.node(Looks.sphere(1, 18, 12), Looks.plain(Color.WHITE, .9, .5))
		s.visible = false
		add_child(s)
		_steam.append(s)
	_build()


func _low() -> float:
	return Shapes.FLOOR[type]


func _build() -> void:
	for x in [_shell, _foam]:
		if x:
			x.queue_free()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/foam.gdshader")
	_foam = Looks.node(Shapes.mesh(type), m, Vector3(0, -_low() + .03, 0))
	add_child(_foam)
	_shell = Node3D.new()
	_shell.position.y = -_low()
	var clear := Looks.plain(Color("f2ffff"), .08, .2)
	clear.render_priority = 2
	clear.rim_enabled = true
	clear.rim = .8
	var skin := Looks.node(Shapes.mesh(type), clear, Vector3.ZERO, true)
	skin.scale = Vector3.ONE * SHELL
	_shell.add_child(skin)
	var neck := Looks.node(Looks.arc(.3, .07), Looks.plain(Color("12bdb5"), .3), Vector3(0, Shapes.point(type, Vector3.UP).y * SHELL, 0))
	neck.rotation.x = PI / 2
	_shell.add_child(neck)
	add_child(_shell)
	_show()


func _show() -> void:
	var top := Shapes.point(type, Vector3.UP).y
	if type == "cat":
		top += .2   # the ears
	var m: ShaderMaterial = _foam.material_override
	# foam rises by itself in the heat
	var k := clampf(amount / Rules.FILL * .72, 0, 1)
	k = lerpf(k, 1.1, smoothstep(0.0, .8, heat / HEAT))
	m.set_shader_parameter("level", lerpf(_low(), top, k))
	m.set_shader_parameter("now", _now if stage == "fill" else 0.0)
	_foam.visible = amount > .01
	if color:
		m.set_shader_parameter("color", Rules.color(color).lerp(Color.WHITE, .22))


func set_type(t: String) -> void:
	if t == type or amount > 0:
		return
	type = t
	said.emit("tap")
	_build()


func set_color(c: String) -> void:
	color = c
	if stage == "pick":
		stage = "fill"
		moved_on.emit()
	_show()
	said.emit("tap")


func pour(dt: float) -> void:
	amount = minf(1.1, amount + dt * .42)
	_show()


func start_heat() -> void:
	stage = "heat"
	said.emit("pour")
	moved_on.emit()


## The finger pulls by d.
func pull(d: float) -> void:
	if stage != "pull":
		return
	pulled = minf(1, pulled + d / PULL)
	if pulled == 1:
		stage = "done"
		_shell.visible = false
		_foam.visible = false
		said.emit("pop")
		out.emit({"type": type, "fill": {"base": "foam", "color": color, "glitter": false, "beads": false}, "skin": {"color": color, "clear": false},
			"strass": [], "charm": null, "wax": false, "paint": [], "q": {"fill": amount}})


func update(dt: float, pouring: bool) -> void:
	_now += dt
	_thread.visible = pouring and stage == "fill"
	if _thread.visible:
		var low := .2 + amount * .8
		_thread.material_override = Looks.plain(Rules.color(color).lerp(Color.WHITE, .3), .8)
		_thread.scale = Vector3(.13 + .015 * sin(_now * 17), 5 - low, .13)
		_thread.position = Vector3(0, (5 + low) / 2, 0)
		_show()
	if stage == "heat":
		heat += dt
		_show()
		_shell.rotation.z = sin(_now * 26) * .012
		if heat >= HEAT:
			stage = "pull"
			said.emit("good")
			moved_on.emit()
	_glow.light_energy = move_toward(_glow.light_energy, 2.2 if stage == "heat" else 0.0, dt * 4)
	for i in _steam.size():
		var u := fmod(_now * .7 + i * .25, 1.0)
		_steam[i].visible = stage == "heat"
		_steam[i].position = Vector3((i - 1.5) * .45, 1.5 + u * 1.5, -.2)
		_steam[i].scale = Vector3.ONE * (.08 + .2 * u) * (1 - u * u)
	if stage == "pull":
		# the soft mould stretches, then lets go
		_shell.scale = Vector3(1 - .16 * pulled, 1 + .5 * pulled, 1 - .16 * pulled)
		_shell.position.y = -_low() + .55 * pulled * pulled
