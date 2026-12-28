class_name Squishy
extends Node3D
## A finished squishy, built from its spec (see rules.gd).

const PLACES := [[-.75, .55], [-.45, .8], [-.12, .9], [.2, .88], [.52, .76], [.8, .5], [0, .6]]

var spec: Dictionary
var kind := ""
var soft: Soft
var lift := 0.0           # height of its centre when it stands on something
var spin := 0.0
var shards := []          # wax: [node, centre, speed or null, turn, loose]
var wax_on := false
var paint: Paint          # a face drawn by the player, instead of the usual one
var _gems: MultiMeshInstance3D
var _charm: MultiMeshInstance3D


func _init(s: Dictionary) -> void:
	spec = s
	kind = "jar" if spec.type == "pot" else spec.type
	soft = Soft.new(Shapes.FLOOR[kind])
	soft.sink = 4.2
	var f: Dictionary = spec.fill
	var raw := Color(Looks.RAW[f.base])
	var col := Looks.mixed_color(f.base, f.color)
	var mixed: float = f.get("mix", 1.0)
	if kind == "jar":
		_body(1, Looks.slime(soft, f.base, raw, col, mixed), true)
		_stuff(.97 if f.base == "clear" else 1.0)
		var tube := CylinderMesh.new()
		tube.top_radius = 1.04
		tube.bottom_radius = 1.0
		tube.height = 1.72
		tube.radial_segments = 48
		tube.cap_top = false
		tube.cap_bottom = false
		var glass := Looks.plain(Color.WHITE, .03, .16)
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		glass.render_priority = 3
		add_child(Looks.node(tube, glass, Vector3(0, .06, 0)))
		var rim := Looks.node(Looks.arc(1.04, .05), Looks.plain(Color("ffe45c"), .3), Vector3(0, .92, 0))
		rim.rotation.x = PI / 2
		add_child(rim)
		lift = .8
		return
	var see: bool = spec.skin.clear
	var foam: bool = f.base == "foam"
	if foam:
		soft.rise = 2.4
	if see:
		_body(.87, Looks.slime(soft, f.base, raw, col, mixed), false)
		_stuff(.93)
	var skin := ShaderMaterial.new()
	var c: Color = Color.WHITE if see else Rules.color(spec.skin.color).lerp(Color.WHITE, .22)
	skin.shader = preload("res://shaders/body_clear.gdshader") if see else preload("res://shaders/body.gdshader")
	skin.render_priority = 2 if see else 0
	for p in {"color_a": c, "color_b": c, "rough": .1 if see else .92 if foam else .5, "alpha": .2}:
		skin.set_shader_parameter(p, {"color_a": c, "color_b": c, "rough": .1 if see else .92 if foam else .5, "alpha": .2}[p])
	_body(1, soft.add(skin), true)
	if spec.get("paint") is Array:
		paint = Paint.new(spec.paint)
		skin.set_shader_parameter("paint", paint.texture)
	else:
		Looks.face(soft, kind, self)
	var size := .78 if kind == "mini" else 1.0
	scale = Vector3.ONE * size
	lift = -Shapes.FLOOR[kind] * size
	if not (spec.strass is Array):
		var n := int(spec.strass)
		spec.strass = []
		for i in n:
			var d := Vector3(PLACES[i][0], PLACES[i][1], .75).normalized()
			spec.strass.append([d.x, d.y, d.z])
	_show_gems()
	if spec.get("charm"):
		var d: Array = spec.charm.at
		set_charm(spec.charm.kind, Vector3(d[0], d[1], d[2]))
	if spec.wax and not spec.get("cracked", false):
		add_wax()


func _body(k: float, m: ShaderMaterial, shadow: bool) -> void:
	# a smaller body keeps the full-size surface for the dents: only the node is scaled
	var o := Looks.node(Shapes.mesh(kind), m, Vector3.ZERO, shadow)
	o.scale = Vector3.ONE * k
	add_child(o)


func _stuff(k: float) -> void:
	for b in Looks.COUNT:
		if spec.fill[b]:
			var o := Looks.bits(soft, b)
			Looks.scatter(o, kind, k)
			add_child(o)


func _show_gems() -> void:
	if _gems:
		_gems.queue_free()
		soft.mats.erase(_gems.material_override)
		_gems = null
	if spec.strass.is_empty():
		return
	_gems = Looks.gems(soft, spec.strass.size())
	for i in spec.strass.size():
		var d: Array = spec.strass[i]
		Looks.place(_gems, i, Shapes.point(kind, Vector3(d[0], d[1], d[2]).normalized()))
	add_child(_gems)


func add_gem(d: Vector3) -> void:
	spec.strass.append([snappedf(d.x, .001), snappedf(d.y, .001), snappedf(d.z, .001)])
	_show_gems()


func set_charm(k: String, d: Vector3) -> void:
	if _charm:
		_charm.queue_free()
		soft.mats.erase(_charm.material_override)
		_charm = null
	spec.charm = {"kind": k, "at": [snappedf(d.x, .001), snappedf(d.y, .001), snappedf(d.z, .001)]} if k else null
	if k:
		_charm = Looks.charm(soft, k)
		Looks.place(_charm, 0, Shapes.point(kind, d.normalized()))
		add_child(_charm)


func clear_gems() -> void:
	set_charm("", Vector3.UP)
	spec.strass = []
	_show_gems()


func add_wax() -> void:
	var c: Color = Looks.mixed_color(spec.fill.base, spec.fill.color) if spec.skin.clear else Rules.color(spec.skin.color)
	var m := Looks.plain(c.lerp(Color.WHITE, .62), .22, .74)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 4
	for s in Shapes.wax(kind):
		var o := Looks.node(s[1], m, s[0])
		add_child(o)
		shards.append([o, s[0], null, Vector3.ZERO, false])
	wax_on = true
	spec.wax = true
	spec.cracked = false


func remove_wax() -> void:
	for s in shards:
		s[0].queue_free()
	shards = []
	wax_on = false
	spec.wax = false


## Breaks the wax around a point; returns how many pieces came off.
func crack(p: Vector3, r: float) -> int:
	var n := 0
	var left := false
	for s in shards:
		if s[2] != null:
			continue
		var d: float = s[1].distance_to(p)
		if d < r:
			s[2] = s[1].normalized() * randf_range(1.6, 3.4) + Vector3(randf() - .5, randf_range(1.6, 3.2), randf() * .8)
			s[3] = Vector3(randf() - .5, randf() - .5, randf() - .5) * 14
			n += 1
			continue
		left = true
		if d < r + .5 and not s[4]:
			s[4] = true
			s[0].position *= 1.015
			s[0].rotation = Vector3(randf() - .5, randf() - .5, randf() - .5) * .06
	if wax_on and not left:
		wax_on = false
		spec.cracked = true
	return n


func update(dt: float) -> void:
	soft.update(dt)
	rotation.y += (spin - rotation.y) * minf(1, dt * 10)
	for s in shards.duplicate():
		if s[2] == null:
			continue
		s[2] = s[2] + Vector3(0, -9 * dt, 0)
		s[0].position += s[2] * dt
		s[0].rotation += s[3] * dt
		if s[0].position.y < -4:
			s[0].queue_free()
			shards.erase(s)


## Where a ray of the world touches it, in its own space.
func touch(from: Vector3, along: Vector3) -> Dictionary:
	var inv := global_transform.affine_inverse()
	return Shapes.hit(kind, inv * from, (inv.basis * along).normalized())
