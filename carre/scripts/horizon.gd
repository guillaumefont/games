class_name Horizon
extends RefCounted
## What hides behind the mountain's own ridges: from the camera one ray a degree goes out over the snow and keeps how high the
## hill has risen before it by then. A block of ground, of forest or a lift whose top lies under that all along is not
## drawn. A thread works it out every few metres, from a little above the camera, so that it holds until the next one.

const BINS := 360
const WIDE := 66                       # degrees to either side of where the camera looks
const RINGS := 46
const FIRST := 30.0                    # m to the first ring, each one further by `MORE`
const MORE := 1.105
const UP := 3.5                        # m above the camera, so nothing shows late
const AGAIN := 7.0                     # m gone on, or `TURN` turned, and it is worked out anew
const TURN := 0.93

var from := Vector3.INF                # where it was worked out from
var _high := PackedFloat32Array()      # BINS x RINGS: the steepest way up so far, as a tangent
var _next := PackedFloat32Array()
var _next_from := Vector3.INF
var _face := Vector2.ZERO
var _busy := false
var _done := false
var _task := -1
var _h: PackedByteArray
var _w := 0
var _d := 0
var _low := 0.0
var _corner := Vector2.ZERO
var _cell := 2.0
var _groups: Array[Group] = []
var _turn := 0
var fresh := false                     # a new one has just come in


func _init(m: Mountain) -> void:
	_h = m._h
	_w = m.size.x
	_d = m.size.y
	_low = m.low
	_corner = m.origin
	_cell = m.cell


## Once a frame: takes over what the thread has finished and sends it off again when the camera has moved.
func look(eye: Vector3, face: Vector3) -> void:
	fresh = false
	if _busy:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_busy = false
		_high = _next
		from = _next_from
		fresh = true
	if from != Vector3.INF and from.distance_squared_to(eye) > 3600.0:      # they have been put somewhere else
		from = Vector3.INF
	var way := Vector2(face.x, face.z).normalized()
	if from != Vector3.INF and from.distance_to(eye + Vector3(0, UP, 0)) < AGAIN and way.dot(_face) > TURN:
		return
	_face = way
	_next_from = eye + Vector3(0, UP, 0)
	if OS.has_feature("web"):          # no threads there: everything is drawn
		return
	_busy = true
	_task = WorkerThreadPool.add_task(_work.bind(_next_from, way), false, "horizon")


## The same, waited for: tests and pictures.
func now(eye: Vector3, face: Vector3) -> void:
	close()
	_face = Vector2(face.x, face.z).normalized()
	_next_from = eye + Vector3(0, UP, 0)
	_work(_next_from, _face)
	_high = _next
	from = _next_from


func close() -> void:
	if _busy:
		WorkerThreadPool.wait_for_task_completion(_task)
		_busy = false


func _work(eye: Vector3, way: Vector2) -> void:
	var out := PackedFloat32Array()
	out.resize(BINS * RINGS)
	out.fill(-INF)
	var mid := roundi(rad_to_deg(way.angle()))
	var ex := (eye.x - _corner.x) / _cell
	var ez := (eye.z - _corner.y) / _cell
	var ey := eye.y - _low
	var line := _w * 3
	for a in range(mid - WIDE, mid + WIDE + 1):
		var dx := cos(deg_to_rad(a)) / _cell
		var dz := sin(deg_to_rad(a)) / _cell
		var k := posmod(a, BINS) * RINGS
		var best := -INF
		var far := FIRST * 0.25
		var step := 6.0
		var ring := FIRST
		for r in RINGS:
			while far < ring:
				var i := int(ex + dx * far)
				var j := int(ez + dz * far)
				if i < 0 or j < 0 or i >= _w or j >= _d:
					far = INF
					break
				var t := ((_h.decode_u32(j * line + i * 3) & 0xffffff) / 256.0 - ey) / far
				if t > best:
					best = t
				far += step
			out[k + r] = best
			ring *= MORE
			step = maxf(6.0, ring * 0.035)
	_next = out


## Things that stand close together, hidden or shown together.
class Group:
	var box := AABB()
	var nodes: Array[VisualInstance3D] = []
	var layers := PackedInt32Array()
	var gone := false


## Takes charge of what stands about under `root`: stations, chalets, chairs, gates.
func watch(roots: Array[Node3D]) -> void:
	var cells := {}
	var all: Array[Node] = []
	for r in roots:
		all.append_array(r.find_children("*", "GeometryInstance3D", true, false))
	for c in all:
		var n := c as GeometryInstance3D
		if n.has_meta("moves") or n.get_parent().has_meta("moves"):
			continue
		var box := n.custom_aabb if n.custom_aabb.has_volume() else n.get_aabb()
		box = n.global_transform * box
		var wide := maxf(box.size.x, box.size.z)
		if wide > 520.0 or not box.has_surface():
			continue
		var size := 160.0 if wide < 170.0 else 520.0
		var mid := box.get_center()
		var k := Vector3i(floori(mid.x / size), floori(mid.z / size), int(size))
		if not cells.has(k):
			cells[k] = Group.new()
			cells[k].box = box
			_groups.append(cells[k])
		cells[k].box = cells[k].box.merge(box)
		cells[k].nodes.append(n)
		cells[k].layers.append(n.layers)


## A few of them each frame.
func sweep() -> void:
	for i in mini(40, _groups.size()):
		_turn = (_turn + 1) % _groups.size()
		var g := _groups[_turn]
		var gone := hides(g.box.position.x, g.box.position.z, maxf(g.box.size.x, g.box.size.z), g.box.end.y)
		if gone != g.gone:
			g.gone = gone
			for k in g.nodes.size():
				g.nodes[k].layers = 0 if gone else g.layers[k]


## Is everything up to `top` in this square hidden by what lies before it?
func hides(x: float, z: float, wide: float, top: float) -> bool:
	if from == Vector3.INF:
		return false
	var dx := maxf(maxf(x - from.x, from.x - x - wide), 0.0)
	var dz := maxf(maxf(z - from.z, from.z - z - wide), 0.0)
	var near := sqrt(dx * dx + dz * dz)
	if near < FIRST * MORE:
		return false
	var rise := top - from.y
	var t := rise / (near if rise > 0.0 else near + wide * 1.42)
	var r := mini(int(log(near / FIRST) / log(MORE)), RINGS - 1)
	var x1 := x - from.x
	var z1 := z - from.z
	var mid := atan2(z1 + wide * 0.5, x1 + wide * 0.5)
	var half := 0.0
	for c: Vector2 in [Vector2(x1, z1), Vector2(x1 + wide, z1), Vector2(x1, z1 + wide), Vector2(x1 + wide, z1 + wide)]:
		half = maxf(half, absf(angle_difference(mid, atan2(c.y, c.x))))
	for a in range(floori(rad_to_deg(mid - half)) - 1, ceili(rad_to_deg(mid + half)) + 2):
		if _high[posmod(a, BINS) * RINGS + r] <= t:
			return false
	return true
