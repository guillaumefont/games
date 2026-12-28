extends SceneTree
# Headless check: a car on the road edge never stays pinned there. A driver who never
# hooks drifts into walls all lap; it must keep moving and get off the rail again.
# And a real wall hit almost stops the car (Guillaume, 2026-12-27: "Hitting the wall should
# almost put the car to a stop") while a graze stays a graze, on every difficulty, and a car
# stopped against the rail drives away again.
const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const Defs = preload("res://scripts/track_defs.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

# Drives the car at full speed into the left rail at `ang` degrees, on the start straight.
# Returns [speed just after the hit, seconds until it is off the rail and back over 400]
func _hit(d: Dictionary, level: int, ang: float) -> Array:
	var tr := TrackData.new(d, "standard")
	var race := Race.new(tr, "trial", 1)
	race.set_difficulty(level)
	var c = race.cars[0]
	var p := _straight(tr)
	var dir: Vector2 = p["dir"]
	var nrm := Vector2(-dir.y, dir.x)
	c.pos = p["pos"] + nrm * (Race.HW - Race.CR - 4.0)
	c.seg = p["i"]
	c.vel = dir.rotated(deg_to_rad(ang)) * Race.MAX  # turned toward nrm, the left rail
	c.h = c.vel.angle()
	var after := -1.0
	var t := 0.0
	while t < 4.0:
		race.update(1.0 / 60.0)
		race.events.clear()
		t += 1.0 / 60.0
		if after < 0.0 and c.scrape > 0.0:
			after = c.speed()
		elif after >= 0.0 and c.scrape <= 0.0 and c.speed() > 400.0:
			return [after, t]
	return [after, 99.0]

# a point in the middle of the longest straight
func _straight(tr: TrackData) -> Dictionary:
	var best := 0.0
	var best_s := 0.0
	var run := 0.0
	for i in range(tr.n * 2):
		var a: Vector2 = tr.seg_dir[i % tr.n]
		var b: Vector2 = tr.seg_dir[(i + 1) % tr.n]
		if a.dot(b) > 0.9999:
			run += tr.seg_s0[(i + 1) % tr.n] - tr.seg_s0[i % tr.n] if (i + 1) % tr.n > 0 else 0.0
			if run > best:
				best = run
				best_s = tr.seg_s0[(i + 1) % tr.n] - run * 0.5
		else:
			run = 0.0
	return tr.point_at(best_s)

func _hits() -> int:
	var fails := 0
	for d in [Defs.TRACKS[0], Defs.TRACKS[5]]:
		for level in [Difficulty.EASY, Difficulty.NORMAL, Difficulty.HARD]:
			var keep: float = Difficulty.level(level)["keep"]
			var hard: Array = _hit(d, level, 25.0)
			var mid: Array = _hit(d, level, 12.0)
			var graze: Array = _hit(d, level, 1.5)
			var square: Array = _hit(d, level, 70.0)
			var ok: bool = hard[0] >= 0.0 and hard[0] < (keep + 0.05) * Race.MAX \
				and mid[0] < 0.5 * Race.MAX and graze[0] > 0.6 * Race.MAX \
				and hard[1] < 2.5 and square[1] < 3.0
			if not ok: fails += 1
			printerr("%-14s %-6s %s hit 25deg -> %4.0f, 12deg -> %4.0f, graze -> %4.0f; away after %.1fs (70deg %.1fs)" % [
				d["name"], Difficulty.name_of(level), "OK  " if ok else "FAIL", hard[0], mid[0], graze[0], hard[1], square[1]])
	return fails

func _init() -> void:
	var fails := 0
	var dt := 1.0 / 60.0
	for d in Defs.TRACKS:
		var tr := TrackData.new(d, "standard")
		var race := Race.new(tr, "trial", 1)
		var c = race.cars[0]
		var scrape_t := 0.0
		var run := 0.0
		var worst_run := 0.0
		var slow_t := 0.0
		var dist := 0.0
		var t := 0.0
		while t < 20.0:
			var p0: Vector2 = c.pos
			race.update(dt)
			race.events.clear()
			t += dt
			dist += c.pos.distance_to(p0)
			if c.scrape > 0.0:
				scrape_t += dt
				run += dt
				worst_run = maxf(worst_run, run)
			else:
				run = 0.0
			if c.speed() < 150.0:
				slow_t += dt
		var ok := worst_run < 1.5 and slow_t < 4.0
		if not ok: fails += 1
		printerr("%-14s %s on-edge=%4.1fs longest=%4.1fs slow=%4.1fs avg=%4.0f" % [d["name"], "OK  " if ok else "FAIL", scrape_t, worst_run, slow_t, dist / t])
	fails += _hits()
	printerr("FAILS: ", fails)
	quit(1 if fails else 0)
