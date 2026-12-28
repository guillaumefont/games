class_name Huts
extends Node3D
## The mountain restaurants: a big chalet with a terrace in the sun, tables, parasols and deckchairs.
## Ride up to the terrace and there is something warm.

const NEAR := 17.0                    # m from the terrace that count as having come by
const WARM := ["Hot chocolate", "Vegetable soup", "Blueberry tart", "Mulled apple juice", "Cheese on toast"]

class Hut:
	var name := ""
	var at := Vector3.ZERO
	var terrace := Vector3.ZERO
	var way := Vector2.ZERO           # out over the terrace
	var warm := ""
	var been := false

var all: Array[Hut] = []
var _in: Hut                          # the one the rider is at


func setup(m: Mountain) -> void:
	for d: Dictionary in m.info.huts:
		var h := Hut.new()
		h.name = d.name
		h.at = m.on(d.at[0], d.at[1])
		h.way = Vector2(sin(d.turn), -cos(d.turn))
		h.terrace = m.on(h.at.x + h.way.x * 12.0, h.at.z + h.way.y * 12.0)
		h.warm = WARM[all.size() % WARM.size()]
		all.append(h)
		_build(h, m, d.turn)


## The restaurant the rider has just come to, if it is one.
func visit(p: Vector3) -> Hut:
	for h in all:
		if h.terrace.distance_to(p) < NEAR:
			if _in == h:
				return null
			_in = h
			return h
	_in = null
	return null


func seen() -> int:
	return all.filter(func(h: Hut) -> bool: return h.been).size()


func pack() -> Array:
	return all.filter(func(h: Hut) -> bool: return h.been).map(func(h: Hut) -> String: return h.name)


func unpack(names: Array) -> void:
	for h in all:
		h.been = h.name in names


func _build(h: Hut, m: Mountain, turn: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color("8a5733")
	var plank := Color("b98a5c")
	# here -z looks out over the terrace; the roof's ridge runs along it
	Resort.house(st, Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 1.5)), Vector3(11.0, 5.6, 10.0), wood, Color("cfc6b8"))
	Resort.house(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(8.0, -0.5, 2.5)), Vector3(6.5, 3.6, 7.0), wood.darkened(0.12), Color("cfc6b8"))
	Resort.box(st, Vector3(-2.6, 7.4, 3.0), Vector3(1.0, 3.6, 1.0), Color("8f8a82"))       # chimney
	Resort.box(st, Vector3(-2.6, 9.3, 3.0), Vector3(1.2, 0.35, 1.2), Color(0.94, 0.96, 1.0))
	Resort.box(st, Vector3(0, 0.1, -8.0), Vector3(17.0, 0.7, 9.0), plank)
	for x in range(-8, 9, 2):                                   # rail, open in front
		if absi(x) > 3:
			Resort.box(st, Vector3(x, 0.95, -12.4), Vector3(0.12, 1.1, 0.12), wood)
	for s: float in [-1.0, 1.0]:
		Resort.box(st, Vector3(s * 6.0, 1.45, -12.4), Vector3(4.4, 0.12, 0.16), wood)
		Resort.box(st, Vector3(s * 8.3, 1.45, -8.0), Vector3(0.16, 0.12, 8.8), wood)
	var colors := [Color("d8432f"), Color("f1b52c"), Color("2f7fd0"), Color("d8432f")]
	for i in 4:
		var x := -6.0 + 4.0 * i
		var z := -9.4 + 1.8 * (i % 2)
		Resort.box(st, Vector3(x, 1.15, z), Vector3(1.9, 0.09, 1.0), plank.lightened(0.15))
		Resort.box(st, Vector3(x, 0.8, z), Vector3(0.14, 0.7, 0.14), wood)
		for s: float in [-1.0, 1.0]:
			Resort.box(st, Vector3(x, 0.85, z + s * 0.95), Vector3(1.9, 0.07, 0.36), plank)
		Resort.box(st, Vector3(x, 2.0, z), Vector3(0.07, 2.4, 0.07), Color("e9edf2"))
		_parasol(st, Vector3(x, 3.0, z), 1.75, colors[i])
	for i in 5:                                                  # deckchairs in the snow, to the sun
		var t := Transform3D(Basis(Vector3.UP, 0.25 * sin(i * 2.1)), Vector3(-6.0 + 3.0 * i, 0.15, -15.0 - 0.7 * (i % 2)))
		Resort.box(st, Vector3(0, 0.35, 0), Vector3(0.62, 0.07, 1.1), colors[(i + 1) % 3], t)
		Resort.box(st, Vector3(0, 0.75, 0.62), Vector3(0.62, 0.95, 0.08), colors[(i + 1) % 3], t)
	# snowboards and skis left leaning on a rack
	Resort.box(st, Vector3(10.4, 0.9, -7.0), Vector3(0.1, 0.1, 5.0), wood)
	for i in 9:
		Resort.box(st, Vector3(10.55, 0.9, -9.2 + 0.55 * i), Vector3(0.05, 1.6, 0.26 if i % 3 else 0.12), colors[i % 3].lightened(0.1 * (i % 2)))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var paint := Resort._painted()
	paint.emission_enabled = true         # the snow all round lights the side in the shade
	paint.emission = Color(0.10, 0.085, 0.07)
	mi.material_override = paint
	mi.transform = Transform3D(Basis(Vector3.UP, -turn), h.at)
	mi.visibility_range_end = 1400.0
	mi.add_to_group("built")
	add_child(mi)
	var people := []                                             # round the tables and in the snow in front
	for i in 14:
		var q := h.at + mi.basis * Vector3(-7.0 + 1.1 * i, 0.0, -14.2 - 2.4 * absf(sin(i * 1.9)))
		people.append([m.on(q.x, q.z), mi.basis * Vector3(sin(i * 4.0), 0, -0.4 + cos(i * 2.3)), i * 5 + i / 3])
	for i in 7:
		people.append([h.at + mi.basis * Vector3(-6.6 + 2.2 * i, 0.45, -11.4 + 4.2 * (i % 2)), mi.basis * Vector3(sin(i * 2.0), 0, cos(i * 3.0)), i * 3 + 1])
	add_child(Crowd.standing(people))
	var sign_ := Label3D.new()
	sign_.text = h.name.to_upper()
	sign_.font = UI.font(800)
	sign_.font_size = 96
	sign_.pixel_size = 0.0075
	sign_.outline_size = 12
	sign_.modulate = Color("fff4dc")
	sign_.outline_modulate = Color("4a2c18")
	sign_.position = h.at + mi.basis * Vector3(0, 4.4, -5.2)
	sign_.rotation.y = -turn + PI
	sign_.visibility_range_end = 220.0
	add_child(sign_)
	for x: float in [-3.5, 0.0, 3.5]:                            # walls to ride round
		for z: float in [-1.0, 3.0]:
			var q := h.at + mi.basis * Vector3(x, 0, z)
			m.block(q.x, q.z, 1002.6)


static func _parasol(st: SurfaceTool, top: Vector3, r: float, color: Color) -> void:
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		var p := top + Vector3(0, 0.35, 0)
		var q := top + Vector3(cos(a) * r, -0.25, sin(a) * r)
		var s := top + Vector3(cos(b) * r, -0.25, sin(b) * r)
		var c := color if i % 2 == 0 else Color("fbf6ea")
		Resort._tri(st, p, s, q, c)
		Resort._tri(st, p, q, s, c.darkened(0.25))
