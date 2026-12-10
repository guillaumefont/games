extends SceneTree
## The upper flipper's fan on a multi-stage board: rolls a ball down its guide and flips at every
## frame, tallying the first thing each flip reaches:
##   godot --headless --path . --script tools/upper_fan.gd -- <board id>


func _initialize() -> void:
	var spec: Dictionary = Boards.spec(OS.get_cmdline_user_args()[0]).duplicate(true)
	spec.start_stage = int(spec.upper.stage[0])
	var tally := {}
	var guide: Array = []
	for w in spec.walls:
		if w.get("style", "") == "wall" and int(w.stage[0]) == spec.start_stage:
			guide = w.pts
	for delay in range(0, 60):
		var sim := Sim.new(1, spec)
		sim.start_game()
		var b: Sim.Ball = sim.balls[0]
		b.p = Board.v2(guide[0]) + Vector2(0.9, 1.6)
		b.v = Vector2(10, -10)
		b.state = "play"
		var hit := "nothing"
		for i in 240:
			var held := i >= delay and i < delay + 20
			sim.step({"left": held})
			for e in sim.events:
				if hit == "nothing" and e[0] in ["lane", "bumper", "orbit", "scoop", "ramp", "loop", "cuplane"]:
					hit = "%s:%d" % [e[0], e[1]]
			if hit != "nothing":
				break
		tally[hit] = tally.get(hit, 0) + 1
	print(tally)
	quit()
