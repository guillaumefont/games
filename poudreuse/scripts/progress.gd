class_name Progress
extends RefCounted
## What the player has opened and done: open pistes, completed challenges, best times.
## Saved as JSON (`to_dict` / `from_dict`); the scene writes it to user://poudreuse.json.

var open := {}       # piste id -> true
var done := {}       # piste id -> true (challenge met at least once)
var best := {}       # piste id -> best time (any run that reached the village)


func _init() -> void:
	open[Domain.PISTES[0].id] = true


func is_open(id: String) -> bool:
	return open.has(id)


## Records a finished run; returns the ids it newly opened.
func record(r: Run) -> Array:
	var id: String = r.piste.id
	if not best.has(id) or r.time < float(best[id]):
		best[id] = r.time
	var fresh: Array = []
	if r.success:
		done[id] = true
		for u in r.piste.unlocks:
			if not open.has(u):
				open[u] = true
				fresh.append(u)
	return fresh


func to_dict() -> Dictionary:
	return {"open": open.keys(), "done": done.keys(), "best": best}


func from_dict(d: Dictionary) -> void:
	for id in d.get("open", []):
		open[str(id)] = true
	for id in d.get("done", []):
		done[str(id)] = true
	var b = d.get("best", {})
	if b is Dictionary:
		for k in b:
			best[str(k)] = float(b[k])
