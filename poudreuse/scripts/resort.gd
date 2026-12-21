class_name Resort
extends RefCounted
## The ski station laid out on a Mountain (Guillaume, 2026-12-21: "lay out like twenty ski slopes,
## staggered so they don't all go from the top to the bottom; some stop in the middle, go up
## further than the previous one; some are very steep, some quite wavy; take inspiration from real
## ski station maps", and "be sure that you can easily go from one side of the station to the
## other ... in multiple lifts").
##
## Like a real station: lifts climb in stages (village -> mid stations -> high stations -> the
## glacier), each side of the valley has its own sector, and the cirque at the back links them:
## from the top of either side a piste runs into the cirque, whose lifts reach the back crest, from
## which pistes run down to the other side. Node-free: stations are points (x, z) snapped onto the
## terrain, pistes are paths found on a height grid (A*, never uphill, never through rock or past
## 42 deg), each piste's colour comes from its steepest sustained 100 m, like a real piste map.

const STEP := 40.0               # path grid (m)
const MAX_DEG := 55.0            # never across ground steeper than this (cliffs)
const COLOURS := ["green", "blue", "red", "black"]
## 16 directions (with knight moves), so a piste can traverse a slope at a gentle angle.
const MOVES := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
	Vector2i(2, 1), Vector2i(2, -1), Vector2i(-2, 1), Vector2i(-2, -1),
	Vector2i(1, 2), Vector2i(1, -2), Vector2i(-1, 2), Vector2i(-1, -2)]

## Stations: name -> [across the valley (-1 left crest .. 1 right crest), z, kind]. Kind "top"
## snaps to the highest gentle spot nearby, "bottom" to the lowest, "mid" to the gentlest.
const STATIONS := {
	"village": [0.06, 3000.0, "bottom"],
	"jardin": [-0.2, 2650.0, "top"],
	"marmottes": [-0.45, 1900.0, "mid"],
	"crete_ouest": [-0.68, 900.0, "top"],
	"pre": [-0.22, 1150.0, "bottom"],
	"aiguille": [-0.66, -300.0, "top"],
	"soleil": [0.45, 2100.0, "mid"],
	"balcon": [0.68, 1300.0, "top"],
	"torrent": [0.22, 650.0, "bottom"],
	"dome": [0.66, -500.0, "top"],
	"lac": [0.0, -900.0, "bottom"],
	"col_ouest": [-0.5, -2450.0, "top"],
	"col_est": [0.45, -2350.0, "top"],
	"glacier": [0.15, -3450.0, "top"],
	"plan": [0.0, 1700.0, "bottom"],
}
## Lifts: [name, from, to, kind]. Kind is only looks: gondola, chair, drag.
const LIFTS := [
	["Télécabine des Marmottes", "village", "marmottes", "gondola"],
	["Télésiège du Soleil", "village", "soleil", "chair"],
	["Fil neige du Jardin", "village", "jardin", "drag"],
	["Télésiège de la Crête", "marmottes", "crete_ouest", "chair"],
	["Télésiège de l'Aiguille", "pre", "aiguille", "chair"],
	["Télésiège du Balcon", "soleil", "balcon", "chair"],
	["Télésiège du Dôme", "torrent", "dome", "chair"],
	["Téléski du Plan", "plan", "soleil", "drag"],
	["Télésiège du Col Ouest", "lac", "col_ouest", "chair"],
	["Télécabine du Col Est", "lac", "col_est", "gondola"],
	["Téléski du Glacier", "col_est", "glacier", "drag"],
]
## Pistes: [name, from, to, style]. Styles: cruise (stays near 12-24 deg), steep (seeks the
## steepest line), wavy (meanders through rolls and bowls).
const PISTES := [
	["Jardin des Neiges", "jardin", "village", "cruise"],
	["Les Marmottes", "marmottes", "village", "cruise"],
	["La Combe", "marmottes", "plan", "wavy"],
	["Le Mur Ouest", "crete_ouest", "marmottes", "steep"],
	["Les Sapins", "crete_ouest", "pre", "cruise"],
	["L'Aiguille", "aiguille", "pre", "steep"],
	["Les Ondulations", "aiguille", "marmottes", "wavy"],
	["Le Passage", "aiguille", "lac", "cruise"],
	["Le Soleil", "soleil", "village", "cruise"],
	["Les Bosses", "soleil", "plan", "wavy"],
	["Le Couloir", "balcon", "soleil", "steep"],
	["Le Balcon", "balcon", "torrent", "cruise"],
	["La Directe", "dome", "torrent", "steep"],
	["Le Vallon", "dome", "lac", "wavy"],
	["Le Grand Tour", "dome", "soleil", "cruise"],
	["Le Col Ouest", "col_ouest", "lac", "steep"],
	["La Traversée", "col_ouest", "pre", "cruise"],
	["Le Cirque", "col_est", "lac", "cruise"],
	["La Face Nord", "glacier", "col_est", "steep"],
	["Le Glacier", "glacier", "lac", "wavy"],
	["La Longue", "col_est", "torrent", "cruise"],
	["Le Fond de Vallée", "lac", "plan", "cruise"],
	["Le Retour", "plan", "village", "cruise"],
	["Le Chemin des Crêtes", "marmottes", "pre", "cruise"],
	["La Forêt", "soleil", "torrent", "cruise"],
	["Les Écureuils", "crete_ouest", "plan", "cruise"],
	["Le Belvédère", "dome", "plan", "cruise"],
]

var mountain: Mountain
var stations := {}               # name -> Vector3 (x, y, z) on the snow
var lifts: Array = []            # {name, from, to, kind, a: Vector3, b: Vector3}
var pistes: Array = []           # {name, from, to, style, path: PackedVector3Array, level: int, drop: float}
var _n := 0
var _h := PackedFloat32Array()   # height grid, STEP apart, from -HALF
var _deg := PackedFloat32Array() # terrain slope (degrees) per cell
var _rock := PackedByteArray()
var _wave: FastNoiseLite
var _paths := []                 # per piste, filled by the worker threads
var _rows := []


func _init(m: Mountain) -> void:
	mountain = m
	_grid()
	_wave = FastNoiseLite.new()
	_wave.seed = m.seed + 11
	_wave.frequency = 1.0 / 260.0
	for name in STATIONS:
		stations[name] = _snap(STATIONS[name])
	# a lift climbs at least 150 m: if its top landed too low, look further up for it
	for l in LIFTS:
		if stations[l[2]].y < stations[l[1]].y + 150.0:
			stations[l[2]] = _snap(STATIONS[l[2]], 700.0, stations[l[1]].y + 150.0)
	# every piste is traced on its own core (they only read the grid)
	_paths.resize(PISTES.size())
	var task := WorkerThreadPool.add_group_task(_trace_one, PISTES.size(), -1, true, "pistes")
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i in PISTES.size():
		var p: Array = PISTES[i]
		var path: PackedVector3Array = _paths[i]
		if path.size() < 2 or path[0].y - path[path.size() - 1].y < 25.0:
			continue             # no way down there on this mountain (or barely a slope)
		pistes.append({"name": p[0], "from": p[1], "to": p[2], "style": p[3], "path": path,
			"level": _level(path), "drop": path[0].y - path[path.size() - 1].y})
	# a station you cannot leave (no piste down, no lift up) is a dead end: close it, and the
	# lifts and pistes that lead there
	var closing := true
	while closing:
		closing = false
		for st in stations.keys():
			if st == "village":
				continue
			var out := false
			for p in pistes:
				if p.from == st:
					out = true
			for l in LIFTS:
				if l[1] == st and stations.has(l[2]):
					out = true
			if not out:
				stations.erase(st)
				closing = true
				pistes = pistes.filter(func(p: Dictionary) -> bool: return p.to != st)
	for l in LIFTS:
		if stations.has(l[1]) and stations.has(l[2]):
			lifts.append({"name": l[0], "from": l[1], "to": l[2], "kind": l[3],
				"a": stations[l[1]], "b": stations[l[2]]})


func _trace_one(i: int) -> void:
	var p: Array = PISTES[i]
	_paths[i] = _trace(stations[p[1]], stations[p[2]], p[3])


# --- grid -----------------------------------------------------------------------------

func _grid() -> void:
	_n = int(Mountain.SIZE / STEP) + 1
	_rows.resize(_n)
	var task := WorkerThreadPool.add_group_task(_grid_row, _n, -1, true, "resort grid")
	WorkerThreadPool.wait_for_group_task_completion(task)
	_h.clear()
	for row in _rows:
		_h.append_array(row)
	_rows.clear()
	_deg.resize(_n * _n)
	_rock.resize(_n * _n)
	for j in _n:
		for i in _n:
			var k := j * _n + i
			var nrm := Vector3(_at(i - 1, j) - _at(i + 1, j), 2.0 * STEP, _at(i, j - 1) - _at(i, j + 1)).normalized()
			_deg[k] = rad_to_deg(acos(nrm.y))
			_rock[k] = 1 if Mountain.rockiness(_h[k], nrm) > 0.5 else 0


func _grid_row(j: int) -> void:
	var row := PackedFloat32Array()
	row.resize(_n)
	for i in _n:
		row[i] = mountain.height(-Mountain.HALF + i * STEP, -Mountain.HALF + j * STEP)
	_rows[j] = row


func _at(i: int, j: int) -> float:
	return _h[clampi(j, 0, _n - 1) * _n + clampi(i, 0, _n - 1)]


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(roundi((p.x + Mountain.HALF) / STEP), 0, _n - 1), clampi(roundi((p.y + Mountain.HALF) / STEP), 0, _n - 1))


func _pos(c: Vector2i) -> Vector3:
	return Vector3(-Mountain.HALF + c.x * STEP, _h[c.y * _n + c.x], -Mountain.HALF + c.y * STEP)


## Where a station goes: from its place across the valley, the best spot within `reach` m (and
## above `above`).
func _snap(st: Array, reach := 320.0, above := -INF) -> Vector3:
	var z: float = st[1]
	var mid: Vector2 = mountain._axis_point(maxf(z, Mountain.CIRQUE.y))
	var width := lerpf(2700.0, 2100.0, smoothstep(1500.0, Mountain.HALF, z))
	var want := Vector2(mid.x + st[0] * width, z)
	var c0 := _cell(want)
	var best := c0
	var score := -INF
	var r := int(reach / STEP)
	for dj in range(-r, r + 1):
		for di in range(-r, r + 1):
			if di * di + dj * dj > r * r:
				continue
			var c := Vector2i(clampi(c0.x + di, 1, _n - 2), clampi(c0.y + dj, 1, _n - 2))
			var k := c.y * _n + c.x
			if _rock[k] == 1 or _h[k] < above:
				continue
			var s := 0.0
			match st[2]:
				"top":
					s = _h[k] - 40.0 * maxf(_deg[k] - 22.0, 0.0)
				"bottom":
					s = -_h[k] - 40.0 * maxf(_deg[k] - 12.0, 0.0)
				_:
					s = _h[k] * 0.5 - 30.0 * maxf(_deg[k] - 22.0, 0.0)
			s -= Vector2(di, dj).length() * 2.0       # stay near the plan
			if s > score:
				score = s
				best = c
	return _pos(best)


# --- pistes ---------------------------------------------------------------------------

## A piste from a to b: A* on the grid, downhill only (a metre of rise per step at most, for
## flat runs out), no rock, nothing past MAX_DEG; the style weighs each cell.
func _trace(a: Vector3, b: Vector3, style: String) -> PackedVector3Array:
	var s := _cell(Vector2(a.x, a.z))
	var g := _cell(Vector2(b.x, b.z))
	if _h[g.y * _n + g.x] >= _h[s.y * _n + s.x]:
		return PackedVector3Array()
	var lo := Vector2i(maxi(mini(s.x, g.x) - 25, 0), maxi(mini(s.y, g.y) - 25, 0))
	var hi := Vector2i(mini(maxi(s.x, g.x) + 25, _n - 1), mini(maxi(s.y, g.y) + 25, _n - 1))
	var w := hi.x - lo.x + 1
	var cost := PackedFloat32Array()
	cost.resize(w * (hi.y - lo.y + 1))
	cost.fill(INF)
	var from := PackedInt32Array()
	from.resize(cost.size())
	from.fill(-1)
	var heap_f := PackedFloat32Array()
	var heap_i := PackedInt32Array()
	var si := (s.y - lo.y) * w + (s.x - lo.x)
	cost[si] = 0.0
	_push(heap_f, heap_i, 0.0, si)
	var goal := (g.y - lo.y) * w + (g.x - lo.x)
	var found := false
	while heap_i.size() > 0:
		var cur := _pop(heap_f, heap_i)
		if cur == goal:
			found = true
			break
		var cx := cur % w + lo.x
		var cy := cur / w + lo.y
		var ch := _h[cy * _n + cx]
		for mv in MOVES:
			var dx: int = mv.x
			var dy: int = mv.y
			var nx := cx + dx
			var ny := cy + dy
			if nx < lo.x or ny < lo.y or nx > hi.x or ny > hi.y:
				continue
			var k := ny * _n + nx
			if _deg[k] > MAX_DEG:
				continue
			var len := STEP * Vector2(dx, dy).length()
			var rise := _h[k] - ch
			if rise > 30.0:
				continue             # pistes don't climb; a bump is groomed over, at a price
			var grade := rad_to_deg(atan2(-rise, len))
			var step := len * _weight(style, grade, _deg[k], nx, ny) + maxf(rise, 0.0) * 25.0
			if _rock[k] == 1:
				step += len * 6.0    # through rock only when there is no other way
			var ni := (ny - lo.y) * w + (nx - lo.x)
			var c := cost[cur] + step
			if c < cost[ni]:
				cost[ni] = c
				from[ni] = cur
				var hx := (g.x - nx) * STEP
				var hy := (g.y - ny) * STEP
				_push(heap_f, heap_i, c + 1.3 * sqrt(hx * hx + hy * hy), ni)   # greedy: fast, near enough
	if not found:
		return PackedVector3Array()
	var cells: Array[Vector2] = []
	var at := goal
	while at != -1:
		cells.push_front(Vector2(at % w + lo.x, at / w + lo.y))
		at = from[at]
	return _smooth(cells)


## Cost per metre: `grade` is how steeply the piste itself drops along this step (a traverse
## across a steep face is gentle), `deg` the slope of the ground there.
func _weight(style: String, grade: float, deg: float, i: int, j: int) -> float:
	var w := 1.0 + 0.15 * maxf(deg - 38.0, 0.0)        # avoid traversing near-cliffs
	match style:
		"steep":
			return w + 2.5 * (1.0 - smoothstep(20.0, 34.0, grade))
		"wavy":
			var n := _wave.get_noise_2d(i * STEP, j * STEP)
			return w + 3.0 * n * n + 0.1 * maxf(grade - 26.0, 0.0)
		_:
			# cruising: a green or blue line, zigzagging down steep ground
			return w + 1.2 * maxf(grade - 16.0, 0.0) + 0.05 * maxf(4.0 - grade, 0.0)


## Grid steps to a smooth line (Chaikin twice), every ~20 m, on the snow.
func _smooth(cells: Array[Vector2]) -> PackedVector3Array:
	var raw_pts: Array[Vector2] = []
	for c in cells:
		raw_pts.append(Vector2(-Mountain.HALF + c.x * STEP, -Mountain.HALF + c.y * STEP))
	# drop the grid's stair steps, keep the turns, then round them off
	var pts := _simplify(raw_pts, 30.0)
	for pass_ in 4:
		var out: Array[Vector2] = [pts[0]]
		for k in pts.size() - 1:
			out.append(pts[k].lerp(pts[k + 1], 0.25))
			out.append(pts[k].lerp(pts[k + 1], 0.75))
		out.append(pts[pts.size() - 1])
		pts = out
	# groomed: the snow along the piste smoothed over ~150 m, and never rising (bumps are cut
	# and filled into an even run), as a piste machine would
	var raw := PackedFloat32Array()
	for p in pts:
		raw.append(height(p.x, p.y))
	var res := PackedVector3Array()
	var low := INF
	var half := 15                 # points each side (~5 m apart)
	for k in pts.size():
		var sum := 0.0
		var cnt := 0
		for j in range(maxi(k - half, 0), mini(k + half, pts.size() - 1) + 1):
			sum += raw[j]
			cnt += 1
		low = minf(low, sum / cnt if k > 0 and k < pts.size() - 1 else raw[k])
		res.append(Vector3(pts[k].x, low, pts[k].y))
	return res


## Ramer-Douglas-Peucker: the fewest points within eps metres of the line.
static func _simplify(pts: Array[Vector2], eps: float) -> Array[Vector2]:
	if pts.size() < 3:
		return pts
	var a := pts[0]
	var b := pts[pts.size() - 1]
	var far := 0.0
	var at := 0
	for k in range(1, pts.size() - 1):
		var d := Geometry2D.get_closest_point_to_segment(pts[k], a, b).distance_to(pts[k])
		if d > far:
			far = d
			at = k
	if far <= eps:
		return [a, b]
	var left := _simplify(pts.slice(0, at + 1), eps)
	var right := _simplify(pts.slice(at), eps)
	left.resize(left.size() - 1)
	left.append_array(right)
	return left


## Height from the path grid (bilinear).
func height(x: float, z: float) -> float:
	var gx := clampf((x + Mountain.HALF) / STEP, 0.0, _n - 1.001)
	var gz := clampf((z + Mountain.HALF) / STEP, 0.0, _n - 1.001)
	var i := int(gx)
	var j := int(gz)
	return lerpf(lerpf(_at(i, j), _at(i + 1, j), gx - i), lerpf(_at(i, j + 1), _at(i + 1, j + 1), gx - i), gz - j)


## A piste's colour, as on a real map: its steepest sustained 300 m (green < 17 deg, blue < 24,
## red < 31, black beyond).
func _level(path: PackedVector3Array) -> int:
	var worst := 0.0
	var k0 := 0
	var run := 0.0
	for k in range(1, path.size()):
		run += Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z).length()
		while run > 300.0 and k0 < k:
			var flat := Vector2(path[k].x - path[k0].x, path[k].z - path[k0].z).length()
			worst = maxf(worst, rad_to_deg(atan2(path[k0].y - path[k].y, flat)))
			run -= Vector2(path[k0 + 1].x - path[k0].x, path[k0 + 1].z - path[k0].z).length()
			k0 += 1
	if worst < 17.0:
		return 0
	if worst < 24.0:
		return 1
	if worst < 31.0:
		return 2
	return 3


static func _push(f: PackedFloat32Array, ids: PackedInt32Array, key: float, id: int) -> void:
	f.append(key)
	ids.append(id)
	var k := f.size() - 1
	while k > 0:
		var p := (k - 1) / 2
		if f[p] <= f[k]:
			break
		var tf := f[p]
		f[p] = f[k]
		f[k] = tf
		var ti := ids[p]
		ids[p] = ids[k]
		ids[k] = ti
		k = p


static func _pop(f: PackedFloat32Array, ids: PackedInt32Array) -> int:
	var top := ids[0]
	var last := f.size() - 1
	f[0] = f[last]
	ids[0] = ids[last]
	f.resize(last)
	ids.resize(last)
	var k := 0
	while true:
		var l := k * 2 + 1
		var r := l + 1
		var m := k
		if l < last and f[l] < f[m]:
			m = l
		if r < last and f[r] < f[m]:
			m = r
		if m == k:
			break
		var tf := f[m]
		f[m] = f[k]
		f[k] = tf
		var ti := ids[m]
		ids[m] = ids[k]
		ids[k] = ti
		k = m
	return top


# --- the network ----------------------------------------------------------------------

## Stations reachable from `start` riding lifts up and pistes down.
func reachable(start: String) -> Dictionary:
	var seen := {start: true}
	var todo := [start]
	while todo.size() > 0:
		var at: String = todo.pop_back()
		for e in lifts + pistes:
			if e.from == at and not seen.has(e.to):
				seen[e.to] = true
				todo.append(e.to)
	return seen
