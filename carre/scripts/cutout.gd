class_name Cutout
extends Node3D
## The map's mountain: cut out of its range like a model on a table, with the rock to be seen along the cut.
## The snow, the trees and the runs are the real ones; only what lies outside `BOX` goes away.

const BOX := Rect2(-1536, -2176, 3968, 3840)      # whole blocks of forest, so no tree stands on air
const ALL := Rect2(-1e6, -1e6, 2e6, 2e6)
const FOOT := -930.0
const STEP := 16.0
const SHADER := """
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, shadows_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 at;
varying float under;
varying float light;
void vertex() {
	at = VERTEX;
	under = UV.y;
	light = UV.x;
}
void fragment() {
	// beds of rock, folded, streaked downwards; earth and then snow on top
	float along = at.x + at.z;
	vec2 n = texture(grain, vec2(along * 0.0011, at.y * 0.0004)).rg - 0.5;
	vec2 s = texture(grain, vec2(along * 0.0023, at.y * 0.0006)).rg - 0.5;
	float bed = at.y * 0.012 + sin(along * 0.0021) * 1.3 + n.x * 2.6;
	float k = 0.5 + 0.5 * sin(bed * 2.4) * sin(bed * 0.83 + 1.0);
	vec3 c = mix(vec3(0.30, 0.25, 0.26), vec3(0.47, 0.38, 0.36), k) * (1.0 + s.x * 0.45);
	c = mix(c, vec3(0.24, 0.21, 0.23), smoothstep(60.0, 20.0, under + n.y * 60.0) * 0.6);
	c = mix(vec3(0.80, 0.86, 0.95), c, smoothstep(7.0, 12.0, under + s.y * 12.0));
	ALBEDO = c * light * mix(1.0, 0.72, smoothstep(0.0, 700.0, under));
}
"""


func setup(m: Mountain) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := BOX.position
	var b := BOX.end
	for side: Array in [[a, Vector2(b.x, a.y), 1.0], [Vector2(b.x, a.y), b, 1.18], [b, Vector2(a.x, b.y), 0.8], [Vector2(a.x, b.y), a, 0.74]]:
		var from: Vector2 = side[0]
		var to: Vector2 = side[1]
		var n := int(from.distance_to(to) / STEP)
		for i in n:
			var p := from.lerp(to, float(i) / n)
			var q := from.lerp(to, (i + 1.0) / n)
			var tops := [m.on(p.x, p.y), m.on(q.x, q.y)]
			var foot := [Vector3(p.x, FOOT, p.y), Vector3(q.x, FOOT, q.y)]
			for v: Array in [[tops[0], 0.0], [tops[1], 0.0], [foot[0], tops[0].y - FOOT], [tops[1], 0.0], [foot[1], tops[1].y - FOOT], [foot[0], tops[0].y - FOOT]]:
				st.set_uv(Vector2(side[2], v[1]))
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("grain", Snow._grain())
	mi.material_override = mat
	add_child(mi)
	visible = false


## Cut it out, or put it back in its range.
func cut(game: Game, on: bool) -> void:
	visible = on
	game.scenery.model(on)
	game.woods.only(BOX if on else ALL)
	game.snow.only(BOX if on else ALL)
