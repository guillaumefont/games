extends SceneTree
## Of the nets the bake has drawn outside the bends of the hard runs, keeps what stands before rock or a precipice
## (`Mountain.danger`), and hangs others along the edge of every run, easy ones too, where the ground breaks away beside it
## (`Mountain.abyss`). In assets/mountain/nets.json:
##	godot --headless --path . --script tools/nets.gd


func _initialize() -> void:
	var m := Mountain.new()
	var drawn: Array = JSON.parse_string(FileAccess.get_file_as_string(Mountain.DIR + "mountain.json")).nets
	var kept := []
	var was := 0.0
	var now := 0.0
	for l: Array in drawn:
		var net := PackedVector2Array(l.map(func(q: Array) -> Vector2: return Vector2(q[0], q[1])))
		# out: away from the run it belongs to
		var mid := net[net.size() / 2]
		var near := Vector2.INF
		for r: Dictionary in m.info.pistes:
			for q: Array in r.line:
				if mid.distance_to(Vector2(q[0], q[1])) < mid.distance_to(near):
					near = Vector2(q[0], q[1])
		var out := PackedVector2Array()
		for i in net.size():
			var o := (net[mini(i + 1, net.size() - 1)] - net[maxi(i - 1, 0)]).normalized().orthogonal()
			out.append(o if o.dot(mid - near) > 0.0 else -o)
		was += net.size() * 3.0
		for one in m.needed(net, out):
			now += one.size() * 3.0
			kept.append(Array(one).map(func(p: Vector2) -> Array: return [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]))
	var edges := []
	var along := _edges(m, kept, edges)
	FileAccess.open(Mountain.DIR + "nets.json", FileAccess.WRITE).store_string(JSON.stringify({"bends": kept, "edges": edges}, "", false))
	print("%d m of net outside the bends, %d of them needed, in %d pieces" % [was, now, kept.size()])
	print("%d m along the edges, in %d pieces" % along)
	quit()


## Both edges of every run, 3 m at a time.
func _edges(m: Mountain, bends: Array, kept: Array) -> Array:
	var tasks := Challenges.new()
	root.add_child(tasks)
	tasks.setup(m)
	var there := {}                          # where the nets of the bends stand
	for net: Array in bends:
		for q: Array in net:
			there[Vector2i((Vector2(q[0], q[1]) / 6.0).floor())] = true
	var long := 0.0
	var pieces := 0
	for r: Dictionary in m.info.pistes:
		var line := PackedVector2Array(r.line.map(func(q: Array) -> Vector2: return Vector2(q[0], q[1])))
		var round_: Array = [] if r.clumps.is_empty() else Guide.past(r).map(func(q: Array) -> Vector2: return Vector2(q[0], q[1]))
		for side: float in [-1.0, 1.0]:
			var net := PackedVector2Array()
			var out := PackedVector2Array()
			for i in range(0, line.size() - 1):
				for k in 4:
					var a := (line[i + 1] - line[maxi(i - 1, 0)]).normalized().slerp((line[mini(i + 2, line.size() - 1)] - line[i]).normalized(), k / 4.0)
					var o := a.orthogonal() * side
					var p: Vector2 = line[i].lerp(line[i + 1], k / 4.0) + o * (r.half + 2.2)
					for q in round_:                         # further out where the way round a clump of trees comes close to the edge
						if q.distance_to(p) < 7.0:
							p += o * 5.0
							break
					if _clear(m, tasks, there, r, p) and (net.is_empty() or net[-1].distance_to(p) < 9.0):
						if net.is_empty() or (p - net[-1]).dot(a) > 1.2:        # (they bunch up on the inside of a bend)
							net.append(p)
							out.append(o)
						continue
					var done: Array = _hang(m, net, out, kept)
					long += done[0]
					pieces += done[1]
					net = PackedVector2Array()
					out = PackedVector2Array()
			var last := _hang(m, net, out, kept)
			long += last[0]
			pieces += last[1]
	return [long, pieces]


func _hang(m: Mountain, net: PackedVector2Array, out: PackedVector2Array, kept: Array) -> Array:
	var long := 0.0
	var n := 0
	for one in m.needed(net, out, true):
		for i in one.size() - 1:
			long += one[i].distance_to(one[i + 1])
		n += 1
		kept.append(Array(one).map(func(p: Vector2) -> Array: return [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]))
	return [long, n]


## Not where another net hangs, on another run, at a start or a lift, on a flat, or across the way to a target.
func _clear(m: Mountain, tasks: Challenges, there: Dictionary, r: Dictionary, p: Vector2) -> bool:
	for x in range(-1, 2):
		for y in range(-1, 2):
			if there.has(Vector2i((p / 6.0).floor()) + Vector2i(x, y)):
				return false
	if tasks._on_another(r.name, p, 1.5) or tasks._roofed(p, 3.0):
		return false
	for c in tasks.all:
		var off := p - Vector2(c.start.x, c.start.z)
		if off.length() < 60.0 and absf(off.dot(c.way)) < 12.0 + (28.0 if c.kind == Challenges.FLY and off.dot(c.way) > 0.0 else 0.0) and absf(off.dot(c.way.orthogonal())) < Challenges.GATE + Fences.GAP:
			return false
	for f: Array in Challenges.FLIGHTS:
		if f[4].any(func(q: Vector2) -> bool: return q.distance_to(p) < 20.0):
			return false
	for i in r.line.size() - 1:              # nor on its own next bend
		if Geometry2D.get_closest_point_to_segment(p, Vector2(r.line[i][0], r.line[i][1]), Vector2(r.line[i + 1][0], r.line[i + 1][1])).distance_to(p) < r.half + 1.0:
			return false
	for l: Dictionary in m.info.lifts:
		if Vector2(l.bottom[0], l.bottom[1]).distance_to(p) < 22.0:
			return false
	for f: Dictionary in m.info.flats:       # those have their own, see `Fences`
		for i in f.line.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, Vector2(f.line[i][0], f.line[i][1]), Vector2(f.line[i + 1][0], f.line[i + 1][1])).distance_to(p) < f.half + 2.0:
				return false
	return true
