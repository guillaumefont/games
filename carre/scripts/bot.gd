class_name Bot
extends RefCounted
## Steers a Rider like a finger would. `link` > 0 makes it link turns across the track.

const DROP_EARLY := 8.0           # m before the turn eases off

var link := 0.0
var wall := 3.4                   # how high it takes the banks (m from the middle of the lane)
var jumps := false
var others: Array[Rider] = []     # a race: go round these
var line := 0.0                   # metres off the usual line, on the way to `keep`
var keep := 0.0
var pump := 1.0                   # how well it pumps the rollers: 0 not at all, 1 on every one
var late := 0.0                   # and how late (s)
var _side := 1.0


func steer(r: Rider) -> float:
	var ahead := 6.0 + r.speed * 0.75
	var s := minf(r.s + ahead, r.course.length)
	var c := r.course.centre(s)
	var h := r.course.at(r.course.ch, s)
	# in a banked turn: `wall` metres up the bank (- on the inside), and off it before the turn ends
	var k2 := r.course.at(r.course.ck, minf(s + DROP_EARLY, r.course.length))
	var u := -clampf(k2 * 45.0, -1.0, 1.0) * wall
	u += _room(r)
	var most := r.course.at(r.course.cw, s) - 0.9      # not over the ledge by mistake
	u = clampf(u, -most, most)
	if link > 0.0:
		if r.u * _side > link * 0.45:
			_side = -_side
		u += _side * link * (1.0 - r.course.bank(s))      # in a bank the wall is the line
	var to := Vector2(c.x + cos(h) * u - r.pos.x, c.z + sin(h) * u - r.pos.z)
	var off := wrapf(atan2(to.x, -to.y) - r.dir, -PI, PI)
	var bend := 2.0 * sin(off) / maxf(to.length(), 1.0) * Rider.R_MIN
	# undo Rider's edge -> arc curve
	var a := absf(bend)
	return signf(bend) * clampf((-0.3 + sqrt(0.09 + 2.8 * a)) / 1.4, 0.0, 1.0)


## Lift the thumb now? Just before a kicker's lip.
func pop(r: Rider) -> bool:
	return jumps and not r.air and r.speed > 12.0 and r.course.lip_in(r.s) < r.speed * 0.08


## The thumb pulled down: over the top of a roller and down its back.
func press(r: Rider) -> float:
	var c := r.course
	var s := r.s + (0.04 - late) * r.speed
	return pump if c.bumps(s) > 0.08 and c.bump_slope(s) < 0.05 and c.lip_in(r.s) > 40.0 else 0.0


## Moves the line over to pass whoever is just ahead, on the side with more room.
func _room(r: Rider) -> float:
	var want := keep
	for o in others:
		var gap := o.s - r.s
		if o == r or gap < -1.0 or gap > 11.0 or absf(o.u - r.u) > 1.9 or o.down > 0.0:
			continue
		var side := signf(r.u - o.u) if absf(r.u - o.u) > 0.3 else -signf(o.u + 0.01)
		want = o.u + side * 1.7
		break
	var most := r.course.at(r.course.cw, r.s) - 1.1
	line = move_toward(line, clampf(want, -most, most), 0.05)
	return line
