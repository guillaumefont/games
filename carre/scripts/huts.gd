class_name Huts
extends Node3D
## The mountain restaurants: a big chalet with a terrace in the sun, tables, parasols and deckchairs.
## Ride up to the terrace and there is something warm.

const NEAR := 17.0                    # m from the terrace that count as having come by
const WARM := ["Hot chocolate", "Vegetable soup", "Blueberry tart", "Mulled apple juice", "Cheese on toast", "A waffle", "A pancake"]
const TINT := [Color("8a5733"), Color("6f4a30"), Color("9a6a3e"), Color("7b3f2c")]
const CLOTH := [Color("d8432f"), Color("2f7fd0"), Color("f1b52c"), Color("2f8f5b")]

class Hut:
	var name := ""
	var at := Vector3.ZERO
	var terrace := Vector3.ZERO
	var way := Vector2.ZERO           # out over the terrace
	var warm := ""
	var been := false
	var small := false                # a cabane right beside a run, with a terrace to it

var all: Array[Hut] = []
var _in: Hut                          # the one the rider is at


func setup(m: Mountain) -> void:
	for d: Dictionary in m.info.huts:
		var h := Hut.new()
		h.name = d.name
		h.at = m.on(d.at[0], d.at[1])
		h.way = Vector2(sin(d.turn), -cos(d.turn))
		h.small = d.get("small", false)
		var out := 3.0 if h.small else 12.0
		h.terrace = m.on(h.at.x + h.way.x * out, h.at.z + h.way.y * out)
		h.warm = WARM[all.size() % WARM.size()]
		all.append(h)
		if h.small:
			_cabane(h, m, d.turn, all.size())
		else:
			_build(h, m, d.turn)


## The restaurant the rider has just come to, if it is one.
func visit(p: Vector3) -> Hut:
	for h in all:
		if h.terrace.distance_to(p) < (NEAR * 0.55 if h.small else NEAR):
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
		for k in 2 + i % 3:                                      # and people at lunch
			var s := -1.0 if k % 2 == 0 else 1.0
			Picnics.diner(st, Transform3D(Basis(Vector3.UP, 0.0 if s < 0.0 else PI), Vector3(x + [-0.5, 0.4, 0.5, -0.45][k], 0.89, z + s * 0.95)), i * 5 + k + all.size())
	for i in 5:                                                  # deckchairs in the snow, to the sun
		var t := Transform3D(Basis(Vector3.UP, 0.25 * sin(i * 2.1)), Vector3(-6.0 + 3.0 * i, 0.15, -15.0 - 0.7 * (i % 2)))
		Resort.box(st, Vector3(0, 0.35, 0), Vector3(0.62, 0.07, 1.1), colors[(i + 1) % 3], t)
		Resort.box(st, Vector3(0, 0.75, 0.62), Vector3(0.62, 0.95, 0.08), colors[(i + 1) % 3], t)
	Picnics.rack(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(10.6, 0, -8.0)), 12, all.size())
	Picnics.rack(st, Transform3D(Basis.IDENTITY, Vector3(-11.2, 0, -12.0)), 9, all.size() + 1)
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


## A cabane beside a run: a wooden house with a counter under an awning, a deck with tables, and skis everywhere.
func _cabane(h: Hut, m: Mountain, turn: float, k: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood: Color = TINT[k % TINT.size()]
	var cloth: Color = CLOTH[k % CLOTH.size()]
	var plank := Color("b98a5c")
	# here -z looks at the run
	var side := -1.0 if k % 2 else 1.0
	Resort.house(st, Transform3D(Basis(Vector3.UP, PI * 0.5 if k % 3 == 0 else 0.0), Vector3(0, -0.6, 5.6)), Vector3(7.4, 3.9, 6.4), wood, Color("cfc6b8") if k % 2 else wood.darkened(0.2))
	Resort.house(st, Transform3D(Basis.IDENTITY, Vector3(side * 5.0, -0.6, 6.2)), Vector3(3.2, 2.7, 4.0), wood.darkened(0.12), wood.darkened(0.25))
	Resort.box(st, Vector3(-side * 1.6, 5.2, 6.6), Vector3(0.7, 2.2, 0.7), Color("8f8a82"))                     # chimney
	Resort.box(st, Vector3(-side * 1.6, 6.4, 6.6), Vector3(0.9, 0.25, 0.9), Color(0.94, 0.96, 1.0))
	var front := 2.4 if k % 3 else 1.9                          # where its wall is
	Resort.box(st, Vector3(-side * 0.8, 1.9, front - 0.12), Vector3(2.6, 1.0, 0.12), Color("ffd9a0"))            # the counter: a lit window,
	Resort.box(st, Vector3(-side * 0.8, 1.32, front - 0.45), Vector3(3.0, 0.1, 0.7), plank.lightened(0.2))        # its shelf,
	for i in 6:                                                  # and a striped awning
		Resort.box(st, Vector3(-side * 0.8 - 1.5 + 0.6 * i, 2.75, front - 0.75), Vector3(0.6, 0.07, 1.6), cloth if i % 2 else Color("fbf6ea"))
	Resort.box(st, Vector3(side * 2.0, 1.45, front - 0.1), Vector3(1.0, 2.1, 0.1), wood.darkened(0.35))           # the door
	Resort.box(st, Vector3(side * 3.1, 0.85, front - 1.2), Vector3(0.7, 1.1, 0.06), Color("2b3230"))              # the menu, in chalk
	for i in 4:
		Resort.box(st, Vector3(side * 3.1 - 0.04 * (i % 2), 1.18 - 0.2 * i, front - 1.25), Vector3(0.46 - 0.08 * (i % 2), 0.05, 0.03), Color("e9edf2"))
	Resort.box(st, Vector3(0, 0.02, -1.5), Vector3(12.0, 0.7, 7.6), plank)                                       # the deck
	for x: float in [-1.0, 1.0]:
		for z in 4:
			Resort.box(st, Vector3(x * 5.9, 0.85, -5.0 + 2.2 * z), Vector3(0.12, 1.1, 0.12), wood)
		Resort.box(st, Vector3(x * 5.9, 1.4, -1.7), Vector3(0.14, 0.1, 6.8), wood)
	for i in 3:
		var t := Transform3D(Basis(Vector3.UP, 0.15 * sin(k + i * 2.0)), Vector3(-4.0 + 4.0 * i, 0.37, -3.0 + 1.0 * (i % 2)))
		Picnics.table(st, t, k * 4 + i, [4, 2, 5, 3][(k + i) % 4])
		if (i + k) % 3:
			Resort.box(st, Vector3(0, 1.6, 0), Vector3(0.06, 2.6, 0.06), Color("e9edf2"), t)
			_parasol(st, t * Vector3(0, 2.8, 0), 1.7, cloth)
	var masts := [Vector3(-6.0, 0, -5.3), Vector3(6.0, 0, -5.3)]  # little flags from one mast to the other
	for p: Vector3 in masts:
		Resort.box(st, p + Vector3(0, 2.2, 0), Vector3(0.08, 5.2, 0.08), Color("e9edf2"))
	for i in 15:
		var u := (i + 0.5) / 15.0
		var p: Vector3 = masts[0].lerp(masts[1], u) + Vector3(0, 4.7 - 2.6 * u * (1.0 - u), 0)
		var c: Color = CLOTH[(i + k) % CLOTH.size()]
		Resort._tri(st, p + Vector3(-0.2, 0, 0), p + Vector3(0.2, 0, 0), p + Vector3(0, -0.42, 0), c)
		Resort._tri(st, p + Vector3(0.2, 0, 0), p + Vector3(-0.2, 0, 0), p + Vector3(0, -0.42, 0), c)
	var here := Transform3D(Basis(Vector3.UP, -turn), h.at)
	for q: Vector2 in [Vector2(-3.0, -8.0), Vector2(3.6, -8.4)]:  # where they took them off
		var w := here * Vector3(q.x, 0, q.y)
		Picnics.rack(st, Transform3D(Basis(Vector3.UP, 0.1 * sin(k + q.x)), Vector3(q.x, m.height(w.x, w.z) - h.at.y, q.y)), 8, k + int(q.x))
		for x: float in [-1.2, 0.0, 1.2]:
			w = here * Vector3(q.x + x, 0, q.y)
			m.block(w.x, w.z, 1000.5)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Picnics.paint()
	mi.transform = here
	mi.visibility_range_end = 1100.0
	mi.add_to_group("built")
	add_child(mi)
	var people := []
	for i in 3:                                                  # in line at the counter
		people.append([here * Vector3(-side * 0.8 + 0.7 * (i - 1), 0.37, front - 1.3 - 0.35 * (i % 2)), here.basis * Vector3(0.3 * (i - 1), 0, 1), k * 3 + i])
	for i in 3:
		var w := here * Vector3(-0.8 + 1.3 * i, 0, -9.6 - 0.5 * (i % 2))
		people.append([m.on(w.x, w.z), here.basis * Vector3(cos(i * 2.5 + k), 0, sin(i * 2.5 + k)), k * 5 + i])
	add_child(Crowd.standing(people))
	var sign_ := Label3D.new()
	sign_.text = h.name.to_upper()
	sign_.font = UI.font(800)
	sign_.font_size = 96
	sign_.pixel_size = 0.0050
	sign_.outline_size = 12
	sign_.modulate = Color("fff4dc")
	sign_.outline_modulate = Color("4a2c18")
	sign_.transform = here * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 3.35, front - 0.35))
	sign_.visibility_range_end = 160.0
	add_child(sign_)
	for x: float in [-3.4, 0.0, 3.4]:
		for z: float in [1.6, 6.0]:
			var q := here * Vector3(x, 0, z)
			m.block(q.x, q.z, 1002.4)
	for x: float in [-4.0, 0.0, 4.0]:
		var q := here * Vector3(x, 0, -2.8)
		m.block(q.x, q.z, 1001.3)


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
