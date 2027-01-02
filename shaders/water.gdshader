shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 deep_water_color : source_color = vec4(0.025, 0.16, 0.22, 1.0);
uniform vec4 shallow_water_color : source_color = vec4(0.10, 0.34, 0.40, 1.0);
uniform float wave_scale = 18.0;
uniform float wave_speed = 1.25;
uniform float wave_strength = 0.16;
uniform float opacity = 0.84;

void fragment() {
	float wave_a = sin(UV.x * wave_scale + UV.y * 4.0 + TIME * wave_speed);
	float wave_b = sin(UV.y * wave_scale * 0.72 - UV.x * 3.0 - TIME * wave_speed * 0.78);
	float wave_c = sin((UV.x + UV.y) * wave_scale * 0.48 + TIME * wave_speed * 0.52);
	float waves = wave_a * 0.48 + wave_b * 0.34 + wave_c * 0.18;

	float shallow = clamp(0.48 + waves * 0.16, 0.0, 1.0);
	ALBEDO = mix(deep_water_color.rgb, shallow_water_color.rgb, shallow);
	ROUGHNESS = 0.18;
	METALLIC = 0.02;
	SPECULAR = 0.82;
	ALPHA = opacity * COLOR.a;

	// Small animated surface-normal variation creates moving highlights.
	vec3 wave_normal = vec3(
		-cos(UV.x * wave_scale + UV.y * 4.0 + TIME * wave_speed) * wave_strength,
		-cos(UV.y * wave_scale * 0.72 - UV.x * 3.0 - TIME * wave_speed * 0.78) * wave_strength,
		1.0
	);
	NORMAL_MAP = normalize(wave_normal * 0.5 + vec3(0.5, 0.5, 0.5));
	NORMAL_MAP_DEPTH = wave_strength;
}
