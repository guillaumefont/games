class_name SkierBody
extends Node3D
## The skier seen from behind: built from simple shapes (skis, boots, legs, red jacket, arms
## with poles, helmet and goggles). `pose` places it on the snow from the Skier's state:
## along the slope, leaning into turns, crouching with speed, tumbling after a crash, and
## throws snow spray while carving.

const JACKET := Color("e8453c")
const PANTS := Color("2f79e6")
const HELMET := Color(0.97, 0.97, 0.98)
const SKI := Color("f2b632")

var _rig: Node3D           # turns with the lean and crouch
var _upper: Node3D
var _spray: CPUParticles3D
var size := 1.0           # the whole figure's scale
var world_scale := 1.0    # the skier's coordinates are this many times smaller than the scene's
var _lean := 0.0
var _tumble := 0.0


func _ready() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	# a toy figure: chunky boots and skis, short legs, round body, a big round helmeted head
	for side in [-1.0, 1.0]:
		_part(_rig, BoxMesh, Vector3(0.16, 0.06, 1.8), Vector3(side * 0.16, 0.03, 0.1), SKI)
		_part(_rig, SphereMesh, Vector3(0.09, 0.12, 0), Vector3(side * 0.16, 0.05, 0.98), SKI)   # ski tips
		_part(_rig, BoxMesh, Vector3(0.2, 0.26, 0.34), Vector3(side * 0.16, 0.18, 0.0), Color(0.15, 0.15, 0.17))
		_part(_rig, CapsuleMesh, Vector3(0.12, 0.62, 0), Vector3(side * 0.15, 0.55, -0.04), PANTS, Vector3(-0.3, 0, 0))
	_upper = Node3D.new()
	_upper.position = Vector3(0, 0.85, -0.1)
	_rig.add_child(_upper)
	_part(_upper, CapsuleMesh, Vector3(0.3, 0.8, 0), Vector3(0, 0.3, 0.04), JACKET, Vector3(0.35, 0, 0))
	_part(_upper, SphereMesh, Vector3(0.3, 0.6, 0), Vector3(0, 0.92, 0.18), Color(1.0, 0.85, 0.72))   # face
	_part(_upper, SphereMesh, Vector3(0.32, 0.5, 0), Vector3(0, 1.0, 0.15), HELMET)             # helmet dome
	_part(_upper, BoxMesh, Vector3(0.46, 0.13, 0.1), Vector3(0, 0.9, 0.44), Color(0.95, 0.55, 0.15))   # goggles
	_part(_upper, SphereMesh, Vector3(0.09, 0.18, 0), Vector3(0, 1.3, 0.15), JACKET)            # pompom
	for side in [-1.0, 1.0]:
		_part(_upper, CapsuleMesh, Vector3(0.1, 0.6, 0), Vector3(side * 0.36, 0.35, 0.2), JACKET, Vector3(1.0, 0, side * 0.3))
		_part(_upper, SphereMesh, Vector3(0.1, 0.2, 0), Vector3(side * 0.46, 0.18, 0.42), Color(0.2, 0.45, 0.85))   # mittens
		_part(_upper, CylinderMesh, Vector3(0.025, 1.2, 0), Vector3(side * 0.48, -0.25, 0.4), Color(0.8, 0.82, 0.85), Vector3(-0.45, 0, side * 0.1))
	_spray = CPUParticles3D.new()
	_spray.amount = 70
	_spray.lifetime = 0.6
	_spray.emitting = false
	_spray.local_coords = false
	_spray.direction = Vector3(0, 1, 0)
	_spray.spread = 35.0
	_spray.initial_velocity_min = 2.0
	_spray.initial_velocity_max = 4.5
	_spray.gravity = Vector3(0, -7, 0)
	_spray.scale_amount_min = 0.5
	_spray.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.18, 0.18)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(1, 1, 1, 0.9)
	m.albedo_texture = World.soft_disc()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	_spray.mesh = q
	_spray.position = Vector3(0, 0.05, 0.1)
	add_child(_spray)


func _part(parent: Node3D, kind, size: Vector3, at: Vector3, c: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh = kind.new()
	if mesh is BoxMesh:
		mesh.size = size
	elif mesh is CapsuleMesh:
		mesh.radius = size.x
		mesh.height = size.y
	elif mesh is SphereMesh:
		mesh.radius = size.x
		mesh.height = size.y
	elif mesh is CylinderMesh:
		mesh.top_radius = size.x
		mesh.bottom_radius = size.x
		mesh.height = size.y
	mi.mesh = mesh
	mi.position = at
	mi.rotation = rot
	mi.material_override = World.toy(c)
	parent.add_child(mi)
	return mi


func pose(s: Skier, dt: float) -> void:
	var d := s.dir()
	var p := Vector3(s.pos.x, s.height(), s.pos.y) * world_scale
	var n: Vector3 = s.domain.normal(s.pos.x, s.pos.y)
	var fwd := Vector3(d.x, 0, d.y)
	fwd = (fwd - n * fwd.dot(n)).normalized()
	var right := fwd.cross(n).normalized()       # Basis: x = -right so that +z looks along fwd
	global_transform = Transform3D(Basis(-right, n, fwd).scaled(Vector3.ONE * size), p)
	var want := s.steer * 0.42 * clampf(s.speed / 12.0, 0.2, 1.0)
	_lean = lerpf(_lean, want, 1.0 - exp(-8.0 * dt))
	var crouch := clampf(s.speed / 25.0, 0.0, 1.0)
	if s.crashed():
		_tumble += dt * 9.0
		_rig.rotation = Vector3(sin(_tumble) * 0.6, _tumble * 0.7, 1.2)
		_rig.position.y = 0.2
	else:
		_tumble = 0.0
		_rig.rotation = Vector3(0, 0, _lean)
		_rig.position.y = 0.0
	_upper.rotation.x = 0.15 + 0.35 * crouch
	_upper.position.y = 0.9 - 0.18 * crouch
	_spray.emitting = (s.steer != 0.0 and s.speed > 6.0) or s.crashed()
	_spray.position.x = s.steer * 0.25   # outside of the turn
