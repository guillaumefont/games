extends SceneTree
## Times of a few ways down: hands off, the middle of the track, linked turns.


func _initialize() -> void:
	var c := Course.new()
	for link in [-1.0, 0.0, 0.01, 2.0, 3.0, 4.0, 6.0]:
		var r := Rider.new(c)
		var b := Bot.new()
		b.link = maxf(link, 0.0)
		b.jumps = link > 0.0
		var falls := 0
		var flights := []
		var top_u := 0.0
		var rel := 0.0
		while not r.finished() and r.time < 200.0:
			var was := r.air
			r.step(1.0 / 60.0, 0.0 if link < 0.0 else b.steer(r), b.pop(r))
			top_u = maxf(top_u, absf(r.u))
			rel += r.released
			if r.landed > 0.0 and r.air_time > 0.25:
				flights.append("%d:%.1fs/%.1f" % [r.s, r.air_time, r.landed])
			if r.down > Rider.DOWN_TIME - 0.001:
				falls += 1
		print("link %4.1f: %5.1f s  top %3d km/h  mean %3d  clean %3d%%  falls %d  max|u| %.1f rebound %.1f air %s" % [link, r.time,
			r.top_speed * 3.6, r.s / r.time * 3.6, 100.0 * r.clean_time / maxf(r.turn_time, 0.01), falls, top_u, rel, flights])
	quit()
