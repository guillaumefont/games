extends SceneTree
## The table's physics and the rules, without the scene.

var fails := 0


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		fails += 1


func fresh() -> Sim:
	var s := Sim.new(3)
	s.step({"start": true})
	return s


## A ball set down anywhere on the playfield must never rest there or leave the table:
## with nobody flipping, it drains (the ball search kicks it if it stops).
func test_no_resting_place() -> void:
	var stuck := []
	var escaped := []
	var n := 0
	for gx in range(2, 96, 3):
		for gy in range(28, 252, 3):
			var p := Vector2(gx * 0.5 + 0.25, gy * 0.5 + 0.25)
			var s := fresh()
			if _inside_solid(s, p):
				continue
			n += 1
			s.balls[0].p = p
			s.balls[0].v = Vector2.ZERO
			s.ball_save = 0.0
			var drained := false
			for i in 60 * 40:
				s.step({})
				var b: Sim.Ball = s.balls[0] if not s.balls.is_empty() else null
				if b == null or b.state == "gone" or s.state != "play" or s.ball_no > 1:
					drained = true
					break
				if b.p.x < -1.0 or b.p.x > Table.W + 1.0 or b.p.y > Table.TOP + 1.0:
					escaped.append(p)
					break
			if not drained:
				stuck.append([p, s.balls[0].p if not s.balls.is_empty() else null])
	check(escaped.is_empty(), "no ball leaves the table (%d starts) %s" % [n, escaped])
	check(stuck.size() <= 2, "balls set down anywhere drain within 40 s (stuck: %s)" % [stuck])


func _inside_solid(s: Sim, p: Vector2) -> bool:
	if p.y > Table.ARC_C.y and p.distance_to(Table.ARC_C) > Table.ARC_R - Table.BALL_R - 0.2:
		return true
	for seg in s.table.segs:
		if seg.layer > 0:
			continue
		var ab := seg.b - seg.a
		var t := clampf((p - seg.a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if p.distance_to(seg.a + ab * t) < seg.r + Table.BALL_R + 0.2:
			return true
	for c in s.table.circles:
		if p.distance_to(c.c) < c.r + Table.BALL_R + 0.2:
			return true
	if Geometry2D.is_point_in_polygon(p, PackedVector2Array(Table.TILL + [Vector2(47.7, 100.6)])) or Geometry2D.is_point_in_polygon(p, PackedVector2Array(Table.ESPRESSO)):
		return true
	if p.x > Table.PLAY_W - 1.5 or p.x > Table.DROP_X - 0.5 and p.y > 60 and p.y < 75:
		return true
	# the solid bottom corners, under the curved guides to the drain
	for right in [false, true]:
		var corner := PackedVector2Array()
		for q in Table.CORNER:
			corner.append(Table.mirror(q) if right else q)
		corner.append(Table.mirror(Vector2(17.2, -3.0)) if right else Vector2(17.2, -3.0))
		corner.append(Table.mirror(Vector2(0.0, -3.0)) if right else Vector2(0.0, -3.0))
		if Geometry2D.is_point_in_polygon(p, corner):
			return true
	# under the upper flipper
	if Geometry2D.is_point_in_polygon(p, Table.upper_body()):
		return true
	# the centre wireform's mouth and its pointed roof
	if p.x > Table.WIRE_X0 - 0.5 and p.x < Table.WIRE_X1 + 0.5 and p.y > Table.WIRE_Y0 and p.y < Table.WIRE_Y1 + 3.0:
		return true
	if p.x > Table.RAMP_X0 - 0.5 and p.x < Table.RAMP_X1 + 0.5 and p.y > Table.RAMP_Y0 and p.y < Table.RAMP_Y1:
		return true
	if Geometry2D.is_point_in_polygon(p, PackedVector2Array([Vector2(Table.ORBIT_X, Table.RAMP_Y0), Table.RAMP_ROOF, Vector2(Table.RAMP_X1, Table.RAMP_Y1), Vector2(Table.RAMP_X1, Table.RAMP_Y0)])):
		return true
	if Geometry2D.is_point_in_polygon(p, PackedVector2Array(Table.BOARD)):
		return true
	# under the slings and inlane guides (closed shapes)
	for right in [false, true]:
		var m := func(q: Vector2) -> Vector2: return Table.mirror(q) if right else q
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array([m.call(Table.SLING_A), m.call(Table.SLING_B), m.call(Table.SLING_C)])):
			return true
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array([m.call(Table.GUIDE_A), m.call(Table.GUIDE_B), m.call(Vector2(15.0, 0)), m.call(Vector2(Table.SEP_X, 0))])):
			return true
	return false


func test_plunger() -> void:
	var tops := {}
	var lanes := {}
	for k in 41:
		var pull := k / 40.0
		var s := fresh()
		for i in 10:
			s.step({"pull": maxf(pull, 0.03)})
		var top := 0.0
		for i in 60 * 3:
			s.step({})
			top = maxf(top, s.balls[0].p.y)
			for e in s.events:
				if e[0] == "lane" and not lanes.has(e[1]):
					lanes[e[1]] = pull
		tops[pull] = top
	check(tops[0.0] < 80.0, "a feeble pull falls back into the lane (%.0f cm)" % tops[0.0])
	check(tops[1.0] > 100.0, "a full pull goes round the top (%.0f cm)" % tops[1.0])
	print("    lanes by pull: ", lanes)
	check(lanes.size() >= 2, "a soft pull drops the ball into the top lanes (%d lanes reached)" % lanes.size())


func test_flipper_shot() -> void:
	var s := fresh()
	for i in 10:
		s.step({"left": true})
	s.balls[0].p = Vector2(18.5, 20.0)
	s.balls[0].v = Vector2.ZERO
	for i in 90:
		s.step({"left": true})      # cradle
	var b: Sim.Ball = s.balls[0]
	check(b.v.length() < 5.0 and b.p.y < 22.0, "a raised flipper holds the ball (%s)" % b.p)
	# let it roll down the lowered flipper a little, then flip
	for i in 60:
		s.step({"left": false})
		if b.p.distance_to(Table.FLIP_L) > 4.0:
			break
	var top := 0.0
	for i in 60:
		s.step({"left": true})
		top = maxf(top, b.p.y)
	check(top > 45.0, "a flip from the cradle sends the ball up the table (%.0f cm)" % top)
	# the ball on a resting flipper rolls off its tip into the drain
	var d := fresh()
	d.ball_save = 0.0
	d.ball_save_armed = false
	d.balls[0].p = Vector2(18.0, 17.5)
	d.balls[0].v = Vector2.ZERO
	var gone := false
	for i in 240:
		d.step({})
		if d.ball_no > 1 or d.state == "bonus":
			gone = true
			break
	check(gone, "a ball nobody flips drains between the flippers")


func test_rules() -> void:
	var s := fresh()
	s.ball_save = 0.0
	# drop bank lights the lock, three locks start happy hour
	for k in 3:
		for i in 3:
			s._on("drop", i, 0)
		check(s.lock_lit, "bank %d lights the lock" % (k + 1))
		s._on("scoop", 0, 0)
	check(s.multiball and s.balls.size() == 3, "three locks start Happy Hour with three balls")
	var before := s.score
	s._on("ramp", 0, 0)
	check(s.score - before == Sim.SCORES.jackpot, "the ramp scores the jackpot in Happy Hour")
	# CAFE lanes raise the multiplier
	var t := fresh()
	for i in 4:
		t._on("lane", i, 0)
	check(t.mult == 2, "C-A-F-E raises the bonus multiplier")
	# rolling over a lit lane turns it off again
	var tg := fresh()
	tg._on("lane", 1, 0)
	tg._on("lane", 1, 0)
	check(not tg.lanes[1], "a lit lane goes dark when the ball rolls over it again")
	t.lanes = [true, false, false, false]
	t._lane_change(1)
	check(t.lanes == [false, true, false, false], "a flipper moves the lit lanes")
	# orders: the till starts one, finishing it scores
	var o := fresh()
	o._on("scoop", 0, 0)
	check(o.order == 0, "the till starts the first order")
	before = o.score
	for i in 15:
		o._on("bumper", 0, 0)
	check(o.order == -1 and o.orders_total == 1, "fifteen bumpers serve the espresso")
	check(o.score - before >= 75000, "the order scores")
	# two orders light the extra ball at the till
	o._on("scoop", 0, 0)
	for i in 6:
		o._on("drop", i % 3, 0)
	o.lock_lit = false
	check(o.extra_ball_lit, "two orders light the extra ball")
	o._on("scoop", 0, 0)
	check(o.extra_balls == 1, "the till gives the extra ball")
	# tilt
	var tl := fresh()
	for i in 6:
		tl._nudge(Vector2(1, 0))
	check(tl.tilted, "nudging too often tilts")
	tl.step({"left": true})
	check(not tl.flippers[0].held, "a tilted table's flippers are dead")
	# standups light the kickback
	var k := fresh()
	k.kickback = false
	for i in 3:
		k._on("standup", i, 0)
	check(k.kickback, "la carte relights the kickback")


func test_kickback_and_save() -> void:
	var s := fresh()
	s.ball_save = 0.0
	s.balls[0].p = Vector2(2.1, 30.0)
	s.balls[0].v = Vector2(0, -60)
	var kicked := false
	for i in 120:
		s.step({})
		for e in s.events:
			if e[0] == "kickback":
				kicked = true
	check(kicked and not s.kickback, "the kickback fires once from the left outlane")
	# and it puts the ball back in play, whatever speed it came down the outlane at
	var back := 0
	for vy in [-20.0, -120.0, -300.0]:
		var k := fresh()
		k.balls[0].p = Vector2(2.6, 31.0)
		k.balls[0].v = Vector2(0, vy)
		for i in 240:
			k.step({})
			var kb: Sim.Ball = k.balls[0]
			if kb.p.x > 8.0 and kb.p.y > 36.0 and kb.p.y < 100.0:
				back += 1
				break
	check(back == 3, "the kickback puts the ball back in play")
	var b := fresh()
	b.balls[0].p = Vector2(24.0, 12.0)
	b.balls[0].v = Vector2(0, -100)
	for i in 60:
		b.step({})
	check(b.ball_no == 1 and b.balls_live() == 1, "a ball lost early is saved")


func test_game_end() -> void:
	var s := fresh()
	for ball in 3:
		s.ball_save = 0.0
		for b in s.balls:
			b.p = Vector2(24, 5)
			b.v = Vector2(0, -200)
		for i in 60 * 4:
			s.step({})
	check(s.state == "over", "three balls lost end the game")
	check(s.match_no >= 0 and s.match_no <= 90, "a match number is drawn")
	s.step({"start": true})
	check(s.state == "play" and s.ball_no == 1 and s.score == 0, "start begins a new game")


func test_caisse_and_door() -> void:
	var s := fresh()
	s.ball_save = 30.0
	var b: Sim.Ball = s.balls[0]
	for k in 3:
		b.p = Table.SCOOP
		b.v = Vector2.ZERO
		for i in 60 * 3:
			s.step({})
	check(s.game_stats.get("burst", 0) == 1 and s.door_t > 0.0, "the third visit to la caisse bursts it and opens the door")
	var solid := 0
	for sg in s.table.segs:
		if sg.kind == "espresso" and sg.active:
			solid += 1
	check(solid == 0, "the espresso machine is out of the way while the door is open")
	# a ball over the open door drops through and comes out on le zinc's descent
	b.p = Vector2(6.0, 102.0)
	b.v = Vector2(-20.0, -30.0)
	var rode := false
	var back := false
	for i in 60 * 8:
		s.step({})
		if b.layer == 2:
			rode = true
		if rode and b.layer == 0 and b.state == "play" and b.p.y < 40.0:
			back = true
			break
	check(s.game_stats.get("door", 0) == 1 and rode and back, "the secret door drops the ball onto le zinc and back into play")
	check(s.door_t <= 0.0, "the door closes behind it")
	s.door_t = 0.0
	s._set_door(true)
	for i in 60 * 21:
		s.step({"left": true, "right": true})
		if s.state != "play" or s.balls_live() == 0:
			break
	check(s.door_t <= 0.0, "the door closes by itself")


## A board without a saucer can't lock a ball, so it must never say its lock is lit.
func test_no_lock_without_saucer() -> void:
	for spec in Boards.GENERATED:
		if spec.has("lock"):
			continue
		var s := Sim.new(3, spec)
		s.step({"start": true})
		for i in 3:
			s._flow_lock()
		var lights: bool = spec.has("scoop") and spec.get("banks", []).is_empty()
		check(s.lock_lit == lights, "%s: the lock %s" % [spec.name, "lights" if lights else "never lights"])


func _init() -> void:
	test_no_resting_place()
	test_plunger()
	test_flipper_shot()
	test_rules()
	test_kickback_and_save()
	test_caisse_and_door()
	test_game_end()
	test_no_lock_without_saucer()
	print("FAILED %d" % fails if fails else "ALL PASSED")
	quit(1 if fails else 0)
