// The moving belt of the production line: ribs that run with whatever rides on it.
shader_type spatial;
uniform float run = 0.0;
varying float along;

void vertex() {
	along = VERTEX.x;
}

void fragment() {
	float u = fract((along - run) * 0.9), w = fwidth(along) * 0.9 + 0.01;
	float rib = smoothstep(0.0, w, u) * (1.0 - smoothstep(0.16, 0.16 + w, u));
	ALBEDO = mix(vec3(0.115, 0.066, 0.23), vec3(0.24, 0.15, 0.44), rib);
	ROUGHNESS = 0.7;
}
