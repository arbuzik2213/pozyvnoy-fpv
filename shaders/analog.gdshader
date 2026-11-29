shader_type canvas_item;
// Аналоговая видеолиния: бочка объектива, сведение цвета, снег, срыв строк,
// разноцветная каша и залипающие блоки при слабом сигнале.
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float loss = 0.0;
uniform float drops = 0.0;
uniform float recon = 0.0;
uniform float jam = 0.0;

float h1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float h2(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 37.0); }

void fragment() {
	float asp = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float fw = min(1.0, 1.5 / asp);
	vec2 f = vec2((SCREEN_UV.x - 0.5) / fw + 0.5, SCREEN_UV.y);
	float an = 1.0 - recon;
	float t = mod(TIME, 60.0);
	vec2 c = f - 0.5;
	float r2 = dot(c, c);
	c *= 1.0 + an * (0.16 * r2 - 0.085);
	vec2 q = c + 0.5;
	float line = floor(q.y * 288.0);
	float tick = floor(t * 25.0);
	float bad = clamp(loss, 0.0, 1.0);
	float band = smoothstep(0.55, 1.0, sin(q.y * 7.0 + t * 1.7 + sin(t * 0.9) * 3.0) * 0.5 + 0.5);
	float low = smoothstep(0.35, 1.0, q.y + (h1(tick) - 0.5) * 0.3);
	float zone = clamp(max(band * 0.8, low), 0.0, 1.0);
	float hit = step(1.0 - bad * bad * (0.25 + zone * 0.75), h2(vec2(line, tick)));
	q.x += (h2(vec2(line + 11.0, tick + 3.0)) - 0.5) * 0.14 * hit * an;
	q.x += (h1(line * 0.05 + tick) - 0.5) * 0.003 * an * (0.3 + bad);
	q.y = clamp(q.y, 0.001, 0.999);
	q.y = fract(q.y + step(0.93, bad) * step(0.6, h1(tick * 0.13)) * h1(tick) * an);
	// залипшие блоки
	vec2 grid = vec2(26.0, 18.0);
	vec2 bc = (floor(q * grid) + 0.5) / grid;
	float b = step(1.0 - smoothstep(0.35, 1.0, bad) * 0.55 * (0.3 + zone), h2(floor(q * grid) + floor(t * 9.0) * 3.0)) * an;
	vec2 qb = mix(q, bc + (q - bc) * 0.15, b * 0.85);
	if (drops > 0.01) {
		for (int i = 0; i < 6; i++) {
			float fi = float(i);
			float life = fract(t * (0.10 + h1(fi) * 0.1) + h1(fi + 9.0));
			vec2 dp = vec2(h1(fi + 3.1), h1(fi * 2.3) + life * life * 0.25);
			float dd = length((qb - dp) * vec2(1.5, 1.0));
			qb += (dp - qb) * smoothstep(0.012 + 0.03 * h1(fi * 5.0), 0.0, dd) * 0.8 * drops * (1.0 - life);
		}
	}
	vec2 px = vec2(1.0 / 720.0, 0.0) * an;
	vec2 s = vec2((qb.x - 0.5) * fw + 0.5, qb.y);
	float ca = 0.35 + bad * 4.0;
	vec3 col = vec3(texture(screen, s + px * ca).r, texture(screen, s).g, texture(screen, s - px * ca).b);
	if (an > 0.5) {
		vec3 bl = (texture(screen, s - px * 1.6).rgb + texture(screen, s + px * 1.6).rgb) * 0.5;
		float y0 = dot(col, vec3(0.3, 0.59, 0.11));
		float yb = dot(bl, vec3(0.3, 0.59, 0.11));
		col = mix(col, bl, 0.12 + bad * 0.3) + (y0 - yb) * 0.55;
		col = mix(vec3(yb), col, 1.1);
		col = (col - 0.5) * 1.12 + 0.49;
		// холодные тени, тёплый свет: матрица FPV-камеры
		col *= mix(vec3(0.95, 0.99, 1.06), vec3(1.05, 1.01, 0.95), smoothstep(0.15, 0.8, yb));
		col = mix(col, vec3(1.0), smoothstep(0.82, 1.15, yb) * 0.35);
	}
	float n = h2(vec2(floor(q.x * 480.0) + tick * 7.0, line + tick * 13.0));
	float ns = h2(vec2(floor(q.x * 150.0) + tick, line * 1.7 + tick * 5.0));
	col += (n - 0.5) * (0.018 + bad * 0.24) * an;
	// цветная каша
	float mush = smoothstep(0.25, 0.95, bad) * zone * an;
	float m = step(1.0 - mush * 0.8, h2(vec2(floor(q.x * 24.0 + line * 0.11), floor(line / 3.0) + tick)));
	vec3 trash = vec3(ns, h1(ns * 7.0 + line), h1(ns * 3.0 + 2.0));
	trash = mix(trash, vec3(1.0, 0.15, 0.55) * ns * 1.6, 0.35);
	col = mix(col, trash + col * 0.25, m * 0.85);
	float snow = smoothstep(0.82, 1.0, bad) * an;
	col = mix(col, vec3(n * 0.8), snow * (0.35 + 0.6 * step(0.35, h1(tick * 0.7) * 0.5 + zone * 0.5)));
	// РЭБ: бегущие косые полосы
	float js = step(0.72, fract(q.y * 9.0 + q.x * 1.4 - t * 3.1));
	col = mix(col, vec3(dot(col, vec3(0.33))) + js * 0.4, jam * 0.55 * an);
	col *= 1.0 - an * 0.018 * step(0.5, fract(q.y * 288.0));
	col *= 1.0 - r2 * 0.75 * an;
	// цифра разведчика: замирание блоками
	if (recon > 0.5 && bad > 0.45) {
		vec2 bq = floor(q * vec2(40.0, 24.0)) / vec2(40.0, 24.0);
		float k = step(1.0 - (bad - 0.45) * 1.5, h2(floor(q * vec2(40.0, 24.0)) + floor(t * 6.0) * 3.0));
		col = mix(col, texture(screen, vec2((bq.x - 0.5) * fw + 0.5, bq.y)).rgb, k);
	}
	if (abs(f.x - 0.5) > 0.5 || q.x < 0.0 || q.x > 1.0) { col = vec3(0.0); }
	COLOR = vec4(col, 1.0);
}
