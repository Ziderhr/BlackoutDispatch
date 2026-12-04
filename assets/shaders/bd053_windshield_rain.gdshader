shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform float rain_intensity : hint_range(0.0, 2.0) = 1.15;
uniform float wiper_speed : hint_range(0.0, 4.0) = 1.65;
uniform vec4 glass_tint : source_color = vec4(0.14, 0.22, 0.26, 0.22);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec3 drop_layer(vec2 uv, float t, float scale) {
	vec2 st = uv * vec2(scale, scale * 0.42);
	float id_x = floor(st.x);
	float col_shift = hash21(vec2(id_x, 3.1)) * 6.28;
	st.y += t * (0.45 + 0.35 * hash21(vec2(id_x, 9.7))) + col_shift;
	vec2 cell = floor(st);
	vec2 f = fract(st) - 0.5;
	float rnd = hash21(cell);
	f.x += sin(st.y * 2.2 + rnd * 6.28) * 0.14;
	float w_y = clamp((f.y + 0.45) * 0.9, 0.0, 1.0);
	float drop_d = length(vec2(f.x, f.y * 1.45 + 0.10));
	float drop = (1.0 - smoothstep(0.03, 0.14, drop_d)) * step(0.42, rnd);
	float trail = (1.0 - smoothstep(0.015, 0.08, abs(f.x))) * (1.0 - smoothstep(-0.42, 0.42, f.y)) * step(0.48, rnd) * 0.45;
	float m = max(drop, trail * w_y);
	vec2 nrm = vec2(f.x, f.y) * drop * 2.2;
	return vec3(nrm, m);
}

void fragment() {
	float t = TIME * 1.15;
	vec3 d1 = drop_layer(UV, t, 24.0);
	vec3 d2 = drop_layer(UV + vec2(0.37, 0.19), t * 0.82, 36.0);
	vec3 d = (d1 + d2 * 0.72) * rain_intensity;

	// Efecto sutil de barrido de escobilla en zona inferior del parabrisas
	float sweep_ang = sin(TIME * wiper_speed) * 0.85;
	vec2 p_l = UV - vec2(0.30, 0.05);
	vec2 p_r = UV - vec2(0.74, 0.05);
	float ang_l = atan(p_l.x, p_l.y);
	float ang_r = atan(p_r.x, p_r.y);
	float wiped = (1.0 - smoothstep(0.0, 0.08, abs(ang_l - sweep_ang))) * step(length(p_l), 0.72)
		+ (1.0 - smoothstep(0.0, 0.08, abs(ang_r - sweep_ang))) * step(length(p_r), 0.72);
	float wet_mask = clamp(d.z * (1.0 - 0.65 * clamp(wiped, 0.0, 1.0)), 0.0, 1.0);

	ALBEDO = mix(glass_tint.rgb, vec3(0.36, 0.46, 0.54), wet_mask * 0.34);
	ALPHA = clamp(glass_tint.a + wet_mask * 0.16, 0.10, 0.38);
	ROUGHNESS = mix(0.26, 0.04, wet_mask);
	METALLIC = 0.08;
	SPECULAR = 0.85;
	NORMAL_MAP = vec3(0.5 + d.x * 0.25, 0.5 + d.y * 0.25, 1.0);
}
