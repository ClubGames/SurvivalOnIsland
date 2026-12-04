shader_type sky;

uniform vec3 top_color : source_color = vec3(0.23, 0.48, 0.83);
uniform vec3 horizon_color : source_color = vec3(0.72, 0.86, 0.95);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.9, 0.7);
uniform float stars = 0.0;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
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
	col += vec3(0.85, 0.9, 1.0) * (smoothstep(0.9993, 0.9996, md) * 1.2 + pow(md, 60.0) * 0.08) * stars;
	if (stars > 0.0 && d.y > 0.0) {
		vec3 g = floor(d * 260.0);
		float s = hash(g);
		float tw = 0.6 + 0.4 * sin(TIME * 2.0 + s * 50.0);
		col += vec3(step(0.9975, s) * stars * tw * smoothstep(0.0, 0.25, d.y));
	}
	COLOR = col;
}
