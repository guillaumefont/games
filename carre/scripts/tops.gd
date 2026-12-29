class_name Tops
extends Node3D
## Where the lifts end: a flat place with a view. A post at each way down with the run's name on it, and at some of
## them something to sit at; at others there is only the mountain (Guillaume, 2026-12-27: "tu peux avoir 3 personnes
## sur une table de pique-nique, tu peux avoir un bar, tu peux avoir rien du tout").

const THERE := {"Télésiège du Village": "bar", "Le Sommet": "picnic", "Les Chalets": "bar", "Les Lames": "picnic", "La Dent Blanche": "picnic", "Les Praz": "bar"}
const PLACES := {"Télésiège du Village": "L'Épaule", "Téléski du Parc": "Snowpark", "Téléski du Cross": "Le Cross", "Téléski du Tremplin": "Big Air"}
const WOOD := Color("8a5733")
const PLANK := Color("b98a5c")
const LINKS := [["Big Air", -1141, 543, -1136, 430, "gold"], ["Le Cross", -966, -218, -985, -290, "red"], ["Big Air", -1118, 240, -1092, 222, "gold"],
		["Snowpark", 285, -979, 262, -981, "gold"], ["La Ligne", 284, -1003, 262, -1015, "gold"]]

var mountain: Mountain
var posts := []                       # [name, colour, place]: what leaves from where


func setup(m: Mountain, resort: Resort, races: Array[Challenges.One]) -> void:
	mountain = m
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Dictionary in m.info.pistes:
		var line: Array = p.line
		var f := flat_at(Vector2(line[0][0], line[0][1]), 26.0)
		if f.is_empty():                     # it leaves another run half way down: a post by its flags, on its far side from that run
			for c in races:
				if c.name == p.name and not name_on_post(p.name):
					var from := Vector2(c.start.x, c.start.z)
					var up := Vector2(line[0][0], line[0][1]) - from
					_post(wood, p.name, Resort.COLORS[p.color], from, c.way, 8.5 if up.dot(c.way.orthogonal()) > 0.0 else -8.5)
			continue
		var i := 1
		while i < line.size() - 2 and _off(f, Vector2(line[i][0], line[i][1])) < -3.0:
			i += 1
		var at := Vector2(line[i][0], line[i][1])
		var way := Vector2(line[i + 1][0], line[i + 1][1]) - at
		var aside := 8.5
		for c in races:                      # beside its flags, not between those of a neighbour
			var flags := Vector2(c.start.x, c.start.z)
			if c.name == p.name and flags.distance_to(at) < 45.0:
				at = flags
				way = c.way
				for o in races:
					var by := Vector2(o.start.x, o.start.z) - flags
					if o != c and by.length() < 20.0 and by.dot(way.orthogonal()) < 0.0:
						aside = -8.5
		_post(wood, p.name, Resort.COLORS[p.color], at, way, aside)
	for l: Array in LINKS:
		_post(wood, l[0], UI.INK if l[5] == "lift" else Challenges.COLORS[l[5]], Vector2(l[1], l[2]), Vector2(l[3] - l[1], l[4] - l[2]), 5.0)
	var people := []
	for l in resort.lifts:
		var at := l.top + l.way() * 13.0 + l.across * (-14.0 if l.name == "Les Chalets" else 14.0)      # beside the way out of the lift
		var t := Transform3D(Basis(l.across, Vector3.UP, l.across.cross(Vector3.UP)), m.on(at.x, at.z))
		match THERE.get(l.name, ""):
			"bar":
				_bar(wood, t, people)
			"picnic":
				_picnic(wood, t)
	var mi := MeshInstance3D.new()
	mi.mesh = wood.commit()
	var paint := Resort._painted()
	paint.emission_enabled = true         # the snow all round lights the side in the shade
	paint.emission = Color(0.10, 0.085, 0.07)
	mi.material_override = paint
	add_child(mi)
	add_child(Crowd.standing(people))


func name_on_post(name_: String) -> bool:
	return posts.any(func(p: Array) -> bool: return p[0] == name_)


func _off(f: Dictionary, p: Vector2) -> float:
	var best := INF
	for i in f.line.size() - 1:
		var a := Vector2(f.line[i][0], f.line[i][1])
		var b := Vector2(f.line[i + 1][0], f.line[i + 1][1])
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) - f.half)
	return best


## The flat a place is on, or `by` metres beside, {} for none.
func flat_at(p: Vector2, by := 0.0) -> Dictionary:
	for f: Dictionary in mountain.info.flats:
		if _off(f, p) < by:
			return f
	return {}


## An arrow of painted wood on a post beside the way down, read from the flat.
func _post(st: SurfaceTool, name_: String, color: Color, at: Vector2, way: Vector2, aside: float) -> void:
	var font := UI.font(800)
	const SIZE := 96
	const PX := 0.0062
	var w := font.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x * PX + 0.5
	way = way.normalized()
	if absf(aside) > 8.0:                 # beside flags: a long name's board stays clear of the flag
		aside = signf(aside) * maxf(absf(aside), Challenges.GATE + w * 0.5 + 3.2)
	var p := at + way.orthogonal() * -aside
	var foot := mountain.on(p.x, p.y)
	var t := Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), foot)      # +z looks back at who comes
	Resort.box(st, Vector3(0, 1.3, -0.08), Vector3(0.16, 3.4, 0.16), WOOD, t)
	Resort.box(st, Vector3(0, 3.06, -0.08), Vector3(0.26, 0.14, 0.26), Color(0.94, 0.96, 1.0), t)
	for z: float in [0.03, 0.10]:
		var h := 0.40 if z > 0.05 else 0.46
		var c := color if z > 0.05 else Color(0.96, 0.97, 1.0)
		var x := w * 0.5 + (0.0 if z > 0.05 else 0.06)
		Resort.box(st, Vector3(0, 2.35, z), Vector3(x * 2.0, h * 2.0, 0.06), c, t)
		# its tip points the way: down past the post, seen from the flat
		Resort._tri(st, t * Vector3(x, 2.35 + h, z + 0.031), t * Vector3(x, 2.35 - h, z + 0.031), t * Vector3(x + h * 0.9, 2.35, z + 0.031), c)
	var l := Label3D.new()
	l.text = name_
	l.font = font
	l.font_size = SIZE
	l.pixel_size = PX
	l.outline_size = 0
	l.modulate = Color.WHITE
	l.transform = t * Transform3D(Basis.IDENTITY, Vector3(0.05, 2.35, 0.145))
	l.visibility_range_end = 160.0
	add_child(l)
	posts.append([name_, color, foot])
	mountain.block(p.x, p.y, 1000.12)


## A table with its benches, and three friends having lunch.
func _picnic(st: SurfaceTool, t: Transform3D) -> void:
	for z in 5:
		Resort.box(st, Vector3(0, 0.78, -0.36 + 0.18 * z), Vector3(2.0, 0.06, 0.15), PLANK, t)
	for s: float in [-1.0, 1.0]:
		Resort.box(st, Vector3(0, 0.46, s * 0.82), Vector3(2.0, 0.06, 0.32), PLANK, t)
		Resort.box(st, Vector3(s * 0.75, 0.42, 0), Vector3(0.1, 0.1, 1.9), WOOD, t)
		Resort.box(st, Vector3(s * 0.75, 0.35, 0), Vector3(0.12, 0.85, 0.12), WOOD, t)
	Resort.box(st, Vector3(-0.35, 0.94, 0.05), Vector3(0.1, 0.26, 0.1), Color("d8432f"), t)       # a flask, bread, a cheese
	Resort.box(st, Vector3(0.15, 0.85, -0.1), Vector3(0.5, 0.1, 0.13), Color("d99a4e"), t)
	Resort.box(st, Vector3(0.55, 0.85, 0.18), Vector3(0.24, 0.09, 0.24), Color("f3dc8a"), t)
	for i in 3:                                       # their boards, stuck in the snow
		Resort.box(st, Vector3(1.9 + 0.34 * i, 0.65, -0.9 + 0.1 * i), Vector3(0.27, 1.55, 0.04), Crowd.COATS[i], t * Transform3D(Basis(Vector3.BACK, 0.12 * (i - 1)), Vector3.ZERO))
	for q: Array in [[Vector3(-0.45, 0.5, -0.8), 0.0, 0], [Vector3(0.45, 0.5, -0.8), 0.0, 2], [Vector3(0.1, 0.5, 0.8), PI, 4]]:
		var one := SurfaceTool.new()
		one.begin(Mesh.PRIMITIVE_TRIANGLES)
		Crowd._sat(one, Vector3.ZERO, q[2])
		var mi := MeshInstance3D.new()
		mi.mesh = one.commit()
		mi.material_override = Resort._painted()
		mi.transform = t * Transform3D(Basis(Vector3.UP, q[1]), q[0])
		mi.visibility_range_end = 420.0
		add_child(mi)
	mountain.block(t.origin.x, t.origin.z, 1001.2)


## A little bar in the snow: a hut with its counter to the sun, tables to stand at, parasols.
func _bar(st: SurfaceTool, t: Transform3D, people: Array) -> void:
	var back := t * Transform3D(Basis.IDENTITY, Vector3(0, -0.3, -3.0))
	Resort.house(st, back, Vector3(6.4, 3.1, 4.2), WOOD, WOOD.lightened(0.12))
	Resort.box(st, Vector3(0, 0.62, -0.35), Vector3(4.6, 1.15, 0.5), PLANK, t)
	Resort.box(st, Vector3(0, 1.24, -0.3), Vector3(5.0, 0.09, 0.75), PLANK.lightened(0.2), t)
	for i in 6:
		Resort.box(st, Vector3(-1.9 + 0.75 * i, 1.4, -0.3), Vector3(0.11, 0.24, 0.11), Crowd.COATS[i], t)
	for i in 3:
		var p := Vector3(-3.6 + 3.6 * i, 0, 3.4 + 1.0 * (i % 2))
		Resort.box(st, p + Vector3(0, 0.55, 0), Vector3(0.12, 1.2, 0.12), WOOD, t)
		Resort.box(st, p + Vector3(0, 1.12, 0), Vector3(0.95, 0.07, 0.95), PLANK.lightened(0.15), t)
		Resort.box(st, p + Vector3(0, 1.9, 0), Vector3(0.06, 1.7, 0.06), Color("e9edf2"), t)
		var top := SurfaceTool.new()
		top.begin(Mesh.PRIMITIVE_TRIANGLES)
		Huts._parasol(top, p + Vector3(0, 2.6, 0), 1.45, [Color("f1b52c"), Color("d8432f"), Color("2f7fd0")][i])
		var mi := MeshInstance3D.new()
		mi.mesh = top.commit()
		mi.material_override = Resort._painted()
		mi.transform = t
		mi.visibility_range_end = 900.0
		add_child(mi)
		for k in 3:
			var a := k * 2.1 + i
			var q := t * (p + Vector3(cos(a), 0, sin(a)) * 0.95)
			people.append([mountain.on(q.x, q.z), t.basis * Vector3(-cos(a), 0, -sin(a)), i * 4 + k])
	for i in 3:
		var q := t * Vector3(-1.4 + 1.3 * i, 0, 0.55)
		people.append([mountain.on(q.x, q.z), t.basis * Vector3(0.2 * i, 0, -1), i + 7])
	for x: float in [-1.8, 1.8]:
		var q := back * Vector3(x, 0, 0)
		mountain.block(q.x, q.z, 1002.2)
