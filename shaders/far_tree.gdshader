shader_type spatial;
// Дальнее дерево: вблизи прячется, уступая место настоящей модели.
render_mode cull_disabled, specular_disabled, diffuse_lambert;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float near_d = 120.0;
uniform float snow = 0.0;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	if (distance(o.xz, CAMERA_POSITION_WORLD.xz) < near_d) { VERTEX = vec3(0.0, -60.0, 0.0); }
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = mix(c.rgb * vec3(0.82, 0.84, 0.74), vec3(0.72, 0.75, 0.80), snow * 0.45);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 1.0;
}
