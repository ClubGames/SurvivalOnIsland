shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform vec3 base_color : source_color = vec3(0.2, 0.34, 0.1);
uniform vec3 tip_color : source_color = vec3(0.5, 0.68, 0.26);

void vertex() {
	float k = UV.y;
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float w = sin(TIME * 1.7 + wp.x * 0.35 + wp.z * 0.21) * 0.12 + sin(TIME * 3.1 + wp.x * 1.3) * 0.04;
	VERTEX.x += w * k;
	VERTEX.z += w * 0.6 * k;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = mix(base_color, tip_color, UV.y) * (0.85 + 0.3 * COLOR.r);
	ROUGHNESS = 1.0;
}
