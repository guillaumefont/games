extends SceneTree
# How much time a wall touch costs. The AI drives a Time Trial (fixed seeds, every track);
# once per run, on a straight at speed, the car is turned ANG degrees toward the near edge.
# Cost = time to cover DIST past that point minus the same run without the push.
# DIFF=0/1/2 measures Easy / Normal / Hard (default Hard, scripts/difficulty.gd).
# Usage: ANG=12 godot --headless --path . --script tools/wall_cost.gd  (~30 s; try 6, 12, 25)
const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const DIST := 4000.0
const Defs = preload("res://scripts/track_defs.gd")

func run(d, sd: int, ang: float, at: float, goal: float) -> Array:
	seed(sd)
	var tr := TrackData.new(d, "standard")
	var race := Race.new(tr, "trial", 1)
	if OS.get_environment("DIFF") != "":
		race.set_difficulty(int(OS.get_environment("DIFF")))
	var c = race.cars[0]
	var dt := 1.0 / 60.0
	var done := ang == 0.0
	var touched := 0.0
	var p_hit := -1.0
	var t_goal := -1.0
	while race.clock < 400.0 and not c.finished:
		race.ai_think(c)
		race.inputs[0]["held"] = c.hook >= 0
		if not done and race.clock > at and c.hook < 0 and c.speed() > 800.0 and c.scrape <= 0.0 and c.wall_t <= 0.0:
			var nr := tr.nearest(c.pos, c.seg)
			var nv: Vector2 = (c.pos - nr["p"]).normalized()
			var side := signf(c.vel.cross(nv))
			c.vel = c.vel.rotated(deg_to_rad(ang) * side)
			c.h = c.vel.angle()
			done = true
			p_hit = (c.lap * tr.L + c.prog)
		race.update(dt)
		if c.scrape > 0.0 and done and ang != 0.0: touched += dt
		race.events.clear()
		if goal > 0.0 and (c.lap * tr.L + c.prog) >= goal and t_goal < 0.0:
			t_goal = race.clock
			break
		if p_hit >= 0.0 and (c.lap * tr.L + c.prog) >= p_hit + DIST and t_goal < 0.0:
			t_goal = race.clock
			break
	return [t_goal, touched, p_hit]

func _init() -> void:
	var ang := float(OS.get_environment("ANG")) if OS.get_environment("ANG") != "" else 12.0
	var tot := 0.0
	var n := 0
	for d in Defs.TRACKS:
		for sd in [11, 22, 33, 44, 55, 66]:
			var hit: Array = run(d, sd, ang, 8.0 + sd * 0.1, -1.0)
			if hit[0] <= 0.0 or hit[1] <= 0.0: continue
			var base: Array = run(d, sd, 0.0, 0.0, hit[2] + DIST)
			if base[0] <= 0.0: continue
			tot += hit[0] - base[0]
			n += 1
	printerr("ANG %.0f  runs %d  mean cost %.3f s" % [ang, n, tot / maxf(1, n)])
	quit()
