class_name View
extends Node2D
## Draws the level and everything on it, from the Sim, in a top-down view with a little height
## on buildings (a 3/4 feel). Greybox: plain shapes and colours, readable cones. 1 m = M px.

const M := 40.0

const SEA := Color(0.05, 0.10, 0.17)
const SEA_LINE := Color(0.10, 0.18, 0.27)
const LAND := Color(0.12, 0.15, 0.12)
const SHINGLE := Color(0.20, 0.20, 0.19)
const TRACK := Color(0.17, 0.16, 0.13)
const GRASS := Color(0.10, 0.20, 0.12)
const HEDGE := Color(0.07, 0.22, 0.11)
const ROCK := Color(0.27, 0.28, 0.30)
const WALL := Color(0.36, 0.35, 0.33)
const ROOF := Color(0.24, 0.22, 0.24)
const FENCE := Color(0.55, 0.58, 0.60)
const LAMP := Color(1.0, 0.82, 0.45)
const GUARD := Color(0.46, 0.47, 0.38)
const SQUAD_COLORS := [Color(0.33, 0.88, 0.80), Color(0.98, 0.80, 0.36), Color(1.0, 0.50, 0.32)]
const CONE_CALM := Color(1.0, 0.95, 0.70)
const CONE_SUSP := Color(1.0, 0.70, 0.20)
const CONE_ALERT := Color(1.0, 0.25, 0.20)

var sim: Sim
var font: Font
var t := 0.0
var rings := []         # noise rings: [pos, radius, age, color]
var flashes := []       # [pos, age, color, size]


func _ready() -> void:
	font = ThemeDB.fallback_font


func _process(delta: float) -> void:
	t += delta
	for r in rings.duplicate():
		r[2] += delta
		if r[2] > 0.8:
			rings.erase(r)
	for f in flashes.duplicate():
		f[1] += delta
		if f[1] > 0.5:
			flashes.erase(f)
	queue_redraw()


## Visual echo of the sim's events (noise rings and flashes).
func on_event(kind: String, p: Vector2) -> void:
	match kind:
		"whistle": rings.append([p, Sim.WHISTLE_HEARD, 0.0, Color(0.5, 0.9, 1.0)])
		"bang": rings.append([p, Sim.BANG_HEARD, 0.0, Color(1.0, 0.7, 0.3)]); flashes.append([p, 0.0, Color(1, 0.8, 0.4), 1.2])
		"miss", "hit": rings.append([p, Sim.RIFLE_HEARD, 0.0, Color(1.0, 1.0, 1.0, 0.7)]); flashes.append([p, 0.0, Color(1, 1, 1), 0.6])
		"shout": rings.append([p, Sim.SHOUT_HEARD, 0.0, Color(1.0, 0.25, 0.2)])
		"boom": flashes.append([p, 0.0, Color(1, 0.6, 0.2), 3.0]); rings.append([p, 20.0, 0.0, Color(1, 0.5, 0.2)])
		"blast": flashes.append([p, 0.0, Color(1, 0.9, 0.6), 10.0])
		"takedown", "save": flashes.append([p, 0.0, Color(0.4, 1.0, 0.8), 0.8])


func w(p: Vector2) -> Vector2:
	return p * M


func _draw() -> void:
	if sim == null:
		return
	_draw_ground()
	_draw_lamps()
	_draw_structures()
	_draw_mines()
	_draw_cones()
	_draw_marks()
	_draw_bodies()
	_draw_guards()
	_draw_squad()
	_draw_effects()


# ----------------------------------------------------------------------- ground

func _draw_ground() -> void:
	draw_rect(Rect2(w(Vector2(-40, -30)), Vector2(140, 110) * M), SEA)
	for i in 26:
		var y := 39.0 + i * 0.9
		var x0 := -10.0 + fmod(i * 7.3 + t * 0.6, 6.0)
		for k in 14:
			var x := x0 + k * 6.0
			draw_line(w(Vector2(x, y)), w(Vector2(x + 1.6, y)), SEA_LINE, 2.0)
	for i in 6:
		var y := -1.0 - i * 1.2
		draw_line(w(Vector2(-4, y)), w(Vector2(64, y)), SEA_LINE, 2.0)
	# land with a ragged shore
	draw_rect(Rect2(Vector2.ZERO, Level.SIZE * M), LAND)
	draw_rect(Rect2(w(Vector2(0, 33.5)), Vector2(10.5, 4.5) * M), SHINGLE)   # the cove
	draw_rect(Rect2(w(Vector2(0, 37.6)), Vector2(60, 0.4) * M), Color(0.32, 0.36, 0.38, 0.6))
	# the east track and the path to the barracks
	draw_polyline(PackedVector2Array([w(Vector2(55, 37)), w(Vector2(47, 31)), w(Vector2(46, 22)), w(Vector2(41, 15.5)), w(Vector2(33, 15.8))]), TRACK, 2.6 * M)
	draw_polyline(PackedVector2Array([w(Vector2(33, 28.5)), w(Vector2(42, 29.5)), w(Vector2(47, 31))]), TRACK, 2.2 * M)
	# the cliff path
	draw_line(w(Vector2(5, 34)), w(Vector2(5, 7)), TRACK, 2.0 * M)
	# meadow
	draw_rect(Rect2(w(Vector2(40.5, 6)), Vector2(12, 14) * M), Color(0.13, 0.17, 0.11))
	for r in Level.GRASS:
		_tufts(r, GRASS)
	for r in Level.SHORE_ROCKS:
		draw_rect(Rect2(w(r.position), r.size * M), Color(0.17, 0.18, 0.19))
		for i in 90:
			var p: Vector2 = r.position + Vector2(fmod(i * 7.13, r.size.x), fmod(i * 3.71, r.size.y))
			draw_circle(w(p), 0.18 * M + fmod(i * 1.7, 3.0), Color(0.25, 0.26, 0.27))
	# jetty
	var j: Rect2 = Level.WALKABLE[1]
	draw_rect(Rect2(w(j.position), j.size * M), Color(0.33, 0.25, 0.17))
	for i in 12:
		var y := j.position.y + i * 0.48
		draw_line(w(Vector2(j.position.x, y)), w(Vector2(j.end.x, y)), Color(0.22, 0.16, 0.11), 2.0)
	# boats
	_boat(Level.BOAT, Vector2(3.2, 1.4), Color(0.36, 0.30, 0.22), sim.mast_down)
	_boat(Level.ROWBOAT, Vector2(2.4, 1.0), Color(0.30, 0.25, 0.20), false)
	for b in Level.BUSHES:
		draw_circle(w(b), Level.BUSH_RADIUS * M, HEDGE)
		draw_circle(w(b + Vector2(-0.3, -0.3)), Level.BUSH_RADIUS * 0.6 * M, Color(0.10, 0.27, 0.14))


func _tufts(r: Rect2, c: Color) -> void:
	draw_rect(Rect2(w(r.position), r.size * M), c)
	var n := int(r.size.x * r.size.y * 1.2)
	for i in n:
		var p := r.position + Vector2(fmod(i * 1.913, r.size.x), fmod(i * 0.7137 + i * i * 0.013, r.size.y))
		var sway := sin(t * 1.3 + i) * 0.08
		draw_line(w(p), w(p + Vector2(sway - 0.1, -0.45)), Color(0.16, 0.30, 0.17), 2.0)


func _boat(p: Vector2, size: Vector2, c: Color, ready: bool) -> void:
	var pts := PackedVector2Array([w(p + Vector2(-size.x / 2, -size.y / 2)), w(p + Vector2(size.x / 2 - 0.5, -size.y / 2)),
		w(p + Vector2(size.x / 2, 0)), w(p + Vector2(size.x / 2 - 0.5, size.y / 2)), w(p + Vector2(-size.x / 2, size.y / 2))])
	draw_colored_polygon(pts, c)
	pts.append(pts[0])
	draw_polyline(pts, Color(0.55, 0.45, 0.3), 2.0)
	if ready:
		var a := 0.5 + 0.5 * sin(t * 4.0)
		draw_arc(w(Level.BOARD_POINT), Level.BOARD_RADIUS * M, 0, TAU, 40, Color(0.4, 1.0, 0.6, 0.4 + 0.4 * a), 3.0)


func _draw_lamps() -> void:
	if not sim.lights_on:
		for l in Level.LAMPS:
			draw_circle(w(l[0]), 0.2 * M, Color(0.3, 0.3, 0.3))
		return
	for l in Level.LAMPS:
		var r: float = l[1]
		for k in 5:
			draw_circle(w(l[0]), r * M * (1.0 - k * 0.18), Color(LAMP, 0.05))
		draw_circle(w(l[0]), 0.25 * M, LAMP)


# ----------------------------------------------------------------------- structures

func _draw_structures() -> void:
	# low walls, hedges, rocks first, then buildings with height
	for o in Level.OBSTACLES:
		var r: Rect2 = o[1]
		var rr := Rect2(w(r.position), r.size * M)
		match o[0]:
			"lowwall":
				draw_rect(rr, WALL)
				draw_rect(Rect2(rr.position - Vector2(0, 6), rr.size), WALL.lightened(0.15))
			"hedge":
				draw_rect(rr.grow(4), HEDGE)
				for i in int(r.size.x * r.size.y * 3) + 2:
					var p := r.position + Vector2(fmod(i * 0.53, r.size.x), fmod(i * 0.917, r.size.y))
					draw_circle(w(p), 0.28 * M, Color(0.09, 0.27, 0.13))
			"rock":
				draw_rect(rr, ROCK)
				draw_rect(Rect2(rr.position - Vector2(0, 8), rr.size), ROCK.lightened(0.12))
	_draw_fences()
	_draw_mast()
	for o in Level.OBSTACLES:
		if o[0] != "building":
			continue
		var r: Rect2 = o[1]
		var h := 1.2 * M
		if r.position.x > 50:   # the lighthouse: a round tower
			var c := w(r.get_center())
			draw_rect(Rect2(c.x - r.size.x * M / 2, c.y - 2.4 * M, r.size.x * M, 2.4 * M), Color(0.62, 0.60, 0.55))
			draw_circle(c, r.size.x * M / 2, Color(0.62, 0.60, 0.55))
			draw_circle(c - Vector2(0, 2.4 * M), r.size.x * M / 2, Color(0.80, 0.78, 0.72))
			draw_circle(c - Vector2(0, 2.4 * M), r.size.x * M / 3, Color(0.35, 0.10, 0.10))
			if sim.agents[Sim.KEEPER].perch:
				draw_circle(c - Vector2(0, 2.4 * M), 0.45 * M, SQUAD_COLORS[1])
			draw_rect(Rect2(w(Level.LIGHTHOUSE_STAIR) - Vector2(12, 10), Vector2(24, 12)), Color(0.25, 0.2, 0.15))
			continue
		var rr := Rect2(w(r.position), r.size * M)
		# the roof on the footprint, the south wall as a band inside it (people never stand on it)
		draw_rect(rr, ROOF)
		draw_rect(Rect2(rr.position + Vector2(0, rr.size.y - h * 0.45), Vector2(rr.size.x, h * 0.45)), WALL.darkened(0.25))
		for k in int(r.size.x / 1.6):
			var x := rr.position.x + (k + 0.5) * rr.size.x / int(r.size.x / 1.6)
			draw_rect(Rect2(x - 5, rr.end.y - h * 0.38, 10, h * 0.2), Color(0.95, 0.8, 0.4, 0.5) if sim.lights_on else Color(0.1, 0.1, 0.12))
		draw_line(rr.position + Vector2(0, (rr.size.y - h * 0.45) / 2), rr.position + Vector2(rr.size.x, (rr.size.y - h * 0.45) / 2), ROOF.lightened(0.15), 3.0)
		draw_rect(rr, ROOF.lightened(0.2), false, 2.0)
	# the siren pole
	var s := w(Level.SIREN)
	draw_line(s, s - Vector2(0, 1.6 * M), Color(0.5, 0.5, 0.5), 3.0)
	var on := sim.alarm and fmod(t, 0.6) < 0.3
	draw_circle(s - Vector2(0, 1.6 * M), 0.3 * M, Color(1, 0.2, 0.15) if on else Color(0.45, 0.2, 0.2))
	# generator
	var gs := w(Level.GENERATOR_SPOT)
	draw_rect(Rect2(gs - Vector2(4, 10), Vector2(8, 20)), Color(0.9, 0.75, 0.2) if sim.lights_on else Color(0.35, 0.3, 0.2))


func _draw_fences() -> void:
	for f in sim.fences:
		var r: Rect2 = f[0]
		var a := r.position + Vector2(0.12, 0.12)
		var b := r.end - Vector2(0.12, 0.12)
		if f[2]:
			draw_line(w(a), w(a.lerp(b, 0.2)), FENCE, 2.0)
			draw_line(w(b), w(b.lerp(a, 0.2)), FENCE, 2.0)
			continue
		draw_line(w(a), w(b), Color(FENCE, 0.7), 2.0)
		draw_line(w(a) - Vector2(0, 10), w(b) - Vector2(0, 10), Color(FENCE, 0.5), 1.5)
		draw_line(w(a), w(a) - Vector2(0, 14), FENCE, 3.0)
	# the gate posts
	draw_line(w(Vector2(30, 14)), w(Vector2(30, 14)) - Vector2(0, 18), FENCE, 4.0)
	draw_line(w(Vector2(32.6, 14)), w(Vector2(32.6, 14)) - Vector2(0, 18), FENCE, 4.0)


func _draw_mast() -> void:
	var c := w(Level.MAST)
	draw_circle(c, Level.MAST_RADIUS * M, Color(0.30, 0.30, 0.32))
	draw_arc(c, Level.MAST_RADIUS * M, 0, TAU, 32, Color(0.45, 0.45, 0.48), 2.0)
	if sim.mast_down:
		for i in 9:
			var d := Vector2.from_angle(i * 0.7) * (0.4 + fmod(i * 0.37, 1.2)) * M
			draw_line(c + d, c + d * 1.8, Color(0.5, 0.45, 0.4), 4.0)
		return
	var top := c - Vector2(0, 5.0 * M)
	for s in [-1.0, 1.0]:
		draw_line(c + Vector2(s * 0.9 * M, 0), top, Color(0.7, 0.7, 0.72), 3.0)
	for k in 6:
		var y := lerpf(c.y, top.y, k / 6.0)
		var hw := lerpf(0.9 * M, 0.0, k / 6.0)
		draw_line(Vector2(c.x - hw, y), Vector2(c.x + hw, y), Color(0.6, 0.6, 0.62), 1.5)
	draw_circle(top, 5, Color(1, 0.15, 0.1) if fmod(t, 1.0) < 0.5 else Color(0.4, 0.05, 0.05))
	if sim.charge_planted:
		var p := w(sim.charge_pos)
		draw_rect(Rect2(p - Vector2(8, 6), Vector2(16, 12)), Color(0.8, 0.3, 0.15))
		draw_circle(p, 4, Color(1, 0.2, 0.1) if fmod(t, 0.5) < 0.25 else Color(0.3, 0.05, 0.05))
		draw_arc(c, Sim.BLAST * M, 0, TAU, 72, Color(1, 0.3, 0.2, 0.5), 3.0)
		draw_string(font, p + Vector2(-20, -16), "%d" % ceili(sim.charge_t), HORIZONTAL_ALIGNMENT_CENTER, 40, 26, Color(1, 0.5, 0.3))


func _draw_mines() -> void:
	for m in sim.mines:
		var p := w(m[0])
		draw_circle(p, 0.3 * M, Color(0.25, 0.25, 0.22))
		draw_circle(p, 0.1 * M, Color(0.9, 0.2, 0.15))


# ----------------------------------------------------------------------- cones

func _draw_cones() -> void:
	for g in sim.guards:
		if g.state == Sim.DEAD:
			continue
		var col := CONE_CALM
		var a := 0.10
		match g.state:
			Sim.SUSPICIOUS: col = CONE_SUSP; a = 0.16
			Sim.STARTLED: col = CONE_ALERT; a = 0.22
			Sim.ALERT: col = CONE_ALERT; a = 0.18
		var wv := Sim.WARY if g.wary else 1.0
		var far := (Sim.FAR if sim.lights_on else Sim.FAR_DARK) * wv
		var near := Sim.NEAR * wv
		_cone(g.pos, g.facing, far, Color(col, a * 0.55))
		_cone(g.pos, g.facing, near, Color(col, a))


func _cone(p: Vector2, facing: Vector2, r: float, c: Color) -> void:
	var pts := PackedVector2Array([w(p)])
	var n := 22
	var half := deg_to_rad(Sim.CONE_DEG / 2.0)
	for i in n + 1:
		var d := facing.rotated(-half + 2.0 * half * i / n)
		pts.append(w(p + d * _ray(p, d, r)))
	draw_colored_polygon(pts, c)


## How far a guard's sight goes in a direction before a building stops it.
func _ray(p: Vector2, d: Vector2, r: float) -> float:
	var best := r
	var q := p + d * r
	for o in Level.OBSTACLES:
		if o[0] != "building":
			continue
		var rect: Rect2 = o[1]
		var c := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
		for i in 4:
			var hit = Geometry2D.segment_intersects_segment(p, q, c[i], c[(i + 1) % 4])
			if hit != null:
				best = minf(best, p.distance_to(hit))
	return best


func _draw_marks() -> void:
	for g in sim.guards:
		if g.marked_t > 0.0 and g.state != Sim.DEAD:
			var path := sim.route_ahead(g)
			for i in path.size() - 1:
				var a := path[i]
				var b := path[i + 1]
				var n := int(a.distance_to(b) / 0.6)
				for k in n:
					if k % 2 == 0:
						draw_line(w(a.lerp(b, float(k) / n)), w(a.lerp(b, float(k + 1) / n)), Color(1, 0.85, 0.4, 0.8), 3.0)
			draw_arc(w(g.pos), 0.7 * M, 0, TAU, 24, Color(1, 0.85, 0.4, 0.9), 2.5)


# ----------------------------------------------------------------------- people

func _draw_bodies() -> void:
	for g in sim.guards:
		if g.state != Sim.DEAD or g.body_hidden or g.body_carried:
			continue
		var p := w(g.pos)
		draw_set_transform(p, 0.4, Vector2(1, 0.5))
		draw_circle(Vector2.ZERO, 0.45 * M, GUARD.darkened(0.45))
		draw_set_transform(Vector2.ZERO)
		draw_line(p - Vector2(6, 6), p + Vector2(6, 6), Color(0.6, 0.2, 0.2), 2.0)
		draw_line(p - Vector2(-6, 6), p + Vector2(-6, 6), Color(0.6, 0.2, 0.2), 2.0)


func _draw_guards() -> void:
	for g in sim.guards:
		if g.state == Sim.DEAD:
			continue
		var p := w(g.pos)
		draw_circle(p + Vector2(0, 4), 0.42 * M, Color(0, 0, 0, 0.35))
		draw_circle(p, 0.4 * M, GUARD if g.kind != "officer" else Color(0.55, 0.42, 0.32))
		draw_circle(p + g.facing * 0.12 * M, 0.25 * M, GUARD.darkened(0.35))   # helmet
		draw_line(p + g.facing * 0.2 * M, p + g.facing * 0.75 * M, Color(0.15, 0.15, 0.12), 3.0)   # rifle
		if g.kind == "officer":
			draw_arc(p, 0.46 * M, 0, TAU, 20, Color(0.9, 0.75, 0.4), 2.0)
		# the meter: "?" filling, "!" full, the shout window draining
		var top := p - Vector2(0, 0.95 * M)
		match g.state:
			Sim.STARTLED:
				draw_circle(top, 15, Color(0.15, 0, 0, 0.8))
				draw_arc(top, 15, -PI / 2, -PI / 2 + TAU * g.startle_t / g.startle_len, 24, Color(1, 0.25, 0.2), 4.0)
				_label(top, "!", Color(1, 0.3, 0.25), 24)
			Sim.ALERT:
				_label(top, "!", Color(1, 0.2, 0.15), 26)
			_:
				if g.meter > 0.0 or g.state == Sim.SUSPICIOUS:
					draw_circle(top, 13, Color(0, 0, 0, 0.6))
					draw_arc(top, 13, -PI / 2, -PI / 2 + TAU * g.meter, 24, CONE_SUSP, 3.5)
					_label(top, "?", CONE_SUSP if g.state == Sim.SUSPICIOUS else Color(1, 1, 1, 0.8), 20)
		if g.siren_runner:
			_label(p + Vector2(0, 0.95 * M), "siren!", Color(1, 0.3, 0.2), 16)
		if g.pull_charge:
			_label(p + Vector2(0, 0.95 * M), "charge!", Color(1, 0.3, 0.2), 16)
		if g.repairing:
			_label(p + Vector2(0, 0.95 * M), "repairing %d" % ceili(Sim.REPAIR_TIME - g.repair_t), Color(1, 0.8, 0.4), 16)


func _label(p: Vector2, s: String, c: Color, size: int) -> void:
	draw_string(font, p + Vector2(-60, size * 0.36), s, HORIZONTAL_ALIGNMENT_CENTER, 120, size, c)


func _draw_squad() -> void:
	# Keeper's overwatch cone
	var k := sim.agents[Sim.KEEPER]
	if k.in_play() and k.overwatch:
		var half := deg_to_rad(Sim.OVERWATCH_DEG / 2.0)
		var pts := PackedVector2Array([w(k.pos)])
		for i in 9:
			pts.append(w(k.pos + k.ow_dir.rotated(-half + 2.0 * half * i / 8.0) * Sim.AIM_MAX))
		draw_colored_polygon(pts, Color(SQUAD_COLORS[1], 0.12))
		draw_line(w(k.pos), w(k.pos + k.ow_dir * Sim.AIM_MAX), Color(SQUAD_COLORS[1], 0.5), 2.0)
	for a in sim.agents:
		if not a.in_play():
			continue
		var c: Color = SQUAD_COLORS[a.idx]
		var p := w(a.pos)
		if a.perch:
			p -= Vector2(0, 2.4 * M)
		_draw_aim(a, p, c)
		var r := 0.4 * M
		draw_circle(p + Vector2(0, 4), r + 2, Color(0, 0, 0, 0.4))
		if a.flat:
			draw_set_transform(p, a.facing.angle(), Vector2(1.4, 0.7))
			draw_circle(Vector2.ZERO, r, c.darkened(0.2))
			draw_set_transform(Vector2.ZERO)
		else:
			draw_circle(p, r, c)
			draw_circle(p + a.facing * 0.16 * M, 0.2 * M, c.darkened(0.4))
		if a.idx == sim.active:
			draw_arc(p, r + 6, 0, TAU, 32, Color(1, 1, 1, 0.9), 3.0)
			draw_arc(p, r + 10 + 3 * sin(t * 6.0), 0, TAU, 32, Color(1, 1, 1, 0.25), 2.0)
		if a.carrying >= 0:
			draw_circle(p - a.facing * 0.5 * M, 0.3 * M, GUARD.darkened(0.45))
		if a.carrying_mine:
			draw_circle(p + Vector2(10, -10), 6, Color(0.9, 0.2, 0.15))
		if a.wounded():
			draw_arc(p, r + 2, 0, TAU, 24, Color(1, 0.2, 0.2), 3.0)
		_label(p, Sim.NAMES[a.idx].left(1), Color(0.05, 0.05, 0.08), 20)
		if a.hold_kind != "":
			draw_arc(p, r + 16, -PI / 2, -PI / 2 + TAU * a.hold_t / a.hold_need, 32, Color(1, 1, 1), 4.0)


func _draw_aim(a: Sim.Agent, p: Vector2, c: Color) -> void:
	if not a.aiming:
		return
	match a.idx:
		Sim.WREN:
			var e := p + a.aim_dir * Sim.LUNGE * M
			draw_line(p, e, Color(c, 0.9), 4.0)
			draw_circle(e, 6, c)
			if a.cooldown > 0.0:
				_label(e + Vector2(0, -16), "%.1f" % a.cooldown, Color(1, 1, 1, 0.7), 16)
		Sim.KEEPER:
			var e := w(a.pos + a.aim_dir * a.aim_len)
			if a.aim_blocked:
				draw_line(p, e, Color(1, 0.3, 0.2, 0.6), 2.0)
				_label(p + Vector2(0, -34), "too close", Color(1, 0.4, 0.3), 16)
				return
			var settled := clampf(a.aim_settle / Sim.AIM_SETTLE, 0.0, 1.0)
			draw_line(p, e, Color(c, 0.35 + 0.6 * settled), 2.0 + 2.0 * settled)
			var rr := lerpf(26.0, 10.0, settled)
			draw_arc(e, rr, 0, TAU, 24, Color(1, 1, 1, 0.6) if settled < 1.0 else Color(1, 0.3, 0.2), 2.5)
			draw_line(e - Vector2(rr + 6, 0), e + Vector2(rr + 6, 0), Color(1, 1, 1, 0.5), 1.5)
			draw_line(e - Vector2(0, rr + 6), e + Vector2(0, rr + 6), Color(1, 1, 1, 0.5), 1.5)
		Sim.FUSE:
			var to := a.pos + a.aim_dir * a.aim_len
			var pts := PackedVector2Array()
			for i in 17:
				var u := i / 16.0
				pts.append(w(a.pos.lerp(to, u)) - Vector2(0, sin(u * PI) * a.aim_len * 0.25 * M))
			draw_polyline(pts, Color(c, 0.8), 3.0)
			draw_arc(w(to), Sim.BANG_HEARD * M, 0, TAU, 64, Color(c, 0.35), 2.0)
			draw_circle(w(to), 8, c)


func _draw_effects() -> void:
	for c in sim.crackers:
		var u: float = c[2] / Sim.THROW_FLIGHT
		var from: Vector2 = c[0]
		var to: Vector2 = c[1]
		draw_circle(w(from.lerp(to, u)) - Vector2(0, sin(u * PI) * from.distance_to(to) * 0.25 * M), 5, Color(1, 0.6, 0.3))
	for r in rings:
		var u: float = r[2] / 0.8
		draw_arc(w(r[0]), r[1] * M * (0.3 + 0.7 * u), 0, TAU, 64, Color(r[3], (1.0 - u) * 0.7), 3.0)
	for f in flashes:
		var u: float = f[1] / 0.5
		draw_circle(w(f[0]), f[3] * M * (0.5 + u), Color(f[2], (1.0 - u) * 0.6))
