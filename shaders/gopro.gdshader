shader_type canvas_item;
// Камера на каске: широкий угол, бочка, тёмные углы, лёгкая резкость.
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float k = 0.0;
uniform float hurt = 0.0;
void fragment() {
	vec2 c = SCREEN_UV - 0.5;
	float asp = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 q = c * vec2(asp, 1.0);
	float r2 = dot(q, q);
	vec2 uv = 0.5 + c * (1.0 + k * (0.30 * r2 - 0.20));
	vec3 col = texture(screen, uv).rgb;
	vec3 bl = (texture(screen, uv + SCREEN_PIXEL_SIZE * vec2(1.5, 0.0)).rgb + texture(screen, uv - SCREEN_PIXEL_SIZE * vec2(0.0, 1.5)).rgb) * 0.5;
	col += (col - bl) * 0.35 * k;
	col = mix(col, (col - 0.5) * 1.08 + 0.5, k);
	col *= 1.0 - k * smoothstep(0.25, 1.1, r2) * 0.55;
	float g = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, vec3(g * 0.9, g * 0.35, g * 0.3), hurt * smoothstep(0.05, 0.7, r2));
	col = mix(col, vec3(g), hurt * 0.35);
	COLOR = vec4(col, 1.0);
}
