shader_type canvas_item;
// Очки изнутри: две линзы в чёрном пенном наличнике. k: 0 надеты плотно, 1 темно.
uniform float k = 0.0;
uniform float slide = 0.0;
uniform float asp = 1.6;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(asp, 1.0);
	p.y += slide;
	float s = mix(1.75, 0.02, k);
	vec2 q = vec2(abs(p.x) - 0.30 * s, p.y * 1.05);
	float e = length(q) - 0.48 * s;
	float bridge = max(abs(p.x) - 0.34 * s, abs(p.y + 0.06 * s) - 0.30 * s);
	float d = min(e, bridge);
	float a = smoothstep(-0.03 - 0.05 * k, 0.015, d);
	// край линзы чуть светится
	float rim = smoothstep(0.03, 0.0, abs(d)) * 0.10 * (1.0 - k);
	float foam = fract(sin(dot(floor(UV * vec2(420.0, 260.0)), vec2(12.9, 78.2))) * 43758.5) * 0.018;
	COLOR = vec4(vec3(0.012 + foam + rim), a);
}
