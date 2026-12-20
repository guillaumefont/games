class_name Run
extends RefCounted
## One descent of one piste and its challenge, node-free (the tests play whole runs).
## It starts when the skier goes through the piste's start gate (the scene hands over its
## skier); `step` advances the skier and scores gates, snowflakes and the finish line.

var domain: Domain
var piste: Dictionary
var skier: Skier
var time := 0.0
var gate_i := 0                # next gate to cross
var gates_ok := 0
var gates_missed := 0
var taken := {}                # snowflake index -> true
var done := false
var success := false
var events: Array = []         # [kind, ...]: gate (ok bool), flake, crash, finish


func _init(d: Domain, p: Dictionary, s: Skier = null) -> void:
	domain = d
	piste = p
	skier = s if s else Skier.at_gate(d, p, 0.0)


func challenge() -> Dictionary:
	return piste.challenge


func step(dt: float, steer: float) -> void:
	if done:
		return
	var before := skier.pos
	skier.step(dt, steer)
	time += dt
	for e in skier.events:
		events.append(e)
	skier.events.clear()
	var now := skier.pos
	var gates: Array = piste.gates
	while gate_i < gates.size() and now.y >= gates[gate_i].y:
		var g: Vector3 = gates[gate_i]
		var t := 1.0 if now.y == before.y else clampf((g.y - before.y) / (now.y - before.y), 0.0, 1.0)
		var x := lerpf(before.x, now.x, t)
		var ok := absf(x - g.x) <= g.z and before.y < g.y
		if ok:
			gates_ok += 1
		else:
			gates_missed += 1
		events.append(["gate", ok, gate_i])
		gate_i += 1
	var flakes: Array = piste.flakes
	for i in flakes.size():
		if not taken.has(i) and flakes[i].distance_to(now) < 3.0:
			taken[i] = true
			events.append(["flake", i])
	if now.y >= float(piste.z1):
		done = true
		success = passed()
		events.append(["finish", success])


## Whether the challenge is met (as it stands; final once `done`).
func passed() -> bool:
	var c: Dictionary = piste.challenge
	match c.kind:
		"gates":
			return gates_ok >= int(c.need)
		"flakes":
			return taken.size() >= int(c.need)
		"time":
			return time <= float(c.limit)
	return false


## Whether the challenge can no longer be met before the finish.
func lost() -> bool:
	var c: Dictionary = piste.challenge
	match c.kind:
		"gates":
			return gates_missed > int(c.count) - int(c.need)
		"flakes":
			var left := 0
			for i in piste.flakes.size():
				if not taken.has(i) and piste.flakes[i].y > skier.pos.y:
					left += 1
			return taken.size() + left < int(c.need)
		"time":
			return time > float(c.limit)
	return false


## Short progress line for the HUD.
func status() -> String:
	var c: Dictionary = piste.challenge
	match c.kind:
		"gates":
			return "Gates %d / %d  (need %d)" % [gates_ok, int(c.count), int(c.need)]
		"flakes":
			return "Snowflakes %d / %d  (need %d)" % [taken.size(), int(c.count), int(c.need)]
		"time":
			return "%s  /  limit %s" % [clock(time), clock(float(c.limit))]
	return ""


static func describe(c: Dictionary) -> String:
	match c.kind:
		"gates":
			return "Slalom: pass at least %d of the %d gates." % [int(c.need), int(c.count)]
		"flakes":
			return "Pick up at least %d of the %d snowflakes." % [int(c.need), int(c.count)]
		"time":
			return "Reach the village in under %s." % clock(float(c.limit))
	return ""


static func clock(t: float) -> String:
	return "%d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]
