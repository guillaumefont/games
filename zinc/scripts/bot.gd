class_name Bot
extends RefCounted
## A simple player for tests and shots: flips when a ball comes down onto a flipper, at a
## varying moment so the shots spread over the table, plunges with a varying pull, and
## sometimes holds a flipper up to catch the ball. Deterministic from its seed.

var rng := RandomNumberGenerator.new()
var hold := [0, 0, 0, 0, 0, 0]         # frames left to keep each flipper up
var wait := [0, 0, 0, 0, 0, 0]         # frames to wait before flipping at an incoming ball
var pull_frames := 0
var pull_target := 0
var nudges := false


func _init(seed_value: int = 7) -> void:
	rng.seed = seed_value


func input(sim: Sim) -> Dictionary:
	var inp := {"left": false, "right": false, "pull": 0.0}
	if sim.state != "play":
		return inp
	# plunger
	if sim.ball_on_plunger() != null:
		if pull_target == 0:
			pull_target = rng.randi_range(20, 60)
		pull_frames += 1
		if pull_frames < pull_target:
			inp.pull = float(pull_frames) / 54.0
			return inp
		pull_frames = 0
		pull_target = 0
	for i in sim.flippers.size():
		var f: Sim.Flipper = sim.flippers[i]
		var near := false
		for b in sim.balls:
			if b.state != "play" or b.p.x > Table.PLAY_W:
				continue
			var d := b.p.distance_to(f.pivot)
			var dx := (b.p.x - f.pivot.x) * (-1.0 if f.right else 1.0)
			if b.layer == f.layer and d < f.len + 2.5 and dx > -1.0 and b.p.y < f.pivot.y + 6.0 and b.v.y < 40.0:
				near = true
		if near and hold[i] == 0:
			if wait[i] == 0:
				wait[i] = rng.randi_range(1, 7)
			wait[i] -= 1
			if wait[i] <= 0:
				wait[i] = 0
				hold[i] = rng.randi_range(8, 16)
		if hold[i] > 0:
			hold[i] -= 1
			inp["right" if f.right else "left"] = true
	return inp
