// Small rigid pieces that ride on the surface (beads, glitter, rhinestones, faces): one MultiMesh whose
// instances give a place on the surface (INSTANCE_CUSTOM.xyz) and a random number (w).
#include "res://shaders/soft.gdshaderinc"
uniform vec3 normal_mul = vec3(1.0, 1.6, 1.0);
uniform vec3 normal_add = vec3(0.0);
uniform float jitter = 0.0;
uniform float lift = 0.0;
uniform float rough = 0.3;
uniform float metal = 0.0;
uniform float glow = 0.0;
uniform float alpha = 1.0;

void vertex() {
	vec3 p = INSTANCE_CUSTOM.xyz;
	float r = INSTANCE_CUSTOM.w;
	vec3 n = normalize(p * normal_mul + normal_add);
	n = normalize(n + jitter * vec3(fract(r * 7.31) - 0.5, 0.0, 0.8 * (fract(r * 13.7) - 0.5)));
	vec3 x = normalize(cross(abs(n.y) > 0.98 ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0), n));
	mat3 m = mat3(x, cross(n, x), n);
	VERTEX = m * VERTEX + soft(p) + n * lift;
	NORMAL = m * NORMAL;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = COLOR.rgb * glow;
#ifdef CLEAR
	ALPHA = alpha;
#endif
}
