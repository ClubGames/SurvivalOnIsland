shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 deep_color : source_color = vec3(0.03, 0.17, 0.27);
uniform vec3 shallow_color : source_color = vec3(0.16, 0.55, 0.58);
uniform vec3 sky_color : source_color = vec3(0.6, 0.75, 0.9);
uniform float light_k = 1.0;
uniform float storm = 0.0;      // шторм (0.20): волны быстрее и круче, барашки пены, вода темнее
uniform sampler2D wave_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME;
	float sp = 1.0 + storm * 2.5;
	vec3 na = texture(wave_a, wpos.xz * 0.035 + vec2(t * 0.012, t * 0.007) * sp).rgb;
	vec3 nb = texture(wave_b, wpos.xz * 0.011 - vec2(t * 0.006, -t * 0.009) * sp).rgb;
	NORMAL_MAP = normalize(mix(na, nb, 0.5));
	NORMAL_MAP_DEPTH = 0.6 + storm * 1.6;

	float depth_raw = texture(depth_tex, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth_raw, 1.0);
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	view.xyz /= view.w;
	float water_depth = max(0.0, -view.z + VERTEX.z);

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float dk = clamp(water_depth / 7.0, 0.0, 1.0);
	vec3 col = mix(shallow_color, deep_color, dk);
	col = mix(col, sky_color, fres * 0.55);
	float foam_n = texture(wave_a, wpos.xz * 0.12 + vec2(t * 0.03, 0.0)).r;
	float foam = (1.0 - smoothstep(0.0, 0.7 + foam_n * 0.6, water_depth)) * (0.6 + 0.4 * sin(t * 1.5 + wpos.x * 0.3 + wpos.z * 0.2));
	col = mix(col, vec3(0.92, 0.96, 1.0), clamp(foam, 0.0, 1.0) * 0.8);
	// барашки на гребнях в шторм
	float caps = smoothstep(0.62, 0.8, texture(wave_b, wpos.xz * 0.05 + vec2(t * 0.05, t * 0.03)).r) * storm;
	col = mix(col * (1.0 - storm * 0.35), vec3(0.9, 0.93, 0.95), caps * 0.7);
	ALBEDO = col * light_k;
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	ALPHA = clamp(0.62 + dk * 0.33 + fres * 0.2 + foam * 0.3, 0.0, 0.97);
	// 0.31: поверхность снизу, из-под воды — светлое колышущееся «зеркало» с бликами солнца
	if (!FRONT_FACING) {
		float ripple = texture(wave_a, wpos.xz * 0.08 + vec2(t * 0.04, t * 0.03)).r;
		ALBEDO = mix(shallow_color * 1.4, sky_color, 0.35 + ripple * 0.25) * light_k;
		NORMAL_MAP_DEPTH = 1.2;
		ALPHA = 0.55 + ripple * 0.2;
	}
}
