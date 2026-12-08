extends SceneTree
## Music and engines: every loop loads and loops, and every car's engine is audible, not clipping,
## and sounds different from the other classes (by where its sound sits in pitch).

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	for name in ["menu", "gt", "formula", "muscle", "rally"]:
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
	check(avg.gt > avg.muscle * 1.2, "a GT revs higher than a Muscle car's burble")
	if avg.has("formula"):
		check(avg.formula > avg.gt * 1.3, "a Formula screams higher than a GT")
	print("audio test: PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
