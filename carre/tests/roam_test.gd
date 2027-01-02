extends SceneTree
## The mountain: that the bake fits the runs, the ride on each kind of snow, spins, trees, lifts and
## challenges. Assumes nothing of the pictures.

const DT := 1.0 / 60.0
var fails := 0
var g: Game
var m: Mountain



## An even slope up towards -z.
class Climb extends Mountain:
	var up := 0.0
	func height(_x: float, z: float) -> float:
		return -z * up
	func normal(_x: float, _z: float) -> Vector3:
		return Vector3(0, 1, up).normalized()
	func ground(_x: float, _z: float) -> Color:      # a groomed run
		return Color(0, 0, 1, 0)
	func net_across(_a: Vector2, _b: Vector2) -> Array:
		return []
	func stands(_x: float, _z: float, _r: float) -> Vector3:
		return Vector3.INF


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	fails += 0 if cond else 1


func touch(x: float, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.pressed = down
	e.position = Vector2(x, 1300)
	root.push_input(e, true)


func _initialize() -> void:
	# a script that doesn't compile stops a test half way, without failing it
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			var made := load("res://scripts/" + f) as GDScript
			if not made or not made.can_instantiate():
				check(false, f + " compiles")
	if fails:
		print("roam_test: the game does not compile")
		quit(1)
		return
	# parts by name, to run them side by side: -- bake, snow (with airs and things), game
	var parts := OS.get_cmdline_user_args()
	m = Mountain.new()
	if parts.is_empty() or "bake" in parts:
		_bake()
		_stood()
	if parts.is_empty() or "snow" in parts:
		_snow()
		_air()
		_things()
	if parts.is_empty() or "game" in parts:
		await _game()
	print("roam_test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)


func _bake() -> void:
	print("the bake")
	check(m.info.pistes.size() == 34 and m.info.lifts.size() == 14, "%d runs, %d lifts" % [m.info.pistes.size(), m.info.lifts.size()])
	m.level = Mountain.LOW
	for p: Dictionary in m.info.pistes:
		var up := 0.0
		var blocked := 0
		var bare := 0
		var past := Guide.past(p)
		for i in range(1, p.line.size()):
			var a: Array = past[i - 1]
			var b: Array = past[i]
			up = maxf(up, _lies(p, b[0], b[1]) - _lies(p, a[0], a[1]))
			blocked += 1 if m.stands(b[0], b[1], 4.0) != Vector3.INF else 0
			var over := m.deck_over(b[0], b[1])
			bare += 1 if m.ground(b[0], b[1]).r > 0.4 and not (over and over[0].upper == p.name) else 0
		check(up < 2.0 and blocked == 0 and bare == 0, "%s goes down, with nothing standing on it (%.1f m up at most, %d trees, %d rocks)" % [p.name, up, blocked, bare])
		# no ripples: over any three metres of its middle it bends little, but at what is built on it
		var rough := 0
		for i in range(12, p.line.size() - 12):
			var q := Vector2(p.line[i][0], p.line[i][1])
			var w := (Vector2(p.line[i + 1][0], p.line[i + 1][1]) - q).normalized()
			if m.info.lips.any(func(l: Array) -> bool: return Vector2(l[0], l[1]).distance_to(q) < 60.0):
				continue
			if p.isles.any(func(c: float) -> bool: return absf(c - i * 12.0) < 48.0):      # the rock in its middle
				continue
			rough += 1 if absf(_lies(p, q.x + w.x * 3.0, q.y + w.y * 3.0) + _lies(p, q.x - w.x * 3.0, q.y - w.y * 3.0) - 2.0 * _lies(p, q.x, q.y)) > 0.55 else 0
		if p.kind == "cross":                    # its banks and rolls are what it is made of
			check(rough <= 6, "Le Cross has rolls (%d places), not a washboard" % rough)
			continue
		check(rough <= 2, "and is smooth but for its kickers (%d rough places)" % rough)
	# a black run is steep, a red one has pitches, and no blue is only a road down
	for p: Dictionary in m.info.pistes:
		if p.color == "blue":
			check(p.kind in ["kickers", "jumps", "slalom", "giant", "path", "ledge", "woods", "stream", "cross", "wing"], "%s has something to ride (%s)" % [p.name, p.kind])
			continue
		var most := 0.0
		for i in range(0, p.line.size() - 6):
			var a: Array = p.line[i]
			var b: Array = p.line[i + 6]
			most = maxf(most, (m.height(a[0], a[1]) - m.height(b[0], b[1])) / Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1])))
		check(most > (0.7 if p.color == "black" else 0.4), "%s: %d%% over 70 m" % [p.name, roundi(most * 100.0)])
	# none of them goes straight down (Guillaume, 2026-12-28): it is the bends that make a run. A thumb left in the
	# middle is off it again and again; and there is nowhere they come to a stop. Those of the wing are straighter: a ramp
	# and 90 m of flight need room
	for p: Dictionary in m.info.pistes:
		if p.kind == "path":
			continue
		var bent := 0.0
		var long := 0.0
		var flat := INF
		for i in range(1, p.line.size() - 1):
			var a := Vector2(p.line[i - 1][0], p.line[i - 1][1])
			var b := Vector2(p.line[i][0], p.line[i][1])
			var c := Vector2(p.line[i + 1][0], p.line[i + 1][1])
			bent += absf((b - a).angle_to(c - b))
			long += a.distance_to(b)
			if i > 5 and i < p.line.size() - 12:
				var e := Vector2(p.line[i + 5][0], p.line[i + 5][1])
				flat = minf(flat, (_lies(p, b.x, b.y) - _lies(p, e.x, e.y)) / b.distance_to(e))
		check(rad_to_deg(bent) / long > (0.27 if p.kind != "wing" else 0.09) and flat > 0.03, "%s bends %d degrees in 100 m, and never lies flatter than %d%%" % [p.name, roundi(rad_to_deg(bent) / long * 100.0), roundi(flat * 100.0)])
		var stays := 0.0
		var tried := 0
		for i in range(6, p.line.size() - 20, 6):
			var g := Guide.new(p.line)
			g.at = i
			var way := g.line[i + 1] - g.line[i]
			var r := Rider.new(m)
			r.put(Vector3(g.line[i].x, 0, g.line[i].y), atan2(way.x, -way.y), 15.0)
			while r.time < 20.0 and r.hit == "" and not g.done() and (g.off(r.pos) if g.at > i else 0.0) < p.half * 1.3:
				r.step(DT, 0.0)
				g.follow(r.pos)
				if p.has("gates") and _missed(p, r):         # wide runs, these two: it is the gates that make them
					break
			stays += r.time
			tried += 1
		check(stays / tried < (7.5 if p.kind != "wing" else 12.0), "and a thumb held in the middle is off it after %.1f s" % (stays / tried))
	_hill()
	_bends()
	_kits()
	for l: Dictionary in m.info.lifts:
		check(m.height(l.top[0], l.top[1]) - m.height(l.bottom[0], l.bottom[1]) > 80.0, "%s goes up" % l.name)


## The hill does things (Guillaume, 2026-12-29: "nets, crossing slopes, real corniches, slow slope breaking into a drop").
func _hill() -> void:
	var breaks := 0
	var isles := 0
	for p: Dictionary in m.info.pistes:
		var line: Array = p.line
		for s: float in p.breaks:
			var i := int(s / 12.0)
			var h := func(k: int) -> float: return m.height(line[k][0], line[k][1])
			var before: float = (h.call(i - 4) - h.call(i)) / 48.0
			var after: float = (h.call(i + 1) - h.call(i + 4)) / 36.0
			check(before < 0.24 and after > before + 0.18, "%s runs nearly level and breaks into a drop at %d m: %d%%, then %d%%" % [p.name, s, roundi(before * 100.0), roundi(after * 100.0)])
			breaks += 1
		var least := INF                         # a chalet in the way is a wall nobody expects
		for q: Array in line:
			for c: Array in m.info.chalets:
				least = minf(least, Vector2(q[0] - c[0], q[1] - c[1]).length() - 3.6 * c[3] - p.half)
		check(least > 2.0, "%s keeps %.0f m from every chalet" % [p.name, least])
		for s: float in p.isles:
			for q: Array in p.get("gates", []):
				var rock := Vector2(line[int(s / 12.0)][0], line[int(s / 12.0)][1]).lerp(Vector2(line[int(s / 12.0) + 1][0], line[int(s / 12.0) + 1][1]), fposmod(s, 12.0) / 12.0)
				var off := Vector2(q[0], q[1]).distance_to(rock)
				check(off > 38.0, "%s has no gate up against its rock (%.0f m)" % [p.name, off])
			var i := int(s / 12.0)
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			var side := (b - a).normalized().orthogonal()
			a = a.lerp(b, s / 12.0 - i)
			var ways := [m.ground(a.x + side.x * 14.0, a.y + side.y * 14.0).b, m.ground(a.x - side.x * 14.0, a.y - side.y * 14.0).b]
			var stone := 0.0
			for x in range(-10, 11):
				for y in range(-12, 13, 2):
					var q := a + side * x + side.orthogonal() * y
					stone = maxf(stone, m.ground(q.x, q.y).r)
			check(ways.min() > 0.5 and stone > 0.4, "%s parts round a rock at %d m (groomed %s, rock %.1f)" % [p.name, s, str(ways), stone])
			isles += 1
	var kinds := {"cornice": 0.0, "band": 0.0}
	for e: Dictionary in m.info.edges:
		var fall := 0.0
		var stone := 0.0
		for q: Array in e.line:
			fall += q[4] / e.line.size()
			stone += m.ground(q[0] + q[2] * 3.0, q[1] + q[3] * 3.0).r / e.line.size()
		kinds[e.kind] += e.line.size() * 3.0
		if e.kind == "cornice":
			check(fall > 1.6 and stone < 0.3, "a cornice by %s: %.1f m sheer, of snow (%.1f)" % [e.run, fall, stone])
	check(breaks >= 8 and isles >= 4 and kinds.cornice > 250.0 and kinds.band > 180.0, "%d breaks, %d rocks in the way, %d m of cornices, %d m of rock bands" % [breaks, isles, kinds.cornice, kinds.band])
	# one run over another: room under it, the upper one level with the snow at both ends, and whoever is up on it stays up
	var decks: Array = m.info.get("decks", [])
	for d: Dictionary in decks:
		m.level = Mountain.LOW
		var free := INF
		for x in range(-int(d.half) + 2, int(d.half) - 1, 2):
			for y in range(-int(d.deep) + 1, int(d.deep), 2):
				var q := Vector2(d.at[0], d.at[1]) + Vector2(d.at[2], d.at[3]) * y + Vector2(-d.at[3], d.at[2]) * x
				var roof := m.deck_at(q.x, q.y)
				if not is_nan(roof):
					free = minf(free, roof - m.height(q.x, q.y))
		var a: Array = d.line[0]
		var b: Array = d.line[-1]
		var step := maxf(absf(a[2] - m.height(a[0], a[1])), absf(b[2] - m.height(b[0], b[1])))
		check(free > 5.4 and (step < 0.6 or d.kind == "gallery"), "%s over %s by a %s: %.1f m free under it, a step of %.2f m onto it" % [d.upper, d.lower, d.kind, free, step])
		for p: Dictionary in m.info.pistes.filter(func(q: Dictionary) -> bool: return q.name in [d.upper, d.lower]):
			var g := Guide.new(Guide.past(p))
			var k := 0
			for i in p.line.size():
				if Vector2(p.line[i][0] - d.at[0], p.line[i][1] - d.at[1]).length() < Vector2(p.line[k][0] - d.at[0], p.line[k][1] - d.at[1]).length():
					k = i
			k = maxi(k - 9, 0)
			g = Guide.new(g.line.slice(k))
			var r := Rider.new(m)
			var way := g.line[1] - g.line[0]
			r.put(Vector3(g.line[0].x, 0, g.line[0].y), atan2(way.x, -way.y), 9.0)
			var over := 0
			var under := 0
			var fell := 0
			while r.time < 14.0 and not g.done():
				r.step(1.0 / 60.0, g.steer(r))
				fell += 1 if r.hit != "" else 0
				var roof := m.deck_at(r.pos.x, r.pos.z)
				if not is_nan(roof):
					over += 1 if r.pos.y > roof - 0.5 else 0
					under += 1 if r.pos.y < roof - 3.0 else 0
			check(fell == 0 and (over > 15 and under == 0 if p.name == d.upper else under > 15 and over == 0), "down %s %s %s (%d steps over, %d under, %d falls)" % [p.name, "over" if p.name == d.upper else "under", d.lower if p.name == d.upper else d.kind, over, under, fell])
	m.level = Mountain.LOW
	check(decks.size() >= 5, "%d places where one run goes over another" % decks.size())
	var across := 0
	for r: Dictionary in m.info.get("roads", []):
		var steep := 0.0
		var was := 0
		var off := 0.0
		for i in r.line.size():
			var q: Array = r.line[i]
			if i:
				steep = maxf(steep, absf(q[2] - r.line[i - 1][2]) / 3.0)
			if q[3] == 1 and was != 1:
				across += 1
			was = q[3]
			if range(-12, 13).all(func(k: int) -> bool: return r.line[clampi(i + k, 0, r.line.size() - 1)][3] == 0):
				off = maxf(off, absf(q[2] - m.height(q[0], q[1])))
		check(steep < 0.27 and off < 4.0, "%s: %d%% at the steepest, %.1f m off the ground at most" % [r.name, roundi(steep * 100.0), off])
	check(across >= 5, "roads cross runs %d times" % across)
	# the village lies at the foot of the runs, and a road reaches every house of it
	var ways: Array = m.info.roads.map(func(r: Dictionary) -> Array: return r.line) + m.info.streets
	var far_off := 0.0
	var on_run := 0
	for q: Array in m.info.houses:
		var best := INF
		for l: Array in ways:
			for p: Array in l:
				best = minf(best, Vector2(p[0] - q[0], p[1] - q[1]).length())
		far_off = maxf(far_off, best - maxf(q[3], q[5]) * 0.5)
		on_run += 1 if m.ground(q[0], q[1]).b > 0.05 or m.stands(q[0], q[1], 0.5) == Vector3.INF else 0
	check(m.info.houses.size() > 80 and far_off < 14.0 and on_run == 0, "%d houses, each at most %.0f m from a road" % [m.info.houses.size(), far_off])
	for p: Dictionary in m.info.pistes:          # steep until its very end ("I want the slopes to be steep until their very end")
		var end: Array = p.line[-1]
		if Vector2(end[0] - m.info.village[0], end[1] - m.info.village[1]).length() < 260.0:
			var up := Vector2(p.line[-1][0], p.line[-1][1])
			var far := 0.0
			var i: int = p.line.size() - 1
			while far < 50.0:
				far += Vector2(p.line[i][0] - p.line[i - 1][0], p.line[i][1] - p.line[i - 1][1]).length()
				i -= 1
			var fall: float = (m.height(p.line[i][0], p.line[i][1]) - m.height(up.x, up.y)) / far
			check(fall > 0.15, "%s still falls %d%% over its last %.0f m" % [p.name, roundi(fall * 100.0), far])
	var loose := 0
	for l: Array in m.info.streets:
		var joined := false
		for o: Array in ways:
			if not is_same(o, l):
				joined = joined or o.any(func(p: Array) -> bool: return minf(Vector2(p[0] - l[0][0], p[1] - l[0][1]).length(), Vector2(p[0] - l[-1][0], p[1] - l[-1][1]).length()) < 6.0)
		loose += 0 if joined else 1
	check(loose == 0, "every street of it leads off another")
	for at: String in ["Le Ruisseau", "La Passerelle", "Les Lacets", "Les Tables", "Le Passage", "Les Granges"]:
		var end: Array = m.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == at)[0].line[-1]
		var near := INF
		for q: Array in m.info.houses:
			near = minf(near, Vector2(q[0] - end[0], q[1] - end[1]).length())
		check(near > 18.0 and near < 95.0, "the first house is %.0f m from the end of %s" % [near, at])
	# where people stop: right beside a run, never on one, on ground that lies level
	var small: Array = m.info.huts.filter(func(h: Dictionary) -> bool: return h.get("small", false))
	var tables: Array = m.info.get("tables", [])
	for at: Array in small.map(func(h: Dictionary) -> Array: return [h.at[0], h.at[1], 12.0, h.name]) + tables.map(func(q: Array) -> Array: return [q[0], q[1], 7.5, "a picnic place"]):
		var least := INF
		for p: Dictionary in m.info.pistes:
			for q: Array in p.line:
				least = minf(least, Vector2(q[0] - at[0], q[1] - at[1]).length() - p.half)
		var steep := m.normal(at[0], at[1]).y
		check(least > at[2] and least < at[2] + 9.0 and steep > 0.98, "%s at %d, %d is %.0f m beside a run, level (%.2f)" % [at[3], at[0], at[1], least, steep])
	check(small.size() >= 6 and tables.size() >= 12, "%d small restaurants and %d picnic places beside the runs" % [small.size(), tables.size()])
	# what is put up along the runs stands beside them, and leaves the way open
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Mountain.DIR + "furniture.json"))
	var on := 0
	for q: Array in all.poles + all.guns:
		on += 1 if m.ground(q[0], q[1]).b > 0.5 else 0
	check(on == 0 and all.poles.size() > 600 and all.guns.size() > 60, "%d marker poles and %d snow guns, %d of them on a run" % [all.poles.size(), all.guns.size(), on])
	for s: Dictionary in all.slow:
		var p: Dictionary = m.info.pistes.filter(func(x: Dictionary) -> bool: return x.name == s.run)[0]
		for n: Array in s.nets:
			var near := INF
			for q: Array in p.line:
				near = minf(near, Vector2(q[0] - n[2], q[1] - n[3]).length())
			check(near > p.half * 0.7, "the slow-down net on %s leaves the middle open (%.0f m)" % [s.run, near])
	for c: Dictionary in all.closed:
		for q: Array in c.rope:
			on += 1 if m.ground(q[0], q[1]).b > 0.5 else 0
	check(on == 0 and all.closed.size() >= 5, "%d ropes where good snow leads to a cliff, none across a run" % all.closed.size())
	# the long ridges stand up from both sides, snow to the top, scraped hard; and no run is on one
	for a: Dictionary in m.info.areas.filter(func(x: Dictionary) -> bool: return x.kind == "ridge"):
		var tall := []
		for i in a.line.size():
			var at := Vector2(a.line[i][0], a.line[i][1])
			var way := (Vector2(a.line[mini(i + 1, a.line.size() - 1)][0], a.line[mini(i + 1, a.line.size() - 1)][1]) - Vector2(a.line[maxi(i - 1, 0)][0], a.line[maxi(i - 1, 0)][1])).normalized()
			var side := way.orthogonal()
			var top := at
			var above := -INF
			for k in range(-16, 17):                 # over the straight way from one flank to the other
				var q := at + side * k
				var chord := lerpf(m.height(at.x - side.x * 45.0, at.y - side.y * 45.0), m.height(at.x + side.x * 45.0, at.y + side.y * 45.0), (k + 45.0) / 90.0)
				if m.height(q.x, q.y) - chord > above:
					above = m.height(q.x, q.y) - chord
					top = q
			var hard := 0.0
			for k in range(-8, 9):
				hard = maxf(hard, m.ground(top.x + side.x * k, top.y + side.y * k).a)
			tall.append(roundf(above))
			check(above > 1.5 and m.ground(top.x, top.y).r < 0.4 and hard > 0.4 and m.ground(top.x, top.y).b < 0.2, "%s is of snow at %s, hard on its back (%.1f)" % [a.name, at, hard])
		check(tall.max() > 6.0, "%s stands up from its flanks (%s m above the straight way across)" % [a.name, tall])
	var span: Array = all.bridge
	var under := (Vector2(span[0], span[1]) + Vector2(span[2], span[3])) / 2.0
	check(span[4] - m.height(under.x, under.y) > 8.5, "the footbridge hangs %.1f m over La Passerelle" % (span[4] - m.height(under.x, under.y)))


## What Guillaume asked of the runs on 2026-12-28: "si tu rates ton virage, tu te plantes" on the hard ones, and "jamais
## sur une crête" for all.
## How the trees stand was written beforehand: still as the game would work it out?
func _stood() -> void:
	var file := FileAccess.open_compressed(Woods.STOOD, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var was := file.get_buffer(file.get_length()).to_float32_array()
	var w := Woods.new()
	w.anew = true
	w.setup(m)
	var off := 0.0
	for i in range(0, mini(was.size(), w.all_stood.size()), 37):
		off = maxf(off, absf(was[i] - w.all_stood[i]))
	check(was.size() == w.all_stood.size() and off < 0.01, "%d trees stand as they were written down, %.3f off at most (tools/stands.gd)" % [was.size() / Woods.FLOATS, off])
	var wet := 0
	for i in range(0, m.firs.size(), 3):
		wet += 1 if Vector2((m.firs[i] - m.info.lake[0]) / m.info.lake[2], (m.firs[i + 1] - m.info.lake[1]) / m.info.lake[3]).length() < 1.0 else 0
	check(wet == 0, "none of them on the frozen lake (%d)" % wet)
	w.free()


func _bends() -> void:
	for p: Dictionary in m.info.pistes:
		var g := Guide.new(p.line)
		var bends := 0
		var down := 0
		var humps := 0
		for i in range(6, g.line.size() - 8):
			var way := (g.line[i + 1] - g.line[i - 1]).normalized()
			var y := _lies(p, g.line[i].x, g.line[i].y)
			if m.info.get("decks", []).any(func(d: Dictionary) -> bool: return d.upper == p.name and Vector2(d.at[0], d.at[1]).distance_to(g.line[i]) < 45.0):
				continue                         # on a bridge, or just before it
			var high := [0.0, 0.0]
			for sd in 2:
				for d: float in [12.0, 20.0, 30.0]:
					var q: Vector2 = g.line[i] + way.orthogonal() * (sd * 2.0 - 1.0) * (p.half + d)
					high[sd] += (m.height(q.x, q.y) - y) / 3.0
			humps += 1 if high[0] < -0.5 and high[1] < -0.5 else 0
			if p.color == "blue" or absf(_bent(g.line, i)) < maxf(0.011, maxf(absf(_bent(g.line, i - 1)), absf(_bent(g.line, i + 1)))):
				continue
			var a := g.line[i - 2]
			var into := g.line[i - 1] - a
			var r := Rider.new(m)
			r.put(Vector3(a.x, 0, a.y), atan2(into.x, -into.y), 21.0)
			g.at = i - 2
			var far := 0.0                       # straight on may still be on the run: that is no bend to miss
			while r.time < 6.0 and r.hit == "":
				r.step(DT, 0.0)
				if r.time < 2.5:
					g.follow(r.pos)
					far = maxf(far, g.off(r.pos))
			g.at = 0
			if far > p.half * 1.15 or r.hit != "":
				bends += 1
				down += 1 if r.hit != "" else 0
		check(humps <= g.line.size() * 0.04, "%s runs along a flank or in a hollow, never on a crest (%d of %d places)" % [p.name, humps, g.line.size()])
		if p.color != "blue":
			check(down >= bends * (0.6 if p.color == "black" else 0.5), "%s: miss a bend and trees or a net have you, at %d of its %d" % [p.name, down, bends])


## How high a run lies there: on the bridge, where it goes over another.
func _lies(p: Dictionary, x: float, z: float) -> float:
	var over := m.deck_over(x, z)
	return m.deck_at(x, z) if over and over[0].upper == p.name else m._wide(x, z)


## Does the hill itself stand before a place?
func _behind(eye: Vector3, at: Vector3) -> bool:
	for i in range(1, 200):
		var p := eye.lerp(at, i / 200.0)
		if m.height(p.x, p.z) > p.y:
			return true
	return false


## Is the rider passing one of a slalom's gates on the outside?
func _missed(p: Dictionary, r: Rider) -> bool:
	for q: Array in p.gates:
		var from := Vector2(r.pos.x - q[0], r.pos.z - q[1])
		if from.length() < 16.0 and absf(from.dot(Vector2(q[2], q[3]))) < 0.5:
			return absf(from.dot(Vector2(q[2], q[3]).orthogonal())) > (3.8 if p.kind == "slalom" else 5.0)
	return false


## How much a line bends at one of its points (1/m, right +).
func _bent(line: PackedVector2Array, i: int) -> float:
	return (line[i] - line[i - 1]).angle_to(line[i + 1] - line[i]) / 12.0


## Skis, and the wing (Guillaume, 2026-12-29: "Add a ski mode, paraski mode").
func _kits() -> void:
	var run: Dictionary = m.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == "Le Grand Bol")[0]
	var plain: Dictionary = m.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == "Les Lacets")[0]
	var took := []
	for kit in [Rider.BOARD, Rider.SKIS]:
		var g := Guide.new(Guide.past(plain))
		var r := Rider.new(m)
		r.kit = kit
		r.put(Vector3(g.line[0].x, 0, g.line[0].y), atan2(g.line[1].x - g.line[0].x, g.line[0].y - g.line[1].y), 5.0)
		while not g.done() and r.time < 200.0:
			r.step(DT, g.steer(r))
		took.append(r.time)
	check(absf(took[1] / took[0] - 1.0) < 0.04, "skis are as fast as a board down a run: %.1f s and %.1f" % [took[1], took[0]])
	# the wing rides like skis and jumps far higher (Guillaume, 2026-12-29: "a 'normal' slope descent, but jumps are much higher")
	var jump := func(kit: int) -> Rider:
		var r := Rider.new(m)
		r.kit = kit
		var a := Vector2(run.line[20][0], run.line[20][1])
		var b := Vector2(run.line[21][0], run.line[21][1])
		r.put(Vector3(a.x, 0, a.y), atan2(b.x - a.x, a.y - b.y), 15.0)
		r.step(DT, 0.0, true)
		var high := 0.0
		while r.air and r.time < 60.0:
			high = maxf(high, r.pos.y - m.height(r.pos.x, r.pos.z))
			r.step(DT, 0.0)
		r.top_speed = high
		return r
	var on_skis: Rider = jump.call(Rider.SKIS)
	var under: Rider = jump.call(Rider.WING)
	check(under.top_speed > 2.5 * on_skis.top_speed and under.flew > 1.5 and under.flew < 8.0 and under.hit == "", "a jump under the wing is %.1f m high and lasts %.1f s, one on skis %.1f m" % [under.top_speed, under.flew, on_skis.top_speed])
	var slow := Rider.new(m)
	slow.kit = Rider.WING
	slow.put(Vector3(run.line[20][0], 0, run.line[20][1]), 0.0, 3.0)
	slow.step(DT, 0.0, true)
	check(not slow.flying, "but not without wind in it")
	_loft(run)
	_floating()
	_climb()


## Under the wing a hard turn lifts the skis off the snow, an easy one does not (Guillaume, 2026-12-31).
func _loft(run: Dictionary) -> void:
	var turn := func(kit: int, thumb: float, v: float) -> Dictionary:
		var r := Rider.new(m)
		r.kit = kit
		var a := Vector2(run.line[20][0], run.line[20][1])
		var b := Vector2(run.line[21][0], run.line[21][1])
		r.put(Vector3(a.x, 0, a.y), atan2(b.x - a.x, a.y - b.y), v)
		var from := r.dir
		var got := {high = 0.0, up = 0.0, after = 0.0, hit = "", v = 0.0}
		for k in 72:                                 # over to one side for 1.2 s, and let go
			r.step(DT, thumb)
			got.high = maxf(got.high, r.pos.y - m.height(r.pos.x, r.pos.z))
			got.up += DT if r.air else 0.0
		got.round = absf(wrapf(r.dir - from, -PI, PI))
		got.v = r.speed
		while r.air and got.after < 6.0:
			r.step(DT, 0.0)
			got.after += DT
			got.high = maxf(got.high, r.pos.y - m.height(r.pos.x, r.pos.z))
		got.hit = r.hit
		return got
	for thumb: float in [-1.0, 1.0]:
		var hard: Dictionary = turn.call(Rider.WING, thumb, 17.0)
		var skis: Dictionary = turn.call(Rider.SKIS, thumb, 17.0)
		check(hard.up > 0.8 and hard.high > 0.7 and hard.high < 3.0 and hard.after < 3.0 and hard.hit == "", "a hard turn under the wing lifts the skis %.1f m off the snow for %.1f s, and sets them down %.1f s after it" % [hard.high, hard.up, hard.after])
		check(hard.round > skis.round * 0.75 and hard.round < skis.round * 1.9 and hard.v > skis.v * 0.8, "and comes round as well as skis do: %.2f rad at %.0f m/s, on skis %.2f at %.0f" % [hard.round, hard.v, skis.round, skis.v])
	var easy: Dictionary = turn.call(Rider.WING, 0.45, 17.0)
	var slow: Dictionary = turn.call(Rider.WING, 1.0, 3.0)
	check(easy.up == 0.0 and slow.up == 0.0, "not in an easy turn, nor in a slow one (%.2f, %.2f s)" % [easy.up, slow.up])


## Plain snow all the way down at one slope, to measure on.
class Even extends Mountain:
	var tilt := 0.35
	func height(_x: float, z: float) -> float:
		return tan(tilt) * z
	func normal(_x: float, _z: float) -> Vector3:
		return Vector3(0, cos(tilt), -sin(tilt))
	func ground(_x: float, _z: float) -> Color:
		return Color(0, 0, 1, 0)
	func tarmac(_x: float, _z: float) -> float:
		return 0.0
	func stands(_x: float, _z: float, _r: float) -> Vector3:
		return Vector3.INF


## The thumb decides how far a jump under the wing goes, and neither way nor the snow is the fast one (Guillaume, 2027-01-01).
func _floating() -> void:
	var even := Even.new()
	for deg: float in [15.0, 20.0, 30.0]:
		even.tilt = deg_to_rad(deg)
		var new := func(v: float) -> Rider:
			var r := Rider.new(even)
			r.kit = Rider.WING
			r.put(Vector3(1e5, 0, 1e5), 0.0, v)
			return r
		var snow: Rider = new.call(20.0)
		for k in 2400:
			snow.step(DT, 0.0)
		var far := []
		var late := []
		for hold: bool in [true, false]:
			var r: Rider = new.call(snow.speed)
			r.step(DT, 0.0, true)
			r.float_ = hold
			var n := 0
			while r.air and n < 1200:
				r.step(DT, 0.0)
				n += 1
			check(not r.air and r.hit == "", "down again on %.0f degrees after %.1f s, %.1f m/s into the snow" % [deg, n * DT, r.landed])
			far.append(r.landed_far)
			late.append(r.speed)
		check(far[0] > far[1] * 1.5, "held it goes %.0f m, let go %.0f" % far)
		check(late.all(func(v: float) -> bool: return absf(v / snow.speed - 1.0) < 0.10), "at about the speed of the snow, %.0f km/h: %.0f held, %.0f let go" % [snow.speed * 3.6, late[0] * 3.6, late[1] * 3.6])
		var turning: Rider = new.call(snow.speed)
		var side := 1.0
		for k in 1200:
			if turning.dir * side > 0.5:
				side = -side
			turning.step(DT, side)
		check(turning.speed < snow.speed * 0.98, "hard turns cost speed: %.0f km/h" % (turning.speed * 3.6))


## Up the mountain on foot (Guillaume, 2026-12-29: "I would like to be able to crawl up the mountain even if it's a lot of work").
func _climb() -> void:
	for name_: String in ["Les Tables", "Le Grand Bol", "Le Couloir"]:
		var p: Dictionary = m.info.pistes.filter(func(q: Dictionary) -> bool: return q.name == name_)[0]
		for kit: int in [Rider.BOARD, Rider.SKIS]:
			var r := Rider.new(m)
			r.kit = kit
			r.scoot = true
			var a := Vector2(p.line[58][0], p.line[58][1])
			var b := Vector2(p.line[57][0], p.line[57][1])
			r.put(Vector3(a.x, 0, a.y), atan2(b.x - a.x, a.y - b.y), 1.0)
			var from := r.pos.y
			while r.time < 20.0:
				r.step(DT, clampf(1.4 * sin(r.time * TAU * 1.4) + 1.2 * angle_difference(r.dir, atan2(b.x - a.x, a.y - b.y)), -0.9, 0.9))
			var up := r.pos.y - from
			var at := r.pos
			while r.time < 22.0:                     # catching their breath, thumb down
				r.step(DT, 0.0)
			var back := at.y - r.pos.y
			check(up > 8.0 and up < 30.0 and back < 0.5, "%s climbed %s: %.0f m up in 20 s, and not back down in a rest (%.1f m)" % [name_, ["on a board", "on skis"][kit], up, back])
			r.step(DT, 1.0)
			var g := Guide.new(p.line)
			g.find(r.pos)
			while r.time < 34.0:                     # and turned round, down the run again
				r.step(DT, 0.9 if Rider._along(r.dir, r.normal()).y > -0.05 else g.steer(r))
			check(r.pos.y < at.y - 10.0, "and down again")


func ride(at: Vector2, way: Vector2, v: float, secs: float, steer := 0.0) -> Rider:
	var r := Rider.new(m)
	r.put(Vector3(at.x, 0, at.y), atan2(way.x, -way.y), v)
	while r.time < secs:
		r.step(DT, steer)
	return r


func _snow() -> void:
	print("the snow")
	var park := Rails.new()
	park.setup(m)
	for o in park.all:
		var j := Rider.new(m)
		j.rails = park
		var at := o.a - Vector3(o.flat.x, 0, o.flat.y) * 5.0
		j.put(at, atan2(o.flat.x, -o.flat.y), 9.0)
		var far := 0.0
		var fell := false
		for i in 300:
			j.step(DT, 0.0)
			far = maxf(far, j.slid)
			fell = fell or j.down > 0.0
		check(far > o.length * 0.85 and not fell, "%s, %d m: slid to its end and landed (%.1f m)" % [o.name, roundi(o.length), far])
	park.free()
	var stuck := Rider.new(m)
	stuck.put(Vector3(-440, 0, 1165), 0.4, 0.3)
	stuck.scoot = true                    # as with a thumb down
	for i in 480:
		stuck.step(DT, 1.0)
	var gone := Vector2(stuck.pos.x + 440.0, stuck.pos.z - 1165.0).length()
	check(gone > 10.0, "stopped looking up the hill, thumb held over: off again (%.0f m away)" % gone)
	for p: Dictionary in m.info.pistes:
		for swing: float in [1.0, 3.5 if p.color == "blue" else 2.0]:
			var b := Guide.new(Guide.past(p))
			b.swing = swing
			var r := Rider.new(m)
			var way := b.line[1] - b.line[0]
			r.put(Vector3(b.line[0].x, 0, b.line[0].y), atan2(way.x, -way.y), 5.0)
			r.scoot = true                    # as with a thumb down: they shuffle along where it is flat
			var falls := 0
			while not b.done() and r.time < 300.0:
				r.step(DT, b.steer(r))
				falls += 1 if r.hit != "" else 0
			check(b.done() and falls == 0, "%s, %.1f m wide turns: down in %.0f s, on its feet" % [p.name, swing, r.time])
	# the same slope, the same speed: what the snow itself takes away
	var loss := {}
	for kind in ["piste", "deep", "ice", "rock"]:
		var r := Rider.new(m)
		r.put(Vector3(-400, 0, 700), 0.0, 9.0)
		r.speed = 9.0
		r.snow = {"piste": Color(0, 0, 1, 0), "deep": Color(0, 1, 0, 0), "ice": Color(0, 0, 0, 0.8), "rock": Color(1, 0, 0, 0)}[kind]
		r._ride(DT)
		loss[kind] = r.speed
	check(loss.deep < loss.piste and loss.rock < loss.deep and loss.ice >= loss.piste, "deep snow is slower than a run, rock slower still, ice is not")
	var a := Rider.new(m)
	a.put(Vector3(0, 0, 60), 0.0, 0.0)
	check(a.depth() >= 0.09 and a.depth() <= Rider.DEEP, "the board sinks %.2f m under the shoulder" % a.depth())


func _air() -> void:
	print("in the air")
	var park: Array = m.info.park.line
	var ends := []
	var down := Vector2(park[1][0] - park[0][0], park[1][1] - park[0][1])
	for twist: float in [0.0, 0.0, 1.0]:
		var r := Rider.new(m)
		r.put(Vector3(park[0][0], 0, park[0][1]), atan2(down.x, -down.y), 14.0)
		var flown := Vector3.ZERO
		var steer := 0.9 if ends.size() == 1 else 0.0
		while r.time < 8.0:
			r.twist = twist if r.air and not _far_enough(r.spin, r.spin_v, PI) else 0.0
			r.step(DT, steer if r.air else 0.0, _at_lip(r, m.info.park.jumps[0], park))
			if r.landed_air > 0.5:
				flown = r.pos
				ends.append([flown, r.landed_spin, r.switched, r.down, r.landed_air])
				break
	check(ends.size() == 3, "the park's first jump throws the rider (%s)" % ", ".join(ends.map(func(e: Array) -> String: return "%.1f s" % e[4])))
	if ends.size() == 3:
		check(ends[0][0].distance_to(ends[1][0]) < 0.01, "a thumb to the side in the air does not bend the flight")
		check(ends[0][1] == 0.0 and not ends[0][2], "hands off, no spin")
		check(absf(ends[2][1]) == 1.0 and ends[2][2] and ends[2][3] == 0.0, "a thumb put down to the side: half a turn, landed switch (%s)" % str(ends[2]))
	# the same on skis: backwards for a moment, then round to look ahead, and never backwards after a fall
	for falls: bool in [false, true]:
		var r := Rider.new(m)
		r.kit = Rider.SKIS
		r.put(Vector3(park[0][0], 0, park[0][1]), atan2(down.x, -down.y), 14.0)
		var back := 0.0
		var was := -1.0
		while r.time < 14.0 and (was < 0.0 or r.time < was + 5.0):
			r.twist = 1.0 if r.air and was < 0.0 and not _far_enough(r.spin, r.spin_v, PI) else 0.0
			r.step(DT, 0.0, was < 0.0 and _at_lip(r, m.info.park.jumps[0], park))
			if r.landed_air > 0.5 and was < 0.0:
				was = r.time
				back = absf(angle_difference(r.heading() - r.slip, r.dir))
				if falls:
					r._crash("landing")
			if was > 0.0 and r.time > was + (4.0 if falls else 1.8):
				break
		check(back > 3.0 and absf(angle_difference(r.heading() - r.slip, r.dir)) < 0.2 and not r.switched, "half a turn on skis%s: backwards, and %.1f s later looking ahead again (%.2f rad off)" % [", and a fall" if falls else "", r.time - was, absf(angle_difference(r.heading() - r.slip, r.dir))])


	# a lifted thumb on plain snow, and at a kicker
	var flat := Rider.new(m)
	flat.put(Vector3(-190, 0, -290), PI, 0.0)
	var high := 0.0
	flat.put(Vector3(m.info.pistes[11].line[60][0], 0, m.info.pistes[11].line[60][1]), 0.0, 12.0)
	flat.step(DT, 0.0, true)
	while flat.air:
		flat.step(DT, 0.0)
		high = maxf(high, flat.pos.y - m.height(flat.pos.x, flat.pos.z))
	check(high > 0.4 and high < 1.3 and flat.down == 0.0, "a lifted thumb jumps %.1f m off plain snow" % high)
	var bol: Dictionary = m.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == "Le Grand Bol")[0]
	var lips: Array = m.info.lips.filter(func(l: Array) -> bool: return bol.line.any(func(q: Array) -> bool: return Vector2(q[0], q[1]).distance_to(Vector2(l[0], l[1])) < 8.0))
	var over := [0.0, 0.0]
	for k in 2:
		for l: Array in lips:
			var r := Rider.new(m)
			var from := Vector2(l[0], l[1]) - Vector2(l[2], l[3]) * 25.0
			r.put(Vector3(from.x, 0, from.y), atan2(l[2], -l[3]), 18.0)
			var popped := false
			while r.time < 6.0 and r.landed_air < 0.2:
				var on := Vector2(r.pos.x - l[0], r.pos.z - l[1]).dot(Vector2(l[2], l[3]))
				var pop := k == 1 and not popped and on > -0.8
				popped = popped or pop
				r.step(DT, 0.0, pop)
				if on > 50.0 and not r.air:       # hardly an air at all, and the bend comes
					break
			over[k] += r.landed_air / lips.size()
			check(r.down == 0.0, "off a kicker of Le Grand Bol and landed (%.1f s)" % r.landed_air)
	check(over[0] > 0.3 and over[1] > over[0] * 1.3 and over[1] < 2.0, "riding over them flies %.1f s, with the thumb lifted %.1f s" % over)
	# round every way: on the feet if they judge it, and a fall if they don't. Nothing helps them round
	var big: Dictionary = m.info.big_air
	for ask: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
		for judged in [true, false]:
			var whole := TAU * (1.0 if judged else 0.5) if ask.y != 0.0 else PI * (2.0 if judged else 1.5)
			var r := Rider.new(m)
			var fall := Vector2(big.line[1][0] - big.line[0][0], big.line[1][1] - big.line[0][1]).normalized()
			r.put(Vector3(big.line[0][0] + fall.x * 20.0, 0, big.line[0][1] + fall.y * 20.0), atan2(fall.x, -fall.y), 22.0)
			var done := []
			while r.time < 14.0 and done.is_empty():
				r.twist = ask.x if r.air and not _far_enough(r.spin, r.spin_v, whole) else 0.0
				r.tumble = ask.y if r.air and not _far_enough(r.flip, r.flip_v, whole) else 0.0
				r.step(DT, 0.0, _at_lip(r, big.jump, big.line))
				if r.landed_air > 0.8:
					done = [r.landed_flip, r.landed_spin, r.hit]
			var way := "%s, %d degrees: %s" % [ask, roundi(rad_to_deg(whole)), done]
			if judged:
				check(done.size() == 3 and done[2] == "" and signf(done[0]) == ask.y and signf(done[1]) == ask.x, "let go in time, landed " + way)
			else:
				check(done.size() == 3 and done[2] == "landing", "let go half way, a fall " + way)
	# riding into something on a steep run: they stay where they fell (a landing gone wrong rolls on: `_falls`)
	var bump := ride(Vector2(m.info.pistes[1].line[70][0], m.info.pistes[1].line[70][1]), Vector2(0, -1), 20.0, 0.1)
	bump._crash("tree")
	var at := bump.pos
	while bump.down > 0.0:
		bump.step(DT, 0.0)
	check(bump.pos.distance_to(at) < 1.0, "riding into something stops them in place (%.1f m)" % bump.pos.distance_to(at))


## How far, in pixels of the map, a place is from the next thing on it: icons and runs, but the run `own`.
func _by_itself(g: Game, at: Vector3, own: String) -> float:
	var here := g.cam.unproject_position(at)
	var far := INF
	for s: Array in g.roam.hud._spots():
		far = minf(far, g.cam.unproject_position(s[1]).distance_to(here))
	for p: Dictionary in m.info.pistes:
		if p.name != own:
			for q: Vector2 in g.roam.hud._on_map(p.line, 1):
				far = minf(far, q.distance_to(here))
	return far


## Time to let go of a turn, for it to die away at `whole`.
func _far_enough(turned: float, v: float, whole: float) -> bool:
	return absf(turned) + absf(v) / Rider.OPEN_UP >= whole


## The step to lift the thumb in, at the lip of a jump in the park.
func _at_lip(r: Rider, jump: Array, line: Array) -> bool:
	var way := Vector2(line[1][0] - line[0][0], line[1][1] - line[0][1]).normalized()
	var on: float = Vector2(r.pos.x - line[0][0], r.pos.z - line[0][1]).dot(way) - jump[0] - jump[2]
	return on > -2.0 and on < 3.0


func _things() -> void:
	print("old tracks, trees and flat ground")
	# the picture of old tracks grows in strips narrower than a piece of track: each must bring the ends that reach into it
	var old := OldLines.new()
	old.setup(m)
	var reach := [0]
	for i in [30, 40, 50, 60]:
		var strip := Rect2(m.info.pistes[0].line[i][0] - 30.0, m.info.pistes[0].line[i][1], 60.0, 0.8)
		old.reveal(strip, func(a: Vector2, b: Vector2, _w: float, _t: float) -> void:
			if not strip.has_point(a) and strip.has_point(b):
				reach[0] += 1)
	check(reach[0] > 0, "a strip of old tracks holds the pieces that end in it (%d)" % reach[0])
	var hit := false
	for i in range(0, m.firs.size(), 3 * 211):
		var t := Vector2(m.firs[i], m.firs[i + 1])
		var n := m.normal(t.x, t.y)
		var fall := Vector2(n.x, n.z).normalized()
		var from := t - fall * 5.0
		if m.stands(from.x, from.y, 3.0) != Vector3.INF:
			continue
		var r := Rider.new(m)
		r.put(Vector3(from.x, 0, from.y), atan2(fall.x, -fall.y), 12.0)
		while r.time < 1.5 and r.hit == "":
			r.step(DT, 0.0)
		hit = r.hit == "tree"
		check(hit and r.speed < 9.0, "a trunk stops the rider")
		while r.time < 12.0 and r.down > 0.0:
			r.step(DT, 0.0)
		check(r.down <= 0.0, "who gets up again %.1f s on" % r.time)
		break
	check(hit, "found a tree to ride into")
	var s := ride(Vector2(m.info.lake[0], m.info.lake[1]), Vector2(0, -1), 0.0, 1.0)
	check(s.speed < 0.1, "the frozen lake is flat")
	# any swing of the thumb pushes, even a small one well off the middle, and the board still goes where it went
	for swing: Array in [[0.8, 0.0, 1.5, 7.0], [0.3, 0.3, 2.5, 4.0]]:
		s.put(Vector3(m.info.lake[0], 0, m.info.lake[1]), 0.0, 0.0)
		s.time = 0.0
		var pushes := 0
		var jerk := 0.0
		var swung := 0.0
		while s.time < 3.0:
			var was := s.heading()
			s.step(DT, swing[1] + swing[0] * sin(TAU * swing[2] * s.time))
			jerk = maxf(jerk, absf(wrapf(s.heading() - was, -PI, PI)))
			swung = maxf(swung, absf(s.wag()))
			pushes += 1 if s.skated != 0.0 else 0
		check(jerk < 0.12 and swung > 0.1, "the legs swing the board %.2f rad and it never jumps (%.2f in a step)" % [swung, jerk])
		check(s.speed > swing[3] and pushes >= 7 and absf(s.dir) < 0.6, "thumb swung %.1f about %.1f on the flat: %.1f m/s in 3 s, %d pushes, %.1f rad off" % [swing[0], swing[1], s.speed, pushes, s.dir])
	# and up a climb, on their line, slower the steeper it is; not up a wall
	var hill := Climb.new()
	var was_ := 99.0
	for deg: float in [6.0, 11.0, 17.0, 30.0, 52.0]:
		hill.up = tan(deg_to_rad(deg))
		var c_ := Rider.new(hill)
		c_.put(Vector3.ZERO, 0.2, 1.0)
		c_.scoot = true
		for i in 480:
			c_.step(DT, 0.7 * sin(TAU * 1.5 * i * DT))
		if deg < 15.0:
			check(c_.pos.y > 4.0 and c_.speed > 3.0 and absf(c_.dir) < 0.9, "pushing up %d degrees: %.0f m higher in 8 s, at %.1f m/s" % [roundi(deg), c_.pos.y, c_.speed])
		elif deg < 50.0:
			check(c_.pos.y > 4.0 and c_.speed > 0.6 and c_.speed < was_ and absf(c_.dir) < 0.9, "climbing %d degrees: %.0f m higher in 8 s, at %.1f m/s" % [roundi(deg), c_.pos.y, c_.speed])
		else:
			check(c_.pos.y < 1.0, "but not up %d degrees" % roundi(deg))
		was_ = c_.speed
	s.put(Vector3(m.info.lake[0], 0, m.info.lake[1]), 0.0, 0.0)
	s.time = 0.0
	s.scoot = true
	var least := 9.0
	var most := -9.0
	while s.time < 4.0:
		s.step(DT, 0.0)
		if s.time > 3.0:
			least = minf(least, s.wag())
			most = maxf(most, s.wag())
	s.scoot = false
	check(least < -0.1 and most > 0.1, "with a thumb that only rests they shuffle along (%.2f .. %.2f rad), never a statue that slides" % [least, most])

func _falls() -> void:
	# a landing gone wrong: over and over down the slope, flat in the end, up again; skis off and back on
	var steep: Array = m.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == "Le Grand Bol")[0].line
	for v: float in [6.0, 14.0, 26.0]:
		var r := Rider.new(m)
		r.kit = Rider.SKIS
		r.put(Vector3(steep[24][0], 0, steep[24][1]), atan2(steep[25][0] - steep[24][0], steep[24][1] - steep[25][1]), v)
		var b := RiderBody.new()
		root.add_child(b)
		b.wear(Rider.SKIS)
		b.pose(r, r.pos, DT)
		r._crash("landing")
		var from := r.pos
		var off := 0
		var last := 0.0
		while r.down > 0.0 and r.time < 12.0:
			last = r.roll
			b.pose(r, r.pos, DT)
			off = maxi(off, b._lost.size())
			r.step(DT, 0.0)
		var turns := (last - PI * 0.5) / TAU
		check(r.time < 4.0 and turns > 0.9 and absf(turns - roundf(turns)) < 0.02 and r.pos.distance_to(from) < 14.0, "thrown at %.0f m/s: %.0f times over, %.0f m down, up after %.1f s" % [v, turns, r.pos.distance_to(from), r.time])
		check(off == (4 if v > Rider.SHED else 0), "skis and poles off: %d" % off)
		for i in 60:
			r.step(DT, 0.0)
			b.pose(r, r.pos, DT)
		check(b._lost.is_empty() and b._skis.all(func(k: MeshInstance3D) -> bool: return not k.top_level and k.global_position.distance_to(r.pos) < 1.2), "and on again")
		b.queue_free()


## Lifts open one after the other (Guillaume, 2027-01-02: "unlocking lifts one after the other to unlock parts of the moutain").
func _steps() -> void:
	print("lifts that open")
	var ro := g.roam
	var p := ro.progress
	var names := ro.tasks.all.map(func(c: Challenges.One) -> String: return c.name)
	var said := []
	var lifts := []
	var within := 0
	for i in Progress.STEPS.size():
		check(int(Progress.STEPS[i][0]) <= within, "step %d asks for %d stars, and there are %d challenges to finish by then" % [i, Progress.STEPS[i][0], within])
		lifts.append_array(Progress.STEPS[i][1])
		said.append_array(Progress.STEPS[i][2])
		within += Progress.STEPS[i][2].filter(func(n: String) -> bool: return n in names).size()
	var all_lifts := ro.resort.lifts.map(func(l: Resort.Lift) -> String: return l.name)
	check(all_lifts.all(func(n: String) -> bool: return lifts.count(n) == 1) and lifts.size() == all_lifts.size(), "each lift opens once")
	check(names.all(func(n: String) -> bool: return said.count(n) == 1) and within == names.size(), "and each of the %d challenges with one of them" % within)
	# wherever the open lifts and their runs lead, another open one is at hand
	var runs := {}
	for r: Dictionary in ro.mountain.info.pistes:
		runs[r.name] = Array(r.line).map(func(q: Array) -> Vector2: return Vector2(q[0], q[1]))
	var near := func(q: Vector2, line: Array, far: float) -> bool: return line.any(func(o: Vector2) -> bool: return o.distance_to(q) < far)
	for i in Progress.STEPS.size():
		var open := ro.resort.lifts.filter(func(l: Resort.Lift) -> bool: return Progress.step_of(l.name) <= i)
		var got := {}
		for turn in 8:
			for n: String in runs:
				if not got.has(n) and (open.any(func(l: Resort.Lift) -> bool: return Vector2(l.top.x, l.top.z).distance_to(runs[n][0]) < 80.0) \
						or got.keys().any(func(o: String) -> bool: return near.call(runs[n][0], runs[o], 40.0) or (runs[o][-1] as Vector2).distance_to(runs[n][0]) < 80.0)):
					got[n] = true
		var home := {}                              # from where they get back to an open lift
		for turn in 8:
			for n: String in runs:                  # (they may ride on down one that began higher up)
				var end: Vector2 = runs[n][-1]
				if open.any(func(l: Resort.Lift) -> bool: return Vector2(l.bottom.x, l.bottom.z).distance_to(end) < 180.0) \
						or home.keys().any(func(o: String) -> bool: return o != n and near.call(end, runs[o], 110.0)):
					home[n] = true
		var lost := got.keys().filter(func(n: String) -> bool: return not home.has(n))
		var away: Array = Progress.STEPS[i][2].filter(func(n: String) -> bool: return runs.has(n) and not got.has(n) and n != "Le Cross")
		check(lost.is_empty() and away.is_empty(), "with %s open %d runs are in reach and all lead back to a lift %s%s" % [Progress.STEPS[i][1][0], got.size(), lost, away])
	# a first day
	for c in ro.tasks.all:
		c.medal = -1
		c.best = 0.0
	p.step = 0
	p.news = -1
	p.tell()
	ro.start()
	check(ro.rider.pos.distance_to(ro.resort.lifts[0].top) < 60.0 and ro.rider.normal().y > 0.995 and ro.resting, "the first day starts above the first lift, on the flat")
	var l := p.lift(1)
	var f := ro.resort.foot(l)
	ro.drop(Vector2(f.x, f.z) - Vector2(l.way().x, l.way().z) * 20.0, atan2(l.way().x, -l.way().z), 3.0)
	ro._offer()
	ro.hop_on()
	var gone := l.gone
	for i in 120:
		ro.frame(DT)
	check(l.shut and ro.offered == l and ro.wanted == null and ro.state == Roam.RIDE and l.gone == gone and ro.hud._hop.text.begins_with("Closed"), "a closed lift stands still and takes nobody: " + ro.hud._hop.text)
	var c: Challenges.One = ro.tasks.all.filter(func(o: Challenges.One) -> bool: return o.name == "La Passerelle")[0]
	ro.tasks.begin(c)
	ro._finished(300.0)
	check(c.medal < 0 and p.stars() == 1 and p.step == 0, "down without a medal is a star")
	ro.tasks.begin(c)
	ro._finished(10.0)
	check(p.stars() == 3 and p.step == 1 and not l.shut and l.still and ro.hud._card_next.text.contains("is open"), "a gold is three, and Le Plan opens: " + ro.hud._card_next.text)
	ro.hud._ways[0].pressed.emit()
	ro.rider.speed = 0.0
	var seen := false
	var t := 0.0
	while t < 12.0 and not (seen and ro.state == Roam.RIDE):
		ro.frame(DT)
		seen = seen or ro.state == Roam.SHOW
		t += DT
	check(seen and ro.state == Roam.RIDE and t > 5.0 and t < 9.0 and l.run == 1.0 and not l.empty, "it is shown, and then they ride on (%.1f s)" % t)
	ro._offer()
	ro.hop_on()
	check(ro.wanted == l, "and it takes them")
	p.open_all()
	ro.wanted = null


func _game() -> void:
	print("the day out")
	var save := "user://roam_test_was.json"
	if FileAccess.file_exists(Game.SAVE):
		DirAccess.copy_absolute(Game.SAVE, save)
		DirAccess.remove_absolute(Game.SAVE)
	FileAccess.open(Game.SAVE, FileAccess.WRITE).store_string(JSON.stringify({"lifts": 99}))      # all lifts run, but in `_steps`
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	_falls()
	g.set_process(false)
	var ro := g.roam
	check(ro.state == Roam.RIDE, "opens on the mountain, no menu")
	check(ro.rider.pos.y > 700.0, "at the top")
	check(ro.tasks.all.filter(func(c: Challenges.One) -> bool: return c.kind == Challenges.CROSS).size() == 1, "one cross on it, a run like the others")
	check(ro.hud._say() != "", "and says what to do first: " + ro.hud._say())
	var at := ro.rider.pos
	for i in 180:
		ro.frame(DT)
	check(ro.rider.pos == at, "standing still until there is a thumb")
	var w := root.get_visible_rect().size.x
	touch(w * 0.5, true)
	for i in 240:
		ro.frame(DT)
	check(absf(ro.rider.speed - Rider.CRAWL) < 0.3, "thumb down: a slow crawl (%.0f km/h)" % (ro.rider.speed * 3.6))
	touch(w * 0.5, false)
	ro.frame(DT)
	check(not ro.rider.air, "thumb up: no jump out of a crawl")
	for i in 180:
		ro.frame(DT)
	at = ro.rider.pos
	for i in 60:
		ro.frame(DT)
	check(ro.rider.pos == at, "but standing still again")
	var red: Challenges.One = ro.tasks.all.filter(func(o: Challenges.One) -> bool: return o.name == "Le Bois Roux")[0]
	ro.drop(red.line[8], atan2(red.line[9].x - red.line[8].x, red.line[8].y - red.line[9].y), 10.0)
	touch(w * 0.5, true)
	for i in 20:
		ro.frame(DT)
	touch(w * 0.5, false)
	ro.frame(DT)
	check(ro.rider.air, "riding, thumb up: a jump")

	# the nets round the tops: only before rock or a precipice, and clear of every start
	var edges := []
	var idle := 0
	for net in ro.tasks.fences:
		var out := (net[-1] - net[0]).normalized().orthogonal()
		if not Array(net).any(func(p: Vector2) -> bool:
			return range(-3, 4).any(func(k: int) -> bool: return m.danger(p + out.orthogonal() * k * 2.0, out) or m.danger(p + out.orthogonal() * k * 2.0, -out))):
			idle += 1
		for c: Challenges.One in ro.tasks.all:
			for p in net:
				if p.distance_to(Vector2(c.start.x, c.start.z)) < Challenges.GATE + 4.0:
					edges.append(c.name)
	check(edges.is_empty() and idle <= ro.tasks.fences.size() / 10, "nets only where there is danger (%d of %d are not), and none against a start %s" % [idle, ro.tasks.fences.size(), edges])
	for p: Dictionary in m.info.pistes:
		for i in p.line.size() - 1:
			for net in ro.tasks.fences:
				for k in net.size() - 1:
					if Geometry2D.segment_intersects_segment(Vector2(p.line[i][0], p.line[i][1]), Vector2(p.line[i + 1][0], p.line[i + 1][1]), net[k], net[k + 1]) != null:
						edges.append(p.name)
	check(edges.is_empty() and ro.tasks.fences.size() > 10, "and none stands across a run %s" % [edges])

	# the edges of the runs: a net wherever the ground breaks away beside one, gaps and all (Guillaume, 2026-12-29: "From the
	# start there are none on the right of the ruisseau"), and none anywhere on a run or against a start
	var all_nets := []
	for l: Array in m.info.nets:
		all_nets.append(PackedVector2Array(l.map(func(q: Array) -> Vector2: return Vector2(q[0], q[1]))))
	var held := {}
	for net: PackedVector2Array in all_nets + ro.tasks.fences + ro.tasks.nets:
		for q in net:
			held[Vector2i((q / 9.0).floor())] = true
			for c: Challenges.One in ro.tasks.all:
				if q.distance_to(Vector2(c.start.x, c.start.z)) < Challenges.GATE + 4.0:
					edges.append(c.name)
			for p: Dictionary in m.info.pistes:
				for i in p.line.size() - 1:
					var a := Vector2(p.line[i][0], p.line[i][1])
					if a.distance_squared_to(q) < 900.0 and Geometry2D.get_closest_point_to_segment(q, a, Vector2(p.line[i + 1][0], p.line[i + 1][1])).distance_to(q) < p.half:
						edges.append(p.name)
	check(edges.is_empty(), "no net on a run or against a start %s" % [edges])
	for p: Dictionary in m.info.pistes:
		var open_ := 0
		var deep := 0
		for i in range(3, p.line.size() - 3):
			var way := (Vector2(p.line[i + 1][0], p.line[i + 1][1]) - Vector2(p.line[i - 1][0], p.line[i - 1][1])).normalized()
			for s: float in [-1.0, 1.0]:
				var q: Vector2 = Vector2(p.line[i][0], p.line[i][1]) + way.orthogonal() * s * (p.half + 2.2)
				if not m.abyss(q, way.orthogonal() * s) or ro.tasks._on_another(p.name, q, 6.0) or ro.tasks.near(m.on(q.x, q.y), 30.0):
					continue
				deep += 1
				var near := false
				for x in range(-1, 2):
					for y in range(-1, 2):
						near = near or held.has(Vector2i((q / 9.0).floor()) + Vector2i(x, y))
				open_ += 0 if near else 1
		check(open_ <= 2 + deep * 0.12, "%s: %d places where the ground breaks away beside it, %d of them without a net" % [p.name, deep, open_])

	# each area says its name as they come into it, and the frozen wood is full of mist
	var said := []
	for a: Dictionary in m.info.areas:
		ro.drop(Vector2(a.line[1][0], a.line[1][1]), 0.0, 12.0)
		for i in 20:
			ro.frame(DT)
		said.append(ro._area)
		if a.kind == "frost":
			var clear := g.scenery.air.fog_density
			for i in 120:
				ro.frame(DT)
			check(g.scenery.air.fog_density > clear * 1.5, "mist in " + a.name)
	check(said == m.info.areas.map(func(a: Dictionary) -> String: return a.name), "five areas, each named: %s" % [said])

	# every run has its race, with gates all the way down it
	for p: Dictionary in m.info.pistes:
		var races := ro.tasks.all.filter(func(o: Challenges.One) -> bool: return o.name.begins_with(p.name))
		check(races.size() > 0 and races.all(func(o: Challenges.One) -> bool: return o.gates.size() >= 3), "%s: %d races, gates %s" % [p.name, races.size(), races.map(func(o: Challenges.One) -> int: return o.gates.size())])

	# from the flat a run leaves to its flags there is a slope, never a wall
	for o in ro.tasks.all:
		var fall := 0.0
		for d in range(-30, 30):
			var from := Vector2(o.start.x, o.start.z) + o.way * d
			fall += maxf(m.height(from.x, from.y) - m.height(from.x + o.way.x, from.y + o.way.y) - 1.0, 0.0)
		check(fall < 2.5, "%s: no wall before its flags (%.1f m beyond 45 degrees)" % [o.name, fall])

	# a run, from its flags to its finish, for a medal that is kept
	var c: Challenges.One
	for one in ro.tasks.all:
		if one.name == "Le Grand Bol":
			c = one
	var line := []
	for p: Dictionary in m.info.pistes:
		if p.name == "Le Grand Bol":
			line = p.line
	ro.drop(Vector2(c.start.x, c.start.z) - c.way * 14.0, atan2(c.way.x, -c.way.y), 4.0)
	ro.autoplay = Guide.new(line)
	ro.autoplay.swing = 1.0
	ro.autoplay.find(ro.rider.pos)
	var began := false
	var t := 0.0
	while t < 150.0 and not (began and ro.tasks.on == null):
		ro.step()
		t += DT
		began = began or ro.tasks.on == c
	check(began, "riding through the flags starts the clock")
	check(c.best > 30.0 and c.medal >= 0, "home in %s: %s" % [RoamHud.clock(c.best), Challenges.NAMES[c.medal]])
	g._save()
	var best := c.best
	c.best = 0.0
	c.medal = -1
	g._load()
	check(absf(c.best - best) < 0.01 and c.medal >= 0, "and still there the next day")

	# the runs are the same as before 5, but times had a running start: the medals stay, the times go
	ro.tasks.unpack({"drawn": 4, c.name: [31.0, 1, [3.0]]})
	check(c.medal == 1 and c.best == 0.0, "medals won before starts were evened out are kept, their times are not")
	_drawn_anew(ro)

	# through the flags everybody goes at one speed (Guillaume, 2026-12-29)
	var speeds := []
	for p: Dictionary in m.info.pistes:
		if p.name == "Le Vallon du Lac":       # there is room behind its flags to come at them fast
			line = p.line
	c = ro.tasks.all.filter(func(o: Challenges.One) -> bool: return o.name == "Le Vallon du Lac")[0]
	for v: float in [2.0, 12.0, 28.0]:      # who crawls up to them gets the last half metre a second at the line
		ro.tasks.stop()
		ro.drop(Vector2(c.start.x, c.start.z) - c.way * 45.0, atan2(c.way.x, -c.way.y), v)
		ro.autoplay = Guide.new(line)
		ro.autoplay.swing = 0.0
		ro.autoplay.find(ro.rider.pos)
		var most := 0.0
		t = 0.0
		while t < 30.0 and ro.tasks.on == null:
			var had := ro.rider.speed
			ro.step()
			most = maxf(most, absf(ro.rider.speed - had) / DT)
			t += DT
		speeds.append(ro.rider.speed)
		check(most < (50.0 if v < 3.0 else 30.0), "brought to it gently, at most %.0f m/s2" % most)
	check(speeds.all(func(v: float) -> bool: return absf(v - c.pace) < 0.1), "started slow or fast, through the flags at %s m/s" % [speeds])

	# the wing's own runs (Guillaume, 2026-12-29: "Ski vs surf is a menu toggle but wing is a type of run"): its flags open it,
	# whatever is on their feet, no other flags do, and it is folded away once the run is over
	var flights: Array = ro.tasks.all.filter(func(o: Challenges.One) -> bool: return o.kind == Challenges.FLY)
	var fly: Challenges.One = flights[0]
	check(flights.size() == 2 and ro.hud._kits.size() == 2, "%d runs for the wing, and only snowboard or skis to choose on the map" % flights.size())
	var starts := func(o: Challenges.One, kit: int) -> int:
		ro.tasks.stop()
		g.wear(kit)
		ro.put_on(kit)
		ro.drop(Vector2(o.start.x, o.start.z) - o.way * 3.0, atan2(o.way.x, -o.way.y), 3.0)
		ro.autoplay = Guide.new([[o.start.x, o.start.z], [o.start.x + o.way.x * 60.0, o.start.z + o.way.y * 60.0]])
		ro.autoplay.swing = 0.0
		for i in 150:
			ro.step()
		return ro.rider.kit if ro.tasks.on == o else -1
	for kit: int in [Rider.BOARD, Rider.SKIS]:
		for o: Challenges.One in flights:
			check(starts.call(o, kit) == Rider.WING, "%s opens the wing" % o.name)
		check(starts.call(c, kit) == kit, "%s does not" % c.name)
	starts.call(fly, Rider.BOARD)
	ro.tasks.stop()
	ro.autoplay = null
	t = 0.0
	while t < 60.0 and ro.rider.kit == Rider.WING:
		ro.step()
		t += DT
	check(ro.rider.kit == Rider.BOARD and not ro.rider.air, "given up: it is their own board again")
	# down each of them, off every ramp
	for o: Challenges.One in flights:
		ro.tasks.stop()
		ro.drop(Vector2(o.start.x, o.start.z) - o.way * 3.0, atan2(o.way.x, -o.way.y), 3.0)
		ro.autoplay = Guide.new([])
		ro.autoplay.line = o.line
		ro.autoplay.swing = 0.0
		began = false
		t = 0.0
		o.best = 0.0
		o.medal = -1
		var hurt := ""
		var jumps := []
		while t < 150.0 and not (began and ro.tasks.on == null):
			var on_ramp: bool = not ro.rider.air and ro.rider.lip() > 0.35 and m.info.lips.any(func(l: Array) -> bool: return Vector2(l[0] - ro.rider.pos.x, l[1] - ro.rider.pos.z).length() < 5.0)
			ro.autoplay.pop = on_ramp
			ro.step()
			t += DT
			began = began or ro.tasks.on == o
			if ro.rider.hit != "":
				hurt = ro.rider.hit
			if ro.rider.flew > 1.5:
				jumps.append(roundi(ro.rider.landed_far))
		check(began and hurt == "" and jumps.size() >= 3 and jumps.max() > 60 and o.best > 0.0, "%s in %.1f s, jumps of %s m %s" % [o.name, o.best, jumps, hurt])
		o.best = 0.0
		o.medal = -1
	fly.best = 0.0
	fly.medal = -1
	ro.tasks.stop()
	ro.put_on(Rider.BOARD)

	# back up at the top they stand still before the line, for every run and every challenge (Guillaume, 2026-12-30)
	ro.autoplay = null
	for o in ro.tasks.all:
		ro._fade = 0.0
		if o.line.size() > 1 and m.info.pistes.any(func(p: Dictionary) -> bool: return p.name == o.name):
			ro.to_the_top(o.name)
		else:
			ro.again(o)
		for i in 60:
			ro.frame(DT)
		var to := Vector2(ro.rider.pos.x - o.start.x, ro.rider.pos.z - o.start.z)
		var by := to.dot(o.way)
		check(by < -5.0 and by > -16.0 and absf(to.dot(o.way.orthogonal())) < Challenges.GATE and ro.rider.speed < 0.1 and ro.tasks.on == null and ro.rider.pos.y > o.start.y - 0.6, "%s: they start %.0f m before the line" % [o.name, -by])
	ro.tasks.stop()

	# wandering off gives it up
	ro.again(c)
	for i in 60:
		ro.frame(DT)
	ro.tasks.begin(c)
	ro.drop(Vector2(c.start.x - 200.0, c.start.z), 0.0)
	ro.autoplay = null
	for i in 260:
		ro.step()
	check(ro.tasks.on == null, "far from the run for a while: given up")

	# all the ground in view is drawn, whichever way the camera turned since the start
	ro.drop(Roam.HOME, 0.6)
	ro.autoplay = Guide.new([[-376, 1206], [-364, 1188], [-335, 1140], [-270, 1050], [-215, 960]])
	var bare := 0
	var seen := 0
	for i in 900:
		ro.frame(DT)
		if i % 60 == 0:
			for z in range(int(m.origin.y) + 20, int(m.origin.y) + m.size.y * 2, 48):
				for x in range(int(m.origin.x) + 20, int(m.origin.x) + m.size.x * 2, 48):
					if g.cam.is_position_in_frustum(m.on(x, z)):
						seen += 1
						bare += 0 if g.snow.covers(x, z) or _behind(g.cam.global_position, m.on(x, z)) else 1
	check(seen > 1000 and bare == 0, "no hole in the mountain (%d of %d places bare)" % [bare, seen])

	# a slalom, gate by gate, and one of them missed
	c = ro.tasks.all.filter(func(o: Challenges.One) -> bool: return o.name == "La Passerelle")[0]
	check(c.kind == Challenges.GATES and c.gates.size() > 8, "La Passerelle has %d gates" % c.gates.size())
	ro.drop(Vector2(c.start.x, c.start.z) - c.way * 12.0, atan2(c.way.x, -c.way.y), 6.0)
	var through := []
	for q in c.line:                         # down the run to the first of them
		if q.distance_to(Vector2(c.gates[0][0], c.gates[0][1])) < 20.0:
			break
		through.append([q.x, q.y])
	for q: Array in c.gates:
		through.append([q[0], q[1]])
	ro.autoplay = Guide.new(through)
	ro.autoplay.swing = 0.0
	for i in 960:
		ro.frame(DT)
	check(ro.tasks.on == c and ro.tasks.gate > 4 and ro.tasks.missed <= 1, "%d gates on, %d missed" % [ro.tasks.gate, ro.tasks.missed])
	var g_: Array = c.gates[ro.tasks.gate]
	var before := ro.tasks.clock
	var beside := Vector2(g_[0], g_[1]) + Vector2(g_[2], g_[3]).orthogonal() * 12.0 + Vector2(g_[2], g_[3])
	ro.tasks.step(m.on(beside.x, beside.y), 0.0)
	check(ro.tasks.passed == -1 and absf(ro.tasks.clock - before - Challenges.MISS) < 0.01, "one passed outside costs %d s" % roundi(Challenges.MISS))
	ro.tasks.stop()

	# a restaurant
	var h: Huts.Hut = ro.huts.all[1]
	h.been = false
	ro.drop(Vector2(h.terrace.x, h.terrace.z) + h.way * 5.0, 0.0, 2.0)
	ro.autoplay = null
	ro.step()
	check(h.been and ro.huts.seen() >= 1, "%s: come by" % h.name)

	# a fall
	ro.drop(Vector2(-30, 880), 0.6, 10.0)
	ro.autoplay = null
	ro.step()
	ro.rider._crash("landing")
	ro._knocks()
	check(ro.hud._card.visible and ro.hud._ways[0].text == "Keep riding" and ro.hud._way_signs[0].get_meta("sign") == "on", "a fall says what can be done, going on first")
	ro.hud._ways[0].pressed.emit()
	check(ro.rider.down == 0.0 and not ro.hud._card.visible, "up at once")

	# the lifts: asked for and ridden into, and off onto flat ground that the runs leave from
	for l in ro.resort.lifts:
		await process_frame
		var low := INF
		for d in int(l.length):
			var q := l.at(d)
			low = minf(low, q.y - ro.mountain.height(q.x, q.z))
		check(low > 2.8, "%s hangs clear of the snow all the way (%.1f m)" % [l.name, low])
		var amid: Array = l.towers.filter(func(q: Vector3) -> bool: return not l.drag and ro.mountain.ground(q.x, q.z).b > 0.5)
		check(amid.size() <= 4, "and its towers stand beside the runs, but for %d of %d where one follows it" % [amid.size(), l.towers.size()])
	for l in ro.resort.lifts:
		await process_frame                    # what waits to be shown piles up until a picture is drawn: the end took ages
		var f := ro.resort.foot(l)
		var up := Vector2(l.way().x, l.way().z)
		var from := Vector2(f.x, f.z) + up * 34.0 + Vector2(l.across.x, l.across.z) * 8.0
		var fast := 25.0 if l == ro.resort.lifts[1] else 9.0
		ro.drop(from, atan2(f.x - from.x, from.y - f.z), fast)
		ro.autoplay = Guide.new([[from.x, from.y], [f.x, f.z], [f.x - up.x * 30.0, f.z - up.y * 30.0]])
		ro.autoplay.swing = 0.0
		t = 0.0
		var shown_ := false
		while t < 6.0 and ro.state == Roam.RIDE:         # left alone, it never takes anybody (Guillaume, 2026-12-29)
			ro.frame(DT)
			shown_ = shown_ or ro.offered == l and ro.hud._hop.visible
			t += DT
		check(shown_ and ro.state == Roam.RIDE, "%s is offered, and lets them ride past" % l.name)
		ro.drop(from, atan2(f.x - from.x, from.y - f.z), fast)
		ro.autoplay.find(ro.rider.pos)
		t = 0.0
		while t < 20.0 and ro.state == Roam.RIDE:
			ro.frame(DT)
			if ro.offered == l and ro.wanted == null:
				var tap := InputEventScreenTouch.new()
				tap.index = 1
				tap.position = ro.hud._hop.get_global_rect().get_center()
				tap.pressed = true
				g._unhandled_input(tap)
				tap.pressed = false
				g._unhandled_input(tap)
				check(ro.wanted == l and not g.thumb_down() and not g._lifted, "a tap asks for it, and is no jump")
			t += DT
		ro.autoplay = null
		var steps := []
		var on_ := Roam.GLIDE
		var jump := 0.0
		var unseen := 0.0
		var where := []
		var hand := [0.0, 0.0]                       # on a drag lift: off its pole, and the bar off their thighs
		var was := ro.body.global_position
		t = 0.0
		while t < 40.0 and ro.state == Roam.LIFT:
			var dark := ro._fade > 0.9
			ro.frame(DT)
			t += DT
			if ro.state == Roam.LIFT and (steps.is_empty() or steps[-1] != ro._boarding):
				steps.append(ro._boarding)
			if steps.size() > 0 and ro.state == Roam.LIFT and ro._boarding != on_:       # on and off the seat, under the roof
				on_ = ro._boarding
			elif not dark:
				jump = maxf(jump, ro.body.global_position.distance_to(was))
			if l.drag and ro.state == Roam.LIFT and ro._boarding == Roam.UP and ro._lift_t > 0.5 and not dark:
				var to: Vector3 = ro._own_bar.get_shader_parameter("own")
				var bar := ro._own.global_transform * to
				var fist := ro.body.joint("hand_f")
				hand[0] = maxf(hand[0], fist.distance_to(Geometry3D.get_closest_point_to_segment(fist, bar, ro._own.global_position)))
				hand[1] = maxf(hand[1], bar.distance_to((ro.body.joint("thigh_f") + ro.body.joint("shin_f")) * 0.5))
			var mid := ro.body.global_position + Vector3(0, 1, 0)
			var shown := g.cam.unproject_position(mid) / g.cam.get_viewport().get_visible_rect().size
			if ro.state == Roam.LIFT and not dark and (g.cam.is_position_behind(mid) or not Rect2(0, 0, 1, 1).has_point(shown)):
				unseen += DT
				if where.is_empty() or where[-1] != ro._boarding:
					where.append(ro._boarding)
			was = ro.body.global_position
		check(steps == [Roam.GLIDE, Roam.UP, Roam.RISE, Roam.OFF], "%s: in at %d km/h, out on the chair, and off again (%.0f s)" % [l.name, roundi(fast * 3.6), t])
		check(jump < 1.0, "without a jump on the way (%.2f m between two pictures at most)" % jump)
		if l.drag:
			check(ro._own_bar.get_shader_parameter("own") != null and hand[0] < 0.2 and hand[1] < 0.75, "a hand on its pole (%.2f m off), the bar behind them (%.2f m)" % hand)
		check(unseen < 0.1, "and never out of the picture (%.1f s, in %s)" % [unseen, where])
		var r := ro.rider
		var here := Vector2(r.pos.x, r.pos.z)
		check(ro.state == Roam.RIDE and Vector2(here.x - l.top.x, here.y - l.top.z).length() < 30.0 and r.normal().y > 0.985 and r.down == 0.0
			and m.stands(here.x, here.y, 3.0) == Vector3.INF, "standing on flat snow at its top")
		var runs := ro.tops.posts.filter(func(p: Array) -> bool: return p[2].distance_to(r.pos) < 95.0)
		check(runs.size() > 0, "with %d ways down signed" % runs.size())
	# from where each lift lets go, and from the end of each run, to every run that leaves from the same flat: with a thumb
	# that only steers, without being carried off by another lift on the way (Guillaume, 2026-12-28: "Can't get to la
	# passerelle from the nearby lift")
	for p: Dictionary in m.info.pistes:
		await process_frame
		var f := ro.tops.flat_at(Vector2(p.line[0][0], p.line[0][1]), 26.0)
		if f.is_empty():
			continue
		var from := []
		for l in ro.resort.lifts:
			if not l.drag and ro.tops._off(f, Vector2(l.top.x, l.top.z)) < 0.0:
				ro.autoplay = null
				ro.arrive(l)
				while ro.state != Roam.RIDE:
					ro.frame(DT)
				from.append([l.name, Vector2(ro.rider.pos.x, ro.rider.pos.z), ro.rider.dir])
		if from.is_empty():                          # by the foot of a lift: out of the runs that end there
			for o: Dictionary in m.info.pistes:
				var n: int = o.line.size()
				if o != p and ro.tops._off(f, Vector2(o.line[-1][0], o.line[-1][1])) < 6.0:
					from.append([o.name, Vector2(o.line[n - 4][0], o.line[n - 4][1]), atan2(o.line[n - 3][0] - o.line[n - 4][0], o.line[n - 4][1] - o.line[n - 3][1])])
		var out := 1                                 # the first place clear of the flat
		while ro.tops._off(f, Vector2(p.line[out][0], p.line[out][1])) < 2.0:
			out += 1
		for a: Array in from:
			ro.state = Roam.RIDE
			ro.drop(a[1], a[2], 1.0)
			var way := [[a[1].x, a[1].y]]
			way.append_array(p.line.slice(maxi(out - 3, 0), out + 12))
			ro.autoplay = Guide.new(way)
			ro.autoplay.swing = 0.0
			t = 0.0
			var on := false
			while t < 60.0 and ro.state == Roam.RIDE and not on:
				ro.step()
				for q: Array in p.line.slice(out + 2, out + 12):
					on = on or Vector2(ro.rider.pos.x, ro.rider.pos.z).distance_to(Vector2(q[0], q[1])) < p.half
				t += DT
			check(on and t < 45.0, "from %s to %s: %s" % [a[0], p.name, "%.0f s" % t if ro.state == Roam.RIDE else "taken up %s" % ro._lift.name])
			ro.state = Roam.RIDE
	ro.autoplay = null
	ro._cam_mix = 0.0                                # (the camera was on its way over from the last lift)
	# every run that ends at a lift ends on its foot
	for p: Dictionary in m.info.pistes:
		var q := Vector2(p.line[-1][0], p.line[-1][1])
		var near := INF
		for l in ro.resort.lifts:
			var f := ro.resort.foot(l)
			near = minf(near, q.distance_to(Vector2(f.x, f.z)))
		for o: Dictionary in m.info.pistes:            # or on another run, or on the lake
			for e: Array in o.line:
				if o != p:
					near = minf(near, q.distance_to(Vector2(e[0], e[1])))
		if ro.mountain.info.flats.any(func(f: Dictionary) -> bool: return ro.tops._off(f, q) < 16.0):           # or on a lift's flat
			near = 0.0
		if m.ground(q.x, q.y).a < 0.9 and not p.name == "Le Couloir":
			check(near < 60.0, "%s leads on to a lift or a run (%.0f m)" % [p.name, near])

	# round from the lift's end to the run that leaves the other way
	var over: Dictionary = m.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == "Le Passage")[0]
	ro.autoplay = null
	ro.arrive(ro.resort.lifts.filter(func(l: Resort.Lift) -> bool: return l.name == "Les Chalets")[0])
	while ro.state != Roam.RIDE:
		ro.frame(DT)
	var across := [[ro.rider.pos.x, ro.rider.pos.z]]
	across.append_array(over.line.slice(0, 14))
	ro.autoplay = Guide.new(across)
	ro.autoplay.swing = 0.0
	t = 0.0
	while t < 90.0 and Vector2(ro.rider.pos.x - over.line[9][0], ro.rider.pos.z - over.line[9][1]).length() > over.half:
		ro.step()
		t += DT
	check(t < 60.0, "off Les Chalets and round to Le Passage: %.0f s" % t)
	ro.autoplay = null
	ro.tasks.stop()

	# the map
	ro.open_map()
	check(ro.state == Roam.MAP, "MAP")
	var hud := ro.hud
	var size: Vector2 = hud._map.size
	ro.frame(DT)
	hud._part()
	hud._place_names()
	for i in 60:
		hud._settle()
	var badges := hud._spots()
	var nearest := INF
	var astray := 0.0
	for i in badges.size():
		astray = maxf(astray, hud._badge(badges[i]).distance_to(g.cam.unproject_position(badges[i][1])))
		for k in i:
			nearest = minf(nearest, hud._badge(badges[i]).distance_to(hud._badge(badges[k])))
	check(badges.size() == ro.tasks.all.size() and hud._names.is_empty(), "the whole mountain shows the starts of the challenges and nothing else (%d)" % badges.size())
	check(nearest > 34.0 and astray < 90.0, "none of them on another (%.0f px apart), none far from its place (%.0f px)" % [nearest, astray])
	var spot := g.cam.unproject_position(ro.resort.lifts[0].top)
	ro.zoom_map(2.0, spot, size)
	for i in 60:
		ro.frame(DT)
	var there := g.cam.unproject_position(ro.resort.lifts[0].top)
	hud._named = 0.0
	hud._part()
	hud._place_names()
	check(hud._spots().size() == ro.tasks.all.size() + ro.resort.lifts.size() + ro.huts.all.size() and hud._names.size() > 20, "closer up the lifts, the restaurants and the names (%d)" % hud._names.size())
	check(ro.map_zoom == 2.0 and there.distance_to(spot) < 40.0, "closer, round the fingers (%.0f px off)" % there.distance_to(spot))
	ro.slide_map(Vector2(9000, 0), size)
	ro.zoom_map(0.1, size * 0.5, size)
	check(ro.map_zoom == 1.0 and ro.map_off.length() < 0.001, "and never off the paper")
	for i in 60:
		ro.frame(DT)
	hud._part()
	for i in 60:
		hud._settle()
	var amid: Vector2 = hud._badge(hud._spots().filter(func(q: Array) -> bool: return q[2] == "Le Grand Blanc")[0])
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.pressed = down
		e.position = amid
		hud._touch_map(e)
	check(hud._chosen is Challenges.One and hud._chosen.name == "Le Grand Blanc" and hud._pick.visible and "km" in hud._pick_note.text, "a tap on a start: that run")
	var stood := ro.rider.pos
	check(ro.marker != Vector3.INF and ro.marker_name == "Le Grand Blanc" and ro.state == Roam.MAP and ro.rider.pos == stood, "it puts a marker there, and nobody is carried off")
	var bare_ := Vector2.ZERO
	for x in range(400, 1500, 100):
		for z in range(-1700, -900, 100):
			if _by_itself(g, m.on(x, z), "") > 36.0:
				bare_ = Vector2(x, z)
	check(bare_ != Vector2.ZERO, "there is bare mountain between the runs")
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.pressed = down
		e.position = g.cam.unproject_position(m.on(bare_.x, bare_.y))
		hud._touch_map(e)
	check(ro.marker.distance_to(m.on(bare_.x, bare_.y)) < 25.0, "a tap on the bare mountain marks that place (%.0f m off)" % ro.marker.distance_to(m.on(bare_.x, bare_.y)))
	g._save()
	var kept := ro.marker
	ro.unmark()
	g.roam.marker = kept
	g.roam.marker_name = "Marker"
	g._save()
	ro.marker = Vector3.INF
	g._load()
	check(ro.marker.distance_to(kept) < 0.5, "and it is still there the next day")
	ro.close_map()
	ro.drop(Vector2(kept.x + 10.0, kept.z), 0.0, 3.0)
	ro.step()
	check(ro.marker == Vector3.INF, "come to it: it is gone")

	# the edge
	ro.drop(Vector2(m.origin.x + 40.0, 0), -PI * 0.5, 10.0)
	for i in 60:
		ro.frame(DT)
	check(m.inside(ro.rider.pos.x, ro.rider.pos.z, Roam.SAFE), "the edge of the map brings you back to a lift")
	_others(g)
	_station(g)
	_big_gate(g)
	_best_line(g)
	_on_the_road(g)
	_music(g)
	_steps()
	if FileAccess.file_exists(save):
		DirAccess.copy_absolute(save, Game.SAVE)
		DirAccess.remove_absolute(save)


## Nobody comes out of thin air or goes up in it (Guillaume, 2026-12-29), and nobody else is on the hard runs.
func _others(g: Game) -> void:
	var ro := g.roam
	for name_: String in ["Le Hameau", "Combe Noire"]:
		var run: Dictionary = m.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == name_)[0]
		var line := Guide.past(run)
		var way := Vector2(line[2][0] - line[1][0], line[2][1] - line[1][1])
		ro.drop(Vector2(line[1][0], line[1][1]), atan2(way.x, -way.y), 6.0)
		ro.traffic.scatter(ro.rider.pos)
		ro.autoplay = Guide.new(line)
		var was := {}
		var pops := 0
		var hard := 0
		var met := {}
		for i in 60 * 24:
			ro.frame(DT)
			for k in ro.traffic._all.size() + Roam.FRIENDS:
				var o: Traffic.One = ro.traffic._all[k] if k < ro.traffic._all.size() else null
				var there: bool = o.node.visible if o else true
				var at: Vector3 = o.node.position if o else ro.friends[k - ro.traffic._all.size()].pos
				if i > 30 and (was[k][0] != there or there and was[k][1].distance_to(at) > 6.0):
					pops += 1 if was[k][0] and ro.traffic.seen(was[k][1], g.cam) or there and ro.traffic.seen(at, g.cam) else 0
				was[k] = [there, at]
				hard += 1 if o and not o.run.is_empty() and Traffic.hard(o.run) else 0
				if there and at.distance_to(ro.rider.pos) < 120.0:
					met[k] = true
		check(pops == 0 and hard == 0, "down %s nobody appears or vanishes in sight (%d), nor rides where it is hard; %d met" % [name_, pops, met.size()])
	ro.autoplay = null


## Life by the lifts and the groomers (Guillaume, 2026-12-30: "Ok for life around the lifts and grooming").
func _station(g: Game) -> void:
	var ro := g.roam
	for p: Dictionary in g.mountain.info.pistes:      # no run ends against a wall (Guillaume, 2026-12-30: "The slope ending in a vertical climb is")
		var end := Vector2(p.line[-1][0], p.line[-1][1])
		var on := (end - Vector2(p.line[-6][0], p.line[-6][1])).normalized()
		var rise := 0.0
		for d in range(4, 45, 4):
			for aside: float in [-0.35, 0.0, 0.35]:
				var q := end + on.rotated(aside) * d
				rise = maxf(rise, g.mountain.height(q.x, q.y) - g.mountain.height(end.x, end.y))
		check(rise < 4.0, "%s: open ground where it ends (%.1f m up)" % [p.name, rise])
	for l in g.resort.lifts:                 # where people wait for it, the snow is level
		var q := l.bottom - l.way() * 12.0
		var fall := absf(l.bottom.y - g.mountain.height(q.x, q.z)) / 12.0
		check(fall < 0.16, "%s: level where they wait (%.0f %%)" % [l.name, fall * 100.0])
	check(ro.boards.places.size() == g.resort.lifts.size(), "a piste map by every lift (%d)" % ro.boards.places.size())
	for name_: String in ["Le Sommet", "La Dent Blanche", "Téléski du Cross"]:
		var q: Queues.Line = ro.queues.lines.filter(func(l: Queues.Line) -> bool: return l.lift.name == name_)[0]
		var l := q.lift
		g.cam.look_at_from_position(ro.queues.place(l, Vector2(0, -34)) + Vector3(0, 6, 0), l.bottom + Vector3.UP)
		ro.queues.tick(DT, g.cam)
		var was := {}
		var pops := 0
		var up := 0
		var least := 99
		var late := 0.0
		for i in 60 * 60:
			g.resort.tick(DT, g.cam.position)
			ro.queues.tick(DT, g.cam)
			var there := 0
			for o in q.all:
				there += 1 if o.node.visible else 0
				if was.has(o):
					var before: Array = was[o]
					if before[0] and not o.node.visible:
						up += 1
						late = maxf(late, o.at.distance_to(ro.queues._load(l, o)))
					elif o.node.visible and (not before[0] and ro.traffic.seen(o.node.position, g.cam) and g.cam.is_position_in_frustum(o.node.position)
							or before[0] and before[1].distance_to(o.node.position) > 0.3):
						pops += 1
				was[o] = [o.node.visible, o.node.position]
			least = mini(least, there)
		check(up >= 5 and late < 0.7 and pops == 0 and least >= 2, "at %s %d go up in a minute, each at their seat as it comes (%.1f m), %d appear in sight, never fewer than %d wait" % [name_, up, late, pops, least])
	var gr := ro.groomers
	check(gr.all.size() >= 8 and gr.busy.is_empty(), "%d groomers, parked by day" % gr.all.size())
	for o in gr.all:
		var run: Dictionary = m.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == o.run)[0]
		check(not Traffic.hard(run) and _off_run(run, o.path[0]) > 2.5 and _in_way(o) <= 3, "%s: parked beside the run, and nothing in its way" % o.run)
	var one := gr.all[0]
	var far := 0.0
	var at := one.node.position
	for i in 30 * 180:
		gr.tick(1 / 30.0, 0.9, Vector3.ZERO, g.cam, ro.traffic)
		far = maxf(far, at.distance_to(one.node.position))
		at = one.node.position
	ro.boards.tick(gr.busy)
	check(one.out and one.s > 400.0 and far < 0.5, "in the evening they are at work: %.0f m in three minutes" % one.s)
	check(gr.reveal(Rect2(one.path[60] - Vector2(20, 20), Vector2(40, 40))).size() > 5, "and leave fresh ribs behind them")
	check(ro.boards.lamps[one.run][0].modulate == Boards.BUSY, "the boards say so")
	check(gr.hit(one.node.position) != Vector3.INF, "nobody rides through one")
	# a challenge there: who is in sight drives off the run, who isn't is parked at once ("Snow plow should not interfere With challenges")
	var race: Challenges.One = ro.tasks.all.filter(func(c: Challenges.One) -> bool: return c.name.begins_with(one.run))[0]
	var its: Dictionary = m.info.pistes.filter(func(p: Dictionary) -> bool: return p.name == one.run)[0]
	g.cam.look_at_from_position(one.node.position + Vector3(0, 12, 45), one.node.position)
	gr.clear_for([race])
	var took := 0.0
	while took < 20.0 and _off_run(its, Vector2(one.node.position.x, one.node.position.z)) < 2.0:
		g.cam.look_at_from_position(one.node.position + Vector3(0, 12, 45), one.node.position)
		gr.tick(1 / 30.0, 0.9, Vector3.ZERO, g.cam, ro.traffic)
		took += 1 / 30.0
	check(gr.held.has(one) and took < 12.0 and one.s > 0.0, "in sight, it is off the run %.0f s after a challenge comes up" % took)
	gr.clear_for([])
	for i in 30 * 12:
		gr.tick(1 / 30.0, 0.9, Vector3.ZERO, g.cam, ro.traffic)
	check(one.aside == Vector2.INF and one.pace > 1.0, "and goes back to its work after it")
	g.cam.position = Vector3(0, 6000, 0)
	gr.clear_for([race])
	gr.tick(DT, 0.9, Vector3.ZERO, g.cam, ro.traffic)
	check(one.s == 0.0 and Vector2(one.node.position.x, one.node.position.z).distance_to(one.path[0]) < 0.1, "out of sight, it is parked at once")
	gr.clear_for([])
	var most := 0
	for c in ro.tasks.all:                   # and no car drives onto a crossing on the way of one
		ro.roads.clear_for([c])
		if ro.roads._shut.is_empty():
			continue
		most += 1
		var inside := {}
		g.cam.position = ro.roads._shut.keys()[0][3] + Vector3(0, 300, 0)      # (far from it they just drive on)
		for i in 30 * 40:
			ro.roads.tick(1 / 30.0, Vector3(0, 9000, 0), [], g.cam)
			for car in ro.roads.cars:
				for x: Array in ro.roads._shut:
					if car.road == x[0] and car.s > x[1] - 1.0 and car.s < x[2] + 1.0 and i > 30 * 12:
						inside[car] = true
		check(inside.is_empty(), "%s: no car on its crossing" % c.name)
	ro.roads.clear_for([])
	check(most >= 3, "%d challenges go over a road" % most)      # (Le Torrent and Le Grand Blanc end theirs above it)
	for o in gr.all:                         # and in the morning
		g.cam.position = Vector3(0, 6000, 0)
	gr.tick(DT, 0.3, Vector3.ZERO, g.cam, ro.traffic)
	check(gr.busy.is_empty() and not one.out, "back at their places in the morning")


func _off_run(run: Dictionary, p: Vector2) -> float:
	var best := INF
	for a: Array in run.line:
		best = minf(best, p.distance_to(Vector2(a[0], a[1])))
	return best - run.half


func _in_way(o: Groomers.One) -> int:
	var n := 0
	for q in o.path:
		n += 1 if m.stands(q.x, q.y, 1.8) != Vector3.INF else 0
	return n


## The music: three layers of the same length, the beat with speed, the attack in a challenge, and it can be turned off (Guillaume, 2026-12-30).
func _music(g: Game) -> void:
	var mu := g.music
	var long := []
	for i in 3:
		long.append(roundi(mu._all.get_sync_stream(i).get_length() * 100.0))
	check(long[0] == long[1] and long[1] == long[2] and long[0] > 6000, "music in three layers, all %.1f s long" % (long[0] / 100.0))
	for i in 200:
		mu.tick(0.05, 0.0, false)
	check(mu._much == [1.0, 0.0, 0.0], "calm when they stand")
	for i in 200:
		mu.tick(0.05, 20.0, false)
	check(mu._much == [1.0, 1.0, 0.0], "a beat when they ride")
	for i in 200:
		mu.tick(0.05, 20.0, true)
	check(mu._much == [0.0, 0.0, 1.0], "and the attack in a challenge")
	mu.on = false
	mu.tick(0.05, 0.0, false)
	check(not mu._player.playing, "off is off")
	mu.on = true


## The next gate is marked by an arch, well over whoever rides through; the one passed fades (Guillaume, 2026-12-31).
func _big_gate(g: Game) -> void:
	var tasks := g.roam.tasks
	var there := true
	var worst := 0
	for c in tasks.all:
		if c.gates.is_empty():
			continue
		tasks.begin(c)
		for i in c.gates.size() + 1:
			tasks.gate = i
			var t := Time.get_ticks_usec()
			tasks._point()
			worst = maxi(worst, Time.get_ticks_usec() - t)
			var big := tasks._big[0]
			var home := i == c.gates.size()
			there = there and big.visible != home and (home or Vector2(big.position.x - c.gates[i][0], big.position.z - c.gates[i][1]).length() < 0.1) and (i == 0 or tasks._big[1].visible)
			if not home:
				var feet: PackedVector3Array = big.material_override.get_shader_parameter("feet")
				for f in feet:                       # each flare outside its flag: nothing in the way through
					there = there and Vector2(f.x, f.z).length() > c.half + 1.0
			for k in 100:
				for b in tasks._big:
					b.tick(DT)
			there = there and big.whole() != home and not tasks._big[1].visible
		tasks.stop()
	check(there and not tasks._big.any(func(b: BigGate) -> bool: return b.visible), "smoke beside every next gate, clear of the way through, gone once through")
	check(worst < 12000, "a gate is marked without a hitch (%.1f ms at worst)" % (worst / 1000.0))


## The best run is ridden again by a faint rider, by the clock of the race.
func _best_line(g: Game) -> void:
	var tasks := g.roam.tasks
	var m := g.roam.mountain
	var c: Challenges.One = tasks.all.filter(func(o: Challenges.One) -> bool: return o.name == "Les Lacets")[0]
	var held := [c.best, c.medal, c.splits, tasks.lines.duplicate(), tasks.fresh]
	c.best = 0.0
	tasks.lines.clear()
	# down its line at 20 m/s
	var at := func(t: float, pace: float) -> Vector3:
		var d := t * pace
		for k in c.line.size() - 1:
			var l := c.line[k].distance_to(c.line[k + 1])
			if d <= l:
				var q := c.line[k].lerp(c.line[k + 1], d / l)
				return m.on(q.x, q.y)
			d -= l
		return m.on(c.line[-1].x, c.line[-1].y)
	tasks.begin(c)
	check(not tasks.rival.visible, "no faint rider before there is a best run")
	var t := 0.0
	for k in 1200:
		t += DT
		tasks.step(at.call(t, 20.0), DT)
	var clock := tasks.clock
	tasks.settle(c, clock)
	tasks.stop()
	check(tasks.fresh and tasks.lines.has(c.name) and absf(tasks.lines[c.name][-1].w - clock) < 0.01, "the best run is kept with its times")
	var path := "user://lines_test.dat"
	tasks.save_lines(path)
	var size := FileAccess.get_file_as_bytes(path).size()
	tasks.lines.clear()
	tasks.load_lines(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(tasks.lines.has(c.name) and not tasks.fresh and size < 20000, "and is there again from its file (%d bytes for 20 s)" % size)
	# the same run again, slower: the faint rider is where the first was
	tasks.begin(c)
	var off := 0.0
	var cost := 0
	var seen := tasks.rival.visible
	t = 0.0
	for k in 600:
		t += DT
		tasks.step(at.call(t, 20.0), DT)
		var was := Time.get_ticks_usec()
		tasks.rival.tick(tasks.clock, 0.0, Vector3.ZERO)
		cost += Time.get_ticks_usec() - was
		var p: Vector3 = tasks.rival.place(t)
		off = maxf(off, p.distance_to(at.call(t, 20.0)))
	check(seen and tasks.rival.visible and off < 1.5, "the faint rider rides that run at its pace (%.2f m off at most, %.2f ms a step)" % [off, cost / 600000.0])
	var b := tasks.rival.body
	var shapes := b.find_children("*", "MeshInstance3D", true, false)
	check(shapes.all(func(q: MeshInstance3D) -> bool: return q.layers & Figure.LAYER == 0 and q.cast_shadow == 0), "without a shadow")
	tasks.rival.tick(tasks.clock, DT, tasks.rival.rider.pos)
	var hid := not b.visible
	tasks.rival.tick(tasks.clock, DT, tasks.rival.rider.pos + Vector3(6, 0, 0))
	check(hid and b.visible, "it is not drawn over the rider when level with them")
	for kit: int in [Rider.SKIS, Rider.WING, Rider.BOARD]:
		tasks.rival.wear(kit, true)
		check(b.kit == kit and b.goofy and b.find_children("*", "MeshInstance3D", true, false).all(func(q: MeshInstance3D) -> bool:
			return q.material_override == tasks.rival._look), "faint from head to foot (kit %d)" % kit)
	tasks.rival.wear(Rider.BOARD, false)
	for k in 900:
		t += DT
		tasks.rival.tick(t, DT, Vector3.ZERO)
	check(not tasks.rival.visible, "and is gone once home")
	_faint_jump(g)
	var on := tasks.ghost
	g.roam.hud._ghost.pressed.emit()
	tasks.begin(c)
	var gone := tasks.ghost != on and tasks.rival.visible != on
	g._load()
	gone = gone and tasks.ghost != on
	g.roam.hud._ghost.pressed.emit()
	tasks.begin(c)
	check(gone and tasks.ghost == on and tasks.rival.visible == on, "the ghost is switched off and on from the map, and that is remembered")
	tasks.step(at.call(DT, 20.0), DT)
	tasks.settle(c, clock + 5.0)
	check(absf(tasks.lines[c.name][-1].w - clock) < 0.01, "a slower run does not take its place")
	tasks.stop()
	c.best = held[0]
	c.medal = held[1]
	c.splits = held[2]
	tasks.lines = held[3]
	tasks.fresh = held[4]


## It jumps where they jumped, and rides on the snow everywhere else.
func _faint_jump(g: Game) -> void:
	var m := g.roam.mountain
	var c: Challenges.One = g.roam.tasks.all.filter(func(o: Challenges.One) -> bool: return o.name == "Les Lacets")[0]
	var way := (c.line[1] - c.line[0]).normalized()
	var best := PackedVector4Array()
	for k in 40:
		var q := c.line[0] + way * k * 3.0
		var u := (k - 15) / 6.0
		best.append(Vector4(q.x, m.height(q.x, q.y) + (2.0 * (1.0 - u * u) if absf(u) < 1.0 else 0.0), q.y, k * BestLine.EVERY))
	var rival := g.roam.tasks.rival
	rival.ride(best)
	var flew := [99.0, 0.0]
	var under := 0.0
	var landings := 0
	for k in 460:
		var was := rival.rider.air
		rival.tick((k + 1) * DT, DT, Vector3.ZERO)
		var r := rival.rider
		under = minf(under, r.pos.y - m.height(r.pos.x, r.pos.z))
		landings += int(was and not r.air)
		if r.air:
			flew = [minf(flew[0], k * DT), maxf(flew[1], k * DT)]
	check(landings == 1 and absf(flew[0] - 1.9) < 0.35 and absf(flew[1] - 4.1) < 0.35 and under > -0.01, "it is in the air where they were (%.1f to %.1f s) and never in the snow" % [flew[0], flew[1]])
	rival.stop()


## On tarmac nobody leaves a line or throws snow, and it sounds of it.
func _on_the_road(g: Game) -> void:
	var m := g.roam.mountain
	var im := Mountain._picture("paint", Image.FORMAT_RGBA8)
	var held := m.level
	var wrong := 0
	var all_ := 0
	for r: Dictionary in m.info.roads:
		for i in range(2, r.line.size() - 2, 5):
			if int(r.line[i][3]) == 2 or int(r.line[i - 1][3]) == 2 or int(r.line[i + 1][3]) == 2:
				continue
			m.level = r.line[i][2]
			var c := im.get_pixel(roundi((r.line[i][0] - m.origin.x) / m.cell), roundi((r.line[i][1] - m.origin.y) / m.cell))
			if c.a > 0.95:
				all_ += 1
				wrong += int(m.tarmac(r.line[i][0], r.line[i][1]) < 1.0 or c.r < 0.7)
	m.level = held
	check(all_ > 800 and wrong == 0, "a road is where it is drawn (%d places, %d wrong)" % [all_, wrong])
	var x: Vector3 = g.roam.roads.crossings.filter(func(q: Array) -> bool: return q[2] - q[1] > 15.0)[0][3]
	var down := m.normal(x.x, x.z)
	var way := Vector2(down.x, down.z).normalized()
	var r := Rider.new(m)
	r.put(Vector3(x.x - way.x * 14.0, 0, x.z - way.y * 14.0), atan2(way.x, -way.y), 14.0)
	g.snow.reset()
	var on_road := []
	var beside := 0.0
	var loud := [0.0, 0.0]
	var deep := 0.0
	for k in 100:
		r.step(DT, 0.0)
		if r.air:
			continue
		g.snow.press(r)
		g.sfx.ride(r, DT, true)
		if r.tarmac == 1.0:
			on_road.append(r.pos)
			deep = maxf(deep, r.sunk)
			loud[0] = maxf(loud[0], g.sfx._vol.road)
		elif r.tarmac == 0.0:
			beside = minf(beside, g.snow.dent_at(r.pos.x, r.pos.z))
			loud[1] = g.sfx._vol.road
	var marks := on_road.slice(4, -4).filter(func(p: Vector3) -> bool: return g.snow.dent_at(p.x, p.z) != 0.0)
	check(on_road.size() > 12 and marks.is_empty() and beside < -0.005 and deep == 0.0, "no line in the tarmac, one in the snow beside it (%d steps on it)" % on_road.size())
	check(loud[0] > 0.3 and loud[1] < 0.02, "it scrapes there, and there alone (%.2f, %.2f)" % loud)
	r.tarmac = 1.0
	r.air = false
	r.landed = 6.0
	var before := g.powder._next
	g.powder.from(r, DT)
	var none := g.powder._next == before
	r.tarmac = 0.0
	g.powder.from(r, DT)
	check(none and g.powder._next != before, "and throws up no snow there")
	g.snow.reset()


func _drawn_anew(ro: Roam) -> void:
	var last := {"drawn": Challenges.DRAWN - 1}
	for o in ro.tasks.all:
		last[o.name] = [50.0, 1, []]
	var held := {}
	for o in ro.tasks.all:
		held[o.name] = [o.best, o.medal, o.splits]
	ro.tasks.unpack(last)
	check(ro.tasks.all.all(func(o: Challenges.One) -> bool: return o.medal == 1 and (o.best == 0.0) == (o.name in Challenges.ANEW[Challenges.DRAWN])), "only the runs drawn anew lose their best times")
	for o in ro.tasks.all:
		o.best = held[o.name][0]
		o.medal = held[o.name][1]
		o.splits.assign(held[o.name][2])
