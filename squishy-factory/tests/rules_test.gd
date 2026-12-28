extends SceneTree
## Orders of every rush only use what is open, get richer, start with what was just won; matching; scores.

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		print("  FAIL ", what)
		fails += 1


func _ids(o: Dictionary) -> Array:
	var a := [o.type, o.fill.base]
	if o.fill.color != null: a.append(o.fill.color)
	if o.fill.glitter: a.append("glitter")
	if o.fill.beads: a.append("beads")
	if o.type != "pot":
		if o.skin.color != null: a.append(o.skin.color)
		if o.skin.clear: a.append("skinclear")
		if o.strass: a.append("strass")
		if o.wax: a.append("wax")
		if o.charm: a.append(o.charm)
	a.erase("foam")
	return a


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var means := []
	for n in Rules.RUSHES.size():
		var sum := 0.0
		var count := 0
		for k in 150:
			var orders := Rules.make_orders(n, rng)
			check(orders.size() == int(Rules.RUSHES[n].orders), "rush %d order count" % (n + 1))
			var news := Rules.won_by(n).filter(func(o): return o.group != "Couleurs").map(func(o): return o.id)
			if news:
				check(_ids(orders[0]).any(func(i): return news.has(i)), "rush %d opens with what was just won" % (n + 1))
			for o in orders:
				for id in _ids(o):
					check(Rules.is_open(id, n), "rush %d uses %s" % [n + 1, id])
				check(Rules.extras(o) <= maxi(Rules.RUSHES[n].max, 1), "rush %d order too rich" % (n + 1))
				var s := Rules.spec_of(o)
				check(Rules.matches(s, o), "the picture of an order matches it")
				check(Rules.words(o).size() > 0, "words")
				if o.type in Rules.FOAMS:
					check(o.fill.color == o.skin.color and not o.skin.clear and not o.fill.glitter, "foam has one colour and no bits")
				s.fill.beads = not s.fill.beads
				check(not Rules.matches(s, o), "beads added or left out are noticed")
				sum += Rules.extras(o)
				count += 1
		means.append(sum / count)
		check(Rules.won_by(n + 1).size() > 0, "rush %d gives something" % (n + 1))
	print("  options per order: ", means.map(func(m): return snappedf(m, .1)))
	check(means[0] == 0.0 and means[4] > means[1] and means[9] > means[5] and means[14] > means[10] and means[14] > 3.5, "orders get richer")
	var pot := {"type": "pot", "fill": {"base": "glossy", "color": "rose", "glitter": false, "beads": false}}
	check(is_equal_approx(Rules.care(pot), 1), "care of a perfect pot")
	check(Rules.fill_score(Rules.FILL) == 1.0 and Rules.fill_score(.2) == 0.0, "filling score")
	check(Rules.fill_score(Rules.FILL + .05) < 1.0 and Rules.fill_score(Rules.FILL + .05) > .8, "yellow is good, only green is perfect")
	check(Rules.rush_stars([1.0, 1.0], 50, 100) == 3 and Rules.rush_stars([.5], 1, 100) == 1, "stars")
	print("rules test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
