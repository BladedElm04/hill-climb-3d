shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D dirt_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D ground_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D ground_roughness : repeat_enable, filter_linear_mipmap;
uniform float trail_width = 6.0;
uniform float texture_scale = 0.28;
uniform float normal_strength = 0.88;

void fragment() {
	// UVs are world-space metres, not per-segment 0..1 coordinates.
	vec2 detail_uv = UV * texture_scale;
	vec3 dirt_color = texture(dirt_albedo, detail_uv).rgb;
	vec3 grass_color = texture(grass_albedo, detail_uv).rgb;

	// Break up the trail boundary with low-frequency material noise instead
	// of repeating sine-wave edges.
	float edge_noise = texture(grass_albedo, UV * 0.055).g;
	float edge_variation = (edge_noise - 0.34) * 1.65;
	float broad_wobble = sin(UV.x * 0.17 + 0.7) * 0.12
		+ sin(UV.x * 0.061 + 2.1) * 0.10;
	float half_trail = trail_width * 0.5 + edge_variation + broad_wobble;
	float lateral_distance = abs(UV.y);
	float road_mask = 1.0 - smoothstep(half_trail - 0.28, half_trail + 0.48, lateral_distance);

	// Worn soil and sparse grass soften the boundary without painting a hard stripe.
	float shoulder_mask = smoothstep(half_trail - 0.30, half_trail + 0.62, lateral_distance);
	shoulder_mask *= 1.0 - smoothstep(half_trail + 0.62, half_trail + 1.55, lateral_distance);
	vec3 worn_soil = mix(dirt_color * 0.78, grass_color, shoulder_mask * 0.72);
	ALBEDO = mix(grass_color, dirt_color, road_mask);
	ALBEDO = mix(ALBEDO, worn_soil, shoulder_mask * 0.30);

	// Two subtle compacted wheel paths, kept inside the dirt trail.
	float left_rut = exp(-pow((UV.y - 0.70) / 0.19, 2.0));
	float right_rut = exp(-pow((UV.y + 0.70) / 0.19, 2.0));
	float wheel_ruts = (left_rut + right_rut) * road_mask;
	ALBEDO *= mix(vec3(1.0), vec3(0.84, 0.81, 0.74), wheel_ruts * 0.24);

	vec3 sampled_normal = texture(ground_normal, detail_uv).rgb;
	NORMAL_MAP = sampled_normal;
	NORMAL_MAP_DEPTH = normal_strength * mix(0.72, 1.0, road_mask);

	float surface_roughness = texture(ground_roughness, detail_uv).r;
	ROUGHNESS = mix(surface_roughness, 0.84, clamp(wheel_ruts * 0.22, 0.0, 0.35));
}
