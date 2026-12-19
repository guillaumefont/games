extends SceneTree
# Realistic physics (Sim._step_real) on a long straight: acceleration, top speed, steady turns,
# a step of steer at speed and what the car does with the wheel let go.
#   godot --headless --path . --script tools/probe/real_basics.gd
func straight() -> Sim.Track:
	var pts := []
	for k in 12:
		var ang := TAU * k / 12.0
		pts.append([cos(ang) * 2000.0, sin(ang) * 2000.0])
	return Sim.build_track({"id": "_scratch", "points": pts, "width": 300.0, "runoff": 5.0}, 12.0)

func car_on(t: Sim.Track) -> Sim.Car:
	var c := Sim.Car.new()
	var p0 := t.pos(0)
	c.x = p0.x; c.y = p0.y
	c.h = t.heading(0); c.va = c.h
	return c

func _init() -> void:
	var tun: Dictionary = Sim.TUNING.duplicate()
	tun.physics = "real"
	var t := straight()
	var c := car_on(t)
	var dt := 1.0 / 120.0
	var tm := 0.0
	var marks := [10.0, 20.0, 27.8, 35.0]
	while tm < 30.0:
		Sim.step_car(c, dt, tun, t)
		tm += dt
		if not marks.is_empty() and c.s >= marks[0]:
			print("%.1f m/s at %.2f s (spin %.2f)" % [marks[0], tm, c.wheelspin])
			marks.pop_front()
	print("after 30 s: %.1f m/s" % c.s)
	for sp in [15.0, 25.0, 33.0]:
		for w in [0.1, 0.25, 0.5, 0.8, 1.0]:
			c = car_on(t)
			c.vx = cos(c.h) * sp; c.vy = sin(c.h) * sp; c.s = sp
			c.in_analog = true
			var mx := 0.0
			var tm2 := 0.0
			while tm2 < 2.5:
				c.in_steer = w
				Sim.step_car(c, dt, tun, t)
				tm2 += dt
				mx = maxf(mx, absf(c.body_slip))
			var rad := c.s / maxf(0.01, absf(c.r))
			print("from %2.0f m/s wheel %.2f: after 2.5 s speed %4.1f slide %5.1f deg (max %5.1f) radius %5.1f m yaw %.2f spin %.2f thr %.2f" % [sp, w, c.s, rad_to_deg(c.body_slip), rad_to_deg(mx), rad, c.r, c.wheelspin, c.throttle])
	quit()
