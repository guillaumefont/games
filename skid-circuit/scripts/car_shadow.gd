class_name CarShadow
extends RefCounted
## The cars' shadows (Guillaume, 2026-12-31: "Improve the car shadow, mainly in menu (should be perfect) but also in
## game (with a performance tradeoff in mind)"). Traced offline from the 3D models by tools/cars/shadows.py: sharp
## where the car touches the ground, softer the higher what casts it, light under a wing. The game only reads pictures.
##   cars/shadows/<id>_menu.png  red: the menus' light with the car at the main menu's angle, green: at the garage's,
##                               blue: how much of the sky the car hides from the ground
##   cars/shadows/<id>_race.png  tiles of TILE: the sun from ANGLES ways round (nose to tail; the other side is
##                               mirrored), then the sky

const DIR := "res://cars/shadows/"

# the menus
const MENU_M := Vector2(8.0, 5.0)  # the picture, centred on the car
const MENU_PX := Vector2(640, 400)
const LIGHT := Vector2(-0.38, 0.6)  # on the screen: metres of shadow per metre of height, the same on every screen
const MENU_SOFT := 0.17  # blur either side per metre of height
const HOME_ROT := -0.2792527  # the main menu's car (16 degrees)
const INK := Color(0.02, 0.008, 0.03)

# the races
const THROW := 2.15  # metres of shadow per metre of height: every circuit's sun (World.THEMES) is near this
const SOFT := 0.24
const ANGLES := 25
const TILE := Vector2(128, 64)
const GRID := Vector2(5, 6)
const ROOM := 1.7  # m of the tile left over round the car and its shadow


static var _tex := {}


static func menu_tex(id: String) -> Texture2D:
	return _load(id + "_menu")


static func race_tex(id: String) -> Texture2D:
	return _load(id + "_race")


## Null for a retired car: it has no model to trace.
static func _load(name: String) -> Texture2D:
	if not _tex.has(name):
		var path := DIR + name + ".png"
		_tex[name] = load(path) if ResourceLoader.exists(path) else null
	return _tex[name]


## The menus' light in the car's own space, at the main menu's angle or the garage's.
static func menu_ray(home: bool) -> Vector2:
	return LIGHT.rotated(-HOME_ROT) if home else LIGHT


## A car's half length, half width and height.
static func box(car: Node3D) -> Vector3:
	var out := Vector3.ZERO
	for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		var xf := mi.transform
		var p := mi.get_parent()
		while p is Node3D and p != car:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b := xf * mi.mesh.get_aabb()
		out = out.max(Vector3(maxf(-b.position.x, b.end.x), maxf(-b.position.z, b.end.z), b.end.y))
	return out


## The ground a race tile covers, and where its middle is from the car's (`dir`: the way the shadow falls).
static func tile_m(b: Vector3) -> Vector2:
	return Vector2(b.x, b.y) * 2.0 + Vector2.ONE * (THROW * b.z + ROOM)


static func middle(b: Vector3, dir: Vector2) -> Vector2:
	return dir * THROW * b.z * 0.5


# ---------------------------------------------------------------------------------------
# On the circuit: one sheet a car on the ground, two reads of its picture, and no live shadow pass

## What the ground is left with (blend_mul): the sun's share gone where `sun_off`, the sky's where `sky_off`. In a
## tree's shade there is no sun to take, so the two shadows meet without a darker patch.
const LEFT := """
uniform float baked = 0.0;
uniform float night = 0.0;
vec3 left(vec2 map, float high, float sun_off, float sky_off) {
	if (night > 0.5) {
		// lamps all round, and a faint moon where the sun stands by day
		return vec3((1.0 - 0.6 * sky_off) * (1.0 - 0.22 * sun_off));
	}
	if (baked < 0.5) {
		return vec3(1.0 - 0.5 * sky_off);  // the sun's part is live there
	}
	float low = 1.0 - smoothstep(1.8, 3.0, high);  // up on a bridge only the clouds reach it
	float sun = mix(1.0, baked_sun(map), low) * cloud_sun(map);
	vec3 from_sky = shade * mix(vec3(1.0), baked_sky(map, 1.0), low);
	vec3 from_sun = (1.0 - shade) * sunlight * sun;
	return share((from_sky * (1.0 - 0.8 * sky_off) + from_sun * (1.0 - sun_off)) / (from_sky + from_sun));
}
"""

const HEAD := """
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, cull_disabled;
""" + Bake.LIGHT + Bake.CLOUD + LEFT

const SHEET := HEAD + """
uniform sampler2D tiles : filter_linear, repeat_disable;
uniform vec2 sun_throw = vec2(0.45, 0.6);
uniform vec2 tile_m;  // the ground a tile covers
uniform float reach;  // from the car's middle to a tile's, the way the shadow falls
uniform float touching = 1.0;  // 0 in the air: nothing hides the sky from the ground
const float LAST = %d.0;
const vec2 GRID = vec2(%d.0, %d.0);
varying vec2 at;  // in the car's space, on the side the tiles were made for
varying vec2 map;
varying float high;
varying flat vec4 mids;
varying flat vec2 turn;  // the tile, and how far to the next

void vertex() {
	vec2 d = normalize(sun_throw);
	d = vec2(dot(d, normalize(MODEL_MATRIX[0].xz)), dot(d, normalize(MODEL_MATRIX[2].xz)));
	float side = d.y < 0.0 ? -1.0 : 1.0;  // a car's two sides are alike
	d.y *= side;
	float a = acos(clamp(d.x, -1.0, 1.0)) / PI * LAST;
	turn = vec2(min(floor(a), LAST - 1.0), 0.0);
	turn.y = a - turn.x;
	vec2 b = vec2(turn.x, turn.x + 1.0) * PI / LAST;
	mids = vec4(cos(b.x), sin(b.x), cos(b.y), sin(b.y)) * reach;
	at = VERTEX.xz * tile_m + d * reach;
	VERTEX = vec3(at.x, 0.0, at.y * side);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	map = w.xz;
	high = w.y;
}

float tile(float k, vec2 mid) {
	vec2 q = clamp((at - mid) / tile_m + 0.5, vec2(0.01), vec2(0.99));  // a tile's edge is bare
	return texture(tiles, (vec2(mod(k, GRID.x), floor(k / GRID.x + 0.001)) + q) / GRID).r;
}

void fragment() {
	float sun_off = mix(tile(turn.x, mids.xy), tile(turn.x + 1.0, mids.zw), turn.y);
	ALBEDO = left(map, high, sun_off, tile(LAST + 1.0, vec2(0.0)) * touching);
}
""" % [ANGLES - 1, int(GRID.x), int(GRID.y)]

static var _shaders := {}


static func _material(code: String, w: World, b: Bake) -> ShaderMaterial:
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code
		_shaders[code] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	if b:
		b.set_params(m, w)
		m.set_shader_parameter("baked", 1.0)
	m.set_shader_parameter("night", 1.0 if w.night else 0.0)
	m.set_shader_parameter("sun_throw", w.theme.get("sun", View3D.SUN))
	return m


## A race car's shadow (`car`: its model, standing level). It isn't the car's child: in a jump it stays on the ground (lay).
static func sheet(id: String, car: Node3D, w: World, b: Bake) -> MeshInstance3D:
	var size := box(car)
	var m := _material(SHEET, w, b)
	m.set_shader_parameter("tiles", race_tex(id))
	m.set_shader_parameter("tile_m", tile_m(size))
	m.set_shader_parameter("reach", THROW * size.z * 0.5)
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var far := tile_m(size).length() + THROW * size.z
	mi.custom_aabb = AABB(Vector3(-far, -0.1, -far), Vector3(far * 2.0, 0.2, far * 2.0))
	mi.set_meta("throw", w.theme.get("sun", View3D.SUN))
	return mi


## Every frame: under the car, or in a jump (`lift` metres up) on the ground where the sun throws it.
static func lay(mi: MeshInstance3D, car: Node3D, heading: float, lift: float) -> void:
	var up := maxf(lift, 0.0)
	var throw: Vector2 = mi.get_meta("throw")
	mi.position = car.position + Vector3(throw.x * up, 0.04 - up, throw.y * up)
	mi.rotation = car.rotation if up < 0.15 else Vector3(0.0, -heading, 0.0)
	var touching := 1.0 - smoothstep(0.0, 0.8, up)
	if touching != mi.get_meta("touching", 1.0):
		mi.set_meta("touching", touching)
		(mi.material_override as ShaderMaterial).set_shader_parameter("touching", touching)


const PEOPLE := HEAD + """
uniform sampler2D tiles : filter_linear, repeat_disable;
varying vec3 at;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	ALBEDO = left(at.xz, at.y, texture(tiles, UV).a, 0.0);
}
"""
const PERSON_H := 2.0  # m
const PERSON_PX := 12.0  # pixels a metre
const GROUP := 24.0  # m: people this near share a picture


## The shadows of the people standing round the circuit: one picture a group, stamped once as the circuit is built.
static func people(view: Node3D, spots: PackedVector2Array, w: World, b: Bake) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var throw: Vector2 = (w.theme.get("sun", View3D.SUN) as Vector2) * PERSON_H
	# one person's: feet at `foot`, softer toward the head
	var lo := Vector2.ZERO.min(throw) - Vector2.ONE * 0.8
	var span := Vector2.ZERO.max(throw) + Vector2.ONE * 0.8 - lo
	var stamp := Image.create(ceili(span.x * PERSON_PX), ceili(span.y * PERSON_PX), false, Image.FORMAT_RGBA8)
	for y in stamp.get_height():
		for x in stamp.get_width():
			var p := lo + Vector2(x + 0.5, y + 0.5) / PERSON_PX
			var u := clampf(p.dot(throw) / throw.length_squared(), 0.0, 0.93)
			var soft := 0.06 + 0.2 * u
			var a := 1.0 - smoothstep(0.24 - soft, 0.24 + soft, p.distance_to(throw * u))
			stamp.set_pixel(x, y, Color(0, 0, 0, a))
	var groups := {}
	for p in spots:
		groups.get_or_add(Vector2i((p / GROUP).floor()), []).append(p)
	for g: Array in groups.values():
		var from: Vector2 = g[0]
		var to := from
		for p: Vector2 in g:
			from = from.min(p)
			to = to.max(p)
		from += lo
		var px := Vector2i(((to + lo + span - from) * PERSON_PX).ceil()) + Vector2i.ONE * 2
		var img := Image.create(px.x, px.y, false, Image.FORMAT_RGBA8)
		for p: Vector2 in g:
			img.blend_rect(stamp, Rect2i(Vector2i.ZERO, stamp.get_size()), Vector2i(((p + lo - from) * PERSON_PX).round()))
		var m := _material(PEOPLE, w, b)
		m.set_shader_parameter("tiles", ImageTexture.create_from_image(img))
		var pm := PlaneMesh.new()
		pm.size = Vector2(px) / PERSON_PX
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(from.x + pm.size.x * 0.5, 0.05, from.y + pm.size.y * 0.5)
		view.add_child(mi)
