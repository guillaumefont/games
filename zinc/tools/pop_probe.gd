extends SceneTree
## How often a ball entering the bumper zone hits the pops: drops balls in from the top lanes and
## from the back lane's top gate, and counts pop hits until the ball leaves the zone.
##   godot --headless --path . --script tools/pop_probe.gd -- [x,y;x,y;x,y]
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var board: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://boards/ensemble.json"))
	if a.size() > 0:
		var pops := []
		for q in a[0].split(";"):
			var xy := q.split(",")
			pops.append([float(xy[0]), float(xy[1])] + ([float(xy[2])] if xy.size() > 2 else []))
		board.bumpers = pops
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var hits := []
	for k in 240:
		var p: Vector2
		var v: Vector2
		if k % 4 == 3:
			p = Vector2(27.5, 103.3)
			v = Vector2(rng.randf_range(90, 200), rng.randf_range(-30, 10))
		else:
			p = Vector2([31.75, 36.25, 40.75, 45.0][rng.randi() % 4] + rng.randf_range(-0.6, 0.6), 100.0)
			v = Vector2(rng.randf_range(-15, 15), rng.randf_range(-120, -30))
		hits.append(_run(board, p, v, k))
	var zero := hits.filter(func(h): return h == 0).size()
	var one := hits.filter(func(h): return h == 1).size()
	var tot := 0
	for h in hits:
		tot += h
	print("pops %s  balls %d  avg hits %.2f  none %.0f%%  one %.0f%%" % [str(board.bumpers), hits.size(), float(tot) / hits.size(), 100.0 * zero / hits.size(), 100.0 * one / hits.size()])
	quit()


func _run(board: Dictionary, p: Vector2, v: Vector2, seed_value: int) -> int:
	var s := Sim.new(seed_value + 1, board)
	s.start_game()
	var b: Sim.Ball = s.balls[0]
	b.p = p
	b.v = v
	b.layer = 0
	b.z = 0.0
	s.stats.clear()
	for i in 60 * 8:
		s.step({})
		if b.state != "play" or not (b in s.balls) or b.layer != 0 or b.p.y < 74.0 or b.p.x < 24.5:
			break
	return int(s.stats.get("bumper", 0))
