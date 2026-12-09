extends SceneTree
## Usage: godot --headless --path . --script tools/stall_probe.gd -- x0 x1 y0 y1
## Drops balls on a grid (at rest and with small pushes, right button up and held) and reports
## where any settle for 2 s. Seeds inside solid blocks settle too: ignore those.
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var r := [34.0, 48.0, 34.0, 60.0] if a.size() < 4 else [float(a[0]), float(a[1]), float(a[2]), float(a[3])]
	var stuck := {}
	var x: float = r[0]
	while x <= r[1]:
		var y: float = r[2]
		while y <= r[3]:
			for held in [false, true]:
				for v in [Vector2.ZERO, Vector2(-60, 0), Vector2(60, 0), Vector2(0, -80), Vector2(-40, 60)]:
					_drop(Vector2(x, y), v, held, stuck)
			y += 1.5
		x += 1.5
	print("settled: ", stuck)
	quit()


func _drop(p: Vector2, v: Vector2, held: bool, stuck: Dictionary) -> void:
	var s := Sim.new(1)
	s.start_game()
	var b: Sim.Ball = s.balls[0]
	b.p = p
	b.v = v
	var still := 0
	var anchor := b.p
	for i in 60 * 10:
		s.step({"right": held})
		if b.state != "play" or not (b in s.balls):
			return
		# settled, or rocking in a dip: the ball stays within 3 cm for 3 s
		if b.p.distance_to(anchor) > 3.0:
			anchor = b.p
			still = 0
		still += 1
		if still > 180:
			var k := "%.0f,%.0f%s" % [b.p.x, b.p.y, " held" if held else ""]
			stuck[k] = stuck.get(k, 0) + 1
			return
