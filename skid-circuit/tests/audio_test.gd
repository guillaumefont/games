extends SceneTree
## Music and engines: every loop loads and loops, and every car's engine is audible, not clipping,
## and sounds different from the other classes (by where its sound sits in pitch).

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	for name in ["menu", "gt", "formula", "muscle", "rally", "ice"]:
		var s = load("res://music/%s.ogg" % name)
		check(s is AudioStreamOggVorbis and s.get_length() > 20.0, "music %s loads (%.1f s)" % [name, s.get_length() if s else 0.0])
	for k in Sim.CLASS_MODELS:
		check(Sfx.CLASS_ENGINES.has(k), "class %s has an engine" % k)
	var by_class := {}
	for mi in Garage.MODELS.size():
		var e := Sfx.Motor.new()
		e.setup(Sfx.engine_of(mi))
		var car := Sim.Car.new()
		car.model = mi
		car.vx = 30.0
		var n := int(Sfx.RATE * 1.5)
		var peak := 0.0
		var sq := 0.0
		var cross := 0
		var last := 0.0
		var blk := PackedFloat32Array()
		blk.resize(367)
		for i in n:
			if i % 367 == 0:
				e.drive(car, 1.0)
				blk.fill(0.0)
				e.render(blk, 367)
			var v := blk[i % 367]
			if i > n / 3:
				peak = maxf(peak, absf(v))
				sq += v * v
				if (v > 0.0) != (last > 0.0):
					cross += 1
			last = v
		var rms := sqrt(sq / (n * 2.0 / 3.0))
		var m: Dictionary = Garage.MODELS[mi]
		check(rms > 0.03 and peak < 0.95, "%s engine is audible and clean (rms %.3f, peak %.2f)" % [m.id, rms, peak])
		var cls := Sim.class_of(mi)
		by_class[cls] = by_class.get(cls, []) + [cross]
	var avg := {}
	for k in by_class:
		avg[k] = by_class[k].reduce(func(a, b): return a + b, 0) / float(by_class[k].size())
	print("     zero crossings by class: ", avg)
	check(avg.street > avg.muscle * 1.2, "a street car revs higher than a Muscle car's burble")
	if avg.has("formula"):
		check(avg.formula > avg.street * 1.3, "a Formula screams higher than a street car")
	# tyres: a full slide is heard for whole laps, so it stays soft and low under the engine
	# (Guillaume, 2026-12-08: "The sliding noise is screeching, and too loud")
	for g in [false, true]:
		var ty := Sfx.Tyres.new()
		ty.gravel = g
		ty.target = 1.0
		ty.slip = 1.0
		var n := int(Sfx.RATE * 2.0)
		var buf := PackedFloat32Array()
		buf.resize(n)
		ty.render(buf, n)
		var sq := 0.0
		var cross := 0
		for i in range(n / 2, n):
			sq += buf[i] * buf[i]
			if (buf[i] > 0.0) != (buf[i - 1] > 0.0):
				cross += 1
		var rms := sqrt(sq / (n / 2))
		var hz := cross / 2.0
		var what := "gravel" if g else "tarmac"
		check(rms > 0.008 and rms < 0.04, "%s slide is heard but quiet (rms %.3f, engines ~0.1)" % [what, rms])
		check(hz < 2500.0, "%s slide is low, not a squeal (%.0f Hz)" % [what, hz])
	# gear changes: an upshift is a soft dip, never a bang, and a drift hovering on a shift point
	# doesn't keep changing gear (Guillaume, 2026-12-16: loud noise on gear change, "disagreeable")
	for mi in Garage.MODELS.size():
		var e := Sfx.Motor.new()
		e.setup(Sfx.engine_of(mi))
		var car := Sim.Car.new()
		car.model = mi
		car.throttle = 1.0
		var blk := PackedFloat32Array()
		blk.resize(367)
		var shifts := 0
		var worst := 0.0
		var prev := -1.0
		for step in 240:
			car.vx = 5.0 + step * 0.15
			e.drive(car, 1.0)
			if e.shifted:
				e.shifted = false
				shifts += 1
			blk.fill(0.0)
			e.render(blk, 367)
			var sq := 0.0
			for v in blk:
				sq += v * v
			var r := sqrt(sq / 367.0)
			if prev > 0.02 and step > 20:
				worst = maxf(worst, r / prev)
			prev = r
		var m: Dictionary = Garage.MODELS[mi]
		check(shifts > 0 and worst < 2.1, "%s upshifts stay smooth (%d shifts, worst jump x%.2f)" % [m.id, shifts, worst])
		# wobble around a shift point like a drift does: at most one change
		var flips := 0
		for step in 120:
			car.vx = 20.0 + 1.5 * sin(step * 0.4)
			e.drive(car, 1.0)
			if e.shifted:
				e.shifted = false
				flips += 1
		check(flips <= 1, "%s holds its gear through a wobbling drift (%d upshifts)" % [m.id, flips])
	print("audio test: PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
