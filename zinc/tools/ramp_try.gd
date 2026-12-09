extends SceneTree
## Usage: godot --headless --path . --script tools/ramp_try.gd
## Shoots a ball into the ramp mouth at several speeds and reports what happens.
func _init() -> void:
	for ri in Table.new().ramps.size():
		_try(ri)
	quit()


func _try(ri: int) -> void:
	for sp in [220.0, 280.0, 340.0, 420.0, 520.0]:
		var s := Sim.new(1)
		s.start_game()
		var b: Sim.Ball = s.balls[0]
		var m: Vector3 = s.table.ramps[ri].pts[0]
		b.p = Vector2(m.x, m.y - 4.0)
		b.v = Vector2(0.0, sp)
		var maxd := 0.0
		var log := []
		var maxz := 0.0
		for i in 60 * 8:
			s.step({})
			maxd = maxf(maxd, b.ramp_d if b.layer == ri + 1 else 0.0)
			maxz = maxf(maxz, b.z)
			for e in s.events:
				if e[0] in ["ramp_enter", "ramp", "ramp_fail", "inlane", "drain"]:
					log.append("%s@%.1fs" % [e[0], i / 60.0])
		print("ramp %d v %d: maxd %.0f/%.0f maxz %.1f %s end %s" % [ri, sp, maxd, s.table.ramps[ri].length(), maxz, log, b.p])
