shader_type spatial;
// Земля: поля разных культур, трава, грязь, колеи, дороги, воронки по карте смешивания.
uniform sampler2D grass_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dry_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mixmap : filter_linear, repeat_disable;   // r дорога, g грязь, b пашня, a выгоревшее
uniform float world_size = 2048.0;
uniform float wet = 0.0;
uniform float snow = 0.0;
uniform float dry = 0.0;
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
	float far_d = length(VERTEX);
	float gm = smoothstep(0.35, 0.65, m.g + (n2 - 0.5) * 0.7);
	float bm = smoothstep(0.4, 0.6, m.b + (n2 - 0.5) * 0.08);
	float rm = smoothstep(0.4, 0.6, m.r + (n2 - 0.5) * 0.18);
	// текстуры берутся только там, где они видны
	vec2 gx = dFdx(p); vec2 gy = dFdy(p);
	vec3 g = vec3(0.3); vec3 d = vec3(0.3); vec3 s = vec3(0.3);
	if (bm < 0.99) { g = mix(textureGrad(grass_a, p * 0.22, gx * 0.22, gy * 0.22).rgb, textureGrad(grass_a, p.yx * 0.031, gx.yx * 0.031, gy.yx * 0.031).rgb, 0.45); }
	if (gm > 0.01) { d = textureGrad(dirt_a, p * 0.17, gx * 0.17, gy * 0.17).rgb; }
	if (bm > 0.01) { s = textureGrad(soil_a, p * 0.13, gx * 0.13, gy * 0.13).rgb; }
	float gl = dot(g, vec3(0.3, 0.55, 0.15));
	// живая трава: от тёмной сочной до подсохшей, крупные и мелкие пятна
	float n3 = vn(p * 0.006 + 31.0);
	float n4 = vn(p * 0.9);
	vec3 tone = mix(vec3(0.46, 0.66, 0.24), vec3(0.78, 0.74, 0.40), smoothstep(0.35, 0.9, n1 * 0.55 + n3 * 0.45));
	gl = mix(gl, gl * gl * 2.4, 0.55);
	g = mix(g * 0.8, gl * tone * 1.35, 0.78) * (0.80 + 0.26 * n4) * (0.86 + 0.24 * n2);
	d = mix(vec3(dot(d, vec3(0.33))), d, 0.7);
	// борозды пашни
	float fur = sin((p.x * 0.8 + p.y * 0.6) * 5.2 + n2 * 1.5);
	float far = smoothstep(90.0, 12.0, length(VERTEX));
	s *= (0.56 + 0.13 * fur * far) * (0.88 + 0.22 * n2);
	// у каждого поля своя культура: зелень, спелая пшеница, стерня, чёрный пар
	vec2 fq = p - vec2(40.0, -20.0);
	fq = vec2(fq.x * 0.97590 + fq.y * 0.21823, -fq.x * 0.21823 + fq.y * 0.97590);
	vec2 fc = round(fq / vec2(250.0, 230.0));
	vec2 fl = abs(fq - fc * vec2(250.0, 230.0));
	float in_f = (1.0 - smoothstep(107.0, 112.0, fl.x + (n2 - 0.5) * 5.0)) * (1.0 - smoothstep(97.0, 102.0, fl.y + (n2 - 0.5) * 5.0)) * (1.0 - smoothstep(0.1, 0.22, m.g));
	float fh = hash(fc + 17.0);
	// вблизи земля не мыльная: мелкая фактура поверх
	float dk = smoothstep(26.0, 4.0, far_d);
	if (dk > 0.0) { float fd = vn(p * 9.0) * 0.6 + vn(p * 27.0) * 0.4; s *= mix(1.0, 0.72 + 0.56 * fd, dk); g *= mix(1.0, 0.80 + 0.40 * fd, dk); d *= mix(1.0, 0.78 + 0.44 * fd, dk); }
	float row = sin((fh > 0.5 ? fq.x : fq.y) * 2.6) * smoothstep(140.0, 25.0, far_d);
	vec3 crop = fh < 0.34 ? vec3(0.62, 0.84, 0.50) : fh < 0.62 ? vec3(1.30, 1.06, 0.56) : fh < 0.8 ? vec3(0.96, 0.98, 0.76) : vec3(0.82, 1.0, 0.70);
	g *= mix(vec3(1.0), crop * (1.0 + 0.08 * row), in_f);
	s *= mix(0.82, 1.22, hash(fc + 5.0));
	vec3 col = mix(g, s, bm);
	col = mix(col, d * 0.85, gm);
	if (rm > 0.01) { col = mix(col, textureGrad(road_a, p * 0.2, gx * 0.2, gy * 0.2).rgb * (1.15 + 0.55 * n2) * (0.92 + 0.16 * n4), rm); }
	// засохшая трава вперемешку с зелёной: настоящая текстура вместо заливки
	float dm = clamp(smoothstep(0.52, 0.85, n1 * 0.6 + n4 * 0.4) * 0.55 + dry * 0.6, 0.0, 0.9) * (1.0 - bm) * (1.0 - gm) * (1.0 - rm) * (1.0 - in_f * 0.7);
	if (dm > 0.02) { col = mix(col, textureGrad(dry_a, p * 0.19, gx * 0.19, gy * 0.19).rgb * vec3(0.50, 0.50, 0.40), dm); }
	float burn = smoothstep(0.3, 0.8, m.a + (n2 - 0.5) * 0.4);
	col *= mix(1.0, 0.28, burn);
	col = mix(col, dot(col, vec3(0.3, 0.55, 0.15)) * vec3(1.25, 1.05, 0.68), dry * (1.0 - rm) * 0.75);
	float sn = snow * clamp(1.0 - rm * (0.55 + 0.45 * n2) - gm * 0.45 - burn * 0.8, 0.0, 1.0) * (0.82 + 0.18 * n1);
	col = mix(col, vec3(0.44, 0.47, 0.52) * (0.90 + 0.12 * n2), sn);
	float puddle = wet * smoothstep(0.62, 0.75, n2 * 0.6 + n1 * 0.4) * clamp(gm + rm, 0.0, 1.0);
	col *= mix(1.0, 0.72, wet);
	// тени облаков медленно идут по земле
	float cl = smoothstep(0.48, 0.72, vn(p * 0.0042 + vec2(TIME * 0.018, TIME * 0.011)) * 0.65 + vn(p * 0.013 + vec2(TIME * 0.03, 0.0)) * 0.35);
	col *= 1.0 - 0.26 * cl * (1.0 - wet);
	ALBEDO = mix(col, col * 0.5, puddle);
	if (far_d < 60.0) {
		NORMAL_MAP = mix(textureGrad(grass_n, p * 0.22, gx * 0.22, gy * 0.22).rgb, vec3(0.5, 0.5, 1.0), max(puddle, max(bm, far_d / 60.0)));
		if (rm > 0.4 && far_d < 40.0) { NORMAL_MAP = mix(NORMAL_MAP, textureGrad(road_n, p * 0.2, gx * 0.2, gy * 0.2).rgb, rm); }
	} else {
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	}
	ROUGHNESS = mix(mix(0.96, 0.6, wet * 0.6), 0.06, puddle);
	SPECULAR = 0.25;
}
