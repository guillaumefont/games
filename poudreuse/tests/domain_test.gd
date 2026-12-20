extends SceneTree
## The domain as data: every piste runs downhill all the way, no tree stands on a piste,
## gates and snowflakes lie on their piste, the unlock chain reaches every piste from the
## first one, and the terrain has no hole or spike.

var fails := 0


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


func _initialize() -> void:
	var d := Domain.new()
	for p in d.pistes:
		var ok := true
		var z: float = p.z0
		var h0 := d.height(Domain.center_x(p, z), z)
		while z + 20.0 <= float(p.z1):
			z += 20.0
			var h := d.height(Domain.center_x(p, z), z)
			if h >= h0 - 0.5:
				ok = false
				print("    %s climbs at z %d" % [p.id, z])
			h0 = h
		check(ok, "%s runs downhill all the way" % p.id)
		var clear := true
		for t in d.trees():
			if t.y > float(p.z0) and t.y < float(p.z1) and absf(t.x - Domain.center_x(p, t.y)) < float(p.width) * 0.5 + 1.0:
				clear = false
		check(clear, "%s has no tree on it" % p.id)
		var on := true
		for g in p.gates:
			if absf(g.x - Domain.center_x(p, g.y)) + g.z > float(p.width) * 0.5:
				on = false
		for f in p.flakes:
			if absf(f.x - Domain.center_x(p, f.y)) > float(p.width) * 0.5:
				on = false
		check(on, "%s's gates and snowflakes are on the piste" % p.id)
		check(Run.describe(p.challenge) != "", "%s has a challenge" % p.id)
		for u in p.unlocks:
			check(not d.piste(u).is_empty(), "%s opens a real piste (%s)" % [p.id, u])
	# start gates: side by side at START_Z, none overlapping, on the open summit (no trees)
	var spans: Array = []
	for p in d.pistes:
		var cx := Domain.center_x(p, Domain.START_Z)
		spans.append([cx - Domain.gate_half(p), cx + Domain.gate_half(p), p.id])
		check(is_equal_approx(float(p.z0), Domain.START_Z), "%s starts at the start gates" % p.id)
		check(d.tree_hit(cx, Domain.START_Z - 10.0, 3.0) == Vector2.INF, "%s's start gate has no tree in front" % p.id)
	spans.sort_custom(func(a, b): return a[0] < b[0])
	var apart := true
	for k in spans.size() - 1:
		if spans[k][1] + 6.0 > spans[k + 1][0]:
			apart = false
			print("    %s and %s gates overlap" % [spans[k][2], spans[k + 1][2]])
	check(apart, "start gates stand apart")
	check(d.gate_crossed(Vector2(Domain.center_x(d.pistes[0], 0.0), 10.0), Vector2(Domain.center_x(d.pistes[0], 0.0), 25.0)).get("id", "") == d.pistes[0].id,
		"skiing through a gate names its piste")
	check(d.gate_crossed(Vector2(-390, 10), Vector2(-390, 25)).is_empty(), "skiing past the gates names none")
	# lifts: a cleared line all the way up
	var clear_line := true
	for t in d.trees():
		for l in Domain.LIFTS:
			if absf(t.x - float(l[0])) < 6.0:
				clear_line = false
	check(clear_line, "no tree on the lift lines")
	# the summit plateau rises gently above the gates
	check(d.height(0, Domain.TOP) > d.height(0, 0) and d.grad(0, Domain.TOP).y > -0.25, "the summit plateau is gentle at the lift's drop")
	# the unlock chain reaches every piste
	var open := {d.pistes[0].id: true}
	var grew := true
	while grew:
		grew = false
		for p in d.pistes:
			if open.has(p.id):
				for u in p.unlocks:
					if not open.has(u):
						open[u] = true
						grew = true
	check(open.size() == d.pistes.size(), "every piste can be opened from %s" % d.pistes[0].id)
	# smooth terrain: no step bigger than the slope allows between 2 m samples
	var worst := 0.0
	for j in range(0, int(Domain.LENGTH), 7):
		for i in range(-int(Domain.HALF) + 10, int(Domain.HALF) - 10, 7):
			var g := d.grad(i, j)
			worst = maxf(worst, g.length())
	check(worst < 3.0, "terrain has no cliff inside the domain (steepest gradient %.2f)" % worst)
	print("domain_test: ", "FAILED %d" % fails if fails else "all passed")
	quit(1 if fails else 0)
