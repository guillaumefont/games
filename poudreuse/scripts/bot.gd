class_name Bot
extends RefCounted
## A simple skier for the tests, the title screen and screenshots: aims at the next gate's
## middle, or the piste's centre a little ahead, and steers with the same
## one input a player has (-1, 0, +1).

var look := 26.0               # metres ahead on the centre line when nothing else is aimed at
var slack := 0.02              # rad of heading error it lets the skis drift
var gain := 4.0                # steer per rad of heading error


## Aims a little inside the next gate's middle, on the side the line comes from, so the turn
## for the gate after it starts early.
func target(r: Run) -> Vector2:
	var p := r.skier.pos
	var gates: Array = r.piste.gates
	if r.gate_i < gates.size():
		var g: Vector3 = gates[r.gate_i]
		var cx := Domain.center_x(r.piste, g.y)
		var inside := clampf(cx - g.x, -g.z * 0.5, g.z * 0.5)
		return Vector2(g.x + inside, g.y)
	var z := p.y + look
	return Vector2(Domain.center_x(r.piste, z), z)


func steer(r: Run) -> float:
	var t := target(r) - r.skier.pos
	var want := atan2(t.x, t.y)
	var err := wrapf(want - r.skier.heading, -PI, PI)
	if absf(err) < slack:
		return 0.0
	# progressive like a player's finger; heading grows to the skier's left, steer +1 is right
	return clampf(-err * gain, -1.0, 1.0)


## Free riding: head for piste p's start gate, then follow its centre line.
func steer_free(s: Skier, d: Domain, p: Dictionary) -> float:
	var t := Vector2(Domain.center_x(p, Domain.START_Z), Domain.START_Z + 2.0)
	if s.pos.y > Domain.START_Z - 2.0:
		var z := s.pos.y + look
		t = Vector2(Domain.center_x(d.nearest_piste(s.pos.x, s.pos.y), z), z)
	var v := t - s.pos
	var err := wrapf(atan2(v.x, v.y) - s.heading, -PI, PI)
	if absf(err) < slack:
		return 0.0
	return clampf(-err * gain, -1.0, 1.0)
