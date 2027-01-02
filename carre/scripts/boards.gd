class_name Boards
extends Node3D
## By the queue of every lift: the piste map, big enough to stand round, and beside it which runs leave from the top, with a lamp
## each: green, or amber while a groomer is on it (Guillaume, 2026-12-30: "Ok for life around the lifts and grooming").

const FRAME := Color("6b4a31")
const PANEL := 2.7                    # m, the map's sides
const LIST := 2.3                     # and the width of the list
const OPEN := Color("46c96b")
const BUSY := Color("ffb02e")
const SHUT := Color("d8342c")

var lamps := {}                       # run -> [its lamps]
var places := {}                      # lift -> Transform3D of its board
var _step := -1
var _was := {}


func setup(m: Mountain, resort: Resort, queues: Queues, posts: Array) -> void:
	var im := Image.new()
	im.load_webp_from_buffer(FileAccess.get_file_as_bytes(Mountain.DIR + "board.bin"))
	im.generate_mipmaps()
	var map := StandardMaterial3D.new()
	map.albedo_texture = ImageTexture.create_from_image(im)
	map.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	map.roughness = 0.6
	map.emission_enabled = true              # printed, and read in the shade too
	map.emission_texture = map.albedo_texture
	map.emission_energy_multiplier = 0.22
	var sheet := QuadMesh.new()
	sheet.size = Vector2(PANEL, PANEL)
	for l in resort.lifts:
		var runs := from_top(m, l)
		if runs.is_empty():
			for p: Array in posts:
				if Vector2(p[2].x - l.top.x, p[2].z - l.top.z).length() < 75.0 and runs.all(func(r: Array) -> bool: return r[0] != p[0]):
					runs.append([p[0], p[1]])
		if runs.is_empty() and Tops.PLACES.has(l.name):
			runs.append([Tops.PLACES[l.name], Challenges.COLORS["gold"]])
		var t: Variant = _room(m, l, queues)
		if t == null:
			continue
		places[l.name] = t
		_board(t, l, runs.slice(0, 6), sheet, map)
		for s: float in [-2.6, 0.0, 2.6]:
			var q: Vector3 = t * Vector3(s, 0, 0)
			m.block(q.x, q.z, 1000.7)
		var n := places.size()
		for i in 1 + n % 3:                      # somebody is always wondering where to go next
			var q: Vector3 = t * Vector3(-2.2 + 1.25 * i + 0.3 * sin(n * 1.9), 0, 2.1 + 0.45 * sin(n * 2.3 + i * 2.0))
			var one := MeshInstance3D.new()
			one.mesh = Crowd.person(n * 5 + i * 2)
			one.material_override = Picnics.paint()
			one.layers |= Figure.LAYER
			one.visibility_range_end = Queues.FAR
			one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			one.transform = Transform3D(t.basis * Basis(Vector3.UP, PI + 0.4 * sin(n + i * 1.7)), m.on(q.x, q.z))
			add_child(one)
			m.block(q.x, q.z, 1000.3)


## The runs that leave from where a lift ends: [name, colour].
static func from_top(m: Mountain, l: Resort.Lift) -> Array:
	var out := []
	for p: Dictionary in m.info.pistes:
		if Vector2(p.line[0][0] - l.top.x, p.line[0][1] - l.top.z).length() < 72.0:
			out.append([p.name, Resort.COLORS[p.color]])
	return out


## Beside the queue and turned to whoever comes to it, clear of the ways in.
func _room(m: Mountain, l: Resort.Lift, queues: Queues) -> Variant:
	var way := l.way()
	for p: Vector2 in [Vector2(10.5, -12), Vector2(10.5, -8), Vector2(11.5, -16), Vector2(-9.5, -11), Vector2(-10.5, -15), Vector2(13, -4), Vector2(-13, -6), Vector2(-9.5, -19), Vector2(14, -20), Vector2(-15, -2), Vector2(-8.5, -24), Vector2(10, -25), Vector2(-19, -9), Vector2(18, -10), Vector2(13, -20), Vector2(10.5, -20)]:
		var at := queues.place(l, p)
		if not Picnics._free(m, at, 3.0) and not (absf(p.x) < 14.0 and _bare(m, at)):
			continue
		var face := -way + l.across * (-0.55 if p.x > 0.0 else 0.55)
		return Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), at)
	return null


## Nothing there, and level enough; a run may end round it.
func _bare(m: Mountain, p: Vector3) -> bool:
	return m.stands(p.x, p.z, 3.2) == Vector3.INF and m.normal(p.x, p.z).y > 0.92


func _board(t: Transform3D, l: Resort.Lift, runs: Array, sheet: Mesh, map: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const LOW := 1.0
	var wide := PANEL + LIST + 0.35
	var left := -wide * 0.5
	var mid := LOW + PANEL * 0.5
	for x: float in [left - 0.05, left + PANEL + 0.17, -left + 0.05]:
		Resort.box(st, Vector3(x, 1.6, -0.06), Vector3(0.20, 5.4, 0.20), FRAME)
	Resort.box(st, Vector3(0, mid, -0.05), Vector3(wide, PANEL + 0.16, 0.08), FRAME.darkened(0.25))
	for y: float in [LOW - 0.06, LOW + PANEL + 0.06]:
		Resort.box(st, Vector3(0, y, 0), Vector3(wide + 0.2, 0.12, 0.16), FRAME)
	# a little roof with snow on it
	for s: float in [-1.0, 1.0]:
		var lean := Transform3D(Basis(Vector3.RIGHT, s * 0.42), Vector3(0, 4.28, s * 0.36))
		Resort.box(st, Vector3.ZERO, Vector3(wide + 0.8, 0.07, 0.92), FRAME, lean)
		Resort.box(st, Vector3(0, 0.11, 0), Vector3(wide + 0.74, 0.17, 0.88), Color(0.94, 0.96, 1.0), lean)
	# the list: a dark head with the lift's name, a white field, a coloured dot for each run
	var on := left + PANEL + 0.34 + LIST * 0.5
	Resort.box(st, Vector3(on, mid, 0.0), Vector3(LIST - 0.1, PANEL, 0.04), Color("f2f5f9"))
	Resort.box(st, Vector3(on, LOW + PANEL - 0.22, 0.012), Vector3(LIST - 0.1, 0.44, 0.04), Color("1d3a5c"))
	var row := 0.36
	for i in runs.size():
		var y := LOW + PANEL - 0.74 - row * i
		_disc(st, Vector3(on - LIST * 0.5 + 0.24, y, 0.03), 0.10, runs[i][1])
		_disc(st, Vector3(on + LIST * 0.5 - 0.25, y, 0.03), 0.12, Color("2a3037"))
	Resort.box(st, Vector3(on, LOW + 0.13, 0.012), Vector3(LIST - 0.1, 0.26, 0.04), Color("dfe6ee"))
	for q: Array in [[-0.88, OPEN], [-0.06, BUSY]]:
		_disc(st, Vector3(on + q[0], LOW + 0.13, 0.04), 0.06, q[1])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Picnics.paint()
	mi.transform = t
	mi.visibility_range_end = 420.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("built")
	add_child(mi)
	var paper := MeshInstance3D.new()
	paper.mesh = sheet
	paper.material_override = map
	paper.transform = t * Transform3D(Basis.IDENTITY, Vector3(left + PANEL * 0.5 + 0.06, mid, 0.02))
	paper.visibility_range_end = 420.0
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paper)
	_text(t, l.title(), Vector3(on, LOW + PANEL - 0.22, 0.045), 0.20, LIST - 0.3, Color.WHITE)
	for i in runs.size():
		var y := LOW + PANEL - 0.74 - row * i
		_text(t, runs[i][0], Vector3(on - LIST * 0.5 + 0.42, y, 0.045), 0.17, LIST - 0.85, Color("1d2733"), true)
		var lamp := _text(t, "●", Vector3(on + LIST * 0.5 - 0.25, y, 0.05), 0.26, 1.0, OPEN)
		lamp.set_meta("lift", l)
		lamps.get_or_add(runs[i][0], []).append(lamp)
	for q: Array in [["open", -0.78], ["grooming", 0.04]]:
		_text(t, q[0], Vector3(on + q[1], LOW + 0.13, 0.045), 0.13, 1.0, Color("4a5866"), true)


static func _disc(st: SurfaceTool, at: Vector3, r: float, c: Color) -> void:
	for i in 12:
		var u := TAU * i / 12.0
		var v := TAU * (i + 1) / 12.0
		Resort._tri(st, at, at + Vector3(cos(v), sin(v), 0) * r, at + Vector3(cos(u), sin(u), 0) * r, c)


## `high` m tall, narrower if it would not fit in `wide`.
func _text(t: Transform3D, what: String, at: Vector3, high: float, wide: float, c: Color, left := false) -> Label3D:
	var l := Label3D.new()
	l.text = what
	l.font = UI.font(700)
	l.font_size = 64
	var w := l.font.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	l.pixel_size = minf(high * 1.3 / 64.0, wide / maxf(w, 1.0))
	l.outline_size = 0
	l.modulate = c
	l.double_sided = false
	if left:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.transform = t * Transform3D(Basis.IDENTITY, at)
	l.visibility_range_end = 75.0
	add_child(l)
	return l


## `busy`: the runs a groomer is on now. `step`: how many lifts run; the lamps on a closed one's board are red.
func tick(busy: Dictionary, step := 0) -> void:
	if busy == _was and step == _step:
		return
	_step = step
	_was = busy.duplicate()
	for run: String in lamps:
		for l: Label3D in lamps[run]:
			l.modulate = SHUT if l.get_meta("lift").shut else (BUSY if busy.has(run) else OPEN)
