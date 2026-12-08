shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Рельеф: цвет биома (джунгли, лес, равнины, горы, пустыня, снега, пляж) — из вершинных цветов, фактура и оттенки — из текстур (трава / песок / скала).
// Текстура делится на свой средний цвет, поэтому оттенок местности задаёт вершина, а текстура даёт детали.
// Повторяемость разбивается вторым поворотным слоем той же текстуры, смешанным по шуму.
uniform sampler2D tex_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_grass : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_sand : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_rock : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// снег (0.21): доля — в UV.x вершины
uniform sampler2D tex_snow : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_snow : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 mean_snow = vec3(0.8, 0.83, 0.88);
// средние цвета текстур (линейные), задаются из terrain.gd
uniform vec3 mean_grass = vec3(0.12, 0.24, 0.05);
uniform vec3 mean_sand = vec3(0.67, 0.54, 0.28);
uniform vec3 mean_rock = vec3(0.19, 0.18, 0.17);
// сила текстурных деталей (0 — только вершинные цвета)
uniform float detail_k = 0.6;
uniform float normal_k = 1.0;

varying vec3 wpos;
varying vec3 wnrm;
varying float snow_v;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec2 rot_uv(vec2 uv) { return vec2(uv.x * 0.8 - uv.y * 0.6, uv.x * 0.6 + uv.y * 0.8) * 0.71 + vec2(0.37, 0.61); }

vec3 sample2(sampler2D t, vec2 uv, float m) {
	return mix(texture(t, uv).rgb, texture(t, rot_uv(uv)).rgb, m);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	snow_v = UV.x;
}

void fragment() {
	float m = smoothstep(0.3, 0.7, vnoise(wpos.xz * 0.045) * 0.7 + vnoise(wpos.xz * 0.17) * 0.3);
	vec2 uv_g = wpos.xz * 0.21;
	vec2 uv_s = wpos.xz * 0.24;
	vec3 grass = sample2(tex_grass, uv_g, m) / mean_grass;
	vec3 sand = sample2(tex_sand, uv_s, m) / mean_sand;
	vec3 bw = pow(abs(wnrm), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	vec3 rock = (texture(tex_rock, wpos.zy * 0.14).rgb * bw.x + sample2(tex_rock, wpos.xz * 0.14, m) * bw.y + texture(tex_rock, wpos.xy * 0.14).rgb * bw.z) / mean_rock;
	float slope = 1.0 - wnrm.y;
	// граница песка рваная, а не ровная линия по высоте
	float edge = (vnoise(wpos.xz * 0.35) - 0.5) * 0.7;
	// пустыня и снега — песчаная фактура везде (альфа вершины: 0 — песок/снег, 1 — трава)
	float sand_w = max(1.0 - smoothstep(1.7, 2.7, wpos.y + edge), 1.0 - COLOR.a);
	float rock_w = smoothstep(0.2, 0.36, slope + edge * 0.08) * step(1.0, wpos.y);
	float snow_w = clamp(snow_v, 0.0, 1.0);
	vec3 snow = sample2(tex_snow, wpos.xz * 0.12, m) / mean_snow;
	vec3 detail = mix(mix(mix(grass, sand, sand_w), snow, snow_w), rock, rock_w);
	// цветовые скачки текстуры приглушаем: оттенок задаёт биом, текстура — в основном светотень
	float dl = dot(detail, vec3(0.299, 0.587, 0.114));
	detail = mix(vec3(dl), detail, 0.45);
	// вершинные цвета заданы в sRGB — переводим в линейное пространство
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	vec3 alb = base * mix(vec3(1.0), clamp(detail, vec3(0.45), vec3(1.6)), detail_k);
	// мокрый песок у воды темнее и глаже
	float wet = (1.0 - smoothstep(0.15, 0.7, wpos.y)) * sand_w * (1.0 - snow_w);
	alb *= mix(1.0, 0.62, wet);
	ALBEDO = clamp(alb, vec3(0.0), vec3(1.0));
	float lum = dot(detail, vec3(0.299, 0.587, 0.114));
	ROUGHNESS = clamp(mix(0.93, 0.35, wet) - (lum - 1.0) * 0.08 * (1.0 - wet), 0.25, 1.0);
	SPECULAR = mix(0.35, 0.5, wet);
	vec3 n_g = mix(texture(nrm_grass, uv_g).rgb, texture(nrm_grass, rot_uv(uv_g)).rgb, m);
	vec3 n_s = texture(nrm_sand, uv_s).rgb;
	vec3 n_r = texture(nrm_rock, wpos.xz * 0.14 + wpos.y * 0.07).rgb;
	vec3 n_sn = texture(nrm_snow, wpos.xz * 0.12).rgb;
	vec3 nm = mix(mix(mix(n_g, n_s, sand_w), n_sn, snow_w), n_r, rock_w);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), nm, normal_k * (1.0 - wet * 0.7));
}
