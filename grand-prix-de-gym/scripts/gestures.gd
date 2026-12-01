class_name Gestures
extends RefCounted
## The gestures you draw with a finger: the four swipes ("U", "D", "L", "R") and the shapes
## (a loop, a U, an L, a J, a Z). Shapes are recognised from the whole line the finger drew,
## generously, because the game is played by a child (Guillaume, 2026-11-30).
## Points are in any unit with y growing downward; the size of the drawing does not matter.

const SHAPES := ["shape_o", "shape_u", "shape_l", "shape_j", "shape_z"]
const N := 32                       ## points a line is resampled to
const MIN_SIZE := 40.0              ## logical units: smaller scribbles are not shapes
const LOOP_TURN := 5.0              ## radians of turning that make a loop (≈ 290°)
const LOOP_TURN_END := 4.0          ## when the finger lifts, a little less is enough (≈ 230°)
const LIVE := 0.15                  ## distance to the model that is good enough while drawing
const FINAL := 0.2                  ## distance accepted when the finger lifts

## Model drawings in a unit box (y down), in the order they are drawn. Shown on the cards too.
static var MODELS := {
	"shape_u": [_u_points(false), _u_points(true)],
	"shape_l": [PackedVector2Array([Vector2(0, 0), Vector2(0, 1), Vector2(0.65, 1)])],
	"shape_j": [_j_points()],
	"shape_z": [PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])],
	"shape_o": [_o_points()],
}


static func is_shape(dir: String) -> bool:
	return dir.begins_with("shape_")


## Short French name for a gesture, for the cards.
static func label(dir: String) -> String:
	return {"shape_o": "Boucle", "shape_u": "U", "shape_l": "L", "shape_j": "J", "shape_z": "Z",
		"U": "Haut", "D": "Bas", "L": "Gauche", "R": "Droite"}.get(dir, dir)


static func _u_points(from_right: bool) -> PackedVector2Array:
	var p := PackedVector2Array([Vector2(0, 0), Vector2(0, 0.55)])
	for i in range(1, 12):
		var a := PI * i / 12.0
		p.append(Vector2(0.5 - 0.5 * cos(a), 0.55 + 0.45 * sin(a)))
	p.append(Vector2(1, 0.55))
	p.append(Vector2(1, 0))
	if from_right:
		p.reverse()
	return p


static func _j_points() -> PackedVector2Array:
	var p := PackedVector2Array([Vector2(0.75, 0), Vector2(0.75, 0.62)])
	for i in range(1, 13):
		var a := PI * i / 12.0
		p.append(Vector2(0.375 + 0.375 * cos(a), 0.62 + 0.38 * sin(a)))
	return p


## A loop as shown on the cards: a circle drawn anticlockwise from the top (any loop counts).
static func _o_points() -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 29:
		var a := -PI / 2.0 - TAU * i / 30.0
		p.append(Vector2(0.5 + 0.5 * cos(a), 0.5 + 0.5 * sin(a)))
	return p


# ------------------------------------------------------------------ geometry

static func length(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i].distance_to(pts[i - 1])
	return l


static func size_of(pts: PackedVector2Array) -> float:
	if pts.is_empty():
		return 0.0
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return maxf(r.size.x, r.size.y)


## n points evenly spaced along the line.
static func resample(pts: PackedVector2Array, n := N) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.size() < 2:
		return out
	var step := length(pts) / (n - 1)
	if step <= 0.0:
		return out
	out.append(pts[0])
	var acc := 0.0
	var prev := pts[0]
	var i := 1
	while i < pts.size():
		var cur := pts[i]
		var d := prev.distance_to(cur)
		if acc + d >= step and d > 0.0:
			var q := prev + (cur - prev) * ((step - acc) / d)
			out.append(q)
			prev = q
			acc = 0.0
		else:
			acc += d
			prev = cur
			i += 1
	while out.size() < n:
		out.append(pts[-1])
	return out.slice(0, n)


## Centred on its middle, largest side 1 (keeps the proportions, so a line stays a line).
static func normalize(pts: PackedVector2Array) -> PackedVector2Array:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	c /= pts.size()
	var s := maxf(size_of(pts), 0.0001)
	var out := PackedVector2Array()
	for p in pts:
		out.append((p - c) / s)
	return out


## Sum of the signed turns along the line (radians): ±2π for one full loop.
static func turning(pts: PackedVector2Array) -> float:
	var r := resample(pts)
	var tot := 0.0
	for i in range(2, r.size()):
		var a := r[i - 1] - r[i - 2]
		var b := r[i] - r[i - 1]
		if a.length() > 0.0 and b.length() > 0.0:
			tot += a.angle_to(b)
	return tot


## Average distance between the drawing and a model, both resampled and normalised.
static func distance(pts: PackedVector2Array, model: PackedVector2Array) -> float:
	var a := normalize(resample(pts))
	var b := normalize(resample(model))
	if a.size() != b.size():
		return INF
	var d := 0.0
	for i in a.size():
		d += a[i].distance_to(b[i])
	return d / a.size()


static func distance_to_shape(pts: PackedVector2Array, shape: String) -> float:
	var best := INF
	for m: PackedVector2Array in MODELS.get(shape, []):
		best = minf(best, distance(pts, m))
	return best


## A straight swipe: "U", "D", "L" or "R" when the line is mostly straight, else "".
static func swipe_of(pts: PackedVector2Array) -> String:
	if pts.size() < 2:
		return ""
	var d := pts[-1] - pts[0]
	if d.length() < 0.8 * length(pts):
		return ""
	if absf(d.x) > absf(d.y):
		return "R" if d.x > 0.0 else "L"
	return "D" if d.y > 0.0 else "U"


## What the drawing looks like most: a shape, a swipe, or "" for a scribble.
static func classify(pts: PackedVector2Array) -> String:
	if size_of(pts) < MIN_SIZE:
		return ""
	if absf(turning(pts)) >= LOOP_TURN_END:
		return "shape_o"
	var sw := swipe_of(pts)
	if sw != "":
		return sw
	var best := ""
	var best_d := 0.3
	for s: String in SHAPES:
		if s == "shape_o":
			continue
		var d := distance_to_shape(pts, s)
		if d < best_d:
			best_d = d
			best = s
	return best


## True when the drawing is the wanted shape. While the finger still draws (final = false)
## it must be close; when it lifts, a looser drawing is fine (or one that looks most like it).
static func matches(pts: PackedVector2Array, want: String, final: bool) -> bool:
	if size_of(pts) < MIN_SIZE or pts.size() < 4:
		return false
	var turn := absf(turning(pts))
	if want == "shape_o":
		return turn >= (LOOP_TURN_END if final else LOOP_TURN)
	if turn >= LOOP_TURN:
		return false
	var d := distance_to_shape(pts, want)
	if final:
		return d < FINAL or classify(pts) == want
	return d < LIVE
