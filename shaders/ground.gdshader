shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D dirt_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D ground_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float trail_width = 6.0;
uniform float texture_scale = 0.48;
uniform float normal_strength = 0.7;

void fragment() {
	vec2 detail_uv = UV * texture_scale;
	vec3 dirt_color = texture(dirt_albedo, detail_uv).rgb;
	vec3 grass_color = texture(grass_albedo, detail_uv).rgb;

	float edge_wobble = sin(UV.x * 0.21 + 0.4) * 0.26;
	edge_wobble += sin(UV.x * 0.073 + 1.8) * 0.18;
	float half_trail = trail_width * 0.5 + edge_wobble;
	float road_mask = 1.0 - smoothstep(half_trail - 0.34, half_trail + 0.70, abs(UV.y));

	float shoulder_wear = smoothstep(half_trail - 0.20, half_trail + 1.10, abs(UV.y));
	shoulder_wear *= 1.0 - smoothstep(half_trail + 1.10, half_trail + 2.20, abs(UV.y));
	vec3 worn_soil = mix(dirt_color * 0.82, grass_color, shoulder_wear);
	ALBEDO = mix(grass_color, dirt_color, road_mask);
	ALBEDO = mix(ALBEDO, worn_soil, shoulder_wear * 0.22);

	float left_wheel_rut = exp(-pow((UV.y - 0.68) / 0.16, 2.0));
	float right_wheel_rut = exp(-pow((UV.y + 0.68) / 0.16, 2.0));
	float wheel_ruts = (left_wheel_rut + right_wheel_rut) * road_mask;
	ALBEDO *= mix(vec3(1.0), vec3(0.86, 0.83, 0.76), wheel_ruts * 0.34);
	ROUGHNESS = 0.94;

	vec3 detail_normal = texture(ground_normal, detail_uv).rgb * 2.0 - 1.0;
	float left_rut = exp(-pow((UV.y - 0.68) / 0.10, 2.0));
	float right_rut = exp(-pow((UV.y + 0.68) / 0.10, 2.0));
	float rut_height = -0.008 * (left_rut + right_rut) * road_mask;
	float rut_slope = dFdy(rut_height) / max(abs(dFdy(UV.y)), 0.0001);
	vec3 rut_normal = normalize(vec3(0.0, -rut_slope, 1.0));
	vec3 combined_normal = normalize(vec3(detail_normal.xy + rut_normal.xy * road_mask, detail_normal.z * rut_normal.z));
	NORMAL_MAP = combined_normal * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength * 0.75;
	ROUGHNESS = mix(ROUGHNESS, 0.87, wheel_ruts * 0.24);
}
