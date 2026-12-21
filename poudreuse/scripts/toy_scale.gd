class_name ToyScale
extends RefCounted
## Any terrain (a Station) seen K times smaller: what the Skier rides when roaming the station
## (Guillaume, 2026-12-21: "a more toy-like vibe, the skier is lost in the immensity of the
## mountain, feels slow ... I was talking about the scale"). Coordinates are the toy's: world =
## toy * K. Slopes are unchanged (heights shrink with distances), so the skier's physics is the
## same while the mountain, its pistes, trees and lifts go by K times quicker. Same duck-typed API
## as Domain: height, grad, normal, tree_hit, bounds, stand_up_point.

var world                        # the terrain at full size (Station)
var k := 1.0


func _init(w, scale: float) -> void:
	world = w
	k = scale


func height(x: float, z: float) -> float:
	return world.height(x * k, z * k) / k


func grad(x: float, z: float) -> Vector2:
	return world.grad(x * k, z * k)


func normal(x: float, z: float) -> Vector3:
	return world.normal(x * k, z * k)


## A tree's trunk is K times thinner at toy scale: the world's hit test with the skier's radius
## grown K times (trunk and skier both shrink).
func tree_hit(x: float, z: float, r: float) -> Vector2:
	var t: Vector2 = world.tree_hit(x * k, z * k, r * k)
	return t if t == Vector2.INF else t / k


func bounds() -> Rect2:
	var b: Rect2 = world.bounds()
	return Rect2(b.position / k, b.size / k)


func stand_up_point(at: Vector2) -> Vector2:
	return world.stand_up_point(at * k) / k
