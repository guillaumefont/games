class_name Resort
extends RefCounted
## The ski station on the Mountain (Guillaume, 2026-12-21: "lay out like twenty ski slopes,
## staggered so they don't all go from the top to the bottom; some stop in the middle, go up
## further than the previous one; some are very steep, some quite wavy; take inspiration from real
## ski station maps", and "be sure that you can easily go from one side of the station to the
## other ... in multiple lifts").
##
## Like a real station (Guillaume, after the first layout: "at the bottom there should be a
## village; there is no ski station where all the slopes join the same single point; it's very
## strange to have slopes on the open side of the valley; usually it's an arc from left to right
## where all the slopes are displayed"): the slopes fill the arc of the cirque, left wall, back
## and right wall, all facing down to the village on the cirque floor. Five bases stand round the
## village's edge, each sector of the arc has its lifts (some in two stages via a mid station),
## pistes end at different bases and mid stations, and some cross to the next sector: that is how
## you go from one side to the other. Drawn by hand ("the mountain should be carefully hand drawn
## by you"): where the stations stand and how each piste runs is in `StationPlan`; this turns it
## into paths on the snow, each piste's colour from its steepest sustained 300 m, like a real
## piste map. Node-free.

const COLOURS := ["green", "blue", "red", "black"]
## Station kinds: "base" at the village's edge (you walk between bases through the village),
## "mid" on the first bench, "top" higher up (where they stand: `StationPlan.STATIONS`).
const STATIONS := {
	"pre_ouest": "base",
	"pre_nord_ouest": "base",
	"pre_nord": "base",
	"pre_nord_est": "base",
	"pre_est": "base",
	"marmottes": "mid",
	"aiguille": "top",
	"pic": "top",
	"chamois": "mid",
	"crete": "top",
	"dents": "top",
	"plateau": "mid",
	"combe": "top",
	"glacier": "top",
	"bouquetins": "mid",
	"dome": "top",
	"sommet": "top",
	"edelweiss": "mid",
	"balcon": "top",
}
## Lifts: [name, from, to, kind]. Kind is only looks: gondola, chair, drag.
const LIFTS := [
	["Télésiège des Marmottes", "pre_ouest", "marmottes", "chair"],
	["Télésiège de l'Aiguille", "marmottes", "aiguille", "chair"],
	["Télésiège du Pic", "aiguille", "pic", "chair"],
	["Télésiège des Chamois", "pre_nord_ouest", "chamois", "chair"],
	["Télésiège de la Crête", "chamois", "crete", "chair"],
	["Téléski des Dents", "crete", "dents", "drag"],
	["Télécabine du Plateau", "pre_nord", "plateau", "gondola"],
	["Télécabine du Glacier", "plateau", "glacier", "gondola"],
	["Télésiège de la Combe", "plateau", "combe", "chair"],
	["Télésiège des Bouquetins", "pre_nord_est", "bouquetins", "chair"],
	["Télésiège du Dôme", "bouquetins", "dome", "chair"],
	["Télésiège du Sommet", "dome", "sommet", "chair"],
	["Télésiège de l'Edelweiss", "pre_est", "edelweiss", "chair"],
	["Télésiège du Balcon", "edelweiss", "balcon", "chair"],
]
## Pistes: [name, from, to, style]. Styles, as drawn: cruise (a steady line across the slope),
## steep (straight down the fall line), wavy (winds through rolls and bowls). The last five are
## traverses from one lift's top to the next sector's.
const PISTES := [
	["Le Pic", "pic", "aiguille", "steep"],
	["Les Pierriers", "pic", "marmottes", "steep"],
	["L'Aiguille", "aiguille", "marmottes", "cruise"],
	["La Grande Combe", "aiguille", "pre_ouest", "wavy"],
	["Les Marmottes", "marmottes", "pre_ouest", "cruise"],
	["Les Sapins", "marmottes", "pre_nord_ouest", "wavy"],
	["Les Dents", "dents", "crete", "steep"],
	["Le Couloir", "dents", "chamois", "steep"],
	["La Crête", "crete", "chamois", "cruise"],
	["Les Ondulations", "crete", "chamois", "wavy"],
	["Le Vallon", "crete", "pre_nord_ouest", "wavy"],
	["Les Chamois", "chamois", "pre_nord_ouest", "cruise"],
	["Le Lac", "chamois", "pre_nord", "cruise"],
	["Le Glacier", "glacier", "combe", "steep"],
	["La Face Nord", "glacier", "plateau", "steep"],
	["Le Grand Tour", "glacier", "plateau", "wavy"],
	["La Combe", "combe", "plateau", "cruise"],
	["La Directe", "combe", "pre_nord", "steep"],
	["Le Plateau", "plateau", "pre_nord", "cruise"],
	["Les Bosses", "plateau", "pre_nord", "wavy"],
	["Le Sommet", "sommet", "dome", "steep"],
	["Le Belvédère", "sommet", "bouquetins", "steep"],
	["Le Dôme", "dome", "bouquetins", "cruise"],
	["Les Vagues", "dome", "bouquetins", "wavy"],
	["Le Mur", "dome", "pre_nord_est", "steep"],
	["Les Bouquetins", "bouquetins", "pre_nord_est", "cruise"],
	["La Forêt", "bouquetins", "pre_nord", "wavy"],
	["Le Balcon", "balcon", "edelweiss", "cruise"],
	["Le Toboggan", "balcon", "pre_est", "steep"],
	["L'Edelweiss", "edelweiss", "pre_est", "cruise"],
	["Les Clairières", "edelweiss", "pre_nord_est", "wavy"],
	["La Grande Traversée", "aiguille", "chamois", "cruise"],
	["Le Chemin des Crêtes", "crete", "plateau", "cruise"],
	["Le Balcon du Glacier", "combe", "bouquetins", "cruise"],
	["La Liaison", "dome", "edelweiss", "cruise"],
	["Le Retour", "balcon", "bouquetins", "cruise"],
]

var mountain: Mountain
var stations := {}               # name -> Vector3 (x, y, z) on the snow
var lifts: Array = []            # {name, from, to, kind, a: Vector3, b: Vector3}
var pistes: Array = []           # {name, from, to, style, path: PackedVector3Array, level: int, drop: float}


## The station as drawn (`StationPlan`): stations where they were placed, each piste along its
## line, rounded, on the snow, groomed.
func _init(m: Mountain) -> void:
	mountain = m
	var h := func(x: float, z: float) -> float: return mountain.height(x, z)
	for name in STATIONS:
		var at: Vector2 = StationPlan.STATIONS[name]
		stations[name] = Vector3(at.x, mountain.height(at.x, at.y), at.y)
	for p in PISTES:
		var pts: Array[Vector2] = [Vector2(stations[p[1]].x, stations[p[1]].z)]
		for q in StationPlan.LINES[p[0]]:
			pts.append(q)
		pts.append(Vector2(stations[p[2]].x, stations[p[2]].z))
		var path := _round(pts, h)
		pistes.append({"name": p[0], "from": p[1], "to": p[2], "style": p[3], "path": path,
			"level": _level(path), "drop": path[0].y - path[path.size() - 1].y})
	for l in LIFTS:
		lifts.append({"name": l[0], "from": l[1], "to": l[2], "kind": l[3],
			"a": stations[l[1]], "b": stations[l[2]]})


## Control points to a rounded line (Chaikin, four passes), its profile groomed: the snow along
## it (`h`) smoothed over ~150 m and never rising, as a piste machine would.
static func _round(ctrl: Array[Vector2], h: Callable) -> PackedVector3Array:
	var pts := ctrl
	for pass_ in 4:
		var out: Array[Vector2] = [pts[0]]
		for k in pts.size() - 1:
			out.append(pts[k].lerp(pts[k + 1], 0.25))
			out.append(pts[k].lerp(pts[k + 1], 0.75))
		out.append(pts[pts.size() - 1])
		pts = out
	# evenly spaced, about 10 m apart, so the grooming below works in metres
	var even: Array[Vector2] = [pts[0]]
	for k in range(1, pts.size()):
		var seg := pts[k] - pts[k - 1]
		var n := maxi(1, int(ceil(seg.length() / 10.0)))
		for j in range(1, n + 1):
			even.append(pts[k - 1] + seg * (float(j) / n))
	pts = even
	var raw := PackedFloat32Array()
	for p in pts:
		raw.append(h.call(p.x, p.y))
	var res := PackedVector3Array()
	var low := INF
	var half := 15                 # points each side
	for k in pts.size():
		var sum := 0.0
		var cnt := 0
		for j in range(maxi(k - half, 0), mini(k + half, pts.size() - 1) + 1):
			sum += raw[j]
			cnt += 1
		low = minf(low, sum / cnt if k > 0 and k < pts.size() - 1 else raw[k])
		res.append(Vector3(pts[k].x, low, pts[k].y))
	return res


## A piste's colour, as on a real map: its steepest sustained 300 m (green < 17 deg, blue < 24,
## red < 31, black beyond).
func _level(path: PackedVector3Array) -> int:
	var worst := 0.0
	var k0 := 0
	var run := 0.0
	for k in range(1, path.size()):
		run += Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z).length()
		while run > 300.0 and k0 < k:
			var flat := Vector2(path[k].x - path[k0].x, path[k].z - path[k0].z).length()
			worst = maxf(worst, rad_to_deg(atan2(path[k0].y - path[k].y, flat)))
			run -= Vector2(path[k0 + 1].x - path[k0].x, path[k0 + 1].z - path[k0].z).length()
			k0 += 1
	if worst < 17.0:
		return 0
	if worst < 24.0:
		return 1
	if worst < 31.0:
		return 2
	return 3


# --- the network ----------------------------------------------------------------------

## Stations reachable from `start` riding lifts up, pistes down, and walking through the village
## between the bases ("village" stands for the village itself).
func reachable(start: String) -> Dictionary:
	var edges: Array = lifts + pistes
	for st in stations:
		if STATIONS[st] == "base":
			edges.append({"from": st, "to": "village"})
			edges.append({"from": "village", "to": st})
	var seen := {start: true}
	var todo := [start]
	while todo.size() > 0:
		var at: String = todo.pop_back()
		for e in edges:
			if e.from == at and not seen.has(e.to):
				seen[e.to] = true
				todo.append(e.to)
	return seen
