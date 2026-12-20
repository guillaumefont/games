class_name Run
extends RefCounted
## One slalom down one piste, node-free (the tests play whole runs). It starts when the skier
## goes through the piste's start gate (the scene hands over its skier); `step` advances the
## skier, scores each slalom gate (crossed between its poles or missed) and the finish line.
## What a miss costs is the piste's rule (see Domain.PISTES): count, clean, penalty, or time
## (a descent with no gates).

var domain: Domain
var piste: Dictionary
var skier: Skier
var time := 0.0
var gate_i := 0                # next gate to cross
var gates_ok := 0
var gates_missed := 0
var streak := 0                # gates in a row without a miss
var best_streak := 0
var done := false
var success := false
var out := false               # a clean run that missed a gate
var events: Array = []         # [kind, ...]: gate (ok bool, index), crash, finish (success), out


func _init(d: Domain, p: Dictionary, s: Skier = null) -> void:
	domain = d
	piste = p
	skier = s if s else Skier.at_gate(d, p, 0.0)


func challenge() -> Dictionary:
	return piste.challenge


func rule() -> String:
	return str(piste.challenge.rule)


func gate_count() -> int:
	return piste.gates.size()


## The time that counts: run time plus missed-gate penalties on a penalty piste.
func total() -> float:
	var c: Dictionary = piste.challenge
	if c.rule == "penalty":
		return time + gates_missed * float(c.penalty)
	return time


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
			streak += 1
			best_streak = maxi(best_streak, streak)
		else:
			gates_missed += 1
			streak = 0
		events.append(["gate", ok, gate_i])
		gate_i += 1
		if not ok and rule() == "clean":
			out = true
			done = true
			success = false
			events.append(["out"])
			return
	if now.y >= float(piste.z1):
		done = true
		success = passed()
		events.append(["finish", success])


## Whether the challenge is met (as it stands; final once `done`).
func passed() -> bool:
	var c: Dictionary = piste.challenge
	match c.rule:
		"count":
			return gates_ok >= int(c.need_n)
		"penalty":
			return total() <= float(c.limit)
		"clean":
			return not out and gates_missed == 0
		"time":
			return time <= float(c.limit)
	return false


## Whether the challenge can no longer be met before the finish.
func lost() -> bool:
	var c: Dictionary = piste.challenge
	match c.rule:
		"count":
			return gates_missed > gate_count() - int(c.need_n)
		"penalty":
			return total() > float(c.limit)
		"clean":
			return out or gates_missed > 0
		"time":
			return time > float(c.limit)
	return false


## Short progress line for the HUD.
func status() -> String:
	var c: Dictionary = piste.challenge
	if c.rule == "time":
		return "%s  /  %s" % [clock(time), clock(float(c.limit))]
	var gates := "Gate %d / %d" % [mini(gate_i, gate_count()), gate_count()]
	match c.rule:
		"count":
			return "%s  ·  missed %d of %d allowed" % [gates, gates_missed, gate_count() - int(c.need_n)]
		"penalty":
			return "%s  ·  %s (+%ds) / %s" % [gates, clock(total()), int(gates_missed * float(c.penalty)), clock(float(c.limit))]
		"clean":
			return "%s  ·  no miss allowed" % gates
	return gates


static func describe(c: Dictionary, n: int) -> String:
	var race: String = Domain.DISCIPLINES[c.race].name
	match c.rule:
		"count":
			return "%s, %d gates. Your line: pass at least %d of them." % [race, n, int(c.need_n)]
		"penalty":
			return "%s, %d gates. Speed: reach the village in under %s; a missed gate costs %d s." % [race, n, clock(float(c.limit)), int(c.penalty)]
		"clean":
			return "%s, %d gates. A perfect line: miss one and you're out." % [race, n]
		"time":
			return "%s, no gates: straight down as fast as you dare, under %s." % [race, clock(float(c.limit))]
	return ""


static func clock(t: float) -> String:
	return "%d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]
