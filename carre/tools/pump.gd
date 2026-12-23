extends SceneTree
## What pumping the rollers is worth: the same rider down the course, pumping early, late, or never.


func _initialize() -> void:
	var c := Course.new()
	for t: Array in [["never", 0.0, 0.0], ["held down", -1.0, 0.0], ["0.10 s early", 1.0, -0.10], ["on time", 1.0, 0.0], ["0.08 s late", 1.0, 0.08],
			["0.16 s late", 1.0, 0.16], ["0.25 s late", 1.0, 0.25], ["half as hard", 0.5, 0.0]]:
		var r := Rider.new(c)
		r.speed = 5.0
		var b := Bot.new()
		b.jumps = true
		b.pump = t[1]
		b.late = t[2]
		var won := 0.0
		var lost := 0.0
		var flown := 0.0
		var at := {}
		while not r.finished() and r.time < 120.0:
			r.step(1.0 / 60.0, b.steer(r), b.pop(r), 1.0 if t[1] < 0.0 else b.press(r))
			won += maxf(r.pumped, 0.0)
			lost += minf(r.pumped, 0.0)
			flown += 1.0 / 60.0 if r.air else 0.0
			for m in [104, 180, 580, 960]:
				if r.s >= m and not at.has(m):
					at[m] = "%.2f/%d" % [r.time, r.speed * 3.6]
		print("%-14s %5.1f s  won %.1f lost %.1f m/s  in the air %.1f s  %s" % [t[0], r.time, won, lost, flown, at])
	quit()
