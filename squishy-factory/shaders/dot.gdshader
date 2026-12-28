shader_type canvas_item;
// A round drop of colour, lit from the top left.
uniform vec4 color : source_color = vec4(1.0);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float w = fwidth(p.x);
	float r = length(p);
	vec3 c = color.rgb;
	c = mix(c, vec3(1.0), 0.42 * smoothstep(-w, w, length(p - vec2(0.22, 0.26)) - 1.0));
	c = mix(c, vec3(0.0), 0.13 * smoothstep(-w, w, length(p + vec2(0.2, 0.26)) - 1.0));
	COLOR = vec4(c, color.a * smoothstep(w, -w, r - 1.0 + w));
}
