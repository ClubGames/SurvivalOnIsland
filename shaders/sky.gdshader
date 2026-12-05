shader_type sky;

uniform vec3 top_color : source_color = vec3(0.23, 0.48, 0.83);
uniform vec3 horizon_color : source_color = vec3(0.72, 0.86, 0.95);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.9, 0.7);
uniform float stars = 0.0;
uniform vec3 moon_color : source_color = vec3(0.85, 0.9, 1.0);
// облака: покрытие 0..1, цвет освещённой и теневой стороны (задаются из sky.gd по времени суток)
uniform float cloud_cover = 0.45;
uniform vec3 cloud_light : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shade : source_color = vec3(0.55, 0.6, 0.68);
uniform vec2 wind = vec2(1.0, 0.35);

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += vn(p) * a;
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p;
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = clamp(d.y, -0.2, 1.0);
	vec3 col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), 0.55));
	if (d.y < 0.0) {
		col = mix(horizon_color, horizon_color * 0.6, clamp(-d.y * 4.0, 0.0, 1.0));
	}
	vec3 sd3 = normalize(sun_dir);
	float sd = max(dot(d, sd3), 0.0);
	col += sun_color * (smoothstep(0.9994, 0.9997, sd) * 3.0 + pow(sd, 10.0) * 0.25 + pow(sd, 200.0) * 0.4);
	float md = max(dot(d, -sd3), 0.0);
	col += moon_color * (smoothstep(0.9993, 0.9996, md) * 1.2 + pow(md, 60.0) * 0.08) * stars;
	// дымка у горизонта
	col = mix(col, horizon_color * 1.08, pow(1.0 - clamp(h, 0.0, 1.0), 10.0) * 0.35);
	// облака: проекция на плоскость неба, освещение — по сдвигу шума к солнцу
	if (d.y > 0.0) {
		vec2 p = d.xz / (d.y + 0.08) * 0.9 + wind * TIME * 0.0025;
		float n = fbm(p);
		float lo = 1.0 - cloud_cover;
		float cov = smoothstep(lo, lo + 0.28, n);
		if (cov > 0.001) {
			vec3 ls = sd3.y > -0.1 ? sd3 : -sd3;
			float n2 = fbm(p + normalize(ls.xz + vec2(0.0001)) * 0.12);
			float lit = clamp(0.55 + (n - n2) * 3.5, 0.0, 1.0);
			vec3 cc = mix(cloud_shade, cloud_light, lit);
			cc += sun_color * pow(sd, 6.0) * 0.6 * (1.0 - cov * 0.6);
			float fade = smoothstep(0.0, 0.16, d.y);
			col = mix(col, cc, cov * fade * 0.92);
		}
	}
	if (!AT_CUBEMAP_PASS && stars > 0.0 && d.y > 0.0) {
		vec3 g = floor(d * 260.0);
		float s = hash(g);
		float tw = 0.6 + 0.4 * sin(TIME * 2.0 + s * 50.0);
		col += vec3(step(0.9975, s) * stars * tw * smoothstep(0.0, 0.25, d.y));
	}
	COLOR = col;
}
