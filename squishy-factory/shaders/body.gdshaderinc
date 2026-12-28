// The soft body of a squishy: dents, a bright rim, and colours that swirl together while kneading.
#include "res://shaders/soft.gdshaderinc"
uniform vec3 color_a : source_color = vec3(1.0);
uniform vec3 color_b : source_color = vec3(1.0);
uniform float mixed = 1.0;
uniform float twist = 0.0;
uniform float rough = 0.2;
uniform float alpha = 1.0;
varying vec3 at;
varying float dent;

void vertex() {
	vec3 n = NORMAL, p = VERTEX;
	vec3 t = normalize(abs(n.y) < 0.9 ? cross(n, vec3(0.0, 1.0, 0.0)) : cross(n, vec3(1.0, 0.0, 0.0))), b = cross(n, t), s = soft(p);
	NORMAL = normalize(cross(soft(p + t * 0.02) - s, soft(p + b * 0.02) - s) + n * 1e-6);
	at = p;
	VERTEX = s;
	dent = 0.0;
	for (int i = 0; i < 4; i++) {
		vec3 v = p - dent_at[i].xyz;
		dent += dent_at[i].w * exp(-dot(v, v) / (dent_dir[i].w * dent_dir[i].w));
	}
}

void fragment() {
	float r = length(at.xz), an = atan(at.z, at.x) + twist * (1.35 - r);
	float spot = smoothstep(0.62, 0.5, r + 0.06 * sin(an * 5.0));
	float swirl = smoothstep(0.25, 0.75, 0.5 + 0.5 * sin(an * 3.0 + r * 5.0 + at.y * 4.0));
	float k = mix(mix(spot, swirl, smoothstep(0.0, 0.3, mixed)), 1.0, smoothstep(0.55, 1.0, mixed));
	vec3 c = mix(color_a, color_b, k) * (1.0 - clamp(dent, 0.0, 1.0) * 0.35);
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	ALBEDO = c;
	ROUGHNESS = rough;
	EMISSION = c * (rim * 0.42 + 0.05);
#ifdef CLEAR
	ALPHA = clamp(alpha + rim * 0.5, 0.0, 1.0);
#endif
}
