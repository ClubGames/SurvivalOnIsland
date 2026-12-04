shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_rock : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = wpos.xz * 0.16;
	float g = luma(texture(tex_grass, uv).rgb) * 0.6 + luma(texture(tex_grass, uv * 0.19).rgb) * 0.4;
	float s = luma(texture(tex_sand, uv * 1.3).rgb);
	vec3 bw = pow(abs(wnrm), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	float r = luma(texture(tex_rock, wpos.zy * 0.12).rgb) * bw.x + luma(texture(tex_rock, wpos.xz * 0.12).rgb) * bw.y + luma(texture(tex_rock, wpos.xy * 0.12).rgb) * bw.z;
	float slope = 1.0 - wnrm.y;
	float sand_w = 1.0 - smoothstep(1.8, 2.8, wpos.y);
	float rock_w = smoothstep(0.2, 0.38, slope) * step(1.0, wpos.y);
	float detail = mix(mix(g / 0.42, s / 0.72, sand_w), r / 0.42, rock_w);
	// вершинные цвета заданы в sRGB — переводим в линейное пространство
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = base * clamp(0.6 + detail * 0.4, 0.5, 1.25);
	ROUGHNESS = mix(0.95, 0.75, sand_w * step(wpos.y, 0.3));
	if (rock_w > 0.01) {
		NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(nrm_rock, wpos.xz * 0.12 + wpos.y * 0.07).rgb, rock_w);
	}
}
