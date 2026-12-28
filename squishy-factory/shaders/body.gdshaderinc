// The soft body of a squishy: dents, a bright rim, and colours that swirl together while kneading.
#include "res://shaders/soft.gdshaderinc"
uniform vec3 color_a : source_color = vec3(1.0);
uniform vec3 color_b : source_color = vec3(1.0);
uniform float mixed = 1.0;
uniform float twist = 0.0;
uniform float rough = 0.2;
uniform float alpha = 1.0;
uniform sampler2D ink : repeat_disable, filter_linear;   // the bowl: where the colour is (scripts/marble.gd)
uniform float marbled = 0.0;
uniform sampler2D paint : hint_default_transparent, repeat_disable, filter_linear;   // drawn on its front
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
	if (marbled > 0.5) {
		vec2 uv = at.xz / 2.68 + 0.5;
		k = texture(ink, uv).r;
		// streaks stand out a little, like folds
		vec2 g = vec2(texture(ink, uv + vec2(0.006, 0.0)).r - k, texture(ink, uv + vec2(0.0, 0.006)).r - k);
		NORMAL = normalize(NORMAL - (VIEW_MATRIX * vec4(g.x, 0.0, g.y, 0.0)).xyz * 0.45 * (1.0 - mixed));
		k = mix(k, 1.0, max(smoothstep(0.3, 0.95, texture(ink, uv).g), mixed));
	}
	vec4 drawn = texture(paint, vec2(0.5 + at.x * 0.36, 0.5 - at.y * 0.36)) * smoothstep(0.0, 0.2, at.z);
	vec3 c = mix(mix(color_a, color_b, k), pow(drawn.rgb / max(drawn.a, 0.001), vec3(2.2)), drawn.a) * (1.0 - clamp(dent, 0.0, 1.0) * 0.35);
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	ALBEDO = c;
	ROUGHNESS = rough;
	EMISSION = c * (rim * 0.42 + 0.05);
#ifdef CLEAR
	ALPHA = clamp(alpha + rim * 0.5, 0.0, 1.0);
#endif
}
