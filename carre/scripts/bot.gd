class_name Bot
extends RefCounted
## Steers a Rider like a finger would. `link` > 0 makes it link turns across the track.

var link := 0.0
var jumps := false
var _side := 1.0


func steer(r: Rider) -> float:
	var ahead := 6.0 + r.speed * 0.75
	var s := minf(r.s + ahead, r.course.length)
	var c := r.course.centre(s)
	var h := r.course.at(r.course.ch, s)
	var k := r.course.at(r.course.ck, s)
	var u := -clampf(k * 60.0, -1.0, 1.0) * 1.5
	if link > 0.0:
		if r.u * _side > link * 0.45:
			_side = -_side
		u += _side * link
	var to := Vector2(c.x + cos(h) * u - r.pos.x, c.z + sin(h) * u - r.pos.z)
	var off := wrapf(atan2(to.x, -to.y) - r.dir, -PI, PI)
	var bend := 2.0 * sin(off) / maxf(to.length(), 1.0) * Rider.R_MIN
	# undo Rider's edge -> arc curve
	var a := absf(bend)
	return signf(bend) * clampf((-0.3 + sqrt(0.09 + 2.8 * a)) / 1.4, 0.0, 1.0)


## Lift the thumb now? Just before a kicker's lip.
func pop(r: Rider) -> bool:
	return jumps and not r.air and r.speed > 12.0 and r.course.lip_in(r.s) < r.speed * 0.08
