// The dumpling skin on the board: a ball (CUSTOM1), rolled flat (CUSTOM0), then gathered pleat by
// pleat into the closed dumpling (VERTEX).
uniform vec3 color : source_color = vec3(1.0);
uniform float rough = 0.55;
uniform float alpha = 0.55;
uniform float roll = 0.0;
uniform float shut[8];
uniform int pleats = 8;

void vertex() {
	float e = smoothstep(0.0, 1.0, roll);
	vec3 o = mix(CUSTOM1.xyz, CUSTOM0.xyz, e);
	float f = mod((CUSTOM1.w + PI) / (2.0 * PI) * float(pleats), float(pleats));
	int a = int(floor(f)) % pleats;
	float c = smoothstep(0.0, 1.0, mix(shut[a], shut[(a + 1) % pleats], smoothstep(0.0, 1.0, fract(f))));
	vec3 round_n = normalize((CUSTOM1.xyz - vec3(0.0, 0.5, 0.0)) * vec3(1.0, 2.0, 1.0) + vec3(0.0, 1e-4, 0.0));
	vec3 flat_n = normalize(mix(round_n, vec3(0.0, -1.0, 0.0), e) + vec3(1e-4));
	NORMAL = normalize(mix(flat_n, NORMAL, c) + vec3(1e-4));
	VERTEX = mix(o, VERTEX, c) + vec3(0.0, sin(c * PI) * 0.45 * CUSTOM0.w, 0.0);
}

void fragment() {
	ALBEDO = color;
	ROUGHNESS = rough;
	EMISSION = color * 0.05;
#ifdef CLEAR
	ALPHA = alpha;
#endif
}
