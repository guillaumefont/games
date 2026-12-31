class_name Wing
extends Node3D
## The small paraglider wing over a rider on skis (speed riding): a canopy of cells on thin lines, folded away while they
## stand, dragged up behind them as they get going, overhead once there is enough wind in it to fly.
## Its axes are the rider's: x to their left, y up, z the way they go, (0, 0, 0) at their feet.

const CELLS := 17
const ARC := 0.98                     # half the angle it curves over (rad)
const ROUND := 3.0                    # and the circle's radius (m)
const HIGH := 5.6                     # its middle over the rider's feet (m)
const CHORD := 1.75
const HANG := Vector3(0, 1.30, 0)     # where the lines come together

const MIDDLE := Color("fff6e0")
const BANDS := [Color("f4623a"), Color("ffb52e"), Color("12a5a0")]

var _cloth: MeshInstance3D
var full := 0.0                       # 0 folded .. 1 flying
var _back := 1.3                      # how far it trails behind them (rad)
var _roll := 0.0
var _t := 0.0

static var _made: ArrayMesh


func _ready() -> void:
	if _made == null:
		_made = _sew()
	_cloth = MeshInstance3D.new()
	_cloth.mesh = _made
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	m.backlight_enabled = true
	m.backlight = Color(0.45, 0.42, 0.38)
	_cloth.material_override = m
	_cloth.layers |= Figure.LAYER
	add_child(_cloth)
	visible = false


## Moves with the rider. `lean` is how far their body is tipped (rad, right +), `from` where their shoulders are.
func pose(r: Rider, lean: float, from: Vector3, folded: bool, dt: float) -> void:
	_t += dt
	var want := 0.0 if folded or r.down > 0.0 else smoothstep(2.0, Rider.WIND, r.speed)
	if r.flying:
		want = 1.0
	full = move_toward(full, want, dt * (1.6 if want > full else 1.0))
	visible = full > 0.04
	if not visible:
		return
	var trail := lerpf(1.35, 0.42, full)
	if r.flying:
		trail = 0.06 - 0.16 * r.press
	_back = lerpf(_back, trail, 1.0 - exp(-5.0 * dt))
	# it goes first and the rider follows: over to the side as soon as the thumb is
	_roll = lerpf(_roll, lerpf(r.bank, r.edge * Rider.BANK, 0.55) * 0.96 if r.flying else lerpf(lean, r.edge * Rider.BANK, 0.4) * full, 1.0 - exp(-8.0 * dt))
	var sway := 0.03 * sin(_t * 1.9) + 0.012 * sin(_t * 7.3)
	var b := Basis(Vector3.BACK, _roll + sway) * Basis(Vector3.RIGHT, -_back)
	var open := lerpf(0.22, 1.0, full)
	b = b * Basis.from_scale(Vector3(open * (1.0 + 0.01 * sin(_t * 5.0)), 1.0, lerpf(0.6, 1.0, full)))
	_cloth.transform = Transform3D(b, from)


## All of it, hanging from (0, 0, 0).
static func _sew() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# across: a rib, the bulge between two, the next rib
	var across := CELLS * 2
	const SHAPE := [Vector2(0.30, 0.0), Vector2(0.27, 0.075), Vector2(0.12, 0.135), Vector2(-0.12, 0.135), Vector2(-0.42, 0.075), Vector2(-0.70, 0.0),
		Vector2(-0.35, -0.012), Vector2(0.05, -0.02), Vector2(0.24, -0.025)]        # along the chord, and the thickness
	var place := func(i: int, k: int) -> Vector3:
		var u := 2.0 * i / across - 1.0
		var a := u * ARC
		var c := CHORD * sqrt(maxf(1.0 - 0.72 * u * u * u * u - 0.18 * u * u, 0.05))
		var q: Vector2 = SHAPE[k % SHAPE.size()]
		var fat := q.y * c * (1.0 if i % 2 == 1 else 0.72)
		var out := Vector3(sin(a), cos(a), 0)
		return Vector3(0, HIGH - HANG.y - ROUND, 0) + out * (ROUND + fat) + Vector3(0, 0, q.x * c - 0.22 * u * u)
	for i in across:
		var cell := i / 2
		var off := absi(cell - CELLS / 2)
		var c := MIDDLE
		if off > 1:
			c = BANDS[clampi((off - 2) * 3 / (CELLS / 2 - 1), 0, 2)]
		for k in SHAPE.size():
			var mouth := k == SHAPE.size() - 1
			var col := c.darkened(0.75) if mouth else (c if k < 5 else c.darkened(0.12))
			if k == 4:
				col = c.lerp(Color.WHITE, 0.25)
			var p := [place.call(i, k), place.call(i + 1, k), place.call(i + 1, k + 1), place.call(i, k + 1)]
			for v: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(col.srgb_to_linear())
				st.set_smooth_group(-1 if mouth else 0)
				st.add_vertex(p[v])
	# the lines, from every other rib to one of two rings at the shoulders
	for i in range(0, across + 1, 4):
		var side := signf(i - across * 0.5)
		for k: int in [7, 6]:
			var a: Vector3 = place.call(i, k)
			var b := Vector3(0.2 * side, 0.12, 0.05)
			var along := (b - a).normalized()
			for w: Vector3 in [along.cross(Vector3.BACK).normalized() * 0.008, along.cross(Vector3.RIGHT).normalized() * 0.008]:
				for v: Vector3 in [a - w, a + w, b + w, a - w, b + w, b - w]:
					st.set_color(Color("5b6470").srgb_to_linear())
					st.set_smooth_group(-1)
					st.add_vertex(v)
	st.generate_normals()
	return st.commit()
