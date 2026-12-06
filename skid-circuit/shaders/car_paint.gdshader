shader_type canvas_item;
// Tints a car sprite rendered from its 3D model (tools/cars/build_cars.py): the paint was rendered
// light grey; where `mask` is white, shading is kept and the colour becomes `paint`; bright
// highlights stay white, like a clear coat. Vertex colour (modulate) multiplies the result,
// so a black modulate draws the car's shadow and a faint white one its ghost.
uniform sampler2D mask : filter_linear_mipmap;
uniform vec4 paint : source_color = vec4(1.0, 0.48, 0.1, 1.0);
uniform float ref = 0.75; // the grey paint's usual brightness in the render

void fragment() {
	vec4 vc = COLOR;
	vec4 c = texture(TEXTURE, UV);
	float m = texture(mask, UV).r;
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 base = paint.rgb * clamp(lum / ref, 0.0, 1.6);
	float hl = clamp((lum - 0.8) / 0.2, 0.0, 1.0);
	vec3 painted = mix(base, vec3(1.0), hl);
	COLOR = vec4(mix(c.rgb, painted, m), c.a) * vc;
}
