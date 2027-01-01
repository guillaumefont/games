class_name Arena
extends Node3D
## The competition hall and the four apparatus, built from simple shapes.
## Side-view apparatus use Gymnast.x3()/y3() so they line up with the routines' logical positions.

const SF := Gymnast.SF

var groups := {}
var board_mat: StandardMaterial3D
var zone: MeshInstance3D
var zone_mat: StandardMaterial3D
var marks_root := Node3D.new()
var marks: Array = []               ## beam spots: {node, pad, col, sign, label}
var marks_for: GymEvent
var _arrows := {}
var seats: Array[Vector3] = []      ## where the crowd sits
var crowd_mat: ShaderMaterial

## The crowd jumps on its seats, each one in their own time (on the graphics chip: it costs nothing).
const CROWD_SHADER := """
shader_type spatial;
uniform float hype = 0.0;
uniform float clock = 0.0;
void vertex() {
	float id = float(INSTANCE_ID);
	float own = fract(sin(id * 12.9898) * 43758.5453);
	float jump = abs(sin(clock * (5.0 + 2.5 * own) + own * 6.2832));
	VERTEX.y += jump * hype * (0.16 + 0.22 * own);
	VERTEX.x += sin(clock * 1.3 + own * 6.2832) * 0.02;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
}
"""


static func mat(c: String, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	return Gymnast.mat(c, rough, metal)


static func unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if c.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func box(size: Vector3, m: Material, parent: Node3D, pos: Vector3) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return Gymnast.put(b, m, parent, pos)


static func post(r: float, h: float, m: Material, parent: Node3D, pos: Vector3) -> MeshInstance3D:
	return Gymnast.put(Gymnast.cyl(r, r, h, 16), m, parent, pos)


func _init() -> void:
	name = "Arena"
	_build_hall()
	for k: String in ["vault", "bars", "beam", "floor"]:
		var g := Node3D.new()
		g.name = k
		add_child(g)
		groups[k] = g
	_build_vault()
	_build_bars()
	_build_beam()
	_build_floor()


func show_only(kind: String) -> void:
	for k: String in groups:
		groups[k].visible = k == kind


## Floor height (m) under a point, for the ragdoll: mats, the beam's top, or the hall floor.
func ground_y(kind: String, x: float, z: float, prev_y: float) -> float:
	match kind:
		"vault":
			var b := x - Gymnast.x3(VaultEvent.BOARD_X)
			if absf(b) < 0.29 and absf(z) < 0.3:
				return 0.121 + 0.245 * b          # the sloping springboard
			return 0.14 if (x > 2.0 and x < 3.9 and absf(z) < 1.0) else 0.02
		"bars":
			return 0.12 if (x > -2.7 and x < 3.7 and absf(z) < 1.4) else 0.0
		"beam":
			var top := Gymnast.y3(BeamEvent.BEAM_Y)
			if absf(z) < 0.14 and x > Gymnast.x3(BeamEvent.X0) and x < Gymnast.x3(BeamEvent.X1) and prev_y >= top - 0.01:
				return top
			return 0.12 if (x > -3.3 and x < 4.1 and absf(z) < 1.1) else 0.0
	return 0.04


# ------------------------------------------------------------------ hall

func _build_hall() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0f1a3d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#cdd8ff")
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color("#0f1a3d")
	env.fog_density = 0.03
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#fff4e0")
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 18.0
	add_child(sun)
	sun.look_at_from_position(Vector3(2.5, 8, 5), Vector3.ZERO, Vector3.UP)

	var hall := box(Vector3(60, 0.02, 60), mat("#1a3a8f", 0.95), self, Vector3(0, -0.01, 0))
	hall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# stands with the crowd, behind and on both sides
	var tier := mat("#26357a")
	for k in 6:
		var h := (k + 1) * 0.45
		box(Vector3(34, h, 1.1), tier, self, Vector3(0, h / 2.0, -6.0 - k * 1.1))
		for j in 64:
			seats.append(Vector3(-16.0 + j * 0.5 + (k % 2) * 0.25, h + 0.18, -6.0 - k * 1.1))
		for side: float in [-1.0, 1.0]:
			box(Vector3(1.1, h, 16), tier, self, Vector3(side * (9.0 + k * 1.1), h / 2.0, 1.0))
			for j in 30:
				seats.append(Vector3(side * (9.0 + k * 1.1), h + 0.18, -6.0 + j * 0.5 + (k % 2) * 0.25))
	var cols := ["#ff4f9a", "#ffb81c", "#3b82f6", "#14b8a6", "#ffffff", "#8b5cf6"]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Gymnast.sphere(0.17, 8)
	mm.instance_count = seats.size()
	for i in seats.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, seats[i]))
		mm.set_instance_color(i, Color(cols[(i * 7) % 6]))
	var crowd := MultiMeshInstance3D.new()
	crowd.multimesh = mm
	var sh := Shader.new()
	sh.code = CROWD_SHADER
	crowd_mat = ShaderMaterial.new()
	crowd_mat.shader = sh
	crowd.material_override = crowd_mat
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crowd)

	# banner
	box(Vector3(8, 1, 0.05), unshaded(Color("#0b1430")), self, Vector3(0, 4.3, -12.4))
	var title := Label3D.new()
	title.text = "GRAND PRIX DE GYM"
	title.font_size = 160
	title.outline_size = 0
	title.modulate = Color("#ff4f9a")
	title.shaded = false
	title.position = Vector3(0, 4.3, -12.35)
	add_child(title)


# ------------------------------------------------------------------ apparatus

func _build_vault() -> void:
	var g: Node3D = groups.vault
	box(Vector3(Gymnast.x3(385.0) - Gymnast.x3(0.0), 0.02, 1), mat("#d9d2c4"), g, Vector3((Gymnast.x3(0.0) + Gymnast.x3(385.0)) / 2.0, 0.01, 0))
	board_mat = mat("#e8e3d8")
	board_mat.emission_enabled = true
	board_mat.emission = Color.BLACK
	box(Vector3(0.6, 0.06, 0.6), board_mat, g, Vector3(Gymnast.x3(VaultEvent.BOARD_X), 0.09, 0)).rotation.z = 0.24
	box(Vector3(0.06, 0.16, 0.6), mat("#e11d48"), g, Vector3(Gymnast.x3(VaultEvent.BOARD_X) + 0.28, 0.08, 0))
	var top := Gymnast.y3(VaultEvent.TABLE_TOP)
	var tx := Gymnast.x3(VaultEvent.TABLE_X)
	var dark := mat("#6c7896", 0.5, 0.4)
	box(Vector3(0.68, 0.16, 0.95), mat("#efe7d6"), g, Vector3(tx, top - 0.08, 0))
	post(0.05, top - 0.12, dark, g, Vector3(tx, (top - 0.12) / 2.0, 0))
	box(Vector3(0.6, 0.05, 0.6), dark, g, Vector3(tx, 0.025, 0))
	box(Vector3(1.9, 0.14, 2), mat("#ffb81c", 0.85), g, Vector3(Gymnast.x3(695.0), 0.07, 0))


func _build_bars() -> void:
	var g: Node3D = groups.bars
	var metal := mat("#c9d2e8", 0.35, 0.6)
	var dark := mat("#6c7896", 0.5, 0.4)
	for b: Vector2 in [BarsEvent.LOW, BarsEvent.HIGH]:
		var bx := Gymnast.x3(b.x)
		var by := Gymnast.y3(b.y)
		post(0.022, 2.4, metal, g, Vector3(bx, by, 0)).rotation.x = PI / 2.0
		for z: float in [-1.2, 1.2]:
			post(0.04, by, dark, g, Vector3(bx, by / 2.0, z))
			box(Vector3(0.9, 0.04, 0.12), dark, g, Vector3(bx, 0.02, z))
	box(Vector3(6.4, 0.12, 2.8), mat("#ffb81c", 0.85), g, Vector3(0.5, 0.06, 0))
	# green arc around the bar: where the next move must be made
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 24
	for i in n:
		var a0 := 1.2 * i / n
		var a1 := 1.2 * (i + 1) / n
		var p := [Vector3(cos(a0), sin(a0), 0) * 0.87, Vector3(cos(a0), sin(a0), 0) * 0.97,
			Vector3(cos(a1), sin(a1), 0) * 0.97, Vector3(cos(a1), sin(a1), 0) * 0.87]
		for v: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(p[v])
	zone_mat = unshaded(Color(0.61, 0.96, 0.61, 0.5))
	zone = Gymnast.put(st.commit(), zone_mat, g)
	zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_beam() -> void:
	var g: Node3D = groups.beam
	var x0 := Gymnast.x3(BeamEvent.X0)
	var x1 := Gymnast.x3(BeamEvent.X1)
	var top := Gymnast.y3(BeamEvent.BEAM_Y)
	var dark := mat("#6c7896", 0.5, 0.4)
	box(Vector3(x1 - x0, 0.1, 0.1), mat("#e8dcc4"), g, Vector3((x0 + x1) / 2.0, top - 0.05, 0))
	for x: float in [BeamEvent.X0 + 50.0, BeamEvent.X1 - 50.0]:
		post(0.04, top - 0.1, dark, g, Vector3(Gymnast.x3(x), (top - 0.1) / 2.0, 0))
		box(Vector3(0.12, 0.04, 0.8), dark, g, Vector3(Gymnast.x3(x), 0.02, 0))
	box(Vector3(7.4, 0.12, 2.2), mat("#ffb81c", 0.85), g, Vector3(Gymnast.x3(440.0), 0.06, 0))
	g.add_child(marks_root)


func _build_floor() -> void:
	var g: Node3D = groups.floor
	var half := FloorEvent.HALF * SF
	box(Vector3(2 * half + 0.6, 0.02, 2 * half + 0.6), mat("#26357a"), g, Vector3(0, 0.01, 0))
	box(Vector3(2 * half, 0.04, 2 * half), mat("#2f6fe4", 0.9), g, Vector3(0, 0.02, 0))
	var white := mat("#ffffff")
	var inner := half - 0.12
	box(Vector3(2 * inner, 0.045, 0.05), white, g, Vector3(0, 0.025, -inner))
	box(Vector3(2 * inner, 0.045, 0.05), white, g, Vector3(0, 0.025, inner))
	box(Vector3(0.05, 0.045, 2 * inner), white, g, Vector3(-inner, 0.025, 0))
	box(Vector3(0.05, 0.045, 2 * inner), white, g, Vector3(inner, 0.025, 0))
	# judges' table
	box(Vector3(0.6, 0.7, 2.6), mat("#26357a"), g, Vector3(-half - 1.2, 0.35, 0))
	for k in 4:
		Gymnast.put(Gymnast.sphere(0.13, 12), mat("#f1c39b"), g, Vector3(-half - 1.65, 0.95, -0.9 + k * 0.6))


## White card with a pink arrow, for the signs above the beam's spots.
func arrow_texture(dir: String) -> ImageTexture:
	if _arrows.has(dir):
		return _arrows[dir]
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rot: float = {"U": 0.0, "R": PI / 2.0, "D": PI, "L": -PI / 2.0}.get(dir, 0.0)
	# a drawn shape: its line (same model as the pancartes), in the box's middle
	var line := PackedVector2Array()
	if Gestures.is_shape(dir):
		for p: Vector2 in Gestures.MODELS[dir][0]:
			line.append((p - Vector2(0.5, 0.5)) * 0.56)
	var shape := PackedVector2Array([Vector2(0, -0.5), Vector2(0.42, -0.05), Vector2(0.16, -0.05), Vector2(0.16, 0.45),
		Vector2(-0.16, 0.45), Vector2(-0.16, -0.05), Vector2(-0.42, -0.05)])
	var pink := Color("#ff4f9a")
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) / n - 0.5, (y + 0.5) / n - 0.5)
			var edge := maxf(absf(p.x), absf(p.y))
			var c := Color(0, 0, 0, 0)
			if edge < 0.47:
				c = pink if edge > 0.41 else Color.WHITE
				if line.is_empty():
					if Geometry2D.is_point_in_polygon(p.rotated(-rot) * 1.3, shape):
						c = pink
				else:
					for i in range(1, line.size()):
						if p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])) < 0.055:
							c = pink
							break
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_arrows[dir] = tex
	return tex


# ------------------------------------------------------------------ per frame

## hype: 0 (sitting) to 1 (jumping); clock: seconds.
func set_crowd(hype: float, clock: float) -> void:
	crowd_mat.set_shader_parameter("hype", hype)
	crowd_mat.set_shader_parameter("clock", clock)


func update(ev: GymEvent, t: float) -> void:
	# vault: the springboard lights up during the take-off window
	var lit := false
	if ev is VaultEvent:
		var v := ev as VaultEvent
		lit = v.phase == "run" and absf(v.x - VaultEvent.BOARD_X) < v.board_window()
	board_mat.emission = Color("#3a8a3a") if lit else Color.BLACK

	# bars: green arc where the next move must be made
	zone.visible = false
	if ev is BarsEvent:
		var b := ev as BarsEvent
		var cd := b.current()
		if b.phase == "swing" and not cd.is_empty():
			var z: float = b.zone_angle()
			var inz := b.in_zone()
			var bp := b.bar_pos()
			zone.visible = true
			zone.position = Vector3(Gymnast.x3(bp.x), Gymnast.y3(bp.y), 0)
			# the body points along (sin θ, -cos θ): angle θ - π/2 in the side view
			zone.rotation.z = (z - PI / 2.0) - 0.6
			zone_mat.albedo_color.a = 0.95 if inz else 0.4
			zone.scale = Vector3.ONE * (1.05 if inz else 1.0)

	# beam: coloured pads, light columns and signs on each spot
	if ev is BeamEvent:
		if marks_for != ev:
			_build_marks(ev as BeamEvent)
		var bm := ev as BeamEvent
		var pulse := 0.5 + 0.5 * sin(t * 8.0)
		for i in marks.size():
			var m: Dictionary = marks[i]
			var cd: Dictionary = bm.cards[i]
			# one sign per place: a spot waits until an earlier one at the same place is done
			# (the dismount and the first half-turn are both at the end of the beam)
			var hidden := false
			for j in i:
				var other: Dictionary = bm.cards[j]
				if not other.done and absf(float(other.at) - float(cd.at)) < 5.0:
					hidden = true
			m.node.visible = not cd.done and not hidden
			# the sign and the name only on the next two spots (with the passes there and back,
			# all of them at once made a jumble: Guillaume wants to see the next move, not all)
			var soon: bool = i - bm.idx <= 1
			(m.sign as Sprite3D).visible = soon
			(m.label as Label3D).visible = soon
			var cur := i == bm.idx
			var inz := cur and bm.on_mark(cd)
			var col := Color("#3ddc5a") if inz else (Color("#ffb81c") if cur else Color("#ff4f9a"))
			(m.pad as StandardMaterial3D).albedo_color = col
			var cm: StandardMaterial3D = m.col
			cm.albedo_color = Color(col, (0.45 + 0.2 * pulse) if inz else (0.28 if cur else 0.1))
			var s := (0.56 + 0.05 * pulse) if inz else (0.46 if cur else 0.3)
			(m.sign as Sprite3D).pixel_size = s / 96.0
			(m.sign as Sprite3D).modulate.a = 1.0 if cur else 0.55
			(m.label as Label3D).modulate.a = 1.0 if cur else 0.55


func _build_marks(ev: BeamEvent) -> void:
	marks_for = ev
	for c in marks_root.get_children():
		c.queue_free()
	marks.clear()
	var top := Gymnast.y3(BeamEvent.BEAM_Y)
	for cd: Dictionary in ev.cards:
		var node := Node3D.new()
		node.position.x = Gymnast.x3(cd.at)
		marks_root.add_child(node)
		var ln := 2.0 * ev.zone_half(cd) * Gymnast.S3
		var pad := unshaded(Color("#ff4f9a"))
		box(Vector3(ln, 0.03, 0.2), pad, node, Vector3(0, top + 0.016, 0))
		var white := unshaded(Color.WHITE)
		for dx: float in [-ln / 2.0, ln / 2.0]:
			box(Vector3(0.025, 0.035, 0.22), white, node, Vector3(dx, top + 0.018, 0))
		var colm := unshaded(Color(1, 0.31, 0.6, 0.18))
		colm.no_depth_test = false
		var cmesh := Gymnast.cyl(ln / 2.0, ln / 2.0, 1.25, 20)
		cmesh.cap_top = false
		cmesh.cap_bottom = false
		var colmi := Gymnast.put(cmesh, colm, node, Vector3(0, top + 0.63, 0))
		colmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sign := Sprite3D.new()
		sign.texture = arrow_texture(cd.dir)
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.no_depth_test = true
		sign.shaded = false
		sign.position = Vector3(0, top + 1.08, 0)
		node.add_child(sign)
		var label := Label3D.new()
		label.text = cd.name
		label.font_size = 40
		label.outline_size = 10
		label.pixel_size = 0.004
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position = Vector3(0, top + 0.8, 0)
		node.add_child(label)
		marks.append({"node": node, "pad": pad, "col": colm, "sign": sign, "label": label})
