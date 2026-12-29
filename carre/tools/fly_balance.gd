extends SceneTree
## Flies the wing's challenge with a simple pilot, along the ground at several heights, and prints what each flight is worth:
##   godot --headless --path . --script tools/fly_balance.gd

const Pilot := preload("res://tools/pilot.gd")


func _initialize() -> void:
	var m := Mountain.new()
	var t := Challenges.new()
	root.add_child(t)
	t.setup(m)
	for way: String in Pilot.WAYS:
		var c: Challenges.One = t.all.filter(func(o: Challenges.One) -> bool: return o.name == ("Le Vol du Sommet" if way.begins_with("summit") else "Le Grand Vol"))[0]
		for low: float in [40.0, 20.0, 12.0, 6.0, 4.0, 3.0, 2.0, 1.2]:
			print("%-7s %4.1f m  %s" % [way, low, flight(m, t, c, Pilot.new(m, c, way, low))])
	quit()


func flight(m: Mountain, t: Challenges, c: Challenges.One, p: Pilot) -> String:
	var r := Rider.new(m)
	r.kit = Rider.WING
	r.put(c.start, atan2(c.way.x, -c.way.y), c.pace)
	t.begin(c)
	var high := 0.0
	var touches := 0
	while r.time < 180.0:
		var steer := p.steer(r)
		high = maxf(high, r.pos.y - m.height(r.pos.x, r.pos.z))
		r.scoot = true
		r.step(1.0 / 60.0, steer, p.pop, p.press)
		t.clock += 1.0 / 60.0
		if t.fly(r):
			return "%d points, landing %d, %.0f s, up to %.0f m, touched %d" % [roundi(t.score), t.bonus, r.time, high, touches]
		if r.flew > 0.0:
			touches += 1
		if r.hit != "":
			return "fell (%s, %.1f m/s) at %s after %.0f s with %d" % [r.hit, r.landed, r.pos.round(), r.time, roundi(t.score)]
	return "never there: %s" % r.pos.round()
