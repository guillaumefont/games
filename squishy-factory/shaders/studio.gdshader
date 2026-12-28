shader_type sky;
// A soft photo studio: two big white lamps for the reflections, pink walls.
float lamp(vec3 d, vec3 c, float a, float b) { return smoothstep(a, b, dot(d, normalize(c))); }
void sky() {
	vec3 d = EYEDIR;
	vec3 c = mix(vec3(0.40, 0.32, 0.44), vec3(0.50, 0.46, 0.49), smoothstep(-0.6, 0.5, d.y));
	c += vec3(2.4) * lamp(d, vec3(-3.0, 6.0, 2.0), 0.9, 0.95);
	c += vec3(1.6) * lamp(d, vec3(5.0, 4.0, 4.0), 0.95, 0.98);
	COLOR = c;
}
