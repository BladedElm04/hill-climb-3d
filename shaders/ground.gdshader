shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D dirt_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D ground_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float trail_width = 7.2;
uniform float texture_scale = 0.48;
uniform float normal_strength = 0.7;

void fragment() {
	vec2 detail_uv = UV * texture_scale;
	vec3 dirt_color = texture(dirt_albedo, detail_uv).rgb;
	vec3 grass_color = texture(grass_albedo, detail_uv).rgb;

	float edge_wobble = sin(UV.x * 1.7 + sin(UV.x * 0.37) * 1.9) * 0.18;
	edge_wobble += sin(UV.x * 4.3 + 0.8) * 0.07;
	float half_trail = trail_width * 0.5 + edge_wobble;
	float road_mask = 1.0 - smoothstep(half_trail - 0.16, half_trail + 0.62, abs(UV.y));

	float shoulder_wear = 1.0 - smoothstep(0.55, 1.45, abs(abs(UV.y) - half_trail));
	vec3 worn_soil = mix(grass_color, dirt_color * 0.86, 0.62);
	ALBEDO = mix(grass_color, dirt_color, road_mask);
	ALBEDO = mix(ALBEDO, worn_soil, shoulder_wear * 0.22);

	float broad_rut = exp(-pow((UV.y - 0.68) / 0.26, 2.0));
	broad_rut += exp(-pow((UV.y + 0.68) / 0.26, 2.0));
	broad_rut *= road_mask;
	ALBEDO *= mix(vec3(1.0), vec3(0.83, 0.80, 0.73), broad_rut * 0.44);

	float soil_fleck = sin(detail_uv.x * 91.0 + sin(detail_uv.y * 57.0) * 2.4);
	soil_fleck += sin(detail_uv.y * 73.0 - detail_uv.x * 29.0) * 0.45;
	soil_fleck = smoothstep(0.48, 1.22, soil_fleck);
	ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.72, 0.68, 0.60), soil_fleck * road_mask * 0.10);
	ROUGHNESS = 0.96;

	vec3 detail_normal = texture(ground_normal, detail_uv).rgb * 2.0 - 1.0;
	float left_rut = exp(-pow((UV.y - 0.72) / 0.075, 2.0));
	float right_rut = exp(-pow((UV.y + 0.72) / 0.075, 2.0));
	float rut_height = -0.012 * (left_rut + right_rut) * road_mask;
	float rut_slope = dFdy(rut_height) / max(abs(dFdy(UV.y)), 0.0001);
	vec3 rut_normal = normalize(vec3(0.0, -rut_slope, 1.0));
	vec3 combined_normal = normalize(vec3(detail_normal.xy + rut_normal.xy * road_mask, detail_normal.z * rut_normal.z));
	NORMAL_MAP = combined_normal * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = mix(ROUGHNESS, 0.88, broad_rut * 0.28);
}
