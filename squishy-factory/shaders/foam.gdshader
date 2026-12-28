// Foam in its mould: full up to a level; the inside seen from above makes its flat top.
shader_type spatial;
render_mode cull_disabled;
uniform vec3 color : source_color = vec3(1.0);
uniform float level = 0.0;
uniform float now = 0.0;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	if (at.y > level + 0.02 * sin(at.x * 5.0 + now * 6.0) + 0.015 * sin(at.z * 7.0 - now * 5.0)) discard;
	ROUGHNESS = 0.9;
	if (FRONT_FACING) {
		ALBEDO = color;
		EMISSION = color * 0.05;
	} else {
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		EMISSION = mix(color, vec3(1.0), 0.35) * 0.9;
	}
}
