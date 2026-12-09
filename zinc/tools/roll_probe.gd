extends SceneTree
## Usage: godot --headless --path . --script tools/roll_probe.gd
## Drops balls at rest on the lower table and prints position|speed (real cm/s) every 0.2 s.
func _init() -> void:
	for st in [Vector2(2.0, 26.0), Vector2(5.5, 30.0), Vector2(42.5, 30.0), Vector2(9.0, 21.0), Vector2(39.0, 21.0), Vector2(14.5, 19.0), Vector2(24.0, 40.0), Vector2(18.0, 30.0)]:
		var s := Sim.new(1)
		s.start_game()
		var b: Sim.Ball = s.balls[0]
		b.p = st
		b.v = Vector2.ZERO
		var out := []
		var t_end := -1.0
		for i in 60 * 6:
			s.step({})
			if i % 12 == 11:
				out.append("(%.0f,%.0f|%.0f)" % [b.p.x, b.p.y, b.v.length() * Sim.SPEED])
			if t_end < 0 and b.v.length() < 3.0 and i > 30:
				t_end = i / 60.0
		print(st, " -> ", " ".join(out.slice(0, 16)), "  stalled@", t_end)
	quit()
