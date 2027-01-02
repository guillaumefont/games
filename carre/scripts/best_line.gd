class_name BestLine
extends Node3D
## The rider's own best run of a challenge, ridden again by a faint blue rider beside them (Guillaume, 2026-12-31: "like a ghost";
## white smoke in its place was "too distracting", and this was their pick of four calmer ones). It goes by the clock of the race,
## seconds for missed gates included, so it is as far ahead as the gaps at the gates say. Only places and times are kept of a run:
## which way they lean, and whether they fly, comes from those and the snow under them.

const EVERY := 0.2                    # s, between two places kept of a run
const FAINT := Color(0.30, 0.45, 0.85, 0.60)
const CLOSE := [1.5, 4.0]             # m from the rider: gone, and whole. Level with their best nothing is in their way
const LEAVE := 0.8                    # s, to fade past the end of it
const HIGH := 0.45                    # m over the snow that is a jump,
const LOW := 0.15                     # and down again

var line := PackedVector4Array()      # where they were (x, y, z), and the clock (w)
var rider: Rider                      # it, never stepped: only for `RiderBody.pose`
var body := RiderBody.new()
var _look := StandardMaterial3D.new()
var _from := Vector3.ZERO             # where it was a step ago
var _clock := 0.0
var _k := 0


func _init(m: Mountain) -> void:
	rider = Rider.new(m)
	visible = false
	set_meta("moves", true)
	_look.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_look.albedo_color = FAINT
	add_child(body)


func _ready() -> void:
	_faint()


## On what they ride now, with the foot in front they have in front now.
func wear(kit: int, goofy: bool) -> void:
	rider.kit = kit
	body.goofy = goofy
	if body.kit != kit:
		body.wear(kit)
		_faint()


## All of one colour, see-through, and without a shadow: nobody is there.
func _faint() -> void:
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _look
		mi.layers = 1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Off with the clock at 0. No best run yet: nothing to show.
func ride(best: PackedVector4Array) -> void:
	line = best
	visible = line.size() > 3
	_clock = 0.0
	_k = 0
	if visible:
		rider.air = false
		rider.side = 0.0
		_move(0.0)
		_from = rider.pos


func stop() -> void:
	visible = false


func tick(clock: float, dt: float, them: Vector3) -> void:
	if not visible:
		return
	_from = rider.pos
	_clock = minf(clock, _clock + dt * 5.0)              # the seconds for a missed gate: it hurries ahead, it does not leap
	var over := _clock - line[-1].w
	if over > LEAVE:
		visible = false
		return
	_move(dt)
	var a := smoothstep(CLOSE[0], CLOSE[1], rider.pos.distance_to(them)) * clampf(1.0 - over / LEAVE, 0.0, 1.0)
	body.visible = a > 0.01
	_look.albedo_color.a = FAINT.a * a
	body.pose(rider, rider.pos, dt)


## Between two steps, as everybody else is.
func between(k: float) -> void:
	if visible and body.visible:
		body.pose(rider, _from.lerp(rider.pos, k), 0.0)


func _move(dt: float) -> void:
	var r := rider
	var ahead := (place(_clock + 0.25) - place(_clock + 0.15)) / 0.1
	var v := (place(_clock + 0.05) - place(maxf(_clock - 0.05, 0.0))) / (0.05 + minf(_clock, 0.05))
	r.pos = place(_clock)
	var snow := r.mountain.height(r.pos.x, r.pos.z)
	var over := r.pos.y - snow
	var flew := r.air
	r.air = over > (LOW if flew else HIGH)
	r.landed = maxf(-r.vel.y, 0.0) * 0.6 if flew and not r.air else 0.0
	r.air_time = r.air_time + dt if r.air else (r.air_time if flew else 0.0)      # still known in the step it lands
	r.flying = r.air and r.kit == Rider.WING
	r.pos.y = snow + maxf(over, 0.0) * smoothstep(0.0, HIGH, over)      # five places a second cut the corners of hollows and humps
	r.vel = v
	r.speed = v.length()
	if Vector2(v.x, v.z).length() > 0.3:
		r.dir = atan2(v.x, -v.z)
	var turn := wrapf(atan2(ahead.x, -ahead.z) - r.dir, -PI, PI) / 0.2 if ahead.length() > 0.5 else 0.0
	r.side = lerpf(r.side, 0.0 if r.air else clampf(turn * r.speed * 0.6, -Rider.GRIP, Rider.GRIP), 1.0 - exp(-6.0 * dt))
	r.edge = clampf(r.side / 14.0, -1.0, 1.0)
	r.bank = r.edge
	r._normal = r.mountain.normal(r.pos.x, r.pos.z)


## Where they were at a time of that run; past its end straight on.
func place(at: float) -> Vector3:
	var last := line.size() - 1
	if line[_k].w > at:
		_k = 0
	while _k < last - 1 and line[_k + 1].w <= at:
		_k += 1
	var a := line[_k]
	var b := line[_k + 1]
	var u := (at - a.w) / maxf(b.w - a.w, 0.001)
	if u > 1.0 or u < 0.0:
		var q := a.lerp(b, u)
		return Vector3(q.x, q.y, q.z)
	var from := Vector3(a.x, a.y, a.z)
	var to := Vector3(b.x, b.y, b.z)
	if _k == 0 or _k + 2 > last:
		return from.lerp(to, u)
	var c := line[_k - 1]
	var d := line[_k + 2]
	return from.cubic_interpolate_in_time(to, Vector3(c.x, c.y, c.z), Vector3(d.x, d.y, d.z), u, b.w - a.w, c.w - a.w, d.w - a.w)
