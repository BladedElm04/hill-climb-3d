shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform bool puddle_surface = false;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
void fragment() {
	vec2 p = UV * (puddle_surface ? 1.8 : 0.72);
	float broad = noise21(p * 1.7);
	float fine = noise21(p * 8.0 + 17.3);
	float grain = noise21(p * 24.0 - 4.1);
	if (puddle_surface) {
		float ripple = sin(UV.x * 13.0 + UV.y * 7.0) * 0.035 + sin(UV.y * 19.0 - UV.x * 4.0) * 0.025;
		ALBEDO = mix(vec3(0.13, 0.105, 0.075), vec3(0.24, 0.20, 0.14), broad * 0.45 + 0.25);
		ROUGHNESS = 0.28;
		SPECULAR = 0.72;
		ALPHA = COLOR.a * 0.72;
		NORMAL_MAP = normalize(vec3(ripple * 0.5 + 0.5, ripple * 0.25 + 0.5, 1.0));
		NORMAL_MAP_DEPTH = 0.22;
	} else {
		vec3 dark_soil = vec3(0.19, 0.105, 0.055);
		vec3 wet_soil = vec3(0.31, 0.19, 0.105);
		vec3 dry_soil = vec3(0.43, 0.29, 0.17);
		float variation = broad * 0.58 + fine * 0.27 + grain * 0.15;
		ALBEDO = mix(dark_soil, wet_soil, clamp(variation * 0.82, 0.0, 1.0));
		ALBEDO = mix(ALBEDO, dry_soil, smoothstep(0.68, 0.96, variation) * 0.32);
		ROUGHNESS = mix(0.94, 0.76, broad * 0.34);
		SPECULAR = 0.22;
		ALPHA = COLOR.a * 0.96;
	}
}
