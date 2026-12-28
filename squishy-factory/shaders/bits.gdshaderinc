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
uniform float sparkle = 0.0;
uniform float gather = 0.0;   // 1: just sprinkled, all on top of the bowl's slime; 0: each in its own place
varying float glint;

// The bowl's slime, as in scripts/shapes.gd.
float bowl(vec3 d) {
	return 1.0 / pow(pow(abs(d.x / 1.28), 2.4) + pow(abs(d.y / 0.62), 2.4) + pow(abs(d.z / 1.28), 2.4), 1.0 / 2.4);
}

void vertex() {
	vec3 p = INSTANCE_CUSTOM.xyz;
	float r = INSTANCE_CUSTOM.w;
	if (gather > 0.0) {
		vec3 d = p.y < 0.0 ? vec3(p.x, p.y / 0.7, p.z) : p;
		float far = length(d), y = mix(d.y / far, 1.0 - r * 0.16, gather);
		float deep = far / bowl(d / far);
		vec2 h = normalize(d.xz + vec2(0.0001, 0.0)) * sqrt(max(0.0, 1.0 - y * y));
		d = vec3(h.x, y, h.y);
		p = d * bowl(d) * deep;
		p.y *= p.y < 0.0 ? 0.7 : 1.0;
	}
	glint = sparkle * pow(max(0.0, sin(TIME * (1.5 + 2.0 * fract(r * 5.3)) + r * 60.0)), 10.0);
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
	EMISSION = COLOR.rgb * glow + glint;
#ifdef CLEAR
	ALPHA = alpha;
#endif
}
