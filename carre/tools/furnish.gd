extends SceneTree
## Finds the places for what a real station puts up along its runs (`Furniture` draws it): marker poles, snow guns, slow-down
## nets and signs before crossings, rows of fences on the steep open slopes above. In assets/mountain/furniture.json:
##	godot --headless --path . --script tools/furnish.gd

const POLES := 55.0                   # m from one pair of marker poles to the next
const GUNS := 95.0                    # m between snow guns

var m: Mountain
var lines := []                       # of each run: PackedVector2Array


func _initialize() -> void:
	m = Mountain.new()
	for p: Dictionary in m.info.pistes:
		lines.append(PackedVector2Array(p.line.map(func(q: Array) -> Vector2: return Vector2(q[0], q[1]))))
	var out := {"poles": _poles(), "guns": _guns(), "slow": _slow(), "fences": _fences(), "bridge": _bridge(), "closed": _closed()}
	FileAccess.open(Mountain.DIR + "furniture.json", FileAccess.WRITE).store_string(JSON.stringify(out, "", false))
	print(out.poles.size(), " marker poles, ", out.guns.size(), " snow guns, ", out.slow.size(), " slow-down places, ", out.fences.size(), " rows of fences, ", out.closed.size(), " ropes")
	quit()


## So many metres down a run: the place, and the way on.
func _at(k: int, d: float) -> Array:
	for i in lines[k].size() - 1:
		var long: float = lines[k][i].distance_to(lines[k][i + 1])
		if d <= long or i == lines[k].size() - 2:
			return [lines[k][i].lerp(lines[k][i + 1], d / long), (lines[k][i + 1] - lines[k][i]).normalized()]
		d -= long
	return []


func _long(k: int) -> float:
	var sum := 0.0
	for i in lines[k].size() - 1:
		sum += lines[k][i].distance_to(lines[k][i + 1])
	return sum


## The first place off the groomed snow to that side, INF where something else begins.
func _edge(k: int, p: Vector2, side: Vector2) -> Vector2:
	var half: float = m.info.pistes[k].half
	var d := half * 0.75
	while d < half + 14.0:
		var q := p + side * d
		if m.ground(q.x, q.y).b < 0.3:
			q = p + side * (d + 0.6)
			return q if _free(k, q) else Vector2.INF
		d += 0.5
	return Vector2.INF


## Nothing else near: another run, a flat, a lift, a jump, a tree, bare rock.
func _free(k: int, q: Vector2) -> bool:
	if m.ground(q.x, q.y).r > 0.4 or m.stands(q.x, q.y, 1.2) != Vector3.INF:
		return false
	for o in lines.size():
		if o != k and _off(lines[o], q) < m.info.pistes[o].half + 4.0:
			return false
	return _clear(q, 12.0)


func _clear(q: Vector2, by: float) -> bool:
	for f: Dictionary in m.info.flats:
		if _off(PackedVector2Array(f.line.map(func(a: Array) -> Vector2: return Vector2(a[0], a[1]))), q) < f.half + by:
			return false
	for l: Dictionary in m.info.lifts:
		if minf(q.distance_to(Vector2(l.bottom[0], l.bottom[1])), q.distance_to(Vector2(l.top[0], l.top[1]))) < 30.0 + by:
			return false
	for r: Dictionary in m.info.get("roads", []):
		for p: Array in r.line:
			if absf(p[0] - q.x) < 7.0 and absf(p[1] - q.y) < 7.0:
				return false
	if m.deck_over(q.x, q.y):
		return false
	for h: Dictionary in m.info.huts:
		if q.distance_to(Vector2(h.at[0], h.at[1])) < 24.0:
			return false
	return true


static func _off(line: PackedVector2Array, q: Vector2) -> float:
	var best := INF
	for i in line.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(q, line[i], line[i + 1]).distance_squared_to(q))
	return sqrt(best)


static func _round(v: float) -> float:
	return snappedf(v, 0.01)


func _poles() -> Array:
	var out := []
	for k in lines.size():
		var p: Dictionary = m.info.pistes[k]
		if p.kind == "cross":
			continue
		var long := _long(k)
		var n := int((long - 60.0) / POLES)
		for i in n:
			var at := _at(k, 50.0 + i * POLES)
			for s: float in [-1.0, 1.0]:
				var q := _edge(k, at[0], at[1].orthogonal() * s)
				if q != Vector2.INF:
					# the runs are numbered up from the foot, as the rescuers count
					out.append([_round(q.x), _round(q.y), ["blue", "red", "black"].find(p.color), n - i, 1 if s < 0.0 else 0, _round(atan2(at[1].x, at[1].y))])
	return out


func _guns() -> Array:
	var out := []
	for k in lines.size():
		var p: Dictionary = m.info.pistes[k]
		if p.kind in ["cross", "path", "ledge", "wing"] or p.color == "black":
			continue
		var long := _long(k)
		var side := 1.0
		var d := long * 0.45
		while d < long - 70.0:                    # only the lower half: there it is too warm to wait for snow
			var at := _at(k, d)
			var q := _edge(k, at[0], at[1].orthogonal() * side)
			if q != Vector2.INF and _free(k, q + at[1].orthogonal() * side * 2.5):
				q += at[1].orthogonal() * side * 2.0
				out.append([_round(q.x), _round(q.y), _round(atan2(-at[1].orthogonal().x * side, -at[1].orthogonal().y * side))])
				side = -side
			d += GUNS
	return out


## Where two runs cross, both of them going on: on each, short nets from its edges, staggered, and a sign.
func _slow() -> Array:
	var out := []
	for a in lines.size():
		for b in lines.size():
			if a == b or m.info.pistes[a].kind == "cross" or m.info.pistes[b].kind == "cross":
				continue
			var d := 0.0
			var last := -999.0
			var long := _long(a)
			for i in lines[a].size() - 1:
				var step: float = lines[a][i].distance_to(lines[a][i + 1])
				var gone := 0.0
				for j in lines[b].size() - 1:
					var x: Variant = Geometry2D.segment_intersects_segment(lines[a][i], lines[a][i + 1], lines[b][j], lines[b][j + 1])
					if x != null:
						var on: float = d + lines[a][i].distance_to(x)
						if on > 150.0 and on < long - 60.0 and gone > 50.0 and gone < _long(b) - 60.0 and on > last + 200.0 \
								and not m.info.get("decks", []).any(func(e: Dictionary) -> bool: return Vector2(e.at[0], e.at[1]).distance_to(x) < 45.0):
							last = on
							_slow_at(a, on, out)
					gone += lines[b][j].distance_to(lines[b][j + 1])
				d += step
	for r: Dictionary in m.info.get("roads", []):          # and before every road
		for i in range(1, r.line.size()):
			if r.line[i][3] != 1 or r.line[i - 1][3] == 1:
				continue
			var x := Vector2(r.line[i][0], r.line[i][1])
			for k in lines.size():
				if _off(lines[k], x) < m.info.pistes[k].half + 3.0:
					var on := 0.0
					var best := INF
					for s in range(0, int(_long(k)), 4):
						if _at(k, s)[0].distance_to(x) < best:
							best = _at(k, s)[0].distance_to(x)
							on = s
					if on > 110.0:
						_slow_at(k, on, out)
	return out


func _slow_at(k: int, on: float, out: Array) -> void:
	var one := {"run": m.info.pistes[k].name, "nets": [], "sign": []}
	var half: float = m.info.pistes[k].half
	for q: Array in [[52.0, -1.0], [38.0, 1.0]]:
		var at := _at(k, on - q[0])
		var side: Vector2 = at[1].orthogonal() * q[1]
		if _edge(k, at[0], side) == Vector2.INF:
			continue
		one.nets.append([_round(at[0].x + side.x * (half + 3.5)), _round(at[0].y + side.y * (half + 3.5)), _round(at[0].x + side.x * half * 0.80), _round(at[0].y + side.y * half * 0.80)])
	for s: float in [1.0, -1.0]:
		var at := _at(k, on - 72.0)
		var q := _edge(k, at[0], at[1].orthogonal() * s)
		if q != Vector2.INF:
			one.sign = [_round(q.x), _round(q.y), _round(atan2(at[1].x, at[1].y))]
			break
	if not one.nets.is_empty() or not one.sign.is_empty():
		out.append(one)


## A footbridge high over the run that is named after one, where its banks stand highest: [x, z, x, z, height of the deck].
func _bridge() -> Array:
	var k: int = range(lines.size()).filter(func(i: int) -> bool: return m.info.pistes[i].name == "La Passerelle")[0]
	var half: float = m.info.pistes[k].half
	var gates: Array = m.info.pistes[k].get("gates", [])
	var best := []
	for d in range(140, int(_long(k)) - 120, 3):
		var at := _at(k, d)
		var side: Vector2 = at[1].orthogonal() * (half + 15.0)
		var a: Vector2 = at[0] - side
		var b: Vector2 = at[0] + side
		if not _free(k, a) or not _free(k, b):
			continue
		if gates.any(func(q: Array) -> bool: return Vector2(q[0], q[1]).distance_to(at[0]) < 13.0):
			continue
		var low := m.height(at[0].x, at[0].y)
		var up := minf(m.height(a.x, a.y), m.height(b.x, b.y)) - low
		if best.is_empty() or up > best[0]:
			best = [up, a, b, maxf(low + 9.5, maxf(m.height(a.x, a.y), m.height(b.x, b.y)) + 1.2)]
	print("bridge, banks ", best[0], " m up at ", best[1])
	return [_round(best[1].x), _round(best[1].y), _round(best[2].x), _round(best[2].y), _round(best[3])]


## Rows of fences to hold the snow, on steep open slopes with a run or a house below them.
func _fences() -> Array:
	var sites := []
	var box: Vector2 = m.size * m.cell
	for x in range(80, int(box.x) - 80, 26):
		for y in range(80, int(box.y) - 80, 26):
			var p: Vector2 = m.origin + Vector2(x, y)
			if not _steep(p):
				continue
			var n := m.normal(p.x, p.y)
			var down := Vector2(n.x, n.z).normalized()
			var below := false                     # what are they for?
			for far in range(60, 260, 10):
				var q := p + down * far
				if m.ground(q.x, q.y).b > 0.6:
					below = true
					break
			if not below:
				continue
			var good := 0
			for a: float in [-36.0, -24.0, -12.0, 0.0, 12.0, 24.0, 36.0]:
				for b: float in [0.0, 20.0, 40.0, 60.0]:
					good += 1 if _steep(p + down * b + down.orthogonal() * a) else 0
			if good > 19:
				sites.append([good, p, down])
	sites.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var taken := []
	var out := []
	for s: Array in sites:
		if taken.size() >= 9:
			break
		if taken.any(func(q: Vector2) -> bool: return q.distance_to(s[1]) < 330.0):
			continue
		taken.append(s[1])
		for r in 5:
			var row := []
			var mid: Vector2 = s[1] + s[2] * (r * 17.0) + s[2].orthogonal() * (13.0 * sin(r * 2.4 + s[1].x))
			for way: float in [-1.0, 1.0]:         # from the middle out, level along the hill, to where it stops being steep
				var q := mid
				var half := []
				for i in 10:
					if not _steep(q):
						break
					half.append(q)
					var n := m.normal(q.x, q.y)
					q += Vector2(n.x, n.z).normalized().orthogonal() * way * 4.0
				if way < 0.0:
					half.reverse()
					row = half.slice(0, -1)
				else:
					row += half
			if row.size() > 5:
				out.append(row.map(func(q: Vector2) -> Array: return [_round(q.x), _round(q.y)]))
	return out


func _steep(p: Vector2) -> bool:
	if not m.inside(p.x, p.y, 40.0):
		return false
	var n := m.normal(p.x, p.y)
	if n.y > 0.84 or n.y < 0.70:
		return false
	var g := m.ground(p.x, p.y)
	if g.r > 0.25 or g.b > 0.02 or m.stands(p.x, p.y, 4.0) != Vector3.INF:
		return false
	for o in lines.size():
		if _near(o, p, m.info.pistes[o].half + 22.0):
			return false
	return _clear(p, 30.0)


func _near(o: int, p: Vector2, by: float) -> bool:
	for q: Vector2 in lines[o]:
		if q.distance_squared_to(p) < by * by:
			return true
	return false


## Where good snow beside a run leads down to a cliff further off than the nets look out for: a rope with flags on it, and a sign.
func _closed() -> Array:
	var may := []
	for k in lines.size():
		if m.info.pistes[k].kind in ["cross", "wing"]:
			continue
		for d in range(90, int(_long(k)) - 110, 12):
			for s: float in [-1.0, 1.0]:
				var rope := []
				for i in 5:
					var at := _at(k, d + i * 6.5)
					var q := _edge(k, at[0], at[1].orthogonal() * s)
					if q == Vector2.INF or m.net_across(q - at[1].orthogonal() * s * 5.0, q + at[1].orthogonal() * s * 9.0).size() > 0:
						break
					rope.append(q)
				if rope.size() < 5:
					continue
				var mid := _at(k, d + 13.0)
				var out: Vector2 = (mid[1].orthogonal() * s + mid[1] * 0.35).normalized()
				var rock := 0
				for far in range(4, 116, 4):
					var q: Vector2 = rope[2] + out * far
					if m.ground(q.x, q.y).r > 0.5:
						rock += 1 if far > 26 else 99
				var down: float = m.height(rope[2].x, rope[2].y) - m.height(rope[2].x + out.x * 70.0, rope[2].y + out.y * 70.0)
				if rock >= 4 and rock < 90 and down > 26.0:
					may.append([rock + down * 0.1, rope, atan2(mid[1].x, mid[1].y), s])
	may.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out := []
	for c: Array in may:
		if out.size() < 9 and out.all(func(o: Dictionary) -> bool: return Vector2(o.rope[2][0], o.rope[2][1]).distance_to(c[1][2]) > 320.0):
			out.append({"rope": c[1].map(func(q: Vector2) -> Array: return [_round(q.x), _round(q.y)]), "turn": _round(c[2])})
	return out
