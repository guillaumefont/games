extends SceneTree
## Which line wins in the banked turns: the same rider down the whole course, taking every bank on the
## inside, in the middle or up on the wall. Time of the run, then the seconds and exit speed of each bank.


func _initialize() -> void:
	var c := Course.new()
	var banks := []
	var s := 0.0
	for p in Course.PIECES:
		if absf(p[1]) >= 50.0:
			banks.append([s - 5.0, s + p[0] + 25.0])
		s += p[0]
	for wall: float in [-3.4, -2.0, -1.0, 0.0, 1.0, 2.0, 3.0, 3.4, 3.7]:
		var r := Rider.new(c)
		r.speed = 5.0
		var b := Bot.new()
		b.wall = wall
		b.jumps = true
		var into := []
		var out := []
		var n := 0
		var worst := 0.0
		while not r.finished() and not r.tangled and r.time < 120.0:
			r.step(1.0 / 60.0, b.steer(r), b.pop(r))
			worst = maxf(worst, absf(r.slip))
			if n < banks.size():
				if into.size() == n and r.s >= banks[n][0]:
					into.append(r.time)
				if into.size() > n and r.s >= banks[n][1]:
					out.append("%.2f/%d" % [r.time - into[n], r.speed * 3.6])
					n += 1
		print("%5.1f m: %5.1f s%s  slip %.2f  %s" % [wall, r.time, " NET" if r.tangled else "", worst, "  ".join(out)])
	quit()
