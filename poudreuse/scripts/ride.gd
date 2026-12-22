class_name Ride
extends Node3D
## Roaming the whole station on skis (Guillaume, 2026-12-21: "I don't want to pick a slope. I
## want to roam in the station, all slopes available, and challenge starts when I cross flags";
## "don't bother with slalom poles from now"). SKI on the map drops the skier at the top of the
## village's gondola. Every piste is groomed and open (`Station`); at its top stand two flags with
## its number: going through them starts its challenge, a timed run to a finish arch at its end
## (lost if the skier leaves the piste). Ski into a lift's bottom station to ride it up (a quick
## "teleport", as Guillaume asked for téléskis). In the village the skis skate faster.
##
## Around the skier: detailed snow (4 m grid, groomed where the pistes are, rock where too steep),
## firs and edge poles, streamed in 64 m chunks built on worker threads; further out, the map's
## own mountain and firs, sunk under the detailed disc by a vertex shader so they never show
## through. The skier, steering and chase camera are the ski prototype's.

signal ended                     # back to the map

const GameScript := preload("res://scripts/game.gd")   # its progressive steering

const CELL := 4.0                # detailed terrain spacing (m)
const CHUNK := 16                # cells per chunk side (64 m)
const RADIUS := 380.0            # detailed terrain round the skier
const KEEP := 500.0              # chunks further than this are dropped
const POLE_STEP := 24.0
# Guillaume (2026-12-21, on build 1011): "a more toy-like vibe, right now the skier is lost in the
# immensity of the mountain, feels slow". So: a big toy skier, a camera close behind it, the game
# running a bit faster than life (PACE), and the view widening with wind streaks as speed builds.
# Builds 1013-1015 shrank the station 3x round the skier (a "toy" scale); on build 1015 he
# asked to "rollback the ratio skier/mountain" and for "the skier to look like a realistic
# skier": the skier is a life-size person on a life-size mountain again. From his reference shot
# (a high camera looking down the slope, the skier small, the valley below filling the frame) the
# camera sits high behind and looks down past the skier; close enough that the snow rushes by.
const CAM_BACK := 11.0           # camera (m), standing still...
const CAM_UP := 12.0
const CAM_BACK_FAST := 7.0       # ...and at FAST: it drops in behind the skier, the snow rushing
const CAM_UP_FAST := 5.5         # under it (Guillaume on build 1016: "the impression of speed is low")
const SHAKE := 0.07              # m of judder at FAST (more on rollers and in powder)
const LOOK_AHEAD := 7.0
const LOOK_DOWN := 2.0
const CAM_TURN := 3.0
const BOT_FAST := 23.0            # the bot's speed (m/s) on open pistes...
const BOT_ROLLERS := 13.0         # ...and before the biggest rollers
const PACE := 1.25               # physics runs this much faster than the clock
const FOV_SLOW := 58.0
const FOV_FAST := 82.0           # at FAST m/s
const FAST := 28.0
const SIGN_AT := 22.0            # a piste's signpost stands this far down it (m)
const CHEVRON_STEP := 22.0       # chevrons on the snow from a station to the start flags (m)
const CHEVRONS_TO := 420.0
const BOARD := 30.0              # m from a lift's bottom station to get on
const OFF_PISTE := 70.0          # m from the challenge's line: the challenge is lost
const SKATE := 9.0               # the follower bot skates up to this on gentle groomed snow (m/s)
const SKATE_PUSH := 1.6          # m/s^2 of the bot's skating
# Guillaume (on build 1015): "when there is no slope I can alternate left right to skate in the
# snow". The player skates by hand: each switch from one side to the other (within SKATE_GAP s)
# on gentle snow is a push of SKATE_KICK m/s, up to SKATE_TOP.
const SKATE_KICK := 1.3
const SKATE_TOP := 10.0
const SKATE_GAP := 0.8
const SKATE_FALL := 0.15         # steepest fall line (grade) you'd skate on
const GROOMED := Color(0.92, 0.94, 0.99)
const SNOW := Color(0.8, 0.85, 0.95)
const SNOW_SHADE := Color(0.66, 0.74, 0.9)

const FAR_SHADER := """
shader_type spatial;
uniform vec2 center;
uniform float inner;
uniform float outer;
uniform float sink = 40.0;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y -= sink * (1.0 - smoothstep(inner, outer, distance(w.xz, center)));
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
"""

const FAR_FIR_SHADER := """
shader_type spatial;
uniform vec2 center;
uniform float outer;
void vertex() {
	vec2 o = MODEL_MATRIX[3].xz;
	VERTEX *= step(outer, distance(o, center));
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.38;
	SPECULAR = 0.6;
}
"""

var view: MountainView
var mountain: Mountain
var resort: Resort
var station: Station
var skier: Skier
var body: SkierBody
var cam: Camera3D
var challenge := -1              # the piste being raced, or -1 when roaming
var time := 0.0                  # the challenge's clock
var best := {}                   # piste -> best time (this session)
var autoplay := false            # the follower bot skis (tests, screenshots)
var bot_piste := 0               # which piste the bot follows
var _cam_dir := Vector3.FORWARD
var _touches := {}               # index -> x
var _order: Array = []
var _chunks := {}                # Vector2i -> Node3D (built)
var _queue: Array = []           # Vector2i being built on the workers
var _built: Array = []
var _task := -1
var _snow_mat: ShaderMaterial
var _fir_mat: StandardMaterial3D
var _pole_mat: StandardMaterial3D
var _fir_mesh: ArrayMesh
var _pole_mesh: ArrayMesh
var _far_mat: ShaderMaterial
var _far_fir_mat: ShaderMaterial
var _finish: Node3D
var _cam_f := 0.0
var _shake_t := 0.0
var _track_root: Node3D          # the ski trace left in the snow: a ring of ribbon blocks
var _track_mat: StandardMaterial3D
var _track_mis: Array = []       # MeshInstance3D per block
var _track_block := 0            # the block growing now
var _track_pts: Array = []       # its cross-sections: [centre, across, up, starts afresh]
var _track_from := Vector2.INF   # world (x, z) of the last cross-section
var _off_t := 0.0
var _lift_cool := 0.0
var _last_side := 0.0            # the side last held (skating: left and right in turn)
var _side_t := 9.0               # seconds since a side was last held
var _carve_t := 0.0
var cam_hold := false            # tools: leave the camera where it was put
var _ui: Control
var _chip: PanelContainer
var _chip_label: Label
var _clock: Label
var _speed: Label
var _callout: Label
var _callout_t := 0.0
var _toast: PanelContainer
var _toast_t := 0.0


func _init(v: MountainView) -> void:
	view = v
	mountain = v.mountain
	resort = v.resort
	station = Station.new(mountain, resort)
	autoplay = OS.get_environment("POUDREUSE_AUTOPLAY") == "1"


func _ready() -> void:
	_materials()
	_far()
	_flags()
	_signposts()
	_lifts()
	body = SkierBody.new()
	body.name = "Skier"
	add_child(body)
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = FOV_SLOW
	cam.near = 0.5
	cam.far = 9000.0
	add_child(cam)
	_track_layer()
	cam.make_current()
	_hud()
	start_on_top()


## Where the game starts (Guillaume, on build 1015: "no menu, start on a flat patch at the top
## of the mountain"): standing still on the platform of the highest lift station, beside its hut,
## facing down the valley. Skating (left, right, left) gets the skier going.
func start_on_top() -> void:
	var top := ""
	for name in resort.stations:
		if top == "" or resort.stations[name].y > resort.stations[top].y:
			top = name
	var at3: Vector3 = resort.stations[top]
	var at := Vector2(at3.x, at3.z)
	# facing the easiest piste that leaves from here, its signpost and chevrons in sight
	var first := -1
	for k in resort.pistes.size():
		if resort.pistes[k].from == top and (first < 0 or resort.pistes[k].level < resort.pistes[first].level):
			first = k
	var aim := mountain.village if first < 0 else station.point(first, 60.0)
	var down := (aim - at).normalized()
	at += Vector2(-down.y, down.x) * 16.0            # beside the hut, the piste in front
	down = (aim - at).normalized()
	skier = Skier.new(station, at, 0.0)
	skier.heading = atan2(down.x, down.y)
	if first >= 0:
		var p: Dictionary = resort.pistes[first]
		say("%d %s  ↓" % [first + 1, p.name], 3.5)
	_last_side = 0.0
	_player_skis()
	_lift_cool = 3.0
	stream(true)
	_snap_camera()


## The player's skier can come to a stop (the bot keeps a little speed).
func _player_skis() -> void:
	if not autoplay:
		skier.min_speed = 0.0
		skier.speed = maxf(skier.speed, 0.0)


## Off a lift at its top station, skis pointing down the slope; the snow round it built now.
func arrive(l: Dictionary) -> void:
	var b: Vector3 = l.b
	var at := Vector2(b.x, b.z)
	var g := station.grad(at.x, at.y)
	if g.length() > 0.001:
		at -= g.normalized() * 40.0      # down the slope, clear of the hut
	skier = Skier.new(station, at, 3.0)
	_player_skis()
	_lift_cool = 3.0
	stream(true)
	_snap_camera()
	say(l.name, 1.8)


# The snow up close (Guillaume on build 1016: "the impression of speed is low", and the wind
# streaks "seem fake"): the speed shows in the snow itself rushing under the skis. Soft blotches
# (8 m), a fine grain and glints that catch the sun, and on the pistes the groomer's corduroy:
# ridges 25 cm apart along the run (COLOR.a = how groomed, UV = the piste's direction).
const SNOW_SHADER := """
shader_type spatial;
render_mode specular_disabled;
uniform sampler2D blotches : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 xz = wpos.xz;
	vec3 col = COLOR.rgb * texture(blotches, xz / 8.0).rgb;
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	// corduroy on the pistes
	vec2 d = UV;
	if (dot(d, d) > 0.01) {
		vec2 across = normalize(vec2(-d.y, d.x));
		float w = dot(xz, across) / 0.25;
		float rib = abs(fract(w) - 0.5) * 2.0;
		float fade = 1.0 - smoothstep(30.0, 140.0, dist);
		col *= 1.0 - 0.06 * smoothstep(0.6, 1.0, rib) * COLOR.a * fade;
	}
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
"""


# --- the world round the skier --------------------------------------------------------------

func _materials() -> void:
	_snow_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SNOW_SHADER
	_snow_mat.shader = sh
	_snow_mat.set_shader_parameter("blotches", World.snow_texture())
	_fir_mat = World.toy(Color.WHITE)
	_fir_mat.vertex_color_use_as_albedo = true
	_pole_mat = World.toy(Color.WHITE)
	_pole_mat.vertex_color_use_as_albedo = true
	_fir_mesh = World.fir_mesh()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	World._cone(st, 0.0, 1.9, 0.09, Color.WHITE, 8, 0.09)
	World._cone(st, 1.9, 2.35, 0.22, Color.WHITE, 10, 0.0)
	World._cone(st, 1.9, 1.6, 0.22, Color.WHITE, 10, 0.0)
	st.index()
	st.generate_normals()
	_pole_mesh = st.commit()


## Builds the chunks round the skier that are missing (all at once, waiting, when `now`; else a
## batch on the workers, picked up when done), and drops the far ones.
func stream(now := false) -> void:
	var size := CELL * CHUNK
	var p := world_pos()
	if _task >= 0:
		if not now and not WorkerThreadPool.is_group_task_completed(_task):
			return
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
		_adopt()
	for c in _chunks.keys():
		if Vector2((c.x + 0.5) * size, (c.y + 0.5) * size).distance_to(p) > KEEP:
			_chunks[c].queue_free()
			_chunks.erase(c)
	var want := []
	var r := ceili(RADIUS / size) + 1
	var pc := Vector2i(floori(p.x / size), floori(p.y / size))
	for dj in range(-r, r + 1):
		for di in range(-r, r + 1):
			var c := pc + Vector2i(di, dj)
			if _chunks.has(c):
				continue
			var d := Vector2((c.x + 0.5) * size, (c.y + 0.5) * size).distance_to(p)
			if d < RADIUS + size * 0.71:
				want.append([d, c])
	if want.is_empty():
		return
	want.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_queue = []
	for w in want.slice(0, 1000 if now else 48):
		_queue.append(w[1])
	_built = []
	_built.resize(_queue.size())
	_task = WorkerThreadPool.add_group_task(_chunk, _queue.size(), -1, true, "ride terrain")
	if now:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
		_adopt()


## Finished chunks become nodes (main thread): snow, firs (also remembered for collisions), poles.
func _adopt() -> void:
	for k in _queue.size():
		var c: Vector2i = _queue[k]
		var b: Array = _built[k]
		var node := Node3D.new()
		node.name = "Chunk_%d_%d" % [c.x, c.y]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b[0]
		arr[Mesh.ARRAY_NORMAL] = b[1]
		arr[Mesh.ARRAY_COLOR] = b[2]
		arr[Mesh.ARRAY_TEX_UV] = b[6]
		arr[Mesh.ARRAY_INDEX] = b[3]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = _snow_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # mounds cast long shadows
		node.add_child(mi)
		var firs: Array = []
		for t in b[4]:
			station.remember(t[0], t[1], t[2])
			if t[2] != Vector2.INF:
				firs.append(t[3])
		if not firs.is_empty():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _fir_mesh
			mm.instance_count = firs.size()
			for i in firs.size():
				mm.set_instance_transform(i, firs[i])
			var fmi := MultiMeshInstance3D.new()
			fmi.multimesh = mm
			fmi.material_override = _fir_mat
			node.add_child(fmi)
		var poles: Array = b[5]
		if not poles.is_empty():
			var pm := MultiMesh.new()
			pm.transform_format = MultiMesh.TRANSFORM_3D
			pm.use_colors = true
			pm.mesh = _pole_mesh
			pm.instance_count = poles.size()
			for i in poles.size():
				pm.set_instance_transform(i, poles[i][0])
				pm.set_instance_color(i, poles[i][1])
			var pmi := MultiMeshInstance3D.new()
			pmi.multimesh = pm
			pmi.material_override = _pole_mat
			pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(pmi)
		add_child(node)
		_chunks[c] = node
	_queue = []
	_built = []


## One chunk (worker thread, no caches touched): heights on a (CHUNK + 3)^2 grid (a ring more
## for the normals), colours, triangles, the firs of the tree cells whose corner lies in it, and
## the edge poles of the pistes through it.
func _chunk(k: int) -> void:
	var c: Vector2i = _queue[k]
	var n := CHUNK + 1
	var x0 := c.x * CHUNK * CELL
	var z0 := c.y * CHUNK * CELL
	var x1 := x0 + CHUNK * CELL
	var z1 := z0 + CHUNK * CELL
	var w := n + 2
	var h := PackedFloat32Array()
	var groomed := PackedFloat32Array()
	h.resize(w * w)
	groomed.resize(w * w)
	for j in w:
		for i in w:
			var x := x0 + (i - 1) * CELL
			var z := z0 + (j - 1) * CELL
			var g := station.groom(x, z)
			h[j * w + i] = g.y if g.x >= 1.0 else lerpf(station.snow(x, z), g.y, g.x)
			groomed[j * w + i] = smoothstep(0.75, 1.0, g.x)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for j in range(1, n + 1):
		for i in range(1, n + 1):
			var y := h[j * w + i]
			var hl := h[j * w + i - 1]
			var hr := h[j * w + i + 1]
			var hu := h[(j - 1) * w + i]
			var hd := h[(j + 1) * w + i]
			var nrm := Vector3(hl - hr, 2.0 * CELL, hu - hd).normalized()
			verts.append(Vector3(x0 + (i - 1) * CELL, y, z0 + (j - 1) * CELL))
			norms.append(nrm)
			var dip := clampf((hl + hr + hu + hd) * 0.25 - y, 0.0, 1.5)
			var col := SNOW.lerp(SNOW_SHADE, dip * 0.25)
			var rk := Mountain.rockiness(y, nrm)
			if rk > 0.0:
				col = col.lerp(MountainView.ROCK[posmod(int(floor(y / 14.0)), 3)], rk)
			var gr := groomed[j * w + i]
			col = col.lerp(GROOMED, gr)
			col.a = gr
			cols.append(col)
			var dir := Vector2.ZERO
			if gr > 0.0:
				var vx := x0 + (i - 1) * CELL
				var vz := z0 + (j - 1) * CELL
				var nr := station.near(vx, vz)
				if nr[0] >= 0:
					dir = station.direction(nr[0], nr[3])
			uvs.append(dir)
	var idx := PackedInt32Array()
	for j in CHUNK:
		for i in CHUNK:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var trees := []
	var tc := Station.TREE_CELL
	for tj in range(ceili(z0 / tc), ceili(z1 / tc)):
		for ti in range(ceili(x0 / tc), ceili(x1 / tc)):
			var t := station.tree_compute(ti, tj)
			var xf := Transform3D()
			if t != Vector2.INF:
				var s := lerpf(1.5, 2.3, Mountain.rnd(ti, tj, 24))
				var bs := Basis(Vector3.UP, Mountain.rnd(ti, tj, 25) * TAU).scaled(Vector3(s, s, s))
				xf = Transform3D(bs, Vector3(t.x, station.snow(t.x, t.y) - 0.3, t.y))
			trees.append([ti, tj, t, xf])
	var poles := []
	for pk in station.lines.size():
		var line: Dictionary = station.lines[pk]
		var pts: PackedVector2Array = line.pts
		var along: PackedFloat32Array = line.along
		var colour: Color = MountainView.ZONES[resort.pistes[pk].level]
		var next := POLE_STEP
		for i in range(1, pts.size() - 1):
			if along[i] < next:
				continue
			next += POLE_STEP
			var q := pts[i]
			if q.x < x0 - 20.0 or q.x >= x1 + 20.0 or q.y < z0 - 20.0 or q.y >= z1 + 20.0:
				continue
			var d := (pts[i + 1] - pts[i - 1]).normalized()
			var side := Vector2(d.y, -d.x) * (Station.HALF_W + 1.5)
			for s in [side, -side]:
				var e: Vector2 = q + s
				if e.x < x0 or e.x >= x1 or e.y < z0 or e.y >= z1 or _inside_other(pk, e):
					continue
				var g := station.groom(e.x, e.y)
				var y := g.y if g.x >= 1.0 else lerpf(station.snow(e.x, e.y), g.y, g.x)
				poles.append([Transform3D(Basis.IDENTITY, Vector3(e.x, y - 0.1, e.y)), colour])
	_built[k] = [verts, norms, cols, idx, trees, poles, uvs]


## True when e is on another piste's snow (no edge pole in the middle of a run).
func _inside_other(pk: int, e: Vector2) -> bool:
	for r in station.near_all(e.x, e.y):
		if r[0] != pk and r[1] < Station.HALF_W:
			return true
	return false


const TRACK_STEP := 0.7          # world metres between the trace's cross-sections
const TRACK_BLOCK := 96           # cross-sections per mesh block (the last one is rebuilt as it grows)
const TRACK_BLOCKS := 48          # blocks kept (the oldest is reused): ~3 km of trace
# The trace's cross-section (Guillaume on build 1016: "I want to feel the thickness of the snow,
# and I want the skis to push it on the side"; on 1017: "I see big rectangles when I should see a
# nice trace"): two pressed ski lines in a floor, soft walls, a rounded berm of pushed snow each
# side. Across -1..1 (times the half width), up 0..1 (times the berm).
const GROOVE := [[-1.15, 0.0], [-0.98, 0.3], [-0.84, 0.62], [-0.72, 0.5], [-0.6, 0.18], [-0.5, 0.02],
	[-0.32, -0.04], [-0.14, 0.02], [0.14, 0.02], [0.32, -0.04], [0.5, 0.02], [0.6, 0.18],
	[0.72, 0.5], [0.84, 0.62], [0.98, 0.3], [1.15, 0.0]]
const GROOVE_FLOOR := Color(0.8, 0.85, 0.96)
const GROOVE_LINE := Color(0.72, 0.79, 0.93)
const GROOVE_CREST := Color(0.95, 0.97, 1.0)


func _track_layer() -> void:
	_track_mat = StandardMaterial3D.new()
	_track_mat.vertex_color_use_as_albedo = true
	_track_mat.roughness = 1.0
	_track_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_track_root = Node3D.new()
	_track_root.name = "Tracks"
	add_child(_track_root)


## The snow's height as drawn (the terrain mesh, CELL m triangles), not the exact surface the
## skis run on: what lies on the snow (the trench) must sit on what the eye sees.
func mesh_height(x: float, z: float) -> float:
	var i := floorf(x / CELL)
	var j := floorf(z / CELL)
	var fx := x / CELL - i
	var fz := z / CELL - j
	var h00 := _drawn(i * CELL, j * CELL)
	var h10 := _drawn((i + 1.0) * CELL, j * CELL)
	var h01 := _drawn(i * CELL, (j + 1.0) * CELL)
	if fx + fz <= 1.0:
		return h00 + (h10 - h00) * fx + (h01 - h00) * fz
	var h11 := _drawn((i + 1.0) * CELL, (j + 1.0) * CELL)
	return h11 + (h01 - h11) * (1.0 - fx) + (h10 - h11) * (1.0 - fz)


func _drawn(x: float, z: float) -> float:
	var g := station.groom(x, z)
	return g.y if g.x >= 1.0 else lerpf(station.snow(x, z), g.y, g.x)


## One cross-section of the trace each TRACK_STEP m, joined to the last into one smooth ribbon.
func _lay_tracks() -> void:
	var here := world_pos()
	if skier.air or skier.crashed():
		_track_from = Vector2.INF
		return
	if _track_from != Vector2.INF:
		var step := here - _track_from
		if step.length() < TRACK_STEP:
			return
		if step.length() > TRACK_STEP * 12.0:      # a lift, a teleport: start afresh
			_track_from = Vector2.INF
	var fresh := _track_from == Vector2.INF
	var d := skier.dir() if fresh else (here - _track_from).normalized()
	var n := station.normal(here.x, here.y)
	var fwd := Vector3(d.x, 0, d.y)
	fwd = (fwd - n * fwd.dot(n)).normalized()
	var side := n.cross(fwd).normalized()          # the skier's left
	# deeper snow, a wider trench and higher berms; a hard turn at speed (or a skid) shifts and
	# widens it to the outside, where the snow is thrown
	var soft := smoothstep(Station.PACKED, Station.POWDER, skier.depth)
	var dig := absf(skier.steer) * smoothstep(6.0, 20.0, skier.speed) + minf(skier.skid, 1.0) * 0.6
	var half := 0.22 + soft * 0.24 + dig * 0.08
	var berm := 0.012 + soft * 0.15 + dig * 0.02
	var out := -1.0 if skier.steer > 0.0 else 1.0  # +steer turns right: the outside is the left
	var at := here + Vector2(side.x, side.z) * out * dig * 0.08
	var c := Vector3(at.x, mesh_height(at.x, at.y) + 0.02, at.y)
	_track_pts.append([c, side * half, n * berm, fresh])
	_track_from = here
	_build_track_block()
	if _track_pts.size() >= TRACK_BLOCK:
		# the block is full: it stays as built; the next one starts from its last cross-section
		_track_pts = [_track_pts[_track_pts.size() - 1]]
		_track_block = (_track_block + 1) % TRACK_BLOCKS
		return


func _build_track_block() -> void:
	while _track_mis.size() <= _track_block:
		var mi := MeshInstance3D.new()
		mi.material_override = _track_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_track_root.add_child(mi)
		_track_mis.append(mi)
	var mi: MeshInstance3D = _track_mis[_track_block]
	if _track_pts.size() < 2:
		mi.mesh = null
		return
	var m := GROOVE.size()
	# the cross-section's normals, in (across, up) units
	var pn := []
	for i in m:
		var a: Array = GROOVE[maxi(i - 1, 0)]
		var b: Array = GROOVE[mini(i + 1, m - 1)]
		pn.append(Vector2(-(b[1] - a[1]), b[0] - a[0]))
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for r in _track_pts.size():
		var t: Array = _track_pts[r]
		var c: Vector3 = t[0]
		var sv: Vector3 = t[1]
		var uv: Vector3 = t[2]
		for i in m:
			var g: Array = GROOVE[i]
			verts.append(c + sv * g[0] + uv * g[1])
			var q: Vector2 = pn[i]
			norms.append((sv.normalized() * q.x * uv.length() + uv.normalized() * q.y * sv.length()).normalized())
			var h: float = g[1]
			var col := GROOVE_LINE.lerp(GROOVE_FLOOR, clampf((h + 0.04) / 0.06, 0.0, 1.0))
			if h > 0.05:
				col = GROOVE_FLOOR.lerp(GROOVE_CREST, clampf(h / 0.6, 0.0, 1.0))
			if absf(g[0]) > 1.1:
				col = GROOMED
			cols.append(col)
		if r > 0 and not t[3]:
			var a0 := (r - 1) * m
			var b0 := r * m
			for i in m - 1:
				idx.append_array([a0 + i, a0 + i + 1, b0 + i, a0 + i + 1, b0 + i + 1, b0 + i])   # clockwise from above
	if idx.is_empty():
		mi.mesh = null
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mi.mesh = mesh


## The map's mountain beyond the detailed disc: its grid and firs, sunk under the disc.
func _far() -> void:
	var src: MeshInstance3D = view._terrain_mi
	_far_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FAR_SHADER
	_far_mat.shader = sh
	var mi := MeshInstance3D.new()
	mi.name = "Far"
	mi.mesh = src.mesh
	mi.material_override = _far_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 100.0
	add_child(mi)
	var src_firs: MultiMeshInstance3D = view._scene.get_node("Firs")
	_far_fir_mat = ShaderMaterial.new()
	var fs := Shader.new()
	fs.code = FAR_FIR_SHADER
	_far_fir_mat.shader = fs
	var fmi := MultiMeshInstance3D.new()
	fmi.name = "FarFirs"
	fmi.multimesh = src_firs.multimesh
	fmi.material_override = _far_fir_mat
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fmi)


func _far_follow() -> void:
	var c := world_pos()
	_far_mat.set_shader_parameter("center", c)
	_far_mat.set_shader_parameter("inner", RADIUS - 30.0)
	_far_mat.set_shader_parameter("outer", RADIUS + 20.0)
	_far_fir_mat.set_shader_parameter("center", c)
	_far_fir_mat.set_shader_parameter("outer", RADIUS + 30.0)


## Two flags at the top of every piste, in its colour, with its number and name on a sign.
func _flags() -> void:
	var root := Node3D.new()
	root.name = "Flags"
	add_child(root)
	for k in resort.pistes.size():
		var p: Dictionary = resort.pistes[k]
		var c: Color = MountainView.ZONES[p.level]
		var g := station.start_gate(k)
		var d := station.direction(k, station.starts[k])
		for e in g:
			var y := station.height(e.x, e.y)
			var post := World.knob_post(4.5, 0.12, Color.WHITE, c)
			post.position = Vector3(e.x, y - 0.2, e.y)
			root.add_child(post)
			var flag := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(1.6, 1.3, 0.06)
			flag.mesh = pm
			flag.material_override = World.toy(c)
			flag.position = Vector3(e.x, y + 3.7, e.y)
			flag.rotation = Vector3(0, atan2(d.x, d.y) + PI * 0.5, -PI * 0.5)
			root.add_child(flag)
		var mid: Vector2 = (g[0] + g[1]) * 0.5
		var sign := Label3D.new()
		sign.text = "%d  %s" % [k + 1, p.name]
		sign.font = UI.font(800)
		sign.font_size = 64
		sign.pixel_size = 0.03
		sign.outline_size = 18
		sign.modulate = c if p.level < 3 else Color("1d2733")
		sign.outline_modulate = Color.WHITE
		sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sign.position = Vector3(mid.x, station.height(mid.x, mid.y) + 6.0, mid.y)
		sign.visibility_range_end = 450.0
		root.add_child(sign)


## Way-finding (Guillaume on build 1016: "when on the flat patch I can't see where I'm supposed
## to go"): at every station, a signpost per piste leaving it (its number and name, in its
## colour, standing where it sets off) and chevrons painted on the snow in the piste's colour,
## every CHEVRON_STEP m from the station down to the piste's start flags.
func _signposts() -> void:
	var root := Node3D.new()
	root.name = "Signposts"
	add_child(root)
	var arrow := PrismMesh.new()
	arrow.size = Vector3(2.6, 2.2, 0.05)
	for k in resort.pistes.size():
		var p: Dictionary = resort.pistes[k]
		var c: Color = MountainView.ZONES[p.level]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = c
		mat.roughness = 0.8
		var at := station.point(k, SIGN_AT)
		var post := World.knob_post(3.2, 0.1, Color.WHITE, c)
		var side := station.direction(k, SIGN_AT)
		var off := Vector2(-side.y, side.x) * (Station.HALF_W - 3.0)
		post.position = Vector3(at.x + off.x, station.height(at.x + off.x, at.y + off.y) - 0.2, at.y + off.y)
		root.add_child(post)
		var sign := Label3D.new()
		sign.text = "%d  %s  ↓" % [k + 1, p.name]
		sign.font = UI.font(800)
		sign.font_size = 56
		sign.pixel_size = 0.025
		sign.outline_size = 16
		sign.modulate = c if p.level < 3 else Color("1d2733")
		sign.outline_modulate = Color.WHITE
		sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sign.position = post.position + Vector3(0, 3.8, 0)
		sign.visibility_range_end = 300.0
		root.add_child(sign)
		var until := minf(station.starts[k], CHEVRONS_TO)
		var s := 10.0
		while s < until:
			var q := station.point(k, s)
			var d := station.direction(k, s)
			var n := station.normal(q.x, q.y)
			var fwd := Vector3(d.x, 0, d.y)
			fwd = (fwd - n * fwd.dot(n)).normalized()
			var right := fwd.cross(n).normalized()
			var mi := MeshInstance3D.new()
			mi.mesh = arrow
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# the prism lies flat on the snow, its point down the piste
			mi.transform = Transform3D(Basis(right, fwd, -n), Vector3(q.x, station.height(q.x, q.y) + 0.06, q.y))
			mi.visibility_range_end = 250.0
			root.add_child(mi)
			s += CHEVRON_STEP


## The lifts at ski scale: two cables on yellow pylons, a hut at each end, a sign at the bottom.
func _lifts() -> void:
	var root := Node3D.new()
	root.name = "Lifts"
	add_child(root)
	var dark := World.toy(Color("1d2733"))
	var yellow := World.toy(Color("f2b632"))
	var red := World.toy(Color("e8453c"))
	for l in resort.lifts:
		var a: Vector3 = l.a
		var b: Vector3 = l.b
		a.y = station.height(a.x, a.z)
		b.y = station.height(b.x, b.z)
		var flat := Vector2(b.x - a.x, b.z - a.z)
		var side := Vector3(flat.y, 0, -flat.x).normalized() * 2.5
		var up := 11.0
		for s in [side, -side]:
			var cable := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.12, 0.12, a.distance_to(b))
			cable.mesh = box
			cable.material_override = dark
			cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(cable)
			cable.look_at_from_position((a + b) * 0.5 + Vector3(0, up, 0) + s, b + Vector3(0, up, 0) + s, Vector3.UP)
		var pylons := int(a.distance_to(b) / 120.0)
		for k in range(1, pylons + 1):
			var p := a.lerp(b, float(k) / (pylons + 1))
			var g := station.height(p.x, p.z)
			var top := p.y + up
			if top - g < 3.0:
				continue
			var post := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.35
			cyl.bottom_radius = 0.5
			cyl.height = top - g + 1.0
			cyl.radial_segments = 8
			post.mesh = cyl
			post.material_override = yellow
			post.position = Vector3(p.x, (g + top) * 0.5, p.z)
			root.add_child(post)
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(6.0, 0.4, 0.4)
			bar.mesh = bm
			bar.material_override = yellow
			bar.position = Vector3(p.x, top, p.z)
			bar.rotation.y = atan2(flat.x, flat.y) + PI * 0.5
			root.add_child(bar)
		for end in [a, b]:
			var hut := MeshInstance3D.new()
			var hb := BoxMesh.new()
			hb.size = Vector3(10, 7, 14)
			hut.mesh = hb
			hut.material_override = red if l.kind == "gondola" else yellow
			hut.position = end + Vector3(0, 3.0, 0)
			hut.rotation.y = atan2(flat.x, flat.y)
			root.add_child(hut)
		var sign := Label3D.new()
		sign.text = l.name
		sign.font = UI.font(800)
		sign.font_size = 64
		sign.pixel_size = 0.03
		sign.outline_size = 18
		sign.modulate = UI.INK
		sign.outline_modulate = Color.WHITE
		sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sign.position = a + Vector3(0, 11.0, 0)
		sign.visibility_range_end = 450.0
		root.add_child(sign)


# --- skiing ----------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if skier == null:
		return
	var before := world_pos()
	var steer := steer_input()
	if autoplay:
		skate(skier, station, dt * PACE)
	else:
		skate_by_hand(steer, dt)
	skier.step(dt * PACE, steer)
	_carve_feel(dt)
	for ev in skier.events:
		if ev[0] == "crash":
			var why: String = ev[1] if ev.size() > 1 else ""
			say({"edge": "Caught an edge!", "landing": "Bad landing!"}.get(why, "Ouch!"), 1.4)
			_buzz(120)
	skier.events.clear()
	if skier.crashed():
		return
	var here := world_pos()
	var k := station.crossed_start(before, here)
	if k >= 0:
		start_challenge(k)
	if challenge >= 0:
		time += dt
		if station.finished(challenge, here):
			finish_challenge()
		else:
			var o := station.on_piste(challenge, here)
			_off_t = _off_t + dt if o[0] > OFF_PISTE else 0.0
			if _off_t > 1.5:
				say("Off the piste: challenge lost", 2.0)
				end_challenge()
	_lift_cool -= dt
	if _lift_cool <= 0.0 and challenge < 0:     # a race ends at its finish, not in a lift
		for l in resort.lifts:
			var a: Vector3 = l.a
			if Vector2(a.x, a.z).distance_to(here) < BOARD:
				take_lift(l)
				break


func start_challenge(k: int) -> void:
	end_challenge()
	challenge = k
	time = 0.0
	_off_t = 0.0
	var p: Dictionary = resort.pistes[k]
	_chip_label.text = "%d  %s" % [k + 1, p.name]
	var sb := UI.box(MountainView.ZONES[p.level], 24)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_chip.add_theme_stylebox_override("panel", sb)
	_chip.visible = true
	_clock.visible = true
	_finish = _finish_arch(k)
	say("GO!", 1.0)
	_buzz(40)


func finish_challenge() -> void:
	var k := challenge
	var p: Dictionary = resort.pistes[k]
	var record: bool = not best.has(k) or time < best[k]
	var big := _time_text(time)
	var small := "no fall" if skier.crashes == 0 else ("1 fall" if skier.crashes == 1 else "%d falls" % skier.crashes)
	if record and best.has(k):
		small = "New best!  ·  " + small
	elif best.has(k):
		small = "best %s  ·  %s" % [_time_text(best[k]), small]
	if record:
		best[k] = time
	toast("%d  %s" % [k + 1, p.name], big, small, MountainView.ZONES[p.level])
	_buzz(60)
	end_challenge()


func end_challenge() -> void:
	challenge = -1
	if skier:
		skier.crashes = 0
	_chip.visible = false
	_clock.visible = false
	if _finish:
		_finish.queue_free()
		_finish = null


## Up a lift: straight to its top (the lift is a teleport).
func take_lift(l: Dictionary) -> void:
	if challenge >= 0:
		end_challenge()
	arrive(l)


## The steering: the newest finger held (progressive, as in the prototype), else the keys.
func steer_input() -> float:
	if autoplay:
		return bot_steer(skier, station, bot_piste)
	if not _order.is_empty():
		return GameScript.steer_at(_touches[_order[-1]], get_viewport().get_visible_rect().size.x)
	var s := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		s -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		s += 1.0
	return s


## On a piste's flats (catwalks, traverses) and through the village the skier skates: a push
## up to SKATE m/s, never on the steep.
static func skate(s: Skier, st: Station, dt: float) -> void:
	if s.crashed() or s.air or s.speed >= SKATE:
		return
	var p := s.pos
	var on := st.near(p.x, p.y)
	var village := p.distance_to(st.mountain.village) < Mountain.VILLAGE_RADIUS
	if on[1] < Station.HALF_W or village:
		var fall: float = -st.grad(p.x, p.y).dot(s.dir())
		if fall < 0.15:
			s.speed = minf(s.speed + SKATE_PUSH * dt, SKATE)


## The player's skating: alternate left and right on gentle snow, each switch is a push.
func skate_by_hand(steer: float, dt: float) -> void:
	var side := signf(steer) if absf(steer) > 0.2 else 0.0
	if side == 0.0:
		_side_t += dt
		return
	if side != _last_side and _last_side != 0.0 and _side_t < SKATE_GAP and can_skate():
		skier.speed = minf(maxf(skier.speed, 1.0) + SKATE_KICK, maxf(SKATE_TOP, skier.speed))
		body.stride(side)
		_buzz(15)
	_last_side = side
	_side_t = 0.0


## Gentle enough under the skis to skate (not in the air, not after a fall, not too fast).
func can_skate() -> bool:
	if skier.crashed() or skier.air or skier.speed >= SKATE_TOP:
		return false
	return -station.grad(skier.pos.x, skier.pos.y).dot(skier.dir()) < SKATE_FALL


## Feeling the snow in a turn (Guillaume: "I want to feel the snow when I'm turning"): the
## harder and faster the carve, the more the phone hums, in short ticks like edges biting.
func _carve_feel(dt: float) -> void:
	var bite := absf(skier.steer) * smoothstep(5.0, 22.0, skier.speed)
	if skier.air or skier.crashed() or bite < 0.25:
		_carve_t = 0.0
		return
	_carve_t -= dt
	if _carve_t <= 0.0:
		_buzz(int(6 + 14 * bite))
		_carve_t = lerpf(0.22, 0.09, bite)


## A follower: aims at piste k's line a little ahead (further when fast), steers like a finger.
## Before rollers it checks its speed as a good skier would: pushing the turn past what the
## edges hold (a skid scrubs speed), never so far that an edge catches.
static func bot_steer(s: Skier, st: Station, k: int) -> float:
	var p := s.pos
	var aim := st.ahead_of(k, p, 10.0 + s.speed * 0.5)
	var d := aim - p
	var want := atan2(d.x, d.y)
	var steer := clampf(wrapf(s.heading - want, -PI, PI) * 2.5, -1.0, 1.0)
	var o := st.on_piste(k, p)
	var target := lerpf(BOT_FAST, BOT_ROLLERS, clampf(st.rolls_ahead(k, o[1], 20.0 + s.speed * 3.0) / 0.8, 0.0, 1.0))
	if s.speed > target and not s.air:
		var cap := Skier.GRIP * Skier.CATCH * 0.8 / (maxf(s.speed, 1.0) * Skier.TURN)
		var push := clampf((s.speed - target) * 0.25, 0.0, cap)
		var side := signf(steer) if absf(steer) > 0.02 else 1.0
		steer = side * clampf(maxf(absf(steer), push), 0.0, maxf(cap, absf(steer)))
	return steer


## Where the skier is on the full-size station.
func world_pos() -> Vector2:
	return skier.pos


## Puts the skier just above piste k's start flags, heading down it (tests, screenshots).
func put_at_start(k: int, ahead := -8.0) -> void:
	var at := station.point(k, station.starts[k] + ahead)
	skier = Skier.new(station, at, 6.0)
	var d := station.direction(k, station.starts[k] + ahead)
	skier.heading = atan2(d.x, d.y)
	bot_piste = k
	stream(true)
	_snap_camera()


func _process(dt: float) -> void:
	if skier == null:
		return
	stream()
	_far_follow()
	_lay_tracks()
	body.pose(skier, dt)
	if not skier.air:
		# stand on the snow as drawn (the mesh's triangles round off the small mounds)
		body.global_position.y += mesh_height(skier.pos.x, skier.pos.y) - skier.height()
	if not cam_hold:
		_place_camera(dt)
	var f := smoothstep(4.0, FAST, skier.speed)
	cam.fov = lerpf(cam.fov, lerpf(FOV_SLOW, FOV_FAST, f), 1.0 - exp(-3.0 * dt))
	_clock.text = _time_text(time)
	_speed.text = "%d km/h" % int(skier.speed * 3.6)
	if _callout_t > 0.0:
		_callout_t -= dt
		_callout.modulate.a = clampf(_callout_t * 3.0, 0.0, 1.0)
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast.modulate.a = clampf(_toast_t * 2.0, 0.0, 1.0)
		_toast.visible = _toast_t > 0.0


func _snap_camera() -> void:
	_cam_dir = Vector3(skier.dir().x, 0, skier.dir().y)
	_place_camera(1.0)
	body.pose(skier, 1.0)
	_far_follow()


func _place_camera(dt: float) -> void:
	var p := Vector3(skier.pos.x, skier.height(), skier.pos.y)
	var d := Vector3(skier.dir().x, 0, skier.dir().y)
	_cam_dir = _cam_dir.slerp(d, 1.0 - exp(-CAM_TURN * dt)).normalized()
	var f := smoothstep(6.0, FAST, skier.speed) if not skier.crashed() else 0.0
	_cam_f = lerpf(_cam_f, f, 1.0 - exp(-1.5 * minf(dt, 1.0)))
	var at := p + -_cam_dir * lerpf(CAM_BACK, CAM_BACK_FAST, _cam_f) + Vector3.UP * lerpf(CAM_UP, CAM_UP_FAST, _cam_f)
	at.y = maxf(at.y, station.height(at.x, at.z) + 3.0)
	# the snow under the skis shakes the camera a little: more fast, on rollers, in powder
	_shake_t += dt * (20.0 + skier.speed)
	var rough := _cam_f * (1.0 + skier.depth * 4.0 + absf(skier.vy) * 0.08) * SHAKE
	var jit := Vector3(sin(_shake_t * 1.7) + 0.5 * sin(_shake_t * 4.3), sin(_shake_t * 2.3 + 1.0) + 0.5 * sin(_shake_t * 5.9), 0.0) * rough
	cam.global_position = at + jit
	cam.look_at(p + _cam_dir * LOOK_AHEAD - Vector3.UP * LOOK_DOWN + jit * 0.5, Vector3.UP)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position.x
			_order.erase(e.index)
			_order.append(e.index)
		else:
			_touches.erase(e.index)
			_order.erase(e.index)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and _touches.has(e.index):
		_touches[e.index] = e.position.x
		get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		quit()
	elif what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)


## Back to the map.
func quit() -> void:
	ended.emit()


func _buzz(ms: int) -> void:
	if OS.has_feature("android") or OS.has_feature("ios"):
		Input.vibrate_handheld(ms)


static func _time_text(t: float) -> String:
	return "%d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]


## Two red posts and a FINISH banner across piste k's end (only while it is raced).
func _finish_arch(k: int) -> Node3D:
	var s: float = station.lines[k].length - Station.FINISH_AT
	var p := station.point(k, s)
	var d := station.direction(k, s)
	var side := Vector2(d.y, -d.x) * (Station.HALF_W + 1.0)
	var y := station.height(p.x, p.y)
	var arch := Node3D.new()
	arch.name = "Finish"
	add_child(arch)
	for o in [side, -side]:
		var q: Vector2 = p + o
		var post := World.knob_post(6.0, 0.35, Color("e8453c"), Color.WHITE)
		post.position = Vector3(q.x, station.height(q.x, q.y) - 0.2, q.y)
		arch.add_child(post)
	var banner := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(side.length() * 2.0, 1.6, 0.25)
	banner.mesh = box
	banner.material_override = World.toy(Color("e8453c"))
	banner.position = Vector3(p.x, y + 5.2, p.y)
	banner.rotation.y = atan2(d.x, d.y)
	arch.add_child(banner)
	for face in [1.0, -1.0]:
		var lab := Label3D.new()
		lab.text = "FINISH"
		lab.font = UI.font(800)
		lab.font_size = 120
		lab.pixel_size = 0.009
		lab.position = Vector3(0, 0, 0.14 * face)
		lab.rotation.y = 0.0 if face < 0.0 else PI
		banner.add_child(lab)
	return arch


# --- overlay ---------------------------------------------------------------------------------

func _hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	var vs := view.get_viewport().get_visible_rect().size
	var top := float(DisplayServer.get_display_safe_area().position.y) if OS.has_feature("mobile") else 0.0
	_chip = PanelContainer.new()
	_chip.name = "Chip"
	_chip_label = UI.label("", 30, 800, Color.WHITE)
	_chip.add_child(_chip_label)
	_chip.position = Vector2(28, top + 32)
	_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip.visible = false
	_ui.add_child(_chip)
	_clock = _outlined("0:00.0", 64, 14)
	_clock.position = Vector2(30, top + 92)
	_clock.visible = false
	_speed = _outlined("", 30, 10)
	_speed.position = Vector2(34, vs.y - 90)
	var stop := UI.button("MAP", false)        # the map, its update button, SKI to start again
	stop.name = "Stop"
	stop.custom_minimum_size = Vector2(150, 88)
	stop.pressed.connect(quit)
	_ui.add_child(stop)
	stop.position = Vector2(vs.x - 28 - 150, top + 28)
	_callout = _outlined("", 52, 16)
	_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout.size = Vector2(680, 80)
	_callout.position = Vector2(vs.x * 0.5 - 340, top + 300)
	var hint := _outlined("Hold left or right to turn  ·  left, right, left to skate\nGo through a piste's flags to race it", 26, 10)
	hint.name = "Hint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.size = Vector2(680, 80)
	hint.position = Vector2(vs.x * 0.5 - 340, vs.y - 200)
	var tw := create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(hint, "modulate:a", 0.0, 1.0)
	_toast = PanelContainer.new()
	_toast.name = "Result"
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_ui.add_child(_toast)


func _outlined(text: String, size: int, outline: int) -> Label:
	var l := UI.label(text, size, 800, Color.WHITE)
	l.add_theme_color_override("font_outline_color", UI.INK)
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(l)
	return l


func say(text: String, t: float) -> void:
	_callout.text = text
	_callout_t = t
	_callout.modulate.a = 1.0


## A challenge's result, on a card that fades by itself (the skier keeps going).
func toast(title: String, big: String, small: String, colour: Color) -> void:
	for c in _toast.get_children():
		c.queue_free()
	_toast.add_theme_stylebox_override("panel", UI.box(UI.PAPER, 32, colour))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.add_child(UI.label("FINISH  ·  " + title, 28, 800, colour))
	v.add_child(UI.label(big, 64, 800))
	v.add_child(UI.label(small, 26, 500, UI.SOFT))
	_toast.add_child(v)
	var vs := view.get_viewport().get_visible_rect().size
	_toast.custom_minimum_size = Vector2(vs.x - 56, 0)
	_toast.size = _toast.get_combined_minimum_size()
	_toast.position = Vector2(28, 230)
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast_t = 5.0
