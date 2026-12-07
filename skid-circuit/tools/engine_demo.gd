extends SceneTree
## Renders each garage car's engine pulling through the gears (with a lift-off) to WAV files, and
## prints their loudness: `godot --headless --path . --script tools/engine_demo.gd -- <out dir>`.

func _init() -> void:
	var out := "/tmp"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	for mi in Garage.MODELS.size():
		var e := Sfx.Motor.new()
		e.setup(Sfx.engine_of(mi))
		var car := Sim.Car.new()
		car.model = mi
		var dur := 9.0
		var n := int(Sfx.RATE * dur)
		var data := PackedByteArray()
		data.resize(n * 2)
		var peak := 0.0
		var sq := 0.0
		var per_frame := int(Sfx.RATE / 60.0)
		var blk := PackedFloat32Array()
		blk.resize(per_frame)
		for i in n:
			if i % per_frame == 0:
				blk.fill(0.0)
				var t := float(i) / Sfx.RATE
				# idle 1 s, then pull to top speed over 6 s, lift at 4.5 s, coast at the end
				var v := 0.0 if t < 1.0 else minf(1.0, pow((t - 1.0) / 6.5, 0.7)) * 38.0
				car.vx = v
				car.h = 0.0
				car.throttle = 0.25 if (t > 4.5 and t < 5.0) or t > 8.0 else 1.0
				car.wheelspin = 1.0 - v / 8.0 if v < 8.0 and t >= 1.0 else 0.0
				e.drive(car, 1.0)
				e.render(blk, per_frame)
			var s := blk[i % per_frame]
			peak = maxf(peak, absf(s))
			sq += s * s
			data.encode_s16(i * 2, int(clampf(s * 1.6, -1.0, 1.0) * 32000))
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = int(Sfx.RATE)
		w.data = data
		var m: Dictionary = Garage.MODELS[mi]
		w.save_to_wav("%s/%s-%s.wav" % [out, Sim.class_of(mi), m.id])
		print("%-9s %-8s peak %.2f rms %.3f" % [m.id, Sim.class_of(mi), peak, sqrt(sq / n)])
	quit()
