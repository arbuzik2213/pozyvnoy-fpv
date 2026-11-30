shader_type spatial;
// Трава и кусты: верхушки качает ветер, свет мягкий, как сквозь листья.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float snow = 0.0;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = clamp(VERTEX.y, 0.0, 1.6);
	VERTEX.x += (sin(TIME * 1.7 + w.x * 0.35 + w.z * 0.2) + 0.4 * sin(TIME * 4.1 + w.z)) * 0.05 * k;
	VERTEX.z += sin(TIME * 1.3 + w.z * 0.3) * 0.035 * k;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.6));
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = mix(c.rgb * tint.rgb, vec3(0.75, 0.78, 0.82), snow * 0.5);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 1.0;
	BACKLIGHT = c.rgb * 0.25;
}
