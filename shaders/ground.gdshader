shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D dirt_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D dirt_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D dirt_roughness : repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_roughness : repeat_enable, filter_linear_mipmap;
uniform float trail_width = 6.0;
uniform float texture_scale = 0.28;
uniform float normal_strength = 0.82;

void fragment() {
	// World-space UVs keep the material continuous between generated segments.
	vec2 detail_uv = UV * texture_scale;
	vec3 dirt_color = texture(dirt_albedo, detail_uv).rgb;
	vec3 grass_color = texture(grass_albedo, detail_uv).rgb;

	// Use the grass albedo at a larger scale to break up the trail edge.
	float edge_noise = texture(grass_albedo, UV * 0.055).g;
	float edge_variation = (edge_noise - 0.34) * 1.65;
	float broad_wobble = sin(UV.x * 0.17 + 0.7) * 0.12
		+ sin(UV.x * 0.061 + 2.1) * 0.10;
	float half_trail = trail_width * 0.5 + edge_variation + broad_wobble;
	float lateral_distance = abs(UV.y);
	float road_mask = 1.0 - smoothstep(half_trail - 0.28, half_trail + 0.48, lateral_distance);

	// Blend worn soil into the grass shoulder instead of creating a hard stripe.
	float shoulder_mask = smoothstep(half_trail - 0.30, half_trail + 0.62, lateral_distance);
	shoulder_mask *= 1.0 - smoothstep(half_trail + 0.62, half_trail + 1.55, lateral_distance);
	vec3 worn_soil = mix(dirt_color * 0.78, grass_color, shoulder_mask * 0.72);
	ALBEDO = mix(grass_color, dirt_color, road_mask);
	ALBEDO = mix(ALBEDO, worn_soil, shoulder_mask * 0.30);

	// Keep the existing subtle wheel wear, without adding geometric ruts.
	float left_rut = exp(-pow((UV.y - 0.70) / 0.19, 2.0));
	float right_rut = exp(-pow((UV.y + 0.70) / 0.19, 2.0));
	float wheel_ruts = (left_rut + right_rut) * road_mask;
	ALBEDO *= mix(vec3(1.0), vec3(0.84, 0.81, 0.74), wheel_ruts * 0.24);

	vec3 dirt_n = texture(dirt_normal, detail_uv).rgb;
	vec3 grass_n = texture(grass_normal, detail_uv).rgb;
	vec3 blended_normal = mix(grass_n, dirt_n, road_mask);
	blended_normal = mix(blended_normal, grass_n, shoulder_mask * 0.25);
	NORMAL_MAP = blended_normal;
	NORMAL_MAP_DEPTH = normal_strength * mix(0.82, 1.0, road_mask);

	float dirt_rough = texture(dirt_roughness, detail_uv).r;
	float grass_rough = texture(grass_roughness, detail_uv).r;
	float surface_roughness = mix(grass_rough, dirt_rough, road_mask);
	ROUGHNESS = mix(surface_roughness, 0.84, clamp(wheel_ruts * 0.22, 0.0, 0.35));
}
