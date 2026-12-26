class_name Intro
extends RefCounted
## The way into a race (Guillaume, 2026-12-24: "can you transition into a pre race animation instead of just
## starting the car ... a 3d transition into a driving car in the selected circuit"). One shot, no cut: the menu's
## car shrinks as the camera pulls up from it, the circuit appears round it from high above, and the camera
## comes down in a wide sweep round the car as it slides to its place on the grid, into the race's own view.
## It never goes nearer than the race's camera, nor low over the road: the 3D cars and the ground are made for
## that distance and look rough from close by (Guillaume, 2026-12-25: "rework the transition so that the camera
## does not get too close to the car or the road itself"). So the menu's flat car stands in until it is small.
## Game runs it (`update`), View3D asks it where the camera is (`pose`). A tap or a key skips it.

const HOLD_FRAMES := 3  # under the menu, so the circuit's first slow frames are not seen
const SPEED := 24.0  # m/s, until it brakes
const BRAKE_AT := 2.1  # s
const STOP_AT := 3.6  # s: in its place, the countdown starts
const DONE_AT := 4.6  # s: the camera is the race's
const CLIMB_AT := 2.9  # s: the camera starts up to the race's view
const PULL_S := 0.75  # the camera's way up from the menu's car to the race's distance
const PAGE_FROM := 0.35  # s: the menu's page starts to go: the road under it is far enough away by then
const LEAVE_AT := 0.85  # s: the menu and its flat car are gone, the 3D car is in its place
const LIT_AT := 1.6  # s: the 3D car has gone from the menu car's colours to the circuit's light (View3D._sync_cars)
const SLIDE := 0.42  # rad: how far out the tail swings as it brakes
const FLAT := deg_to_rad(16.0)  # the camera's view up the screen as it leaves the menu: nearly the flat picture there
const DOWN_AT := 1.7  # s: and by here it is the race's

## The camera round the car: [time, turn from right behind it toward its right side (deg), height (deg), the car's
## size on the screen as a share of its size in the race: never over 1]
const PATH := [
	[0.0, 90.0, 90.0, 1.0],
	[PULL_S, 90.0, 90.0, 1.0],
	[1.7, 112.0, 52.0, 0.72],
	[2.4, 72.0, 40.0, 0.7],
	[3.2, 24.0, 42.0, 0.82],
	[4.6, 0.0, 50.0, 1.0],
]

var car: Sim.Car
var track: Sim.Track
var from: Dictionary  # the menu's car on the screen: at, px (Game.Carousel.pose)
var curtain: Control  # the menu, on its way out
var stage: Control  # its car
var title: Control
var t := 0.0
var _slot := 0
var _side := 0.0
var _frames := 0


func _init(race: Sim.Race, player: Sim.Car, pose_from: Dictionary) -> void:
	car = player
	track = race.track
	from = pose_from
	_slot = race.cars.find(player)
	_side = Sim.grid_side(_slot)
	_drive()


func stopped() -> bool:
	return t >= STOP_AT


func done() -> bool:
	return t >= DONE_AT


func update(dt: float) -> void:
	_frames += 1
	if _frames <= HOLD_FRAMES:
		return
	var was_stopped := stopped()
	t += dt
	if not was_stopped:
		_drive()
	if is_instance_valid(curtain):
		var page := 1.0 - smoothstep(PAGE_FROM, PAGE_FROM + 0.35, t)
		for c in curtain.get_children():
			if c is CanvasItem and c != stage:
				(c as CanvasItem).modulate.a = minf((c as CanvasItem).modulate.a, page)
		if is_instance_valid(stage):
			stage.self_modulate.a = 1.0 - smoothstep(0.0, 0.15, t)  # the pool of light under the car on the page
			# its shadow goes first: seen through the fading flat car, it would darken the 3D one under it for a moment
			for c: CanvasItem in stage.find_children("*", "CanvasItem", true, false):
				if c.material is ShaderMaterial:
					(c.material as ShaderMaterial).set_shader_parameter("drop", 1.0 - smoothstep(PAGE_FROM, LEAVE_AT - 0.2, t))
			stage.modulate.a = 1.0 - smoothstep(LEAVE_AT - 0.2, LEAVE_AT, t)
		if t > LEAVE_AT:
			curtain.queue_free()
			curtain = null
			Stripe.forget()
	if is_instance_valid(title):
		var on := smoothstep(0.9, 1.3, t) * (1.0 - smoothstep(STOP_AT - 0.6, STOP_AT - 0.2, t))
		title.modulate.a = on
		title.position.x = title.get_meta("x") - 60.0 * (1.0 - smoothstep(0.9, 1.4, t))


## Nothing of it is left on the screen, and the car is in its place.
func finish() -> void:
	t = DONE_AT
	for c in [curtain, title]:
		if is_instance_valid(c):
			c.queue_free()
	Stripe.forget()
	_park()


func _park() -> void:
	Sim.place_on_grid(track, car, _slot)
	car.skid = 0.0
	car.steer = 0.0
	car.body_slip = 0.0


## How far to its place still (m).
func _left() -> float:
	var brake := STOP_AT - BRAKE_AT
	var u := clampf((t - BRAKE_AT) / brake, 0.0, 1.0)
	return SPEED * maxf(0.0, BRAKE_AT - t) + SPEED * brake * 0.5 * (1.0 - u) * (1.0 - u)


## How far it has rolled (m), for its wheels.
func rolled() -> float:
	return -_left()


## Up the road to its place on the grid: at speed, then braking with the tail out.
func _drive() -> void:
	if stopped():
		_park()
		return
	var brake := STOP_AT - BRAKE_AT
	var u := clampf((t - BRAKE_AT) / brake, 0.0, 1.0)
	var left := _left()
	var f := fposmod(Sim.grid_index(track, _slot) - left / track.ds, track.n)
	var i := int(f) % track.n
	var j := (i + 1) % track.n
	var p := track.pos(i, _side).lerp(track.pos(j, _side), f - floorf(f))
	var dir := lerp_angle(track.heading(i), track.heading(j), f - floorf(f))
	# out quickly, back in slowly, straight as it stops
	var slip := SLIDE * sin(PI * pow(u, 0.7)) * (1.0 - u * 0.4) * signf(_side)
	car.x = p.x
	car.y = p.y
	car.idx = i
	car.z = track.height(i, p.x, p.y)
	car.s = SPEED * (1.0 - u)
	car.va = dir
	car.h = dir + slip
	car.vx = cos(dir) * car.s
	car.vy = sin(dir) * car.s
	car.steer = -slip
	car.body_slip = slip
	car.skid = clampf(absf(slip) * 2.4, 0.0, 1.0)


## [Transform3D, vertical field of view (rad)]: the camera now, given the race's own.
func pose(race_xf: Transform3D, race_fov: float, view: Vector2) -> Array:
	if done():
		return [race_xf, race_fov]
	var k := _at(t)
	var az := deg_to_rad(k[0])
	var el := deg_to_rad(k[1])
	var fov := 2.0 * atan(lerpf(tan(FLAT * 0.5), tan(race_fov * 0.5), smoothstep(LEAVE_AT, DOWN_AT, t)))
	var middle := Vector3(car.x, car.z + 0.6, car.y)
	# how big a metre is on the screen: from the menu's picture to about the race's
	var pull := smoothstep(0.0, PULL_S, t)
	var there: float = k[2] * view.y / (2.0 * tan(race_fov * 0.5) * race_xf.origin.distance_to(middle))
	var px := exp(lerpf(log(from.get("px", 90.0)), log(there), pull))
	var dist := view.y / px / (2.0 * tan(fov * 0.5))
	# the way the car is going, not where its nose points: the slide shows
	var fwd := Vector3(cos(car.va), 0.0, sin(car.va))
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var out := right * sin(az) - fwd * cos(az)
	var back := (out * cos(el) + Vector3.UP * sin(el)).normalized()  # from the car to the camera
	var up := (Vector3.UP * cos(el) - out * sin(el)).normalized()
	var across := up.cross(back)
	# the menu's car is not in the middle of the screen
	var at: Vector2 = from.get("at", view * 0.5)
	var off := (at - view * 0.5) * (1.0 - pull)
	_shrink(at, off + view * 0.5, px / float(from.get("px", 90.0)))
	off /= px
	var eye := middle + back * dist - across * off.x + up * off.y
	var basis := Basis(across, up, back)
	var xf := Transform3D(basis, eye)
	var climb := smoothstep(CLIMB_AT, DONE_AT, t)
	if climb > 0.0:
		xf = Transform3D(Basis(basis.get_rotation_quaternion().slerp(race_xf.basis.get_rotation_quaternion(), climb)), eye.lerp(race_xf.origin, climb * climb))
		fov = lerpf(fov, race_fov, climb)
	return [xf, fov]


## The menu's flat car goes with the camera until the 3D one takes over.
func _shrink(at: Vector2, to: Vector2, by: float) -> void:
	if is_instance_valid(stage):
		stage.scale = Vector2.ONE * by
		stage.position = to - at * by


## PATH at a time: [turn, height, size], smooth through its points.
func _at(s: float) -> Array:
	var n := 0
	while n < PATH.size() - 2 and s > PATH[n + 1][0]:
		n += 1
	var a: Array = PATH[n]
	var b: Array = PATH[n + 1]
	var u := clampf((s - a[0]) / (b[0] - a[0]), 0.0, 1.0)
	var out := []
	for c in range(1, 4):
		var p: float = PATH[maxi(n - 1, 0)][c]
		var q: float = PATH[mini(n + 2, PATH.size() - 1)][c]
		out.append(cubic_interpolate_in_time(a[c], b[c], p, q, u,
			b[0] - a[0], PATH[maxi(n - 1, 0)][0] - a[0], PATH[mini(n + 2, PATH.size() - 1)][0] - a[0]))
	return out
