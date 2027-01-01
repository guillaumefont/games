class_name Board
extends RefCounted
## A generated board (tools/board_gen.gd) built into a Table. The lower third is Le Zinc's and is
## the same on every board (flippers, slings, inlanes, outlanes, corner guides, shooter lane,
## arch): players keep their muscle memory and only the shots above change ("Pinball board
## generation theory", Guillaume's doc, 2026-12-09).
##
## The spec is plain JSON, in centimetres like the table (x right, y up the table):
##   orbits:   [{side: "left"|"right", guide_x, y0, y1, gate (default true)}]
##   ramps:    [{mouth: [x, y], dir: [x, y], half: mouth half-width, path: [[x, y, z]...], wire}]
##   scoop:    {p: [x, y], kick: [vx, vy], light: [x, y] (optional: where its insert sits)}
##   lock:     {slots: [[x, y]...], z}  balls sunk in the scoop are stored there, the last one
##             releases them all (multiball)
##   banks:    [{c: [x, y], n: [x, y], count, w}]   drop targets, facing n (line: true, gap: one behind another
##             down a lane, c the first; they stay down until the scoop behind them takes a ball)
##   standups: [{c: [x, y], n: [x, y], w}]          flush: true where a block's face is right behind it
##   bumpers:  [[x, y]...]
##   lanes:    {guides: [x...], y0, y1}
##   digital:  [{kind, ...}]   elements only a digital table can have (Guillaume, 2026-12-09:
##             "objects fly off, explosions, secret doors"):
##             {kind: "kiosk", c: [x, y], r, ramp}: a newspaper kiosk that sinks into the table
##             when la caisse bursts, over a secret door; a ball through it comes out on ramp
##             `ramp`'s descent (Le Zinc's espresso machine trick)
##             {kind: "crates", c: [x, y], half, trigger, goal}: a stack of wine
##             crates walls in the saucer at c; `goal` trigger shots ("+"-joined kinds: ramp, orbit, drop, bank) blow it up (the crates fly off
##             the table) and open the cellar for a jackpot; it is rebuilt after
##   stages:   [{name, sub, what, goal}]  multi-stage board: `goal` events of kind `what` (any
##             kind the rules see, "+"-joined) move to the next stage; after the last, back to
##             the first with a big award
##   walls:    [{pts: [[x, y]...], stage: [lo, hi], style: "crates"|"panel"|"wall"}]  solid
##             polylines present only in those stages (they blow up, sink or rise between)
##   toggles:  [{pivot: [x, y], len, a, b (degrees), on, start: "a"|"b"}]  diverter flaps that
##             swing between two angles each time an `on` event happens ("orbit", "ramp:1"...)
##   loops:    [{walls: [[[x, y]...]...], sensor: [[x, y], [x, y]], kind: "loop"|"cuplane", id}]
##             shot lanes on the playfield: a loop that goes up one side of a ramp, round behind
##             it and back down the other ("loop" when the ball crosses the sensor either way),
##             or a short lane up into the cups ("cuplane" going up)
##   arrows:   [{p: [x, y], deg, text}]  painted shot-line arrows, one per shot of the fan
##   upper:    {pivot: [x, y], right, len, rest, up, stage: [lo, hi]}  a flipper on the playfield
##   flippers: [{pivot, right, len, rest, up}...]  more playfield flippers (Sim.flippers after the deck's)
##   length:   the table's length in cm (default 128; the arch's centre is length - 26)
##             (worked by its side's button) that rises out of the table in those stages
##   deck:     {poly: [[x, y]...], z, walls: [[[x, y]...]...], flippers: [{pivot, right, len, rest,
##             up}], bottles: [{c, n, w}], sensors: [{a, b, kind, id}], drain: "scoop"}
##             the mezzanine, a raised second playfield on its own layer (Table.DECK; the
##             two-level playfield of US 4,606,545, expired): solid underneath, its own flippers
##             (worked by their side's buttons), bottle targets and lanes. A ramp with `to_deck`
##             ends on it; a ball off its open edge goes down the stairs (a hatch) and comes out
##             of the scoop.
##   surface:  {c: [x, y], r, gap: [x0, x1], exit: y}  a second, smaller table above the arch (Table.up_*): its parts are in the
##             usual lists; ramps end on it, its drain is the gap in the arch below it
##   palm:     {c: [x, y], r, nuts}  a palm tree on a round islet: each hit shakes a coconut down, the last one pays
##   ramps also take carry: [d, v]  from d on along it the ball goes at least v (a long way up to the second table)
##   arch_gate: [[x, y], [x, y]]  a one-way gate across the arch: a ball going round clockwise
##             passes, one coming the other way is turned down into the field
##   corner:   "square": the top right corner squared off (a small rounding) instead of the arch
##   corner_r: the square corner's rounding radius (default 5)
##   ramps also take mouth_back_ext [side -1, side +1]: a mouth wall reaching further down,
##             mouth_open [side -1, side +1]: a mouth wall splayed out at its front (a funnel)
##             mouth_shown [side -1, side +1]: draw that mouth wall past the sensor line (no mouth plastics)
##   deflectors: false: no deflectors at the far ends of the arch (a board without orbits whose own
##             lanes take the ball there)
##   rails:    [[[x, y]...]...]  plain guide walls on the playfield (lanes drawn by hand)
##   posts:    [[x, y]...]       rubber posts
##   sensors:  [{a, b, kind, id}]  lines on the playfield, e.g. kind "orbit" across a hand-drawn
##             side lane
##   paint:    [{pts, w, color}]  painted bands on the playfield (floor lanes), drawing only
##   shooter_top: y where the shooter lane's separator stops (a launch ramp takes the ball up; no lane gate)
##   pins:     [[x, y]...]       bowling pins standing on the floor: a hit lights one, all of them lit are a strike
##   small_loop: [[a, b], [a, b]]  a horseshoe lane's two ends: up through one and down through the other is a "loop"
##   holes:    [{p, kick}...]    shallow holes in the floor: a slow ball drops in and is kicked out, all of them lit pay
##   zip:      {a, b, time}       a finished row of falling targets zips the flippers together for a while
##   belt:     {a, b, r, plates, lap}  an oval counter with plates going round on it, to be taken by hitting it
##   web:      {c, r}             a spider's web on the floor that slows balls and holds a slow one
##   sheep:    {spots: [[x, y], ...], count}   bumpers that walk from spot to spot, round and round
##   whale:    {mouth, hole, kick}   a ball that gets into the mouth is blown out of the hole
##   dam:      {a, b, lodge, stream: [[x, y], ...], w}   logs from a to the round lodge: three hits break them, then water runs down the stream and carries slow balls
##   vine:     {at, length}       a monkey on a vine that a ball can swing out to the bananas on each side
##   moles:    [[x, y], ...]     targets that take turns to come up out of the floor
##   cat:      {at, r}                  a cat that bats away what comes within r of this spot, then dozes off
##   puff:     {at, r: [small, big]}  a round bumper that swells with every hit, then lets its air out
##   ants:     {path}             ants that carry the picnic from a block's roof over the floor to their hole
##   clock:    {face, bird, door} a clock on the floor (x, y, radius) and its cuckoo, which comes out of `door` on the hour
##   dive:     {at, tip, rings}    a diving board: a ball that runs into `at` flies off over `tip`, the faster the farther
##   roo:      {at, hops}         a kangaroo that takes the ball in its pouch and leaps up the table (hops: x, y, height)
##   duck:     {a, b, period}     a target that glides to and fro between a and b
##   mill:     {c, r, wind}      four sails turning freely round c: a ball spins them, the wind never lets them stop
##   captive:  {a: [x, y], b: [x, y], pull}  a ball kept in a lane: it rests at a, a hit drives it up towards the bell at b
##   disc:     {c: [x, y], r, spin}  a record turning flush in the floor: it turns the path of a ball rolling
##             over it (spin: rad/s, positive anticlockwise); every standup hit reverses it
##   blocks:   [{name, pts: [[x, y]...], style}]  solid islands filling dead space (a closed outline;
##             style "bank": the body of a standup bank, "fill": a small filler drawn like the walls; low: 1 cm tall wood beside the side wall,
##             under a ramp leaving the board)
##   gates:    [{a, b, pass: [x, y], via (default none: [x, y], the curve's corner)}]  one-way gates: a ball crossing along `pass` goes through
##   covers:   {res, z, runs: [[row, x0, x1]...], edge}  raised plastic panels over the dead zones (drawing only)
##   ramps_outside: true where ramps may ride outside the playfield (tests let balls on a ramp go 7 cm out)
##   ramps also take two_way: its far end (on the floor) is an entrance too ("ramp_back" sensor),
##   far_mouth: that end gets mouth walls and posts like the first one;
##             exit_keep: share of its speed a ball keeps leaving the far end (a launch ramp: 1),
##             floor_sides: where it runs lower than a ball, its sides are walls on the playfield too
##   ramps also take fed (a rail starting inside a block: no mouth, no sensor) and branch [ramp
##             indices] (the far end hands the ball to those rails in turn: board 3's switch),
##   ramps also take: ring (a wire's end is a ring the ball drops through, losing its speed),
##             plastic_to (fraction of the length where a plastic ramp becomes a wireform),
##             draw_to (drawn only up to there: it rides onto another ramp), mouth_layers "own"
##             (mouth walls on the playfield and its own layer only, so other ramps pass over it),
##             mouth_back / mouth_front (mouth wall lengths), roof false (no pointed roof
##             behind the mouth: a ball on the playfield rolls on under the raised ramp)
## Generated boards have no upper flipper unless `upper` says so.

const MOUTH_BACK := 3.0      # mouth walls start this far before the ramp's sensor line
const MOUTH_FRONT := 5.0     # and end this far past it


static func v2(a: Variant) -> Vector2:
	return Vector2(a[0], a[1])


static func build(t: Table, spec: Dictionary) -> void:
	t.has_upper = false
	t.has_door = false
	t.has_crates = false
	t.has_scoop = spec.has("scoop")
	if t.has_scoop:
		t.scoop = v2(spec.scoop.p)
		t.scoop_kick = v2(spec.scoop.kick)
		if spec.scoop.has("light"):
			t.scoop_light = v2(spec.scoop.light)
	t.lock_slots.clear()
	for q in spec.get("lock", {}).get("slots", []):
		t.lock_slots.append(v2(q))
	t.lock_z = float(spec.get("lock", {}).get("z", 2.6))
	t.lock_vertical = spec.get("lock", {}).get("vertical", false)
	t.lock_tilt = float(spec.get("lock", {}).get("tilt", 0.0))
	t.lock_lean = v2(spec.get("lock", {}).get("lean", [-1.0, 0.0])).normalized()
	t.lock_feed = int(spec.get("lock", {}).get("feed", -1))
	t.has_disc = spec.has("disc")
	if t.has_disc:
		t.disc = v2(spec.disc.c)
		t.disc_r = float(spec.disc.r)
		t.disc_spin = float(spec.disc.spin)
	t.square_corner = spec.get("corner", "") == "square"
	t.corner_r = float(spec.get("corner_r", 5.0))
	_cabinet(t, spec)
	t.wall_r = float(spec.get("wall_r", 0.35))
	_lower(t, spec)
	for rl in spec.get("rails", []):
		for i in rl.size() - 1:
			t.segs.append(Table.Seg.new(v2(rl[i]), v2(rl[i + 1]), t.wall_r, 0.45, "wall"))
	for bl in spec.get("blocks", []):
		var pts: Array = bl.pts
		for i in pts.size():
			if bl.get("style", "") == "bank" and _is_target_face(spec, v2(pts[i]), v2(pts[(i + 1) % pts.size()])):
				continue   # the standup is the face there: a wall over it would take the hit and nothing would count
			var bs := Table.Seg.new(v2(pts[i]), v2(pts[(i + 1) % pts.size()]), 0.3, 0.4, "wall")
			bs.hidden = bl.get("style", "") == "hidden"   # a sealed pocket: its outline isn't drawn either
			t.segs.append(bs)
	for gt in spec.get("gates", []):
		var way := v2(gt.pass).normalized()
		var line := gate_line(gt)
		for i in line.size() - 1:
			var gs := Table.Seg.new(line[i], line[i + 1], 0.15, 0.3, "gate")
			gs.one_way = way
			if line.size() > 2:
				var gn := (line[i + 1] - line[i]).orthogonal().normalized()
				gs.one_way = gn if gn.dot(way) > 0.0 else -gn
				gs.curve = line
			t.segs.append(gs)
	for q in spec.get("posts", []):
		t.circles.append(Table.Circle.new(v2(q), 0.65, 0.7, "post"))
	for sd in spec.get("sensors", []):
		t.sensors.append(Table.Sensor.new(v2(sd.a), v2(sd.b), sd.kind, int(sd.id)))
	for i in spec.get("small_loop", []).size():
		t.sensors.append(Table.Sensor.new(v2(spec.small_loop[i][0]), v2(spec.small_loop[i][1]), "turn", i))
	for o in spec.get("orbits", []):
		_orbit(t, o)
	var ramps: Array = spec.get("ramps", [])
	for i in ramps.size():
		_ramp(t, ramps[i], i)
	if spec.has("deck"):
		_deck(t, spec.deck)
		for i in ramps.size():
			if ramps[i].get("to_deck", false):
				t.ramps[i].to_deck = true
	if spec.has("palm"):
		t.circles.append(Table.Circle.new(v2(spec.palm.c), float(spec.palm.r), 0.9, "palm"))
	if spec.has("arch_gate"):
		var ga := v2(spec.arch_gate[0])
		var gb := v2(spec.arch_gate[1])
		var gs := Table.Seg.new(ga, gb, 0.15, 0.3, "gate")
		var gn := (gb - ga).orthogonal().normalized()
		# passes the clockwise way round the arch (from the left, over the top, to the right)
		var cw := Vector2(ga.y - Table.ARC_C.y, -(ga.x - Table.ARC_C.x)).normalized()
		gs.one_way = gn if gn.dot(cw) > 0.0 else -gn
		t.segs.append(gs)
	var banks: Array = spec.get("banks", [])
	var id := 0
	for bank in banks:
		var c := v2(bank.c)
		var n := v2(bank.n).normalized()
		var along := n.orthogonal()
		var count := int(bank.count)
		var w: float = bank.w
		var ids := range(id, id + count)
		t.drop_groups.append({"ids": ids, "line": bank.get("line", false) or bank.get("gate", false), "row": bank.get("row", false)})
		if bank.get("line", false) or bank.get("row", false):
			# one behind another down a lane, the first in front
			for k in count:
				var m := c - n * float(bank.gap) * k
				t.segs.append(Table.Seg.new(m - along * w * 0.5, m + along * w * 0.5, 0.25, 0.3, "drop", id))
				id += 1
			continue
		var half := count * w * 0.5
		for k in count:
			var a := c + along * (-half + k * w)
			t.segs.append(Table.Seg.new(a, a + along * w, 0.25, 0.3, "drop", id))
			if bank.get("gate", false):
				t.segs[-1].front = n
			id += 1
		if bank.get("gate", false):
			continue             # nothing behind it: the way to the scoop
		# shallow behind a drop bank: a dropped target must not leave a pocket a ball can sit in
		# when the bank comes back up (a bot game rattled there for 20 minutes)
		var first := t.segs.size()
		_backing(t, c, n, half, 1.2)
		if bank.get("flush", false):     # inside the block behind it: solid, but not drawn over the block's top
			for i in range(first, t.segs.size()):
				t.segs[i].hidden = true
	var standups: Array = spec.get("standups", [])
	for i in standups.size():
		var c := v2(standups[i].c)
		var n := v2(standups[i].n).normalized()
		var half: float = standups[i].w * 0.5
		var along := n.orthogonal()
		t.segs.append(Table.Seg.new(c - along * half, c + along * half, 0.25, 0.35, "standup", i))
		if standups[i].get("flush", false):      # a block's own face is right behind it: only its two posts
			t.circles.append(Table.Circle.new(c - along * half, 0.55, 0.6, "post"))
			t.circles.append(Table.Circle.new(c + along * half, 0.55, 0.6, "post"))
		else:
			_backing(t, c, n, half)
	var bumpers: Array = spec.get("bumpers", [])
	for i in bumpers.size():
		var br: float = bumpers[i][2] if bumpers[i].size() > 2 else Table.BUMPER_R   # [x, y, r]: a big pop
		t.circles.append(Table.Circle.new(v2(bumpers[i]), br, 0.6, "bumper", i))
	for i in spec.get("pins", []).size():
		t.circles.append(Table.Circle.new(v2(spec.pins[i]), Table.PIN_R, 0.5, "pin", i))
	for d in spec.get("digital", []):
		if d.kind == "kiosk" and int(d.ramp) < t.ramps.size():
			var c := v2(d.c)
			var r: float = d.r
			t._poly(kiosk(c, r), 0.25, 0.4, "espresso")   # "espresso": the sim sinks it with the door
			t.has_door = true
			t.door_zone = Rect2(c - Vector2(r + 0.6, r + 0.6), Vector2(2.0 * r + 1.2, 2.0 * r + 1.2))
			var ramp: Table.Ramp = t.ramps[int(d.ramp)]
			var k := ramp.pts.size() * 13 / 20      # on the way down
			t.door_out = Vector2(ramp.pts[k].x, ramp.pts[k].y)
			t.door_ramp = int(d.ramp)
		if d.kind == "crates":
			t.has_crates = true
			t.crates_c = v2(d.c)
			t.crates_half = d.half
			t.crate_trigger = d.trigger
			t.crate_goal = int(d.goal)
			t._poly(crates(t.crates_c, t.crates_half), 0.3, 0.3, "crate")
	for lp in spec.get("loops", []):
		for w in lp.walls:
			for i in w.size() - 1:
				t.segs.append(Table.Seg.new(v2(w[i]), v2(w[i + 1]), t.wall_r, 0.45, "wall"))
		t.sensors.append(Table.Sensor.new(v2(lp.sensor[0]), v2(lp.sensor[1]), lp.kind, int(lp.id)))
	t.stages = spec.get("stages", [])
	for w in spec.get("walls", []):
		var pts: Array = w.pts
		var st: Array = w.get("stage", [1, 99])
		var poly := PackedVector2Array()
		if pts.size() > 3 and v2(pts[0]) == v2(pts[-1]):
			for q in pts:
				poly.append(v2(q))
		for i in pts.size() - 1:
			var sg := Table.Seg.new(v2(pts[i]), v2(pts[i + 1]), 0.35, 0.4, "stagewall")
			t.segs.append(sg)
			t.stage_segs.append([sg, int(st[0]), int(st[1]), w.get("style", "wall"), poly])
	for tg in spec.get("toggles", []):
		var p := v2(tg.pivot)
		var l: float = tg.len
		var segs := []
		for k in ["a", "b"]:
			var ang := deg_to_rad(float(tg[k]))
			var sg := Table.Seg.new(p, p + Vector2(cos(ang), sin(ang)) * l, 0.3, 0.35, "toggle", t.toggles.size())
			t.segs.append(sg)
			segs.append(sg)
		t.toggles.append({"pivot": p, "len": l, "a": deg_to_rad(float(tg.a)), "b": deg_to_rad(float(tg.b)),
			"segs": segs, "on": tg.on, "start": tg.get("start", "a")})
	if spec.has("upper"):
		var u: Dictionary = spec.upper
		var st: Array = u.get("stage", [1, 99])
		t.upper = {"pivot": v2(u.pivot), "right": u.right, "len": u.len, "rest": u.rest, "up": u.up,
			"lo": int(st[0]), "hi": int(st[1]), "speed": float(u.get("speed", 0.0))}
	if spec.has("lanes"):
		var g: Array = spec.lanes.guides
		var y0: float = spec.lanes.y0
		var y1: float = spec.lanes.y1
		# outer_walls: the first and last guides are the zone's own walls (only sensors there)
		var inner: Array = g.slice(1, g.size() - 1) if spec.lanes.get("outer_walls", false) else g
		for x in inner:
			t.segs.append(Table.Seg.new(Vector2(x, y0), Vector2(x, y1), t.wall_r, 0.5, "wall"))
			t.circles.append(Table.Circle.new(Vector2(x, y1), 0.6, 0.6, "post"))
			t.circles.append(Table.Circle.new(Vector2(x, y0), 0.6, 0.7, "post"))
		for i in g.size() - 1:
			t.sensors.append(Table.Sensor.new(Vector2(g[i], (y0 + y1) * 0.5), Vector2(g[i + 1], (y0 + y1) * 0.5), "lane", i))
	if spec.get("pins_as_walls", false):
		_walls_as_thick_as_pins(t, spec)


## Guillaume, 2026-12-12: "each time you've put a pin at the end of a wall, make sure that the wall
## is as thick as the pin": a post on a wall's end takes the wall's radius, so they read as one
## piece. (Growing the wall instead narrowed the inlanes of the older boards and trapped balls; a
## wall's end is round already, so a smaller post opens no gap.)
static func _walls_as_thick_as_pins(t: Table, spec: Dictionary) -> void:
	# the top lanes' guides keep their round heads: a ball must roll off them into a lane, never
	# balance on a pin as thin as the guide
	var top_y: float = spec.lanes.y1 if spec.has("lanes") else INF
	for c in t.circles:
		if c.kind != "post" or absf(c.c.y - top_y) < 0.2:
			continue
		for s in t.segs:
			if s.kind == "wall" and s.r > 0.0 and s.r < c.r and (s.layer == c.layer or s.layer < 0 or c.layer < 0) \
					and (c.c.distance_to(s.a) < 0.2 or c.c.distance_to(s.b) < 0.2):
				c.r = s.r
				break


## A one-way gate's flap from `a` to `b`: straight, or (`via`) one smooth curve that leaves `a`
## towards `via` and reaches `b` from it, so that it runs on from the walls at both its ends.
static func gate_line(gt: Dictionary) -> PackedVector2Array:
	var a := v2(gt.a)
	var b := v2(gt.b)
	if not gt.has("via"):
		return PackedVector2Array([a, b])
	var c := v2(gt.via)
	var line := PackedVector2Array()
	for i in 11:
		var u := i / 10.0
		line.append(a.lerp(c, u).lerp(c.lerp(b, u), u))
	return line


## Cabinet walls, plunger, shooter lane and its gate, and the deflectors at the top of the arch
## where no orbit lane takes the ball.
static func _cabinet(t: Table, spec: Dictionary) -> void:
	var sides := {}
	for o in spec.get("orbits", []):
		sides[o.side] = true
	t._poly(PackedVector2Array([Vector2(0, -6), Vector2(0, Table.ARC_C.y)]), 0.0, 0.45)
	for piece in t.rim_pieces(0.0):
		t._poly(piece, 0.0, 0.45)
	if t.has_up:
		t._poly(t.up_rim(), 0.0, 0.45)
	t._poly(PackedVector2Array([Vector2(Table.W, Table.ARC_C.y), Vector2(Table.W, -6)]), 0.0, 0.45)
	t.segs.append(Table.Seg.new(Vector2(Table.PLAY_W, Table.PLUNGER_Y), Vector2(Table.W, Table.PLUNGER_Y), 0.0, 0.1, "plunger"))
	var top := Table.ARC_C.y - 1.0     # the shooter lane's separator ends just under the arch
	if spec.has("shooter_top"):
		# a launch ramp takes the ball up out of a short shooter lane: no gate at the top
		top = float(spec.shooter_top)
		t.segs.append(Table.Seg.new(Vector2(Table.PLAY_W, -6), Vector2(Table.PLAY_W, top), 0.3, 0.45, "wall"))
		t.circles.append(Table.Circle.new(Vector2(Table.PLAY_W, top), 0.5, 0.45, "post"))
	else:
		_shooter(t, top)
	# A ball going round the arch clockwise (a left orbit) meets the right orbit's gate if there
	# is one, else this deflector puts it in the upper field (Le Zinc's).
	if not spec.get("deflectors", true):
		return
	if not sides.has("right"):
		t.segs.append(Table.Seg.new(Table.DEFLECT_A, Table.DEFLECT_B, 0.35, 0.5, "wall"))
		t.circles.append(Table.Circle.new(Table.DEFLECT_B, 0.6, 0.7, "post"))
	# The launch goes round anticlockwise: the left orbit's one-way gate or this deflector
	# stops it at the far end of the arch (doc: "Launch deflector").
	if not sides.has("left"):
		var a := Table.mirror(Table.DEFLECT_A)
		var b := Table.mirror(Table.DEFLECT_B)
		t.segs.append(Table.Seg.new(a, b, t.wall_r, 0.5, "wall"))
		t.circles.append(Table.Circle.new(b, 0.6, 0.7, "post"))


static func _shooter(t: Table, top: float) -> void:
	t.segs.append(Table.Seg.new(Vector2(Table.PLAY_W, -6), Vector2(Table.PLAY_W, top), 0.3, 0.45, "wall"))
	t.circles.append(Table.Circle.new(Vector2(Table.PLAY_W, top), 0.5, 0.45, "post"))
	var gate := Table.Seg.new(Vector2(48.2, top + 0.5), Vector2(51.95, top + 2.6), 0.15, 0.3, "gate")
	gate.one_way = Vector2(-2.1, 3.75).normalized()
	t.segs.append(gate)


## The skeleton's lower third, as on Le Zinc: inlane/outlane separators, angular inlane guides,
## slingshots, corner guides to the drain, lane sensors.
static func _lower(t: Table, spec: Dictionary) -> void:
	if spec.has("lower"):
		var lw: Dictionary = spec.lower
		t.sep_top = v2(lw.sep_top)
		t.guide_a = v2(lw.guide_a)
		t.guide_b = v2(lw.guide_b)
		t.sling_a = v2(lw.sling[0])
		t.sling_b = v2(lw.sling[1])
		t.sling_c = v2(lw.sling[2])
		var cn := []
		for q in lw.corner:
			cn.append(v2(q))
		t.corner = cn
		t.drain_x = cn[-1].x
		if lw.has("kick_gate"):
			t.kick_gate = [v2(lw.kick_gate[0]), v2(lw.kick_gate[1])]
		for w in lw.get("walls", []):
			for right in [false, true]:
				for i in w.size() - 1:
					var a := v2(w[i])
					var b := v2(w[i + 1])
					t.segs.append(Table.Seg.new(Table.mirror(a) if right else a, Table.mirror(b) if right else b, t.wall_r, 0.45, "wall"))
	for right in [false, true]:
		var m := func(p: Vector2) -> Vector2: return Table.mirror(p) if right else p
		t.circles.append(Table.Circle.new(m.call(t.sep_top), 0.65, 0.75, "post"))
		var lane := PackedVector2Array([t.sep_top, t.guide_a, t.guide_b])
		for i in lane.size():
			lane[i] = m.call(lane[i])
		t._poly(lane, t.wall_r, 0.3)
		var a: Vector2 = m.call(t.sling_a)
		var b: Vector2 = m.call(t.sling_b)
		var c: Vector2 = m.call(t.sling_c)
		var side := 1 if right else 0
		t.segs.append(Table.Seg.new(a, c, 0.35, 0.7, "sling", side))
		t.segs.append(Table.Seg.new(a, b, 0.35, 0.5, "wall"))
		t.segs.append(Table.Seg.new(b, c, 0.35, 0.5, "wall"))
		for p in [a, b, c]:
			t.circles.append(Table.Circle.new(p, 0.55, 0.7, "post"))
		var pts := PackedVector2Array()
		for p in t.corner:
			pts.append(m.call(p))
		var n0 := t.segs.size()
		t._poly(pts, 0.3, 0.3)
		if t.kick_gate.size() == 2:
			# the gate's stretch of the guide is drawn as the gate, not as a rail
			var g0: Vector2 = m.call(t.kick_gate[0])
			var g1: Vector2 = m.call(t.kick_gate[1])
			for i in range(n0, t.segs.size()):
				var sg: Table.Seg = t.segs[i]
				if (sg.a.distance_to(g0) < 0.01 and sg.b.distance_to(g1) < 0.01) or (sg.a.distance_to(g1) < 0.01 and sg.b.distance_to(g0) < 0.01):
					sg.hidden = true
	var sx := t.sep_top.x
	if t.kick_gate.size() == 2:
		# the kick sensor runs just over the gate, across the outlane's foot
		var u: Vector2 = (t.kick_gate[1] - t.kick_gate[0]).normalized()
		var up := Vector2(-u.y, u.x)
		var g: Vector2 = t.kick_gate[0]
		var a0: Vector2 = g + u * ((0.0 - g.x) / u.x) + up * (Table.BALL_R + 0.6)
		var a1: Vector2 = g + u * ((sx - g.x) / u.x) + up * (Table.BALL_R + 0.6)
		t.sensors.append(Table.Sensor.new(a0, a1, "outlane", 0))
		t.sensors.append(Table.Sensor.new(Table.mirror(a0), Table.mirror(a1), "outlane", 1))
	else:
		t.sensors.append(Table.Sensor.new(Vector2(0, 24.0), Vector2(sx, 24.0), "outlane", 0))
		t.sensors.append(Table.Sensor.new(Table.mirror(Vector2(0, 24.0)), Table.mirror(Vector2(sx, 24.0)), "outlane", 1))
	t.sensors.append(Table.Sensor.new(Vector2(sx, 26.0), t.sling_b + Vector2(0, 3.0), "inlane", 0))
	t.sensors.append(Table.Sensor.new(Table.mirror(Vector2(sx, 26.0)), Table.mirror(t.sling_b + Vector2(0, 3.0)), "inlane", 1))


## An orbit: a lane up a side wall into the arch, with a one-way gate at its top.
static func _orbit(t: Table, o: Dictionary) -> void:
	var left: bool = o.side == "left"
	var gx: float = o.guide_x
	var y0: float = o.y0
	var y1: float = o.y1
	t.segs.append(Table.Seg.new(Vector2(gx, y0), Vector2(gx, y1), t.wall_r, 0.45, "wall"))
	t.circles.append(Table.Circle.new(Vector2(gx, y0), 0.6, 0.7, "post"))
	var outer := 0.0 if left else Table.PLAY_W
	var sid := 0 if left else 1
	var sy := y0 + (y1 - y0) * 0.6
	t.sensors.append(Table.Sensor.new(Vector2(outer, sy), Vector2(gx, sy), "orbit", sid))
	# a one-way gate at the top: the ball goes up and round the arch, and the deflector or the
	# other orbit's gate at the far end puts it in the upper field (the launch does the same)
	if not o.get("gate", true):
		return     # no gate: a ball that falls short comes back down its lane (an arch_gate turns the launch)
	var tip := Vector2(0.05, y1 + 3.0) if left else Vector2(Table.PLAY_W - 0.05, y1 + 3.0)
	var g := Table.Seg.new(Vector2(gx, y1), tip, 0.15, 0.3, "gate")
	g.one_way = Vector2(3.0 if left else -3.0, absf(gx - outer)).normalized()
	t.segs.append(g)


## A ramp: the mouth (side walls on every layer, a pointed roof behind on the floor) and the
## sloped ride on its own layer, ending in an inlane.
static func _ramp(t: Table, r: Dictionary, i: int) -> void:
	if r.get("fed", false):
		_fed_ramp(t, r)
		return
	var c := v2(r.mouth)
	var dir := v2(r.dir).normalized()
	var p := dir.orthogonal()
	var hw: float = r.half
	var spec_plastics: bool = t.spec.get("mouth_plastics", true)
	var a0 := c - dir * float(r.get("mouth_back", MOUTH_BACK))
	var a1 := c + dir * float(r.get("mouth_front", MOUTH_FRONT))
	# mouth walls on every layer, or ("own") only on the playfield and this ramp's layer, so that
	# another ramp can pass over the mouth
	var layers := [0, i + 1] if r.get("mouth_layers", "") == "own" else [-1]
	# mouth_back_ext [side -1, side +1]: a side wall that reaches further down, shared with the lane
	# beside it (tools/model/zmodel.py _share)
	var ext: Array = r.get("mouth_back_ext", [0.0, 0.0])
	# mouth_open [side -1, side +1]: that wall splays out at the front, a funnel into the mouth
	var opn: Array = r.get("mouth_open", [0.0, 0.0])
	# mouth_shown [side -1, side +1]: that wall is drawn past the sensor too, where a floor part
	# (a drop row) leans on it (Guillaume, 2026-12-13: the ball hit an unseen wall there)
	var shown: Array = r.get("mouth_shown", [false, false])
	for side in [-1.0, 1.0]:
		var o := float(opn[0 if side < 0.0 else 1])
		var s0: Vector2 = a0 - dir * float(ext[0 if side < 0.0 else 1]) + p * side * o
		for ly in layers:
			# on the ramp's own layer the mouth walls stop at the sensor line, where the ramp's own
			# walls take over (past it, a straight mouth wall cut across a ramp that turns at once:
			# ENSEMBLE's ramp 3 wedged balls there), and only hit balls near the start (a ramp's
			# return may pass over its own mouth: ENSEMBLE's ramp 1)
			var bare: bool = ly <= 0 and not spec_plastics
			var sw := Table.Seg.new(s0 + p * side * hw, (a1 if ly <= 0 and not bare else c) + p * side * hw, 0.4, 0.4, "wall")
			sw.layer = ly
			if ly > 0:
				sw.along = 0.0
			t.segs.append(sw)
			if bare:
				# no plastic over the mouth (Guillaume: "remove this"): the wall is drawn up to the
				# sensor line only; on under the ramp it's still there, unseen
				var hid := Table.Seg.new(c + p * side * hw, a1 + p * side * hw, 0.4, 0.4, "wall")
				hid.layer = ly
				hid.hidden = not bool(shown[0 if side < 0.0 else 1])
				t.segs.append(hid)
			# the post at the wall's foot only on the floor: a ball on the ramp is past it, and on
			# the ramp's layer it would stop a return passing over the mouth (ENSEMBLE's ramp 1,
			# 2026-12-17: balls stuck on its wire right over its own mouth post)
			if ly <= 0:
				var post := Table.Circle.new(s0 + p * side * hw, 0.7, 0.7, "post")
				post.layer = ly
				t.circles.append(post)
	if r.get("roof", true):
		var apex := a1 + dir * 2.6
		for rs in [Table.Seg.new(a1 + p * hw, apex, 0.4, 0.3, "wall"), Table.Seg.new(apex, a1 - p * hw, 0.4, 0.3, "wall")]:
			rs.hidden = not spec_plastics    # under the ramp: unseen without a mouth plastic
			t.segs.append(rs)
	var s := Table.Sensor.new(c + p * hw, c - p * hw, "ramp", i)
	s.layer = -1
	t.sensors.append(s)
	var path := []
	for q in r.path:
		path.append(Vector3(q[0], q[1], q[2]))
	var rp := t._add_ramp(path, float(r.get("inner_half", t.spec.get("ramp_half", 2.0))), hw - 0.4, r.get("wire", true), 7.0, r.get("two_way", false), float(r.get("top_half", -1.0)), v2(r.get("narrow", [-1.0, -1.0])))
	if r.has("exit_keep"):
		rp.exit_keep = float(r.exit_keep)
	if r.has("carry"):
		rp.carry_d = float(r.carry[0])
		rp.carry_v = float(r.carry[1])
	if r.get("two_way", false):
		# its far end lies on the floor and is an entrance too: a sensor across it
		var e := Vector2(path[-1].x, path[-1].y)
		var e0 := Vector2(path[-3].x, path[-3].y)
		var ep := (e - e0).normalized().orthogonal()
		var sb := Table.Sensor.new(e + ep * hw, e - ep * hw, "ramp_back", i)
		sb.layer = -1
		t.sensors.append(sb)
		if r.get("far_mouth", false):
			# dressed like the first mouth: a wall and a post on each side (L'AIMANT, both ends are shot at)
			var ed := (e - e0).normalized()
			for side in [-1.0, 1.0]:
				var foot: Vector2 = e + ed * float(r.get("mouth_back", MOUTH_BACK)) + ep * side * hw
				t.segs.append(Table.Seg.new(foot, e + ep * side * hw, 0.4, 0.4, "wall"))
				var under := Table.Seg.new(e + ep * side * hw, e - ed * float(r.get("mouth_front", MOUTH_FRONT)) + ep * side * hw, 0.4, 0.4, "wall")
				under.layer = 0
				under.hidden = true
				t.segs.append(under)
				t.circles.append(Table.Circle.new(foot, 0.7, 0.7, "post"))
	if r.get("floor_sides", false):
		_low_sides(t, rp, float(r.get("mouth_front", MOUTH_FRONT)) + 1.0, r.get("lane_over", []))
	if r.has("plastic_to"):
		rp.plastic_to = rp.length() * float(r.plastic_to)
	rp.ring = r.get("ring", false)
	if r.has("draw_to"):
		rp.draw_to = rp.length() * float(r.draw_to)
	for k in r.get("branch", []):
		rp.branch.append(int(k))


## A rail out of a block (Guillaume, 2026-12-16, board 3): it starts up in the air inside the block,
## with no mouth on the floor; another ramp's `branch` puts the ball on it.
static func _fed_ramp(t: Table, r: Dictionary) -> void:
	var path := []
	for q in r.path:
		path.append(Vector3(q[0], q[1], q[2]))
	var half := float(r.get("inner_half", t.spec.get("ramp_half", 2.0)))
	var rp := t._add_ramp(path, half, half, r.get("wire", true), 7.0, false)
	rp.fed = true
	rp.ring = r.get("ring", false)
	if r.has("exit_keep"):
		rp.exit_keep = float(r.exit_keep)
	if r.has("plastic_to"):
		rp.plastic_to = rp.length() * float(r.plastic_to)


## Where a ramp runs lower than a ball over the playfield, its sides are walls for balls on the
## floor too (a ball once rolled in under ENSEMBLE's ramp 3, only 3 cm high, and sat there).
static func _low_sides(t: Table, rp: Table.Ramp, from_d: float, lane_over: Array = []) -> void:
	var low := Table.BALL_R * 2.0 + 1.2   # up to ~4 cm: a ball rolled in under ENSEMBLE ramp 2 at 3.3 cm and sat there
	var to_d := rp.length() - (from_d if rp.two_way else 0.0)
	var edge := func(k: int, side: float) -> Vector2:
		var p := Vector2(rp.pts[k].x, rp.pts[k].y)
		var q := Vector2(rp.pts[mini(k + 1, rp.pts.size() - 1)].x, rp.pts[mini(k + 1, rp.pts.size() - 1)].y)
		var o := Vector2(rp.pts[maxi(k - 1, 0)].x, rp.pts[maxi(k - 1, 0)].y)
		return p + (q - o).normalized().orthogonal() * side * (rp.half_at(rp.cum[k]) + 0.2)
	var runs := []      # [first, last] point indices where the ramp is lower than a ball
	var first := -1
	for k in rp.pts.size():
		var keep := rp.pts[k].z < low and rp.cum[k] >= from_d and rp.cum[k] <= to_d
		# over a lane, 3 cm up or more (zmodel `lane_over`): balls in the lane roll on under it
		for run in lane_over:
			if rp.cum[k] >= float(run[0]) and rp.cum[k] <= float(run[1]):
				keep = false
		if keep and first < 0:
			first = k
		elif not keep and first >= 0:
			runs.append([first, k - 1])
			first = -1
	if first >= 0:
		runs.append([first, rp.pts.size() - 1])
	for run in runs:
		var a: int = run[0]
		var e: int = run[1]
		for side in [-1.0, 1.0]:
			for k in range(a, e):
				t.segs.append(Table.Seg.new(edge.call(k, side), edge.call(k + 1, side), 0.25, 0.4, "rampside"))
		# closed across where it comes down lower than a ball (not at a mouth or a floor end)
		# (a run cut short only by the mouth or far-end margins is open there: ENSEMBLE's two-way
		# ramp 3 had its far end walled off, so the right flipper could never get in)
		if rp.cum[a] > from_d + 0.5 and a > 0 and rp.pts[a - 1].z >= low:
			t.segs.append(Table.Seg.new(edge.call(a, -1.0), edge.call(a, 1.0), 0.25, 0.4, "rampside"))
		if e < rp.pts.size() - 1 and rp.cum[e] < to_d - 0.5 and rp.pts[e + 1].z >= low:
			t.segs.append(Table.Seg.new(edge.call(e, -1.0), edge.call(e, 1.0), 0.25, 0.4, "rampside"))

## The mezzanine: a solid block on the playfield under it, and on its own layer its walls,
## flippers (Sim builds them from t.deck), bottles and lanes.
static func _deck(t: Table, d: Dictionary) -> void:
	t.deck = d
	t.deck_z = d.get("z", 5.0)
	var poly := PackedVector2Array()
	for q in d.poly:
		poly.append(v2(q))
	t.deck_poly = poly
	for i in poly.size():
		t.segs.append(Table.Seg.new(poly[i], poly[(i + 1) % poly.size()], 0.35, 0.4, "deckside"))
	var on := func(sg: Table.Seg) -> void:
		sg.layer = Table.DECK
		t.segs.append(sg)
	for w in d.get("walls", []):
		for i in w.size() - 1:
			on.call(Table.Seg.new(v2(w[i]), v2(w[i + 1]), t.wall_r, 0.45, "wall"))
	var bottles: Array = d.get("bottles", [])
	for i in bottles.size():
		var c := v2(bottles[i].c)
		var n := v2(bottles[i].n).normalized()
		var half: float = bottles[i].w * 0.5
		var along := n.orthogonal()
		on.call(Table.Seg.new(c - along * half, c + along * half, 0.25, 0.35, "bottle", i))
	if not bottles.is_empty():
		# one pointed back behind the whole row (no V between bottles for a ball to sit in)
		var n0 := v2(bottles[0].n).normalized()
		var al := n0.orthogonal()
		var e0: Vector2 = v2(bottles[0].c) - al * bottles[0].w * 0.5
		var e1: Vector2 = v2(bottles[-1].c) + al * bottles[-1].w * 0.5
		var apex: Vector2 = (e0 + e1) * 0.5 - n0 * maxf(2.5, e0.distance_to(e1) * 0.45)
		on.call(Table.Seg.new(e0, apex, 0.3, 0.3, "wall"))
		on.call(Table.Seg.new(apex, e1, 0.3, 0.3, "wall"))
	for sd in d.get("sensors", []):
		var s := Table.Sensor.new(v2(sd.a), v2(sd.b), sd.kind, int(sd.id))
		s.layer = Table.DECK
		t.sensors.append(s)


## The crate stack's outline: a diamond, corner on top (no flat top for a ball to rest on).
static func crates(c: Vector2, h: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(0, h), c + Vector2(h, 0), c + Vector2(0, -h), c + Vector2(-h, 0), c + Vector2(0, h)])


## The kiosk's outline: a hexagon with a corner on top (no flat top for a ball to rest on).
static func kiosk(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 7:
		var a := PI / 2.0 + k * TAU / 6.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


## A block edge that lies on a standup's face.
static func _is_target_face(spec: Dictionary, a: Vector2, b: Vector2) -> bool:
	for su in spec.get("standups", []):
		if v2(su.c).distance_to((a + b) * 0.5) < 0.05:
			return true
	return false


## Behind a target face: a pointed back, so no ball rests on top of it.
static func _backing(t: Table, c: Vector2, n: Vector2, half: float, depth: float = -1.0) -> void:
	var along := n.orthogonal()
	var apex := c - n * (depth if depth > 0.0 else maxf(2.5, half * 0.8))
	t.segs.append(Table.Seg.new(c - along * half, apex, 0.3, 0.3, "wall"))
	t.segs.append(Table.Seg.new(apex, c + along * half, 0.3, 0.3, "wall"))
	t.circles.append(Table.Circle.new(c - along * half, 0.55, 0.6, "post"))
	t.circles.append(Table.Circle.new(c + along * half, 0.55, 0.6, "post"))
