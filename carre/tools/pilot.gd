extends Guide
## Flies the wing's challenge for tests, tools and films: by way of a few places, so high over the snow, then down to the target.

const WAYS := {
	"valley": [Vector2(1450, 95), Vector2(1620, 260), Vector2(1710, 400), Vector2(1790, 560), Vector2(1830, 730)],
	"round": [Vector2(1450, 95), Vector2(1620, 260), Vector2(1720, 430), Vector2(1830, 570), Vector2(1945, 660)],
	"summit": [Vector2(-190, 1090), Vector2(-180, 850), Vector2(-140, 450), Vector2(-200, 50), Vector2(-280, -330)],
	"summit west": [Vector2(-215, 1090), Vector2(-280, 850), Vector2(-330, 450), Vector2(-330, 50), Vector2(-330, -330)],
	"summit east": [Vector2(-170, 1110), Vector2(-60, 850), Vector2(20, 450), Vector2(-60, 50), Vector2(-220, -330)],
	"east": [Vector2(1450, 95), Vector2(1620, 230), Vector2(1800, 400), Vector2(1960, 580)],
}

var _m: Mountain
var _home: Vector3
var _way: Array
var _low := 3.0
var _glide := 0.0


func _init(m: Mountain, c: Challenges.One, way: String, low: float) -> void:
	super([[c.start.x, c.start.z], [c.finish.x, c.finish.z]])
	_m = m
	_home = c.finish
	_way = WAYS[way].duplicate()
	_low = low
	_glide = 0.33 if way.begins_with("summit") else 0.0          # the last of the way there is flat


func steer(r: Rider) -> float:
	var here := Vector2(r.pos.x, r.pos.z)
	if _way.size() > 0 and here.distance_to(_way[0]) < 45.0:
		_way.pop_front()
	var to: Vector2 = (_way[0] if _way.size() > 0 else Vector2(_home.x, _home.z)) - here
	var home := here.distance_to(Vector2(_home.x, _home.z))
	press = 0.0
	if r.flying:
		var on := r.pos + r.vel * 0.9
		var h := r.pos.y - _m.height(r.pos.x, r.pos.z)
		if home > 90.0:                       # along the ground, looking a second ahead, as long as it is still high enough to glide home
			press = 0.0 if r.pos.y - _home.y < home * _glide else clampf((minf(h, on.y - _m.height(on.x, on.z) + 1.5) - _low) * 0.12, 0.0, 1.0)
		elif h > 7.0:                         # down to the middle at the slope it glides at, and level before the snow
			press = clampf(((r.pos.y - _home.y) / maxf(home, 4.0) - 0.20) * 4.0, 0.0, 1.0)
	pop = not r.air and r.speed > 8.0 and home > 60.0
	return clampf(angle_difference(r.dir, atan2(to.x, -to.y)) * 1.6, -1.0, 1.0)
