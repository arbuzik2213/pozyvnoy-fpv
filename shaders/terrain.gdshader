shader_type spatial;
// Земля: поля разных культур, трава, грязь, колеи, дороги, воронки по карте смешивания.
uniform sampler2D grass_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mixmap : filter_linear, repeat_disable;   // r дорога, g грязь, b пашня, a выгоревшее
uniform float world_size = 2048.0;
uniform float wet = 0.0;
varying vec3 wp;

float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = VERTEX; }
void fragment() {
	vec2 p = wp.xz;
	vec4 m = texture(mixmap, p / world_size + 0.5);
	float n1 = vn(p * 0.021);
	float n2 = vn(p * 0.13 + 7.0);
	// два масштаба, чтобы не было видно повторов
	vec3 g = mix(texture(grass_a, p * 0.22).rgb, texture(grass_a, p.yx * 0.031).rgb, 0.45);
	vec3 d = mix(texture(dirt_a, p * 0.25).rgb, texture(dirt_a, p.yx * 0.037).rgb, 0.4);
	vec3 s = mix(texture(soil_a, p * 0.2).rgb, texture(soil_a, p.yx * 0.029).rgb, 0.4);
	g *= mix(vec3(0.50, 0.58, 0.40), vec3(0.74, 0.74, 0.52), n1);
	g = mix(g, g * vec3(1.12, 1.0, 0.82), smoothstep(0.55, 0.8, n2 * 0.5 + n1 * 0.5));
	float gl = dot(g, vec3(0.3, 0.55, 0.15));
	g = mix(g, gl * mix(vec3(0.66, 0.92, 0.36), vec3(1.0, 0.98, 0.52), smoothstep(0.3, 0.8, n1)), 0.72) * 0.92;
	d = mix(vec3(dot(d, vec3(0.33))), d, 0.7);
	// борозды пашни
	float fur = sin((p.x * 0.8 + p.y * 0.6) * 5.2 + n2 * 1.5);
	float far = smoothstep(220.0, 40.0, length(VERTEX));
	s *= 0.62 + 0.14 * fur * far;
	float gm = smoothstep(0.35, 0.65, m.g + (n2 - 0.5) * 0.7);
	float bm = smoothstep(0.4, 0.6, m.b + (n2 - 0.5) * 0.08);
	vec3 col = mix(g, s, bm);
	col = mix(col, d * 0.85, gm);
	float rm = smoothstep(0.4, 0.6, m.r + (n2 - 0.5) * 0.18);
	col = mix(col, texture(road_a, p * 0.2).rgb * (0.85 + 0.2 * n2), rm);
	float burn = smoothstep(0.3, 0.8, m.a + (n2 - 0.5) * 0.4);
	col *= mix(1.0, 0.28, burn);
	float puddle = wet * smoothstep(0.62, 0.75, n2 * 0.6 + n1 * 0.4) * clamp(gm + rm, 0.0, 1.0);
	col *= mix(1.0, 0.72, wet);
	ALBEDO = mix(col, col * 0.5, puddle);
	NORMAL_MAP = mix(texture(grass_n, p * 0.22).rgb, texture(dirt_n, p * 0.25).rgb, max(gm, bm));
	NORMAL_MAP = mix(NORMAL_MAP, vec3(0.5, 0.5, 1.0), puddle);
	NORMAL_MAP_DEPTH = 1.1 * far;
	ROUGHNESS = mix(mix(0.96, 0.6, wet * 0.6), 0.06, puddle);
	SPECULAR = 0.25;
}
