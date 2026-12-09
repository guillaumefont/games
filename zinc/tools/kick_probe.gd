extends SceneTree
## Usage: godot --headless --path . --script tools/kick_probe.gd
## Balls down the left outlane at many speeds: how often does the kickback put them back in play?
func _init() -> void:
	for kv in [Table.KICKBACK_V, Table.KICKBACK_V * 0.9]:
		_run(kv)
	quit()


func _run(kv: Vector2) -> void:
	var ok := 0
	var n := 0
	var fails := []
	for x in [1.6, 2.1, 2.6, 3.0]:
		for vy in [-20.0, -60.0, -120.0, -200.0, -300.0]:
			for vx in [-40.0, 0.0, 40.0]:
				var s := Sim.new(1)
				s.start_game()
				s.kick_v = kv
				var b: Sim.Ball = s.balls[0]
				b.p = Vector2(x, 31.0)
				b.v = Vector2(vx, vy)
				var back := false
				for i in 60 * 4:
					s.step({})
					if not (b in s.balls):
						break
					if b.p.x > 8.0 and b.p.y > 36.0 and b.p.y < 100.0:
						back = true
						break
				n += 1
				if back:
					ok += 1
				else:
					fails.append("x%.1f v(%d,%d)" % [x, vx, vy])
	print(kv, " kickback back in play: %d / %d  fails %s" % [ok, n, fails.slice(0, 4)])
